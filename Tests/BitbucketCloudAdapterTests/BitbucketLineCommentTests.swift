import Foundation
import MergeCueCore
import MergeCueFixtures
import MergeCueNetworking
import Testing
@testable import BitbucketCloudAdapter

/// Posting a review finding as an inline comment (D101). Bitbucket takes no head, so it is re-read first.
@Suite("Bitbucket line comments")
struct BitbucketLineCommentTests {
    private func primed(step: Int = 0) async throws -> Harness {
        let harness = Harness(step: step)
        _ = try await harness.authored()
        harness.transport.clearRequests()
        return harness
    }

    @Test func postsAnInlineCommentAfterCheckingTheHead() async throws {
        let harness = try await primed(step: 2)
        let comment = try await harness.provider.createReviewComment(
            NewLineComment(path: "src/payments/charge.py", line: 27, body: "Bound the retries.", headSHA: BitbucketFixtures.IDs.head42),
            on: Fx.prKey(42)
        )
        let methods = harness.transport.requests.map { "\($0.method) \($0.url.lastPathComponent)" }
        #expect(methods.last == "POST comments")
        #expect(methods.first == "GET 42", "the head is read right before posting")
        let post = try #require(harness.requests("POST", containing: "/pullrequests/42/comments").first)
        #expect(post.jsonBody == ["content": ["raw": "Bound the retries."], "inline": ["path": "src/payments/charge.py", "to": 27]])
        #expect(comment.body == "Bound the retries.")
        #expect(comment.inReplyToID == nil)
        #expect(comment.author.remoteID == Fx.me)
        #expect(BitbucketCloudProvider.capabilityManifest.support(for: .createReviewComment).isUsable)
    }

    @Test func aMovedHeadPostsNothing() async throws {
        let harness = try await primed()
        await #expect(throws: ProviderError.self) {
            try await harness.provider.createReviewComment(
                NewLineComment(path: "a.py", line: 1, body: "x", headSHA: "0000000000000000000000000000000000000000"), on: Fx.prKey(42)
            )
        }
        #expect(harness.requests("POST", containing: "/comments").isEmpty)
    }
}
