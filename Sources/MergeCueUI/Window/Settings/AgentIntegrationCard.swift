import MergeCueCore
import SwiftUI

/// Settings › Agents › "Agent integration" and the onboarding agent step: MCP and prompts, prompts only, or no AI.
/// One click matches a company's policy; each choice says in one sentence what it means (access modes).
struct AgentIntegrationPicker: View {
    let model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(AgentIntegration.allCases, id: \.self) { integration in
                option(integration)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Agent integration")
    }

    private func option(_ integration: AgentIntegration) -> some View {
        let isSelected = model.state.agentIntegration == integration
        return Button {
            guard !isSelected else { return }
            Task { await model.setAgentIntegration(integration) }
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                    .foregroundStyle(isSelected ? Theme.accent : Theme.textSecondary)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(integration.displayName)
                        .scaledFont(.callout.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                    Text(integration.explanation)
                        .scaledFont(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .background(SmoothRect().fill(isSelected ? Theme.accent.opacity(0.10) : Color.clear))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
        .accessibilityLabel("\(integration.displayName). \(integration.explanation)")
    }
}

/// The card around the picker in Settings › Agents, with what the choice leaves behind (open tasks under No AI).
struct AgentIntegrationCard: View {
    let model: AppModel
    @State private var confirmCancel = false

    var body: some View {
        Card("Agent integration", systemImage: "switch.2") {
            VStack(alignment: .leading, spacing: 10) {
                Text("Pick what your company allows. You can change it any time.")
                    .scaledFont(.caption)
                    .foregroundStyle(Theme.textSecondary)
                AgentIntegrationPicker(model: model)
                if !model.aiEnabled, !model.openTasksHiddenByNoAI.isEmpty {
                    let count = model.openTasksHiddenByNoAI.count
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Label("\(count) open task\(count == 1 ? "" : "s") from before. They stay as they are until you cancel them.",
                              systemImage: "tray")
                            .scaledFont(.caption)
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 8)
                        Button("Cancel Tasks…") { confirmCancel = true }
                            .buttonStyle(SecondaryButtonStyle(size: .small))
                            .fixedSize()
                    }
                }
            }
        }
        .confirmationDialog("Cancel the open tasks?", isPresented: $confirmCancel) {
            Button("Cancel Tasks", role: .destructive) {
                let ids = model.openTasksHiddenByNoAI.map(\.id)
                Task { for id in ids { await model.send(.cancelTask(id)) } }
            }
        } message: {
            Text("Nothing is posted to your pull requests.")
        }
    }
}

extension AppModel {
    /// Applies the integration and leaves screens and panels it hides (Tasks, the Review with AI panel).
    func setAgentIntegration(_ integration: AgentIntegration) async {
        guard await send(.setAgentIntegration(integration)) != nil else { return }
        guard !integration.allowsAI else { return }
        reviewHandoff = nil
        if screen == .tasks { screen = .inbox }
    }

    /// Tasks still open while AI is off: listed nowhere else, so Settings › Agents offers to cancel them.
    var openTasksHiddenByNoAI: [TaskRecord] {
        state.tasks.filter { !$0.task.isTerminal }
    }
}
