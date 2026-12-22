import Foundation
import MergeCueCore
import MergeCueStore

// The review gate, part 2: performing an approved preview. Requirements for any write: the owner's policy
// enables the action, the preview is live and its fingerprint matches the approval, the task did not change since
// the preview, and — for provider writes — `Account.writesEnabled` and the adapter capability. Right before
// writing, fresh remote state (`headInfo`, `thread`) and local state (checkout head/safety, worktree diff) are
// re-read; any change blocks the task and nothing is written. Every attempt/success/failure/refusal is audited,
// and a fingerprint is performed at most once (persisted marker + in-flight guard).

/// Persisted idempotency marker of a performed fingerprint.
struct PerformedActionRecord: Codable, Hashable {
    var taskID: TaskID
    var action: RemoteActionKind
    var at: Date
}

/// Result of the fresh-state check + write.
enum GateWriteResult {
    case written(String)
    /// The exact content is already there (e.g. the identical reply was posted before); nothing written.
    case alreadyPresent(String)
    /// Fresh state differs from the preview; nothing written.
    case stale(String)
}

extension MergeCueEngine {
    /// Approves exactly the previewed content and performs it. See the file header for the guarantees.
    /// Throws `previewExpired` (unknown/expired/mismatched/outdated preview), `writesDisabled`,
    /// `disabledByPolicy`, `unsupported` or `invalidInput` (preview not approvable) without writing anything.
    public func perform(previewID: String, approval: PreviewApproval) async throws(EngineError) -> ActionOutcome {
        try await uiCall { try await performApproved(previewID: previewID, approval: approval) }
    }

    /// Declines a preview: nothing is written; the decision is recorded (approval record, activity, audit).
    public func declinePreview(previewID: String, approval: PreviewApproval) async throws(EngineError) {
        try await uiCall {
            guard let preview = previews[previewID], constantTimeEquals(preview.fingerprint, approval.fingerprint) else {
                throw EngineError.previewExpired
            }
            previews[previewID] = nil
            let task = try await requireTask(preview.taskID)
            let record = ApprovalRecord(
                id: ids.approvalID(), taskID: task.id, action: preview.action, decision: .rejected, decidedAt: now,
                previewFingerprint: preview.fingerprint, note: approval.note
            )
            try await database.insertApproval(record)
            try await persistUpdate(task) { $0.approvals.append(record) }
            var data = ["action": preview.action.rawValue, "decision": "declined_preview", "preview_id": preview.id]
            // A declined reply of a multi-thread result no longer counts as remaining work (D99).
            if let thread = preview.thread { data["declined_target"] = Self.actionTarget(preview.action, thread: thread) }
            await recordActivity(
                task.id, actor: .user, kind: .rejected,
                message: "You declined \(preview.action.displayName); nothing was written.\(approval.note.map { " Note: \($0)" } ?? "")",
                data: data
            )
            await appendAudit(
                actor: "user", action: preview.action.rawValue, target: preview.target, outcome: .rejected,
                detail: "Owner declined the preview; nothing was written.", taskID: task.id
            )
        }
    }

