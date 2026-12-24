import MergeCueCore
import SwiftUI

/// "Fix all feedback" results (D99): every reply the agent proposed, one checkbox each, approved together. Posting
/// still goes reply by reply through the review gate (fresh preview, approval, write policy, head and thread re-read).
struct ReplyBatchSheet: View {
    let model: AppModel
    let batch: ReplyBatch
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header
            ScrollView {
                VStack(spacing: 12) {
                    ForEach(batch.entries) { entry in
                        ReplyBatchRow(model: model, taskID: batch.taskID, entry: entry, isEditable: batch.phase == .reviewing)
                    }
                }
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .scrollEdgeFade()
            .shadowRoom()
            .frame(minHeight: 200, maxHeight: 460)
            if batch.phase == .reviewing, let reason = batch.entries.compactMap(\.blockedReason).first(where: { $0.contains("Settings") }) {
                HStack(spacing: 10) {
                    Image(systemName: "hand.raised.fill").foregroundStyle(Theme.critical)
                    Text(reason)
                        .scaledFont(.system(size: 13))
                        .foregroundStyle(Theme.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    Button("Open Settings") {
                        close()
                        model.showSettings(.accounts)
                    }
                    .buttonStyle(SecondaryButtonStyle(size: .small))
                }
                .padding(Theme.cardPadding)
                .cardSurface(tint: Theme.critical)
            }
            if let reason = batch.stopReason {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "hand.raised.fill").foregroundStyle(Theme.critical)
                    Text("Stopped: \(reason) Nothing after this reply was posted.")
                        .scaledFont(.system(size: 13))
                        .foregroundStyle(Theme.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(Theme.cardPadding)
                .cardSurface(tint: Theme.critical)
            }
            footer
        }
        .padding(24)
        .frame(width: 720)
        .background(Theme.panel)
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: "bubble.left.and.bubble.right")
                .scaledFont(.system(size: 19, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(SmoothRect().fill(Theme.brandGradientDiagonal))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(batch.title)
                    .scaledFont(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Text("Only checked replies are posted, one at a time. MergeCue re-reads each thread right before posting, skips one that changed, and stops if new commits were pushed.")
                    .scaledFont(.system(size: 12.5))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 10) {
            Text(summary)
                .scaledFont(.system(size: 12.5))
                .foregroundStyle(Theme.textSecondary)
            Spacer()
            switch batch.phase {
            case .reviewing:
                Button("Cancel", role: .cancel) { close() }
                    .buttonStyle(SecondaryButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Button(ApprovalCopy.postReplies(batch.includedCount)) {
                    Task { await model.postReplyBatch() }
                }
                .buttonStyle(GradientButtonStyle())
                .keyboardShortcut(.defaultAction)
                .disabled(batch.includedCount == 0)
            case .posting:
                ProgressView().controlSize(.small)
                Text("Posting…")
                    .scaledFont(.system(size: 13))
                    .foregroundStyle(Theme.textSecondary)
            case .finished:
                Button("Done") { close() }
                    .buttonStyle(GradientButtonStyle())
                    .keyboardShortcut(.defaultAction)
            }
        }
    }

    private var summary: String {
        let withReply = batch.entries.filter { $0.reply != nil }.count
        let needsYou = batch.entries.filter { $0.outcome == .needsHuman }.count
        if batch.phase == .finished {
            let posted = batch.entries.filter { if case .posted = $0.status { true } else { false } }.count
            let left = batch.entries.count - posted
            return "\(posted) posted" + (left > 0 ? " · \(left) left for you to answer" : "")
        }
        var text = "\(batch.includedCount) of \(withReply) replies checked"
        if needsYou > 0 { text += " · \(needsYou) left for you to answer" }
        return text
    }

    private func close() {
        model.replyBatch = nil
        dismiss()
    }
}

/// One thread of the batch: checkbox, where and who, the agent's outcome, the reply, and its gate status.
private struct ReplyBatchRow: View {
    let model: AppModel
    let taskID: TaskID
    let entry: ReplyBatchEntry
    let isEditable: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Toggle(isOn: included) {
                    HStack(spacing: 6) {
                        Text(entry.location)
                            .scaledFont(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Theme.textPrimary)
                        if let reviewer = entry.reviewer {
                            Text("· \(reviewer)")
                                .scaledFont(.system(size: 13))
                                .foregroundStyle(Theme.textSecondary)
                        }
                    }
                }
                .toggleStyle(.checkbox)
                .disabled(!isEditable || !entry.canPost)
                Spacer()
                Chip(text: entry.outcome.displayName, symbol: symbol, tone: tone)
            }
            if let quote = entry.quote {
                Text(quote)
                    .scaledFont(.system(size: 12))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(2)
            }
            if let reply = entry.reply {
                if isEditable, let record = model.task(taskID) {
                    ReplyEditor(model: model, record: record, thread: entry.thread, minHeight: 20)
                } else {
                    Text(reply)
                        .scaledFont(Theme.body)
                        .foregroundStyle(Theme.textPrimary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                Text("No reply proposed. Answer this one yourself.")
                    .scaledFont(.system(size: 12.5))
                    .foregroundStyle(Theme.textSecondary)
            }
            if let reason = entry.reason {
                Label(reason, systemImage: "text.bubble")
                    .scaledFont(.system(size: 12))
                    .foregroundStyle(Theme.textSecondary)
                    .help("The agent's reason. Shown to you only, never posted.")
            }
            if let blocked = entry.blockedReason {
                Label(blocked, systemImage: "hand.raised")
                    .scaledFont(.system(size: 12))
                    .foregroundStyle(Theme.criticalText)
            }
            ForEach(entry.warnings, id: \.self) { warning in
                Label(warning, systemImage: "info.circle")
                    .scaledFont(.system(size: 11.5))
                    .foregroundStyle(Theme.textTertiary)
            }
            statusLine
        }
        .padding(Theme.cardPadding)
        .cardSurface()
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private var statusLine: some View {
        switch entry.status {
        case .pending: EmptyView()
        case .posted:
            Label("Posted", systemImage: "checkmark.circle.fill").foregroundStyle(Theme.mintText).scaledFont(.system(size: 12.5, weight: .medium))
        case .declined:
            Label("Not posted (declined)", systemImage: "minus.circle").foregroundStyle(Theme.textSecondary).scaledFont(.system(size: 12.5))
        case .skipped(let message):
            Label(message, systemImage: "minus.circle").foregroundStyle(Theme.textSecondary).scaledFont(.system(size: 12.5))
        case .failed(let message):
            Label(message, systemImage: "exclamationmark.triangle.fill").foregroundStyle(Theme.criticalText).scaledFont(.system(size: 12.5))
        }
    }

    private var included: Binding<Bool> {
        Binding(
            get: { entry.isIncluded && entry.canPost },
            set: { value in
                guard let index = model.replyBatch?.entries.firstIndex(where: { $0.id == entry.id }) else { return }
                model.replyBatch?.entries[index].isIncluded = value
            }
        )
    }

    private var symbol: String {
        switch entry.outcome {
        case .addressed: "checkmark"
        case .needsHuman: "person.fill.questionmark"
        case .declined: "xmark"
        }
    }

    private var tone: Tone {
        switch entry.outcome {
        case .addressed: .success
        case .needsHuman: .attention
        case .declined: .neutral
        }
    }
}

/// A Fix all result's replies (D99): how many per outcome, and the one sheet that approves them.
struct ThreadRepliesSummary: View {
    let model: AppModel
    let record: TaskRecord

    var body: some View {
        let replies = record.task.threadReplies
        let postable = replies.filter { $0.postableReply != nil }.count
        VStack(alignment: .leading, spacing: 10) {
            ForEach(ThreadReplyOutcome.allCases, id: \.self) { outcome in
                let count = replies.filter { $0.outcome == outcome }.count
                if count > 0 {
                    Label("\(count) \(outcome.displayName.lowercased())", systemImage: symbol(outcome))
                        .scaledFont(.system(size: 13))
                        .foregroundStyle(outcome == .needsHuman ? Theme.waitingText : Theme.textSecondary)
                }
            }
            let uncovered = record.task.coveredThreads.count - replies.count
            if uncovered > 0 {
                Label("\(uncovered) without an answer from the agent", systemImage: "questionmark.circle")
                    .scaledFont(.system(size: 13))
                    .foregroundStyle(Theme.waitingText)
            }
            Button(postable == 1 ? "Review 1 reply…" : "Review \(postable) replies…") { Task { await model.openReplyBatch(record.id) } }
                .buttonStyle(SecondaryButtonStyle(size: .small))
                .disabled(postable == 0 || record.task.state != .readyForReview)
                .help("Every reply in one sheet. Each one is still previewed and approved before it is posted.")
        }
    }

    private func symbol(_ outcome: ThreadReplyOutcome) -> String {
        switch outcome {
        case .addressed: "checkmark.circle"
        case .needsHuman: "person.fill.questionmark"
        case .declined: "xmark.circle"
        }
    }
}
