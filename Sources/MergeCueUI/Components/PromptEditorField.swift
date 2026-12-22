import SwiftUI

/// The owner's edit of a handoff prompt before Copy or Open (D70). It only lives in the panel (never stored) and
/// belongs to one `key` (target, mode and details switch): under any other key the generated prompt shows again.
struct PromptDraft: Hashable {
    private(set) var key: String?
    private(set) var text: String?

    /// What Copy and Open send: the edit when it belongs to `key`, else the generated prompt.
    func resolved(generated: String, key: String) -> String {
        isEdited(key: key) ? (text ?? generated) : generated
    }

    func isEdited(key: String) -> Bool { self.key == key && text != nil }

    /// Records an edit; typing back the generated prompt is no edit.
    mutating func edit(_ value: String, generated: String, key: String) {
        self.key = key
        text = value == generated ? nil : value
    }

    mutating func reset() {
        key = nil
        text = nil
    }
}

/// The handoff command or prompt as an editable monospaced field with a copy button (D70). Long prompts scroll
/// inside `height`.
struct EditablePromptField: View {
    @Binding var text: String
    var height: CGFloat
    var onCopy: () -> Void
    @Environment(\.isInsideCard) private var isInsideCard

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            TextEditor(text: $text)
                .scaledFont(.system(size: 13, design: .monospaced))
                .foregroundStyle(Theme.textPrimary)
                .lineSpacing(3)
                .scrollContentBackground(.hidden)
                .scrollIndicators(.automatic)
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(height: height)
                // On a card the text starts where the card's other text does (the text view insets it by 5).
                .padding(.leading, isInsideCard ? -5 : 0)
                .accessibilityLabel("Handoff text, editable")
            Button(action: onCopy) {
                Image(systemName: "doc.on.doc")
            }
            .buttonStyle(IconButtonStyle(size: 28, filled: false))
            .help("Copy")
            .accessibilityLabel("Copy")
        }
        .well(horizontal: Theme.cardPadding - 5, vertical: 8, border: Theme.borderStrong)
        .accessibilityElement(children: .contain)
    }
}

/// Under the prompt field: whether the owner's custom instructions are included (with a link to Settings), and
/// "Reset" once the prompt was edited (D70).
struct PromptFooter: View {
    let model: AppModel
    var isEdited: Bool
    var onReset: () -> Void

    private var hasCustomInstructions: Bool { AgentPrompts.customInstructionsSection(model.agentCustomInstructions) != nil }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            if hasCustomInstructions {
                Label("Includes your custom instructions.", systemImage: "text.badge.checkmark")
                    .scaledFont(.system(size: 12))
                    .foregroundStyle(Theme.textSecondary)
            }
            Button(hasCustomInstructions ? "Edit" : "Add custom instructions") { model.showSettings(.agents) }
                .buttonStyle(.link)
                .scaledFont(.system(size: 12))
                .help("Settings › Agents › Custom instructions: your own text at the end of every agent prompt")
            Spacer(minLength: 8)
            if isEdited {
                Text("Edited")
                    .scaledFont(.system(size: 12))
                    .foregroundStyle(Theme.textSecondary)
                Button("Reset", action: onReset)
                    .buttonStyle(SecondaryButtonStyle(size: .small))
                    .fixedSize()
                    .help("Go back to the prompt MergeCue generated")
            }
        }
    }
}
