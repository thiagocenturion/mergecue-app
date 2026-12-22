import AppKit
import MergeCueCore
import SwiftUI

/// "⎇ feature/refund-webhooks → main": where a change request merges, in a quiet monospaced well.
struct BranchLine: View {
    var source: String
    var target: String?
    /// The target is another change request's branch (a stack): it reads as "on #42".
    var targetLabel: String?

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "arrow.triangle.branch")
                .scaledFont(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(Theme.textTertiary)
                .accessibilityHidden(true)
            Text(source)
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
                .truncationMode(.middle)
                .layoutPriority(1)
            if let target {
                Image(systemName: "arrow.right")
                    .scaledFont(.system(size: 9, weight: .bold))
                    .foregroundStyle(Theme.textTertiary)
                    .accessibilityHidden(true)
                Text(targetLabel ?? target)
                    .foregroundStyle(Theme.textTertiary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
        .scaledFont(Theme.monoSmall)
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(Capsule().fill(Theme.surfaceSunken.opacity(0.7)))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(target.map { "Branch \(source) into \(targetLabel ?? $0)" } ?? "Branch \(source)")
        .help(target.map { "\(source) → \($0)" } ?? source)
    }
}

/// The newest commits as a small graph (a dot per commit on one line), with "N more" to show them all.
struct CommitTrail: View {
    var commits: [CommitInfo]
    var now: Date
    /// Commits shown before "N more".
    var limit = 3
    @Binding var isExpanded: Bool
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let newestFirst = Array(commits.reversed())
        let shown = isExpanded ? newestFirst : Array(newestFirst.prefix(limit))
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(shown.enumerated()), id: \.offset) { index, commit in
                row(commit, isFirst: index == 0, isLast: index == shown.count - 1 && newestFirst.count <= shown.count)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
            if newestFirst.count > limit {
                Button {
                    withAnimation(Motion.smooth) { isExpanded.toggle() }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: isExpanded ? "chevron.up" : "ellipsis")
                            .scaledFont(.system(size: 9, weight: .bold))
                            .frame(width: 11)
                        Text(isExpanded ? "Show fewer" : "\(newestFirst.count - limit) more commit\(newestFirst.count - limit == 1 ? "" : "s")")
                    }
                    .scaledFont(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(Theme.accentText)
                    .padding(.vertical, 3)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isExpanded ? "Show fewer commits" : "Show all \(newestFirst.count) commits")
            }
        }
    }

    private func row(_ commit: CommitInfo, isFirst: Bool, isLast: Bool) -> some View {
        HStack(alignment: .center, spacing: 8) {
            // The commit graph: a line through every dot, the newest one filled. One canvas instead of three shapes
            // per row (D86).
            CommitGraphMark(isFirst: isFirst, isLast: isLast)
                .frame(width: 11)
                .accessibilityHidden(true)
            // Hash and title as one text (one layout instead of two, D86).
            let scale = Theme.textScale(for: dynamicTypeSize)
            (Text(verbatim: String(commit.sha.prefix(7))).font(Theme.monoSmall.font(scale: scale)).foregroundStyle(Theme.textTertiary)
                + Text(verbatim: "  ")
                + Text(verbatim: UIFormat.untrustedDisplay(commit.title)).font(ThemeFont.system(size: 12).font(scale: scale))
                    .foregroundStyle(Theme.textPrimary))
                .lineLimit(1)
            Spacer(minLength: 4)
            if let date = commit.authoredAt {
                Text(UIFormat.compactAge(from: date, now: now))
                    .scaledFont(.system(size: 11).monospacedDigit())
                    .foregroundStyle(Theme.textTertiary)
            }
        }
        .frame(minHeight: 22)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "Commit \(String(commit.sha.prefix(7))): \(UIFormat.untrustedDisplay(commit.title))"))
    }
}