    private func performApproved(previewID: String, approval: PreviewApproval) async throws -> ActionOutcome {
        guard let preview = previews[previewID] else { throw EngineError.previewExpired }
        guard constantTimeEquals(preview.fingerprint, approval.fingerprint) else {
            await appendAudit(
                actor: "user", action: preview.action.rawValue, target: preview.target, outcome: .rejected,
                detail: "Approval does not match the previewed content; nothing was written.", taskID: preview.taskID
            )
            throw EngineError.previewExpired
        }
        let markerKey = SettingsKey.performedAction(preview.fingerprint)
        if let done = try await database.setting(markerKey, as: PerformedActionRecord.self) {
            previews[previewID] = nil
            return .alreadyPerformed(message: "\(done.action.displayName) was already performed at \(Self.wireDate(done.at)); nothing was written again.")
        }
        guard !inFlightFingerprints.contains(preview.fingerprint) else {
            throw EngineError.conflict("This action is already being performed.")
        }
        guard now <= preview.expiresAt else {
            previews[previewID] = nil
            throw EngineError.previewExpired
        }
        guard RemoteWritePolicy.isEnabled(preview.action) else {
            throw EngineError.disabledByPolicy(preview.action)
        }
        let task = try await requireTask(preview.taskID)
        guard task.version == preview.taskVersion, task.state == .readyForReview else {
            previews[previewID] = nil
            throw EngineError.previewExpired
        }
        let account = try await requireAccount(task.origin.account)
        if let capability = preview.action.requiredCapability {
            guard account.writesEnabled else {
                await appendAudit(actor: "user", action: preview.action.rawValue, target: preview.target, outcome: .rejected, detail: "Writes are disabled for the account.", taskID: task.id)
                throw EngineError.writesDisabled(account: account.displayLabel)
            }
            let support = capabilities(for: account).support(for: capability)
            guard support.isUsable else {
                await appendAudit(actor: "user", action: preview.action.rawValue, target: preview.target, outcome: .rejected, detail: support.userFacingDescription, taskID: task.id)
                throw EngineError.unsupported("\(capability.displayName): \(support.userFacingDescription)")
            }
        }
        guard preview.canApprove else {
            throw EngineError.invalidInput(preview.blockedReason ?? "This preview cannot be approved.")
        }

        inFlightFingerprints.insert(preview.fingerprint)
        defer { inFlightFingerprints.remove(preview.fingerprint) }
        previews[previewID] = nil

        // 1. Record the owner's decision (approval record + ready_for_review → approved_action).
        let record = ApprovalRecord(
            id: ids.approvalID(), taskID: task.id, action: preview.action, decision: .approved, decidedAt: now,
            previewFingerprint: preview.fingerprint, note: approval.note
        )
        let approved = try await transition(
            task, on: .approveAction(preview.action), by: .user,
            message: "You approved \(preview.action.displayName): \(preview.target).",
            data: ["action": preview.action.rawValue, "preview_id": preview.id]
        ) { $0.approvals.append(record) }
        try await database.insertApproval(record)
        await appendAudit(actor: "user", action: preview.action.rawValue, target: preview.target, outcome: .attempted, detail: "Approved preview \(preview.id).", taskID: task.id)

        // 2. Fresh state + write.
        let result: GateWriteResult
        do {
            result = try await freshCheckAndWrite(preview, task: approved, account: account)
        } catch {
            await noteWriteFailure(error, capability: preview.action.requiredCapability, account: account.id)
            return await recordWriteFailure(error, preview: preview, task: approved)
        }

        // 3. Outcome.
        switch result {
        case .stale(let reason):
            let message = "Blocked before writing: \(reason) Nothing was written; review the change request again."
            let latest = try await requireTask(task.id)
            try await transition(latest, on: Self.staleTrigger(preview.action), by: .system, message: message, data: ["action": preview.action.rawValue]) {
                $0.lastError = TaskErrorInfo(code: "stale_state", message: reason, retryable: false, at: now)
            }
            // Read the new state right away, so the next preview shows what the owner has to look at.
            liveHeads[task.origin.changeRequest] = nil
            let sync = env.sync
            Task { await sync.refresh(account: account.id) }
            await appendAudit(actor: "system", action: preview.action.rawValue, target: preview.target, outcome: .rejected, detail: "blocked: \(reason)", taskID: task.id)
            return .blocked(reason: reason)
        case .written(let detail), .alreadyPresent(let detail):
            // The owner often pushes right after applying: the next preview reads the head again.
            if preview.action == .applyPatch { liveHeads[task.origin.changeRequest] = nil }
            try? await database.setSetting(markerKey, PerformedActionRecord(taskID: task.id, action: preview.action, at: now))
            let latest = try await requireTask(task.id)
            let performedTarget = preview.thread.map { Self.actionTarget(preview.action, thread: $0) }
            let remaining = try await remainingActions(for: latest, after: preview.action, target: performedTarget)
            let trigger = TaskStateMachine.triggerAfterSuccessfulAction(moreActionsRemain: !remaining.isEmpty)
            let suffix = remaining.isEmpty
                ? " Task done."
                : " Remaining: \(Self.describe(remaining))."
            var data = ["performed_action": preview.action.rawValue, "preview_id": preview.id]
            if let performedTarget { data["performed_target"] = performedTarget }
            let final = try await transition(
                latest, on: trigger, by: .system, message: detail + suffix,
                data: data
            ) { $0.lastError = nil }
            await appendAudit(actor: "system", action: preview.action.rawValue, target: preview.target, outcome: .succeeded, detail: detail, taskID: task.id)
            if case .alreadyPresent = result {
                return .alreadyPerformed(message: detail)
            }
            return .performed(taskState: final.state, message: detail + suffix)
        }
    }

    /// A stale patch needs new work, so its task is blocked. A stale reply, resolution or comment leaves the agent's
    /// result as it is: the task stays ready for review and the owner looks again (D127).
    static func staleTrigger(_ action: RemoteActionKind) -> TaskTrigger {
        switch action {
        case .postReply, .resolveThread, .postReviewComment: .actionFailed
        default: .actionBlocked
        }
    }

