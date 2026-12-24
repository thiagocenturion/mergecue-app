import SwiftUI

/// Cards in as many columns as fit, each card going to the shortest column (D74), so a tall stack doesn't leave a
/// hole beside it. Cards are placed in order, so the owner's order reads left to right, top to bottom. Positions
/// animate when the order, the cards or the width change inside an animation (a drag, the detail panel opening).
///
/// Every card is measured once per layout pass: the placement for a width is kept in the layout's cache, so
/// `placeSubviews` and the repeated `sizeThatFits` calls of the surrounding stacks and scroll view reuse it. SwiftUI
/// empties the cache (`updateCache`) whenever the cards or anything inside them change.
struct BoardMasonryLayout: Layout {
    var minColumnWidth: CGFloat = 310
    var spacing: CGFloat = 14

    /// Placements by proposed width, valid until the next `updateCache`.
    struct Cache {
        var placements: [CGFloat: Placement] = [:]
    }

    struct Placement: Equatable {
        var frames: [CGRect]
        var height: CGFloat
    }

    /// Columns for `width`: as many `minColumnWidth` columns as fit, at least one.
    nonisolated static func columns(for width: CGFloat, minColumnWidth: CGFloat, spacing: CGFloat) -> Int {
        guard width.isFinite, width > 0 else { return 1 }
        return max(1, Int((width + spacing) / (minColumnWidth + spacing)))
    }

    /// Where cards of the given heights go in `width`: each to the shortest column (the leftmost on a tie), in order.
    nonisolated static func placement(heights: [CGFloat], columnWidth: CGFloat, columns count: Int, spacing: CGFloat) -> Placement {
        var columns = Array(repeating: CGFloat(0), count: max(1, count))
        var frames: [CGRect] = []
        frames.reserveCapacity(heights.count)
        for height in heights {
            var column = 0
            for index in columns.indices.dropFirst() where columns[index] < columns[column] { column = index }
            frames.append(CGRect(x: CGFloat(column) * (columnWidth + spacing), y: columns[column], width: columnWidth, height: height))
            columns[column] += height + spacing
        }
        let tallest = columns.max() ?? 0
        return Placement(frames: frames, height: heights.isEmpty ? 0 : max(0, tallest - spacing))
    }

    func makeCache(subviews: Subviews) -> Cache { Cache() }

    func updateCache(_ cache: inout Cache, subviews: Subviews) {
        cache.placements.removeAll(keepingCapacity: true)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGSize {
        // Ideal-size passes propose no width or an infinite one: lay out one column's worth then.
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? minColumnWidth
        return CGSize(width: width, height: placement(width: width, subviews: subviews, cache: &cache).height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) {
        let placed = placement(width: bounds.width, subviews: subviews, cache: &cache)
        for (subview, frame) in zip(subviews, placed.frames) {
            subview.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), anchor: .topLeading,
                          proposal: ProposedViewSize(width: frame.width, height: frame.height))
        }
    }

    private func placement(width: CGFloat, subviews: Subviews, cache: inout Cache) -> Placement {
        let width = width.isFinite ? max(0, width) : minColumnWidth
        if let cached = cache.placements[width], cached.frames.count == subviews.count { return cached }
        let count = Self.columns(for: width, minColumnWidth: minColumnWidth, spacing: spacing)
        let columnWidth = max(0, (width - spacing * CGFloat(count - 1)) / CGFloat(count))
        let proposal = ProposedViewSize(width: columnWidth, height: nil)
        let heights = subviews.map { $0.sizeThatFits(proposal).height }
        let placed = Self.placement(heights: heights, columnWidth: columnWidth, columns: count, spacing: spacing)
        // A few widths at most per pass (the proposal, ideal-size probes); never let it grow unbounded.
        if cache.placements.count > 8 { cache.placements.removeAll(keepingCapacity: true) }
        cache.placements[width] = placed
        return placed
    }
}

/// The card or block being dragged on a board. Shared by the board's cards, sections and drop zones so a card can
/// make room live while another moves over it, and a block can show where it would land (D74).
@MainActor
@Observable
final class BoardDragSession {
    /// The card being dragged (`BoardTile.id`).
    var tileID: String?
    /// The block (a group or one of the screen's sections, `BoardSection.id`) being dragged by its header.
    var blockID: String?
    /// The section under a dragged card, highlighted as the drop target.
    var targetSectionID: String?
    /// Where a dragged block would land: next to this block, on this edge.
    var blockTarget: BlockTarget?

    struct BlockTarget: Equatable {
        var block: String
        var edge: BoardEdge
    }

    var isActive: Bool { tileID != nil || blockID != nil }

    func end() {
        tileID = nil
        blockID = nil
        targetSectionID = nil
        blockTarget = nil
    }
}
