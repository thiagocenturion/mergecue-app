import SwiftUI

/// The board across the screen, and the opened pull request as a panel sliding in from the right (D74), with the
/// "Review with AI" panel beyond it (D72). The board reflows to fewer columns while the panel is open; when the
/// window has no room for a column of cards beside the panels, the board folds away until they close.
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

    /// Whether the board fits beside the panels.
    static func showsBoard(width: CGFloat, inspector: CGFloat, detail: Bool) -> Bool {
        !detail || width - inspector - minDetailWidth >= minBoardWidth
    }

    var body: some View {
        GeometryReader { proxy in
            let total = proxy.size.width
            let inspectorWidth = showsInspector ? TwoColumnScreen<EmptyView, EmptyView, EmptyView>.inspectorWidth(for: total) : 0
            let showsBoard = Self.showsBoard(width: total, inspector: inspectorWidth, detail: showsDetail)
            let range = Self.detailRange(width: total, inspector: inspectorWidth)
            let width = min(max(dragWidth ?? model.splitWidth(key) ?? Self.defaultDetailWidth, range.lowerBound), range.upperBound)
            HStack(spacing: 0) {
                if showsBoard {
                    // The board takes its new width at once while a panel slides (D85): animating it re-laid out
                    // every card on every frame of the slide.
                    board
                        .padding(.top, MainWindowMetrics.contentTopInset - 8)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .animation(nil, value: showsDetail)
                        .animation(nil, value: showsInspector)
                        .transition(.move(edge: .leading).combined(with: .opacity))
                }
                if showsDetail {
                    HStack(spacing: 0) {
                        if showsBoard {
                            SplitDivider(
                                width: Binding(get: { width }, set: { dragWidth = $0 }), range: range, controlsLeadingPane: false,
                                onReset: { model.setSplitWidth(key, nil) },
                                onCommit: {
                                    if let dragWidth { model.setSplitWidth(key, dragWidth) }
                                    dragWidth = nil
                                }
                            )
                        }
                        detail
                            .padding(.top, MainWindowMetrics.contentTopInset - 8)
                            .frame(maxWidth: showsBoard ? width : .infinity, maxHeight: .infinity)
                    }
                    .frame(width: showsBoard ? width + 12 : nil)
                    .frame(maxWidth: showsBoard ? nil : .infinity)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
                }
                if showsInspector {
                    inspector
                        .padding(.top, MainWindowMetrics.contentTopInset - 8)
                        .frame(width: inspectorWidth)
                        .frame(maxHeight: .infinity)
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                }
            }
            .animation(Motion.smooth, value: showsDetail)
            .animation(Motion.smooth, value: showsInspector)
            .animation(Motion.smooth, value: showsBoard)
        }
    }
}
