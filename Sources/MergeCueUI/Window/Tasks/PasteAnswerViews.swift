import AppKit
import MergeCueCore
import SwiftUI

/// "Paste the agent's answer…" (D102) or, for a review, "Paste findings…" (D101): for a task handed over
/// Without MCP, where the agent can't report back to MergeCue.
struct PasteResultButton: View {
    let model: AppModel
    let record: TaskRecord
    @State private var isPresented = false

    var body: some View {
        Button {
            isPresented = true
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "doc.on.clipboard")
                Text(record.task.type == .review ? "Paste Findings…" : "Paste the Agent's Answer…")
            }
        }
        .buttonStyle(SecondaryButtonStyle(size: .small))
        .help(record.task.type == .review
              ? "Add the findings your agent printed, as draft comments you review before posting"
              : "Add your agent's reply (and patch) so you can review and post it from MergeCue")
        .sheet(isPresented: $isPresented) {
            if record.task.type == .review {
                PasteFindingsSheet(model: model, record: record) { isPresented = false }
            } else {
                PasteAnswerSheet(model: model, record: record) { isPresented = false }
            }
        }
    }
}

/// Reads the clipboard only when the owner clicks (never on its own).
private enum Clipboard {
    static func text() -> String? { NSPasteboard.general.string(forType: .string) }
}

/// The agent's whole answer: the findings block is found in it, read strictly and checked against the diff.
struct PasteFindingsSheet: View {
    let model: AppModel
    let record: TaskRecord
    var dismiss: () -> Void
    @State private var text = ""
    @State private var isSubmitting = false

    private var parsed: Result<ReviewFindingsBlock.Parsed, ReviewFindingsBlock.ParseError>? {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        do { return .success(try ReviewFindingsBlock.parse(text)) } catch { return .failure(error) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Paste the agent's findings")
                .scaledFont(.system(size: 18, weight: .semibold))
                .accessibilityAddTraits(.isHeader)
            Text("Paste your agent's whole answer. MergeCue reads the findings block at its end, checks every file and line against the \(record.task.origin.providerKind.changeRequestNoun)'s diff, and adds them as draft comments. Nothing is posted.")
                .scaledFont(.system(size: 13))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            TextEditor(text: $text)
                .scrollContentBackground(.hidden)
                .scaledFont(.system(size: 12, design: .monospaced))
                .frame(minHeight: 220)
                .padding(6)
                .cardBackground(Theme.surfaceSunken, radius: 8)
                .accessibilityLabel("The agent's answer")
            status
            HStack(spacing: 10) {
                Button("Paste from Clipboard") { if let pasted = Clipboard.text() { text = pasted } }
                    .buttonStyle(SecondaryButtonStyle(size: .small))
                Spacer()
                Button("Cancel", action: dismiss)
                    .buttonStyle(SecondaryButtonStyle(size: .small))
                    .keyboardShortcut(.cancelAction)
                Button("Add Findings") {
                    isSubmitting = true
                    Task {
                        let result = await model.send(.submitPastedFindings(record.id, text: text))
                        isSubmitting = false
                        if result != nil { dismiss() }
                    }
                }
                .buttonStyle(GradientButtonStyle(size: .small))
                .keyboardShortcut(.defaultAction)
                .disabled(isSubmitting || (try? parsed?.get()) == nil)
            }
        }
        .padding(24)
        .frame(width: 620)
        .background(Theme.panel)
    }

    @ViewBuilder
    private var status: some View {
        switch parsed {
        case .success(let block)?:
            Label(block.findings.isEmpty ? "No findings: the agent says it looks good."
                  : "\(block.findings.count) finding\(block.findings.count == 1 ? "" : "s") found.",
                  systemImage: "checkmark.circle")
                .scaledFont(.system(size: 12.5))
                .foregroundStyle(Theme.mintText)
        case .failure(let error)?:
            Label(error.errorDescription ?? "The findings could not be read.", systemImage: "exclamationmark.triangle")
                .scaledFont(.system(size: 12.5))
                .foregroundStyle(Theme.waitingText)
                .fixedSize(horizontal: false, vertical: true)
        case nil:
            EmptyView()
        }
    }
}

