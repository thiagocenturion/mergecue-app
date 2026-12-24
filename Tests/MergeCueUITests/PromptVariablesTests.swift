import Foundation
import MergeCueCore
import Testing
@testable import MergeCueUI

/// Variables in the owner's prompts: suggestions after `{`, highlighting, and the comment links (D88).
@MainActor
struct PromptVariablesTests {
    // MARK: Tokens and filling

    @Test func tokensAreFoundWithTheirRanges() {
        let text = "é {{title}} and {{nope}} but not {{ title }}, {{}} or {single}"
        let tokens = PromptTemplate.tokens(in: text)
        #expect(tokens.map(\.name) == ["title", "nope"])
        #expect((text as NSString).substring(with: tokens[0].range) == "{{title}}")
        #expect(tokens[0].variable?.title == "Title")
        #expect(tokens[1].variable == nil)
    }

    @Test func fillingIsOnePassSoAValueCannotBringInAVariable() {
        let values = PromptTemplate.Values(title: "Fix {{context}} and {{url}}", url: "https://example.com/pr/1", branch: "b", number: "#1",
                                           commentURLs: ["https://example.com/pr/1#c2", "https://example.com/pr/1#c3"])
        let filled = PromptTemplate.fill("{{title}} | {{comment_url}}\n{{comment_urls}}\n{{unknown}}\n{{context}}", context: "CTX", values: values)
        #expect(filled == "“Fix {{context}} and {{url}}” | https://example.com/pr/1#c2\n- https://example.com/pr/1#c2\n- https://example.com/pr/1#c3\n{{unknown}}\nCTX")
        // No comment links (a review): both are empty.
        #expect(PromptTemplate.fill("[{{comment_url}}][{{comment_urls}}]", context: "", values: .empty) == "[][]")
    }

    @Test func theEditorWarnsWhenTheContextIsLeftOut() {
        #expect(PromptTemplateEditor.contextWarning(for: "{{context}}\n\nFix it.", scenario: .address) == nil)
        // Tasks With MCP need it for the handoff code.
        #expect(PromptTemplateEditor.contextWarning(for: "Fix {{comment_url}}.", scenario: .address)?.contains("handoff code") == true)
        // Elsewhere only when nothing says which pull request it is.
        #expect(PromptTemplateEditor.contextWarning(for: "Review {{url}}.", scenario: .review) == nil)
        #expect(PromptTemplateEditor.contextWarning(for: "Review it.", scenario: .review) != nil)
    }

    // MARK: Completion

    @Test func typingABraceStartsAQuery() {
        func query(_ text: String) -> PromptCompletion.Query? {
            PromptCompletion.query(in: text, caret: (text as NSString).length)
        }
        #expect(query("See {")?.text == "")
        #expect(query("See {")?.range == NSRange(location: 4, length: 1))
        #expect(query("See {{com")?.text == "com")
        #expect(query("See {{com")?.range == NSRange(location: 4, length: 5))
        #expect(query("See {{{com")?.range == NSRange(location: 5, length: 5))
        #expect(query("See com") == nil)
        #expect(query("See {{title}}") == nil)
        // Inside an existing variable, right before its closing braces: not a new one.
        #expect(PromptCompletion.query(in: "{{ti}}", caret: 4) == nil)
    }

