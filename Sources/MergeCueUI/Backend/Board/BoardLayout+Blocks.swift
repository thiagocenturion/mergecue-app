import Foundation

/// A block of the board (D74): one of the owner's groups or one of the screen's own sections, named like
/// `BoardSection.id` ("group:<id>", "auto:<id>").
public nonisolated enum BoardBlock {
    public static func group(_ id: String) -> String { "group:\(id)" }
    public static func auto(_ id: String) -> String { "auto:\(id)" }
    public static func isGroup(_ block: String) -> Bool { block.hasPrefix("group:") }
}

/// Where a dragged block lands next to another: in its own row above or below it, or beside it in its row.
public nonisolated enum BoardEdge: String, Sendable, Hashable, CaseIterable {
    case above, below, leading, trailing

    /// The edge of a `size` block that `point` is nearest to: the outer fifth of the width on each side means beside
    /// (when columns are allowed), otherwise the upper or lower half.
    public static func at(_ point: CGPoint, in size: CGSize, allowsColumns: Bool) -> BoardEdge {
        if allowsColumns, size.width > 0 {
            let band = min(140, size.width * 0.2)
            if point.x < band { return .leading }
            if point.x > size.width - band { return .trailing }
        }
        return point.y < size.height / 2 ? .above : .below
    }
}

/// A block's move from its menu (for the keyboard and VoiceOver, which can't drag).
public nonisolated enum BoardShift: Sendable, Hashable {
    case up, down, left, right
}

extension BoardLayout {
    /// The rows of blocks as shown, for `blocks` (every block shown now, in the default order: groups, then the
    /// screen's own sections). Saved rows keep their order; blocks not shown now are skipped. A block not saved yet
    /// gets its own row: a group before the first row with one of the screen's sections (where new groups always
    /// went), one of the screen's sections at the end.
    public func resolvedRows(blocks: [String]) -> [[String]] {
        let shown = Set(blocks)
        var result = rows.map { $0.filter { shown.contains($0) } }.filter { !$0.isEmpty }
        var placed = Set(result.joined())
        var groupInsertion = result.firstIndex { $0.contains { !BoardBlock.isGroup($0) } } ?? result.endIndex
        for block in blocks where !placed.contains(block) {
            placed.insert(block)
            if BoardBlock.isGroup(block) {
                result.insert([block], at: groupInsertion)
                groupInsertion += 1
            } else {
                result.append([block])
            }
        }
        return result
    }

    /// Moves `block` next to `target` on `edge`. `shown` are the rows as displayed (`resolvedRows`); saved blocks
    /// that aren't shown now (a lane with nothing in it, a filtered-out section) keep their place after the block
    /// they followed.
    public mutating func moveBlock(_ block: String, to target: String, edge: BoardEdge, shown: [[String]]) {
        guard block != target else { return }
        var result = shown.map { $0.filter { $0 != block } }.filter { !$0.isEmpty }
        guard let row = result.firstIndex(where: { $0.contains(target) }), let column = result[row].firstIndex(of: target) else { return }
        switch edge {
        case .above: result.insert([block], at: row)
        case .below: result.insert([block], at: row + 1)
        case .leading: result[row].insert(block, at: column)
        case .trailing: result[row].insert(block, at: column + 1)
        }
        rows = Self.keepingHidden(rows, in: result)
    }

    /// Moves `block` one step: up or down to its own row past the neighbouring row, left or right within its row.
    public mutating func shiftBlock(_ block: String, _ shift: BoardShift, shown: [[String]]) {
        guard let row = shown.firstIndex(where: { $0.contains(block) }), let column = shown[row].firstIndex(of: block) else { return }
        var result = shown
        switch shift {
        case .left, .right:
            let to = column + (shift == .left ? -1 : 1)
            guard result[row].indices.contains(to) else { return }
            result[row].swapAt(column, to)
        case .up, .down:
            guard canShift(block, shift, shown: shown) else { return }
            let shared = result[row].count > 1
            result[row].remove(at: column)
            if shared {
                // Out of its row, to a row of its own just above or below it.
                result.insert([block], at: shift == .up ? row : row + 1)
            } else {
                // Past the neighbouring row.
                result.remove(at: row)
                result.insert([block], at: shift == .up ? row - 1 : row + 1)
            }
        }
        rows = Self.keepingHidden(rows, in: result)
    }

    /// Whether `block` can move that way.
    public func canShift(_ block: String, _ shift: BoardShift, shown: [[String]]) -> Bool {
        guard let row = shown.firstIndex(where: { $0.contains(block) }), let column = shown[row].firstIndex(of: block) else { return false }
        switch shift {
        case .left: return column > 0
        case .right: return column < shown[row].count - 1
        case .up: return row > 0 || shown[row].count > 1
        case .down: return row < shown.count - 1 || shown[row].count > 1
        }
    }

    public func isList(_ block: String) -> Bool { listBlocks.contains(block) }

    public mutating func setList(_ block: String, _ list: Bool) {
        if list { listBlocks.insert(block) } else { listBlocks.remove(block) }
    }

    /// `result` plus the blocks of `saved` that it lacks, each in its own row after the block it followed.
    private static func keepingHidden(_ saved: [[String]], in result: [[String]]) -> [[String]] {
        var rows = result
        let flat = saved.flatMap { $0 }
        for (index, block) in flat.enumerated() where !rows.joined().contains(block) {
            let previous = flat[..<index].last { candidate in rows.contains { $0.contains(candidate) } }
            let at = previous.flatMap { candidate in rows.firstIndex { $0.contains(candidate) } }.map { $0 + 1 } ?? 0
            rows.insert([block], at: at)
        }
        return rows
    }
}
