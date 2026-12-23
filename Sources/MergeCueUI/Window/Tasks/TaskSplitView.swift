import MergeCueCore
import SwiftUI

/// A task's screen with, on its right, the pull request or the full activity in a split view (D135): reading them
/// never takes the task away.
struct TaskSplitView<Content: View>: View {
    let model: AppModel
    let record: TaskRecord
    @ViewBuilder var content: Content
    @State private var drag: SplitDrag?
    @Environment(\.textScale) private var textScale

    var body: some View {
        GeometryReader { proxy in
            let total = proxy.size.width
            let panel = model.openTaskPanel
            let layout = SplitLayout(total: total, columns: SplitColumn.task(panel: panel != nil, total: total, textScale: textScale),
                                     saved: model.splitWidths, drag: drag)
            HStack(spacing: 0) {
                if layout.shows(0) {
                    content
                        .environment(\.taskContentWidth, layout.widths[0])
                        // Set, not proposed: content that would rather be wide must not push the panel out of the window.
                        .frame(width: layout.widths[0], alignment: .leading)
                        .frame(maxHeight: .infinity)
                }
                if let panel {
                    HStack(spacing: 0) {
                        if layout.showsLine(before: 1) { SplitLine(model: model, layout: layout, total: total, line: 1, drag: $drag) }
                        side(panel)
                            .padding(.top, MainWindowMetrics.contentTopInset - 8)
                            .padding(.bottom, 14)
                            .padding(.trailing, 14)
                            .frame(width: layout.widths[1], alignment: .leading)
                    }
                    .frame(maxHeight: .infinity)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
                }
            }
            .frame(width: total, alignment: .leading)
            .animation(Motion.smooth, value: panel)
        }
    }

    @ViewBuilder
    private func side(_ panel: TaskSidePanel.Kind) -> some View {
        switch panel {
        case .changeRequest:
            ChangeRequestPanel(model: model, changeRequest: record.task.origin.changeRequest, focus: nil,
                               onClose: { model.closeTaskPanel() })
        case .activity:
            TaskActivityPanel(model: model, record: record)
        }
    }
}

nonisolated extension SplitColumn {
    /// The task, and the pull request or the activity beside it.
    static func task(panel: Bool, total: CGFloat, textScale: CGFloat) -> [SplitColumn] {
        let content = SplitMetrics.minimum(480, textScale: textScale)
        let task = SplitColumn(minimum: content, standard: content, isFlexible: true)
        guard panel else { return [task] }
        return [task, SplitColumn(key: "taskPanel", minimum: SplitMetrics.minimum(SplitMetrics.detail, textScale: textScale), standard: total * 0.42)]
    }
}

extension EnvironmentValues {
    /// How wide the task's own screen is, next to its split view (D135).
    @Entry var taskContentWidth: CGFloat = 1_100
}

