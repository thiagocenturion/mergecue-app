import Foundation

/// How MergeCue may work with coding agents on this Mac (Settings ▸ Agents ▸ "Agent integration"; access-modes
/// report §5.2). One global, engine-owned answer so a company can match its policy in one click. Independent of the
/// per-account write switch: a company without MCP may still allow replies from MergeCue.
public enum AgentIntegration: String, Codable, Sendable, CaseIterable, Hashable {
    /// Default. The bundled MCP server and copy-paste prompts.
    case mcp
    /// Self-contained prompts only: MergeCue never talks to an agent, every MCP call is refused.
    case promptsOnly = "prompts_only"
    /// No AI: the pull request inbox and boards only. AI actions, tasks and task-creating rules are hidden.
    case off

    public static let `default` = AgentIntegration.mcp

    /// Picker title.
    public var displayName: String {
        switch self {
        case .mcp: "MCP and prompts"
        case .promptsOnly: "Prompts only"
        case .off: "No AI"
        }
    }

    /// One plain sentence for Settings and onboarding.
    public var explanation: String {
        switch self {
        case .mcp:
            "Your coding agent picks up tasks through MergeCue's local MCP server, or you copy a prompt."
        case .promptsOnly:
            "You copy or open a self-contained prompt. MergeCue never connects to an agent, and its MCP server refuses every call."
        case .off:
            "MergeCue is a pull request inbox only. AI buttons, tasks and agent rules are hidden."
        }
    }

    /// Whether AI features (handoffs, tasks, AI review) are shown at all.
    public var allowsAI: Bool { self != .off }

    /// Whether the MCP server may serve agents.
    public var allowsMCP: Bool { self == .mcp }
}
