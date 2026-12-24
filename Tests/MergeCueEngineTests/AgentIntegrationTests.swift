import Foundation
import MergeCueCore
import MergeCueIPC
import MergeCueStore
import Testing
@testable import MergeCueEngine

/// Access modes (AM1, AM3): the engine-owned agent integration refuses MCP unless `mcp`, skips task rules under
/// `off`; license limits (D96) refuse claims, rules and extra accounts; learned write denials (AM4).
@Suite("Agent integration and license limits")
struct AgentIntegrationTests {
    @Test("Default is MCP; the setting persists, is audited and appears in the snapshot")
    func settingPersists() async throws {
        let h = try await Harness.make()
        #expect(await h.engine.agentIntegration() == .mcp)
        for integration in AgentIntegration.allCases {
            try await h.engine.setAgentIntegration(integration)
            #expect(await h.engine.agentIntegration() == integration)
            #expect(try await h.engine.snapshot().agentIntegration == integration)
        }
        let audit = try await h.db.auditEntries(limit: 50).filter { $0.action == "set_agent_integration" }
        #expect(Set(audit.map(\.target)) == Set(AgentIntegration.allCases.map(\.rawValue)))
    }

    @Test("MCP calls are refused with agent_integration_disabled unless the integration is MCP", arguments: AgentIntegration.allCases)
    func mcpRefusedUnlessMCP(_ integration: AgentIntegration) async throws {
        let h = try await Harness.make()
        let task = try await h.engine.createTask(fromAttention: h.threadItemID)
        try await h.engine.setAgentIntegration(integration)
        let codes = [
            await h.errorCode(GetTaskParams(taskID: task.id)),
            await h.errorCode(ListAttentionParams()),
            await h.errorCode(ClaimTaskParams(taskID: task.id, agentName: "claude-code", expectedVersion: task.version)),
        ]
        if integration == .mcp {
            #expect(codes.allSatisfy { $0 == nil })
        } else {
            #expect(codes.allSatisfy { $0 == .agentIntegrationDisabled })
            guard case .failure(let error) = await h.call(GetTaskParams(taskID: task.id)) else {
                Issue.record("get_task was served")
                return
            }
            #expect(error.message.contains("Settings ▸ Agents"))
            #expect(!error.message.contains("\u{2014}"))
            // Ping still answers, so agents can tell the app is running.
            #expect(try await h.ok(PingParams()).appVersion == "1.2.3-test")
            // Refusals are audited once per client window, not per call.
            let refusals = try await h.db.auditEntries(limit: 100).filter { $0.action == "mcp_call_refused" }
            #expect(refusals.count == 1)
            #expect(try await h.task(task.id).state == .waitingForAgent)
        }
    }

    private func activeRule(_ h: Harness, _ action: RuleAction) async throws -> Rule {
        try await h.engine.saveRule(Rule(
            id: "", name: "Rule \(action.name)", isActive: true, origin: .user, eventTypes: [.reviewComment],
            action: action, maxFiresPerHour: 10, createdAt: Fixture.start
        ))
    }

    @Test("No AI: rules that create tasks don't fire; notify rules still do")
    func noAIRulesSkipTasks() async throws {
        let h = try await Harness.make()
        let create = try await activeRule(h, .createTask(.fixReview))
        let execute = try await activeRule(h, .requestExecution(.fixReview))
        let notify = try await activeRule(h, .notify)
        try await h.engine.setAgentIntegration(.off)
        await h.engine.handleNewEvents([Fixture.event()])
        #expect(try await h.db.tasks(states: nil).isEmpty)
        #expect(try await h.db.ruleFiringCount(ruleID: create.id, since: .distantPast) == 0)
        #expect(try await h.db.ruleFiringCount(ruleID: execute.id, since: .distantPast) == 0)
        #expect(try await h.db.ruleFiringCount(ruleID: notify.id, since: .distantPast) == 1)

        // Prompts only still creates tasks (they wait for a prompt).
        try await h.engine.setAgentIntegration(.promptsOnly)
        await h.engine.handleNewEvents([Fixture.event(version: "2")])
        #expect(try await h.db.tasks(states: nil).count == 1)
    }

    @Test("License limits: no rules fire, claim_task is refused, reads still work")
    func licenseLimits() async throws {
        let h = try await Harness.make()
        let rule = try await activeRule(h, .notify)
        let task = try await h.engine.createTask(fromAttention: h.threadItemID)
        await h.engine.setFeatureLimits(EngineFeatureLimits(rules: false, mcpTaskLoop: false, maxAccounts: 1))
        await h.engine.handleNewEvents([Fixture.event()])
        #expect(try await h.db.ruleFiringCount(ruleID: rule.id, since: .distantPast) == 0)
        guard case .failure(let error) = await h.call(ClaimTaskParams(taskID: task.id, agentName: "codex", expectedVersion: task.version)) else {
            Issue.record("claim_task was served")
            return
        }
        #expect(error.code == .agentIntegrationDisabled)
        #expect(error.message.contains("full prompt"))
        #expect(try await h.ok(GetTaskParams(taskID: task.id)).taskID == task.id)
        #expect(try await h.db.auditEntries(limit: 50).contains { $0.action == "set_feature_limits" })

        await h.engine.setFeatureLimits(.unrestricted)
        #expect(await h.errorCode(ClaimTaskParams(taskID: task.id, agentName: "codex", expectedVersion: task.version)) == nil)
    }

