import MergeCueCore
import SwiftUI

/// One pull/merge request on the board (D74): reference and age, title, review or state chips, the branch, the
/// newest commits as a small graph, the diff size, and checks, approvals and threads. Quick actions appear on hover.
///
/// The card's content is an equatable view: when the board changes (a filter, a drag, a group) every card's parent
/// re-renders, but a card whose pull request, review and selection are unchanged is not built again. Its closures
/// are left out of the comparison (they always do the same thing for the same card).
struct BoardPRCard: View {
    let model: AppModel
    let key: BoardKey
    let tile: BoardTile
    let snapshot: ChangeRequestSnapshot
    var reviewEntry: ReviewEntry?
    var syncError: ChangeRequestSyncError?
    var isSelected: Bool
    var showsFocusRing: Bool
    var onOpen: () -> Void
    var onRename: (String) -> Void

    var body: some View {
        BoardPRCardContent(model: model, key: key, tile: tile, snapshot: snapshot, reviewEntry: reviewEntry, syncError: syncError,
                           isSelected: isSelected, showsFocusRing: showsFocusRing, onOpen: onOpen, onRename: onRename)
            .equatable()
    }
}

struct BoardPRCardContent: View, Equatable {
    let model: AppModel
    let key: BoardKey
    let tile: BoardTile
    let snapshot: ChangeRequestSnapshot
    var reviewEntry: ReviewEntry?
    var syncError: ChangeRequestSyncError?
    var isSelected: Bool
    var showsFocusRing: Bool
    var onOpen: () -> Void
    var onRename: (String) -> Void
    @State private var isHovering = false
    @State private var commitsExpanded = false
    /// The quick actions (three buttons and a menu) are built when the pointer first reaches the card, or for the
    /// selected card, then kept (as the Inbox cards do, D63): a `Menu` costs more to build and to move during an
    /// animation than the rest of the card, and a board shows dozens of cards at once.
    @State private var controlsLive = false
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.model === rhs.model && lhs.key == rhs.key && lhs.isSelected == rhs.isSelected && lhs.showsFocusRing == rhs.showsFocusRing
            && lhs.tile == rhs.tile && lhs.reviewEntry == rhs.reviewEntry && lhs.syncError == rhs.syncError && lhs.snapshot == rhs.snapshot
    }

    var body: some View {
        let summary = snapshot.summary
        let showsActions = isHovering || isSelected
        VStack(alignment: .leading, spacing: 10) {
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
                .scaledFont(.system(size: 14.5, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
            chips
            BoardTaskLine(model: model, key: snapshot.key)
            BranchLine(source: summary.sourceBranch, target: summary.targetBranch)
            if !snapshot.commits.isEmpty {
                CommitTrail(commits: snapshot.commits, now: model.now, isExpanded: $commitsExpanded)
                    .padding(.vertical, 2)
            }
            ThemeDivider()
            HStack(spacing: 10) {
                BoardPeople(key: key, snapshot: snapshot)
                Spacer(minLength: 4)
                if !snapshot.changedFiles.isEmpty {
                    DiffStatBar(files: snapshot.changedFiles)
                }
            }
            ChangeRequestSignals(model: model, snapshot: snapshot)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .topTrailing) {
            if controlsLive || showsActions || CardControls.alwaysLive(voiceOver: voiceOver) {
                BoardCardActions(model: model, key: key, tile: tile, snapshot: snapshot, onRename: onRename)
                    .padding(.top, 11)
                    .padding(.trailing, 12)
                    .opacity(showsActions ? 1 : 0)
                    .offset(y: showsActions ? 0 : -3)
                    .allowsHitTesting(showsActions)
                    .animation(Motion.hover, value: showsActions)
                    .transition(.opacity.animation(Motion.hover))
            }
        }
        .modifier(MergedHighlight(isMerged: snapshot.summary.state == .merged))
        .selectableCard(isSelected: isSelected, isHovering: isHovering, glass: true)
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
}

/// Pull requests built on each other, as one card (D74): a rail from the newest branch at the top down to the trunk,
/// one row per pull request with its branch, commits and signals. Each row opens its pull request; the stack moves
/// as a whole on the board (the stack itself can't be reordered here). Like `BoardPRCard`, its content is only built
/// again when its own pull requests, reviews or selection change, not on every change of the board.
struct BoardStackCard: View {
    let model: AppModel
    let key: BoardKey
    let tile: BoardTile
    let stack: PRStack
    let content: BoardContent
    var selectedID: String?
    var showsFocusRing: Bool
    var onOpen: (String) -> Void
    var onRename: (String) -> Void

    var body: some View {
        let ids = stack.nodes.map(\.id)
        BoardStackCardContent(
            model: model, key: key, tile: tile, stack: stack,
            snapshots: Dictionary(ids.compactMap { id in content.snapshots[id].map { (id, $0) } }, uniquingKeysWith: { first, _ in first }),
            reviewEntries: Dictionary(ids.compactMap { id in content.reviewEntries[id].map { (id, $0) } }, uniquingKeysWith: { first, _ in first }),
            selectedID: selectedID, showsFocusRing: showsFocusRing, onOpen: onOpen, onRename: onRename
        )
        .equatable()
    }
}

struct BoardStackCardContent: View, Equatable {
    let model: AppModel
    let key: BoardKey
    let tile: BoardTile
    let stack: PRStack
    /// The stack's own pull requests (and bases) only.
    let snapshots: [String: ChangeRequestSnapshot]
    let reviewEntries: [String: ReviewEntry]
    var selectedID: String?
    var showsFocusRing: Bool
    var onOpen: (String) -> Void
    var onRename: (String) -> Void
    @State private var isHovering = false
    /// The header's menu is a stand-in until the pointer first reaches the card (see `BoardPRCardContent`).
    @State private var controlsLive = false
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.model === rhs.model && lhs.key == rhs.key && lhs.selectedID == rhs.selectedID && lhs.showsFocusRing == rhs.showsFocusRing
            && lhs.tile == rhs.tile && lhs.stack == rhs.stack && lhs.reviewEntries == rhs.reviewEntries && lhs.snapshots == rhs.snapshots
    }

    var body: some View {
        let top = snapshots[stack.nodes.first?.id ?? ""]
        VStack(alignment: .leading, spacing: 12) {
            header(top)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(stack.nodes.enumerated()), id: \.element.id) { index, node in
                    if let snapshot = snapshots[node.id] {
                        StackNodeRow(model: model, key: key, snapshot: snapshot, reviewEntry: reviewEntries[node.id],
                                     baseLabel: baseLabel(for: node, at: index),
                                     isSelected: selectedID == node.id, showsFocusRing: showsFocusRing && selectedID == node.id,
                                     isTop: index == 0, onOpen: { onOpen(node.id) })
                            .id(node.id)
                    }
                }
                trunk
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .selectableCard(isSelected: false, isHovering: isHovering, glass: true)
        .overlay {
            // A soft brand edge sets a stack apart from single cards.
            SmoothRect()
                .strokeBorder(Theme.brandGradientDiagonal, lineWidth: 1.2)
                .opacity(0.55)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .contentShape(SmoothRect())
        .onSettledHover { hovering in
            isHovering = hovering
            if hovering { controlsLive = true }
        }
        .contextMenu {
            if let top {
                BoardTileMenuItems(model: model, key: key, tile: tile, snapshot: top, onRename: onRename)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: "Stack of \(stack.nodes.count) \(top?.summary.providerKind.changeRequestNounPlural ?? "pull requests") on \(stack.trunk)"))
        .accessibilityHint("Drag to rearrange the stack as one card.")
    }

    private func header(_ top: ChangeRequestSnapshot?) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "square.stack.3d.up.fill")
                .scaledFont(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 26, height: 26)
                .background(Circle().fill(Theme.brandGradientDiagonal))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: "Stack · \(stack.nodes.count) \(top?.summary.providerKind.changeRequestAbbreviation ?? "PR")s")
                    .scaledFont(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                if let top {
                    HStack(spacing: 5) {
                        ProviderGlyph(kind: top.summary.providerKind, size: 11)
                        Text(top.summary.repository.fullPath)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    .scaledFont(.system(size: 11.5))
                    .foregroundStyle(Theme.textSecondary)
                }
            }
            Spacer(minLength: 4)
            if let top {
                Group {
                    if controlsLive || CardControls.alwaysLive(voiceOver: voiceOver) {
                        Menu {
                            BoardTileMenuItems(model: model, key: key, tile: tile, snapshot: top, onRename: onRename)
                        } label: {
                            Image(systemName: "ellipsis")
                                .modifier(IconButtonLook(size: 26, filled: false))
                        }
                        .menuStyle(.borderlessButton)
                        .menuIndicator(.hidden)
                        .fixedSize()
                        .help("More")
                        .accessibilityLabel("Stack actions")
                    } else {
                        // Looks the same until the pointer arrives.
                        Image(systemName: "ellipsis")
                            .modifier(IconButtonLook(size: 26, filled: false))
                            .accessibilityHidden(true)
                    }
                }
                .opacity(isHovering ? 1 : 0.55)
                .transition(.identity)
            }
        }
    }

    /// "on #42" when a row's base isn't the row below it (two branches on one base).
    private func baseLabel(for node: PRStack.Node, at index: Int) -> String? {
        guard let parent = node.parentID else { return nil }
        let below = stack.nodes.indices.contains(index + 1) ? stack.nodes[index + 1].id : nil
        guard parent != below, let base = snapshots[parent] else { return nil }
        return "on \(base.summary.providerKind.formattedNumber(base.summary.key.number))"
    }

    /// The trunk the stack merges into, closing the rail.
    private var trunk: some View {
        HStack(spacing: 10) {
            ZStack(alignment: .top) {
                Rectangle()
                    .fill(Theme.brandGradient)
                    .frame(width: 2, height: 10)
                Capsule()
                    .fill(Theme.textTertiary)
                    .frame(width: 14, height: 3)
                    .padding(.top, 10)
            }
            .frame(width: StackNodeRow.railWidth, height: 18, alignment: .top)
            .accessibilityHidden(true)
            Label(stack.trunk, systemImage: "arrow.triangle.branch")
                .scaledFont(Theme.monoSmall)
                .foregroundStyle(Theme.textTertiary)
                .labelStyle(.titleAndIcon)
                .accessibilityLabel(Text(verbatim: "Merges into \(stack.trunk)"))
        }
        .padding(.leading, 2)
    }
}