/// Everything that happened on the task, newest first.
private struct TaskActivityPanel: View {
    let model: AppModel
    let record: TaskRecord

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Group {
                ScrollView {
                    ActivityLog(record: record, now: model.now)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 22)
                        .padding(.bottom, 22)
                }
                .scrollEdgeFade()
            }
            .scrollHeader {
                HStack(spacing: 10) {
                    Text("Full activity")
                        .scaledFont(.system(size: 19, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                    CountBadge(count: record.activities.count, highlighted: false)
                    Spacer(minLength: 8)
                    Button { model.closeTaskPanel() } label: { Image(systemName: "xmark") }
                        .buttonStyle(IconButtonStyle(size: 28))
                        .help("Close (⌘W)")
                        .accessibilityLabel("Close activity")
                }
                .padding(.horizontal, 22)
                .padding(.top, 20)
                .padding(.bottom, 14)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

/// The icons at the top right of a result: the pull request and the full activity, each in the split view.
struct TaskPanelButtons: View {
    let model: AppModel
    let record: TaskRecord

    var body: some View {
        let noun = record.task.origin.providerKind.changeRequestNoun
        HStack(spacing: 4) {
            button(.changeRequest, symbol: "book", title: "the \(noun)")
            button(.activity, symbol: "list.bullet.rectangle", title: "the full activity")
        }
    }

    private func button(_ kind: TaskSidePanel.Kind, symbol: String, title: String) -> some View {
        let isOpen = model.openTaskPanel == kind
        let label = (isOpen ? "Close " : "Show ") + title
        return Button { model.toggleTaskPanel(kind, for: record) } label: {
            Image(systemName: symbol)
                .foregroundStyle(isOpen ? Theme.accentText : Theme.textSecondary)
        }
        .buttonStyle(IconButtonStyle(size: 36, filled: isOpen))
        .help(label)
        .accessibilityLabel(label)
        .accessibilityAddTraits(isOpen ? [.isSelected] : [])
    }
}

/// How the task got here, in one row under the title: requested, started, patch, tests, waiting for the review.
/// Without room for the words, the steps are their marks and the last one keeps its text.
struct ReviewMilestonesRow: View {
    let model: AppModel
    let record: TaskRecord

    struct Milestone: Identifiable {
        var id: String
        var title: String
        var date: Date
        var failed = false
    }

    var body: some View {
        let items = milestones
        ViewThatFits(in: .horizontal) {
            row(items, titled: true)
            row(items, titled: false)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Progress")
    }

    private func row(_ items: [Milestone], titled: Bool) -> some View {
        HStack(spacing: 10) {
            ForEach(items) { milestone in
                HStack(spacing: 8) {
                    Image(systemName: milestone.failed ? "xmark" : "checkmark")
                        .scaledFont(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 20, height: 20)
                        .background(Circle().fill(milestone.failed ? Theme.critical : Theme.blue))
                    if titled { words(milestone.title, UIFormat.relative(from: milestone.date, now: model.now)) }
                }
                .help("\(milestone.title), \(UIFormat.dateTime(milestone.date))")
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(milestone.title), \(UIFormat.relative(from: milestone.date, now: model.now))")
                Rectangle().fill(Theme.borderStrong).frame(minWidth: 10, idealWidth: 10, maxWidth: 36).frame(height: 1.5)
                    .accessibilityHidden(true)
            }
            HStack(spacing: 8) {
                Image(systemName: "arrow.trianglehead.clockwise")
                    .scaledFont(.system(size: 13, weight: .bold))
                    .foregroundStyle(Theme.cyan)
                    .frame(width: 20, height: 20)
                    .accessibilityHidden(true)
                words("Waiting for your review", readyText, isCurrent: true)
            }
            .padding(.leading, 10)
            .padding(.trailing, 16)
            .padding(.vertical, 7)
            .cardSurface(tint: Theme.accent)
            .fixedSize()
            .accessibilityElement(children: .combine)
        }
    }

    private func words(_ title: String, _ detail: String, isCurrent: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title)
                .scaledFont(.system(size: 12.5, weight: isCurrent ? .semibold : .medium))
                .foregroundStyle(Theme.textPrimary)
            Text(detail)
                .scaledFont(.system(size: 11.5))
                .foregroundStyle(Theme.textSecondary)
        }
        .lineLimit(1)
        .fixedSize()
    }

    private var readyText: String {
        let at = record.activities.last { $0.kind == .resultSubmitted }?.at ?? record.task.updatedAt
        let relative = UIFormat.relative(from: at, now: model.now)
        return "Ready \(relative == "just now" ? "now" : relative)"
    }

    /// Trigger → claimed → patch prepared → tests finished (only what the history contains).
    var milestones: [Milestone] {
        let task = record.task
        let snapshot = model.snapshot(task.origin.changeRequest)
        var result: [Milestone] = []
        let author = Presentation.requesterName(record, snapshot: snapshot)
        let triggerTitle = switch task.type {
        case .fixReview: author.map { "\($0) requested a change" } ?? "Change requested"
        case .addressSuggestion: author.map { "\($0) suggested a change" } ?? "Code suggestion"
        case .draftReply: author.map { "\($0) asked a question" } ?? "Reviewer question"
        case .investigateCI: "CI failed"
        case .review: "Review requested"
        }
        let triggerDate = task.origin.thread.flatMap { snapshot?.thread($0)?.rootComment?.createdAt } ?? task.trigger.capturedAt
        result.append(Milestone(id: "trigger", title: triggerTitle, date: triggerDate))
        if let claim = record.activities.first(where: { $0.kind == .claimed }) {
            result.append(Milestone(id: claim.id, title: "\(claim.actorName ?? task.lease?.agentName ?? "The agent") started", date: claim.at))
        }
        if let changes = record.activities.last(where: { $0.kind == .changesReported }) {
            result.append(Milestone(id: changes.id, title: "Patch prepared", date: changes.at))
        } else if let diff = record.artifact(.diff) {
            result.append(Milestone(id: diff.id, title: "Patch prepared", date: diff.createdAt))
        }
        if let tests = record.activities.last(where: { $0.kind == .testsReported }) {
            let failed = Presentation.testSummary(record)?.outcome == .failed
            result.append(Milestone(id: tests.id, title: failed ? "Tests failed" : "Tests finished", date: tests.at, failed: failed))
        }
        return result
    }
}
