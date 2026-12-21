import MergeCueCore
import SwiftUI

/// Result review (`ready_for_review`): a focused screen with the task's milestones on the left, the diff / tests /
/// reply in the middle, the agent's summary, test outcome, proposed reply and PR-head check on the right, and the
/// review gate at the bottom — apply the patch first; publishing is a separate, later action.
struct TaskReviewScreen: View {
    @Bindable var model: AppModel
    let record: TaskRecord
    @State private var showsActivity = false

    private var task: MCTask { record.task }
    private var snapshot: ChangeRequestSnapshot? { model.snapshot(task.origin.changeRequest) }

    var body: some View {
        HStack(spacing: 0) {
            ReviewMilestonesColumn(model: model, record: record, showsActivity: $showsActivity)
                .frame(width: 262)
                .background(Theme.sidebarBackground)
            Rectangle().fill(Theme.divider).frame(width: 1)
            VStack(alignment: .leading, spacing: 0) {
                header
                    .padding(.horizontal, 24)
                    .padding(.top, MainWindowMetrics.contentTopInset - 8)
                HStack(alignment: .top, spacing: 16) {
                    ReviewCenterCard(model: model, record: record)
                    ScrollView {
                        VStack(spacing: 14) {
                            CoveredItemsCard(model: model, record: record)
                            WhatChangedCard(record: record)
                            TestsCard(record: record, now: model.now)
                            ProposedReplyCard(model: model, record: record)
                            HeadCheckCard(record: record, snapshot: snapshot, syncedAt: model.account(task.origin.account)?.status.lastSuccessAt, now: model.now)
                        }
                    }
                    .scrollIndicators(.never)
                    // Room above and below the cards for their shadows, cancelled outside so the column still lines
                    // up with the center card; the end where cards scroll out of sight fades instead of cutting.
                    .contentMargins(.top, 8, for: .scrollContent)
                    .contentMargins(.bottom, 24, for: .scrollContent)
                    .scrollEdgeFade(length: 24)
                    .padding(.top, -8)
                    .shadowRoom()
                    .frame(width: 330)
                }
                .padding(.horizontal, 20)
                .padding(.top, 18)
                ReviewGateBar(model: model, record: record)
            }
        }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            BackButton { model.selectedTaskID = nil }
                .padding(.top, 4)
                .padding(.leading, -8)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 14) {
                    Text("Patch ready for review")
                        .scaledFont(Theme.screenTitle)
                        .foregroundStyle(Theme.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                    TaskStatusPillMenu(model: model, record: record, symbol: "checkmark.circle.fill")
                }
                Text("\(task.origin.providerKind.shortName)  ·  \(task.origin.changeRequestRef.repoFullPath) \(task.origin.providerKind.formattedNumber(task.origin.changeRequest.number))  ·  \(Presentation.taskOriginPhrase(record, snapshot: snapshot))")
                    .scaledFont(.system(size: 15))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 12)
            Button {
                model.showChangeRequest(task.origin.changeRequest, thread: task.origin.thread)
            } label: {
                Image(systemName: "book")
            }
            .buttonStyle(IconButtonStyle(size: 36, filled: false))
            .help("Show the \(task.origin.providerKind.changeRequestNoun)")
            .accessibilityLabel("Show the \(task.origin.providerKind.changeRequestNoun)")
            TaskActionsMenu(model: model, record: record)
        }
    }
}

/// Logo + the task's milestones (from its activity history) ending in "Waiting for your review".
struct ReviewMilestonesColumn: View {
    let model: AppModel
    let record: TaskRecord
    @Binding var showsActivity: Bool

