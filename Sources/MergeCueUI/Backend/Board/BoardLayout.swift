import Foundation

/// How Reviews and Pull requests show their change requests (D74): a board of cards (the default) or the list.
public nonisolated enum PullRequestViewMode: String, Sendable, Hashable, CaseIterable, Codable {
    case grid, list

    public var title: String {
        switch self {
        case .grid: "Grid"
        case .list: "List"
        }
    }

    public var symbol: String {
        switch self {
        case .grid: "square.grid.2x2"
        case .list: "list.bullet"
        }
    }
}

/// The screens that have a board, also the key their arrangement and view mode are saved under.
public nonisolated enum BoardKey: String, Sendable, Hashable, CaseIterable, Codable {
    case reviews, pullRequests
}

/// A group's colour, picked from the app palette.
public nonisolated enum BoardGroupColor: String, Sendable, Hashable, CaseIterable, Codable, Identifiable {
    case blue, violet, cyan, mint, amber, rose

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .blue: "Blue"
        case .violet: "Violet"
        case .cyan: "Cyan"
        case .mint: "Mint"
        case .amber: "Amber"
        case .rose: "Rose"
        }
    }

    /// The colour a new group gets: the first one not in use, then round again.
    static func next(after groups: [BoardGroup]) -> BoardGroupColor {
        let used = groups.map(\.color)
        return allCases.first { !used.contains($0) } ?? allCases[groups.count % allCases.count]
    }
}

/// A named, coloured group of cards the owner made on a board (an initiative, a release, a team).
public nonisolated struct BoardGroup: Sendable, Hashable, Codable, Identifiable {
    public var id: String
    public var name: String
    public var color: BoardGroupColor
    /// Change request ids in the order the owner arranged them. Ids that aren't listed right now (merged, filtered
    /// out) keep their place for when they come back.
    public var members: [String]
    public var isCollapsed: Bool

    public init(id: String, name: String, color: BoardGroupColor, members: [String] = [], isCollapsed: Bool = false) {
        self.id = id
        self.name = name
        self.color = color
        self.members = members
        self.isCollapsed = isCollapsed
    }
}

/// Where a dragged card lands.
public nonisolated enum BoardDestination: Sendable, Hashable {
    /// Inside a group.
    case group(String)
    /// Outside every group (the screen's own sections: review lanes, or all pull requests).
    case loose
}

