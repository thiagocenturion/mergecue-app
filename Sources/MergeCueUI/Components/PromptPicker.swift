import AgentHandoff
import MergeCueCore
import SwiftUI

/// The prompt a handoff uses (D77): MergeCue's own or one of the owner's for this scenario, as a small menu next to
/// the prompt. The menu also makes a new prompt, edits the current one, pins it ("Always use this prompt") and opens
/// Settings. The latest pick is preselected next time, unless one is pinned.
struct PromptPicker: View {
    @Bindable var model: AppModel
    let scenario: PromptScenario
    /// The repository and task the handoff is about, for the editor's skills (D106).
    var skillContext: SkillEditorContext = .none
    @State private var editing: PromptEditorItem?

    var body: some View {
        let library = model.promptLibrary
        let selected = library.selected(for: scenario)
        let pinnedID = library.pinnedID(for: scenario)
        let currentID = selected?.id ?? PromptLibrary.defaultID
        Menu {
            Toggle(isOn: Binding(get: { selected == nil }, set: { if $0 { model.usePrompt(nil, for: scenario) } })) {
                Text("MergeCue default")
            }
            let mine = library.prompts(for: scenario)
            if !mine.isEmpty {
                Section("Your prompts") {
                    ForEach(mine) { prompt in
                        Toggle(isOn: Binding(get: { selected?.id == prompt.id }, set: { if $0 { model.usePrompt(prompt.id, for: scenario) } })) {
                            Text(prompt.name)
                        }
                    }
                }
            }
            Divider()
            Button("New Prompt…") { editing = PromptEditorItem(prompt: Self.starter(for: scenario, now: model.now), isNew: true) }
            if let selected {
                Button("Edit “\(selected.name)”…") { editing = PromptEditorItem(prompt: selected, isNew: false) }
            }
            Divider()
            Toggle("Always Use This Prompt", isOn: Binding(
                get: { pinnedID == currentID },
                set: { model.pinPrompt(selected?.id, for: scenario, $0) }
            ))
            Button("Manage Prompts…") { model.showSettings(.agents) }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: selected == nil ? "text.quote" : "person.text.rectangle")
                    .scaledFont(.system(size: 11, weight: .semibold))
                Text(selected?.name ?? "MergeCue default")
                    .lineLimit(1)
                    .truncationMode(.tail)
                if pinnedID == currentID {
                    Image(systemName: "pin.fill")
                        .scaledFont(.system(size: 9, weight: .bold))
                        .accessibilityLabel("Always used")
                }
                Image(systemName: "chevron.down")
                    .scaledFont(.system(size: 9, weight: .bold))
            }
            .scaledFont(.system(size: 12, weight: .semibold))
            .foregroundStyle(Theme.accentText)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(Capsule().fill(Theme.accent.opacity(0.12)))
            .contentShape(Capsule())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Which prompt to send: MergeCue's or one of yours for \(scenario.title.lowercased())")
        .accessibilityLabel("Prompt: \(selected?.name ?? "MergeCue default")")
        .sheet(item: $editing) { item in
            PromptEditorSheet(model: model, prompt: item.prompt, isNew: item.isNew, skillContext: skillContext)
                .outsideCards()
                .dynamicTypeSize(model.textSize.dynamicTypeSize)
        }
    }

    /// A new prompt starts from MergeCue's own instructions for the scenario, after the context.
    static func starter(for scenario: PromptScenario, now: Date) -> SavedPrompt {
        let instruction = switch scenario {
        case .review: AgentPrompts.reviewInstruction(.full)
        case .address: AgentPrompts.investigateInstruction
        case .tests: AgentPrompts.goalInstruction(.tests, kind: .github)
        }
        return SavedPrompt(scenario: scenario, name: "", body: "{{context}}\n\n" + instruction, updatedAt: now)
    }
}

struct PromptEditorItem: Identifiable {
    var prompt: SavedPrompt
    var isNew: Bool
    var id: String { prompt.id }
}

/// Writes or edits one of the owner's prompts (D77): its name, its scenario and its text, with the variables
/// MergeCue fills in, suggested as the owner types `{` (D88). Saving selects it for its scenario.
struct PromptEditorSheet: View {
    @Bindable var model: AppModel
    @State var prompt: SavedPrompt
    var isNew: Bool
    /// Where the editor was opened from: that repository's skills first, and matching skills suggested (D106).
    var skillContext: SkillEditorContext = .none
    /// Snapshots only: text typed at the end of the prompt once it appears.
    var simulatedTyping: String?
    @Environment(\.dismiss) private var dismiss
    @FocusState private var nameFocused: Bool
    @State private var editor = PromptEditorController()
    @State private var editingSkill: AgentSkill?

    var body: some View {
        if model.skillsAvailable {
            HStack(alignment: .top, spacing: 0) {
                form
                    .frame(width: 520)
                Rectangle().fill(Theme.divider).frame(width: 1)
                    .padding(.vertical, 24)
                SkillPanel(model: model, scenario: prompt.scenario, context: skillContext,
                           onInsert: { editor.insertSkill($0) }, actions: skillActions)
                    .padding(20)
                    .frame(width: 330)
            }
            .frame(height: 700)
            .task { await model.refreshSkills(repositoryPath: skillContext.repositoryPath) }
            .sheet(item: $editingSkill) { skill in
                SkillEditSheet(model: model, skill: skill)
                    .outsideCards()
                    .dynamicTypeSize(model.textSize.dynamicTypeSize)
            }
        } else {
            form
                .frame(width: 560)
        }
    }

    private var skillActions: SkillActions {
        SkillActions(edit: { editingSkill = $0 }, reveal: { model.revealSkill($0) })
    }

    private var form: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(isNew ? "New prompt" : "Edit prompt")
                .scaledFont(.system(size: 19, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
                .accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 6) {
                Text("Name").scaledFont(.system(size: 12.5, weight: .medium)).foregroundStyle(Theme.textSecondary)
                TextField("Strict review, Tests first, …", text: $prompt.name)
                    .textFieldStyle(.roundedBorder)
                    .focused($nameFocused)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("Used for").scaledFont(.system(size: 12.5, weight: .medium)).foregroundStyle(Theme.textSecondary)
                Picker("Used for", selection: $prompt.scenario) {
                    ForEach(PromptScenario.allCases) { scenario in
                        Label(scenario.title, systemImage: scenario.symbol).tag(scenario)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .fixedSize()
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("Prompt").scaledFont(.system(size: 12.5, weight: .medium)).foregroundStyle(Theme.textSecondary)
                PromptTemplateEditor(text: $prompt.body, scenario: prompt.scenario, simulatedTyping: simulatedTyping,
                                     skills: model.visibleSkills.skills, skillActions: skillActions, controller: editor)
            }
            if model.skillsAvailable { Spacer(minLength: 0) }
            HStack(spacing: 10) {
                if !isNew {
                    Button("Delete", role: .destructive) {
                        model.deletePrompt(prompt.id)
                        dismiss()
                    }
                    .buttonStyle(SecondaryButtonStyle())
                }
                Spacer(minLength: 0)
                Button("Cancel") { dismiss() }
                    .buttonStyle(SecondaryButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Button("Save") {
                    prompt.updatedAt = model.now
                    model.savePrompt(prompt)
                    dismiss()
                }
                .buttonStyle(GradientButtonStyle())
                .keyboardShortcut(.defaultAction)
                .disabled(prompt.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(24)
        .onAppear { if isNew { nameFocused = true } }
    }
}
