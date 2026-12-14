import AppKit
import MergeCueCore
import SwiftUI

/// Reviews and Pull requests (D74), as a board of blocks (the default) or as the list column beside the detail. Both
/// show the same blocks: the owner's groups and the screen's own sections (review lanes, or open and closed pull
/// requests), in the owner's order. On the board, blocks sit in rows and side by side as columns, each showing its
/// cards as a grid or a list. Pull requests built on each other show as one stack card. Cards drag to reorder, into a
/// group, out of one, or onto "New group"; blocks drag by their header to another block's edge.
struct PullRequestBoard: View {
    @Bindable var model: AppModel
    let key: BoardKey
    var presentation: BoardPresentation = .grid
    @State private var session = BoardDragSession()
    /// Builds cards where they can be seen (D79).
    @State private var mountGate = BoardMountGate()
    @Environment(\.staggersBoardMounting) private var staggersMounting
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @State private var renamingGroupID: String?
    @State private var width: CGFloat = 1_000
    @FocusState private var boardFocused: Bool

    private var isList: Bool { presentation == .list }
    /// Blocks sit side by side only while each keeps a column of cards.
    static let minBlockWidth: CGFloat = 340

    var body: some View {
        let content = model.board(key)
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding(.horizontal, isList ? 16 : 22)
                .padding(.bottom, isList ? 10 : 12)
            ThemeDivider()
            if model.state.accounts.isEmpty {
                NothingSelected(title: "No accounts", symbol: "person.crop.circle.badge.plus",
                                message: "Connect GitHub, GitLab or Bitbucket Cloud in Settings › Accounts.")
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        Group {
                            if isList { listBody(content) } else { gridBody(content) }
                        }
                        .padding(.horizontal, isList ? 12 : 22)
                        .padding(.top, isList ? 12 : 18)
                        .padding(.bottom, 40)
                        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
                    }
                    .shadowRoom()
                    .staggerWindow()
                    .auroraFollowsScroll()
                    .keyboardList(isFocused: $boardFocused, hasSelection: model.selectedChangeRequestID != nil,
                                  onMove: { model.moveBoardSelection(key, by: $0) },
                                  onOpen: { if let id = model.selectedChangeRequestID { model.openChangeRequest(id) } },
                                  onPrimary: { model.performChangeRequestPrimaryAction() })
                    .onChange(of: model.selectedChangeRequestID) { _, id in
                        guard boardFocused, let id else { return }
                        // A card not built yet (below the fold) is built for the keyboard, then scrolled to.
                        if let tile = model.board(key).tile(containing: id) { mountGate.build(tile.id) }
                        withAnimation(Motion.smooth) { proxy.scrollTo(id) }
                    }
                    // A drag dropped outside the window never reports back: the next pointer move with the button
                    // up ends it. (Hover also fires while the drag itself starts, with the button still down.)
                    .onContinuousHover { phase in
                        guard case .active = phase, session.isActive, NSEvent.pressedMouseButtons & 1 == 0 else { return }
                        withAnimation(Motion.snappy) { session.end() }
                    }
                    .accessibilityLabel(key == .reviews ? "Pull and merge requests you review" : "Pull and merge requests")
                    .accessibilityHint("Use the arrow keys to move, Return to open. Drag cards or group headers to rearrange them.")
                }
            }
        }
    }

    // MARK: Grid

    private func gridBody(_ content: BoardContent) -> some View {
        // Collapsed blocks build nothing; the others build what can be seen (D79).
        // VoiceOver reads the whole board, so it gets every card built.
        mountGate.isEnabled = staggersMounting && !voiceOver
        let mounted = mountGate.built(content.sections.filter { !model.isBoardSectionCollapsed($0, in: key) }.flatMap { $0.tiles.map(\.id) })
        return VStack(alignment: .leading, spacing: 22) {
            BoardNotices(model: model, key: key)
            if content.hasCards {
                ForEach(content.rows, id: \.self) { row in
                    let sections = row.compactMap(content.section(id:))
                    if sections.count > 1, width / CGFloat(sections.count) >= Self.minBlockWidth {
                        HStack(alignment: .top, spacing: 18) {
                            ForEach(sections) { section in
                                block(section, content: content, mounted: mounted)
                                    .frame(maxWidth: .infinity, alignment: .top)
                            }
                        }
                    } else {
                        ForEach(sections) { section in block(section, content: content, mounted: mounted) }
                    }
                }
                newGroupZone
            } else {
                BoardEmptyState(model: model, key: key)
            }
            if key == .reviews { ReviewCoverageNote(model: model) }
        }
        .animation(Motion.smooth, value: session.tileID != nil)
        .animation(Motion.smooth, value: content.rows)
    }

    private func block(_ section: BoardSection, content: BoardContent, mounted: Set<String>) -> some View {
        BoardSectionView(model: model, key: key, section: section, content: content, mounted: mounted, mountGate: mountGate, session: session,
                         renamingGroupID: $renamingGroupID, boardFocused: $boardFocused)
            .transition(.opacity)
    }

    // MARK: List

    /// The list column: every header and row is a child of one lazy stack, so only what is on screen is built (D63).
    /// A group's rows carry its colour on their leading edge.
    private func listBody(_ content: BoardContent) -> some View {
        LazyVStack(alignment: .leading, spacing: 8) {
            BoardNotices(model: model, key: key)
            if content.hasCards {
                ForEach(Array(content.sections.enumerated()), id: \.element.id) { index, section in
                    listSection(section, content: content, isLast: index == content.sections.count - 1)
                }
                newGroupZone
            } else {
                BoardEmptyState(model: model, key: key)
            }
            if key == .reviews {
                ReviewCoverageNote(model: model)
                    .padding(.top, 10)
            }
        }
    }

    @ViewBuilder
    private func listSection(_ section: BoardSection, content: BoardContent, isLast: Bool) -> some View {
        let isCollapsed = model.isBoardSectionCollapsed(section, in: key)
        if section.hasHeader {
            let cards = BoardSectionDropDelegate(model: model, key: key, session: session, section: section)
            // In a column a block lands before the one under the pointer (or after the last one).
            let blocks = BoardBlockDropDelegate(model: model, key: key, session: session, block: section.id) { point in
                isLast && point.y > 22 ? .below : .above
            }
            BoardSectionHeader(model: model, key: key, section: section, presentation: .list, rows: content.rows, isCollapsed: isCollapsed,
                               renamingGroupID: $renamingGroupID)
                .padding(.horizontal, 6)
                .padding(.top, 12)
                .padding(.bottom, 2)
                .onDrag {
                    session.end()
                    session.blockID = section.id
                    return NSItemProvider(object: section.title as NSString)
                }
                .onDrop(of: BoardDrop.types, delegate: BoardHeaderDropDelegate(cards: cards, blocks: blocks, session: session))
                .overlay {
                    if let target = session.blockTarget, target.block == section.id { BlockDropIndicator(edge: target.edge) }
                }
                .opacity(session.blockID == section.id ? 0.45 : 1)
        }
        if !isCollapsed {
            if section.tiles.isEmpty {
                BoardSectionEmpty(section: section)
                    .padding(.bottom, 6)
                    .onDrop(of: BoardDrop.types, delegate: BoardSectionDropDelegate(model: model, key: key, session: session, section: section))
            }
            ForEach(Array(section.tiles.enumerated()), id: \.element.id) { index, tile in
                BoardTileView(model: model, key: key, tile: tile, section: section, content: content, session: session, isList: true,
                              groupColor: section.group?.color.color, renamingGroupID: $renamingGroupID, boardFocused: $boardFocused)
                    .transition(Motion.boardTransition)
                    .appearStaggered(index)
            }
        }
    }

    // MARK: Shared

    @ViewBuilder
    private var newGroupZone: some View {
        if session.tileID != nil {
            NewGroupDropZone(isTargeted: session.targetSectionID == NewGroupDropZone.id)
                .onDrop(of: BoardDrop.types, delegate: NewGroupDropDelegate(
                    model: model, key: key, session: session, onCreate: { renamingGroupID = $0 }))
                .padding(.top, isList ? 8 : 0)
                .transition(.opacity.combined(with: .move(edge: .bottom)))
        }
    }

    @ViewBuilder
    private var header: some View {
        // The label folds to its icon when there is little room.
        let newGroup = ViewThatFits(in: .horizontal) {
            if !isList { newGroupButton(iconOnly: false) }
            newGroupButton(iconOnly: true)
        }
        switch key {
        case .reviews: ReviewFilterBar(model: model, wide: !isList) { newGroup }
        case .pullRequests: ChangeRequestFilterBar(model: model, wide: !isList) { newGroup }
        }
    }

    private func newGroupButton(iconOnly: Bool) -> some View {
        Button {
            var id = ""
            withAnimation(Motion.smooth) { id = model.addBoardGroup(key) }
            renamingGroupID = id
        } label: {
            if iconOnly {
                Image(systemName: "plus.rectangle.on.rectangle")
            } else {
                Label("New Group", systemImage: "plus.rectangle.on.rectangle")
            }
        }
        .buttonStyle(SecondaryButtonStyle(size: .small))
        .help("Make a group, then drag cards into it")
        .accessibilityLabel("New Group")
    }
}