    // MARK: Fresh state + writes

    private func freshCheckAndWrite(_ preview: ReviewPreview, task: MCTask, account: Account) async throws -> GateWriteResult {
        switch preview.action {
        case .postReply, .resolveThread:
            guard let threadKey = preview.thread ?? task.origin.thread else { return .stale("The task has no review thread.") }
            let provider = try await provider(for: account.id)
            let head = try await provider.headInfo(for: task.origin.changeRequest)
            if head.state != .open {
                return .stale("The \(task.origin.providerKind.changeRequestAbbreviation) is \(head.state.rawValue).")
            }
            if let expected = preview.headSHA, let current = head.headSHA, !CommitID.same(expected, current) {
                return .stale("The head moved from \(expected.prefix(12)) to \(current.prefix(12)) since the preview.")
            }
            let fresh = try await provider.thread(threadKey)
            if preview.action == .postReply {
                // Exactly the bytes the preview showed and fingerprinted (invisible characters removed, S11).
                let postable = InvisibleText.sanitized(task.proposedReply(for: threadKey) ?? "").text
                let body = postable.trimmingCharacters(in: .whitespacesAndNewlines)
                guard ContentDigest.sha256Hex(postable) == preview.contentDigest else {
                    return .stale("The proposed reply changed since the preview.")
                }
                if fresh.comments.contains(where: { $0.author.remoteID == account.id.remoteUserID && $0.body.trimmingCharacters(in: .whitespacesAndNewlines) == body }) {
                    return .alreadyPresent("The identical reply is already on the thread; it was not posted again.")
                }
                if Self.threadVersion(fresh) != preview.threadVersion {
                    return .stale("The thread changed since the preview (new reply, edit or resolution).")
                }
                let comment = try await provider.createReply(to: threadKey, body: postable)
                return .written("It is on the thread now (comment \(comment.id)).")
            } else {
                if fresh.isResolved == true {
                    return .alreadyPresent("The thread is already resolved; nothing was changed.")
                }
                if Self.threadVersion(fresh) != preview.threadVersion {
                    return .stale("The thread changed since the preview (new reply, edit or resolution).")
                }
                try await provider.resolveThread(threadKey, resolved: true)
                return .written("It is marked resolved on \(task.origin.providerKind.displayName).")
            }
        case .postReviewComment:
            return try await writeFindings(preview, task: task, account: account)
        case .applyPatch:
            if let pasted = try await ownerPatch(for: task) { return try await applyOwnerPatch(preview, task: task, artifact: pasted) }
            guard let checkout = task.checkout, let worktree = checkout.worktreePath, let base = checkout.baseSHA,
                  let mapped = checkout.mappedCheckoutPath
            else { return .stale("The task no longer has an isolated worktree.") }
            let provider = try await provider(for: account.id)
            let head = try await provider.headInfo(for: task.origin.changeRequest)
            if let current = head.headSHA, !CommitID.same(current, base) {
                return .stale("The \(task.origin.providerKind.changeRequestAbbreviation) head moved from \(base.prefix(12)) to \(current.prefix(12)) since the worktree was prepared; the patch may be outdated.")
            }
            let info = try await env.workspace.inspect(path: mapped)
            if info.gitButler.isManaged || info.safety != .safe {
                return .stale(Self.applyRefusal(info.safety, path: mapped))
            }
            if let expected = preview.checkoutHeadSHA, !CommitID.same(info.headSHA, expected) {
                return .stale("Your checkout moved since the preview.")
            }
            let changes = try await worktreeChanges(checkout, worktree: worktree, base: base, maxBytes: Self.maxPatchBytes)
            guard ContentDigest.sha256Hex(changes.unifiedDiff) == preview.contentDigest else {
                return .stale("The worktree changed since the preview.")
            }
            let applied = try await env.workspace.applyPatch(changes.unifiedDiff, into: mapped, expectedHeadSHA: preview.checkoutHeadSHA)
            guard applied.canApply else {
                return .stale("The patch no longer applies cleanly: \(applied.problems.joined(separator: "; "))")
            }
            let count = changes.changedPaths.count
            return .written("\(count) file\(count == 1 ? "" : "s") changed in \(mapped). Nothing was committed or pushed.")
        case .requestChanges, .commitAndPush, .merge:
            throw EngineError.disabledByPolicy(preview.action)
        }
    }

