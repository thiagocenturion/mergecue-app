import Foundation
import MergeCueCore
import MergeCueIPC

// Agent integration (access-modes report §5.2) and license limits (D96). The engine enforces both, the UI only
// hides: every MCP call except `ping` is refused unless the integration is `mcp`; rules that create tasks are
// skipped when AI is off or the license has no rules; `claim_task` is refused when the license has no MCP task loop.

/// Pro features the app's license allows. Set by the app after each license check; in memory only, so a build
/// without licensing (or a test) never limits anything.
public struct EngineFeatureLimits: Sendable, Hashable, Codable {
    /// Rules fire (notify, create task, request execution).
    public var rules: Bool
    /// Agents may claim tasks over MCP (the live task loop). Reads and finishing an already claimed task stay allowed.
    public var mcpTaskLoop: Bool
    /// Most accounts that may be connected (nil: any number). Reconnecting an existing account is always allowed.
    public var maxAccounts: Int?

    public init(rules: Bool, mcpTaskLoop: Bool, maxAccounts: Int? = nil) {
        self.rules = rules
        self.mcpTaskLoop = mcpTaskLoop
        self.maxAccounts = maxAccounts
    }

    public static let unrestricted = EngineFeatureLimits(rules: true, mcpTaskLoop: true)

    /// Message when a new account is refused.
    public static let accountLimitMessage = "Connecting another account is part of MergeCue Pro. Free includes one account; "
        + "reconnecting the one you have still works. See Settings › License."
}

extension MergeCueEngine {
    /// One audit entry per client and window while MCP calls are refused.
    static let integrationDenialAuditWindow: TimeInterval = 300

    // MARK: Setting

    /// Settings ▸ Agents ▸ "Agent integration" (default `mcp`).
    public func agentIntegration() async -> AgentIntegration {
        (try? await database.setting(SettingsKey.agentIntegration, as: AgentIntegration.self)) ?? .default
    }

    /// Changes how MergeCue works with coding agents. Audited.
    public func setAgentIntegration(_ integration: AgentIntegration) async throws(EngineError) {
        try await uiCall {
            try await database.setSetting(SettingsKey.agentIntegration, integration)
            providerReadCache.removeAll()
            integrationDenialAudits.removeAll()
            await appendAudit(actor: "user", action: "set_agent_integration", target: integration.rawValue, outcome: .succeeded,
                              detail: integration.explanation)
        }
    }

    // MARK: License limits

    /// The license's limits (from the app; not persisted).
    public func currentFeatureLimits() -> EngineFeatureLimits { featureLimits }

    /// Applies the app's license limits. Audited when they change.
    public func setFeatureLimits(_ limits: EngineFeatureLimits) async {
        guard limits != featureLimits else { return }
        featureLimits = limits
        await appendAudit(actor: "system", action: "set_feature_limits", target: "license", outcome: .succeeded,
                          detail: "rules: \(limits.rules ? "on" : "off"), MCP task loop: \(limits.mcpTaskLoop ? "on" : "off"), accounts: \(limits.maxAccounts.map(String.init) ?? "any")")
    }

    // MARK: Enforcement

    /// Throws `agent_integration_disabled` for every MCP method but `ping` unless the integration is `mcp`, and for
    /// `claim_task` when the license has no MCP task loop. The first refusal per client and window is audited.
    func checkAgentIntegration(_ method: IPCMethod, client: IPCClientInfo) async throws(IPCError) {
        guard method != .ping else { return }
        let integration = await agentIntegration()
        if !integration.allowsMCP {
            await auditIntegrationDenial(method, client: client, integration: integration)
            throw Self.integrationDisabled(integration)
        }
        if method == .claimTask, !featureLimits.mcpTaskLoop {
            throw IPCError(
                code: .agentIntegrationDisabled,
                message: "Claiming tasks over MCP is part of MergeCue Pro and this Mac's trial has ended. "
                    + "Ask the owner to copy the task's prompt from MergeCue instead (Without MCP), or to upgrade in Settings › License.",
                data: ["reason": .string("license")]
            )
        }
    }

    static func integrationDisabled(_ integration: AgentIntegration) -> IPCError {
        IPCError(
            code: .agentIntegrationDisabled,
            message: "MergeCue's agent integration is set to “\(integration.displayName)” in MergeCue ▸ Settings ▸ Agents, "
                + "so its MCP server answers no calls. Do not retry; work from the prompt the owner gave you.",
            data: ["agent_integration": .string(integration.rawValue)]
        )
    }

    private func auditIntegrationDenial(_ method: IPCMethod, client: IPCClientInfo, integration: AgentIntegration) async {
        let key = Self.clientKey(client)
        if let last = integrationDenialAudits[key], now.timeIntervalSince(last) < Self.integrationDenialAuditWindow { return }
        integrationDenialAudits[key] = now
        await appendAudit(actor: "agent:\(key)", action: "mcp_call_refused", target: method.rawValue, outcome: .rejected,
                          detail: "Agent integration is \(integration.rawValue): MCP calls are refused.")
    }

    // MARK: Rules

    /// Whether `action` may fire under the current integration and license.
    func ruleActionAllowed(_ action: RuleAction) async -> Bool {
        guard featureLimits.rules else { return false }
        switch action {
        case .notify: return true
        case .createTask, .requestExecution: return await agentIntegration().allowsAI
        }
    }
}