    struct Milestone: Identifiable {
        var id: String
        var title: String
        var date: Date
        var failed = false
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Color.clear.frame(height: MainWindowMetrics.titlebarInset - 4)
            HStack(spacing: 12) {
                AppMark(size: 46)
                Text("MergeCue")
                    .scaledFont(.system(size: 22, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
            }
            .padding(.horizontal, 18)
            ThemeDivider()
                .padding(.top, 18)
                .padding(.horizontal, 12)
            VStack(alignment: .leading, spacing: 0) {
                let items = milestones
                ForEach(items) { milestone in
                    HStack(alignment: .top, spacing: 14) {
                        VStack(spacing: 0) {
                            Image(systemName: milestone.failed ? "xmark" : "checkmark")
                                .scaledFont(.system(size: 11, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: 24, height: 24)
                                .background(Circle().fill(milestone.failed ? Theme.critical : Theme.blue))
                            Rectangle().fill(Theme.borderStrong).frame(width: 1.5).frame(maxHeight: .infinity)
                        }
                        VStack(alignment: .leading, spacing: 3) {
                            Text(milestone.title)
                                .scaledFont(.system(size: 14.5, weight: .medium))
                                .foregroundStyle(Theme.textPrimary)
                                .fixedSize(horizontal: false, vertical: true)
                            Text(UIFormat.relative(from: milestone.date, now: model.now))
                                .scaledFont(.system(size: 13))
                                .foregroundStyle(Theme.textSecondary)
                                .help(UIFormat.dateTime(milestone.date))
                        }
                        .padding(.bottom, 26)
                    }
                    .padding(.horizontal, 18)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityElement(children: .combine)
                }
                HStack(alignment: .top, spacing: 14) {
                    Image(systemName: "arrow.trianglehead.clockwise")
                        .scaledFont(.system(size: 15, weight: .bold))
                        .foregroundStyle(Theme.cyan)
                        .frame(width: 24, height: 24)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Waiting for your review")
                            .scaledFont(.system(size: 14.5, weight: .semibold))
                            .foregroundStyle(Theme.textPrimary)
                        Text("Ready \(UIFormat.relative(from: readyAt, now: model.now) == "just now" ? "now" : UIFormat.relative(from: readyAt, now: model.now))")
                            .scaledFont(.system(size: 13))
                            .foregroundStyle(Theme.textSecondary)
                    }
                    Spacer(minLength: 0)
                }
                .padding(14)
                .glassCard(tint: Theme.accent)
                .padding(.horizontal, 8)
                .accessibilityElement(children: .combine)
            }
            .padding(.top, 22)
            Spacer(minLength: 12)
            Button {
                showsActivity.toggle()
            } label: {
                Label("Full activity · \(record.activities.count)", systemImage: "list.bullet.rectangle")
                    .scaledFont(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Theme.textSecondary)
            }
            .buttonStyle(PlainRowButtonStyle())
            .padding(.horizontal, 18)
            .padding(.bottom, 18)
            .popover(isPresented: $showsActivity, arrowEdge: .trailing) {
                ScrollView {
                    ActivityLog(record: record, now: model.now).padding(16)
                }
                .frame(width: 380, height: 420)
            }
        }
    }

