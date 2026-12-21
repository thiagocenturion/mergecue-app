import Foundation
import MergeCueCore
import Testing
@testable import MergeCueUI

/// D108: "Send Back with Notes…" in task review: the notes go with the task and into the regenerated prompt.
@Suite("Send back with notes in the app (D108)")
@MainActor
struct SendBackUITests {
    @Test func sendBackKeepsTheNotesAndWaitsForTheAgent() async throws {
        let model = await makeModel()
        let ready = try #require(model.state.task(in: .readyForReview))
        let result = await model.send(.rejectResult(ready.id, note: "Add a test for the empty cart."))
        #expect(result?.message?.contains("Sent back with your notes") == true)
        let record = try #require(model.task(ready.id))
        #expect(record.task.state == .waitingForAgent)
        #expect(record.task.ownerFeedback?.note == "Add a test for the empty cart.")
    }

    @Test func bothPromptModesCarryTheNotes() async throws {
        let model = await makeModel()
        let ready = try #require(model.state.task(in: .readyForReview))
        await model.send(.rejectResult(ready.id, note: "Keep the old function for one release."))
        let record = try #require(model.task(ready.id))
        let standalone = model.taskPrompt(record, mode: .standalone)
        #expect(standalone.contains(AgentPrompts.ownerFeedbackHeading))
        #expect(standalone.contains("> Keep the old function for one release."))
        let mcp = model.taskPrompt(record, mode: .mcp)
        #expect(mcp.contains("> Keep the old function for one release."))
        #expect(mcp.contains("owner_feedback"))
    }

    @Test func noNotesLeavesThePromptAlone() {
        #expect(AgentPrompts.appendingOwnerFeedback(nil, mode: .standalone, to: "Prompt") == "Prompt")
    }

    @Test func copyIsPlainAndHasNoEmDash() async throws {
        let model = await makeModel()
        let ready = try #require(model.state.task(in: .readyForReview))
        let text = SendBackCopy.explanation(ready.task, mcpEnabled: true)
        #expect(text.contains("nothing is written or posted"))
        for type in TaskType.allCases {
            #expect(!SendBackCopy.placeholder(type).contains("\u{2014}"))
        }
    }
}
