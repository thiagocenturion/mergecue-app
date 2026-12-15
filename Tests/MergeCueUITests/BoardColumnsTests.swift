import Foundation
import Testing
@testable import MergeCueUI

/// Board blocks in lazy columns (D86), and the remembered display text (D79).
@MainActor
struct BoardColumnsTests {
    private func ids(_ range: ClosedRange<Int>) -> [String] { range.map { "c\($0)" } }

    /// D86: cards go to the shortest column in board order; the placement is kept while the block's cards and
    /// column count stay the same, so a card measured later moves nothing.
    @Test func cardsGoToTheShortestColumnInOrder() {
        let heights: [String: Double] = ["c1": 300, "c2": 100, "c3": 100, "c4": 100, "c5": 50]
        let columns = BoardColumns.assign(["c1", "c2", "c3", "c4", "c5"], columns: 2, spacing: 10) { heights[$0] ?? 0 }
        #expect(columns == [["c1", "c5"], ["c2", "c3", "c4"]])
        #expect(BoardColumns.assign(ids(1...3), columns: 0, spacing: 10) { _ in 1 } == [ids(1...3)])
        #expect(BoardColumns.assign([], columns: 3, spacing: 10) { _ in 1 } == [[], [], []])
    }

    @Test func aBlockKeepsItsPlacementUntilItsCardsChange() async throws {
        let model = await makeModel()
        let section = try #require(model.reviewBoard.sections.first { $0.tiles.count >= 3 })
        let first = model.boardColumns(section, in: .reviews, count: 2).map { $0.map(\.id) }
        // A card measured much taller afterwards doesn't move the others.
        let tall = try #require(section.tiles.first?.id)
        model.rememberBoardCardHeight(tall, 5_000)
        #expect(model.boardColumns(section, in: .reviews, count: 2).map { $0.map(\.id) } == first)
        // Every card is placed exactly once, in each column in board order.
        #expect(Set(first.flatMap { $0 }) == Set(section.tiles.map(\.id)))
        #expect(first.flatMap { $0 }.count == section.tiles.count)
        // Another column count places them again, now with the remembered height.
        let three = model.boardColumns(section, in: .reviews, count: 3).map { $0.map(\.id) }
        #expect(three.count == 3)
        #expect(three[0].first == tall && three[0].count == 1 || section.tiles.count < 3)
    }

    /// D86: a card observes only its own selection flag; a new selection flips the old card's and the new one's.
    @Test func selectionFlagsFollowTheSelection() async throws {
        let model = await makeModel()
        let ids = model.reviewBoard.sections.flatMap(\.ids)
        try #require(ids.count >= 3)
        let (a, b, c) = (model.selectionFlag(ids[0]), model.selectionFlag(ids[1]), model.selectionFlag(ids[2]))
        #expect(!a.isSelected && !b.isSelected && !c.isSelected)
        model.selectedChangeRequestID = ids[0]
        #expect(a.isSelected && !b.isSelected)
        model.selectedChangeRequestID = ids[1]
        #expect(!a.isSelected && b.isSelected && !c.isSelected)
        // A flag made after the selection starts right.
        let late = model.selectionFlag(ids[1])
        #expect(late === b && late.isSelected)
        model.selectedChangeRequestID = nil
        #expect(!b.isSelected)
    }

    @Test func displayTextIsRememberedAndStillCleaned() {
        let secret = "Rotate key ghp_" + String(repeating: "a", count: 36)
        let first = UIFormat.untrustedDisplay(secret)
        #expect(!first.contains("ghp_aaaa"))
        #expect(UIFormat.untrustedDisplay(secret) == first)
        #expect(!UIFormat.untrustedDisplay("Fix \u{1B}[31mrefunds").contains("\u{1B}"))
        // Long texts (comment bodies, logs) are cleaned but not kept.
        let long = String(repeating: "x", count: UIFormat.maxCachedDisplayLength + 1) + " ghp_" + String(repeating: "b", count: 36)
        #expect(!UIFormat.untrustedDisplay(long).contains("ghp_bbbb"))
    }
}
