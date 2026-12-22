import MergeCueCore
import SwiftUI

/// The agent's proposed reply as text the owner can change in place (D136). Typing saves it to the task; posting still
/// shows a preview of exactly this text first. Read-only once posted, or while nothing waits for a review.
struct ReplyEditor: View {
    let model: AppModel
    let record: TaskRecord
    /// The thread it answers; nil for the task's own.
    var thread: ThreadKey?
    var font = Theme.body
    var minHeight: CGFloat = 60
    @FocusState private var isFocused: Bool

    /// The text view insets its text by this much; cancelled so the reply lines up with what is around it.
    private static let textInset: CGFloat = 5

    var body: some View {
        let text = model.replyText(record, thread: thread)
        if model.canEditReply(record, thread: thread) {
            VStack(alignment: .leading, spacing: 8) {
                editor(text)
                HStack(spacing: 8) {
                    if let original = model.agentReply(record, thread: thread) {
                        Text("Edited by you")
                        Button("Restore the agent's reply") { model.editReply(record, thread: thread, text: original) }
                            .buttonStyle(.plain)
                            .foregroundStyle(Theme.accentText)
                    } else {
                        Label("Click the text to edit it", systemImage: "pencil")
                    }
                    Spacer(minLength: 0)
                    copyButton(text)
                }
                .scaledFont(.system(size: 11.5))
                .foregroundStyle(Theme.textSecondary)
            }
            .onChange(of: isFocused) { _, focused in
                if !focused { finish() }
            }
            .onDisappear { finish() }
        } else {
            VStack(alignment: .leading, spacing: 8) {
                Text(text)
                    .scaledFont(font)
                    .foregroundStyle(Theme.textPrimary)
                    .lineSpacing(3)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                HStack {
                    Spacer(minLength: 0)
                    copyButton(text)
                }
            }
        }
    }

    /// In a live window a `TextEditor` doesn't report the height its text needs, so an unseen copy of the text sets it
    /// and the field grows with every line. The extra space at the end gives a new empty line its height.
    private func editor(_ text: String) -> some View {
        Text(text + " ")
            .scaledFont(font)
            .lineSpacing(3)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, minHeight: minHeight, alignment: .topLeading)
            .padding(.bottom, 4)
            .hidden()
            .accessibilityHidden(true)
            .overlay {
                TextEditor(text: Binding(get: { text }, set: { model.editReply(record, thread: thread, text: $0) }))
                    .scaledFont(font)
                    .foregroundStyle(Theme.textPrimary)
                    .lineSpacing(3)
                    .scrollContentBackground(.hidden)
                    .scrollDisabled(true)
                    .padding(.horizontal, -Self.textInset)
                    .focused($isFocused)
                    .accessibilityLabel("Proposed reply, editable")
            }
    }

    private func finish() {
        let (model, task, thread) = (model, record.id, thread)
        Task { await model.finishReply(task, thread: thread) }
    }

    private func copyButton(_ text: String) -> some View {
        Button { model.copyToPasteboard(text) } label: { Image(systemName: "doc.on.doc") }
            .buttonStyle(IconButtonStyle(size: 26, filled: false))
            .help("Copy the proposed reply")
            .accessibilityLabel("Copy the proposed reply")
    }
}
