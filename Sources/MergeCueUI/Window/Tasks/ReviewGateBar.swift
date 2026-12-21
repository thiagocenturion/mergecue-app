import MergeCueCore
import SwiftUI

// MARK: - Review gate

/// Apply reviewed patch · Discard · "Nothing is pushed or posted without your approval." · Publish changes.
struct ReviewGateBar: View {
    let model: AppModel
    let record: TaskRecord

    var body: some View {
        let task = record.task
        let hasDiff = record.artifact(.diff) != nil
        let approved = Set(task.approvals.filter { $0.decision == .approved }.map(\.action))
        let applied = approved.contains(.applyPatch)
        let canPublish = !hasDiff || applied
        let canReply = task.proposedReply != nil && task.origin.thread != nil
        HStack(spacing: 16) {
            if hasDiff {
                Button {
                    Task { await model.send(.requestActionPreview(task.id, .applyPatch)) }
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: applied ? "checkmark.circle.fill" : "checkmark.circle")
                            .scaledFont(.system(size: 19, weight: .medium))
                        Text(applied ? "Patch applied" : "Apply reviewed patch")
                    }
                    .lineLimit(1)
                    .padding(.horizontal, 12)
                }
                .buttonStyle(GradientButtonStyle(size: .large))
                .fixedSize()
                .disabled(applied)
                .keyboardShortcut(.return, modifiers: .command)
                .help("Preview the exact patch and approve applying it to your local checkout (⌘↩)")
            }
            Button {
                Task { await model.send(.rejectResult(task.id, note: nil)) }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "trash")
                    Text("Discard")
                }
                .lineLimit(1)
                .padding(.horizontal, 12)
            }
            .buttonStyle(SecondaryButtonStyle(size: .large))
            .fixedSize()
            .help("Reject this result and put the task back in the queue for an agent")
            SendBackButton(model: model, record: record)
            // The reassurance gives way first when the bar is narrow; the buttons keep one line each.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 16) {
                    Rectangle().fill(Theme.divider).frame(width: 1, height: 34)
                    Text("Nothing is pushed or posted without your approval.")
                        .scaledFont(.system(size: 14))
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(2)
                        .frame(minWidth: 180, alignment: .leading)
                }
                Color.clear.frame(width: 0, height: 0)
            }
            .help("Nothing is pushed or posted without your approval.")
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 6) {
                Menu {
                    if task.threadReplies.isEmpty {
                        Button("Post reply…") { Task { await model.send(.requestActionPreview(task.id, .postReply)) } }
                            .disabled(!canReply || approved.contains(.postReply))
                    } else {
                        // A Fix all result (D99): every reply in one sheet, each still approved through its own preview.
                        let count = task.threadReplies.filter { $0.postableReply != nil }.count
                        Button(count == 1 ? "Review 1 reply…" : "Review \(count) replies…") { Task { await model.openReplyBatch(task.id) } }
                            .disabled(count == 0)
                    }
                    Button("Resolve thread…") { Task { await model.send(.requestActionPreview(task.id, .resolveThread)) } }
                        .disabled(task.origin.thread == nil || approved.contains(.resolveThread))
                    Divider()
                    Button("Mark done") { Task { await model.send(.markTaskDone(task.id)) } }
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "square.and.arrow.up")
                        Text("Publish changes")
                    }
                    .scaledFont(.system(size: 14, weight: .medium))
                    .foregroundStyle(canPublish ? Theme.textPrimary : Theme.textTertiary)
                    .padding(.horizontal, 22)
                    .padding(.vertical, 4)
                    .frame(minHeight: 40)
                    .glassShape(Capsule(), fallback: Theme.surfaceRaised.opacity(canPublish ? 1 : 0.5))
                    .contentShape(Capsule())
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .menuIndicator(.hidden)
                .fixedSize()
                .disabled(!canPublish)
                .help(canPublish ? "Post the reply or resolve the thread, each with its own preview and approval" : "Apply the patch first")
                .accessibilityLabel(canPublish ? "Publish changes" : "Publish changes, available after applying the patch")
                Text(hasDiff ? "Applies patch first. Publishing comes next." : "Each action shows a preview first.")
                    .scaledFont(.system(size: 11.5))
                    .foregroundStyle(Theme.textSecondary)
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
        .background(Theme.contentBackground)
        .overlay(alignment: .top) { ThemeDivider() }
        .padding(.top, 16)
    }
}
