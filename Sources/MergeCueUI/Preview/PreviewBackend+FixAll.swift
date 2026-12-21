import Foundation
import MergeCueCore

// Preview version of "Fix all feedback" (D99) with the engine's rules: your own open change request, one task for
// every unresolved thread and failing check, items another active task holds are left out.
extension PreviewBackend {
    func createFixAllTask(_ key: ChangeRequestKey) throws -> AppCommandResult {
        guard let snapshot = state.changeRequests.first(where: { $0.key == key }) else { throw AppBackendError.notFound("The pull request") }
        let noun = key.kind.changeRequestNoun
        guard snapshot.summary.state == .open else { throw AppBackendError.invalidInput("Fix all feedback works on open \(noun)s only.") }
        guard snapshot.summary.involvement.contains(.authored) else {
            throw AppBackendError.invalidInput("Fix all feedback works on your own \(noun)s only.")
        }
        if let existing = state.tasks.first(where: { !$0.task.isTerminal && $0.task.origin.changeRequest == key && $0.task.coversAllFeedback }) {
            return AppCommandResult(message: FixAllFeedbackText.created(existing.task), createdTaskID: existing.id)
        }
        let targets = FixAllFeedback.targets(snapshot, viewerRemoteID: key.account.remoteUserID)
        let items = state.attention.filter { $0.changeRequest == key && $0.disposition != .dismissed }
        let taken = Set(state.tasks.filter { !$0.task.isTerminal }.flatMap(\.task.coveredAttentionIDs))

        var attachments: [TaskAttachment] = []
        for thread in targets.threads {
            let item = items.filter { $0.thread == thread.key }.max { $0.updatedAt < $1.updatedAt }
            if let item, taken.contains(item.id) { continue }
            let quoted = thread.comments.filter { $0.kind != .system }.suffix(10).map {
                UntrustedText.bounded(source: UntrustedText.Source.reviewComment, author: $0.author.username, createdAt: $0.createdAt, text: $0.body, maxBytes: 4_096)
            }
            attachments.append(TaskAttachment(attentionItemID: item?.id ?? FixAllFeedback.attachmentID(thread: thread.key),
                                              reason: item?.reason ?? .reviewComment, thread: thread.key, attachedAt: now,
                                              headSHA: snapshot.summary.headSHA, quoted: Array(quoted), anchor: thread.anchor))
        }
        for check in targets.checks {
            let item = items.filter { $0.check == check.key }.max { $0.updatedAt < $1.updatedAt }
            if let item, taken.contains(item.id) { continue }
            let text = logs[check.key.id]?.text ?? check.summary ?? ""
            attachments.append(TaskAttachment(attentionItemID: item?.id ?? FixAllFeedback.attachmentID(check: check.key), reason: .ciFailed,
                                              check: check.key, attachedAt: now, headSHA: snapshot.summary.headSHA,
                                              quoted: text.isEmpty ? [] : [.bounded(source: UntrustedText.Source.ciLog, text: text, maxBytes: 4_096)]))
        }
        guard let main = attachments.first else {
            throw AppBackendError.invalidInput("Nothing to fix: this \(noun) has no unresolved review threads or failing checks.")
        }
        let id = TaskID.generate(avoiding: Set(state.tasks.map(\.id)))
        let mainItem = items.first { $0.id == main.attentionItemID }
        let summary = snapshot.summary
        let type: TaskType = main.thread == nil ? .investigateCI : .fixReview
        let task = MCTask(
            id: id, type: type, createdAt: now,
            origin: TaskOrigin(attentionItemID: mainItem?.id, changeRequest: key, changeRequestRef: summary.ref, title: summary.title,
                               webURL: summary.webURL, thread: main.thread, check: main.check),
            trigger: TaskTriggerSnapshot(eventType: nil, capturedAt: now, headSHA: summary.headSHA, sourceBranch: summary.sourceBranch,
                                         targetBranch: summary.targetBranch, quoted: main.quoted, anchor: main.anchor),
            checkout: (mainItem ?? items.first).map { checkout(for: $0, type: type, summary: summary) }
                ?? TaskCheckout(policy: .readOnly, sourceBranch: summary.sourceBranch, targetBranch: summary.targetBranch),
            attachments: Array(attachments.dropFirst()),
            coversAllFeedback: true
        )
        let threads = attachments.filter { $0.thread != nil }.count
        state.tasks.append(TaskRecord(task: task, activities: [
            TaskActivity(id: nextActivityID(), taskID: id, at: now, actor: .user, actorName: "mona-dev", kind: .created,
                         message: "Fix all feedback: \(threads) review thread\(threads == 1 ? "" : "s") and \(attachments.count - threads) failing check\(attachments.count - threads == 1 ? "" : "s")",
                         toState: .waitingForAgent),
        ]))
        for attachment in attachments {
            if let index = state.attention.firstIndex(where: { $0.id == attachment.attentionItemID }) {
                state.attention[index].linkedTaskID = id
                state.attention[index].isUnread = false
            }
        }
        return AppCommandResult(message: FixAllFeedbackText.created(task), createdTaskID: id)
    }

    /// Preview of an agent's Fix all result: the task becomes ready for review with these per-thread replies
    /// (tests and snapshot scenes; preview data only).
    public func simulateFixAllResult(_ id: TaskID, replies: [ThreadReplyProposal], summary: String = "Addressed the review feedback.") {
        guard let index = state.tasks.firstIndex(where: { $0.id == id }) else { return }
        let from = state.tasks[index].task.state
        state.tasks[index].task.state = .readyForReview
        state.tasks[index].task.threadReplies = replies
        state.tasks[index].task.resultSummary = summary
        state.tasks[index].task.version += 1
        state.tasks[index].task.updatedAt = now
        appendActivity(id, .agent, "claude-code", .resultSubmitted, "Result submitted (preview data)", from: from, to: .readyForReview)
    }
}
