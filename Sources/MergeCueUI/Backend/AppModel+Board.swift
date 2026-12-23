import Foundation
import MergeCueCore

/// What a board shows (D74): its sections and cards, and the data each card is drawn from.
public struct BoardContent: Sendable, Hashable {
    /// Every section, row by row and left to right within a row.
    public var sections: [BoardSection]
    /// The sections' ids (`BoardSection.id`, the block ids) in rows; a row's blocks sit side by side on the board.
    public var rows: [[String]]
    public var snapshots: [String: ChangeRequestSnapshot]
    /// Reviews only: the review state of each change request.
    public var reviewEntries: [String: ReviewEntry]
    /// Pull requests only: the last refresh of these failed (the card shows the stored data).
    public var syncErrors: [String: ChangeRequestSyncError]

    /// Every change request on the board, section by section and card by card.
    public var orderedIDs: [String] { sections.flatMap(\.ids) }
    /// The board's cards outside the owner's groups, in display order (what `BoardLayout.move` ranks).
    public var looseIDs: [String] { sections.filter { $0.group == nil }.flatMap(\.ids) }
    public var hasCards: Bool { sections.contains { !$0.tiles.isEmpty } }

    public func section(id: String) -> BoardSection? {
        sections.first { $0.id == id }
    }

    /// The section holding the card `tileID`.
    public func section(ofTile tileID: String) -> BoardSection? {
        sections.first { $0.tiles.contains { $0.id == tileID } }
    }

    public func tile(_ tileID: String) -> BoardTile? {
        sections.lazy.flatMap(\.tiles).first { $0.id == tileID }
    }

    /// The card showing change request `id`.
    public func tile(containing id: String) -> BoardTile? {
        sections.lazy.flatMap(\.tiles).first { $0.members.contains(id) }
    }
}

extension AppModel {
    // MARK: View mode

    /// Grid unless the owner picked the list for this screen.
    public func viewMode(_ key: BoardKey) -> PullRequestViewMode {
        pullRequestViewModes[key] ?? .grid
    }

    public func setViewMode(_ mode: PullRequestViewMode, for key: BoardKey) {
        pullRequestViewModes[key] = mode == .grid ? nil : mode
    }

    /// The board key of the current screen, when it is Reviews or Pull requests.
    var currentBoardKey: BoardKey? {
        switch screen {
        case .reviews: .reviews
        case .changeRequests: .pullRequests
        default: nil
        }
    }

    /// The current screen shows its board.
    public var showsBoard: Bool {
        currentBoardKey.map { viewMode($0) == .grid } ?? false
    }

    // MARK: Arrangement

    public func boardLayout(_ key: BoardKey) -> BoardLayout {
        boardLayouts[key] ?? BoardLayout()
    }

    /// Changes a board's arrangement and forgets ids no longer known at all.
    public func updateBoard(_ key: BoardKey, _ change: (inout BoardLayout) -> Void) {
        var layout = boardLayout(key)
        change(&layout)
        layout.prune(keeping: Set(state.changeRequests.map(\.id)))
        boardLayouts[key] = layout == BoardLayout() ? nil : layout
    }

    /// Moves a card (all of a stack's change requests) on the board `key`.
    public func moveBoardTile(_ tile: BoardTile, to destination: BoardDestination, before target: BoardTile?, in key: BoardKey) {
        let loose = board(key).looseIDs
        updateBoard(key) { $0.move(tile.members, to: destination, before: target?.members, looseOrder: loose) }
    }

    /// Makes a group holding `tile` (or an empty one) and returns its id.
    @discardableResult
    public func addBoardGroup(_ key: BoardKey, named name: String = "New group", with tile: BoardTile? = nil) -> String {
        var id = ""
        updateBoard(key) { id = $0.addGroup(named: name, with: tile?.members ?? []) }
        return id
    }

    // MARK: Blocks

    /// Moves a block (a group or one of the screen's sections) next to another (D74).
    public func moveBoardBlock(_ block: String, to target: String, edge: BoardEdge, in key: BoardKey) {
        let shown = board(key).rows
        updateBoard(key) { $0.moveBlock(block, to: target, edge: edge, shown: shown) }
    }

    public func shiftBoardBlock(_ block: String, _ shift: BoardShift, in key: BoardKey) {
        let shown = board(key).rows
        updateBoard(key) { $0.shiftBlock(block, shift, shown: shown) }
    }

    public func canShiftBoardBlock(_ block: String, _ shift: BoardShift, in key: BoardKey) -> Bool {
        boardLayout(key).canShift(block, shift, shown: board(key).rows)
    }

    /// The block shows its cards as a list on the board.
    public func isBoardBlockList(_ block: String, in key: BoardKey) -> Bool {
        boardLayout(key).isList(block)
    }

    public func setBoardBlockList(_ block: String, _ list: Bool, in key: BoardKey) {
        updateBoard(key) { $0.setList(block, list) }
    }

