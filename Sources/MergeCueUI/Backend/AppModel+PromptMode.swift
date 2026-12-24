import Foundation
import MergeCueCore

/// Why a handoff shows the full prompt although the owner allows MCP (D130): the small banner under the agent picker.
public nonisolated enum MCPSetupHint: Sendable, Hashable {
    case notSetUp
    /// Set up with another copy of MergeCue.
    case otherCopy
    /// The agent's setup could not be read, or something else needs the owner.
    case needsCheck
    /// Handing tasks over MCP is part of Pro (D96).
    case needsPro

    public func message(agent: String) -> String {
        switch self {
        case .notSetUp: "MCP isn't set up for \(agent). With it, the agent reports back here on its own."
        case .otherCopy: "\(agent) is set up with another copy of MergeCue, so it can't report back here."
        case .needsCheck: "MergeCue couldn't check how \(agent) is set up, so it may not report back here."
        case .needsPro: "With MergeCue Pro, the agent reports back here on its own over MCP."
        }
    }

    public var actionTitle: String {
        switch self {
        case .notSetUp: "Set Up…"
        case .otherCopy: "Fix…"
        case .needsCheck: "Check…"
        case .needsPro: "See Pro…"
        }
    }
}

/// MCP or the full prompt is not a choice the owner makes on every handoff (D130): MCP when it is set up for the
/// agent, else the full prompt. One handoff can still switch to the full prompt.
extension AppModel {
    /// What stands between `kind` and an MCP handoff; nil when MCP works, or when the owner chose "Prompts only".
    func mcpSetupHint(for kind: AgentKind) -> MCPSetupHint? {
        guard mcpEnabled else { return nil }
        guard allows(.mcpTaskLoop) else { return .needsPro }
        guard let agent = state.agents.first(where: { $0.kind == kind }) else { return .notSetUp }
        return switch agent.mcpRegistration {
        case .registered: nil
        case .notRegistered: .notSetUp
        case .registeredElsewhere: .otherCopy
        case .unreadable, .needsAttention: .needsCheck
        }
    }

    /// Whether `kind` can take a handoff over MCP right now.
    func mcpReady(for kind: AgentKind) -> Bool {
        mcpEnabled && mcpSetupHint(for: kind) == nil
    }

    /// How a handoff reaches the agent. `subject` identifies the task, review or thread (`handoffSubject`).
    func promptMode(for subject: String, agent: AgentKind? = nil) -> AgentPromptMode {
        mcpReady(for: agent ?? effectiveAgentKind) && !fullPromptSubjects.contains(subject) ? .mcp : .standalone
    }

    func promptMode(for record: TaskRecord, agent: AgentKind? = nil) -> AgentPromptMode {
        promptMode(for: Self.handoffSubject(record), agent: agent)
    }

    /// "Copy full prompt instead" / "Use MCP instead" for one handoff. Remembered, so the answer can still be pasted
    /// after a restart; the oldest are forgotten.
    func useFullPrompt(_ on: Bool, for subject: String) {
        fullPromptSubjects.removeAll { $0 == subject }
        if on { fullPromptSubjects = Array((fullPromptSubjects + [subject]).suffix(100)) }
    }

    /// A review's task and the review of the same change request are one handoff.
    static func handoffSubject(_ record: TaskRecord) -> String {
        record.task.type == .review ? handoffSubject(review: record.task.origin.changeRequest) : "task:\(record.id.rawValue)"
    }

    static func handoffSubject(review key: ChangeRequestKey) -> String { "review:\(key.id)" }

    static func handoffSubject(thread key: ThreadKey) -> String { "thread:\(key.id)" }

    func performMCPSetupHint(_ hint: MCPSetupHint, agent: AgentKind) {
        switch hint {
        case .notSetUp, .needsCheck: showSettings(.agents)
        case .otherCopy: fixAgentRegistration(agent)
        case .needsPro: showSettings(.license)
        }
    }

    // MARK: Popover handoffs

    /// The agent a popover handoff goes to.
    private var popoverAgentKind: AgentKind { preferredAgent?.kind ?? effectiveAgentKind }

    /// "Copy command" with MCP, "Copy prompt" without.
    func copyHandoffTitle(_ id: TaskID) -> String {
        guard let record = task(id), promptMode(for: record, agent: popoverAgentKind) == .standalone else { return "Copy command" }
        return "Copy prompt"
    }

    /// A popover button's label: the action's own, except that copying says what is copied.
    func title(of action: PrimaryAction) -> String {
        if case .copyCommand(let id) = action { return copyHandoffTitle(id) }
        return action.title
    }

    /// Copies the task's handoff from the popover (button, ⌘↩): the MCP command, or the full prompt without MCP.
    func copyHandoff(_ id: TaskID) async {
        guard let record = task(id), promptMode(for: record, agent: popoverAgentKind) == .standalone else {
            await send(.copyHandoffCommand(id, agent: preferredAgent?.kind, prompt: mcpCommandOverride(for: id)))
            return
        }
        copyToPasteboard(taskPrompt(record, mode: .standalone), confirmation: Self.promptCopied(agent: preferredAgent?.kind.displayName ?? "your agent"))
    }

    /// Opens the task's handoff in `agent` from the popover.
    func openHandoff(_ record: TaskRecord, agent: AgentKind, directory: String) async {
        switch promptMode(for: record, agent: agent) {
        case .mcp:
            await send(.openInAgent(record.id, agent: agent, directory: directory, prompt: mcpCommandOverride(for: record.id)))
        case .standalone:
            await send(.openPromptInAgent(record.id, agent: agent, directory: directory, prompt: taskPrompt(record, mode: .standalone)))
        }
    }

    static func promptCopied(agent: String) -> String {
        "Prompt copied. Paste it into \(agent), then paste its answer into the task."
    }
}
