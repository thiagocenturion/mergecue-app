import MergeCueCore
import SwiftUI

/// The prompt a handoff uses (D77): MergeCue's own or one of the owner's for this scenario, as a small menu next to
/// the prompt. The menu also makes a new prompt, edits the current one, pins it ("Always use this prompt") and opens
/// Settings. The latest pick is preselected next time, unless one is pinned.
struct PromptPicker: View {
    @Bindable var model: AppModel
    let scenario: PromptScenario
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
            PromptEditorSheet(model: model, prompt: item.prompt, isNew: item.isNew)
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

/// Writes or edits one of the owner's prompts (D77): its name, its scenario and its text, with the placeholders
/// MergeCue fills in. Saving selects it for its scenario.
struct PromptEditorSheet: View {
    @Bindable var model: AppModel
    @State var prompt: SavedPrompt
    var isNew: Bool
    @Environment(\.dismiss) private var dismiss
    @FocusState private var nameFocused: Bool

    var body: some View {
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
                TextEditor(text: $prompt.body)
                    .font(.system(size: 13, design: .monospaced))
                    .scrollContentBackground(.hidden)
                    .padding(10)
                    .frame(minHeight: 220)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.surfaceSunken))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.border, lineWidth: 1))
                    .accessibilityLabel("Prompt text")
                placeholders
            }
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
        .frame(width: 560)
        .onAppear { if isNew { nameFocused = true } }
    }

    /// What MergeCue fills in, so the owner can place it.
    private var placeholders: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("MergeCue fills these in. Without {{context}}, it goes first.")
                .foregroundStyle(Theme.textSecondary)
            ForEach(PromptTemplate.placeholders, id: \.token) { placeholder in
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(placeholder.token)
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundStyle(Theme.accentText)
                        .textSelection(.enabled)
                    Text(placeholder.meaning)
                        .foregroundStyle(Theme.textTertiary)
                }
            }
        }
        .scaledFont(.system(size: 11.5))
    }
}
