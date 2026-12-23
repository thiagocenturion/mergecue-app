import SwiftUI

/// The board across the screen, and the opened pull request as a panel sliding in from the right (D74), with the
/// "Review with AI" panel beyond it (D72). The panels slide over the board, which keeps its width and columns
/// (D87), so opening and closing a pull request costs the panel alone.
struct BoardScreen<Board: View, Detail: View, Inspector: View>: View {
    let model: AppModel
    /// Saves the dragged panel width per screen.
    var key: String
    var showsDetail: Bool
    var showsInspector: Bool
    var board: Board
    var detail: Detail
    var inspector: Inspector
    @State private var dragWidth: CGFloat?
    @Environment(\.textScale) private var textScale

    /// One column of cards and its margins.
    static var minBoardWidth: CGFloat { 360 }
    static var defaultDetailWidth: CGFloat { 540 }
    static var minDetailWidth: CGFloat { TwoColumnScreen<EmptyView, EmptyView, EmptyView>.minDetailWidth + 40 }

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

    /// How wide the detail panel may be dragged in a screen `width` wide: the board keeps one column of cards.
    static func detailRange(width: CGFloat, inspector: CGFloat, textScale: CGFloat = 1) -> ClosedRange<CGFloat> {
        let minDetail = SplitMetrics.minimum(minDetailWidth, textScale: textScale)
        return minDetail...max(minDetail, width - inspector - SplitDivider.thickness - minBoardWidth)
    }

    var body: some View {
        GeometryReader { proxy in
            let total = proxy.size.width
            let inspectorWidth = showsInspector ? TwoColumnScreen<EmptyView, EmptyView, EmptyView>.inspectorWidth(for: total) : 0
            let range = Self.detailRange(width: total, inspector: inspectorWidth, textScale: textScale)
            let width = min(max(dragWidth ?? model.splitWidth(key) ?? Self.defaultDetailWidth, range.lowerBound), range.upperBound)
            // The panels slide in over the board (D87): the board keeps its width, so opening or closing a pull
            // request builds the panel and nothing else. (The board used to reflow into fewer columns, rebuilding
            // every card on screen each time.)
            let covered = (showsDetail ? width + 12 : 0) + inspectorWidth
            ZStack(alignment: .trailing) {
                board
                    .padding(.top, MainWindowMetrics.contentTopInset - 8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    // Headers make room for the panels so their filters and menus stay reachable (cheap: only they
                    // lay out again); cards keep their places under the panels.
                    .environment(\.boardPanelInset, covered)
                    .clipShape(BoardViewport(covered: covered - (showsDetail ? SplitDivider.thickness / 2 : 0)))
                HStack(spacing: 0) {
                    if showsDetail {
                        HStack(spacing: 0) {
                            SplitDivider(
                                width: Binding(get: { width }, set: { dragWidth = $0 }), range: range, controlsLeadingPane: false,
                                onReset: { model.setSplitWidth(key, nil) },
                                onCommit: {
                                    if let dragWidth { model.setSplitWidth(key, dragWidth) }
                                    dragWidth = nil
                                }
                            )
                            detail
                                .padding(.top, MainWindowMetrics.contentTopInset - 8)
                                .frame(width: width, alignment: .leading)
                        }
                        .frame(maxHeight: .infinity)
                        .contentShape(Rectangle())
                        .transition(.move(edge: .trailing))
                    }
                    if showsInspector {
                        inspector
                            .padding(.top, MainWindowMetrics.contentTopInset - 8)
                            .frame(width: inspectorWidth)
                            .frame(maxHeight: .infinity)
                            .contentShape(Rectangle())
                            .transition(.move(edge: .trailing))
                    }
                }
            }
            .animation(Motion.smooth, value: showsDetail)
            .animation(Motion.smooth, value: showsInspector)
        }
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
}

/// Trailing room for the panels over the board (D87), for a header whose trailing controls would sit under them.
/// It reads the inset itself, so a panel opening re-runs this modifier only.
struct BoardPanelInsetPadding: ViewModifier {
    var isActive = true
    /// Trailing room the view already has inside the board (a group's tray padding), taken off the inset.
    var alreadyInset: CGFloat = 0
    @Environment(\.boardPanelInset) private var inset

    func body(content: Content) -> some View {
        content.padding(.trailing, isActive && inset > 0 ? max(0, inset - alreadyInset) : 0)
    }
}
