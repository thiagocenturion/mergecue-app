import Foundation
import MergeCueCore

/// One card on the board: a single change request, or a stack of them (D74).
public nonisolated struct BoardTile: Sendable, Hashable, Identifiable {
    /// The change request on the trunk for a stack (it stays the same while branches are added on top), else the
    /// change request itself.
    public var id: String
    /// Every change request of the card; a stack's from the top down.
    public var members: [String]
    public var stack: PRStack?
}

/// One of the screen's own sections (a review lane, or all pull requests), before the owner's groups take theirs.
public nonisolated struct BoardAutoSection: Sendable, Hashable {
    public var id: String
    public var title: String
    public var hint: String?
    /// Change request ids in the screen's own order.
    public var ids: [String]
    /// Shown even when empty (with `emptyText`).
    public var showsWhenEmpty: Bool
    public var emptyText: String?

    public init(id: String, title: String, hint: String? = nil, ids: [String], showsWhenEmpty: Bool = false, emptyText: String? = nil) {
        self.id = id
        self.title = title
        self.hint = hint
        self.ids = ids
        self.showsWhenEmpty = showsWhenEmpty
        self.emptyText = emptyText
    }
}

/// A section of the board: one of the owner's groups, or one of the screen's own sections.
public nonisolated struct BoardSection: Sendable, Hashable, Identifiable {
    public enum Kind: Sendable, Hashable {
        case group(BoardGroup)
        case auto(BoardAutoSection)
    }

    public var kind: Kind
    public var tiles: [BoardTile]

    public var id: String {
        switch kind {
        case .group(let group): "group:\(group.id)"
        case .auto(let section): "auto:\(section.id)"
        }
    }

    public var group: BoardGroup? {
        if case .group(let group) = kind { return group }
        return nil
    }

    /// The screen section's own id (`BoardAutoSection.id`); nil for a group.
    public var autoID: String? {
        if case .auto(let section) = kind { return section.id }
        return nil
    }

    /// Every change request id in the section, card by card.
    public var ids: [String] { tiles.flatMap(\.members) }
}

/// Lays out one screen's board (D74): stacks become one card, the owner's groups come first in their order, and
/// every other card goes to the screen's own section, in the owner's order where they dragged one.
public nonisolated enum BoardArrangement {
    /// `sections` are the screen's own sections in display order, each listing its change requests in the screen's
    /// order; `snapshots` are the same change requests (for stacking).
    public static func arrange(sections: [BoardAutoSection], snapshots: [ChangeRequestSnapshot], layout: BoardLayout) -> [BoardSection] {
        let visible = sections.flatMap(\.ids)
        let visibleSet = Set(visible)
        let stacks = StackDetector.detect(snapshots.filter { visibleSet.contains($0.id) })

        // The cards: one per stack, one per other change request.
        var tileOf: [String: String] = [:]
        var tiles: [String: BoardTile] = [:]
        for stack in stacks {
            let tile = BoardTile(id: stack.rootID, members: stack.ids, stack: stack)
            tiles[tile.id] = tile
            for id in stack.ids { tileOf[id] = tile.id }
        }
        for id in visible where tileOf[id] == nil {
            tiles[id] = BoardTile(id: id, members: [id], stack: nil)
            tileOf[id] = id
        }

        // The owner's groups take their cards first, at the place of the card's first change request in the group.
        var placed = Set<String>()
        var result: [BoardSection] = []
        for group in layout.groups {
            var groupTiles: [BoardTile] = []
            for member in group.members {
                guard let tileID = tileOf[member], !placed.contains(tileID), let tile = tiles[tileID] else { continue }
                placed.insert(tileID)
                groupTiles.append(tile)
            }
            result.append(BoardSection(kind: .group(group), tiles: groupTiles))
        }

        // Then each other card goes to the first of the screen's sections that lists one of its change requests
        // (the most urgent lane for a stack whose change requests are in different lanes).
        let rank = Dictionary(layout.ranking.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
        for section in sections {
            var sectionTiles: [BoardTile] = []
            for id in section.ids {
                guard let tileID = tileOf[id], !placed.contains(tileID), let tile = tiles[tileID] else { continue }
                placed.insert(tileID)
                sectionTiles.append(tile)
            }
            let ordered = applyRanking(sectionTiles) { tile in tile.members.compactMap { rank[$0] }.min() }
            if !ordered.isEmpty || section.showsWhenEmpty {
                result.append(BoardSection(kind: .auto(section), tiles: ordered))
            }
        }
        return result
    }

    /// The cards the owner ranked take the places ranked cards have in the default order, sorted by their rank;
    /// the others keep their places. So a new change request shows up where the screen would put it (a new review
    /// request at the top) without undoing the owner's order.
    static func applyRanking<T>(_ items: [T], rank: (T) -> Int?) -> [T] {
        let ranks = items.map(rank)
        let slots = ranks.indices.filter { ranks[$0] != nil }
        guard !slots.isEmpty else { return items }
        let ranked = slots.sorted { (ranks[$0] ?? 0, $0) < (ranks[$1] ?? 0, $1) }.map { items[$0] }
        var result = items
        for (slot, item) in zip(slots, ranked) { result[slot] = item }
        return result
    }
}
