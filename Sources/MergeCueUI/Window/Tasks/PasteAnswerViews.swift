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
                PasteFindingsSheet(model: model, record: record) { isPresented = false }.outsideCards()
            } else {
                PasteAnswerSheet(model: model, record: record) { isPresented = false }.outsideCards()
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
                .cardBackground(Theme.surfaceSunken)
                .accessibilityLabel("The agent's answer")
            status
            HStack(spacing: 10) {
                Button("Paste from Clipboard") { if let pasted = Clipboard.text() { text = pasted } }
                    .buttonStyle(SecondaryButtonStyle(size: .small))
                Spacer()
                Button("Cancel", action: dismiss)
                    .buttonStyle(SecondaryButtonStyle(size: .small))
                    .keyboardShortcut(.cancelAction)
                Button((try? parsed?.get())?.findings.isEmpty == true ? "Continue" : "Add Findings") {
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
    /// An answer to start with (snapshots).
    var prefill: String?
    @State private var reply = ""
    @State private var patch = ""
    /// One reply per review comment, for a task that covers several (D128).
    @State private var replies: [ThreadKey: String] = [:]
    @State private var outcomes: [ThreadKey: ThreadReplyOutcome] = [:]
    @State private var notice: String?
    @State private var isSubmitting = false

    private var task: MCTask { record.task }
    private var threads: [(number: Int, thread: ThreadKey)] { task.numberedThreads }
    private var hasSeveral: Bool { threads.count > 1 }
    private var threadReplies: [ThreadReplyProposal] {
        guard hasSeveral else { return [] }
        return threads.compactMap { entry in
            let text = (replies[entry.thread] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return text.isEmpty ? nil : ThreadReplyProposal(thread: entry.thread, outcome: outcomes[entry.thread] ?? .addressed, reply: text)
        }
    }
    private var hasContent: Bool {
        !threadReplies.isEmpty || !reply.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !patch.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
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
                Text(hasSeveral ? "One reply per review comment" : "Reply to the reviewer")
                    .scaledFont(.system(size: 13, weight: .medium))
                Spacer()
                Button("Paste from Clipboard") {
                    guard let pasted = Clipboard.text() else { return }
                    fill(PastedAgentAnswer.split(pasted))
                }
                .buttonStyle(SecondaryButtonStyle(size: .small))
                .help(hasSeveral ? "Finds each \"Reply 1:\", \"Reply 2:\"… in the answer and a patch, if it has one"
                      : "Splits the answer into the reply (after a line that says Reply:) and a patch, if it has one")
            }
            if let notice {
                Label(notice, systemImage: "exclamationmark.triangle")
                    .scaledFont(.system(size: 12.5))
                    .foregroundStyle(Theme.waitingText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if hasSeveral { threadEditors } else { replyEditor }
            Text("Patch (optional)")
                .scaledFont(.system(size: 13, weight: .medium))
            TextEditor(text: $patch)
                .scrollContentBackground(.hidden)
                .scaledFont(.system(size: 12, design: .monospaced))
                .frame(minHeight: hasSeveral ? 64 : 90, maxHeight: hasSeveral ? 64 : .infinity)
                .padding(.horizontal, hasSeveral ? 12 : 6)
                .padding(.vertical, hasSeveral ? 10 : 6)
                .cardBackground(Theme.surfaceSunken)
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
        .onAppear { if let prefill { fill(PastedAgentAnswer.split(prefill)) } }
        .background(Theme.panel)
    }

    private var replyEditor: some View {
        TextEditor(text: $reply)
            .scrollContentBackground(.hidden)
            .scaledFont(.system(size: 13))
            .frame(minHeight: 120)
            .padding(6)
            .cardBackground(Theme.surfaceSunken)
            .accessibilityLabel("Reply to the reviewer")
    }

    private var threadEditors: some View {
        let snapshot = model.snapshot(task.origin.changeRequest)
        return ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(threads, id: \.thread) { entry in
                    let thread = snapshot?.thread(entry.thread)
                    let location = Presentation.threadLocation(thread)
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            Text("\(entry.number). \(location)")
                                .scaledFont(.system(size: 13, weight: .semibold))
                                .foregroundStyle(Theme.textPrimary)
                            Spacer()
                            if let outcome = outcomes[entry.thread], outcome != .addressed {
                                Chip(text: outcome.displayName, symbol: outcome == .needsHuman ? "person.fill.questionmark" : "xmark")
                            }
                        }
                        if let quote = thread?.rootComment.map({ Presentation.firstLine($0.body, limit: 140) }) {
                            Text(UIFormat.untrustedDisplay(quote))
                                .scaledFont(.system(size: 12))
                                .foregroundStyle(Theme.textSecondary)
                                .lineLimit(2)
                        }
                        TextEditor(text: Binding(get: { replies[entry.thread] ?? "" }, set: { replies[entry.thread] = $0 }))
                            .scrollContentBackground(.hidden)
                            .scaledFont(.system(size: 13))
                            .frame(minHeight: 48)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .cardBackground(Theme.surfaceSunken)
                            .accessibilityLabel("Reply \(entry.number), \(location)")
                    }
                }
            }
            .padding(.bottom, 16)
        }
        .scrollEdgeFade()
        .frame(height: min(CGFloat(threads.count) * 132, 420))
    }

    /// Puts each numbered reply on its review comment; says so when the answer doesn't tell which is which.
    private func fill(_ answer: PastedAgentAnswer) {
        if let found = answer.patch { patch = found }
        guard hasSeveral else {
            reply = answer.reply
            return
        }
        var filled = 0
        for entry in threads {
            guard let found = answer.replies.first(where: { $0.number == entry.number }) else { continue }
            outcomes[entry.thread] = found.outcome
            guard !found.text.isEmpty else { continue }
            replies[entry.thread] = found.text
            filled += 1
        }
        notice = switch filled {
        case threads.count: nil
        case 0: "No numbered replies were found. Ask your agent to repeat them as \"Reply \(threads[0].number):\", \"Reply \(threads[1].number):\", or paste each one below."
        default: "Found \(filled) of \(threads.count) replies. Fill in the rest, or leave them empty to answer them yourself."
        }
    }

    private func submit() {
        isSubmitting = true
        let perThread = threadReplies
        let replyText = reply.trimmingCharacters(in: .whitespacesAndNewlines)
        let patchText = patch.trimmingCharacters(in: .whitespacesAndNewlines)
        Task {
            let result = await model.send(.submitOwnerResult(task.id, reply: replyText.isEmpty ? nil : replyText,
                                                             patch: patchText.isEmpty ? nil : patch, threadReplies: perThread))
            isSubmitting = false
            guard result != nil else { return }
            dismiss()
            // The next step of the review gate: the reply's preview (or the patch's when there is no reply).
            if !perThread.isEmpty {
                await model.openReplyBatch(task.id)
            } else if !replyText.isEmpty, task.origin.thread != nil {
                await model.send(.requestActionPreview(task.id, .postReply))
            } else if !patchText.isEmpty {
                await model.send(.requestActionPreview(task.id, .applyPatch))
            }
        }
    }
}
