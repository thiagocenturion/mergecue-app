import MergeCueCore
import SwiftUI

/// One pull/merge request as a list row (D74): the same details as a board card, set tighter: reference and age,
/// title, chips, the branch, the newest commit (all of them on request), the diff size, the people and the signals.
/// Used by the list view and by a block switched to a list on the board. Like `BoardPRCard`, its content is an
/// equatable view, built again only when its own pull request, review or selection change.
struct BoardListRow: View {
    let model: AppModel
    let key: BoardKey
    let tile: BoardTile
    let snapshot: ChangeRequestSnapshot
    var reviewEntry: ReviewEntry?
    var syncError: ChangeRequestSyncError?
    var isSelected: Bool
    var showsFocusRing: Bool
    /// The colour of the row's group, drawn as a strip on its leading edge.
    var groupColor: Color?
    var onOpen: () -> Void
    var onRename: (String) -> Void

    var body: some View {
        BoardListRowContent(model: model, key: key, tile: tile, snapshot: snapshot, reviewEntry: reviewEntry, syncError: syncError,
                            isSelected: isSelected, showsFocusRing: showsFocusRing, groupColor: groupColor, onOpen: onOpen, onRename: onRename)
            .equatable()
    }
}

struct BoardListRowContent: View, Equatable {
    let model: AppModel
    let key: BoardKey
    let tile: BoardTile
    let snapshot: ChangeRequestSnapshot
    var reviewEntry: ReviewEntry?
    var syncError: ChangeRequestSyncError?
    var isSelected: Bool
    var showsFocusRing: Bool
    var groupColor: Color?
    var onOpen: () -> Void
    var onRename: (String) -> Void
    @State private var isHovering = false
    @State private var showsCommits = false
    /// The quick actions are built when the pointer first reaches the row, or for the selected row (see
    /// `BoardPRCardContent`).
    @State private var controlsLive = false
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.model === rhs.model && lhs.key == rhs.key && lhs.isSelected == rhs.isSelected && lhs.showsFocusRing == rhs.showsFocusRing
            && lhs.groupColor == rhs.groupColor && lhs.tile == rhs.tile && lhs.reviewEntry == rhs.reviewEntry
            && lhs.syncError == rhs.syncError && lhs.snapshot == rhs.snapshot
    }

    var body: some View {
        let summary = snapshot.summary
        let showsActions = isHovering || isSelected
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                ChangeRequestRefLabel(kind: summary.providerKind, repoFullPath: summary.repository.fullPath, number: summary.key.number,
                                      font: .system(size: 12), glyphSize: 13)
                Spacer(minLength: 4)
                Text(UIFormat.compactAge(from: summary.updatedAt, now: model.now))
                    .scaledFont(.system(size: 11.5).monospacedDigit())
                    .foregroundStyle(Theme.textTertiary)
                    .opacity(showsActions ? 0 : 1)
                    .accessibilityLabel(UIFormat.spokenAge(from: summary.updatedAt, now: model.now))
            }
            Text(UIFormat.untrustedDisplay(summary.title))
                .scaledFont(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(2)
            chips
            BoardTaskLine(model: model, key: snapshot.key)
            BranchLine(source: summary.sourceBranch, target: summary.targetBranch)
            if let latest = snapshot.commits.last {
                latestCommit(latest)
                if showsCommits {
                    CommitTrail(commits: snapshot.commits, now: model.now, limit: snapshot.commits.count, isExpanded: .constant(true))
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
            // People and the diff size, then the signals; on one line while they fit.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    BoardPeople(key: key, snapshot: snapshot)
                    Spacer(minLength: 4)
                    if !snapshot.changedFiles.isEmpty { DiffStatBar(files: snapshot.changedFiles) }
                    ChangeRequestSignals(model: model, snapshot: snapshot)
                }
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 10) {
                        BoardPeople(key: key, snapshot: snapshot)
                        Spacer(minLength: 4)
                        if !snapshot.changedFiles.isEmpty { DiffStatBar(files: snapshot.changedFiles) }
                    }
                    ChangeRequestSignals(model: model, snapshot: snapshot)
                }
            }
        }
        .padding(.vertical, 14)
        .padding(.leading, groupColor == nil ? 18 : 22)
        .padding(.trailing, 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .leading) {
            if let groupColor {
                Capsule()
                    .fill(groupColor)
                    .frame(width: 4)
                    .padding(.vertical, 18)
                    .padding(.leading, 9)
                    .accessibilityHidden(true)
            }
        }
        .overlay(alignment: .topTrailing) {
            if controlsLive || showsActions || CardControls.alwaysLive(voiceOver: voiceOver) {
                BoardCardActions(model: model, key: key, tile: tile, snapshot: snapshot, onRename: onRename)
                    .padding(.top, 8)
                    .padding(.trailing, 10)
                    .opacity(showsActions ? 1 : 0)
                    .offset(y: showsActions ? 0 : -3)
                    .allowsHitTesting(showsActions)
                    .animation(Motion.hover, value: showsActions)
                    .transition(.opacity.animation(Motion.hover))
            }
        }
        .modifier(MergedHighlight(isMerged: snapshot.summary.state == .merged))
        .selectableCard(isSelected: isSelected, isHovering: isHovering)
        .modifier(MergedEdge(isMerged: snapshot.summary.state == .merged, isSelected: isSelected))
        .keyboardSelectionRing(showsFocusRing, cornerRadius: Theme.radius)
        .contentShape(SmoothRect())
        .onSettledHover { hovering in
            isHovering = hovering
            if hovering { controlsLive = true }
        }
        .onTapGesture(perform: onOpen)
        .contextMenu {
            BoardTileMenuItems(model: model, key: key, tile: tile, snapshot: snapshot, onRename: onRename)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: "\(summary.providerKind.formattedNumber(summary.key.number)) \(UIFormat.untrustedDisplay(summary.title))"))
        .accessibilityAddTraits(isSelected ? [.isSelected, .isButton] : [.isButton])
        .accessibilityAction { onOpen() }
        .triageAccessibilityActions(model, target: .changeRequest(snapshot.key.id), surface: .window)
        .accessibilityHint("Shows the conversation. Drag to rearrange.")
    }

    @ViewBuilder
    private var chips: some View {
        let summary = snapshot.summary
        let reviewChip = reviewEntry.map { ReviewText.chip($0, now: model.now) }
        if reviewChip != nil || summary.isDraft || summary.state != .open || syncError != nil {
            HStack(spacing: 6) {
                if let reviewChip { Chip(text: reviewChip.text, symbol: reviewChip.symbol, tone: reviewChip.tone) }
                if summary.isDraft { Chip(text: "Draft", symbol: "pencil.line") }
                if summary.state != .open { FinishedStateChip(state: summary.state) }
                if let syncError {
                    Chip(text: "Not refreshed", symbol: "exclamationmark.triangle", tone: .attention)
                        .help(Text(verbatim: "Couldn't refresh: \(syncError.reasonText). \(SecretRedactor.redact(syncError.message))"))
                }
            }
        }
        if let entry = reviewEntry, let note = ReviewText.note(entry) {
            Label(note, systemImage: "arrow.triangle.2.circlepath")
                .scaledFont(.system(size: 11.5))
                .foregroundStyle(Theme.textSecondary)
        }
    }

    /// "● c3d4e5f Address review: window in seconds · 3 commits ›": the newest commit, and the others on request.
    private func latestCommit(_ commit: CommitInfo) -> some View {
        HStack(spacing: 7) {
            Circle()
                .fill(Theme.accent)
                .frame(width: 7, height: 7)
                .accessibilityHidden(true)
            Text(String(commit.sha.prefix(7)))
                .scaledFont(Theme.monoSmall)
                .foregroundStyle(Theme.textTertiary)
            Text(UIFormat.untrustedDisplay(commit.title))
                .scaledFont(.system(size: 12))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
            Spacer(minLength: 4)
            if snapshot.commits.count > 1 {
                Button {
                    withAnimation(Motion.smooth) { showsCommits.toggle() }
                } label: {
                    HStack(spacing: 3) {
                        Text(verbatim: "\(snapshot.commits.count) commits")
                        Image(systemName: "chevron.right")
                            .scaledFont(.system(size: 8.5, weight: .bold))
                            .rotationEffect(.degrees(showsCommits ? 90 : 0))
                    }
                    .scaledFont(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(Theme.accentText)
                    .fixedSize()
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(showsCommits ? "Hide commits" : "Show all \(snapshot.commits.count) commits")
            } else if let date = commit.authoredAt {
                Text(UIFormat.compactAge(from: date, now: model.now))
                    .scaledFont(.system(size: 11).monospacedDigit())
                    .foregroundStyle(Theme.textTertiary)
            }
        }
        .accessibilityElement(children: .contain)
    }
}

/// Reviews: who wrote it. Your own: who reviews it (or you, while nobody is asked yet).
struct BoardPeople: View {
    let key: BoardKey
    let snapshot: ChangeRequestSnapshot

    var body: some View {
        if key == .reviews || snapshot.reviewers.isEmpty {
            HStack(spacing: 6) {
                PersonAvatar(person: snapshot.summary.author, size: 18)
                Text(verbatim: "@\(snapshot.summary.author.username)")
                    .scaledFont(.system(size: 11.5))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
            }
        } else {
            HStack(spacing: 6) {
                HStack(spacing: -5) {
                    ForEach(Array(snapshot.reviewers.prefix(4).enumerated()), id: \.offset) { _, reviewer in
                        PersonAvatar(person: reviewer.person, size: 18)
                            .overlay(Circle().strokeBorder(Theme.windowBackground, lineWidth: 1.5))
                    }
                }
                Text(snapshot.reviewers.count == 1 ? "1 reviewer" : "\(snapshot.reviewers.count) reviewers")
                    .scaledFont(.system(size: 11.5))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: "Reviewers: \(snapshot.reviewers.map { $0.person.displayLabel }.joined(separator: ", "))"))
        }
    }
}
