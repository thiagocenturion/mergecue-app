import Foundation
import MergeCueCore
import MergeCueStore

// "Fix all feedback" (D99): one task for every unresolved review thread and failing check of the owner's own open
// change request. The first thread (else the first check) is the task's main item; the rest are attachments with
// their context captured exactly like "Add to Task" (bounded, redacted, untrusted). The agent answers per thread in
// `submit_result.thread_replies`, and every reply still goes through its own preview and approval.

extension MergeCueEngine {
    /// Creates (or returns the active) Fix all task of `key`. Throws `invalidInput` for someone else's, closed or
    /// clean change requests (no unresolved thread, no failing check).
    ///
    /// Feedback whose inbox item already belongs to another active task stays with that task and is left out (the
    /// activity says how many). Feedback without an inbox item (cleared in MergeCue, still open on the provider) is
    /// covered with a synthetic attachment id (`FixAllFeedback.attachmentID`).
    ///
    /// `selection` (D128) keeps only the feedback the owner chose, by `FixAllFeedback.attachmentID`; nil takes all of it.
    public func createFixAllTask(_ key: ChangeRequestKey, only selection: Set<String>? = nil) async throws(EngineError) -> MCTask {
        try await uiCall {
            let pendingKey = "fixall:\(key.id)" + (selection.map { "|" + $0.sorted().joined(separator: ",") } ?? "")
            if let pending = pendingCreations[pendingKey] {
                return try await requireTask(try await pending.value)
            }
            let work = Task { try await self.performFixAllCreate(key, only: selection) }
            pendingCreations[pendingKey] = work
            defer { pendingCreations[pendingKey] = nil }
            return try await requireTask(try await work.value)
        }
    }

