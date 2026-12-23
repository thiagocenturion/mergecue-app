import Foundation
import MergeCueCore
import SwiftUI

/// Snapshot entry points for Review with AI findings (D101) and the owner's pasted answer (D102). Preview data
/// only.
extension MergeCuePreview {
    /// The GitHub pull request someone asked you to review, as the review scenes use it.
    public nonisolated static func reviewedChangeRequest(_ state: AppState) -> ChangeRequestKey? {
        state.attention.first { $0.reason == .reviewRequested && $0.providerKind == .github }?.changeRequest
    }

    /// Adds a Review with AI task to the review-requested GitHub pull request: `ready_for_review` with three draft
    /// findings, or none when the review is `clean` (or `waiting_for_agent` with none when `ready` is false).
    public nonisolated static func addReviewTask(_ state: inout AppState, now: Date, ready: Bool = true, clean: Bool = false) {
        guard let key = reviewedChangeRequest(state), let snapshot = state.changeRequests.first(where: { $0.key == key }) else { return }
        let summary = snapshot.summary
        let id = TaskID(rawValue: "mc_rv1ew1") ?? TaskID.generate()
        let path = snapshot.changedFiles.first?.path ?? "Sources/App/RetryPolicy.swift"
        let hunk = """
            @@ -38 +38 @@
                 func delay(forAttempt attempt: Int) -> Duration {
            -        .seconds(pow(2, attempt))
            +        let base = pow(2, Double(attempt))
            +        return .seconds(base + jitter.next())
                 }
            """
        let findings: [ReviewFinding] = ready && !clean ? [
            ReviewFinding(id: "fnd_preview001", path: path, line: 40, severity: .blocking,
                          body: "The delay grows without a cap: after 12 attempts this waits more than an hour. Clamp it to `maxDelay`.",
                          headSHA: summary.headSHA, diffHunk: hunk, reportedBy: .agent, createdAt: now),
            ReviewFinding(id: "fnd_preview002", path: path, line: 39, severity: .question,
                          body: "Is `jitter` shared between requests? If so it needs to be thread-safe.",
                          headSHA: summary.headSHA, diffHunk: hunk, reportedBy: .agent, createdAt: now),
            ReviewFinding(id: "fnd_preview003", path: path, line: 38, severity: .nit, body: "`attempt` could be named `retryCount` to match the rest of the file.",
                          editedBody: "Nit: `retryCount` would match the rest of the file.", headSHA: summary.headSHA, diffHunk: hunk,
                          reportedBy: .agent, createdAt: now),
        ] : []
        var task = MCTask(
            id: id, type: .review, state: ready ? .readyForReview : .waitingForAgent, version: ready ? 5 : 1,
            createdAt: now.addingTimeInterval(-1_800), updatedAt: now.addingTimeInterval(-120),
            origin: TaskOrigin(changeRequest: key, changeRequestRef: summary.ref, title: summary.title, webURL: summary.webURL),
            trigger: TaskTriggerSnapshot(capturedAt: now.addingTimeInterval(-1_800), headSHA: summary.headSHA,
                                         sourceBranch: summary.sourceBranch, targetBranch: summary.targetBranch),
            agentLabel: ready ? "Claude Code" : nil, handoffCode: "K7Q2M9XD", findings: findings
        )
        if ready {
            task.resultSummary = clean ? "The dark-mode colors and the contrast fix look right. Nothing to change."
                : "Solid change overall. One real problem: the retry delay has no upper bound."
        }
        state.tasks.append(TaskRecord(task: task, activities: [
            TaskActivity(id: "act_rv_1", taskID: id, at: task.createdAt, actor: .user, kind: .created,
                         message: "Review with AI task created by you", toState: .waitingForAgent),
        ]))
    }

    /// "Paste findings" for the review task `addReviewTask(ready: false)` adds, filled with an agent's answer.
    public static func pasteFindingsSheet(model: AppModel) -> some View {
        let record = model.state.tasks.first { $0.task.type == .review } ?? model.state.tasks[0]
        return PasteFindingsSheet(model: model, record: record, dismiss: {})
    }

    /// "Paste the agent's answer" for the first task waiting for an agent.
    public static func pasteAnswerSheet(model: AppModel) -> some View {
        let record = model.state.tasks.first { $0.state == .waitingForAgent && $0.task.type != .review } ?? model.state.tasks[0]
        return PasteAnswerSheet(model: model, record: record, dismiss: {})
    }
}