/// A commit's mark in the graph: the line through it (stopping at the ends) and its dot, the newest one filled.
struct CommitGraphMark: View {
    var isFirst: Bool
    var isLast: Bool
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Canvas { context, size in
            let x = size.width / 2, y = size.height / 2
            let top = isFirst ? y : 0, bottom = isLast ? y : size.height
            if bottom > top {
                context.fill(Path(CGRect(x: x - 0.75, y: top, width: 1.5, height: bottom - top)), with: .color(Theme.divider))
            }
            let dot = CGRect(x: x - 4, y: y - 4, width: 8, height: 8)
            context.fill(Path(ellipseIn: dot), with: .color(isFirst ? Theme.accent : Theme.windowBackground))
            context.stroke(Path(ellipseIn: dot.insetBy(dx: 0.75, dy: 0.75)), with: .color(Theme.accent), lineWidth: 1.5)
        }
        // The canvas draws resolved colours: redraw when the appearance changes.
        .id(colorScheme)
    }
}

/// "+142 −12 · 3 files" with a proportion bar, like a diffstat.
struct DiffStatBar: View {
    var files: [ChangedFile]

    var body: some View {
        let additions = files.compactMap(\.additions).reduce(0, +)
        let deletions = files.compactMap(\.deletions).reduce(0, +)
        let total = max(1, additions + deletions)
        let addedBlocks = Int((Double(additions) / Double(total) * 5).rounded())
        HStack(spacing: 8) {
            // Five blocks in one canvas, and the numbers as one text (D86): two views instead of eight.
            Canvas { context, _ in
                for index in 0..<5 {
                    let color = additions + deletions == 0 ? Theme.divider : index < addedBlocks ? Theme.mint : Theme.critical
                    let block = CGRect(x: Double(index) * 8.5, y: 0, width: 7, height: 7)
                    context.fill(Path(roundedRect: block, cornerRadius: 1.5), with: .color(color))
                }
            }
            .frame(width: 41, height: 7)
            .accessibilityHidden(true)
            Text(verbatim: "+\(additions)").foregroundStyle(Theme.diffAddedText)
                + Text(verbatim: "  −\(deletions)").foregroundStyle(Theme.diffRemovedText)
                + Text(verbatim: "  \(files.count) file\(files.count == 1 ? "" : "s")").foregroundStyle(Theme.textTertiary)
        }
        .scaledFont(.system(size: 11.5, weight: .medium).monospacedDigit())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(additions) lines added, \(deletions) removed, in \(files.count) files"))
    }
}

/// Checks, approvals and open threads, the same signals the list rows show.
struct ChangeRequestSignals: View {
    let model: AppModel
    let snapshot: ChangeRequestSnapshot

    var body: some View {
        // One line while it fits; a narrow stack row wraps the rest under the Failing button (D126) instead of
        // running past the card's edge.
        FlowLayout(spacing: 10, centersRows: true) {
            // Your own pull request's failing checks are a button to fix them (D78); everyone else's stay a badge.
            if let action = model.failingChecksAction(snapshot.key) {
                FailingChecksButton(model: model, key: snapshot.key, action: action)
            } else {
                ChecksBadge(state: snapshot.aggregateCheckState)
            }
            if let approval = model.approvalSummary(snapshot.key) {
                ApprovalChip(text: approval.short, isNew: approval.isNew, compact: true)
            } else if let required = snapshot.approvals.requiredCount {
                Label { Text(verbatim: "0/\(required)") } icon: { Image(systemName: "hand.thumbsup") }
                    .foregroundStyle(Theme.textSecondary)
                    .accessibilityLabel(Text(verbatim: "0 of \(required) approvals"))
            }
            if snapshot.unresolvedThreadCount > 0 {
                Label { Text(verbatim: "\(snapshot.unresolvedThreadCount)") } icon: { Image(systemName: "bubble.left") }
                    .foregroundStyle(Theme.textSecondary)
                    .accessibilityLabel(Text(verbatim: "\(snapshot.unresolvedThreadCount) unresolved threads"))
            }
        }
        .scaledFont(.system(size: 11.5))
        .labelStyle(.titleAndIcon)
        // The signals never truncate ("Fa…"): each keeps its full width and the text beside them gives way instead.
        .layoutPriority(1)
    }
}