    /// A failed write: `approved_action` → `ready_for_review` (or `blocked` on a remote conflict) with the error.
    private func recordWriteFailure(_ error: any Error, preview: ReviewPreview, task: MCTask) async -> ActionOutcome {
        let info: TaskErrorInfo
        var isConflict = false
        if let workspaceError = error as? WorkspaceError {
            switch workspaceError {
            case .headMismatch, .unsafeCheckout: isConflict = true
            default: break
            }
            info = TaskErrorInfo(code: "workspace_error", message: workspaceError.errorDescription ?? "Workspace error.", retryable: !isConflict, at: now)
        } else if let providerError = ProviderError.classify(error) {
            if case .conflict = providerError { isConflict = true }
            info = TaskErrorInfo(providerError: providerError, at: now)
        } else {
            info = TaskErrorInfo(code: "cancelled", message: "The action was cancelled; its outcome is unknown. Check the provider before retrying.", retryable: true, at: now)
        }
        let latest = (try? await requireTask(task.id)) ?? task
        let trigger: TaskTrigger = isConflict ? Self.staleTrigger(preview.action) : .actionFailed
        _ = try? await transition(
            latest, on: trigger, by: .system,
            message: "\(preview.action.displayName) \(isConflict ? "blocked" : "failed"): \(info.message)",
            data: ["action": preview.action.rawValue, "code": info.code]
        ) { $0.lastError = info }
        await appendAudit(actor: "system", action: preview.action.rawValue, target: preview.target, outcome: .failed, detail: "\(info.code): \(info.message)", taskID: task.id)
        return isConflict ? .blocked(reason: info.message) : .failed(info)
    }

    /// Actions the task's result still calls for after `performed`: `apply_patch` when a non-empty diff was
    /// reported and `post_reply` when a reply was proposed, minus those already performed. A result with per-thread
    /// replies (D99) calls for one `post_reply` per thread with a reply, minus the threads already replied to or whose
    /// reply the owner declined.
    func remainingActions(for task: MCTask, after performed: RemoteActionKind, target performedTarget: String? = nil) async throws -> [RemoteActionKind] {
        var plan: [(action: RemoteActionKind, target: String?)] = []
        let artifacts = try await database.artifacts(task: task.id)
        if task.type.isCodeTask, task.checkout?.policy == .isolatedWorktree,
           artifacts.contains(where: { $0.kind == .diff && (Int($0.metadata["changed_count"] ?? "") ?? 0) > 0 })
        {
            plan.append((.applyPatch, nil))
        } else if try await ownerPatch(for: task) != nil {
            plan.append((.applyPatch, nil))
        }
        // Review findings (D101): each draft finding is still to be posted or discarded.
        plan += task.findings.filter(\.isDraft).map { (.postReviewComment, "\(RemoteActionKind.postReviewComment.rawValue):\($0.id)") }
        let repliedThreads = task.threadReplies.filter { $0.postableReply != nil }.map(\.thread)
        if !repliedThreads.isEmpty {
            plan += repliedThreads.map { (.postReply, Self.actionTarget(.postReply, thread: $0)) }
        } else if task.proposedReply != nil, task.origin.thread != nil {
            plan.append((.postReply, nil))
        }
        // Only what happened to this result counts: after a send-back, the next patch and replies start over (D129).
        let activities = TaskActivity.sinceLatestResult(try await database.activities(task: task.id))
        let doneActions = Set(activities.compactMap { $0.data["performed_action"].flatMap(RemoteActionKind.init(rawValue:)) })
        let settledTargets = Set(activities.compactMap { $0.data["performed_target"] } + activities.compactMap { $0.data["declined_target"] })
            .union(performedTarget.map { [$0] } ?? [])
        return plan.filter { step in
            if let target = step.target { return !settledTargets.contains(target) }
            return step.action != performed && !doneActions.contains(step.action)
        }.map(\.action)
    }

    /// "post_reply:<thread id>": what a per-thread action is recorded against.
    static func actionTarget(_ action: RemoteActionKind, thread: ThreadKey) -> String { "\(action.rawValue):\(thread.id)" }

    /// "Post reply ×3, Apply patch".
    static func describe(_ actions: [RemoteActionKind]) -> String {
        var order: [RemoteActionKind] = []
        var counts: [RemoteActionKind: Int] = [:]
        for action in actions {
            if counts[action] == nil { order.append(action) }
            counts[action, default: 0] += 1
        }
        return order.map { action in
            let count = counts[action] ?? 1
            return count > 1 ? "\(action.displayName) ×\(count)" : action.displayName
        }.joined(separator: ", ")
    }
}
