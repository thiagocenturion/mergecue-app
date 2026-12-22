import AgentHandoff
import SwiftUI

/// The prompt field of the prompt editor (D88): the text with its `{{variables}}` highlighted, the suggestions that
/// open when the owner types `{`, a variable's details when it is clicked, and the variables to insert under it.
struct PromptTemplateEditor: View {
    @Binding var text: String
    var scenario: PromptScenario
    var minHeight: CGFloat = 220
    /// Snapshots only: typed at the end of the text once the field appears.
    var simulatedTyping: String?
    /// The owner's skills (D106): `/` suggests them, a chip's click shows its details.
    var skills: [AgentSkill] = []
    var skillActions: SkillActions?
    @State private var controller: PromptEditorController

    init(text: Binding<String>, scenario: PromptScenario, minHeight: CGFloat = 220, simulatedTyping: String? = nil,
         skills: [AgentSkill] = [], skillActions: SkillActions? = nil, controller: PromptEditorController? = nil) {
        _text = text
        self.scenario = scenario
        self.minHeight = minHeight
        self.simulatedTyping = simulatedTyping
        self.skills = skills
        self.skillActions = skillActions
        _controller = State(initialValue: controller ?? PromptEditorController())
    }

    private static let listWidth: CGFloat = 330
    private static let rowHeight: CGFloat = 28

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            GeometryReader { proxy in
                PromptTemplateTextView(text: $text, scenario: scenario, controller: controller, skills: skills)
                    .overlay(alignment: .topLeading) { suggestions(in: proxy.size) }
                    .overlay(alignment: .topLeading) { skillSuggestions(in: proxy.size) }
                    .overlay(alignment: .topLeading) { detailAnchor }
                    .overlay(alignment: .topLeading) { skillDetailAnchor }
            }
            .padding(8)
            .frame(minHeight: minHeight)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.surfaceSunken))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.border, lineWidth: 1))
            .zIndex(1)
            if let warning = PromptTemplateEditor.contextWarning(for: text, scenario: scenario) {
                Label(warning, systemImage: "exclamationmark.triangle.fill")
                    .scaledFont(.system(size: 11.5))
                    .foregroundStyle(Theme.waitingText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            variableChips
        }
        .task {
            guard let typing = simulatedTyping else { return }
            try? await Task.sleep(for: .milliseconds(50))
            controller.type(typing)
        }
    }

    /// What leaving out `{{context}}` means for this prompt (D90), or nil when it has it.
    static func contextWarning(for text: String, scenario: PromptScenario) -> String? {
        guard !PromptTemplate.placesContext(text) else { return nil }
        if scenario == .address {
            return "Without {{context}} the agent gets only your text. With MCP a task needs it: it carries the task's "
                + "handoff code, without which the agent can't claim the task."
        }
        if !PromptTemplate.locatesChangeRequest(text) {
            return "Without {{context}} the agent gets only your text, and nothing in it says which pull request it is."
        }
        return nil
    }

    // MARK: Suggestions

    @ViewBuilder
    private func suggestions(in size: CGSize) -> some View {
        if let completion = controller.completion {
            let height = CGFloat(completion.suggestions.count) * Self.rowHeight + 66
            let below = completion.anchor.maxY + 4
            // Under the `{` when it fits (the list may run past the field's bottom), above it near the end.
            let y = below + height > size.height + 140 ? max(0, completion.anchor.minY - 4 - height) : below
            let x = min(max(0, completion.anchor.minX - 6), max(0, size.width - Self.listWidth))
            SuggestionList(completion: completion, onPick: controller.insert, onHover: { index in
                controller.completion?.selection = index
            })
            .frame(width: Self.listWidth)
            .offset(x: x, y: y)
            .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .top)))
        }
    }

    /// An invisible view over the clicked variable, which the details popover points at.
    @ViewBuilder
    private var detailAnchor: some View {
        if let detail = controller.detail {
            Color.clear
                .frame(width: max(detail.anchor.width, 1), height: max(detail.anchor.height, 1))
                .allowsHitTesting(false)
                .popover(isPresented: Binding(get: { controller.detail != nil }, set: { if !$0 { controller.detail = nil } }),
                         arrowEdge: .bottom) {
                    VariableDetail(token: detail.token, scenario: scenario).outsideCards()
                }
                // Padding, not an offset: the popover points at the laid-out frame, which this moves.
                .padding(.leading, max(0, detail.anchor.minX))
                .padding(.top, max(0, detail.anchor.minY))
        }
    }

    @ViewBuilder
    private func skillSuggestions(in size: CGSize) -> some View {
        if let completion = controller.skillCompletion {
            let height = CGFloat(completion.suggestions.count) * 40 + 12
            let below = completion.anchor.maxY + 4
            let y = below + height > size.height + 140 ? max(0, completion.anchor.minY - 4 - height) : below
            let x = min(max(0, completion.anchor.minX - 6), max(0, size.width - Self.listWidth))
            SkillSuggestionList(completion: completion, onPick: controller.insertSkill, onHover: { index in
                controller.skillCompletion?.selection = index
            })
            .frame(width: Self.listWidth)
            .offset(x: x, y: y)
            .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .top)))
        }
    }

    /// An invisible view over the clicked skill chip, which the skill's details point at (D106).
    @ViewBuilder
    private var skillDetailAnchor: some View {
        if let detail = controller.skillDetail {
            Color.clear
                .frame(width: max(detail.anchor.width, 1), height: max(detail.anchor.height, 1))
                .allowsHitTesting(false)
                .popover(isPresented: Binding(get: { controller.skillDetail != nil }, set: { if !$0 { controller.skillDetail = nil } }),
                         arrowEdge: .bottom) {
                    if let skill = skills.first(where: { $0.name == detail.name }) {
                        SkillDetailView(skill: skill, actions: skillActions.map { actions in
                            SkillActions(edit: { controller.skillDetail = nil; actions.edit($0) },
                                         reveal: { controller.skillDetail = nil; actions.reveal($0) })
                        })
                    } else {
                        MissingSkillDetail(name: detail.name)
                    }
                }
                .padding(.leading, max(0, detail.anchor.minX))
                .padding(.top, max(0, detail.anchor.minY))
        }
    }

    // MARK: Variables under the field

    /// Every variable MergeCue fills for this scenario, as chips that write it at the caret.
    private var variableChips: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(skills.isEmpty ? "Type { to add a variable, or click one. MergeCue fills them in."
                 : "Type { to add a variable, or click one. MergeCue fills them in. Type / to add one of your skills.")
                .scaledFont(.system(size: 11.5))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            FlowLayout(spacing: 6) {
                ForEach(PromptTemplate.variables.filter { $0.isAvailable(in: scenario) }) { variable in
                    Button { controller.insert(variable) } label: {
                        Text(variable.token)
                            .font(.system(size: 11.5, design: .monospaced))
                            .foregroundStyle(Theme.accentText)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Theme.accent.opacity(0.12)))
                    }
                    .buttonStyle(.plain)
                    .help("\(variable.title): \(variable.detail)")
                    .accessibilityLabel("Insert \(variable.title)")
                }
            }
        }
    }
}

