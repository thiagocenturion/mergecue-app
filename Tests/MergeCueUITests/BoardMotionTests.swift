import AppKit
import MergeCueCore
@testable import MergeCueUI
import SwiftUI
import Testing

/// The board's masonry layout (D74): placement, the per-pass cache, and that a card growing inside it moves the
/// cards below (the cache never keeps a stale size).
@Suite("Board masonry and motion (D74)", .serialized)
@MainActor
struct BoardMotionTests {
    @Test func placesEachCardInTheShortestColumnLeftmostOnATie() {
        let placed = BoardMasonryLayout.placement(heights: [100, 40, 30, 50], columnWidth: 200, columns: 2, spacing: 10)
        #expect(placed.frames.map(\.minX) == [0, 210, 210, 210])
        #expect(placed.frames.map(\.minY) == [0, 0, 50, 90])
        #expect(placed.height == 140)
    }

    @Test func emptyAndSingleColumnPlacements() {
        #expect(BoardMasonryLayout.placement(heights: [], columnWidth: 200, columns: 3, spacing: 10).height == 0)
        let single = BoardMasonryLayout.placement(heights: [20, 30], columnWidth: 300, columns: 1, spacing: 10)
        #expect(single.frames.map(\.minY) == [0, 30])
        #expect(single.height == 60)
    }

    @Test func columnCountSurvivesIdealSizeProposals() {
        #expect(BoardMasonryLayout.columns(for: .infinity, minColumnWidth: 310, spacing: 14) == 1)
        #expect(BoardMasonryLayout.columns(for: .nan, minColumnWidth: 310, spacing: 14) == 1)
        #expect(BoardMasonryLayout.columns(for: 0, minColumnWidth: 310, spacing: 14) == 1)
        #expect(BoardMasonryLayout.columns(for: 310 * 3 + 14 * 2, minColumnWidth: 310, spacing: 14) == 3)
    }

    @Test func idealSizePassesDoNotTrap() {
        let host = NSHostingView(rootView: BoardMasonryLayout {
            Color.red.frame(height: 40)
            Color.blue.frame(height: 20)
        }
        .fixedSize())
        #expect(host.fittingSize.height == 74)
    }

    /// A card that grows (commits expanded) must push the card under it down, with nothing else on the board
    /// changing: the cached placement is dropped whenever anything inside the layout changes.
    @Test func aCardGrowingMovesTheCardBelow() async throws {
        let probe = HeightProbe()
        let frames = FrameStore()
        let hosting = NSHostingView(rootView: BoardMasonryLayout(minColumnWidth: 200, spacing: 10) {
            GrowingCard(probe: probe)
            Color.clear.frame(height: 30)
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("board")) } action: { frames.second = $0 }
        }
        .frame(width: 200)
        .coordinateSpace(.named("board"))
        .environment(\.glassEffectsEnabled, false))
        hosting.frame = NSRect(x: 0, y: 0, width: 200, height: 400)
        let window = NSWindow(contentRect: hosting.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = hosting
        window.orderFront(nil)
        defer { window.close() }

        try await settle(hosting)
        #expect(frames.second?.minY == 60)
        probe.isTall = true
        try await settle(hosting)
        #expect(frames.second?.minY == 160)
    }

    private func settle(_ hosting: NSView) async throws {
        for _ in 0..<5 {
            hosting.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(20))
        }
    }
}

@MainActor @Observable private final class HeightProbe {
    var isTall = false
}

@MainActor private final class FrameStore {
    var second: CGRect?
}

private struct GrowingCard: View {
    let probe: HeightProbe

    var body: some View {
        Color.clear.frame(height: probe.isTall ? 150 : 50)
    }
}
