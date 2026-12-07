import Foundation
import MergeCueCore
@testable import MergeCueUI
import Testing

@Suite("Comment excerpts on Inbox cards (D65)")
struct CommentExcerptTests {
    @Test func markdownAndHTMLFlattenToTheVisibleWords() {
        let body = """
        ## Heads up
        This **breaks** the _retry_ path in `RefundService`, see [the docs](https://example.com/docs).
        <!-- bot metadata: do not show -->
        <details><summary>More</summary>
        - one&nbsp;item &amp; <b>another</b>
        </details>
        """
        #expect(CommentExcerpt.flatten(body)
            == "Heads up This breaks the retry path in RefundService, see the docs. More one item & another")
    }

    @Test func identifiersAndGenericsSurvive() {
        #expect(CommentExcerpt.flatten("Rename snake_case_name and keep Array<Int> as is; 2 * 3 * 4.")
            == "Rename snake_case_name and keep Array<Int> as is; 2 * 3 * 4.")
    }

    @Test func whitespaceCollapsesToOneParagraph() {
        #expect(CommentExcerpt.flatten("  First line\n\n\n   second\tline  \r\n third ") == "First line second line third")
    }

    @Test func fencedCodeIsSkippedWhenThereIsProse() {
        let body = "Use a guard here:\n```swift\nguard let x else { return }\n```\nThanks"
        #expect(CommentExcerpt.flatten(body) == "Use a guard here: Thanks")
    }

    @Test func aBareSuggestionShowsItsCodeAndAQuoteOnlyReplyShowsTheQuote() {
        #expect(CommentExcerpt.flatten("```suggestion\nlet total: Decimal = 0\n```") == "let total: Decimal = 0")
        #expect(CommentExcerpt.flatten("> Should this be Decimal?") == "Should this be Decimal?")
        #expect(CommentExcerpt.flatten("> Should this be Decimal?\nYes, done.") == "Yes, done.")
    }

    @Test func longCommentsAreCutAtAWordWithAnEllipsis() {
        let body = Array(repeating: "retries", count: 60).joined(separator: " ")
        let excerpt = CommentExcerpt.flatten(body, limit: 40)
        #expect(excerpt.count <= 40)
        #expect(excerpt.hasSuffix("retries…"))
        #expect(CommentExcerpt.flatten("Short.", limit: 40) == "Short.")
    }

    @Test func secretsAndControlCharactersNeverReachTheCard() {
        let token = "ghp_" + String(repeating: "a1B2", count: 9)
        let excerpt = CommentExcerpt.flatten("Rotate \u{1B}[31m\(token)\u{1B}[0m please")
        #expect(!excerpt.contains(token))
        #expect(excerpt.contains(SecretRedactor.marker))
        #expect(!excerpt.contains("\u{1B}"))
    }

    @Test func emptyOrMarkupOnlyBodiesGiveNoText() {
        #expect(CommentExcerpt.flatten("") == "")
        #expect(CommentExcerpt.flatten("<!-- only a bot marker -->\n---") == "")
    }
}

