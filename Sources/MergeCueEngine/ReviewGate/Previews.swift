import Foundation
import MergeCueCore
import MergeCueStore

// The review gate, part 1: action previews. A preview is the exact content the owner approves (reply text,
// resolution, or the patch recomputed from the task worktree), fingerprinted with `MergeCueCoding.digest` over
// the task version, target, content digest, change request head and thread state. It expires after
// `previewLifetime` and is single-use.

/// What a preview fingerprint covers.
struct PreviewFingerprintInput: Codable, Hashable {
    var taskID: TaskID
    var taskVersion: Int
    var action: RemoteActionKind
    var target: String
    var contentDigest: String
    var headSHA: String?
    var threadVersion: String?
    var checkoutHeadSHA: String?
}

extension MergeCueEngine {
    /// Largest patch MergeCue previews/applies.
    static let maxPatchBytes = 1024 * 1024

    /// Builds the preview of `action` for a task in `ready_for_review`. Throws `disabledByPolicy` for
    /// `request_changes` / `commit_and_push` / `merge`. A preview that cannot be approved (writes off, capability
    /// missing, unsafe checkout, patch conflicts) is still returned with `canApprove == false` and the reason.
    public func previewAction(_ taskID: TaskID, _ action: RemoteActionKind) async throws(EngineError) -> ReviewPreview {
        try await previewAction(taskID, action, thread: nil)
    }

    /// The preview of `post_reply` / `resolve_thread` on one of the task's covered threads (`MCTask.coveredThreads`,
    /// D99): "Fix all feedback" results carry one reply per thread, each approved through its own preview. `thread`
    /// nil means the task's main thread; other actions ignore it.
    public func previewAction(_ taskID: TaskID, _ action: RemoteActionKind, thread: ThreadKey?) async throws(EngineError) -> ReviewPreview {
        try await uiCall {
            guard RemoteWritePolicy.isEnabled(action) else { throw EngineError.disabledByPolicy(action) }
            let task = try await requireTask(taskID)
            guard task.state == .readyForReview else {
                throw EngineError.invalidTransition("Previews are available when the task is ready for review (it is \(task.state.displayName.lowercased())).")
            }
            let preview = switch action {
            case .applyPatch: try await previewApplyPatch(task)
            case .postReply: try await previewPostReply(task, thread: try Self.coveredThread(thread, of: task))
            case .resolveThread: try await previewResolveThread(task, thread: try Self.coveredThread(thread, of: task))
            case .postReviewComment: try await previewPostFindings(task, findingIDs: nil)
            case .requestChanges, .commitAndPush, .merge: throw EngineError.disabledByPolicy(action)
            }
            previews[preview.id] = preview
            return preview
        }
    }

    /// Previews currently awaiting a decision for a task.
    public func pendingPreviews(for taskID: TaskID) -> [ReviewPreview] {
        previews.values.filter { $0.taskID == taskID && $0.expiresAt >= now }.sorted { $0.createdAt < $1.createdAt }
    }

    func forgetPreviews(for taskID: TaskID) {
        previews = previews.filter { $0.value.taskID != taskID }
    }

    // MARK: Builders

    /// The thread an action lands on: `requested` when the task covers it, else the main thread.
    static func coveredThread(_ requested: ThreadKey?, of task: MCTask) throws -> ThreadKey? {
        guard let requested else { return task.origin.thread }
        guard task.coveredThreads.contains(requested) else {
            throw EngineError.invalidInput("This task does not cover that review thread.")
        }
        return requested
    }

