import AppKit
import MergeCueCore
import SwiftUI

/// Reviews and Pull requests as a board of cards (D74, the default view): the owner's groups first, then the
/// screen's own sections (review lanes, or open and closed pull requests). Pull requests built on each other show as
/// one stack card. Cards are dragged to reorder them, into a group, out of one, or onto "New group".
struct PullRequestBoard: View {
    @Bindable var model: AppModel
    let key: BoardKey
    @State private var session = BoardDragSession()
    @State private var renamingGroupID: String?
    @FocusState private var boardFocused: Bool

    var body: some View {
        let content = model.board(key)
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding(.horizontal, 22)
                .padding(.bottom, 12)
            ThemeDivider()
            if model.state.accounts.isEmpty {
                NothingSelected(title: "No accounts", symbol: "person.crop.circle.badge.plus",
                                message: "Connect GitHub, GitLab or Bitbucket Cloud in Settings › Accounts.")
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 22) {
                            notices
                            if content.hasCards {
                                ForEach(Array(content.sections.enumerated()), id: \.element.id) { _, section in
                                    BoardSectionView(model: model, key: key, section: section, content: content, session: session,
                                                     renamingGroupID: $renamingGroupID, boardFocused: $boardFocused)
                                        .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .top)))
                                }
                                if session.tileID != nil {
                                    NewGroupDropZone(isTargeted: session.targetSectionID == NewGroupDropZone.id)
                                        .onDrop(of: BoardDrop.types, delegate: NewGroupDropDelegate(
                                            model: model, key: key, session: session, onCreate: { renamingGroupID = $0 }))
                                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                                }
                            } else {
                                emptyState
                            }
                            if key == .reviews {
                                ReviewCoverageNote(model: model)
                            }
                        }
                        .padding(.horizontal, 22)
                        .padding(.top, 18)
                        .padding(.bottom, 40)
                        .animation(Motion.smooth, value: session.tileID != nil)
                        .animation(Motion.smooth, value: content.sections.map(\.id))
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
                        withAnimation(Motion.smooth) { proxy.scrollTo(id) }
                    }
                    // A drag dropped outside the window never reports back: the next pointer move with the button
                    // up ends it. (Hover also fires while the drag itself starts, with the button still down.)
                    .onContinuousHover { phase in
                        guard case .active = phase, session.isActive, NSEvent.pressedMouseButtons & 1 == 0 else { return }
                        withAnimation(Motion.snappy) { session.end() }
                    }
                    .accessibilityLabel(key == .reviews ? "Pull and merge requests you review" : "Pull and merge requests")
                    .accessibilityHint("Use the arrow keys to move, Return to open. Drag cards to rearrange them.")
                }
            }
        }
    }

    @ViewBuilder
    private var header: some View {
        // The label folds to its icon when the board is narrow.
        let newGroup = ViewThatFits(in: .horizontal) {
            newGroupButton(iconOnly: false)
            newGroupButton(iconOnly: true)
        }
        switch key {
        case .reviews: ReviewFilterBar(model: model, wide: true) { newGroup }
        case .pullRequests: ChangeRequestFilterBar(model: model, wide: true) { newGroup }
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

    /// Tracking prompts and accounts with a problem; a problem on one account never hides the others.
    @ViewBuilder
    private var notices: some View {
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

    @ViewBuilder
    private var emptyState: some View {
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

/// A section of the board: its header, then its cards in columns. A group sits in a tray of its colour.
struct BoardSectionView: View {
    let model: AppModel
    let key: BoardKey
    let section: BoardSection
    let content: BoardContent
    let session: BoardDragSession
    @Binding var renamingGroupID: String?
    var boardFocused: FocusState<Bool>.Binding

    var body: some View {
        let isCollapsed = model.isBoardSectionCollapsed(section, in: key)
        let isTarget = session.isActive && session.targetSectionID == section.id
        VStack(alignment: .leading, spacing: 14) {
            if hasHeader {
                BoardSectionHeader(model: model, key: key, section: section, count: section.ids.count, isCollapsed: isCollapsed,
                                   renamingGroupID: $renamingGroupID)
                    .onDrag {
                        guard let group = section.group else { return NSItemProvider() }
                        session.groupID = group.id
                        return NSItemProvider(object: group.name as NSString)
                    }
                    .onDrop(of: BoardDrop.types, delegate: BoardSectionDropDelegate(model: model, key: key, session: session, section: section))
            }
            if !isCollapsed {
                if section.tiles.isEmpty {
                    emptyBody
                } else {
                    BoardMasonryLayout {
                        ForEach(Array(section.tiles.enumerated()), id: \.element.id) { index, tile in
                            tileView(tile)
                                .transition(Motion.listTransition)
                                .appearStaggered(index)
                        }
                    }
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
        }
        .padding(section.group == nil ? 0 : 16)
        .background { tray(isTarget: isTarget) }
        .onDrop(of: BoardDrop.types, delegate: BoardSectionDropDelegate(model: model, key: key, session: session, section: section))
        .opacity(session.groupID == section.group?.id && section.group != nil ? 0.5 : 1)
    }

    private var hasHeader: Bool {
        switch section.kind {
        case .group: true
        case .auto(let auto): !auto.title.isEmpty
        }
    }

    @ViewBuilder
    private var emptyBody: some View {
        switch section.kind {
        case .group:
            HStack(spacing: 8) {
                Image(systemName: "hand.draw")
                Text("Drag cards here")
            }
            .scaledFont(.system(size: 12.5, weight: .medium))
            .foregroundStyle(Theme.textTertiary)
            .frame(maxWidth: .infinity, minHeight: 64)
            .overlay {
                SmoothRect(radius: 22)
                    .strokeBorder(Theme.borderStrong, style: StrokeStyle(lineWidth: 1.2, dash: [5, 5]))
            }
        case .auto(let auto):
            if let text = auto.emptyText {
                Text(text)
                    .scaledFont(.system(size: 12))
                    .foregroundStyle(Theme.textTertiary)
                    .padding(.horizontal, 6)
            }
        }
    }

    @ViewBuilder
    private func tray(isTarget: Bool) -> some View {
        if let group = section.group {
            let color = group.color.color
            SmoothRect(radius: 40)
                .fill(color.opacity(isTarget ? 0.13 : 0.06))
                .overlay(SmoothRect(radius: 40).strokeBorder(color.opacity(isTarget ? 0.7 : 0.22), lineWidth: isTarget ? 2 : 1))
                .animation(Motion.hover, value: isTarget)
        } else if isTarget {
            SmoothRect(radius: 40)
                .strokeBorder(Theme.accent.opacity(0.35), style: StrokeStyle(lineWidth: 1.5, dash: [6, 6]))
                .padding(-10)
        }
    }

    @ViewBuilder
    private func tileView(_ tile: BoardTile) -> some View {
        let selected = model.selectedChangeRequestID
        let isDragged = session.tileID == tile.id
        Group {
            if let stack = tile.stack {
                BoardStackCard(model: model, key: key, tile: tile, stack: stack, content: content,
                               selectedID: tile.members.contains(selected ?? "") ? selected : nil,
                               showsFocusRing: boardFocused.wrappedValue,
                               onOpen: open, onRename: { renamingGroupID = $0 })
            } else if let snapshot = content.snapshots[tile.id] {
                BoardPRCard(model: model, key: key, tile: tile, snapshot: snapshot, reviewEntry: content.reviewEntries[tile.id],
                            syncError: content.syncErrors[tile.id], isSelected: selected == tile.id,
                            showsFocusRing: selected == tile.id && boardFocused.wrappedValue,
                            onOpen: { open(tile.id) }, onRename: { renamingGroupID = $0 })
                    .id(tile.id)
            }
        }
        // The dragged card stays as a dimmed placeholder where it would land.
        .opacity(isDragged ? 0.35 : 1)
        .scaleEffect(isDragged ? 0.97 : 1)
        .overlay {
            if isDragged {
                SmoothRect()
                    .strokeBorder(Theme.accent, style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
                    .accessibilityHidden(true)
            }
        }
        .animation(Motion.hover, value: isDragged)
        .onDrag {
            session.tileID = tile.id
            return BoardDrop.itemProvider(for: content.snapshots[tile.members.first ?? tile.id])
        }
        .onDrop(of: BoardDrop.types, delegate: BoardTileDropDelegate(model: model, key: key, session: session, target: tile, section: section))
    }

    private func open(_ id: String) {
        model.openChangeRequest(id)
        boardFocused.wrappedValue = true
    }
}

/// A section's header. A group's shows its colour, name (double-click to rename), count and menu; it can be dragged
/// to reorder groups. The screen's own sections show their title and hint like the list's lane headers.
struct BoardSectionHeader: View {
    let model: AppModel
    let key: BoardKey
    let section: BoardSection
    var count: Int
    var isCollapsed: Bool
    @Binding var renamingGroupID: String?
    @State private var draftName = ""
    @FocusState private var nameFocused: Bool

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            Button {
                withAnimation(Motion.smooth) { model.toggleBoardSection(section, in: key) }
            } label: {
                Image(systemName: "chevron.right")
                    .scaledFont(.system(size: 10, weight: .bold))
                    .foregroundStyle(Theme.textTertiary)
                    .rotationEffect(.degrees(isCollapsed ? 0 : 90))
                    .frame(width: 18, height: 18)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isCollapsed ? "Expand \(title)" : "Collapse \(title)")
            if let group = section.group {
                Circle()
                    .fill(group.color.color)
                    .frame(width: 10, height: 10)
                    .shadow(color: group.color.color.opacity(0.6), radius: 4)
                    .accessibilityHidden(true)
                if renamingGroupID == group.id {
                    TextField("Group name", text: $draftName)
                        .textFieldStyle(.plain)
                        .scaledFont(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .focused($nameFocused)
                        .frame(maxWidth: 320)
                        .onAppear {
                            draftName = group.name
                            nameFocused = true
                        }
                        .onSubmit { commitRename(group) }
                        .onExitCommand { renamingGroupID = nil }
                        .onChange(of: nameFocused) { _, focused in if !focused { commitRename(group) } }
                } else {
                    Text(group.name)
                        .scaledFont(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                        .onTapGesture(count: 2) { renamingGroupID = group.id }
                        .help("Double-click to rename. Drag to reorder groups.")
                }
                CountBadge(count: count)
                Spacer(minLength: 0)
                groupMenu(group)
            } else if case .auto(let auto) = section.kind {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 8) {
                        Text(auto.title)
                            .scaledFont(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Theme.textPrimary)
                        CountBadge(count: count, highlighted: auto.id == ReviewLane.toReview.rawValue && count > 0)
                    }
                    if let hint = auto.hint {
                        Text(hint)
                            .scaledFont(.system(size: 11.5))
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(title), \(count)")
        .accessibilityAddTraits(.isHeader)
    }

    private var title: String {
        switch section.kind {
        case .group(let group): group.name
        case .auto(let auto): auto.title
        }
    }

    private func commitRename(_ group: BoardGroup) {
        guard renamingGroupID == group.id else { return }
        model.updateBoard(key) { $0.renameGroup(group.id, to: draftName) }
        renamingGroupID = nil
    }

    private func groupMenu(_ group: BoardGroup) -> some View {
        let groups = model.boardLayout(key).groups
        let index = groups.firstIndex { $0.id == group.id } ?? 0
        return Menu {
            Button("Rename") { renamingGroupID = group.id }
            Menu("Color") {
                ForEach(BoardGroupColor.allCases) { color in
                    Button {
                        withAnimation(Motion.smooth) { model.updateBoard(key) { $0.recolorGroup(group.id, color) } }
                    } label: {
                        if color == group.color { Label(color.displayName, systemImage: "checkmark") } else { Text(color.displayName) }
                    }
                }
            }
            Divider()
            Button("Move Up") { withAnimation(Motion.smooth) { model.updateBoard(key) { $0.shiftGroup(group.id, by: -1) } } }
                .disabled(index == 0)
            Button("Move Down") { withAnimation(Motion.smooth) { model.updateBoard(key) { $0.shiftGroup(group.id, by: 1) } } }
                .disabled(index >= groups.count - 1)
            Divider()
            Button("Delete Group", role: .destructive) {
                withAnimation(Motion.smooth) { model.updateBoard(key) { $0.deleteGroup(group.id) } }
            }
        } label: {
            Image(systemName: "ellipsis")
                .modifier(IconButtonLook(size: 26, filled: false))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Group options. Deleting a group keeps its pull requests.")
        .accessibilityLabel("\(group.name) options")
    }
}

extension BoardGroupColor {
    var color: Color {
        switch self {
        case .blue: Theme.blue
        case .violet: Theme.violet
        case .cyan: Theme.cyan
        case .mint: Theme.mint
        case .amber: Theme.waiting
        case .rose: Theme.needs
        }
    }
}