    @Test func suggestionsAreFilteredAndRanked() {
        #expect(PromptCompletion.suggestions(for: "", scenario: .address).map(\.name)
            == ["context", "title", "url", "branch", "number", "comment_url", "comment_urls"])
        // A review has no comment links to offer.
        #expect(!PromptCompletion.suggestions(for: "", scenario: .review).contains { $0.name.hasPrefix("comment") })
        // Name prefix first, then a word of the name, then a title match.
        #expect(PromptCompletion.suggestions(for: "url", scenario: .tests).map(\.name) == ["url", "comment_url", "comment_urls"])
        #expect(PromptCompletion.suggestions(for: "COM", scenario: .address).map(\.name) == ["comment_url", "comment_urls"])
        #expect(PromptCompletion.suggestions(for: "link", scenario: .address).map(\.name) == ["url", "comment_url", "comment_urls"])
        #expect(PromptCompletion.suggestions(for: "zzz", scenario: .address).isEmpty)
    }

    @Test func pickingASuggestionWritesTheWholeVariable() throws {
        let variable = try #require(PromptTemplate.variable(named: "comment_url"))
        let text = "See {com now"
        let query = try #require(PromptCompletion.query(in: text, caret: 8))
        let edit = PromptCompletion.apply(variable, to: text, replacing: query)
        let result = (text as NSString).replacingCharacters(in: edit.range, with: edit.insertion)
        #expect(result == "See {{comment_url}} now")
        #expect(edit.caret == ("See {{comment_url}}" as NSString).length)
        // Letters and closing braces after the caret are replaced too.
        let partial = "{{comm}}"
        let edit2 = PromptCompletion.apply(variable, to: partial, replacing: PromptCompletion.Query(range: NSRange(location: 0, length: 4), text: "co"))
        #expect((partial as NSString).replacingCharacters(in: edit2.range, with: edit2.insertion) == "{{comment_url}}")
    }

    // MARK: Comment links

    @Test func theHandedOffCommentIsTheLatestFromSomeoneElseAtTheTime() throws {
        let base = try #require(MergeCuePreview.makeState(variant: .standard, now: testNow).changeRequests.first)
        let owner = Person(remoteID: base.key.account.remoteUserID, username: "me")
        let reviewer = Person(remoteID: "r1", username: "dana")
        func comment(_ id: String, _ author: Person, minutes: Double, kind: CommentKind = .comment) -> ReviewComment {
            ReviewComment(id: id, author: author, body: id, createdAt: testNow.addingTimeInterval(minutes * 60),
                          webURL: URL(string: "https://example.com/c/\(id)"), kind: kind)
        }
        let thread = ReviewThread(key: ThreadKey(changeRequest: base.key, remoteID: "t1", kind: .diffThread),
                                  comments: [comment("first", reviewer, minutes: -60), comment("reply", owner, minutes: -50),
                                             comment("again", reviewer, minutes: -40), comment("mine", owner, minutes: -30),
                                             comment("later", reviewer, minutes: -5)],
                                  lastActivityAt: testNow)
        // Now: the newest feedback, not the owner's own reply.
        #expect(AppModel.handedOffComment(in: thread, cutoff: nil)?.id == "later")
        // A task created 20 minutes ago is about the comment that was newest then.
        #expect(AppModel.handedOffComment(in: thread, cutoff: testNow.addingTimeInterval(-20 * 60))?.id == "again")
        // Only the owner wrote: their latest comment.
        let solo = ReviewThread(key: thread.key, comments: [comment("a", owner, minutes: -9), comment("b", owner, minutes: -8)], lastActivityAt: testNow)
        #expect(AppModel.handedOffComment(in: solo, cutoff: nil)?.id == "b")
    }

    @Test func taskPromptsFillTheCommentLinks() async throws {
        let model = await makeModel()
        let record = try #require(model.state.tasks.first { record in
            guard let key = record.task.origin.thread else { return false }
            return model.snapshot(record.task.origin.changeRequest)?.thread(key)?.comments.contains { $0.webURL != nil } ?? false
        })
        let snapshot = try #require(model.snapshot(record.task.origin.changeRequest))
        let thread = try #require(record.task.origin.thread.flatMap { snapshot.thread($0) })
        let link = try #require(AppModel.handedOffComment(in: thread, cutoff: record.task.trigger.capturedAt)?.webURL?.absoluteString)
        model.savePrompt(SavedPrompt(scenario: .address, name: "Links", body: "Fix {{comment_url}}.\n{{comment_urls}}", updatedAt: testNow))
        for mode in AgentPromptMode.allCases {
            #expect(model.taskPrompt(record, mode: mode).hasSuffix("Fix \(link).\n- \(link)"))
        }
        #expect(model.commentURLs(of: record.task, snapshot: snapshot).first == link)
    }

    @Test func threadPromptsFillTheCommentLink() async throws {
        let model = await makeModel()
        let (snapshot, thread) = try #require(model.state.changeRequests.lazy.compactMap { snapshot in
            snapshot.threads.first { $0.comments.contains { $0.webURL != nil } }.map { (snapshot, $0) }
        }.first)
        let link = try #require(AppModel.handedOffComment(in: thread, cutoff: nil)?.webURL?.absoluteString)
        model.savePrompt(SavedPrompt(scenario: .tests, name: "Tests", body: "Test what {{comment_url}} asks.", updatedAt: testNow))
        #expect(model.threadPrompt(snapshot, thread: thread, goal: .tests, mode: .standalone).hasSuffix("Test what \(link) asks."))
    }
}