    /// Sections in the owner's rows: `sections` come in the default order (groups, then the screen's own).
    static func boardContent(sections: [BoardSection], layout: BoardLayout, snapshots: [String: ChangeRequestSnapshot],
                             reviewEntries: [String: ReviewEntry], syncErrors: [String: ChangeRequestSyncError]) -> BoardContent {
        let rows = layout.resolvedRows(blocks: sections.map(\.id))
        let byID = Dictionary(sections.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return BoardContent(sections: rows.joined().compactMap { byID[$0] }, rows: rows, snapshots: snapshots,
                            reviewEntries: reviewEntries, syncErrors: syncErrors)
    }

    // MARK: Boards

    /// The board of `key` with the screen's current filters.
    public func board(_ key: BoardKey) -> BoardContent {
        switch key {
        case .reviews: reviewBoard
        case .pullRequests: changeRequestBoard
        }
    }

    /// Reviews (D53, D74): the owner's groups, then the review lanes ("AI reviewing" only while something is marked).
    public var reviewBoard: BoardContent {
        let queue = reviewQueue
        let lanes = ReviewQueue.lanes.filter { $0 != .aiReviewing || !queue.aiReviewing.isEmpty }
        let sections = lanes.map { lane in
            BoardAutoSection(id: lane.rawValue, title: lane.title, hint: ReviewLaneHeader.hint(lane),
                             ids: queue.entries(lane).map(\.id),
                             // "You're all caught up" would be wrong while a filter hides what is waiting.
                             showsWhenEmpty: !reviewFilter.isNarrowed, emptyText: ReviewList.emptyText(lane))
        }
        let entries = queue.all
        let layout = boardLayout(.reviews)
        return Self.boardContent(
            sections: BoardArrangement.arrange(sections: sections, snapshots: entries.map(\.snapshot), layout: layout), layout: layout,
            snapshots: Dictionary(entries.map { ($0.id, $0.snapshot) }, uniquingKeysWith: { first, _ in first }),
            reviewEntries: Dictionary(entries.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first }),
            syncErrors: [:]
        )
    }

