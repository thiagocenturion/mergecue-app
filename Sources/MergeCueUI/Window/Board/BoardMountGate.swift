import SwiftUI

/// Builds a board's cards only where they can be seen (D79). Building and measuring a card is what a board frame
/// costs (a tree of text, chips and a glass surface), and the board's masonry is not lazy, so 60 new cards at once
/// (opening the screen, clearing a filter) stalled a frame for about a quarter of a second.
///
/// When a few cards arrive they are built at once. When many arrive, the first batch in board order (the top of the
/// board) is built now and the others stand as placeholders of their expected height until they scroll into view.
/// A card stays built once it has been; cards already on screen never flicker.
///
/// D85: a placeholder that scrolls into view builds itself and the next `batch` placeholders in board order, in one
/// update and without animation, so a scroll through 100 cards rebuilds the board about ten times instead of once per
/// card, and a built card takes its place without sliding the cards around it. The gate lives on the model, per
/// screen, so a board that folds away (the panel in a narrow window) and comes back keeps its built cards.
@MainActor
@Observable
final class BoardMountGate {
    /// New cards built at once: about a screenful of the board, and how far ahead of the viewport cards are built.
    static let batch = 12

    /// Bumped when placeholders scrolled into view were built, so the board updates.
    private(set) var revision = 0
    @ObservationIgnored private var built: Set<String> = []
    /// The board's cards in order, as last passed to `built(_:)` (for building ahead).
    @ObservationIgnored private var order: [String] = []
    /// Cards waiting to scroll into view.
    @ObservationIgnored private var deferred: Set<String> = []
    /// Measured heights, so a placeholder stands where its card will.
    @ObservationIgnored private var heights: [String: CGFloat] = [:]
    @ObservationIgnored private var updateScheduled = false
    /// Off for snapshots and tests: everything is built at once.
    @ObservationIgnored var isEnabled = true

    /// The cards to build now, for the board's cards in order. Called from the board's body: it only changes
    /// unobserved bookkeeping there.
    func built(_ ordered: [String]) -> Set<String> {
        _ = revision
        guard isEnabled else { return Set(ordered) }
        order = ordered
        let current = Set(ordered)
        built.formIntersection(current)
        deferred.formIntersection(current)
        let arrived = ordered.filter { !built.contains($0) && !deferred.contains($0) }
        if arrived.count <= Self.batch {
            built.formUnion(arrived)
        } else {
            built.formUnion(arrived.prefix(Self.batch))
            deferred.formUnion(arrived.dropFirst(Self.batch))
        }
        return built
    }

    /// Builds a placeholder's card (it scrolled into view, or the keyboard selected it) and the next `batch`
    /// placeholders after it in board order.
    func build(_ id: String) {
        guard deferred.remove(id) != nil else { return }
        built.insert(id)
        if let start = order.firstIndex(of: id) {
            let ahead = order[order.index(after: start)...].lazy.filter { self.deferred.contains($0) }.prefix(Self.batch)
            for next in Array(ahead) {
                deferred.remove(next)
                built.insert(next)
            }
        }
        // Several placeholders come into view in the same frame: one update for all of them. No animation: a card
        // takes its placeholder's place as it is (an animated swap moved every card around it, D85).
        guard !updateScheduled else { return }
        updateScheduled = true
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.updateScheduled = false
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) { self.revision += 1 }
        }
    }

    /// Whether `id` is still a placeholder.
    func isDeferred(_ id: String) -> Bool { deferred.contains(id) }

    func remember(_ id: String, height: CGFloat) {
        guard height > 0 else { return }
        heights[id] = height
    }

    /// Where a placeholder's card will end: its last measured height, else a typical one.
    func estimatedHeight(_ tile: BoardTile) -> CGFloat {
        if let height = heights[tile.id] { return height }
        return tile.stack.map { CGFloat(110 + 150 * $0.nodes.count) } ?? 260
    }
}

extension EnvironmentValues {
    /// Off in offscreen renders (snapshots): a board is built in one go there.
    @Entry public var staggersBoardMounting = true
}
