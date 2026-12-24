import MergeCueCore
import SwiftUI

/// Settings › Agents › Prompts (D77): the owner's own prompts by scenario. Each scenario shows MergeCue's default and
/// the owner's prompts; a prompt can be added, edited, deleted, or pinned so the handoff always starts with it.
/// Otherwise the handoff starts with the latest prompt used, created or edited.
struct PromptLibraryCard: View {
    @Bindable var model: AppModel
    @State private var editing: PromptEditorItem?

    var body: some View {
        Card("Prompts", systemImage: "text.quote") {
            VStack(alignment: .leading, spacing: 18) {
                Text("Write your own prompts for each kind of handoff and pick them from the menu next to the prompt. MergeCue still says which pull request, task or thread it is about; your text replaces its instructions. The latest prompt you used is picked next time, unless you pin one.")
                    .scaledFont(.callout)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                ForEach(PromptScenario.allCases) { scenario in
                    scenarioSection(scenario)
                }
            }
        }
        .sheet(item: $editing) { item in
            PromptEditorSheet(model: model, prompt: item.prompt, isNew: item.isNew)
                .outsideCards()
                .dynamicTypeSize(model.textSize.dynamicTypeSize)
        }
    }

    private func scenarioSection(_ scenario: PromptScenario) -> some View {
        let library = model.promptLibrary
        let selectedID = library.selected(for: scenario)?.id ?? PromptLibrary.defaultID
        let pinnedID = library.pinnedID(for: scenario)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Label(scenario.title, systemImage: scenario.symbol)
                    .scaledFont(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                Spacer(minLength: 8)
                Button {
                    editing = PromptEditorItem(prompt: PromptPicker.starter(for: scenario, now: model.now), isNew: true)
                } label: {
                    Label("New Prompt", systemImage: "plus")
                }
                .buttonStyle(SecondaryButtonStyle(size: .small))
            }
            row(name: "MergeCue default", id: PromptLibrary.defaultID, scenario: scenario, isSelected: selectedID == PromptLibrary.defaultID,
                isPinned: pinnedID == PromptLibrary.defaultID, prompt: nil)
            ForEach(library.prompts(for: scenario)) { prompt in
                row(name: prompt.name, id: prompt.id, scenario: scenario, isSelected: selectedID == prompt.id,
                    isPinned: pinnedID == prompt.id, prompt: prompt)
            }
        }
    }

    private func row(name: String, id: String, scenario: PromptScenario, isSelected: Bool, isPinned: Bool, prompt: SavedPrompt?) -> some View {
        let promptID = id == PromptLibrary.defaultID ? nil : id
        return HStack(spacing: 10) {
            Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                .foregroundStyle(isSelected ? Theme.accent : Theme.textTertiary)
                .accessibilityHidden(true)
            Text(name)
                .scaledFont(.system(size: 13))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
            if isPinned {
                Chip(text: "Always", symbol: "pin.fill", tone: .progress)
            } else if isSelected {
                Chip(text: "Next", tone: .neutral)
                    .help("The handoff starts with this prompt next time")
            }
            Spacer(minLength: 8)
            Button(isPinned ? "Unpin" : "Always Use") {
                model.pinPrompt(promptID, for: scenario, !isPinned)
                if !isPinned { model.usePrompt(promptID, for: scenario) }
            }
            .buttonStyle(.link)
            .scaledFont(.system(size: 12))
            if let prompt {
                Button("Edit") { editing = PromptEditorItem(prompt: prompt, isNew: false) }
                    .buttonStyle(.link)
                    .scaledFont(.system(size: 12))
            }
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 10)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(isSelected ? Theme.accent.opacity(0.08) : .clear))
        .contentShape(Rectangle())
        .onTapGesture { model.usePrompt(promptID, for: scenario) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(name)\(isSelected ? ", selected" : "")\(isPinned ? ", always used" : "")")
        .accessibilityAddTraits(isSelected ? [.isSelected, .isButton] : [.isButton])
        .accessibilityAction { model.usePrompt(promptID, for: scenario) }
    }
}
