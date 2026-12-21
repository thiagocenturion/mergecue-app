import Foundation
import MergeCueCore
import SwiftUI

/// Snapshot entry points for "Fix all feedback" (D99) and the triage keys (N2). Preview data only.
extension MergeCuePreview {
    /// Adds a ready-for-review Fix all task to the first of your open pull requests with an unresolved reviewer
    /// thread, plus two more reviewer threads on it, so the result has one reply per thread and one left for you.
    public nonisolated static func addFixAllResult(_ state: inout AppState, now: Date) {
        guard let index = state.changeRequests.firstIndex(where: {
            $0.summary.state == .open && $0.summary.involvement.contains(.authored)
                && !FixAllFeedback.targets($0, viewerRemoteID: $0.key.account.remoteUserID).threads.isEmpty
        }) else { return }
        let base = state.changeRequests[index]
        let reviewer = FixAllFeedback.targets(base, viewerRemoteID: base.key.account.remoteUserID).threads[0].comments[0].author
        let extra: [(String, String, Int, String)] = [
            ("fixall-preview-2", "Sources/Refunds/RefundStore.swift", 41, "Can we call this `maxAttempts`? `retries` reads like a count of failures."),
            ("fixall-preview-3", "Sources/Refunds/RefundController.swift", 120, "Should a replayed request return 200 or 409 here?"),
        ]
        for (offset, item) in extra.enumerated() {
            let key = ThreadKey(changeRequest: base.key, remoteID: item.0, kind: .diffThread)
            let at = now.addingTimeInterval(Double(-40 + offset) * 60)
            state.changeRequests[index].threads.append(ReviewThread(
                key: key, anchor: DiffAnchor(path: item.1, line: item.2, side: .new), isResolved: false, isResolvable: true,
                comments: [ReviewComment(id: "\(item.0)-c1", author: reviewer, body: item.3, createdAt: at, kind: .comment)],
                lastActivityAt: at
            ))
        }
        let snapshot = state.changeRequests[index]
        let targets = FixAllFeedback.targets(snapshot, viewerRemoteID: snapshot.key.account.remoteUserID)
        let threads = targets.threads.map(\.key)
        let summary = snapshot.summary
        let id = TaskID.generate(avoiding: Set(state.tasks.map(\.id)))
        var task = MCTask(
            id: id, type: .fixReview, state: .readyForReview, version: 6, createdAt: now.addingTimeInterval(-50 * 60),
            updatedAt: now.addingTimeInterval(-4 * 60),
            origin: TaskOrigin(changeRequest: snapshot.key, changeRequestRef: summary.ref, title: summary.title, webURL: summary.webURL,
                               thread: threads.first),
            trigger: TaskTriggerSnapshot(capturedAt: now.addingTimeInterval(-50 * 60), headSHA: summary.headSHA,
                                         sourceBranch: summary.sourceBranch, targetBranch: summary.targetBranch),
            checkout: TaskCheckout(policy: .readOnly, sourceBranch: summary.sourceBranch, targetBranch: summary.targetBranch),
            agentLabel: "Claude Code", resultSummary: "Addressed the review threads in one change and answered each reviewer.",
            attachments: threads.dropFirst().map { TaskAttachment(attentionItemID: FixAllFeedback.attachmentID(thread: $0), reason: .reviewComment,
                                                                   thread: $0, attachedAt: now.addingTimeInterval(-50 * 60)) }
                + targets.checks.map { TaskAttachment(attentionItemID: FixAllFeedback.attachmentID(check: $0.key), reason: .ciFailed,
                                                      check: $0.key, attachedAt: now.addingTimeInterval(-50 * 60)) },
            coversAllFeedback: true
        )
        task.threadReplies = threads.map { thread in
            switch thread.remoteID {
            case "fixall-preview-2":
                ThreadReplyProposal(thread: thread, outcome: .addressed,
                                    reply: "Renamed to `maxAttempts` everywhere, including the config key. Kept a decoder fallback for the old name.")
            case "fixall-preview-3":
                ThreadReplyProposal(thread: thread, outcome: .needsHuman,
                                    reply: "Either works with the stored response. Leaving the status code to you.",
                                    reason: "Needs a product decision")
            default:
                ThreadReplyProposal(thread: thread, outcome: .addressed,
                                    reply: "Good catch. The key is now checked before `processor.refund`, so a retry after a timeout returns the stored response. Added a test for it.")
            }
        }
        state.tasks.append(TaskRecord(task: task, activities: [
            TaskActivity(id: "act_fixall_1", taskID: id, at: now.addingTimeInterval(-50 * 60), actor: .user, actorName: "mona-dev",
                         kind: .created, message: "Fix all feedback task created by you", toState: .waitingForAgent),
            TaskActivity(id: "act_fixall_2", taskID: id, at: now.addingTimeInterval(-4 * 60), actor: .agent, actorName: "Claude Code",
                         kind: .resultSubmitted, message: "Result submitted with one reply per thread", fromState: .working, toState: .readyForReview),
        ]))
    }

    /// The one-sheet approval of the preview's Fix all result (see `addFixAllResult`).
    public static func replyBatchSheet(model: AppModel) -> some View {
        let record = model.state.tasks.first { $0.task.coversAllFeedback }
        let batch = record.map { ReplyBatch.make($0, snapshot: model.snapshot($0.task.origin.changeRequest)) }
            ?? ReplyBatch(taskID: TaskID.generate(), title: "Approve replies", entries: [])
        model.replyBatch = batch
        return ReplyBatchSheet(model: model, batch: batch)
    }

    /// The `?` keyboard shortcut list.
    public static func triageCheatSheet(compact: Bool = false) -> some View {
        TriageCheatSheet(showsAI: true, compact: compact) {}
    }
}
