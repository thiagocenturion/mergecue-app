import Foundation
import MergeCueCore
import MergeCueRuntime
import Testing
@testable import MergeCueUI

/// Access-modes report §7: one app for every company policy. Each setup is checked through the real derivations the
/// screens use (primary actions, AI predicates, handoff mode, screens, approval routes), so a button that can't work
/// is never shown.
enum AccessSetup: CaseIterable, Sendable {
    /// Write tokens, writes on, MCP.
    case full
    /// Write tokens, writes on, prompts only.
    case promptsWithWrites
    /// Writes off (read-only policy), prompts only.
    case promptsReadOnly
    /// Any tokens, no AI.
    case noAI

    var integration: AgentIntegration {
        switch self {
        case .full: .mcp
        case .promptsWithWrites, .promptsReadOnly: .promptsOnly
        case .noAI: .off
        }
    }

    var writesOn: Bool { self == .full || self == .promptsWithWrites }
}

@MainActor
func makeModel(_ setup: AccessSetup) async -> AppModel {
    let model = await makeModel()
    await model.send(.setAgentIntegration(setup.integration))
    for account in model.state.accounts {
        await model.send(.setWritesEnabled(account.id, setup.writesOn))
    }
    return model
}

@MainActor
@Suite("Access modes matrix")
struct AccessModeMatrixTests {
    @Test("No primary action is AI under No AI; AI first otherwise", arguments: AccessSetup.allCases)
    func primaryActions(_ setup: AccessSetup) async throws {
        let model = await makeModel(setup)
        let rows = model.sections.all
        #expect(!rows.isEmpty)
        let items = model.state.attention
        if setup == .noAI {
            #expect(rows.allSatisfy { !$0.primaryAction.isAI })
            #expect(items.allSatisfy { !PopoverDerivation.primaryAction(for: $0, aiEnabled: false).isAI })
            // A review request becomes Approve (routed in the app or on the provider page).
            let review = try #require(items.first { $0.reason == .reviewRequested })
            #expect(PopoverDerivation.primaryAction(for: review, aiEnabled: false) == .approve(review.changeRequest))
            #expect(model.sections.inProgress.isEmpty, "tasks are hidden")
        } else {
            #expect(rows.contains { $0.primaryAction.isAI })
        }
    }

    @Test("AI predicates follow the integration", arguments: AccessSetup.allCases)
    func aiPredicates(_ setup: AccessSetup) async throws {
        let model = await makeModel(setup)
        let open = model.state.changeRequests.filter { $0.summary.state == .open }
        #expect(!open.isEmpty)
        let ai = setup != .noAI
        #expect(model.aiEnabled == ai)
        #expect(model.showsAIActions == ai)
        #expect(model.visibleScreens.contains(.tasks) == ai)
        if ai {
            #expect(open.contains { model.showsReviewWithAI($0.key) })
        } else {
            #expect(open.allSatisfy { !model.showsReviewWithAI($0.key) && !model.showsThreadAI($0.key) })
            #expect(open.allSatisfy { model.fixAllFeedbackSummary($0.key) == nil })
            for snapshot in open {
                let action = model.failingChecksAction(snapshot.key)
                #expect(action == nil || action == .showChecks)
            }
            // Review with AI falls back to the pull request itself (no dead end).
            let key = try #require(open.first?.key)
            model.startReview(key)
            #expect(model.reviewHandoff == nil)
        }
    }

    @Test("Handoff mode: only the prompt without MCP unless the integration is MCP", arguments: AccessSetup.allCases)
    func handoffModes(_ setup: AccessSetup) async throws {
        let model = await makeModel(setup)
        model.selectedAgentKind = .claudeCode
        #expect(model.promptMode(for: "task:x") == (setup == .full ? .mcp : .standalone))
        // "Prompts only" is a choice, not something to fix: no banner.
        #expect(model.mcpSetupHint(for: .codex) == (setup == .full ? .notSetUp : nil))
        #expect(model.mcpEnabled == (setup == .full))
        await model.send(.setAgentIntegration(.mcp))
        #expect(model.promptMode(for: "task:x") == .mcp)
    }

    @Test("The popover hands over the full prompt when MCP can't be used")
    func popoverHandoff() async throws {
        let recorder = EnvironmentRecorder()
        let model = await makeModel(recorder: recorder)
        await model.send(.setAgentIntegration(.promptsOnly))
        let record = try #require(model.state.tasks.first { $0.state == .waitingForAgent })
        #expect(model.title(of: .copyCommand(record.id)) == "Copy prompt")
        await model.perform(.copyCommand(record.id))
        #expect(recorder.copied.last == model.taskPrompt(record, mode: .standalone))
        #expect(recorder.copied.last?.contains(record.task.handoffCode ?? "none") == false, "no MCP command")
        await model.send(.setAgentIntegration(.mcp))
        #expect(model.title(of: .copyCommand(record.id)) == "Copy command")
    }

    @Test("Approve runs in the app only with writes on and a token that can write", arguments: AccessSetup.allCases)
    func approvalRoutes(_ setup: AccessSetup) async throws {
        let model = await makeModel(setup)
        let github = try #require(model.state.changeRequests.first { $0.key.kind == .github && $0.key.number == 318 }).key
        let gitlab = try #require(model.state.changeRequests.first { $0.key.kind == .gitlab && $0.key.number == 322 }).key
        #expect(model.approvalRoute(github)?.opensBrowser == !setup.writesOn)
        #expect(model.approvalRoute(gitlab)?.opensBrowser == true, "the preview GitLab token is read_api")
    }

    @Test("Choosing No AI leaves the Tasks screen and the Review with AI panel")
    func switchingOffLeavesAIScreens() async throws {
        let model = await makeModel()
        model.showScreen(.tasks)
        let key = try #require(model.state.changeRequests.first { $0.summary.state == .open }).key
        model.startReview(key)
        #expect(model.reviewHandoff != nil)
        await model.setAgentIntegration(.off)
        #expect(model.screen != .tasks)
        #expect(model.reviewHandoff == nil)
        model.showScreen(.tasks)
        #expect(model.screen == .inbox)
    }

    @Test("Copy under Prompts only and No AI never mentions MCP")
    func copyWithoutMCP() {
        for integration in [AgentIntegration.promptsOnly, .off] {
            let texts = [
                OnboardingCopy.agentStepSubtitle(integration),
                OnboardingCopy.welcomeSecondPoint(integration), OnboardingCopy.agentStatusLine(integration, verifiedAgents: []).text,
                FirstRunCoachCopy.title(integration), FirstRunCoachCopy.body(integration),
            ]
            #expect(texts.allSatisfy { !$0.contains("MCP") }, "\(integration)")
        }
        for integration in AgentIntegration.allCases {
            #expect(!integration.explanation.contains("\u{2014}"))
            #expect(!integration.displayName.isEmpty)
        }
        #expect(OnboardingCopy.agentStatusLine(.promptsOnly, verifiedAgents: []).ok)
        #expect(OnboardingCopy.agentStatusLine(.mcp, verifiedAgents: []).ok == false)
        #expect(OnboardingCopy.agentStatusLine(.mcp, verifiedAgents: ["Claude Code"]).text == "Claude Code connected")
        #expect(OnboardingCopy.welcomeSecondPoint(.off).contains("pull request"))
    }
}
