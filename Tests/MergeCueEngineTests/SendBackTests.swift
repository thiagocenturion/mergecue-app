import Foundation
import MergeCueCore
import MergeCueIPC
import MergeCueStore
import Testing
@testable import MergeCueEngine

/// D108: "Send Back with Notes". The notes travel with the task to the agent (get_task owner_feedback), redacted and
/// bounded, behind a fixed trusted instruction line; nothing is written to the provider.
@Suite("Send back with notes (D108)")
struct SendBackTests {
    @Test("The note becomes owner_feedback that get_task returns, with the earlier summary as untrusted data")
    func noteReachesTheAgent() async throws {
        let h = try await Harness.make(.init(writesEnabled: true))
        let task = try await h.submittedTask()
        let stored = try await h.engine.rejectResult(task.id, note: "  Keep the old API for one release. token ghp_abcdefghijklmnopqrstuvwxyz0123456789  ")
        #expect(stored.state == .waitingForAgent)
        let feedback = try #require(stored.ownerFeedback)
        #expect(feedback.note.hasPrefix("Keep the old API for one release."))
        #expect(!feedback.note.contains("ghp_abcdefghijklmnopqrstuvwxyz0123456789"), "secrets are redacted")
        #expect(feedback.previousSummary == "Added a backoff cap.")
        #expect(h.world.writes.isEmpty)
        #expect(try await h.task(task.id).ownerFeedback == feedback, "persisted")
        #expect(try await h.activities(task.id).last?.message.contains("Sent back to the agent with your notes") == true)

        let context = try await h.ok(GetTaskParams(taskID: task.id))
        #expect(context.ownerFeedback?.note == feedback.note)
        #expect(context.ownerFeedback?.previousSummary == "Added a backoff cap.")
        #expect(context.untrustedFields?.contains("owner_feedback.previous_summary") == true)
        // The trusted lines point at the field and never carry the note itself.
        let line = try #require(context.instructions.first { $0.contains("owner_feedback.note") })
        #expect(!line.contains("Keep the old API"))
        #expect(line.contains("never publish"))

        let json = String(decoding: try JSONEncoder().encode(context), as: UTF8.self)
        #expect(json.contains("\"owner_feedback\""))
        #expect(json.contains("\"previous_summary\""))
    }

    @Test("Sending back without a note clears older notes; no feedback means no instruction line")
    func noNoteClears() async throws {
        let h = try await Harness.make(.init(writesEnabled: true))
        let task = try await h.submittedTask()
        _ = try await h.engine.rejectResult(task.id, note: "First round")
        // Run the agent side again, then discard without a note.
        let claim = try await h.ok(ClaimTaskParams(taskID: task.id, agentName: "claude-code", expectedVersion: try await h.task(task.id).version))
        _ = try await h.ok(SubmitResultParams(taskID: task.id, leaseID: claim.leaseID, expectedVersion: claim.version,
                                              summary: "Second try.", noChangesReason: "Nothing to change."))
        let cleared = try await h.engine.rejectResult(task.id, note: "   ")
        #expect(cleared.ownerFeedback == nil)
        let context = try await h.ok(GetTaskParams(taskID: task.id))
        #expect(context.ownerFeedback == nil)
        #expect(!context.instructions.contains { $0.contains("owner_feedback") })
        #expect(try await h.activities(task.id).last?.message.contains("Result discarded by you") == true)
    }
}

@Suite("OwnerFeedback")
struct OwnerFeedbackTests {
    @Test func cleansBoundsAndDropsBlankNotes() {
        let at = Date(timeIntervalSince1970: 1_000)
        #expect(OwnerFeedback.make(note: nil, createdAt: at, previousSummary: nil) == nil)
        #expect(OwnerFeedback.make(note: " \n\u{0} ", createdAt: at, previousSummary: nil) == nil)
        let long = OwnerFeedback.make(note: String(repeating: "a", count: 9_000), createdAt: at, previousSummary: nil)
        #expect(long?.note.count == OwnerFeedback.maxCharacters)
        #expect(OwnerFeedback.make(note: "a\u{0}b", createdAt: at, previousSummary: nil)?.note == "ab")
    }

    @Test func olderTasksDecodeWithoutFeedback() async throws {
        let h = try await Harness.make()
        let task = try await h.submittedTask()
        var json = try JSONSerialization.jsonObject(with: try JSONEncoder().encode(task)) as? [String: Any] ?? [:]
        json.removeValue(forKey: "ownerFeedback")
        let decoded = try JSONDecoder().decode(MCTask.self, from: try JSONSerialization.data(withJSONObject: json))
        #expect(decoded.ownerFeedback == nil)
        #expect(decoded.id == task.id)
    }
}
