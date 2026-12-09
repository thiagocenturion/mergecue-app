import Foundation
import MergeCueCore
@testable import MergeCueUI
import Testing

@MainActor
@Suite("Custom instructions and prompt edits (D70)")
struct PromptCustomizationTests {
    private static let instructions = "Use my swift-review skill.\nKeep findings short."
    private static let section = AgentPrompts.customInstructionsHeading + "\n" + instructions

    @Test func customInstructionsAreTheirOwnLabeledSectionAtTheEnd() {
        #expect(AgentPrompts.appendingCustomInstructions("", to: "Prompt.") == "Prompt.")
        #expect(AgentPrompts.appendingCustomInstructions(" \n\t ", to: "Prompt.") == "Prompt.")
        #expect(AgentPrompts.appendingCustomInstructions("  \(Self.instructions)\n\n", to: "Prompt.") == "Prompt.\n\n" + Self.section)
        // NUL would make Open refuse the prompt; long text is bounded.
        #expect(AgentPrompts.appendingCustomInstructions("a\u{0}b", to: "P") == "P\n\n\(AgentPrompts.customInstructionsHeading)\nab")
        let long = AgentPrompts.appendingCustomInstructions(String(repeating: "x", count: 9_000), to: "P")
        #expect(long.count < "P\n\n".count + AgentPrompts.customInstructionsHeading.count + 1 + AgentPrompts.maxCustomInstructionsCharacters + 1)
        #expect(!AgentPrompts.customInstructionsHeading.contains("—"))
    }

    @Test func customInstructionsEndEveryPromptAndPersist() async throws {
        let model = await makeModel()
        #expect(model.agentCustomInstructions.isEmpty)
        let record = try #require(model.state.tasks.first { $0.task.state == .waitingForAgent })
        let key = try #require(model.state.attention(.github, number: 318, reason: .reviewRequested)?.changeRequest)
        let snapshot = try #require(model.snapshot(key))
        func prompts() -> [String] {
            AgentPromptMode.allCases.flatMap { mode in
                [model.taskPrompt(record, mode: mode), model.reviewPrompt(snapshot, focus: .full, mode: mode)]
            }
        }
        let plain = prompts()
        for prompt in plain { #expect(!prompt.contains(AgentPrompts.customInstructionsHeading)) }
        #expect(model.mcpCommandOverride(for: record.id) == nil)

        model.agentCustomInstructions = Self.instructions
        #expect(model.environment.preferences.load(UIPreferenceKeys.agentCustomInstructions) == Self.instructions)
        for (prompt, before) in zip(prompts(), plain) { #expect(prompt == before + "\n\n" + Self.section) }
        // Without the pull request's details too.
        model.agentPromptIncludesDetails = false
        #expect(model.reviewPrompt(snapshot, focus: .full, mode: .standalone).hasSuffix(Self.section))
        #expect(model.taskPrompt(record, mode: .standalone).hasSuffix(Self.section))

        // A new launch reads them back; clearing them stores nothing.
        let relaunched = AppModel(backend: MergeCuePreview.makeBackend(variant: .standard, now: testNow), initialState: model.state,
                                  environment: model.environment)
        #expect(relaunched.agentCustomInstructions == Self.instructions)
        relaunched.agentCustomInstructions = ""
        #expect(model.environment.preferences.load(UIPreferenceKeys.agentCustomInstructions) == nil)
    }

    @Test func copyCommandOutsideThePanelCarriesTheInstructions() async throws {
        let recorder = EnvironmentRecorder()
        let model = await makeModel(recorder: recorder)
        let record = try #require(model.state.tasks.first { $0.task.state == .waitingForAgent })
        model.agentCustomInstructions = Self.instructions
        let override = try #require(model.mcpCommandOverride(for: record.id))
        #expect(override == HandoffText.command(for: record.id, handoffCode: record.task.handoffCode) + "\n\n" + Self.section)

        await model.perform(.copyCommand(record.id))
        #expect(recorder.copied.last == override)
    }

    @Test func anEditBelongsToOneTargetModeAndDetailsChoice() {
        var draft = PromptDraft()
        let generated = "Generated prompt."
        #expect(draft.resolved(generated: generated, key: "a") == generated)
        #expect(!draft.isEdited(key: "a"))

        draft.edit("Edited prompt.", generated: generated, key: "a")
        #expect(draft.isEdited(key: "a"))
        #expect(draft.resolved(generated: generated, key: "a") == "Edited prompt.")
        // Another target, mode or details choice shows the generated prompt again.
        #expect(!draft.isEdited(key: "b"))
        #expect(draft.resolved(generated: "Other.", key: "b") == "Other.")

        // Typing the generated text back is no edit; Reset drops the edit.
        draft.edit(generated, generated: generated, key: "a")
        #expect(!draft.isEdited(key: "a"))
        draft.edit("Edited again.", generated: generated, key: "a")
        draft.reset()
        #expect(draft.resolved(generated: generated, key: "a") == generated)
        #expect(draft == PromptDraft())
    }
}