    /// Pull requests (D74, D81): the owner's groups, then the open ones (latest activity first), then "Recently merged
    /// and closed" (the owner's own, inside the window or kept), then "Archived" while it is shown.
    public var changeRequestBoard: BoardContent {
        let accounts = ChangeRequestQueryUI.run(state: state, filter: changeRequestFilter, now: now)
        let all = accounts.flatMap(\.items).sorted { ($0.summary.updatedAt, $0.id) > ($1.summary.updatedAt, $1.id) }
        let layout = boardLayout(.pullRequests)
        let finishedChoices = finishedPullRequests
        let hidden = Set(all.filter {
            finishedChoices.isHidden($0, inGroup: layout.groupID(of: $0.id) != nil, now: now)
        }.map(\.id))
        let showArchived = changeRequestFilter.includeArchived
        let items = showArchived ? all : all.filter { !hidden.contains($0.id) }
        let open = items.filter { $0.summary.state == .open && !hidden.contains($0.id) }.map(\.id)
        let recent = items.filter { $0.summary.state != .open && !hidden.contains($0.id) }.map(\.id)
        let archived = items.filter { hidden.contains($0.id) }.map(\.id)
        // The open section needs no title on its own; next to groups or finished ones it says what it holds.
        let openTitle = !recent.isEmpty || showArchived ? "Open" : layout.groups.isEmpty ? "" : "Not in a group"
        var sections = [BoardAutoSection(id: "open", title: openTitle, ids: open)]
        if !recent.isEmpty {
            sections.append(BoardAutoSection(
                id: Self.recentFinishedSectionID, title: "Recently merged and closed",
                hint: "Archived after \(finishedChoices.window.title) unless you keep them.", ids: recent
            ))
        }
        if showArchived {
            sections.append(BoardAutoSection(
                id: Self.archivedSectionID, title: "Archived",
                hint: "Archived by you or finished more than \(finishedChoices.window.title) ago. MergeCue does not check them for updates.",
                ids: archived, showsWhenEmpty: true,
                // There may well be archived ones that the search or a filter hides.
                emptyText: changeRequestFilter.isNarrowed ? "Nothing archived matches the search and filters." : "Nothing archived."
            ))
        }
        var errors: [String: ChangeRequestSyncError] = [:]
        for account in accounts {
            for snapshot in account.items { if let failure = account.failure(for: snapshot.key) { errors[snapshot.id] = failure } }
        }
        return Self.boardContent(
            sections: BoardArrangement.arrange(sections: sections, snapshots: items, layout: layout), layout: layout,
            snapshots: Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first }),
            reviewEntries: [:],
            syncErrors: errors
        )
    }

    /// A block's cards in `count` columns (D86): the kept placement while the block's cards and column count are the
    /// same, else a new one from the cards' remembered heights. Called from the block's body; it only changes
    /// unobserved bookkeeping.
    func boardColumns(_ section: BoardSection, in key: BoardKey, count: Int) -> [[BoardTile]] {
        let ids = section.tiles.map(\.id)
        let byID = Dictionary(section.tiles.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let cacheKey = "\(key.rawValue)|\(section.id)"
        let columns: [[String]]
        if let kept = boardColumnPlacements[cacheKey], kept.count == count, kept.ids == ids {
            columns = kept.columns
        } else {
            columns = BoardColumns.assign(ids, columns: count, spacing: 14) { id in
                self.boardCardHeights[id] ?? byID[id].map(BoardColumns.estimatedHeight) ?? 260
            }
            boardColumnPlacements[cacheKey] = BoardColumnPlacement(ids: ids, count: count, columns: columns)
        }
        return columns.map { $0.compactMap { byID[$0] } }
    }

    /// The selection flag of change request `id` (D86), made on first use. Read it instead of
    /// `selectedChangeRequestID` where one view stands for one change request.
    func selectionFlag(_ id: String) -> SelectionFlag {
        if let flag = selectionFlags[id] { return flag }
        let flag = SelectionFlag(isSelected: selectedChangeRequestID == id)
        selectionFlags[id] = flag
        return flag
    }

    /// Remembers a board card's height for the next placement of its block (D86).
    func rememberBoardCardHeight(_ id: String, _ height: Double) {
        guard height > 0, boardCardHeights[id] != height else { return }
        boardCardHeights[id] = height
    }

    // MARK: Collapsing

    public func isBoardSectionCollapsed(_ section: BoardSection, in key: BoardKey) -> Bool {
        switch section.kind {
        case .group(let group): return group.isCollapsed
        case .auto(let auto):
            if key == .reviews, let lane = ReviewLane(rawValue: auto.id) { return collapsedReviewLanes.contains(lane) }
            return collapsedBoardSections.contains(section.id)
        }
    }

    public func toggleBoardSection(_ section: BoardSection, in key: BoardKey) {
        let collapsed = !isBoardSectionCollapsed(section, in: key)
        switch section.kind {
        case .group(let group):
            updateBoard(key) { $0.setGroupCollapsed(group.id, collapsed) }
        case .auto(let auto):
            if key == .reviews, let lane = ReviewLane(rawValue: auto.id) {
                if collapsed { collapsedReviewLanes.insert(lane) } else { collapsedReviewLanes.remove(lane) }
            } else if collapsed {
                collapsedBoardSections.insert(section.id)
            } else {
                collapsedBoardSections.remove(section.id)
            }
        }
    }

    // MARK: Keyboard

    /// Change request ids in board order, skipping collapsed sections (↑/↓ and ←/→ on the board).
    public func boardKeyboardOrder(_ key: BoardKey) -> [String] {
        board(key).sections.filter { !isBoardSectionCollapsed($0, in: key) }.flatMap(\.ids)
    }

    public func moveBoardSelection(_ key: BoardKey, by delta: Int) {
        guard let next = KeyboardSelection.step(boardKeyboardOrder(key), from: selectedChangeRequestID, by: delta) else { return }
        if next != selectedChangeRequestID { changeRequestTab = .conversation }
        selectedChangeRequestID = next
    }

    // MARK: Persistence

    func saveBoardPreferences() {
        let modes = Dictionary(uniqueKeysWithValues: pullRequestViewModes.map { ($0.key.rawValue, $0.value.rawValue) })
        environment.preferences.save(UIPreferenceKeys.pullRequestViewModes, modes.isEmpty ? nil : Self.json(modes))
        let layouts = Dictionary(uniqueKeysWithValues: boardLayouts.map { ($0.key.rawValue, $0.value) })
        environment.preferences.save(UIPreferenceKeys.boardLayouts, layouts.isEmpty ? nil : Self.json(layouts))
    }

    static func loadBoardPreferences(_ preferences: PreferenceStore) -> ([BoardKey: PullRequestViewMode], [BoardKey: BoardLayout]) {
        var modes: [BoardKey: PullRequestViewMode] = [:]
        if let data = preferences.load(UIPreferenceKeys.pullRequestViewModes)?.data(using: .utf8),
           let decoded = try? JSONDecoder().decode([String: String].self, from: data) {
            for (key, value) in decoded {
                if let key = BoardKey(rawValue: key), let mode = PullRequestViewMode(rawValue: value) { modes[key] = mode }
            }
        }
        var layouts: [BoardKey: BoardLayout] = [:]
        if let data = preferences.load(UIPreferenceKeys.boardLayouts)?.data(using: .utf8),
           let decoded = try? JSONDecoder().decode([String: BoardLayout].self, from: data) {
            for (key, value) in decoded { if let key = BoardKey(rawValue: key) { layouts[key] = value } }
        }
        return (modes, layouts)
    }

    private static func json<T: Encodable>(_ value: T) -> String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return (try? encoder.encode(value)).flatMap { String(data: $0, encoding: .utf8) }
    }
}