/// Tracking prompts and accounts with a problem; a problem on one account never hides the others.
struct BoardNotices: View {
    let model: AppModel
    let key: BoardKey

    var body: some View {
        switch key {
        case .reviews:
            ReviewTrackingPrompt(model: model)
        case .pullRequests:
            let accounts = ChangeRequestQueryUI.run(state: model.state, filter: model.changeRequestFilter)
            let problems = accounts.filter { $0.listState.isProblem }
            let failures = accounts.flatMap { section in section.failuresWithoutRow.map { (section.account, $0) } }
            if !problems.isEmpty || !failures.isEmpty {
                BoardMasonryLayout(minColumnWidth: 340) {
                    ForEach(problems) { section in
                        AccountListStateRow(model: model, section: section)
                            .padding(Theme.cardPadding)
                            .cardBackground(Theme.surface, radius: 11)
                    }
                    ForEach(failures, id: \.1.changeRequest) { account, failure in
                        FailedChangeRequestRow(model: model, account: account, failure: failure)
                    }
                }
            }
        }
    }
}

struct BoardEmptyState: View {
    @Bindable var model: AppModel
    let key: BoardKey

    var body: some View {
        switch key {
        case .reviews:
            ReviewEmptyState(model: model)
        case .pullRequests:
            NothingSelected(title: "No pull requests", symbol: "arrow.triangle.pull",
                            message: model.changeRequestFilter.searchText.isEmpty
                                ? "Your open pull and merge requests appear here."
                                : "Nothing matches the search.")
                .frame(maxWidth: .infinity)
                .padding(.vertical, 40)
        }
    }
}
