import MergeCueCore
import SwiftUI

/// A Review with AI task's result in the Tasks screen (D101): its findings as draft comments, like the side panel.
struct ReviewFindingsScreen: View {
    let model: AppModel
    let record: TaskRecord

    private var task: MCTask { record.task }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                BackButton { model.selectedTaskID = nil }
                    .padding(.leading, -6)
                HStack(alignment: .top, spacing: 16) {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 16) {
                            Text(Presentation.taskTitle(record, snapshot: model.snapshot(task.origin.changeRequest)))
                                .scaledFont(Theme.screenTitle)
                                .foregroundStyle(Theme.textPrimary)
                                .lineLimit(1)
                                .accessibilityAddTraits(.isHeader)
                            TaskStatusPillMenu(model: model, record: record, symbol: task.state == .done ? "checkmark.circle.fill" : "text.bubble")
                        }
                        Text("\(task.origin.providerKind.shortName)  ·  \(task.origin.changeRequestRef.repoFullPath) \(task.origin.providerKind.formattedNumber(task.origin.changeRequest.number))")
                            .scaledFont(.system(size: 15))
                            .foregroundStyle(Theme.textSecondary)
                    }
                    Spacer(minLength: 12)
                    Button("Show \(task.origin.providerKind.changeRequestAbbreviation)") {
                        model.showChangeRequest(task.origin.changeRequest, thread: nil)
                    }
                    .buttonStyle(SecondaryButtonStyle(size: .small))
                    TaskActionsMenu(model: model, record: record)
                }
                .padding(.top, 8)
                FindingsPanel(model: model, record: record)
                    .frame(maxWidth: 860, alignment: .leading)
                    .padding(.top, 24)
            }
            .padding(.horizontal, 28)
            .padding(.top, MainWindowMetrics.contentTopInset - 8)
            .padding(.bottom, 24)
        }
        // Room inside the scroll view so the cards' shadows aren't cut at its edges.
        .contentMargins(.bottom, 28, for: .scrollContent)
    }
}
