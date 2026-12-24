import AppKit
import SwiftUI
import Testing
@testable import MergeCueUI

/// A grid scrolls sideways to the cards under an open panel, and only then (D147). Lists get narrower instead.
@MainActor
@Suite("Sideways scrolling on the board", .serialized)
struct BoardSidewaysScrollTests {
    typealias Block = BoardReach.Block

    @Test func onlyCoveredCardsMakeRoom() {
        let full = [[Block(cards: 9)]]
        #expect(BoardReach.scrollRoom(rows: full, width: 1_100, covered: 0) == 0, "no panel")
        #expect(BoardReach.scrollRoom(rows: full, width: 1_100, covered: 500) == 500, "the last column ends clear of the panel")
        #expect(BoardReach.scrollRoom(rows: [[Block(cards: 1)]], width: 1_100, covered: 500) == 0, "the only card is in view")
        #expect(BoardReach.scrollRoom(rows: [[Block(cards: 9, isList: true)]], width: 1_100, covered: 500) == 0, "a list")
        #expect(BoardReach.scrollRoom(rows: [[Block(cards: 0)]], width: 1_100, covered: 500) == 0, "a collapsed or empty block")
        #expect(BoardReach.scrollRoom(rows: [], width: 1_100, covered: 500) == 0)
        let sideBySide = [[Block(cards: 0, isList: true), Block(cards: 1, isList: true)]]
        #expect(BoardReach.scrollRoom(rows: sideBySide, width: 1_100, covered: 500) == 500, "blocks side by side keep their place")
        let two = BoardReach.scrollRoom(rows: [[Block(cards: 2)]], width: 1_100, covered: 500)
        #expect(two > 0 && two < 500, "only as far as the last card")
    }

    /// The board in a real window: its scroll view, and the model behind it.
    @MainActor private final class Board {
        let model: AppModel
        let window: NSWindow
        let hosting: NSView

        init(size: CGSize, lists: Bool = false, variant: PreviewVariant = .standard) async {
            model = AppModel(backend: MergeCuePreview.makeBackend(variant: variant, now: testNow), environment: .fixed(now: testNow))
            await model.start()
            model.detailTabsEnabled = false
            model.collapsedReviewLanes = []
            model.screen = .reviews
            if lists { for section in model.board(.reviews).sections { model.setBoardBlockList(section.id, true, in: .reviews) } }
            hosting = NSHostingView(rootView: MainWindowView(model: model).environment(\.isLiveRendering, false))
            window = NSWindow(contentRect: NSRect(x: -30_000, y: -30_000, width: size.width, height: size.height),
                              styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = hosting
            window.orderFrontRegardless()
        }

        var scrollView: NSScrollView? {
            func all(_ view: NSView) -> [NSScrollView] { ((view as? NSScrollView).map { [$0] } ?? []) + view.subviews.flatMap(all) }
            return all(hosting).filter { $0.convert($0.bounds, to: nil).minX < 300 && $0.frame.width > 300 }.max { $0.frame.width < $1.frame.width }
        }

        /// How far the board can scroll sideways.
        var reach: CGFloat {
            guard let scroll = scrollView, let document = scroll.documentView else { return -1 }
            return max(0, document.frame.width + scroll.contentInsets.left + scroll.contentInsets.right - scroll.contentView.bounds.width)
        }

        /// Lays out until `done`, for at most 20 seconds (a busy Mac), or for `atLeast` when nothing should change.
        func settle(atLeast: Duration = .milliseconds(500), until done: () -> Bool = { true }) async throws {
            let start = ContinuousClock.now
            while ContinuousClock.now < start + .seconds(20) {
                hosting.layoutSubtreeIfNeeded()
                if ContinuousClock.now >= start + atLeast, done() { return }
                try await Task.sleep(for: .milliseconds(16))
            }
        }
    }

    @Test func theGridScrollsToWhatThePanelCoversAndBack() async throws {
        let board = await Board(size: CGSize(width: 1_360, height: 860))
        defer { board.window.orderOut(nil) }
        try await board.settle { board.scrollView != nil }
        // With always visible scroll bars (GitHub's Macs, or a mouse connected) the board makes room after its first layout.
        try await board.settle { board.reach < 1 }
        #expect(abs(board.reach) < 1, "nothing is covered: \(board.reach)")
        board.model.openChangeRequest(try #require(board.model.board(.reviews).sections.flatMap(\.ids).first))
        try await board.settle { board.reach > 100 }
        #expect(board.reach > 300, "the covered columns can be reached: \(board.reach)")
        let scroll = try #require(board.scrollView)
        scroll.contentView.scroll(to: NSPoint(x: board.reach - scroll.contentInsets.left, y: scroll.contentView.bounds.minY))
        scroll.reflectScrolledClipView(scroll.contentView)
        board.model.selectedChangeRequestID = nil
        try await board.settle { board.reach < 1 && scroll.contentView.bounds.minX < 1 }
        #expect(abs(board.reach) < 1, "closed: no sideways scrolling is left")
        #expect(scroll.contentView.bounds.minX < 1, "and the first column is back in view")
    }

    @Test func listsAndCardsInViewDoNotScrollSideways() async throws {
        for (size, lists, variant) in [(CGSize(width: 1_360, height: 860), true, PreviewVariant.standard),
                                       (CGSize(width: 2_300, height: 1_200), false, .marketing)] {
            let board = await Board(size: size, lists: lists, variant: variant)
            defer { board.window.orderOut(nil) }
            try await board.settle { board.scrollView != nil }
            board.model.openChangeRequest(try #require(board.model.board(.reviews).sections.flatMap(\.ids).first))
            try await board.settle(atLeast: .seconds(1))
            #expect(abs(board.reach) < 1, "lists: \(lists), reach \(board.reach)")
        }
    }
}
