import Foundation
import MergeCueCore
import Testing
@testable import MergeCueUI

/// The owner's own prompts per scenario (D77).
@MainActor
struct PromptLibraryTests {
    @Test func theLatestPickIsPreselectedUnlessOneIsPinned() {
        var library = PromptLibrary()
        #expect(library.selected(for: .review) == nil)
        let strict = library.save(SavedPrompt(scenario: .review, name: "  Strict  ", body: "Be strict.", updatedAt: testNow))
        // Saving selects it for its scenario, and only there.
        #expect(library.selected(for: .review)?.id == strict.id)
        #expect(library.selected(for: .address) == nil)
        #expect(strict.name == "Strict")
        let quick = library.save(SavedPrompt(scenario: .review, name: "", body: "Quick look.", updatedAt: testNow))
        #expect(quick.name == "My prompt")
        #expect(library.selected(for: .review)?.id == quick.id)
        // Pinned wins over the latest pick.
        library.pin(strict.id, for: .review, true)
        library.use(nil, for: .review)
        #expect(library.selected(for: .review)?.id == strict.id)
        // MergeCue's own can be pinned too.
        library.pin(nil, for: .review, true)
        library.use(quick.id, for: .review)
        #expect(library.selected(for: .review) == nil)
        library.pin(nil, for: .review, false)
        #expect(library.selected(for: .review)?.id == quick.id)
    }

    @Test func deletingOrMovingAPromptForgetsItsOldScenario() {
        var library = PromptLibrary()
        var prompt = library.save(SavedPrompt(scenario: .address, name: "Fix", body: "Fix it.", updatedAt: testNow))
        library.pin(prompt.id, for: .address, true)
        prompt.scenario = .tests
        library.save(prompt)
        #expect(library.selected(for: .address) == nil)
        #expect(library.pinnedID(for: .address) == nil)
        #expect(library.selected(for: .tests)?.id == prompt.id)
        library.delete(prompt.id)
        #expect(library.prompts.isEmpty)
        #expect(library.selected(for: .tests) == nil)
    }

    @Test func templatesFillPlaceholdersSafelyAndPlaceTheContext() {
        let values = PromptTemplate.Values(title: "Fix \u{1B}[31mrefunds", url: "https://github.com/acme/api/pull/42", branch: "feature/x",
                                           number: "#42")
        let placed = PromptTemplate.fill("Look at {{number}} ({{title}}) on {{branch}}.\n\n{{context}}\n\nBe brief.", context: "CONTEXT", values: values)
        #expect(placed.hasPrefix("Look at #42 (Fix "))
        #expect(placed.contains("on feature/x."))
        #expect(placed.contains("CONTEXT\n\nBe brief."))
        #expect(!placed.contains("\u{1B}"))
        // Without {{context}}, the context comes first.
        #expect(PromptTemplate.fill("Be brief.", context: "CONTEXT", values: values) == "CONTEXT\n\nBe brief.")
    }

    @Test func aCustomPromptKeepsTheContextAndReplacesTheInstructions() async throws {
        let model = await makeModel()
        let theirs = try #require(model.reviewQueue.all.first?.snapshot)
        let builtIn = model.reviewPrompt(theirs, focus: .full, mode: .standalone)
        #expect(builtIn.contains(AgentPrompts.reviewInstruction(.full)))

        model.savePrompt(SavedPrompt(scenario: .review, name: "Security", body: "Only look for security issues in {{number}}.", updatedAt: testNow))
        let custom = model.reviewPrompt(theirs, focus: .full, mode: .standalone)
        #expect(!custom.contains(AgentPrompts.reviewInstruction(.full)))
        #expect(custom.hasSuffix("Only look for security issues in \(theirs.summary.providerKind.formattedNumber(theirs.summary.key.number))."))
        // The context MergeCue wrote is still there (title and link).
        #expect(custom.contains(theirs.summary.webURL.absoluteString))

        // With MCP, the MCP lead stays and the instruction is the owner's.
        let mcp = model.reviewPrompt(theirs, focus: .full, mode: .mcp)
        #expect(mcp.contains("using MergeCue MCP for its context."))
        #expect(mcp.hasSuffix("Only look for security issues in \(theirs.summary.providerKind.formattedNumber(theirs.summary.key.number))."))

        // Back to MergeCue's own.
        model.usePrompt(nil, for: .review)
        #expect(model.reviewPrompt(theirs, focus: .full, mode: .standalone) == builtIn)
    }

    @Test func taskCommandsKeepTheMCPProtocolAndAddTheOwnersText() async throws {
        let model = await makeModel()
        let record = try #require(model.state.tasks.first { $0.task.state == .waitingForAgent })
        let builtIn = model.taskPrompt(record, mode: .mcp)
        model.savePrompt(SavedPrompt(scenario: .address, name: "Small diffs", body: "Keep the diff small.", updatedAt: testNow))
        let custom = model.taskPrompt(record, mode: .mcp)
        #expect(custom.hasPrefix(builtIn))
        #expect(custom.hasSuffix("Keep the diff small."))
        #expect(model.mcpCommandOverride(for: record.id) == custom)
        // Without MCP the owner's text replaces the investigate instruction.
        let standalone = model.taskPrompt(record, mode: .standalone)
        #expect(!standalone.contains(AgentPrompts.investigateInstruction))
        #expect(standalone.hasSuffix("Keep the diff small."))
    }

    @Test func theLibraryIsSavedAndLoaded() async {
        let store = PreferenceStore.inMemory()
        var environment = EnvironmentRecorder().environment
        environment.preferences = store
        let model = AppModel(backend: MergeCuePreview.makeBackend(variant: .standard, now: testNow), environment: environment)
        let saved = model.savePrompt(SavedPrompt(scenario: .tests, name: "Edge cases", body: "Cover edge cases.", updatedAt: testNow))
        model.pinPrompt(saved.id, for: .tests, true)
        let reopened = AppModel(backend: MergeCuePreview.makeBackend(variant: .standard, now: testNow), environment: environment)
        #expect(reopened.promptLibrary.selected(for: .tests)?.name == "Edge cases")
        #expect(reopened.promptLibrary.pinnedID(for: .tests) == saved.id)
    }
}
