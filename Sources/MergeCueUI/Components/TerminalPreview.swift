import MergeCueCore
import SwiftUI

/// A terminal-style illustration of what to run. Not live output: it lists only context MergeCue really has.
struct TerminalPreview: View {
    let model: AppModel
    let target: HandoffTarget
    var agent: AgentKind
    var prompt: String

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 7) {
                ForEach([0xFF5F57, 0xFEBC2E, 0x28C840], id: \.self) { Circle().fill(Color(hex: UInt32($0))).frame(width: 11, height: 11) }
                Spacer()
                Text(agent.shortName)
                    .scaledFont(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color(hex: 0xC9D1E0))
                Spacer()
                Color.clear.frame(width: 47, height: 1)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
            .frame(minHeight: 34)
            .background(Color.black.opacity(0.25))
            VStack(alignment: .leading, spacing: 4) {
                line("> ", firstSentence, prompt: true)
                    .padding(.bottom, 8)
                ForEach(Array(comments.enumerated()), id: \.offset) { comment($0.element) }
                HStack(spacing: 6) {
                    Text(">").foregroundStyle(Theme.cyan)
                    Rectangle().fill(Color(hex: 0xE6EAF2)).frame(width: 8, height: 15)
                }
                .padding(.top, 10)
            }
            .scaledFont(.system(size: 11.5, design: .monospaced))
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        // A dark terminal on glass: the tint keeps its light text readable in light mode too.
        .background(Theme.terminalBackground.opacity(0.82))
        .clipShape(SmoothRect())
        .glassCard()
        .help("Illustration of the handoff, not live output from your agent.")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Preview of the handoff in \(agent.shortName). Illustration, not live output.")
    }

    /// The commented lines under the command.
    private var comments: [String] {
        switch target {
        case .task(let record):
            let ready = Presentation.handoffContext(record, state: model.state).filter { $0.status == .ready }.map { "- \($0.title)" }
            if model.agentPromptMode == .mcp {
                return ["MergeCue has prepared the context", "for this task, including:"] + ready
                    + ["", "The agent will start working", "after you run this command."]
            }
            if !model.agentPromptIncludesDetails {
                return ["The prompt points the agent", "at the \(record.task.origin.providerKind.changeRequestNoun). It reads", "the details with its own access.",
                        "", "Mark the task done", "when the agent finishes."]
            }
            return ["The prompt carries the context", "itself, including:"] + ready + ["", "Mark the task done", "when the agent finishes."]
        case .review(_, let focus):
            let points = switch focus {
            case .full: ["- business logic gaps", "- edge cases and performance", "- codebase parity and nits"]
            case .conventions: ["- code and design patterns", "- architecture and naming", "- nits"]
            case .logic: ["- bugs and logic gaps", "- edge cases", "- performance"]
            }
            return ["The agent reviews the changes for:"] + points + ["", "Findings only. Nothing is", "changed or published."]
        case .thread(_, _, let goal):
            let points = switch goal {
            case .address: ["- reads the thread and its code", "- makes the change it asks for", "- runs the relevant tests"]
            case .tests: ["- reads the thread and its code", "- writes focused tests", "- runs them"]
            }
            return ["The agent works in your checkout:"] + points + ["", "Nothing is committed,", "pushed or posted."]
        }
    }

    private var firstSentence: String {
        let first = prompt.split(separator: "\n").first.map(String.init) ?? prompt
        return first.split(separator: ".").first.map(String.init) ?? first
    }

    private func line(_ prefix: String, _ text: String, prompt: Bool) -> some View {
        (Text(prefix).foregroundStyle(Theme.cyan) + Text(text).foregroundStyle(Color(hex: 0xE6EAF2)))
            .fixedSize(horizontal: false, vertical: true)
    }

    private func comment(_ text: String) -> some View {
        Text("# " + text)
            .foregroundStyle(Color(hex: 0x98A2B6))
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// The handoff's registration note in plain language (B3): no paths, one next step. Pure, so tests read it.
enum HandoffRegistrationCopy {
    static func note(_ state: MCPConnectionState, agent: String) -> String {
        switch state {
        case .registeredElsewhere:
            "\(agent) points to another copy of MergeCue, so this task wouldn't reach it. Fix the registration, or use Without MCP."
        case .notRegistered:
            "\(agent) isn't set up for MergeCue MCP yet. Set it up in Settings › Agents, or use Without MCP."
        case .registered:
            "\(agent) is set up but not verified yet. Verify it in Settings › Agents, or use Without MCP."
        case .unreadable:
            "MergeCue couldn't check how \(agent) is set up. Check it in Settings › Agents, or use Without MCP."
        case .needsAttention(let message):
            "\(message) Or use Without MCP."
        }
    }
}
