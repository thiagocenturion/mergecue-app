import Foundation
import MergeCueCore

extension MergeCueEngine {
    /// Longest reply the owner can write in place of the agent's (the same bound the agent's reply has).
    static let maxReplyLength = 65_536

    /// Replaces the reply a ready result would post on `thread` (nil: the task's own thread) with the owner's words
    /// (D136). The agent's text stays in the task's artifacts. Nothing is written remotely: the edited reply goes
    /// through the same preview and approval, and a preview made before the edit no longer works.
    @discardableResult
    public func editReply(_ id: TaskID, thread requested: ThreadKey? = nil, body: String) async throws(EngineError) -> MCTask {
        try await uiCall {
            let task = try await requireTask(id)
            guard task.state == .readyForReview else {
                throw EngineError.invalidTransition("The reply can be changed while the result is ready for you (it is \(task.state.displayName.lowercased())).")
            }
            guard let thread = try Self.coveredThread(requested, of: task), let current = task.proposedReply(for: thread) else {
                throw EngineError.unsupported("The agent did not propose a reply for this thread.")
            }
            let text = SecretRedactor.redact(InvisibleText.sanitized(body).text.trimmingCharacters(in: .whitespacesAndNewlines))
            guard !text.isEmpty else { throw EngineError.invalidInput("Write a reply first.") }
            guard text.unicodeScalars.count <= Self.maxReplyLength else {
                throw EngineError.invalidInput("A reply can be at most \(Self.maxReplyLength) characters.")
            }
            let settled = TaskActivity.sinceLatestResult(try await database.activities(task: id))
                .compactMap { $0.data["performed_target"] }
            guard !settled.contains(Self.actionTarget(.postReply, thread: thread)) else {
                throw EngineError.invalidInput("This reply is already posted.")
            }
            guard text != current else { return task }
            let updated = try await persistUpdate(task) { task in
                if let index = task.threadReplies.firstIndex(where: { $0.thread == thread }) {
                    task.threadReplies[index].reply = text
                } else {
                    task.proposedReply = text
                }
            }
            forgetPreviews(for: id)
            return updated
        }
    }
}