/// The variables matching what is typed, the highlighted one's description under them.
private struct SuggestionList: View {
    var completion: PromptEditorController.Completion
    var onPick: (PromptVariable) -> Void
    var onHover: (Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(spacing: 0) {
                ForEach(Array(completion.suggestions.enumerated()), id: \.element.id) { index, variable in
                    let selected = index == completion.selection
                    Button { onPick(variable) } label: {
                        HStack(spacing: 8) {
                            Text(variable.token)
                                .font(.system(size: 12, weight: .medium, design: .monospaced))
                                .foregroundStyle(selected ? Theme.onStatusFill : Theme.accentText)
                            Spacer(minLength: 6)
                            Text(variable.title)
                                .scaledFont(.system(size: 11.5))
                                .foregroundStyle(selected ? Theme.onStatusFill.opacity(0.85) : Theme.textTertiary)
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 9)
                        .frame(height: 28)
                        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(selected ? Theme.accent : .clear))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .onHover { if $0 { onHover(index) } }
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            .padding(5)
            Divider().overlay(Theme.divider)
            if let variable = completion.suggestions[safe: completion.selection] {
                Text(variable.detail)
                    .scaledFont(.system(size: 11.5))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, minHeight: 52, alignment: .topLeading)
            }
        }
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.popoverBackground))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Theme.borderStrong, lineWidth: 1))
        .shadow(color: .black.opacity(0.18), radius: 14, y: 6)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Variable suggestions")
    }
}

/// What a clicked variable is, and whether MergeCue fills it in this scenario.
private struct VariableDetail: View {
    var token: PromptTemplate.Token
    var scenario: PromptScenario

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("{{\(token.name)}}")
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .foregroundStyle(isFilled ? Theme.accentText : Theme.waitingText)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill((isFilled ? Theme.accent : Theme.waiting).opacity(0.14)))
                if let variable = token.variable {
                    Text(variable.title)
                        .scaledFont(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                }
            }
            Text(description)
                .scaledFont(.system(size: 12.5))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            if let example = token.variable?.example, isFilled {
                VStack(alignment: .leading, spacing: 3) {
                    Text("For example")
                        .scaledFont(.system(size: 11, weight: .medium))
                        .foregroundStyle(Theme.textTertiary)
                    Text(example)
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundStyle(Theme.textPrimary)
                        .textSelection(.enabled)
                }
            }
        }
        .frame(width: 300, alignment: .leading)
        .padding(14)
    }

    private var isFilled: Bool { token.variable?.isAvailable(in: scenario) ?? false }

    private var description: String {
        guard let variable = token.variable else {
            return "MergeCue doesn't know this variable, so it is sent as written. Check the spelling, or type { to pick one."
        }
        guard isFilled else {
            return variable.detail + " MergeCue has no value for it in prompts to \(scenario.title.lowercased()), so it is left empty there."
        }
        return variable.detail
    }
}

/// Lays chips out in rows, wrapping to the next row when one doesn't fit.
struct FlowLayout: Layout {
    var spacing: CGFloat = 6
    /// Centers each item vertically in its row (an HStack's look) instead of aligning tops.
    var centersRows = false

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        return CGSize(width: rows.map(\.width).max() ?? 0, height: rows.last.map { $0.y + $0.height } ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for row in arrange(width: bounds.width, subviews: subviews) {
            var x = bounds.minX
            for index in row.items {
                let size = subviews[index].sizeThatFits(.unspecified)
                let y = bounds.minY + row.y + (centersRows ? (row.height - size.height) / 2 : 0)
                subviews[index].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
        }
    }

    private struct Row { var items: [Int] = []; var width: CGFloat = 0; var height: CGFloat = 0; var y: CGFloat = 0 }

    private func arrange(width: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = [Row()]
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let needed = rows[rows.count - 1].items.isEmpty ? size.width : rows[rows.count - 1].width + spacing + size.width
            if needed > width, !rows[rows.count - 1].items.isEmpty {
                let y = rows[rows.count - 1].y + rows[rows.count - 1].height + spacing
                rows.append(Row(y: y))
            }
            var row = rows[rows.count - 1]
            row.width = row.items.isEmpty ? size.width : row.width + spacing + size.width
            row.height = max(row.height, size.height)
            row.items.append(index)
            rows[rows.count - 1] = row
        }
        return rows.filter { !$0.items.isEmpty }
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}
