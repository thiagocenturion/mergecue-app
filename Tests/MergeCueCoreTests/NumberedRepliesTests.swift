import Foundation
@testable import MergeCueCore
import Testing

/// One pasted answer with a reply per review comment (D128).
@Suite("Numbered replies in a pasted answer")
struct NumberedRepliesTests {
    @Test func readsEveryReplyItsOutcomeAndThePatch() {
        let answer = PastedAgentAnswer.split("""
        I looked at everything.

        Reply 1: Capped the backoff at 30 seconds.
        Added a test for it.
        Reply 2 (declined): Kept the name, it matches the API.
        **Reply 4 (needs you):** Should a replay return 200 or 409?

        ```diff
        diff --git a/a.swift b/a.swift
        --- a/a.swift
        +++ b/a.swift
        @@ -1 +1 @@
        -let a = 1
        +let a = 2
        ```
        """)
        #expect(answer.replies.map(\.number) == [1, 2, 4])
        #expect(answer.replies.map(\.outcome) == [.addressed, .declined, .needsHuman])
        #expect(answer.replies[0].text == "Capped the backoff at 30 seconds.\nAdded a test for it.")
        #expect(answer.replies[2].text == "Should a replay return 200 or 409?")
        #expect(answer.patch?.contains("+let a = 2") == true)
    }

    @Test(arguments: ["Reply 2: Done.", "### Reply 2: Done.", "- Reply 2: Done.", "**Reply 2**: Done.", "reply #2 : Done.", "> Reply 2: Done."])
    func toleratesMarkdownAroundTheMarker(_ line: String) {
        #expect(PastedAgentAnswer.split(line).replies == [.init(number: 2, text: "Done.")])
    }

    @Test func ordinaryTextHasNoNumberedReplies() {
        #expect(PastedAgentAnswer.split("Reply: Fixed in 2 places.").replies.isEmpty)
        #expect(PastedAgentAnswer.split("See reply 3 above: it is fixed.").replies.isEmpty)
        // A repeated number keeps its last text; an empty one never erases it.
        #expect(PastedAgentAnswer.split("Reply 1: a\nReply 1: b\nReply 1:").replies.map(\.text) == ["b"])
    }

    @Test func onlyWhatFollowsTheLatestResultCounts() {
        func activity(_ id: String, _ kind: ActivityKind) -> TaskActivity {
            TaskActivity(id: id, taskID: TaskID.generate(avoiding: []), at: .distantPast, actor: .system, kind: kind, message: id)
        }
        let history = [activity("a", .resultSubmitted), activity("b", .actionSucceeded), activity("c", .resultSubmitted), activity("d", .note)]
        #expect(TaskActivity.sinceLatestResult(history).map(\.id) == ["c", "d"])
        #expect(TaskActivity.sinceLatestResult([history[1]]).map(\.id) == ["b"])
    }
}
