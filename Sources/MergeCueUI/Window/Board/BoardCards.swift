import MergeCueCore
import SwiftUI

/// One pull/merge request on the board (D74): reference and age, title, review or state chips, the branch, the
/// newest commits as a small graph, the diff size, and checks, approvals and threads. Quick actions appear on hover.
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
    @State private var isHovering = false
    @State private var commitsExpanded = false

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
            BranchLine(source: summary.sourceBranch, target: summary.targetBranch)
            if !snapshot.commits.isEmpty {
                CommitTrail(commits: snapshot.commits, now: model.now, isExpanded: $commitsExpanded)
                    .padding(.vertical, 2)
            }
            ThemeDivider()
            HStack(spacing: 10) {
                person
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
            BoardCardActions(model: model, key: key, tile: tile, snapshot: snapshot, onRename: onRename)
                .padding(.top, 11)
                .padding(.trailing, 12)
                .opacity(showsActions ? 1 : 0)
                .offset(y: showsActions ? 0 : -3)
                .animation(Motion.hover, value: showsActions)
        }
        .selectableGlass(isSelected: isSelected, isHovering: isHovering)
        .keyboardSelectionRing(showsFocusRing, cornerRadius: Theme.radius)
        .contentShape(SmoothRect())
        .onHover { isHovering = $0 }
        .onTapGesture(perform: onOpen)
        .contextMenu {
            BoardTileMenuItems(model: model, key: key, tile: tile, snapshot: snapshot, onRename: onRename)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(summary.providerKind.formattedNumber(summary.key.number)) \(UIFormat.untrustedDisplay(summary.title))")
        .accessibilityAddTraits(isSelected ? [.isSelected, .isButton] : [.isButton])
        .accessibilityAction { onOpen() }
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
                if summary.state != .open {
                    Chip(text: summary.state == .merged ? "Merged" : "Closed", symbol: summary.state == .merged ? "arrow.triangle.merge" : "xmark",
                         tone: summary.state == .merged ? .success : .neutral)
                }
                if let syncError {
                    Chip(text: "Not refreshed", symbol: "exclamationmark.triangle", tone: .attention)
                        .help("Couldn't refresh: \(syncError.reasonText). \(SecretRedactor.redact(syncError.message))")
                }
            }
        }
        if let entry = reviewEntry, let note = ReviewText.note(entry) {
            Label(note, systemImage: "arrow.triangle.2.circlepath")
                .scaledFont(.system(size: 11.5))
                .foregroundStyle(Theme.textSecondary)
        }
    }

    /// Reviews: who wrote it. Your own: who reviews it.
    @ViewBuilder
    private var person: some View {
        if key == .reviews || snapshot.reviewers.isEmpty {
            HStack(spacing: 6) {
                PersonAvatar(person: snapshot.summary.author, size: 18)
                Text("@\(snapshot.summary.author.username)")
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
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Reviewers: \(snapshot.reviewers.map { $0.person.displayLabel }.joined(separator: ", "))")
        }
    }
}

/// Pull requests built on each other, as one card (D74): a rail from the newest branch at the top down to the trunk,
/// one row per pull request with its branch, commits and signals. Each row opens its pull request; the stack moves
/// as a whole on the board (the stack itself can't be reordered here).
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
    @State private var isHovering = false

    var body: some View {
        let top = content.snapshots[stack.nodes.first?.id ?? ""]
        VStack(alignment: .leading, spacing: 12) {
            header(top)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(stack.nodes.enumerated()), id: \.element.id) { index, node in
                    if let snapshot = content.snapshots[node.id] {
                        StackNodeRow(model: model, key: key, snapshot: snapshot, reviewEntry: content.reviewEntries[node.id],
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
        .selectableGlass(isSelected: false, isHovering: isHovering)
        .overlay {
            // A soft brand edge sets a stack apart from single cards.
            SmoothRect()
                .strokeBorder(Theme.brandGradientDiagonal, lineWidth: 1.2)
                .opacity(0.55)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .contentShape(SmoothRect())
        .onHover { isHovering = $0 }
        .contextMenu {
            if let top {
                BoardTileMenuItems(model: model, key: key, tile: tile, snapshot: top, onRename: onRename)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Stack of \(stack.nodes.count) \(top?.summary.providerKind.changeRequestNounPlural ?? "pull requests") on \(stack.trunk)")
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
                Text("Stack · \(stack.nodes.count) \(top?.summary.providerKind.changeRequestAbbreviation ?? "PR")s")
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
                Menu {
                    BoardTileMenuItems(model: model, key: key, tile: tile, snapshot: top, onRename: onRename)
                } label: {
                    Image(systemName: "ellipsis")
                        .modifier(IconButtonLook(size: 26, filled: false))
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .opacity(isHovering ? 1 : 0.55)
                .help("More")
                .accessibilityLabel("Stack actions")
            }
        }
    }

    /// "on #42" when a row's base isn't the row below it (two branches on one base).
    private func baseLabel(for node: PRStack.Node, at index: Int) -> String? {
        guard let parent = node.parentID else { return nil }
        let below = stack.nodes.indices.contains(index + 1) ? stack.nodes[index + 1].id : nil
        guard parent != below, let base = content.snapshots[parent] else { return nil }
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
                .accessibilityLabel("Merges into \(stack.trunk)")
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
                BranchLine(source: summary.sourceBranch, target: nil)
                // Commits and signals share a row while they fit, else the signals go under the commits.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) {
                        commitsToggle
                        Spacer(minLength: 4)
                        ChangeRequestSignals(model: model, snapshot: snapshot)
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        commitsToggle
                        ChangeRequestSignals(model: model, snapshot: snapshot)
                    }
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
        .onHover { hovering in withAnimation(Motion.hover) { isHovering = hovering } }
        .onTapGesture(perform: onOpen)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(summary.providerKind.formattedNumber(summary.key.number)) \(UIFormat.untrustedDisplay(summary.title))")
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
                    Text("\(snapshot.commits.count) commit\(snapshot.commits.count == 1 ? "" : "s")")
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