/// The owner's arrangement of one screen's board (D74): their groups, and the order of the cards outside groups.
/// Only ids are kept, never titles or other provider data. A stack moves as one card, so every move takes all of
/// its change request ids.
public nonisolated struct BoardLayout: Sendable, Hashable, Codable {
    public var groups: [BoardGroup]
    /// Change request ids outside groups, in the order the owner dragged them to. Cards never dragged keep their place
    /// in the screen's own order (see `BoardArrangement.applyRanking`).
    public var ranking: [String]
    /// The board's blocks (groups and the screen's own sections, by `BoardSection.id`) in rows; blocks in one row
    /// sit side by side as columns. Blocks not listed take their default place (`resolvedRows`).
    public var rows: [[String]]
    /// Blocks shown as a list of rows instead of a grid of cards (on the board; the list view always lists).
    public var listBlocks: Set<String>

    public init(groups: [BoardGroup] = [], ranking: [String] = [], rows: [[String]] = [], listBlocks: Set<String> = []) {
        self.groups = groups
        self.ranking = ranking
        self.rows = rows
        self.listBlocks = listBlocks
    }

    private enum CodingKeys: String, CodingKey { case groups, ranking, rows, listBlocks }

    /// Layouts saved before blocks could be arranged (D74) have only groups and ranking.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        groups = try container.decodeIfPresent([BoardGroup].self, forKey: .groups) ?? []
        ranking = try container.decodeIfPresent([String].self, forKey: .ranking) ?? []
        rows = try container.decodeIfPresent([[String]].self, forKey: .rows) ?? []
        listBlocks = try container.decodeIfPresent(Set<String>.self, forKey: .listBlocks) ?? []
    }

    /// Longest group name kept.
    static let maxNameLength = 60

    /// The group holding `id`, if any.
    public func groupID(of id: String) -> String? {
        groups.first { $0.members.contains(id) }?.id
    }

    /// Moves a card (`ids`, all of a stack's change requests) to `destination`, in front of the card `before` (its
    /// ids), or to the end. `looseOrder` is the order the cards outside groups are shown in right now, which becomes
    /// the ranking when the move lands there.
    public mutating func move(_ ids: [String], to destination: BoardDestination, before: [String]? = nil, looseOrder: [String] = []) {
        guard !ids.isEmpty else { return }
        let moving = Set(ids)
        if let before, !Set(before).isDisjoint(with: moving) { return }
        for index in groups.indices { groups[index].members.removeAll { moving.contains($0) } }
        switch destination {
        case .group(let groupID):
            guard let index = groups.firstIndex(where: { $0.id == groupID }) else { return }
            ranking.removeAll { moving.contains($0) }
            let at = before.flatMap { target in groups[index].members.firstIndex { target.contains($0) } } ?? groups[index].members.endIndex
            groups[index].members.insert(contentsOf: ids, at: at)
        case .loose:
            var order = looseOrder.filter { !moving.contains($0) }
            let at = before.flatMap { target in order.firstIndex { target.contains($0) } } ?? order.endIndex
            order.insert(contentsOf: ids, at: at)
            // Keep ranked ids that aren't shown right now (filtered out), after the ones that are.
            let shown = Set(order)
            ranking = order + ranking.filter { !shown.contains($0) }
        }
    }

    /// Adds a group named `name` (trimmed, capped; "New group" when blank) holding `ids`, after the other groups.
    /// Returns its id.
    @discardableResult
    public mutating func addGroup(named name: String, with ids: [String] = [], id: String = UUID().uuidString) -> String {
        let moving = Set(ids)
        for index in groups.indices { groups[index].members.removeAll { moving.contains($0) } }
        ranking.removeAll { moving.contains($0) }
        groups.append(BoardGroup(id: id, name: Self.cleanName(name), color: .next(after: groups), members: ids))
        return id
    }

    public mutating func renameGroup(_ id: String, to name: String) {
        guard let index = groups.firstIndex(where: { $0.id == id }) else { return }
        groups[index].name = Self.cleanName(name)
    }

    public mutating func recolorGroup(_ id: String, _ color: BoardGroupColor) {
        guard let index = groups.firstIndex(where: { $0.id == id }) else { return }
        groups[index].color = color
    }

    public mutating func setGroupCollapsed(_ id: String, _ collapsed: Bool) {
        guard let index = groups.firstIndex(where: { $0.id == id }) else { return }
        groups[index].isCollapsed = collapsed
    }

    /// Removes a group; its cards go back to the screen's own sections.
    public mutating func deleteGroup(_ id: String) {
        groups.removeAll { $0.id == id }
        let block = BoardBlock.group(id)
        rows = rows.map { $0.filter { $0 != block } }.filter { !$0.isEmpty }
        listBlocks.remove(block)
    }

    /// Forgets ids that are no longer known at all (closed long ago and gone from the store), so the saved layout
    /// doesn't grow forever. Groups stay, even empty.
    public mutating func prune(keeping known: Set<String>) {
        for index in groups.indices { groups[index].members.removeAll { !known.contains($0) } }
        ranking.removeAll { !known.contains($0) }
        let groupBlocks = Set(groups.map { BoardBlock.group($0.id) })
        let keep: (String) -> Bool = { !BoardBlock.isGroup($0) || groupBlocks.contains($0) }
        rows = rows.map { $0.filter(keep) }.filter { !$0.isEmpty }
        listBlocks = listBlocks.filter(keep)
    }

    static func cleanName(_ name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "\n", with: " ")
        return trimmed.isEmpty ? "New group" : String(trimmed.prefix(maxNameLength))
    }
}