/// "✕ Failing | ✦ Investigate with AI" (D78, D126): your own pull request's failing checks as a red button. It creates the CI
/// task as the Inbox's "Investigate with AI" does (the task's handoff opens), opens the CI task already on it, or shows
/// the checks when there is nothing to start from. Red because it blocks the pull request; the stroke, the
/// divider and the hover say it can be clicked.
struct FailingChecksButton: View {
    let model: AppModel
    let key: ChangeRequestKey
    let action: FailingChecksAction
    @State private var isHovering = false

    var body: some View {
        Button {
            Task { await model.fixFailingChecks(key) }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "xmark.circle.fill")
                Text("Failing")
                Capsule()
                    .fill(Theme.critical.opacity(0.4))
                    .frame(width: 1, height: 11)
                    .accessibilityHidden(true)
                Image(systemName: action.symbol)
                Text(action.title)
            }
            .scaledFont(.system(size: 11.5, weight: .semibold))
            .foregroundStyle(Theme.criticalText)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(Capsule().fill(Theme.critical.opacity(isHovering ? 0.22 : 0.12)))
            .overlay(Capsule(style: .circular).strokeBorder(Theme.critical.opacity(isHovering ? 0.9 : 0.55), lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(PressScaleButtonStyle())
        .fixedSize()
        .onSettledHover { hovering in
            withAnimation(Motion.hover) { isHovering = hovering }
            if hovering { NSCursor.pointingHand.push() } else { NSCursor.pop() }
        }
        .onDisappear { if isHovering { NSCursor.pop() } }
        .help(help)
        .accessibilityLabel(Text(verbatim: "Checks failing. \(action.title)"))
    }

    private var help: String {
        switch action {
        case .openTask: "Checks are failing. Open the CI task that is already on it."
        case .createTask: "Checks are failing. Create a task to investigate and hand it to your coding agent."
        case .showChecks: "Checks are failing. Show them."
        }
    }
}

/// The change request's open task (D78), as the Inbox shows it: its status pill and type, newest first, with how
/// many more there are. Click to open the task.
struct BoardTaskLine: View {
    let model: AppModel
    let key: ChangeRequestKey
    var compact = false
    @State private var isHovering = false

    var body: some View {
        let open = model.openTasks(for: key)
        if let record = open.first {
            let color = TaskStateStyle.color(record)
            Button { model.showTask(record.id) } label: {
                HStack(spacing: 8) {
                    StatusPill(text: TaskStateStyle.label(record), color: color, textColor: TaskStateStyle.textColor(record),
                               symbol: TaskStateStyle.symbol(record), size: 11)
                    Text(record.task.type.displayName)
                        .scaledFont(.system(size: 12, weight: .medium))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                    if open.count > 1 {
                        Text(verbatim: "+\(open.count - 1)")
                            .scaledFont(.system(size: 11.5, weight: .semibold).monospacedDigit())
                            .foregroundStyle(Theme.textSecondary)
                            .help(Text(verbatim: "\(open.count - 1) more open task\(open.count == 2 ? "" : "s")"))
                    }
                    Spacer(minLength: 4)
                    if !compact {
                        Text(UIFormat.compactAge(from: record.task.updatedAt, now: model.now))
                            .scaledFont(.system(size: 11).monospacedDigit())
                            .foregroundStyle(Theme.textTertiary)
                    }
                    Image(systemName: "chevron.right")
                        .scaledFont(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(Theme.textTertiary)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(color.opacity(isHovering ? 0.14 : 0.07)))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(color.opacity(0.28), lineWidth: 1))
                .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(PressScaleButtonStyle())
            .onSettledHover { hovering in withAnimation(Motion.hover) { isHovering = hovering } }
            .help("Open the task")
            .accessibilityLabel(Text(verbatim: "Task: \(record.task.type.displayName), \(TaskStateStyle.label(record))\(open.count > 1 ? ", and \(open.count - 1) more" : "")"))
            .accessibilityHint("Opens the task")
        }
    }
}

/// A card's quick actions, shown on hover, on the selected card and to VoiceOver: Review with AI, open on the
/// provider, copy the branch, and the card menu.
struct BoardCardActions: View {
    let model: AppModel
    let key: BoardKey
    let tile: BoardTile
    let snapshot: ChangeRequestSnapshot
    var onRename: (String) -> Void

