import Foundation
import MergeCueCore
import MergeCueStore

// The owner hands in the agent's answer (D102): a task handed over Without MCP never hears from the agent, so the
// owner pastes its reply (and optionally its patch) and the task reaches `ready_for_review` like an agent result.
// From there the review gate is unchanged: the reply is previewed, approved and posted (or, when the account may not
// write, copied and opened on the provider); a pasted patch is previewed and applied to the mapped checkout.

extension MergeCueEngine {
    /// Largest pasted patch MergeCue stores and applies.
    static let maxOwnerPatchBytes = 1024 * 1024

    /// `waiting_for_agent` / `working` → `ready_for_review` (user) with the pasted `reply` (stored as the proposed
    /// reply: invisible characters are removed at preview time, secrets redacted now) and an optional `patch`
    /// (stored as a diff artifact reported by the owner). At least one of them is required.
    @discardableResult
    ///
    /// A task covering several review comments takes `threadReplies` instead (D128): one per thread, posted from the
    /// same sheet as an agent's.
    public func submitOwnerResult(_ id: TaskID, reply: String?, patch: String? = nil, threadReplies: [ThreadReplyProposal] = []) async throws(EngineError) -> MCTask {
        try await uiCall {
            let task = try await requireTask(id)
            guard task.type != .review else {
                throw EngineError.invalidInput("A review hands back findings: use Paste findings instead.")
            }
            guard TaskStateMachine.canTransition(from: task.state, on: .submitResult, by: .user) else {
                throw EngineError.invalidTransition("The agent's answer can be pasted while the task waits for the agent (it is \(task.state.displayName.lowercased())).")
            }
            let trimmedReply = reply?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let trimmedPatch = patch?.trimmingCharacters(in: .newlines) ?? ""
            let covered = task.coveredThreads
            guard threadReplies.allSatisfy({ covered.contains($0.thread) }), Set(threadReplies.map(\.thread)).count == threadReplies.count else {
                throw EngineError.invalidInput("Each reply must belong to one of the task's review comments.")
            }
            let perThread = threadReplies.map { entry in
                ThreadReplyProposal(
                    thread: entry.thread, outcome: entry.outcome,
                    reply: entry.postableReply.map { SecretRedactor.redact($0.trimmingCharacters(in: .whitespacesAndNewlines)) },
                    reason: entry.reason.map(SecretRedactor.redact)
                )
            }
            let answered = perThread.filter { $0.postableReply != nil }
            guard !trimmedReply.isEmpty || !trimmedPatch.isEmpty || !answered.isEmpty else {
                throw EngineError.invalidInput("Paste the agent's reply, its patch, or both.")
            }
            if ([trimmedReply] + answered.compactMap(\.reply)).contains(where: { $0.unicodeScalars.count > 65_536 }) {
                throw EngineError.invalidInput("The reply is too long (at most 65,536 characters).")
            }
            if task.type == .draftReply, trimmedReply.isEmpty {
                throw EngineError.invalidInput("A draft reply task needs the agent's reply.")
            }
            var artifacts: [Artifact] = []
            var redactedReply: String?
            if !trimmedReply.isEmpty {
                let redacted = SecretRedactor.redact(trimmedReply)
                redactedReply = redacted
                artifacts.append(Artifact(
                    id: ids.artifactID(), taskID: id, kind: .proposedReply, createdAt: now, title: "Reply (pasted by you, not posted)",
                    content: redacted, metadata: ["thread_id": task.origin.thread?.shortID ?? "", "source": "owner_paste"], reportedBy: .user
                ))
            }
            for entry in answered {
                artifacts.append(Artifact(
                    id: ids.artifactID(), taskID: id, kind: .proposedReply, createdAt: now, title: "Reply (pasted by you, not posted)",
                    content: entry.reply ?? "", metadata: ["thread_id": entry.thread.shortID, "outcome": entry.outcome.rawValue, "source": "owner_paste"],
                    reportedBy: .user
                ))
            }
            if !trimmedPatch.isEmpty {
                let raw = trimmedPatch + "\n"
                guard raw.utf8.count <= Self.maxOwnerPatchBytes else {
                    throw EngineError.invalidInput("The patch is too large (at most 1 MiB). Apply it by hand.")
                }
                guard PastedAgentAnswer.looksLikeDiff(raw) else {
                    throw EngineError.invalidInput("The patch is not a unified diff (it needs file headers and @@ hunks).")
                }
                let files = UnifiedDiffIndex(raw).files
                // Never stored with secrets in it: a masked patch is kept for reading but not applied.
                let redacted = SecretRedactor.redact(raw)
                artifacts.append(Artifact(
                    id: ids.artifactID(), taskID: id, kind: .diff, createdAt: now,
                    title: "Patch pasted by you: \(files.count) file\(files.count == 1 ? "" : "s")",
                    content: redacted, metadata: [
                        "changed_count": String(files.count), "changed_paths": Self.boundedList(files.map(\.path)),
                        "source": Self.ownerPatchSource, "truncated": "false", "redacted": String(redacted != raw),
                    ],
                    reportedBy: .user
                ))
            }
            for artifact in artifacts {
                try await database.insertArtifact(artifact)
            }
            let parts = [redactedReply == nil ? nil : "a reply", answered.isEmpty ? nil : "\(answered.count) repl\(answered.count == 1 ? "y" : "ies")", trimmedPatch.isEmpty ? nil : "a patch"].compactMap { $0 }
            let updated = try await transition(
                task, on: .submitResult, by: .user,
                message: "You pasted the agent's answer (\(parts.joined(separator: " and "))); ready for your review. Nothing was posted.",
                data: ["artifact_ids": artifacts.map(\.id).joined(separator: ","), "source": "owner_paste"]
            ) {
                $0.proposedReply = redactedReply
                $0.threadReplies = perThread
                $0.resultSummary = redactedReply == nil && answered.isEmpty ? "Patch pasted by you." : "Answer pasted by you."
                $0.artifactIDs.append(contentsOf: artifacts.map(\.id))
                $0.lease = nil
                $0.lastError = nil
            }
            forgetPreviews(for: id)
            await appendAudit(actor: "user", action: "submit_owner_result", target: id.rawValue, outcome: .succeeded,
                              detail: parts.joined(separator: " and "), taskID: id)
            return updated
        }
    }

    /// `metadata["source"]` of a diff artifact the owner pasted (applied from the artifact, not a worktree).
    static let ownerPatchSource = "owner_paste"

    /// The patch the owner pasted for `task`, raw (as stored), when its latest diff artifact is one.
    func ownerPatch(for task: MCTask) async throws -> Artifact? {
        let latest = try await database.artifacts(task: task.id).last { $0.kind == .diff }
        return latest?.metadata["source"] == Self.ownerPatchSource ? latest : nil
    }
}