    @Test("License account limit: a new account is refused, reconnecting the existing one works")
    func accountLimit() async throws {
        let h = try await Harness.make()
        await h.engine.setFeatureLimits(EngineFeatureLimits(rules: true, mcpTaskLoop: true, maxAccounts: 1))
        h.world.state.update {
            $0.users["gitlab"] = ProviderUser(remoteID: "2002", username: "mona", grantedScopes: ["read_api"])
            $0.users["github"] = ProviderUser(remoteID: Fixture.github.remoteUserID, username: "octo", grantedScopes: ["repo"])
        }
        await #expect(throws: EngineError.self) {
            try await h.engine.connectAccount(AccountConnectionRequest(
                instance: .gitlabCom, method: .personalAccessToken, credential: .bearer("glpat-secretsecretsecret1234")))
        }
        #expect(try await h.db.account(Fixture.gitlab) == nil)
        #expect(try h.credentials.load(for: Fixture.gitlab) == nil)
        let again = try await h.engine.connectAccount(AccountConnectionRequest(
            instance: .githubCom, method: .personalAccessToken, credential: .bearer("ghp_secretsecretsecretsecret12345")))
        #expect(again.id == Fixture.github)
    }

    @Test("A bot identity is remembered on the account")
    func botIdentity() async throws {
        let h = try await Harness.make()
        h.world.state.update { $0.users["gitlab"] = ProviderUser(remoteID: "2002", username: "group_12_bot_ab", isBot: true) }
        let account = try await h.engine.connectAccount(AccountConnectionRequest(
            instance: .gitlabCom, method: .personalAccessToken, credential: .bearer("glpat-secretsecretsecret1234")))
        #expect(account.signedInAsBot == true)
    }

    // MARK: Learned write denials (AM4)

    @Test("A token-level 403 on approve is learned: the next approval opens the provider; reconnect clears it")
    func tokenLevelDenialIsLearned() async throws {
        let h = try await Harness.make(.init(writesEnabled: true))
        #expect(await h.engine.canApproveInApp(Fixture.cr()))
        h.world.state.update { $0.writeError = .forbidden(missingScope: nil, message: "Resource not accessible by personal access token") }
        await #expect(throws: EngineError.self) { try await h.engine.approveChangeRequest(Fixture.cr()) }
        let account = try #require(try await h.db.account(Fixture.github))
        #expect(account.deniedWrites?[.approve] == "Pull requests: Read and write")
        #expect(await h.engine.canApproveInApp(Fixture.cr()) == false)
        let state = try #require(try await h.engine.accountStates().first { $0.id == Fixture.github })
        #expect(state.capabilities.support(for: .approve) == .requiresWriteAccess(scope: "Pull requests: Read and write"))
        #expect(try await h.db.auditEntries(limit: 50).contains { $0.action == "learn_write_denial" })

        h.world.state.update { $0.users["github"] = ProviderUser(remoteID: Fixture.github.remoteUserID, username: "octo", grantedScopes: ["repo"]) }
        let reconnected = try await h.engine.connectAccount(AccountConnectionRequest(
            instance: .githubCom, method: .personalAccessToken, credential: .bearer("ghp_secretsecretsecretsecret12345")))
        #expect(reconnected.deniedWrites == nil)
        #expect(reconnected.writesEnabled)
        h.world.state.update { $0.writeError = nil }
        #expect(await h.engine.canApproveInApp(Fixture.cr()))
    }

    @Test("A role-level 403 (no scope or permission named) is not learned")
    func roleLevelDenialIsNotLearned() async throws {
        let h = try await Harness.make(.init(writesEnabled: true))
        h.world.state.update { $0.writeError = .forbidden(missingScope: nil, message: "You must be a maintainer to approve.") }
        await #expect(throws: EngineError.self) { try await h.engine.approveChangeRequest(Fixture.cr()) }
        #expect(try await h.db.account(Fixture.github)?.deniedWrites == nil)
        #expect(await h.engine.canApproveInApp(Fixture.cr()))
    }

    @Test("A token-level 403 on a reply is learned too: the next reply preview can't be approved in the app")
    func replyDenialBlocksTheNextPreview() async throws {
        let h = try await Harness.make(.init(writesEnabled: true))
        let task = try await h.submittedTask()
        h.world.state.update { $0.writeError = .forbidden(missingScope: nil, message: "Resource not accessible by personal access token") }
        let preview = try await h.engine.previewAction(task.id, .postReply)
        #expect(preview.canApprove)
        _ = try await h.engine.perform(previewID: preview.id, approval: PreviewApproval(fingerprint: preview.fingerprint))
        let account = try #require(try await h.db.account(Fixture.github))
        #expect(account.deniedWrites?[.createReply] != nil)
        #expect(account.deniedWrites?[.approve] == nil, "only the refused write is learned")
        h.world.state.update { $0.writeError = nil }
        let next = try await h.engine.previewAction(task.id, .postReply)
        #expect(next.canApprove == false)
        #expect(next.blockedReason?.isEmpty == false)
        #expect(h.world.writes.isEmpty)
    }

    @Test("A missing-scope 403 names the scope")
    func missingScopeIsLearned() async throws {
        let h = try await Harness.make(.init(writesEnabled: true))
        h.world.state.update { $0.writeError = .forbidden(missingScope: "api", message: "insufficient_scope") }
        await #expect(throws: EngineError.self) { try await h.engine.approveChangeRequest(Fixture.cr()) }
        #expect(try await h.db.account(Fixture.github)?.deniedWrites?[.approve] == "api")
    }
}
