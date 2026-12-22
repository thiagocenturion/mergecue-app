import MergeCueCore
import SwiftUI

/// "Send Back with Notes…" (D108): the result goes back to the agent with the owner's notes. Nothing is written
/// anywhere; the task waits for the agent again and the notes travel with it (`get_task` owner_feedback, and the
/// regenerated prompt Without MCP).
struct SendBackButton: View {
    let model: AppModel
    let record: TaskRecord
    var size: ButtonSize = .large
    @State private var isPresented = false

    var body: some View {
        Button {
            isPresented = true
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "arrow.uturn.backward")
                Text("Send Back with Notes…")
            }
            .lineLimit(1)
            .padding(.horizontal, size == .large ? 12 : 0)
        }
        .buttonStyle(SecondaryButtonStyle(size: size))
        .fixedSize()
        .help("Tell the agent what to change and hand the task back to it. Nothing is written or posted.")
        .sheet(isPresented: $isPresented) {
            SendBackSheet(model: model, record: record) { isPresented = false }.outsideCards()
        }
    }
}

struct SendBackSheet: View {
    let model: AppModel
    let record: TaskRecord
    var dismiss: () -> Void
    @State private var note: String
    @State private var isSubmitting = false

    init(model: AppModel, record: TaskRecord, note: String = "", dismiss: @escaping () -> Void) {
        self.model = model
        self.record = record
        self.dismiss = dismiss
        _note = State(initialValue: note)
    }

    private var trimmed: String { note.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Send back to the agent")
                .scaledFont(.system(size: 18, weight: .semibold))
                .accessibilityAddTraits(.isHeader)
            Text(SendBackCopy.explanation(record.task, mcpEnabled: model.mcpEnabled))
                .scaledFont(.system(size: 13))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            ZStack(alignment: .topLeading) {
                TextEditor(text: $note)
                    .scrollContentBackground(.hidden)
                    .scaledFont(.system(size: 13))
                    .frame(minHeight: 150)
                    .accessibilityLabel("Notes for the agent")
                if note.isEmpty {
                    Text(SendBackCopy.placeholder(record.task.type))
                        .scaledFont(.system(size: 13))
                        .foregroundStyle(Theme.textTertiary)
                        .padding(.horizontal, 5)
                        .allowsHitTesting(false)
                }
            }
            .padding(8)
            .cardBackground(Theme.surfaceSunken, radius: 8)
            HStack(spacing: 6) {
                Image(systemName: "lock.shield")
                Text("Secrets in your notes are redacted. Your notes never let the agent publish anything.")
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Text("\(trimmed.count.formatted()) / \(OwnerFeedback.maxCharacters.formatted())")
                    .monospacedDigit()
                    .foregroundStyle(trimmed.count > OwnerFeedback.maxCharacters ? Theme.waitingText : Theme.textTertiary)
            }
            .scaledFont(.system(size: 12))
            .foregroundStyle(Theme.textSecondary)
            HStack(spacing: 10) {
                Spacer()
                Button("Cancel", action: dismiss)
                    .buttonStyle(SecondaryButtonStyle(size: .small))
                    .keyboardShortcut(.cancelAction)
                Button("Send Back") {
                    isSubmitting = true
                    Task {
                        let result = await model.send(.rejectResult(record.id, note: trimmed))
                        isSubmitting = false
                        if result != nil { dismiss() }
                    }
                }
                .buttonStyle(GradientButtonStyle(size: .small))
                .keyboardShortcut(.defaultAction)
                .disabled(isSubmitting || trimmed.isEmpty)
                .help("The task waits for your agent again, with these notes")
            }
        }
        .padding(24)
        .frame(width: 560)
        .background(Theme.panel)
    }
}

/// Copy for the send-back sheet. Pure, so tests read it.
enum SendBackCopy {
    static func explanation(_ task: MCTask, mcpEnabled: Bool) -> String {
        let reach = mcpEnabled
            ? "Your agent reads your notes with the task over MergeCue MCP, and they are in the prompt when you hand it over again."
            : "Your notes are added to the prompt when you hand the task over again."
        return "Say what to change. The result is set aside (nothing is written or posted) and the task waits for your agent again. " + reach
    }

    static func placeholder(_ type: TaskType) -> String {
        switch type {
        case .review: "For example: Also check the migration for locking, and skip the nits."
        case .draftReply: "For example: Keep the reply shorter and link the design doc."
        case .investigateCI: "For example: Don't raise the timeout. Find out why the test is slow."
        case .fixReview, .addressSuggestion: "For example: Keep the old function for one release and add a test for the empty cart."
        }
    }
}