    var body: some View {
        HStack(spacing: 2) {
            // One task for every open thread and failing check of your own pull request (D99).
            if key == .pullRequests, let fixAll = model.fixAllFeedbackOffer(snapshot.key) {
                Button { Task { await model.fixAllFeedback(snapshot.key) } } label: { Image(systemName: "wand.and.stars") }
                    .help(fixAll.help)
                    .accessibilityLabel(fixAll.buttonTitle)
            }
            if model.showsReviewWithAI(snapshot.key) {
                Button { model.startReview(snapshot.key) } label: { Image(systemName: "sparkles") }
                    .help(key == .reviews ? "Review with AI" : "Self-review with AI")
                    .accessibilityLabel(key == .reviews ? "Review with AI" : "Self-review with AI")
            }
            Button { Task { await model.send(.openURL(snapshot.summary.webURL)) } } label: { Image(systemName: OutsideLinkGlyph.symbol) }
                .help(Text(verbatim: "Open in \(snapshot.summary.providerKind.displayName)"))
                .accessibilityLabel(Text(verbatim: "Open in \(snapshot.summary.providerKind.displayName)"))
            Button { model.copyToPasteboard(snapshot.summary.sourceBranch, confirmation: "Branch name copied") } label: {
                Image(systemName: "doc.on.doc")
            }
            .help("Copy branch name")
            .accessibilityLabel("Copy branch name")
            if key == .pullRequests {
                archiveButton
            }
            Menu {
                BoardTileMenuItems(model: model, key: key, tile: tile, snapshot: snapshot, onRename: onRename)
            } label: {
                Image(systemName: "ellipsis")
                    .modifier(IconButtonLook(size: 26, filled: false))
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("More")
            .accessibilityLabel("More actions")
        }
        .buttonStyle(IconButtonStyle(size: 26, filled: false))
    }

    /// One button that archives a pull request and, on an archived one, unarchives it (D83, D91). An open one asks
    /// first, since it stops syncing (D89).
    private var archiveButton: some View {
        let isArchived = model.isPullRequestArchived(snapshot)
        return Button { withAnimation(Motion.smooth) { model.toggleArchived(snapshot) } } label: {
            Image(systemName: isArchived ? "archivebox.fill" : "archivebox")
        }
        .help(isArchived ? "Unarchive" : "Archive")
        .accessibilityLabel(isArchived ? "Unarchive" : "Archive")
    }
}

/// The card menu (the ••• button and the context menu): move to a group, make one, leave it, copy the link, and
/// on Reviews the review marks (D68).
struct BoardTileMenuItems: View {
    let model: AppModel
    let key: BoardKey
    let tile: BoardTile
    let snapshot: ChangeRequestSnapshot
    var onRename: (String) -> Void

