import SwiftUI

/// The board across the screen, and the opened pull request as a panel sliding in from the right (D74), with the
/// "Review with AI" panel beyond it (D72), and a line to drag between neighbours (`SplitLayout`, D149). The panels
/// slide over the board, which keeps its width and columns (D87), so opening and closing a pull request costs the
/// panel alone.
struct BoardScreen<Board: View, Detail: View, Inspector: View>: View {
    let model: AppModel
    /// Saves the dragged panel widths per screen.
    var key: String
    var showsDetail: Bool
    var showsInspector: Bool
    var board: Board
    var detail: Detail
    var inspector: Inspector
    @State private var drag: SplitDrag?
    @Environment(\.textScale) private var textScale

    init(model: AppModel, key: String, showsDetail: Bool, showsInspector: Bool,
         @ViewBuilder board: () -> Board, @ViewBuilder detail: () -> Detail, @ViewBuilder inspector: () -> Inspector) {
        self.model = model
        self.key = key
        self.showsDetail = showsDetail
        self.showsInspector = showsInspector
        self.board = board()
        self.detail = detail()
        self.inspector = inspector()
    }

    var body: some View {
        GeometryReader { proxy in
            let total = proxy.size.width
            let columns = SplitColumn.board(key: key, detail: showsDetail, inspector: showsInspector, total: total, textScale: textScale)
            let layout = SplitLayout(total: total, columns: columns, saved: model.splitWidths, drag: drag)
            let inspectorIndex = columns.count - 1
            // The panels slide in over the board (D87): the board keeps its width, so opening or closing a pull
            // request builds the panel and nothing else. (The board used to reflow into fewer columns, rebuilding
            // every card on screen each time.) It stays there too when the panels take the whole screen because the
            // three don't fit side by side; closing one brings it back as it was.
            let isCovered = !layout.shows(0)
            let covered = total - layout.widths[0]
            ZStack(alignment: .trailing) {
                board
                    .padding(.top, MainWindowMetrics.contentTopInset - 8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    // Headers make room for the panels so their filters and menus stay reachable (cheap: only they
                    // lay out again); cards keep their places under the panels.
                    .environment(\.boardPanelInset, min(covered, max(0, total - columns[0].minimum)))
                    .environment(\.boardWidth, total)
                    .clipShape(BoardViewport(covered: covered - (layout.showsLine(before: 1) ? SplitLayout.line / 2 : 0)))
                    .allowsHitTesting(!isCovered)
                    .accessibilityHidden(isCovered)
                HStack(spacing: 0) {
                    if showsDetail, layout.shows(1) {
                        HStack(spacing: 0) {
                            if layout.showsLine(before: 1) { SplitLine(model: model, layout: layout, total: total, line: 1, drag: $drag) }
                            VStack(alignment: .leading, spacing: 4) {
                                // The board's chevron is covered with it: the detail carries it (D135).
                                if isCovered { ScreenBackButton(model: model).padding(.leading, 16) }
                                detail.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                            }
                            .padding(.top, MainWindowMetrics.contentTopInset - 8)
                            .frame(width: layout.widths[1], alignment: .leading)
                        }
                        .frame(maxHeight: .infinity)
                        .contentShape(Rectangle())
                        .transition(.move(edge: .trailing))
                    }
                    if showsInspector {
                        HStack(spacing: 0) {
                            if layout.showsLine(before: inspectorIndex) {
                                SplitLine(model: model, layout: layout, total: total, line: inspectorIndex, drag: $drag)
                            }
                            inspector
                                .padding(.top, MainWindowMetrics.contentTopInset - 8)
                                .frame(width: layout.widths[inspectorIndex], alignment: .leading)
                        }
                        .frame(maxHeight: .infinity)
                        .contentShape(Rectangle())
                        .transition(.move(edge: .trailing))
                    }
                }
            }
            .animation(Motion.smooth, value: showsDetail)
            .animation(Motion.smooth, value: showsInspector)
            .animation(Motion.smooth, value: layout.firstShown)
        }
    }
}

nonisolated extension SplitColumn {
    /// The board, and the panels open over it. The board's column is the part of it left in view.
    static func board(key: String, detail: Bool, inspector: Bool, total: CGFloat, textScale: CGFloat) -> [SplitColumn] {
        let board = SplitMetrics.minimum(SplitMetrics.board, textScale: textScale)
        var columns = [SplitColumn(minimum: board, standard: board, isFlexible: true)]
        if detail { columns.append(SplitColumn(key: key, minimum: SplitMetrics.minimum(SplitMetrics.detail, textScale: textScale), standard: 540)) }
        if inspector { columns.append(SplitMetrics.reviewPanelColumn(key: "\(key).reviewPanel", total: total, textScale: textScale)) }
        return columns
    }
}

/// The part of the board left of the panels. The panels have no background of their own, so the window's one glow runs
/// behind the whole screen as in the Inbox (owner request); the board ends at the split line, moving with their slide.
private nonisolated struct BoardViewport: Shape {
    var covered: CGFloat
    var animatableData: CGFloat {
        get { covered }
        set { covered = newValue }
    }

    func path(in rect: CGRect) -> Path {
        // Open at the other sides: the cards scroll up under the title bar, and their shadows reach outside.
        let room: CGFloat = 200
        return Path(CGRect(x: rect.minX - room, y: rect.minY - room,
                           width: max(0, rect.width - covered) + room, height: rect.height + 2 * room))
    }
}

extension EnvironmentValues {
    /// How much of the board's trailing edge the panels cover (D87).
    @Entry var boardPanelInset: CGFloat = 0
    /// The board's own width, panels or not.
    @Entry var boardWidth: CGFloat = 0
    /// What an always visible vertical scroll bar takes from it.
    @Entry var boardScrollBarWidth: CGFloat = 0
}

/// Trailing room for the panels over the board (D87), for a header whose trailing controls would sit under them.
/// It reads the inset itself, so a panel opening re-runs this modifier only.
struct BoardPanelInsetPadding: ViewModifier {
    var isActive = true
    @Environment(\.boardPanelInset) private var inset

    func body(content: Content) -> some View {
        content.padding(.trailing, isActive ? max(0, inset) : 0)
    }
}