/// One pull request in a stack card: a dot on the rail, then its number, title, branch and signals. Its commits
/// open under it.
struct StackNodeRow: View {
    let model: AppModel
    let key: BoardKey
    let snapshot: ChangeRequestSnapshot
    var reviewEntry: ReviewEntry?
    var baseLabel: String?
    var isSelected: Bool
    var showsFocusRing: Bool
    var isTop: Bool
    var onOpen: () -> Void
    @State private var isHovering = false
    @State private var showsCommits = false

    static let railWidth: CGFloat = 18

    var body: some View {
        let summary = snapshot.summary
        HStack(alignment: .top, spacing: 10) {
            rail
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text(summary.providerKind.formattedNumber(summary.key.number))
                        .scaledFont(.system(size: 12, weight: .semibold).monospacedDigit())
                        .foregroundStyle(Theme.textSecondary)
                    Text(UIFormat.untrustedDisplay(summary.title))
                        .scaledFont(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(2)
                    Spacer(minLength: 4)
                    Text(UIFormat.compactAge(from: summary.updatedAt, now: model.now))
                        .scaledFont(.system(size: 11).monospacedDigit())
                        .foregroundStyle(Theme.textTertiary)
                }
                HStack(spacing: 6) {
                    if let entry = reviewEntry {
                        let chip = ReviewText.chip(entry, now: model.now)
                        Chip(text: chip.text, symbol: chip.symbol, tone: chip.tone)
                    }
                    if summary.isDraft { Chip(text: "Draft", symbol: "pencil.line") }
                    if let baseLabel { Chip(text: baseLabel, symbol: "arrow.turn.left.down") }
                }
                BoardTaskLine(model: model, key: snapshot.key, compact: true)
                BranchLine(source: summary.sourceBranch, target: nil)
                // Commits and signals share a row while they fit, else the signals go under the commits. One layout
                // measuring each once (D86); `ViewThatFits` built and measured both arrangements.
                RowOrStack(spacing: 10, stackedSpacing: 6) {
                    commitsToggle
                    ChangeRequestSignals(model: model, snapshot: snapshot)
                }
                if showsCommits {
                    CommitTrail(commits: snapshot.commits, now: model.now, limit: snapshot.commits.count, isExpanded: .constant(true))
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
            .padding(.vertical, 10)
            .padding(.horizontal, 10)
            .background {
                SmoothRect(radius: 20)
                    .fill(isSelected ? Theme.accent.opacity(0.16) : isHovering ? Theme.surfaceHover : .clear)
            }
            .overlay {
                if showsFocusRing {
                    SmoothRect(radius: 20).strokeBorder(Theme.focusRing, lineWidth: 2).accessibilityHidden(true)
                }
            }
        }
        .contentShape(Rectangle())
        .onSettledHover { hovering in withAnimation(Motion.hover) { isHovering = hovering } }
        .onTapGesture(perform: onOpen)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: "\(summary.providerKind.formattedNumber(summary.key.number)) \(UIFormat.untrustedDisplay(summary.title))"))
        .accessibilityAddTraits(isSelected ? [.isSelected, .isButton] : [.isButton])
        .accessibilityAction { onOpen() }
    }

    @ViewBuilder
    private var commitsToggle: some View {
        if !snapshot.commits.isEmpty {
            Button {
                withAnimation(Motion.smooth) { showsCommits.toggle() }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "chevron.right")
                        .scaledFont(.system(size: 8.5, weight: .bold))
                        .rotationEffect(.degrees(showsCommits ? 90 : 0))
                    Text(verbatim: "\(snapshot.commits.count) commit\(snapshot.commits.count == 1 ? "" : "s")")
                }
                .scaledFont(.system(size: 11.5, weight: .medium))
                .foregroundStyle(Theme.accentText)
                .fixedSize()
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(showsCommits ? "Hide commits" : "Show \(snapshot.commits.count) commits")
        }
    }

    /// The stack's line with this pull request's dot; the top one glows.
    private var rail: some View {
        ZStack(alignment: .top) {
            Rectangle()
                .fill(Theme.brandGradient)
                .frame(width: 2)
                .padding(.top, isTop ? 18 : 0)
            Circle()
                .fill(isTop ? AnyShapeStyle(Theme.brandGradientDiagonal) : AnyShapeStyle(Theme.windowBackground))
                .overlay(Circle().strokeBorder(Theme.accent, lineWidth: 2))
                .frame(width: 12, height: 12)
                .shadow(color: isTop ? Theme.accent.opacity(0.5) : .clear, radius: 4)
                .padding(.top, 13)
        }
        .frame(width: Self.railWidth)
        .frame(maxHeight: .infinity)
        .padding(.leading, 2)
        .accessibilityHidden(true)
    }
}