    var body: some View {
        let layout = model.boardLayout(key)
        let current = tile.members.lazy.compactMap { layout.groupID(of: $0) }.first
        Menu {
            ForEach(layout.groups) { group in
                Button {
                    withAnimation(Motion.smooth) { model.moveBoardTile(tile, to: .group(group.id), before: nil, in: key) }
                } label: {
                    if group.id == current { Label(group.name, systemImage: "checkmark") } else { Text(group.name) }
                }
                .disabled(group.id == current)
            }
            if !layout.groups.isEmpty { Divider() }
            Button("New Group…") {
                var id = ""
                withAnimation(Motion.smooth) { id = model.addBoardGroup(key, with: tile) }
                onRename(id)
            }
        } label: {
            Label(tile.stack == nil ? "Move to Group" : "Move Stack to Group", systemImage: "square.stack.3d.up")
        }
        if current != nil {
            Button {
                withAnimation(Motion.smooth) { model.moveBoardTile(tile, to: .loose, before: nil, in: key) }
            } label: {
                Label("Remove from Group", systemImage: "rectangle.stack.badge.minus")
            }
        }
        Divider()
        Button { model.copyToPasteboard(snapshot.summary.webURL.absoluteString, confirmation: "Link copied") } label: {
            Label("Copy Link", systemImage: "link")
        }
        Button { model.copyToPasteboard(snapshot.summary.sourceBranch, confirmation: "Branch name copied") } label: {
            Label("Copy Branch Name", systemImage: "arrow.triangle.branch")
        }
        Button { Task { await model.send(.openURL(snapshot.summary.webURL)) } } label: {
            Label("Open in \(snapshot.summary.providerKind.displayName)", systemImage: OutsideLinkGlyph.symbol)
        }
        if key == .reviews {
            Divider()
            ReviewMarkItems(model: model, key: snapshot.key)
        }
        if key == .pullRequests {
            if let fixAll = model.fixAllFeedbackOffer(snapshot.key) {
                Divider()
                Button { Task { await model.fixAllFeedback(snapshot.key) } } label: {
                    Label(fixAll.buttonTitle, systemImage: "wand.and.stars")
                }
            }
            Divider()
            FinishedPullRequestItems(model: model, snapshot: snapshot)
        }
    }
}

/// A pull request's archive items in its card menu (D81, D89): archive it (an open one asks first) or keep a merged
/// or closed one on the board, or bring an archived one back. Local choices only; nothing is sent to the provider.
struct FinishedPullRequestItems: View {
    let model: AppModel
    let snapshot: ChangeRequestSnapshot

    var body: some View {
        if model.isPullRequestArchived(snapshot) {
            Button {
                withAnimation(Motion.smooth) { model.restorePullRequest(snapshot.key) }
            } label: {
                Label("Unarchive", systemImage: "archivebox.fill")
            }
        } else if snapshot.summary.state == .open {
            Button { model.requestArchive([snapshot.id]) } label: {
                Label("Archive…", systemImage: "archivebox")
            }
        } else {
            let isKept = model.finishedPullRequests.kept.contains(snapshot.id)
            Button {
                withAnimation(Motion.smooth) { model.setPullRequestKept(snapshot.key, !isKept) }
            } label: {
                Label(isKept ? "Stop Keeping" : "Keep on Board", systemImage: isKept ? "pin.slash" : "pin")
            }
            Button {
                withAnimation(Motion.smooth) { model.archivePullRequests([snapshot.id]) }
            } label: {
                Label("Archive", systemImage: "archivebox")
            }
        }
    }
}

/// The state chip of a merged or closed pull request (D82). Merged is violet, as in the detail and on the providers,
/// so it stands apart from the green checks and approvals around it; closed stays neutral.
struct FinishedStateChip: View {
    let state: ChangeRequestState

    var body: some View {
        if state == .merged {
            HStack(spacing: 4) {
                Image(systemName: "arrow.triangle.merge")
                    .imageScale(.small)
                    .accessibilityHidden(true)
                Text("Merged")
                    .lineLimit(1)
            }
            .scaledFont(.system(size: 11, weight: .semibold))
            .foregroundStyle(Theme.violetText)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(Theme.violet.opacity(0.18)))
        } else {
            Chip(text: "Closed", symbol: "xmark", tone: .neutral)
        }
    }
}

/// A merged pull request's card or row (D82): a faint violet wash behind the content and a thin violet edge, enough
/// to spot merged ones among many open ones without competing with what needs attention.
struct MergedHighlight: ViewModifier {
    let isMerged: Bool

    func body(content: Content) -> some View {
        content
            .background {
                if isMerged {
                    SmoothRect()
                        .fill(LinearGradient(colors: [Theme.violet.opacity(0.10), Theme.violet.opacity(0.02)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
    }
}

/// The edge drawn over a merged card or row (applied after its surface, so the surface doesn't cover it); the selection
/// look wins.
struct MergedEdge: ViewModifier {
    let isMerged: Bool
    let isSelected: Bool

    func body(content: Content) -> some View {
        content.overlay {
            if isMerged && !isSelected {
                SmoothRect().strokeBorder(Theme.violet.opacity(0.5), lineWidth: 1)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
    }
}
