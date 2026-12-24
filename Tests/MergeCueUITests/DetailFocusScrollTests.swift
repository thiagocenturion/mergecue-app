import AppKit
import MergeCueCore
@testable import MergeCueUI
import SwiftUI
import Testing

/// Renders the change request panel in a window and checks that a focus request really scrolls it (D51).
@Suite("Detail focus scrolls the panel (D51)", .serialized)
@MainActor
struct DetailFocusScrollTests {
    @Test(arguments: [false, true])
    func focusRequestScrollsToTheTargetAndIsConsumed(reviewers: Bool) async throws {
        let model = await makeModel()
        let snapshot = try #require(model.state.changeRequests.first { ConversationGrouping.conversations($0).count >= 3 })
        let lastThread = try #require(ConversationGrouping.conversations(snapshot).last?.first?.key)
        model.selectedChangeRequestID = snapshot.key.id
        let offset = try await Self.scrolledOffset(model, snapshot: snapshot, request: DetailFocusRequest(
            changeRequestID: snapshot.key.id, target: reviewers ? .reviewers : .thread(lastThread)))
        #expect(offset > 0, "the panel scrolled to the focus target")
        #expect(model.detailFocusRequest == nil, "the request is consumed")
    }

    /// D65: a request for a comment lands on that comment, below the top of its conversation.
    @Test func focusRequestForACommentScrollsToTheComment() async throws {
        let model = await makeModel()
        func longConversation(_ snapshot: ChangeRequestSnapshot) -> ReviewThread? {
            ConversationGrouping.conversations(snapshot).lazy.compactMap(ConversationGrouping.merged)
                .first { $0.comments.count >= 3 }
        }
        let snapshot = try #require(model.state.changeRequests.first { longConversation($0) != nil })
        let thread = try #require(longConversation(snapshot))
        let newest = try #require(thread.latestComment)
        model.selectedChangeRequestID = snapshot.key.id
        let conversationOffset = try await Self.scrolledOffset(model, snapshot: snapshot, request: DetailFocusRequest(
            changeRequestID: snapshot.key.id, target: .thread(thread.key)))
        let commentOffset = try await Self.scrolledOffset(model, snapshot: snapshot, request: DetailFocusRequest(
            changeRequestID: snapshot.key.id, target: .thread(thread.key), commentID: newest.id), past: conversationOffset)
        #expect(commentOffset > 0, "the comment's anchor was found")
        #expect(commentOffset > conversationOffset, "the newest comment sits below the start of its conversation")
        #expect(model.detailFocusRequest == nil, "the request is consumed")
    }

    /// Renders the panel with `request` pending and returns how far it scrolled, waiting for it to get `past` an offset
    /// (at most 10 seconds more: a busy Mac runs the second scroll late).
    private static func scrolledOffset(_ model: AppModel, snapshot: ChangeRequestSnapshot,
                                       request: DetailFocusRequest, past: CGFloat = 0) async throws -> CGFloat {
        model.detailFocusRequest = request
        let hosting = NSHostingView(rootView: ChangeRequestPanel(model: model, changeRequest: snapshot.key, focus: nil)
            .environment(\.isLiveRendering, false)
            .environment(\.animatesFocusScroll, false)
            .frame(width: 700, height: 600))
        hosting.frame = NSRect(x: 0, y: 0, width: 700, height: 600)
        let window = NSWindow(contentRect: hosting.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = hosting
        window.orderFront(nil)
        defer { window.close() }

        var offset: CGFloat = 0
        for _ in 0..<50 where offset == 0 || model.detailFocusRequest != nil {
            try await Task.sleep(for: .milliseconds(100))
            offset = Self.mainScrollView(in: hosting)?.contentView.bounds.origin.y ?? 0
        }
        // The second scroll, once layout settles, runs 350 ms after the first.
        try await Task.sleep(for: .milliseconds(500))
        for _ in 0..<100 where (Self.mainScrollView(in: hosting)?.contentView.bounds.origin.y ?? 0) <= past {
            try await Task.sleep(for: .milliseconds(100))
        }
        return mainScrollView(in: hosting)?.contentView.bounds.origin.y ?? offset
    }

    /// The tallest scroll view: the panel's content (code snippets add short horizontal ones).
    private static func mainScrollView(in view: NSView) -> NSScrollView? {
        func all(_ view: NSView) -> [NSScrollView] { ((view as? NSScrollView).map { [$0] } ?? []) + view.subviews.flatMap(all) }
        return all(view).max { ($0.documentView?.frame.height ?? 0) < ($1.documentView?.frame.height ?? 0) }
    }
}
