import Foundation

/// A board block's cards split into columns (D86). Each column is a lazy stack, so only the cards on screen are built,
/// measured and laid out: a block with 100 cards costs what one screenful costs, on opening, scrolling, selecting
/// and every update. (The masonry layout before it measured and placed every card on every pass.)
///
/// Cards go in board order to the shortest column, by their remembered height (else an estimate), as the masonry
/// did. A placement is kept while the block's cards and column count stay the same, so a card measured later never
/// moves another card to another column while the owner scrolls.
public nonisolated enum BoardColumns {
    /// Columns for `ids` in order: each to the shortest column (the leftmost on a tie). O(n × columns).
    public static func assign(_ ids: [String], columns count: Int, spacing: Double, height: (String) -> Double) -> [[String]] {
        let count = max(1, count)
        var columns = Array(repeating: [String](), count: count)
        var heights = Array(repeating: 0.0, count: count)
        for id in ids {
            var shortest = 0
            for index in 1..<count where heights[index] < heights[shortest] { shortest = index }
            columns[shortest].append(id)
            heights[shortest] += height(id) + spacing
        }
        return columns
    }

    /// A typical card's height before it was measured: a stack grows with its rows.
    public static func estimatedHeight(_ tile: BoardTile) -> Double {
        tile.stack.map { Double(110 + 150 * $0.nodes.count) } ?? 260
    }
}

/// The placement kept for one block (`BoardColumns`).
struct BoardColumnPlacement {
    var ids: [String]
    var count: Int
    var columns: [[String]]
}
