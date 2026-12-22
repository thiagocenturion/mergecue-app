import Foundation
import MergeCueCore
import MergeCueIPC
import Testing
@testable import MergeCueEngine

/// The owner edits the agent's proposed reply before it is posted (D136).
@Suite("Editing the proposed reply")
struct ReplyEditTests {
    @Test("the edit is what the preview shows and what is posted; the agent's text stays in the history")
    func editedReplyIsPosted() async throws {
        let h = try await Harness.make(.init(writesEnabled: true))
        let task = try await h.submittedTask(reply: "Thanks, fixed.")
        let before = try await h.engine.previewAction(task.id, .postReply)
        let edited = try await h.engine.editReply(task.id, body: "  Fixed in the last commit, thanks Roman.\n")
        #expect(edited.proposedReply == "Fixed in the last commit, thanks Roman.")
        #expect(edited.state == .readyForReview && edited.version == task.version + 1)
        #expect(h.world.writes.isEmpty)
        // The preview made before the edit no longer posts anything.
        await #expect(throws: EngineError.previewExpired) {
            try await h.engine.perform(previewID: before.id, approval: PreviewApproval(fingerprint: before.fingerprint))
        }
        let preview = try await h.engine.previewAction(task.id, .postReply)
        #expect(preview.body == "Fixed in the last commit, thanks Roman.")
        _ = try await h.engine.perform(previewID: preview.id, approval: PreviewApproval(fingerprint: preview.fingerprint))
        #expect(h.world.writes.map(\.body) == ["Fixed in the last commit, thanks Roman."])
        let artifacts = try await h.db.artifacts(task: task.id).filter { $0.kind == .proposedReply }
        #expect(artifacts.map(\.content) == ["Thanks, fixed."])
    }

    @Test("a secret is redacted, an empty reply and other threads are refused, and so is a task that isn't ready")
    func refusals() async throws {
        let h = try await Harness.make(.init(writesEnabled: true))
        let task = try await h.submittedTask(reply: "Thanks, fixed.")
        await #expect(throws: EngineError.self) { try await h.engine.editReply(task.id, body: " \n ") }
        await #expect(throws: EngineError.self) { try await h.engine.editReply(task.id, thread: ThreadKey(changeRequest: Fixture.cr(), remoteID: "other", kind: .diffThread), body: "Hi") }
        await #expect(throws: EngineError.self) {
            try await h.engine.editReply(task.id, body: String(repeating: "a", count: MergeCueEngine.maxReplyLength + 1))
        }
        let token = "ghp_" + String(repeating: "a1B2", count: 9)
        let redacted = try await h.engine.editReply(task.id, body: "Use \(token) to test")
        #expect(redacted.proposedReply?.contains(token) == false)
        _ = try await h.engine.rejectResult(task.id)
        await #expect(throws: EngineError.self) { try await h.engine.editReply(task.id, body: "Too late") }
        #expect(h.world.writes.isEmpty)
    }

    @Test("a Fix all result edits one thread's reply and leaves the others, until it is posted")
    func oneOfSeveral() async throws {
        let h = try await FixAllFeedbackTests.harness()
        let task = try await FixAllFeedbackTests.submitted(h, replies: [
            ThreadReplyDTO(threadID: Fixture.thread().shortID, outcome: .addressed, reply: "Capped the backoff."),
            ThreadReplyDTO(threadID: FixAllFeedbackTests.second.shortID, outcome: .declined, reply: "Kept the name.", reason: "Public API"),
        ])
        let edited = try await h.engine.editReply(task.id, thread: FixAllFeedbackTests.second, body: "Kept it: the API uses this name.")
        #expect(edited.threadReplies.map(\.reply) == ["Capped the backoff.", "Kept it: the API uses this name."])
        #expect(edited.threadReplies.last?.outcome == .declined && edited.threadReplies.last?.reason == "Public API")
        let preview = try await h.engine.previewAction(task.id, .postReply, thread: FixAllFeedbackTests.second)
        #expect(preview.body == "Kept it: the API uses this name.")
        _ = try await h.engine.perform(previewID: preview.id, approval: PreviewApproval(fingerprint: preview.fingerprint))
        await #expect(throws: EngineError.self) {
            try await h.engine.editReply(task.id, thread: FixAllFeedbackTests.second, body: "Again")
        }
    }
}