@Suite("Comment cards preview and land on the newest comment (D65)")
@MainActor
struct CommentPreviewModelTests {
    @Test func aCommentCardPreviewsTheNewestCommentAndItsAuthor() async throws {
        let model = await makeModel()
        let item = try #require(model.state.attention.first { item in
            item.disposition != .dismissed && (model.conversationThread(for: item)?.comments.count ?? 0) >= 3
        })
        let newest = try #require(model.conversationThread(for: item)?.latestComment)
        let preview = try #require(model.commentPreview(for: item))
        #expect(preview.commentID == newest.id)
        #expect(preview.author == newest.author)
        #expect(preview.excerpt == CommentExcerpt.flatten(newest.body))
        #expect(!preview.excerpt.contains("`"), "Markdown code spans are flattened")
    }

    @Test func itemsWithoutAThreadHaveNoPreview() async throws {
        let model = await makeModel()
        let ci = try #require(model.state.attention.first { $0.reason == .ciFailed })
        #expect(model.commentPreview(for: ci) == nil)
    }

    @Test func anEditedCommentIsFlattenedAgain() {
        let author = Person(remoteID: "p1", username: "editor")
        let original = ReviewComment(id: "cache-edit-1", author: author, body: "First **draft**", createdAt: testNow)
        var edited = original
        edited.body = "Second *take*"
        #expect(CommentExcerptCache.shared.excerpt(for: original) == "First draft")
        #expect(CommentExcerptCache.shared.excerpt(for: edited) == "Second take")
    }

    @Test func openingACardAsksToLandOnItsNewestComment() async throws {
        let model = await makeModel()
        let item = try #require(model.state.attention.first { item in
            item.disposition == .open && (model.conversationThread(for: item)?.comments.count ?? 0) >= 2
        })
        model.openInboxItem(item.id)
        let request = try #require(model.detailFocusRequest)
        #expect(request.changeRequestID == item.changeRequest.id)
        #expect(request.target == .thread(try #require(item.thread)))
        #expect(request.commentID == model.commentPreview(for: item)?.commentID)

        // Opening the selected card again (click or Return) scrolls again.
        model.detailFocusRequest = nil
        model.openInboxItem(item.id)
        #expect(model.detailFocusRequest?.commentID == request.commentID)
        #expect(model.detailFocusRequest?.token != request.token)
    }

    @Test func showPRDetailsCarriesTheComment() async throws {
        let model = await makeModel()
        let item = try #require(model.state.attention.first { $0.thread != nil })
        model.showChangeRequest(item.changeRequest, thread: item.thread, comment: model.focusCommentID(for: item))
        #expect(model.detailFocusRequest?.commentID == model.conversationThread(for: item)?.latestComment?.id)
    }

    @Test func theFocusAnchorIsTheCommentWhenTheConversationShowsIt() async throws {
        let model = await makeModel()
        let item = try #require(model.state.attention.first { (model.conversationThread(for: $0)?.comments.count ?? 0) >= 2 })
        let thread = try #require(model.conversationThread(for: item))
        let first = try #require(thread.comments.first)
        #expect(ChangeRequestPanel.anchor(in: thread, commentID: first.id) == ThreadView.commentAnchor(first.id))
        #expect(ChangeRequestPanel.anchor(in: thread, commentID: "not-in-this-thread") == ChangeRequestPanel.anchor(thread.key))
        #expect(ChangeRequestPanel.anchor(in: thread, commentID: nil) == ChangeRequestPanel.anchor(thread.key))
    }

    /// A notification about an item folded into another item's card lands on that item's own comment.
    @Test func aNotificationForAFoldedItemLandsOnItsOwnComment() async throws {
        let model = await makeModel()
        var state = model.state
        let base = try #require(state.changeRequests.first { $0.summary.providerKind == .bitbucketCloud })
        let reviewer = Person(remoteID: "r1", username: "reviewer")
        func conversation(_ id: String, minutes: Double) -> ReviewThread {
            let comment = ReviewComment(id: "c\(id)", author: reviewer, body: "Comment \(id)",
                                        createdAt: testNow.addingTimeInterval(minutes * 60))
            return ReviewThread(key: ThreadKey(changeRequest: base.key, remoteID: id, kind: .conversation), anchor: nil,
                                isResolved: nil, isResolvable: false, comments: [comment], lastActivityAt: comment.createdAt)
        }
        func item(_ thread: ReviewThread, minutes: Double, unread: Bool) -> AttentionItem {
            AttentionItem(dedupeKey: AttentionItem.dedupeKey(thread: thread.key), changeRequest: base.key,
                          repoFullPath: base.summary.repository.fullPath, title: base.summary.title, reason: .reviewComment,
                          summary: "", thread: thread.key, createdAt: testNow,
                          updatedAt: testNow.addingTimeInterval(minutes * 60), isUnread: unread)
        }
        let older = conversation("1", minutes: -30)
        let newer = conversation("2", minutes: -10)
        var snapshot = base
        snapshot.threads = [older, newer]
        state.changeRequests = state.changeRequests.map { $0.key == base.key ? snapshot : $0 }
        let folded = item(older, minutes: -29, unread: false)
        let card = item(newer, minutes: -9, unread: true)
        state.attention = state.attention.filter { $0.changeRequest != base.key } + [folded, card]
        model.apply(state)
        model.inboxFilter = InboxFilter(collapseRead: false)

        model.showAttention(folded.id)
        #expect(model.selectedAttentionID == card.id)
        #expect(model.detailFocusRequest?.commentID == "c1")
        // The card itself lands on the conversation's newest comment, the one it previews.
        model.openInboxItem(card.id)
        #expect(model.detailFocusRequest?.commentID == "c2")
        #expect(model.commentPreview(for: card)?.commentID == "c2")
    }
}