    private func performFixAllCreate(_ key: ChangeRequestKey, only selection: Set<String>?) async throws -> TaskID {
        guard let snapshot = try await database.snapshot(key) else {
            throw EngineError.notFound("Change request \(key.id)")
        }
        let noun = snapshot.summary.providerKind.changeRequestNoun
        guard snapshot.summary.state == .open else {
            throw EngineError.invalidInput("Fix all feedback works on open \(noun)s only.")
        }
        let viewer = key.account.remoteUserID
        guard snapshot.summary.involvement.contains(.authored) || snapshot.summary.author.remoteID == viewer else {
            throw EngineError.invalidInput("Fix all feedback works on your own \(noun)s only.")
        }
        let active = try await database.tasks(states: TaskState.active).filter { $0.origin.changeRequest == key }
        if selection == nil, let existing = active.first(where: \.coversAllFeedback) {
            return existing.id
        }
        let all = FixAllFeedback.targets(snapshot, viewerRemoteID: viewer)
        var targets = all
        if let selection {
            targets = FixAllFeedback.targets(snapshot, viewerRemoteID: viewer, includesOutdated: true)
            targets.threads.removeAll { !selection.contains(FixAllFeedback.attachmentID(thread: $0.key)) }
            targets.checks.removeAll { !selection.contains(FixAllFeedback.attachmentID(check: $0.key)) }
        }
        let items = try await database.attentionItems(changeRequest: key).filter { if case .dismissed = $0.disposition { false } else { true } }
        let taken = Dictionary(active.flatMap { task in task.coveredAttentionIDs.map { ($0, task.id) } }, uniquingKeysWith: { first, _ in first })

        /// One piece of feedback: its thread or check, the inbox item that stands for it (if any).
        struct Feedback {
            var thread: ThreadKey?
            var check: CheckKey?
            var item: AttentionItem?
            var reason: AttentionReason
        }
        var feedback: [Feedback] = []
        var skipped = 0
        for thread in targets.threads {
            let item = items.filter { $0.thread == thread.key }.max { $0.updatedAt < $1.updatedAt }
            if item.map({ taken[$0.id] != nil }) == true || active.contains(where: { $0.covers(thread: thread.key) }) { skipped += 1; continue }
            feedback.append(Feedback(thread: thread.key, item: item, reason: item?.reason ?? .reviewComment))
        }
        for check in targets.checks {
            let item = items.filter { $0.check == check.key || ($0.reason == .ciFailed && $0.check?.id == check.key.id) }.max { $0.updatedAt < $1.updatedAt }
            if item.map({ taken[$0.id] != nil }) == true || active.contains(where: { $0.covers(check: check.key) }) { skipped += 1; continue }
            feedback.append(Feedback(check: check.key, item: item, reason: .ciFailed))
        }
        guard let main = feedback.first else {
            throw EngineError.invalidInput(skipped > 0
                ? "\(selection == nil ? "Every open thread and failing check" : "What you chose") already has its own task."
                : "Nothing to fix: this \(noun) has no unresolved review threads or failing checks.")
        }

        var attachments: [TaskAttachment] = []
        for extra in feedback.dropFirst() {
            let log = await captureLog(check: extra.check, snapshot: snapshot)
            let built = TriggerSnapshotBuilder.build(
                snapshot: snapshot, thread: extra.thread, check: extra.check, reason: extra.reason, eventType: nil, log: log, now: now
            )
            let id = extra.item?.id
                ?? extra.thread.map(FixAllFeedback.attachmentID(thread:))
                ?? extra.check.map(FixAllFeedback.attachmentID(check:))
                ?? UUID().uuidString
            attachments.append(TaskAttachment(
                attentionItemID: id, reason: extra.reason, thread: extra.thread, check: extra.check, attachedAt: now,
                headSHA: built.headSHA, quoted: built.quoted, anchor: built.anchor
            ))
        }
        let mainLog = await captureLog(check: main.check, snapshot: snapshot)
        let trigger = TriggerSnapshotBuilder.build(
            snapshot: snapshot, thread: main.thread, check: main.check, reason: main.reason, eventType: nil, log: mainLog, now: now
        )
        let origin = TaskOrigin(
            attentionItemID: main.item?.id, ruleID: nil, changeRequest: snapshot.summary.key, changeRequestRef: snapshot.summary.ref,
            title: snapshot.summary.title, webURL: snapshot.summary.webURL, thread: main.thread, check: main.check
        )
        let type: TaskType = targets.threads.isEmpty || main.thread == nil ? .investigateCI : .fixReview
        let createdAt = now
        // A choice that leaves out nothing but what other tasks already cover is still "all feedback": asking again
        // opens this task.
        let coversAll = selection.map { chosen in
            all.threads.allSatisfy { thread in
                chosen.contains(FixAllFeedback.attachmentID(thread: thread.key)) || active.contains { $0.covers(thread: thread.key) }
            } && all.checks.allSatisfy { check in
                chosen.contains(FixAllFeedback.attachmentID(check: check.key)) || active.contains { $0.covers(check: check.key) }
            }
        } ?? true
        let task = try await insertNewTask { id in
            MCTask(id: id, type: type, state: TaskStateMachine.initialState, createdAt: createdAt, origin: origin, trigger: trigger,
                   handoffCode: HandoffCode.generate(using: self.ids), attachments: attachments, coversAllFeedback: coversAll)
        }
        let threadCount = feedback.filter { $0.thread != nil }.count
        let checkCount = feedback.count - threadCount
        var message = "\(coversAll ? "Fix all feedback task" : "Task for the feedback you chose") created by you on \(origin.changeRequestRef.string): "
            + "\(threadCount) review thread\(threadCount == 1 ? "" : "s") and \(checkCount) failing check\(checkCount == 1 ? "" : "s")."
        if skipped > 0 {
            message += " \(skipped) item\(skipped == 1 ? " already has" : "s already have") a task of \(skipped == 1 ? "its" : "their") own and \(skipped == 1 ? "is" : "are") not included."
        }
        message += " Task ready to start, waiting for an agent to claim it."
        await recordActivity(task.id, actor: .user, kind: .created, message: message, to: task.state, data: ["fix_all": String(coversAll)])
        for id in task.coveredAttentionIDs where items.contains(where: { $0.id == id }) {
            try await database.linkAttention(id: id, taskID: task.id)
        }
        emit(.tasks(task.id))
        emit(.attention)
        await prepareCheckoutQuietly(task.id)
        return task.id
    }
}
