import SwiftUI

/// Settings › Agents › Custom instructions (D70): the owner's own text, added at the end of every prompt MergeCue
/// gives a coding agent (Review with AI and tasks, With MCP and Without MCP).
struct CustomInstructionsCard: View {
    @Bindable var model: AppModel

    var body: some View {
        Card("Custom instructions", systemImage: "text.quote") {
            VStack(alignment: .leading, spacing: 8) {
                Text("Your own text, added at the end of every prompt MergeCue gives your coding agent: Review with AI and tasks, with or without MCP. "
                    + "The agent sees it as written by you.")
                    .scaledFont(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                TextEditor(text: $model.agentCustomInstructions)
                    .scaledFont(.system(size: 13, design: .monospaced))
                    .scrollContentBackground(.hidden)
                    .frame(height: 110)
                    .padding(6)
                    .cardBackground(Theme.surfaceSunken, radius: 9, border: Theme.borderStrong)
                    .overlay(alignment: .topLeading) {
                        if model.agentCustomInstructions.isEmpty {
                            Text("For example: Use my swift-review skill and follow the repository's CONTRIBUTING.md.")
                                .scaledFont(.system(size: 13, design: .monospaced))
                                .foregroundStyle(Theme.textSecondary.opacity(0.7))
                                .padding(.horizontal, 11)
                                .padding(.vertical, 6)
                                .allowsHitTesting(false)
                        }
                    }
                    .accessibilityLabel("Custom instructions for every agent prompt")
                Text("Up to \(AgentPrompts.maxCustomInstructionsCharacters.formatted()) characters. Leave it empty to add nothing.")
                    .scaledFont(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
        }
    }
}
