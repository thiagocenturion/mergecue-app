import SwiftUI

/// Cards in as many columns as fit, each card going to the shortest column (D74), so a tall stack doesn't leave a
/// hole beside it. Cards are placed in order, so the owner's order reads left to right, top to bottom. Positions
/// animate when the order, the cards or the width change inside an animation (a drag, the detail panel opening).
struct BoardMasonryLayout: Layout {
    var minColumnWidth: CGFloat = 310
    var spacing: CGFloat = 14

    /// Columns for `width`: as many `minColumnWidth` columns as fit, at least one.
    nonisolated static func columns(for width: CGFloat, minColumnWidth: CGFloat, spacing: CGFloat) -> Int {
        guard width.isFinite, width > 0 else { return 1 }
        return max(1, Int((width + spacing) / (minColumnWidth + spacing)))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? minColumnWidth
        return CGSize(width: width, height: frames(width: width, subviews: subviews).height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let placed = frames(width: bounds.width, subviews: subviews)
        for (subview, frame) in zip(subviews, placed.frames) {
            subview.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), anchor: .topLeading,
                          proposal: ProposedViewSize(width: frame.width, height: frame.height))
        }
    }

    private func frames(width: CGFloat, subviews: Subviews) -> (frames: [CGRect], height: CGFloat) {
        let count = Self.columns(for: width, minColumnWidth: minColumnWidth, spacing: spacing)
        let columnWidth = max(0, (width - spacing * CGFloat(count - 1)) / CGFloat(count))
        var heights = Array(repeating: CGFloat(0), count: count)
        var frames: [CGRect] = []
        frames.reserveCapacity(subviews.count)
        for subview in subviews {
            let height = subview.sizeThatFits(ProposedViewSize(width: columnWidth, height: nil)).height
            let column = heights.indices.min { (heights[$0], $0) < (heights[$1], $1) } ?? 0
            frames.append(CGRect(x: CGFloat(column) * (columnWidth + spacing), y: heights[column], width: columnWidth, height: height))
            heights[column] += height + spacing
        }
        let tallest = heights.max() ?? 0
        return (frames, subviews.isEmpty ? 0 : max(0, tallest - spacing))
    }
}

/// The card or group being dragged on a board. Shared by the board's cards, sections and drop zones so a card can
/// make room live while another moves over it (D74).
@MainActor
@Observable
final class BoardDragSession {
    /// The card being dragged (`BoardTile.id`).
    var tileID: String?
    /// The group being dragged by its header.
    var groupID: String?
    /// The section under the pointer, highlighted as the drop target.
    var targetSectionID: String?

    var isActive: Bool { tileID != nil || groupID != nil }

    func end() {
        tileID = nil
        groupID = nil
        targetSectionID = nil
    }
}
