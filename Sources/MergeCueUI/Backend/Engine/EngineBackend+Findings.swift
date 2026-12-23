import Foundation
import MergeCueCore
import MergeCueEngine

// Review with AI findings (D101) and the owner's pasted answer (D102) → engine calls.

extension EngineBackend {
    func executeFindings(_ command: AppCommand) async throws -> AppCommandResult {
        let engine = runtime.engine
        switch command {
        case .submitOwnerResult(let id, let reply, let patch, let replies):
            let task = try await engine.submitOwnerResult(id, reply: reply, patch: patch, threadReplies: replies)
            return AppCommandResult(message: "Answer added to task \(task.id). Review it, then post or apply it from the task.", tone: .success)
        case .startReviewTask(let key):
            _ = try await engine.createReviewTask(for: key)
            return .none
        case .submitPastedFindings(let id, let text):
            let parsed: ReviewFindingsBlock.Parsed
            do {
                parsed = try ReviewFindingsBlock.parse(text)
            } catch {
                throw AppBackendError.invalidInput(error.errorDescription ?? "The findings could not be read.")
            }
            let task = try await engine.submitOwnerFindings(id, findings: parsed.findings, summary: parsed.summary)
            return AppCommandResult(message: Self.findingsMessage(task.findings.count), tone: .success)
        case .editFinding(let id, let findingID, let body):
            _ = try await engine.editFinding(id, findingID: findingID, body: body)
            return .none
        case .editReply(let id, let thread, let body):
            _ = try await engine.editReply(id, thread: thread, body: body)
            return .none
        case .setFindingDiscarded(let id, let findingID, let discarded):
            _ = try await engine.setFindingDiscarded(id, findingID: findingID, discarded: discarded)
            return AppCommandResult(message: discarded ? "Finding discarded. Nothing was posted." : "Finding restored as a draft.")
        case .requestFindingsPreview(let id, let findingIDs):
            return AppCommandResult(preview: Self.actionPreview(try await engine.previewFindings(id, findingIDs: findingIDs)))
        default:
            return .none
        }
    }

    /// A review task starts the agent read-only wherever it is opened from (side panel, Tasks, popover): it changes no
    /// code, and its prompt is about text other people wrote (M3).
    func opensReadOnly(_ id: TaskID) async throws -> Bool {
        try await runtime.engine.taskDetail(id).task.type == .review
    }

    nonisolated static func findingsMessage(_ count: Int) -> String {
        switch count {
        case 0: "The agent found nothing to comment on. Nothing was posted."
        case 1: "1 finding added as a draft comment. Nothing was posted."
        default: "\(count) findings added as draft comments. Nothing was posted."
        }
    }
}
