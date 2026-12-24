import MergeCueCore
import SwiftUI

/// "Fix all feedback" (D128): every open comment and failing check with a checkbox, all checked to start with. What
/// stays checked goes to the agent as one task, with or without MCP.
struct FeedbackSelectionSheet: View {
    let model: AppModel

    var body: some View {
        if let selection = model.feedbackSelection {
            VStack(alignment: .leading, spacing: 16) {
                header(selection)
                ScrollView {
                    VStack(spacing: 10) {
                        ForEach(selection.rows) { row in
                            FeedbackSelectionRow(row: row, isOn: binding(row))
                        }
                    }
                    .padding(.top, 8)
                    .padding(.bottom, 24)
                }
                .scrollEdgeFade()
                .shadowRoom()
                .frame(minHeight: 160, maxHeight: 440)
                footer(selection)
            }
            .padding(24)
            .frame(width: 640)
            .background(Theme.panel)
        }
    }

    private func header(_ selection: FeedbackSelection) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(selection.title)
                .scaledFont(.system(size: 17, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Text(selection.overview)
                .scaledFont(.system(size: 13, weight: .medium))
                .foregroundStyle(Theme.textPrimary)
            Text("Everything you check goes to your agent as one task. You approve each reply before it is posted.")
                .scaledFont(.system(size: 12.5))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func footer(_ selection: FeedbackSelection) -> some View {
        let allSelected = selection.available.allSatisfy { selection.selected.contains($0.id) }
        return HStack(spacing: 10) {
            Button(allSelected ? "Uncheck All" : "Check All") {
                model.feedbackSelection?.selected = allSelected ? [] : Set(selection.available.map(\.id))
            }
            .buttonStyle(SecondaryButtonStyle())
            .disabled(selection.available.isEmpty)
            Spacer()
            Button("Cancel", role: .cancel) { model.feedbackSelection = nil }
                .buttonStyle(SecondaryButtonStyle())
                .keyboardShortcut(.cancelAction)
            Button(selection.actionTitle) { Task { await model.startSelectedFeedback() } }
                .buttonStyle(GradientButtonStyle())
                .keyboardShortcut(.defaultAction)
                .disabled(selection.selected.isEmpty)
        }
    }

    private func binding(_ row: FeedbackSelection.Row) -> Binding<Bool> {
        Binding(
            get: { model.feedbackSelection?.selected.contains(row.id) ?? false },
            set: { isOn in
                if isOn { model.feedbackSelection?.selected.insert(row.id) } else { model.feedbackSelection?.selected.remove(row.id) }
            }
        )
    }
}

/// One comment or check: checkbox, where, who, and its first line.
private struct FeedbackSelectionRow: View {
    let row: FeedbackSelection.Row
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Image(systemName: row.isCheck ? "xmark.octagon" : "text.bubble")
                        .foregroundStyle(row.isCheck ? Theme.criticalText : Theme.textSecondary)
                        .accessibilityLabel(row.isCheck ? "Failing check" : "Review comment")
                    Text(row.title)
                        .scaledFont(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    if let reviewer = row.reviewer {
                        Text("· \(reviewer)")
                            .scaledFont(.system(size: 13))
                            .foregroundStyle(Theme.textSecondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 6)
                    if row.task != nil {
                        Chip(text: "In a task", symbol: "link")
                    } else if row.isOutdated {
                        Chip(text: "Outdated", symbol: "clock.arrow.circlepath")
                    }
                }
                if let quote = row.quote, !quote.isEmpty {
                    Text(UIFormat.untrustedDisplay(quote))
                        .scaledFont(.system(size: 12.5))
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.leading, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .toggleStyle(.checkbox)
        .disabled(row.task != nil)
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .cardSurface()
    }
}
