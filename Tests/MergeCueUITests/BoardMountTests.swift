import Foundation
import Testing
@testable import MergeCueUI

/// Building a board's cards where they can be seen (D79), and the remembered display text.
@MainActor
struct BoardMountTests {
    private func ids(_ range: ClosedRange<Int>) -> [String] { range.map { "c\($0)" } }

    @Test func aFewNewCardsAreBuiltAtOnce() {
        let gate = BoardMountGate()
        let few = ids(1...BoardMountGate.batch)
        #expect(gate.built(few) == Set(few))
    }

    @Test func manyNewCardsBuildTheTopAndTheRestWhenSeen() async throws {
        let gate = BoardMountGate()
        let all = ids(1...40)
        #expect(gate.built(all) == Set(all.prefix(BoardMountGate.batch)))
        #expect(gate.isDeferred("c40"))
        // Another update doesn't build more: only scrolling into view (or the keyboard) does.
        #expect(gate.built(all) == Set(all.prefix(BoardMountGate.batch)))
        // A placeholder scrolled into view builds itself and the next batch below it (D85).
        gate.build("c20")
        #expect(!gate.isDeferred("c20"))
        let afterScroll = gate.built(all)
        #expect(afterScroll.isSuperset(of: Set(ids(20...(20 + BoardMountGate.batch)))))
        #expect(gate.isDeferred("c\(21 + BoardMountGate.batch)"))
        #expect(gate.isDeferred("c19"), "only cards after it in board order are built ahead")
        // Building is idempotent, and ids that aren't waiting are ignored.
        gate.build("c20")
        gate.build("unknown")
        #expect(gate.built(all).count == 2 * BoardMountGate.batch + 1)
    }

    @Test func cardsAlreadyBuiltStayWhenManyArrive() {
        let gate = BoardMountGate()
        // An author filter shows three cards; clearing it brings back forty, those three among them.
        let filtered = ["c30", "c31", "c32"]
        #expect(gate.built(filtered) == Set(filtered))
        let all = ids(1...40)
        let built = gate.built(all)
        #expect(Set(filtered).isSubset(of: built))
        #expect(built == Set(filtered).union(all.filter { !filtered.contains($0) }.prefix(BoardMountGate.batch)))
        // Cards that left are forgotten, waiting or not.
        #expect(gate.built(["c1"]) == ["c1"])
        #expect(!gate.isDeferred("c40"))
    }

    @Test func placeholdersStandAtTheCardsHeight() {
        let gate = BoardMountGate()
        let tile = BoardTile(id: "c1", members: ["c1"], stack: nil)
        let typical = gate.estimatedHeight(tile)
        #expect(typical > 0)
        gate.remember("c1", height: 312)
        #expect(gate.estimatedHeight(tile) == 312)
        gate.remember("c1", height: 0)
        #expect(gate.estimatedHeight(tile) == 312)
    }

    @Test func offscreenRendersBuildEverything() {
        let gate = BoardMountGate()
        gate.isEnabled = false
        let all = ids(1...40)
        #expect(gate.built(all) == Set(all))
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