/// Two views side by side (the second at the trailing edge) while both fit at their ideal widths, else stacked with
/// the second under the first (D86). Each child is measured once per pass, unlike `ViewThatFits`, which builds every
/// alternative.
struct RowOrStack: Layout {
    var spacing: CGFloat
    var stackedSpacing: CGFloat

    private func fits(_ sizes: [CGSize], width: CGFloat?) -> Bool {
        guard let width, width.isFinite else { return true }
        return sizes.reduce(0) { $0 + $1.width } + spacing * CGFloat(max(0, sizes.count - 1)) <= width
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        if fits(sizes, width: proposal.width) {
            let width = proposal.width.flatMap { $0.isFinite ? $0 : nil }
                ?? sizes.reduce(0) { $0 + $1.width } + spacing * CGFloat(max(0, sizes.count - 1))
            return CGSize(width: width, height: sizes.map(\.height).max() ?? 0)
        }
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? sizes.map(\.width).max() ?? 0
        let stacked = stackedSizes(sizes, width: width, subviews: subviews)
        let height = stacked.reduce(0) { $0 + $1.height } + stackedSpacing * CGFloat(max(0, stacked.count - 1))
        return CGSize(width: width, height: height)
    }

    /// Each subview at the width it gets when stacked (its own, at most the row's): one that wraps, like the signals
    /// (D126), is measured at its wrapped height.
    private func stackedSizes(_ sizes: [CGSize], width: CGFloat, subviews: Subviews) -> [CGSize] {
        zip(sizes, subviews).map { size, subview in
            guard size.width > width else { return size }
            let height = subview.sizeThatFits(ProposedViewSize(width: width, height: nil)).height
            return CGSize(width: width, height: height)
        }
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        if fits(sizes, width: bounds.width) {
            for (index, subview) in subviews.enumerated() {
                // The last sits at the trailing edge (as after a spacer), alone or not; the others lead.
                let x = index == subviews.count - 1 ? bounds.maxX - sizes[index].width : bounds.minX
                subview.place(at: CGPoint(x: x, y: bounds.midY), anchor: .leading, proposal: ProposedViewSize(sizes[index]))
            }
        } else {
            let stacked = stackedSizes(sizes, width: bounds.width, subviews: subviews)
            var y = bounds.minY
            for (index, subview) in subviews.enumerated() {
                subview.place(at: CGPoint(x: bounds.minX, y: y), anchor: .topLeading, proposal: ProposedViewSize(stacked[index]))
                y += stacked[index].height + stackedSpacing
            }
        }
    }
}
