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
    @State private var renamingGroupID: String?
    @State private var width: CGFloat = 1_000
    @FocusState private var boardFocused: Bool

    private var isList: Bool { presentation == .list }

    var body: some View {
        let content = model.board(key)
        VStack(alignment: .leading, spacing: 0) {
            Group {
                if model.state.accounts.isEmpty {
                    NothingSelected(title: "No accounts", symbol: "person.crop.circle.badge.plus",
                                    message: "Connect GitHub, GitLab or Bitbucket Cloud in Settings › Accounts.")
                } else {
                    ScrollViewReader { proxy in
                        ScrollView(isList ? .vertical : [.vertical, .horizontal]) {
                            Group {
                                if isList { listBody(content) } else { gridBody(content) }
                            }
                            .padding(.horizontal, isList ? 12 : BoardReach.margin)
                            .padding(.top, isList ? 12 : 18)
                            .padding(.bottom, 40)
                            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
                            .modifier(BoardSidewaysRoom(model: model, key: key, content: content, isActive: !isList, width: width))
                        }
                        .modifier(BoardSidewaysScroll(isActive: !isList))
                        .scrollEdgeFade(sideways: !isList)
                        .shadowRoom()
                        .staggerWindow()
                        .auroraFollowsScroll()
                        .modifier(BoardSelectionFollower(model: model, key: key, boardFocused: $boardFocused, proxy: proxy))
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
            .scrollHeader {
                header
                    .padding(.horizontal, isList ? 16 : 22)
                    .padding(.bottom, isList ? 10 : 12)
                    .modifier(BoardPanelInsetPadding(isActive: !isList))
            }
        }
    }

    // MARK: Grid

    private func gridBody(_ content: BoardContent) -> some View {
        // Collapsed blocks build nothing; the others build only the cards on screen (lazy columns, D86).
        VStack(alignment: .leading, spacing: 22) {
            BoardNotices(model: model, key: key)
                .modifier(BoardPanelInsetPadding())
                .boardStaysPut()
            if content.hasCards {
                ForEach(content.rows, id: \.self) { row in
                    let sections = row.compactMap(content.section(id:))
                    if BoardReach.isSideBySide(sections.count, width: width) {
                        let shared = (width - BoardReach.blockSpacing * CGFloat(sections.count - 1)) / CGFloat(sections.count)
                        HStack(alignment: .top, spacing: BoardReach.blockSpacing) {
                            ForEach(sections) { section in
                                block(section, content: content, width: shared, makesRoom: false)
                                    .frame(maxWidth: .infinity, alignment: .top)
                            }
                        }
                    } else {
                        ForEach(sections) { section in block(section, content: content, width: width, makesRoom: true) }
                    }
                }
                newGroupZone
                    .modifier(BoardPanelInsetPadding())
                    .boardStaysPut()
            } else {
                BoardEmptyState(model: model, key: key)
                    .modifier(BoardPanelInsetPadding())
                    .boardStaysPut()
            }
            if key == .reviews {
                ReviewCoverageNote(model: model)
                    .modifier(BoardPanelInsetPadding())
                    .boardStaysPut()
            }
        }
        .animation(Motion.smooth, value: session.tileID != nil)
        .animation(Motion.smooth, value: content.rows)
    }

    private func block(_ section: BoardSection, content: BoardContent, width: CGFloat, makesRoom: Bool) -> some View {
        BoardSectionView(model: model, key: key, section: section, content: content, availableWidth: width,
                         makesRoom: makesRoom, session: session,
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
            ForEach(section.tiles) { tile in
                BoardTileView(model: model, key: key, tile: tile, section: section, content: content, session: session, isList: true,
                              groupColor: section.group?.color.color, renamingGroupID: $renamingGroupID, boardFocused: $boardFocused)
                    .transition(Motion.boardTransition)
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
            let accounts = ChangeRequestQueryUI.run(state: model.state, filter: model.changeRequestFilter, now: model.now)
            let problems = accounts.filter { $0.listState.isProblem }
            let failures = accounts.flatMap { section in section.failuresWithoutRow.map { (section.account, $0) } }
            if !problems.isEmpty || !failures.isEmpty {
                BoardMasonryLayout(minColumnWidth: 340) {
                    ForEach(problems) { section in
                        AccountListStateRow(model: model, section: section)
                            .padding(Theme.cardPadding)
                            .cardBackground()
                    }
                    ForEach(failures, id: \.1.changeRequest) { account, failure in
                        FailedChangeRequestRow(model: model, account: account, failure: failure)
                    }
                }
            }
        }
    }
}

/// The search and filters leave nothing; one click shows everything again.
struct NoFilterMatches: View {
    var onClear: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            NothingSelected(title: "No matches", symbol: "line.3.horizontal.decrease.circle",
                            message: "Nothing matches the search and filters.")
            Button("Clear Filters") { withAnimation(Motion.snappy) { onClear() } }
                .buttonStyle(SecondaryButtonStyle())
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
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
            if model.changeRequestFilter.isNarrowed {
                NoFilterMatches { model.resetFilter(.pullRequests) }
            } else {
                NothingSelected(title: "No pull requests", symbol: "arrow.triangle.pull",
                                message: "Your open pull and merge requests appear here.")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 40)
            }
        }
    }
}

/// The board's keyboard handling and scrolling to the selection (D86). It reads the selection in its own body, so a
/// new selection re-runs this modifier and the two cards whose flags changed, not the board.
private struct BoardSelectionFollower: ViewModifier {
    let model: AppModel
    let key: BoardKey
    var boardFocused: FocusState<Bool>.Binding
    let proxy: ScrollViewProxy

    func body(content: Content) -> some View {
        content
            .keyboardList(isFocused: boardFocused, hasSelection: model.selectedChangeRequestID != nil,
                          onMove: { model.moveBoardSelection(key, by: $0) },
                          onOpen: { if let id = model.selectedChangeRequestID { model.openChangeRequest(id) } },
                          onPrimary: { model.performChangeRequestPrimaryAction() },
                          onTriage: { model.handleTriageKey($0, on: model.boardTriageTarget, surface: .window) })
            .onChange(of: model.selectedChangeRequestID) { _, id in
                guard boardFocused.wrappedValue, let id else { return }
                withAnimation(Motion.smooth) { proxy.scrollTo(id) }
            }
    }
}
