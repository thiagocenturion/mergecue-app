import Foundation
import Testing
@testable import MergeCueUI

/// B7: scroll views fade only the ends where content is out of sight.
@Suite("Scroll edge fade")
@MainActor
struct ScrollEdgeFadeTests {
    @Test func restingAtTheTopFadesOnlyTheBottom() {
        let edges = ScrollHiddenEdges(offset: 0, visible: 400, content: 1_000, insetBefore: 0, insetAfter: 0)
        #expect(edges == ScrollHiddenEdges(leading: false, trailing: true))
    }

    @Test func scrolledToTheMiddleFadesBothEnds() {
        let edges = ScrollHiddenEdges(offset: 300, visible: 400, content: 1_000, insetBefore: 0, insetAfter: 0)
        #expect(edges == ScrollHiddenEdges(leading: true, trailing: true))
    }

    @Test func scrolledToTheEndFadesOnlyTheTop() {
        let edges = ScrollHiddenEdges(offset: 600, visible: 400, content: 1_000, insetBefore: 0, insetAfter: 0)
        #expect(edges == ScrollHiddenEdges(leading: true, trailing: false))
    }

    @Test func contentThatFitsStaysSharp() {
        let edges = ScrollHiddenEdges(offset: 0, visible: 400, content: 300, insetBefore: 0, insetAfter: 0)
        #expect(edges == ScrollHiddenEdges())
    }

    @Test func contentMarginsCountAsTheEnds() {
        // A 20 pt top margin rests at offset -20; a 28 pt bottom margin adds to the scrollable length.
        let top = ScrollHiddenEdges(offset: -20, visible: 400, content: 1_000, insetBefore: 20, insetAfter: 28)
        #expect(!top.leading && top.trailing)
        let bottom = ScrollHiddenEdges(offset: 628, visible: 400, content: 1_000, insetBefore: 20, insetAfter: 28)
        #expect(bottom.leading && !bottom.trailing)
    }

    @Test func subPointRoundingIsNotAHiddenEdge() {
        let edges = ScrollHiddenEdges(offset: 0.4, visible: 400, content: 400.6, insetBefore: 0, insetAfter: 0)
        #expect(edges == ScrollHiddenEdges())
    }
}
