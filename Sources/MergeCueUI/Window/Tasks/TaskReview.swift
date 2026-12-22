import MergeCueCore
import SwiftUI

/// Result review (`ready_for_review`): the task's milestones in a row under the title, the diff / tests / reply in the
/// middle, the agent's summary, test outcome, proposed reply and PR-head check on the right, and the review gate at
/// the bottom — apply the patch first; publishing is a separate, later action.
struct TaskReviewScreen: View {
    @Bindable var model: AppModel
    let record: TaskRecord
    /// The side cards step aside when the split view leaves too little room for them and the diff.
    @Environment(\.taskContentWidth) private var width
    private var showsCards: Bool { width >= 760 }

    private var task: MCTask { record.task }
    private var snapshot: ChangeRequestSnapshot? { model.snapshot(task.origin.changeRequest) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding(.horizontal, 24)
                .padding(.top, MainWindowMetrics.contentTopInset - 8)
            ReviewMilestonesRow(model: model, record: record)
                .padding(.horizontal, 24)
                .padding(.top, 14)
            HStack(alignment: .top, spacing: 16) {
                ReviewCenterCard(model: model, record: record)
                if showsCards {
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
            }
            .padding(.horizontal, 20)
            .padding(.top, 18)
            ReviewGateBar(model: model, record: record)
        }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            BackButton(model: model)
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
            TaskPanelButtons(model: model, record: record)
            TaskActionsMenu(model: model, record: record)
        }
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
        .clipShape(SmoothRect())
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
            // Edge to edge: the diff is this card's content, not a card in it (D136).
            VStack(spacing: 0) {
                ThemeDivider()
                DiffFileCard(file: selected)
            }
            .padding(.top, 14)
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
        if record.task.proposedReply != nil {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    ReplyEditor(model: model, record: record, minHeight: 120)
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
        .cardClip()
        .cardBackground(Theme.surface, radius: 12)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Diff of \(file.path)")
    }
}
