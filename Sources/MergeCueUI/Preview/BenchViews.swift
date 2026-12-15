import MergeCueCore
import SwiftUI

/// Views for `mergecue-snapshots --bench-card` (D63): a column of real Inbox cards as the grouped list shows them,
/// so the cost of building one card can be timed on its own. Preview data only.
@MainActor
public enum BenchViews {
    /// The cards of the given attention items in a plain stack, laid out like the Inbox column.
    public static func inboxCards(model: AppModel, ids: [AttentionItem.ID], width: CGFloat = 640) -> some View {
        let items = ids.compactMap { id in model.state.attention.first { $0.id == id } }
        return VStack(alignment: .leading, spacing: 10) {
            ForEach(items) { item in
                InboxItemCard(model: model, item: item, isSelected: false, inGroup: true)
            }
        }
        .padding(16)
        .frame(width: width, alignment: .topLeading)
        .environment(\.avatarImages, model.avatarImages)
        // MC_BENCH_GLASS=off measures the cards without Liquid Glass (what glass costs).
        .environment(\.glassEffectsEnabled, ProcessInfo.processInfo.environment["MC_BENCH_GLASS"] != "off")
    }

    /// The ids of the Inbox's cards in list order (default filter).
    public static func inboxCardIDs(model: AppModel) -> [AttentionItem.ID] {
        model.inboxQueryResult.groups.flatMap(\.items).map(\.id)
    }

    /// Board cards of the Reviews board (D85, D86), one column, as the board builds them (stacks as stack cards).
    public static func reviewCards(model: AppModel, tileIDs: [String], width: CGFloat = 330) -> some View {
        let board = model.reviewBoard
        let tiles = tileIDs.compactMap { board.tile($0) }
        return VStack(alignment: .leading, spacing: 14) {
            ForEach(tiles) { tile in
                BoardTileView(model: model, key: .reviews, tile: tile, section: board.section(ofTile: tile.id) ?? board.sections[0],
                              content: board, session: BoardDragSession(), isList: false, groupColor: nil,
                              renamingGroupID: .constant(nil), boardFocused: FocusState<Bool>().projectedValue)
            }
        }
        .padding(16)
        .frame(width: width, alignment: .topLeading)
        .environment(\.avatarImages, model.avatarImages)
        .environment(\.glassEffectsEnabled, ProcessInfo.processInfo.environment["MC_BENCH_GLASS"] != "off")
    }

    /// The Reviews board's card ids in board order.
    public static func reviewTileIDs(model: AppModel) -> [String] {
        model.reviewBoard.sections.flatMap(\.tiles).map(\.id)
    }
}