    private var readyAt: Date {
        record.activities.last { $0.kind == .resultSubmitted }?.at ?? record.task.updatedAt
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

/// Changes / Tests / Reply with the file list and diff viewer.
struct ReviewCenterCard: View {
    @Bindable var model: AppModel
    let record: TaskRecord

    var body: some View {
        let files = record.artifact(.diff).map { DiffParser.parse($0.content) } ?? []
        let additions = files.reduce(0) { $0 + $1.additions }
        let deletions = files.reduce(0) { $0 + $1.deletions }
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                SegmentedTrack(options: ReviewTab.allCases, selection: $model.reviewTab, height: 34, equalWidths: false) { tab, selected in
                    Text(tab.title)
                        .scaledFont(.system(size: 14, weight: selected ? .semibold : .medium))
                        .foregroundStyle(selected ? Theme.textPrimary : Theme.textSecondary)
                        .frame(minWidth: 70)
                }
                .fixedSize()
                Spacer()
                if !files.isEmpty {
                    (Text("+\(additions)").foregroundStyle(Theme.mintText) + Text("  −\(deletions)").foregroundStyle(Theme.criticalText)
                        + Text("  ·  \(files.count) file\(files.count == 1 ? "" : "s")").foregroundStyle(Theme.textSecondary))
                        .scaledFont(.system(size: 13.5, weight: .medium).monospacedDigit())
                }
            }
            .padding(14)
            switch model.reviewTab {
            case .changes: changes(files)
            case .tests: tests
            case .reply: reply
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .cardBackground(Theme.panel, radius: 16)
    }

    @ViewBuilder
    private func changes(_ files: [DiffFile]) -> some View {
        if files.isEmpty {
            NothingSelected(title: "No code changes", symbol: "doc", message: "The agent didn't submit a diff for this task.")
        } else {
            let selected = files.first { $0.path == model.reviewSelectedFile } ?? files[0]
            VStack(spacing: 4) {
                ForEach(files) { file in
                    let isSelected = file.path == selected.path
                    Button {
                        model.reviewSelectedFile = file.path
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "doc.text")
                                .scaledFont(.system(size: 14))
                                .foregroundStyle(Theme.textSecondary)
                            Text(file.path.split(separator: "/").last.map(String.init) ?? file.path)
                                .scaledFont(.system(size: 14, weight: isSelected ? .semibold : .medium))
                                .foregroundStyle(Theme.textPrimary)
                                .help(file.path)
                            Spacer()
                            Text("+\(file.additions)").foregroundStyle(Theme.mintText)
                            Text("−\(file.deletions)").foregroundStyle(Theme.criticalText)
                        }
                        .scaledFont(.system(size: 13.5, weight: .medium).monospacedDigit())
                        .padding(.horizontal, 14)
                        .padding(.vertical, 4)
                        .frame(minHeight: 40)
                        .background(SmoothRect().fill(isSelected ? Theme.surfaceSelected : .clear))
                        .overlay(SmoothRect().strokeBorder(isSelected ? Theme.accent.opacity(0.7) : .clear, lineWidth: 1.2))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(PlainRowButtonStyle())
                    .accessibilityLabel("\(file.path), \(file.additions) additions, \(file.deletions) deletions")
                    .accessibilityAddTraits(isSelected ? [.isSelected] : [])
                }
            }
            .padding(.horizontal, 14)
            DiffFileCard(file: selected)
                .padding(14)
        }
    }

    @ViewBuilder
    private var tests: some View {
        if let artifact = record.artifact(.testRun) {
            ScrollView {
                TestRunDetail(artifact: artifact, now: model.now).padding(16)
            }
        } else {
            NothingSelected(title: "No test run reported", symbol: "flask",
                            message: "The agent didn't report a test run. Review the diff carefully before applying.")
        }
    }

    @ViewBuilder
    private var reply: some View {
        if let reply = record.task.proposedReply {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text(reply)
                        .scaledFont(Theme.body)
                        .foregroundStyle(Theme.textPrimary)
                        .lineSpacing(3)
                        .textSelection(.enabled)
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .cardBackground(Theme.surfaceSunken, radius: 12)
                    Text("Posting happens only after you approve a preview of exactly this text. Use Publish changes below.")
                        .scaledFont(.system(size: 12))
                        .foregroundStyle(Theme.textSecondary)
                }
                .padding(16)
            }
        } else {
            NothingSelected(title: "No reply proposed", symbol: "bubble.left", message: "The agent didn't draft a reply for this task.")
        }
    }
}

/// One file of the diff: path header, hunk headers, numbered red/green rows.
struct DiffFileCard: View {
    let file: DiffFile
    @State private var viewport: CGSize = .zero

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "doc.text")
                    .foregroundStyle(Theme.textSecondary)
                Text(file.path)
                    .scaledFont(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.head)
                    .textSelection(.enabled)
                Spacer()
                Menu {
                    Button("Copy Path") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(file.path, forType: .string)
                    }
                } label: {
                    Image(systemName: "ellipsis").foregroundStyle(Theme.textSecondary).frame(width: 24, height: 20)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .accessibilityLabel("File actions")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 4)
            .frame(minHeight: 42)
            ThemeDivider()
            ScrollView([.vertical, .horizontal]) {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(file.lines) { line in
                        if line.kind == .hunk {
                            Text(line.text)
                                .scaledFont(.system(size: 11.5, design: .monospaced))
                                .foregroundStyle(Theme.textSecondary)
                                .fixedSize()
                                .padding(.leading, 60)
                                .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
                                .background(Theme.surfaceSunken)
                        } else if line.kind != .meta {
                            CodeLineRow(line: line)
                        }
                    }
                }
                .padding(.bottom, 8)
                .frame(minWidth: viewport.width, minHeight: viewport.height, alignment: .topLeading)
            }
            .onGeometryChange(for: CGSize.self) { $0.size } action: { viewport = $0 }
        }
        // Clip the rows, then add the glass: clipping after the glass would cut its shadow in a hard line.
        .clipShape(SmoothRect())
        .cardBackground(Theme.surface, radius: 12)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Diff of \(file.path)")
    }
}
