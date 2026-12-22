import MergeCueCore
import SwiftUI

/// Open tasks grouped by what they need: ready for review, a decision, active. Finished tasks (done, cancelled,
/// dismissed) are hidden here and listed on their own screen (`FinishedTaskList`). Selecting one opens its
/// handoff / progress / review screen.
struct TaskList: View {
    @Bindable var model: AppModel

    var body: some View {
        if model.showsFinishedTasks {
            FinishedTaskList(model: model)
        } else {
            openTasks
        }
    }

    private var openTasks: some View {
        let groups = TaskGroup.allCases.filter { $0 != .finished }.map { group in
            (group, model.state.tasks.filter { TaskGroup.group(for: $0.task.state) == group }.sorted { $0.task.updatedAt > $1.task.updatedAt })
        }
        let finishedCount = model.state.tasks.filter(FinishedTasks.isFinished).count
        let hasOpenTasks = groups.contains { !$0.1.isEmpty }
        return VStack(alignment: .leading, spacing: 0) {
            Group {
                if model.state.tasks.isEmpty {
                    NothingSelected(title: "No tasks yet", symbol: "sparkles",
                                    message: "Use Fix now, Address with AI, Draft reply or Investigate with AI on an inbox item to create one.")
                } else if !hasOpenTasks {
                    NothingSelected(title: "No open tasks", symbol: "checkmark.circle",
                                    message: "Everything is finished. Finished tasks are under Finished, at the top right.")
                } else {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 10) {
                            ForEach(groups, id: \.0) { group, records in
                                if !records.isEmpty {
                                    Text("\(group.title)  ·  \(records.count)")
                                        .scaledFont(.system(size: 14, weight: .medium))
                                        .foregroundStyle(Theme.textSecondary)
                                        .padding(.top, 14)
                                        .accessibilityAddTraits(.isHeader)
                                    ForEach(records) { record in
                                        TaskCard(model: model, record: record)
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, 28)
                        .padding(.bottom, 24)
                        .frame(maxWidth: 980, alignment: .leading)
                        // The list itself spans the window, so its scroller sits at the edge.
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .scrollEdgeFade()
                    .auroraFollowsScroll()
                }
            }
            .scrollHeader {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline) {
                        ScreenBackButton(model: model)
                        Text("Tasks")
                            .scaledFont(Theme.largeTitle)
                            .foregroundStyle(Theme.textPrimary)
                            .accessibilityAddTraits(.isHeader)
                        Spacer(minLength: 12)
                        if finishedCount > 0 {
                            Button {
                                model.showsFinishedTasks = true
                            } label: {
                                Label("Finished  ·  \(finishedCount)", systemImage: "checkmark.circle")
                            }
                            .help("Show done, cancelled and dismissed tasks, grouped by pull request")
                        }
                    }
                    Text("\(model.state.tasks.filter { !$0.task.isTerminal }.count) active · handed to your agent through MergeCue MCP")
                        .scaledFont(.system(size: 15))
                        .foregroundStyle(Theme.textSecondary)
                }
                .padding(.horizontal, 28)
                .padding(.top, MainWindowMetrics.contentTopInset)
                .padding(.bottom, 8)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

struct TaskCard: View {
    let model: AppModel
    let record: TaskRecord
    @State private var isHovering = false

    var body: some View {
        let task = record.task
        let snapshot = model.snapshot(task.origin.changeRequest)
        let color = TaskStateStyle.color(record)
        Button {
            model.showTask(task.id)
        } label: {
            HStack(spacing: 16) {
                ProviderBadge(kind: task.origin.providerKind, size: 42, style: .tile)
                VStack(alignment: .leading, spacing: 5) {
                    Text("\(task.origin.providerKind.shortName) · \(task.origin.changeRequestRef.repoFullPath) \(task.origin.providerKind.formattedNumber(task.origin.changeRequest.number))")
                        .scaledFont(.system(size: 12.5))
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                    Text(Presentation.taskTitle(record, snapshot: snapshot))
                        .scaledFont(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                    Text(Presentation.taskHeadline(record, snapshot: snapshot, now: model.now))
                        .scaledFont(.system(size: 12.5))
                        .foregroundStyle(task.state == .failed ? Theme.critical : Theme.textSecondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                if !task.attachments.isEmpty {
                    Chip(text: "\(task.coveredItemCount) items", symbol: "link")
                        .help("This task covers \(task.coveredItemCount) items from this \(task.origin.providerKind.changeRequestNoun)")
                }
                if record.hasRealClaim { WorkingSpinner(size: 22) }
                StatusPill(text: TaskStateStyle.label(record), color: color, textColor: TaskStateStyle.textColor(record), showsDot: true, size: 11.5, cueSymbol: TaskStateStyle.symbol(record))
                Text(UIFormat.compactAge(from: task.updatedAt, now: model.now))
                    .scaledFont(.system(size: 12).monospacedDigit())
                    .foregroundStyle(Theme.textTertiary)
                    .frame(width: 34, alignment: .trailing)
                Image(systemName: "chevron.right")
                    .scaledFont(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Theme.textTertiary)
            }
            .padding(Theme.cardPadding)
            .selectableCard(isSelected: false, isHovering: isHovering)
        }
        .buttonStyle(PlainRowButtonStyle())
        .onSettledHover { isHovering = $0 }
        .contextMenu {
            Button("Open") { model.showTask(task.id) }
            Section("Set Status") { TaskStatusMenuItems(model: model, task: task) }
            Divider()
            Button("Show \(task.origin.providerKind.changeRequestAbbreviation) Details") { model.showChangeRequest(task.origin.changeRequest, thread: task.origin.thread) }
        }
        .help("Task \(task.id.rawValue)")
        .accessibilityLabel("Task: \(Presentation.taskTitle(record, snapshot: snapshot)), \(TaskStateStyle.label(record))")
    }
}
