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
    static func detailRange(width: CGFloat, inspector: CGFloat) -> ClosedRange<CGFloat> {
        minDetailWidth...max(minDetailWidth, width - inspector - minBoardWidth)
    }

    var body: some View {
        GeometryReader { proxy in
            let total = proxy.size.width
            let inspectorWidth = showsInspector ? TwoColumnScreen<EmptyView, EmptyView, EmptyView>.inspectorWidth(for: total) : 0
            let range = Self.detailRange(width: total, inspector: inspectorWidth)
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
                                .frame(width: width)
                        }
                        .frame(maxHeight: .infinity)
                        .background { PanelBackdrop() }
                        .transition(.move(edge: .trailing))
                    }
                    if showsInspector {
                        inspector
                            .padding(.top, MainWindowMetrics.contentTopInset - 8)
                            .frame(width: inspectorWidth)
                            .frame(maxHeight: .infinity)
                            .background { PanelBackdrop() }
                            .transition(.move(edge: .trailing))
                    }
                }
            }
            .animation(Motion.smooth, value: showsDetail)
            .animation(Motion.smooth, value: showsInspector)
        }
    }
}

/// What a panel sliding over the board stands on (D87): the window's glass, or its background where glass is off,
/// with a soft shadow on the board beside it.
private struct PanelBackdrop: View {
    @Environment(\.glassEffectsEnabled) private var glassEnabled

    var body: some View {
        Group {
            if glassEnabled {
                Rectangle().fill(.regularMaterial)
            } else {
                Rectangle().fill(Theme.windowBackground)
            }
        }
        .shadow(color: .black.opacity(0.18), radius: 18, x: -4)
        .ignoresSafeArea()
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
