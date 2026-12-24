import AppKit
import SwiftUI

// The panels slide over the board's trailing side (D87). Cards in a grid keep their columns, so the board scrolls
// sideways to the ones underneath, and only as far as they go (D147). A list needs no scrolling: its rows get narrower.

/// How far the board's content reaches, and how much sideways scrolling brings all of it out from under the panels.
nonisolated enum BoardReach {
    /// Margins left and right of the blocks, and the room between blocks side by side.
    static let margin: CGFloat = 22
    static let blockSpacing: CGFloat = 18
    /// Blocks sit side by side only while each keeps a column of cards.
    static let minBlockWidth: CGFloat = 340
    static let minColumnWidth: CGFloat = 310
    static let columnSpacing: CGFloat = 14
    /// A group's tray around its cards.
    static let trayPadding: CGFloat = 16

    /// A block as laid out: its cards (none while collapsed), and whether they show as a list.
    struct Block: Equatable {
        var cards: Int
        var isList = false
        var isGroup = false
    }

    static func isSideBySide(_ count: Int, width: CGFloat) -> Bool {
        count > 1 && width / CGFloat(count) >= minBlockWidth
    }

    /// Where the content that can't get narrower ends, in a board `width` wide: the last column with a card in it, or
    /// the last of the blocks side by side. Empty columns, lists and headers don't count: they make room themselves.
    static func trailingEdge(rows: [[Block]], width: CGFloat) -> CGFloat {
        var edge: CGFloat = 0
        for row in rows {
            if isSideBySide(row.count, width: width) {
                edge = max(edge, width - margin)
                continue
            }
            for block in row where !block.isList && block.cards > 0 {
                let tray = block.isGroup ? trayPadding : 0
                let inner = width - 2 * margin - 2 * tray
                let count = BoardMasonryLayout.columns(for: inner, minColumnWidth: minColumnWidth, spacing: columnSpacing)
                // The first cards take a column each.
                let used = CGFloat(min(count, block.cards))
                let column = (inner - columnSpacing * CGFloat(count - 1)) / CGFloat(count)
                edge = max(edge, margin + 2 * tray + used * column + (used - 1) * columnSpacing)
            }
        }
        return edge
    }

    /// How far a board `width` wide scrolls sideways with `covered` points of it under the panels; 0 when no card is.
    static func scrollRoom(rows: [[Block]], width: CGFloat, covered: CGFloat) -> CGFloat {
        let edge = trailingEdge(rows: rows, width: width)
        guard covered > 0, edge > width - covered else { return 0 }
        return edge + margin - (width - covered)
    }
}

/// The board's content as wide as the board, with room after it to scroll the covered cards out from under the panels.
/// It reads the inset itself, so a panel opening re-runs this modifier and no card.
struct BoardSidewaysRoom: ViewModifier {
    let model: AppModel
    let key: BoardKey
    let content: BoardContent
    var isActive: Bool
    var width: CGFloat
    @Environment(\.boardPanelInset) private var covered
    @Environment(\.boardWidth) private var boardWidth
    @Environment(\.boardScrollBarWidth) private var scrollBar

    func body(content view: Content) -> some View {
        if isActive {
            view
                // A given width, not `containerRelativeFrame`: that lays the whole board out twice when it appears.
                .frame(width: max(0, boardWidth - scrollBar), alignment: .topLeading)
                .padding(.trailing, covered > 0 ? BoardReach.scrollRoom(rows: rows, width: width, covered: covered - scrollBar) : 0)
        } else {
            view
        }
    }

    private var rows: [[BoardReach.Block]] {
        guard content.hasCards else { return [] }
        return content.rows.map { row in
            row.compactMap(content.section(id:)).map { section in
                BoardReach.Block(cards: model.isBoardSectionCollapsed(section, in: key) ? 0 : section.tiles.count,
                                 isList: model.isBoardBlockList(section.id, in: key), isGroup: section.group != nil)
            }
        }
    }
}

/// Sideways scrolling for the board's scroll view: no bounce while everything is in view, and scroll bars that end at
/// the split line instead of under the panels.
struct BoardSidewaysScroll: ViewModifier {
    var isActive: Bool
    @Environment(\.boardPanelInset) private var covered
    @State private var overflows = false
    @State private var barsStayVisible = NSScroller.preferredScrollerStyle == .legacy

    /// What an always visible scroll bar takes from the board's width (macOS shows them with a mouse connected); 0 when
    /// they float over the content. SwiftUI's own measurements leave it out for a view that scrolls both ways, and the
    /// board could be pushed sideways by just that much.
    private var scrollBar: CGFloat {
        overflows && barsStayVisible ? NSScroller.scrollerWidth(for: .regular, scrollerStyle: .legacy) : 0
    }

    func body(content: Content) -> some View {
        if isActive {
            content
                .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
                .defaultScrollAnchor(.topLeading, for: .alignment)
                .contentMargins(.trailing, covered, for: .scrollIndicators)
                .environment(\.boardScrollBarWidth, scrollBar)
                .onScrollGeometryChange(for: Bool.self) { $0.contentSize.height > $0.containerSize.height } action: { overflows = $1 }
                .onReceive(NotificationCenter.default.publisher(for: NSScroller.preferredScrollerStyleDidChangeNotification)) { _ in
                    barsStayVisible = NSScroller.preferredScrollerStyle == .legacy
                }
        } else {
            content
        }
    }
}

extension View {
    /// Keeps a header, a notice or a list in place while the cards scroll sideways, so what you scroll to is never
    /// without its title. `leading` is where the view rests in the board. Only its drawing moves, not the layout.
    func boardStaysPut(_ isActive: Bool = true, at leading: CGFloat = BoardReach.margin) -> some View {
        visualEffect { content, proxy in
            content.offset(x: isActive ? max(0, leading - proxy.frame(in: .scrollView(axis: .horizontal)).minX) : 0)
        }
    }
}