/// The agent's reply (and optionally its patch), split out of what the owner pastes; "Review and Post…" moves the
/// task to review and opens the reply's preview, exactly as for an agent's result.
struct PasteAnswerSheet: View {
    let model: AppModel
    let record: TaskRecord
    var dismiss: () -> Void
    @State private var reply = ""
    @State private var patch = ""
    @State private var isSubmitting = false

    private var task: MCTask { record.task }
    private var hasContent: Bool {
        !reply.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !patch.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Paste the agent's answer")
                .scaledFont(.system(size: 18, weight: .semibold))
                .accessibilityAddTraits(.isHeader)
            Text("Your agent ran without MergeCue MCP, so its answer stays in its own window. Paste it here to review it, then post the reply or apply the patch with the usual preview and approval.")
                .scaledFont(.system(size: 13))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Text("Reply to the reviewer")
                    .scaledFont(.system(size: 13, weight: .medium))
                Spacer()
                Button("Paste from Clipboard") {
                    guard let pasted = Clipboard.text() else { return }
                    let split = PastedAgentAnswer.split(pasted)
                    reply = split.reply
                    if let found = split.patch { patch = found }
                }
                .buttonStyle(SecondaryButtonStyle(size: .small))
                .help("Splits the answer into the reply (after a line that says Reply:) and a patch, if it has one")
            }
            TextEditor(text: $reply)
                .scrollContentBackground(.hidden)
                .scaledFont(.system(size: 13))
                .frame(minHeight: 120)
                .padding(6)
                .cardBackground(Theme.surfaceSunken, radius: 8)
                .accessibilityLabel("Reply to the reviewer")
            Text("Patch (optional)")
                .scaledFont(.system(size: 13, weight: .medium))
            TextEditor(text: $patch)
                .scrollContentBackground(.hidden)
                .scaledFont(.system(size: 12, design: .monospaced))
                .frame(minHeight: 90)
                .padding(6)
                .cardBackground(Theme.surfaceSunken, radius: 8)
                .accessibilityLabel("Patch")
            HStack(spacing: 10) {
                Button("Mark Done") {
                    Task {
                        await model.send(.markTaskDone(task.id))
                        dismiss()
                    }
                }
                .buttonStyle(SecondaryButtonStyle(size: .small))
                .help("Finish the task without posting anything")
                Spacer()
                Button("Cancel", action: dismiss)
                    .buttonStyle(SecondaryButtonStyle(size: .small))
                    .keyboardShortcut(.cancelAction)
                Button("Review and Post…") { submit() }
                    .buttonStyle(GradientButtonStyle(size: .small))
                    .keyboardShortcut(.defaultAction)
                    .disabled(isSubmitting || !hasContent)
            }
        }
        .padding(24)
        .frame(width: 620)
        .background(Theme.panel)
    }

    private func submit() {
        isSubmitting = true
        let replyText = reply.trimmingCharacters(in: .whitespacesAndNewlines)
        let patchText = patch.trimmingCharacters(in: .whitespacesAndNewlines)
        Task {
            let result = await model.send(.submitOwnerResult(task.id, reply: replyText.isEmpty ? nil : replyText,
                                                             patch: patchText.isEmpty ? nil : patch))
            isSubmitting = false
            guard result != nil else { return }
            dismiss()
            // The next step of the review gate: the reply's preview (or the patch's when there is no reply).
            if !replyText.isEmpty, task.origin.thread != nil {
                await model.send(.requestActionPreview(task.id, .postReply))
            } else if !patchText.isEmpty {
                await model.send(.requestActionPreview(task.id, .applyPatch))
            }
        }
    }
}