    private func previewPostReply(_ task: MCTask, thread requested: ThreadKey?) async throws -> ReviewPreview {
        guard let threadKey = requested else {
            throw EngineError.unsupported("This task has no review thread to reply to.")
        }
        guard let proposed = task.proposedReply(for: threadKey), !proposed.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw EngineError.unsupported("The agent did not propose a reply for this thread.")
        }
        // S11: invisible characters (zero-width, bidi controls, tags) are removed before the owner sees the reply;
        // the stripped text is exactly what the preview fingerprints and what is posted.
        let sanitized = InvisibleText.sanitized(proposed)
        let reply = sanitized.text
        let snapshot = try await database.snapshot(task.origin.changeRequest)
        let thread = snapshot?.thread(threadKey)
        var (canApprove, reason) = try await remoteGate(task, capability: .createReply)
        if thread == nil, canApprove {
            canApprove = false
            reason = "The review thread is no longer in the latest sync."
        }
        let head = await previewHead(task.origin.changeRequest, synced: snapshot?.summary.headSHA, live: canApprove)
        return try makePreview(
            task: task, action: .postReply,
            title: "Post reply on \(task.origin.changeRequestRef.shortLabel)",
            target: Self.threadTarget(threadKey, thread: thread, ref: task.origin.changeRequestRef),
            body: reply, rawContent: reply,
            headSHA: head.sha ?? task.trigger.headSHA,
            threadVersion: thread.map(Self.threadVersion),
            warnings: (thread?.isOutdated == true ? ["The comment's diff position is outdated (the code moved since it was written)."] : [])
                + (sanitized.removedSummary.map {
                    ["MergeCue removed \(sanitized.removedCount) invisible or text-direction character(s) from the agent's reply (\($0)). The reply is posted exactly as shown."]
                } ?? []) + head.warnings,
            canApprove: canApprove, blockedReason: reason, thread: threadKey
        )
    }

    /// The head a reply or resolution preview is pinned to: the provider's current one, so replies can go out right
    /// after the owner pushed the fix instead of waiting for the next sync (D127). The synced head when nothing can
    /// be posted anyway or the provider can't be reached. Reads are shared for a few seconds: a Fix all sheet previews
    /// many replies at once, and every write re-reads the head itself.
    func previewHead(_ key: ChangeRequestKey, synced: String?, live: Bool) async -> (sha: String?, warnings: [String]) {
        guard live else { return (synced, []) }
        let current: String
        if let known = liveHeads[key], now.timeIntervalSince(known.readAt) < 10 {
            current = known.sha
        } else if let sha = try? await provider(for: key.account).headInfo(for: key).headSHA {
            liveHeads[key] = (sha, now)
            current = sha
        } else {
            return (synced, [])
        }
        guard let synced, !CommitID.same(synced, current) else { return (synced ?? current, []) }
        return (current, ["New commits were pushed since the last sync (\(synced.prefix(12)) → \(current.prefix(12))). Check that the reply still fits them."])
    }

    private func previewResolveThread(_ task: MCTask, thread requested: ThreadKey?) async throws -> ReviewPreview {
        guard let threadKey = requested else {
            throw EngineError.unsupported("This task has no review thread to resolve.")
        }
        let snapshot = try await database.snapshot(task.origin.changeRequest)
        let thread = snapshot?.thread(threadKey)
        var (canApprove, reason) = try await remoteGate(task, capability: .resolveThread)
        if canApprove {
            if thread == nil {
                (canApprove, reason) = (false, "The review thread is no longer in the latest sync.")
            } else if thread?.isResolvable == false {
                (canApprove, reason) = (false, "This thread cannot be resolved on \(task.origin.providerKind.displayName).")
            } else if thread?.isResolved == true {
                (canApprove, reason) = (false, "The thread is already resolved.")
            }
        }
        let head = await previewHead(task.origin.changeRequest, synced: snapshot?.summary.headSHA, live: canApprove)
        let body = "Mark the thread as resolved."
        return try makePreview(
            task: task, action: .resolveThread,
            title: "Resolve thread on \(task.origin.changeRequestRef.shortLabel)",
            target: Self.threadTarget(threadKey, thread: thread, ref: task.origin.changeRequestRef),
            body: body, rawContent: "resolve:\(threadKey.id)",
            headSHA: head.sha ?? task.trigger.headSHA,
            threadVersion: thread.map(Self.threadVersion),
            warnings: head.warnings, canApprove: canApprove, blockedReason: reason, thread: threadKey
        )
    }

    private func previewApplyPatch(_ task: MCTask) async throws -> ReviewPreview {
        // A patch the owner pasted from the agent's answer has no worktree (D102).
        if let pasted = try await ownerPatch(for: task) { return try await previewOwnerPatch(task, artifact: pasted) }
        guard task.type.isCodeTask, let checkout = task.checkout, checkout.policy == .isolatedWorktree,
              let worktree = checkout.worktreePath, let base = checkout.baseSHA, let mapped = checkout.mappedCheckoutPath
        else {
            throw EngineError.unsupported("This task has no isolated worktree; there is no patch to apply.")
        }
        let changes = try await worktreeChanges(checkout, worktree: worktree, base: base, maxBytes: Self.maxPatchBytes)
        var warnings: [String] = []
        var canApprove = true
        var reason: String?
        // H1: the owner sees `shown` (secret-looking values masked) but the raw patch is applied, so the preview must
        // still show every line, file and hunk of it; M1: invisible characters are flagged and shown escaped.
        let shown = SecretRedactor.redact(changes.unifiedDiff)
        if changes.unifiedDiff.isEmpty {
            (canApprove, reason) = (false, "The worktree has no changes to apply.")
        } else if changes.truncated {
            (canApprove, reason) = (false, "The patch is too large to preview completely; apply it manually.")
        } else if let hidden = PatchPreviewCheck.hiddenStructure(raw: changes.unifiedDiff, shown: shown) {
            (canApprove, reason) = (false, hidden)
        } else if shown != changes.unifiedDiff {
            warnings.append(PatchPreviewCheck.maskedValuesWarning)
        }
        if let invisible = PatchPreviewCheck.invisibleCharactersWarning(changes.unifiedDiff) {
            warnings.append(invisible)
        }
        let latestDiff = try await database.artifacts(task: task.id).last { $0.kind == .diff }
        if let latestDiff, latestDiff.content != BoundedText.truncate(shown, maxBytes: Self.maxDiffArtifactBytes).text {
            warnings.append("The worktree changed since the agent's last report_changes.")
        }
        var checkoutHead: String?
        if canApprove {
            let check = try await env.workspace.checkPatch(changes.unifiedDiff, into: mapped, expectedHeadSHA: nil)
            checkoutHead = check.targetHeadSHA
            if check.targetSafety != .safe {
                (canApprove, reason) = (false, Self.applyRefusal(check.targetSafety, path: mapped, problems: check.problems))
            } else if !check.canApply {
                (canApprove, reason) = (false, "The patch does not apply cleanly: \(check.problems.joined(separator: "; "))")
            } else if let mismatch = PatchPreviewCheck.countMismatch(patch: changes.unifiedDiff, numstat: check.numstat) {
                (canApprove, reason) = (false, mismatch)
            }
        }
        let snapshot = try await database.snapshot(task.origin.changeRequest)
        // The write is refused once the head moved, so the preview says so instead of offering an approval that fails.
        if let head = await previewHead(task.origin.changeRequest, synced: snapshot?.summary.headSHA, live: canApprove).sha, !CommitID.same(head, base) {
            let noun = task.origin.providerKind.changeRequestAbbreviation
            warnings.append("The \(noun) head moved since the worktree was prepared (\(base.prefix(12)) → \(head.prefix(12))).")
            if canApprove {
                (canApprove, reason) = (false, "The \(noun) has new commits since the agent started. Send the result back and the agent starts again from the newest commit.")
            }
        }
        return try makePreview(
            task: task, action: .applyPatch,
            title: "Apply patch to \(mapped)",
            target: mapped,
            body: shown, rawContent: changes.unifiedDiff,
            headSHA: base, threadVersion: nil, checkoutHeadSHA: checkoutHead,
            warnings: warnings, canApprove: canApprove, blockedReason: reason,
            files: changes.changedPaths.map { InvisibleText.revealed($0.path) }
        )
    }

    // MARK: Helpers

    /// Account writes toggle + provider capability + (for remote writes) a stored credential.
    func remoteGate(_ task: MCTask, capability: Capability) async throws -> (Bool, String?) {
        let account = try await requireAccount(task.origin.account)
        guard account.writesEnabled else {
            return (false, EngineError.writesDisabled(account: account.displayLabel).errorDescription)
        }
        let support = capabilities(for: account).support(for: capability)
        guard support.isUsable else {
            return (false, "\(capability.displayName): \(support.userFacingDescription)")
        }
        return (true, nil)
    }

    func makePreview(
        task: MCTask,
        action: RemoteActionKind,
        title: String,
        target: String,
        body: String,
        rawContent: String,
        headSHA: String?,
        threadVersion: String?,
        checkoutHeadSHA: String? = nil,
        warnings: [String],
        canApprove: Bool,
        blockedReason: String?,
        files: [String] = [],
        thread: ThreadKey? = nil,
        findingIDs: [String] = []
    ) throws -> ReviewPreview {
        let contentDigest = ContentDigest.sha256Hex(rawContent)
        let fingerprint = try MergeCueCoding.digest(PreviewFingerprintInput(
            taskID: task.id, taskVersion: task.version, action: action, target: target, contentDigest: contentDigest,
            headSHA: headSHA, threadVersion: threadVersion, checkoutHeadSHA: checkoutHeadSHA
        ))
        let createdAt = now
        return ReviewPreview(
            id: ids.previewID(), taskID: task.id, taskVersion: task.version, action: action, title: title,
            target: target, body: body, headSHA: headSHA, threadVersion: threadVersion, checkoutHeadSHA: checkoutHeadSHA,
            contentDigest: contentDigest, fingerprint: fingerprint, warnings: warnings, canApprove: canApprove,
            blockedReason: blockedReason, createdAt: createdAt, expiresAt: createdAt.addingTimeInterval(env.previewLifetime),
            isSimulated: env.isDemo, claimant: Self.claimant(of: task), files: files, thread: thread,
            findingIDs: findingIDs
        )
    }

    /// "Claude Code (run 0f4c2a9e…)": who claimed the task, as the agent identified itself at `claim_task`.
    static func claimant(of task: MCTask) -> String? {
        guard let name = task.lease?.agentName ?? task.agentLabel else { return nil }
        guard let run = task.lease?.runID ?? task.agentSessionID, !run.isEmpty else { return name }
        return "\(name) (run \(run.count > 24 ? String(run.prefix(24)) + "…" : run))"
    }

    /// Resolution + the ordered comment ids/edit times: any new reply, edit or (un)resolution changes it.
    static func threadVersion(_ thread: ReviewThread) -> String {
        let resolved = thread.isResolved.map { $0 ? "resolved" : "open" } ?? "n/a"
        let comments = thread.comments.map { "\($0.id)@\(($0.updatedAt ?? $0.createdAt).timeIntervalSinceReferenceDate)" }
        return ContentDigest.sha256Hex("\(resolved)|\(comments.joined(separator: ","))")
    }

    static func threadTarget(_ key: ThreadKey, thread: ReviewThread?, ref: ChangeRequestRef) -> String {
        var target = "Thread \(key.shortID) on \(ref.string)"
        if let anchor = thread?.anchor {
            target += " (\(anchor.path)\(anchor.line.map { ":\($0)" } ?? ""))"
        }
        return target
    }
}
