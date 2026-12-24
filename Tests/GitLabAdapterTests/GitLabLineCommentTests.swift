import Foundation
@testable import GitLabAdapter
import MergeCueCore
import MergeCueFixtures
import MergeCueNetworking
import Testing

/// Posting a review finding as a new diff thread (D101): GitLab needs the merge request's `diff_refs`.
@Suite("GitLab line comments")
struct GitLabLineCommentTests {
    typealias IDs = GitLabFixtures.IDs

    @Test func opensADiffThreadAtTheCurrentDiffRefs() async throws {
        let harness = GitLabHarness()
        let comment = try await harness.provider.createReviewComment(
            NewLineComment(path: "src/routes.ts", line: 14, oldLine: 12, body: "Keep the old route as a fallback.", headSHA: IDs.head7),
            on: GitLabFixtures.mr7Key
        )
        let post = try #require(harness.transport.requests("POST", path: "/projects/278990/merge_requests/7/discussions").first)
        #expect(post.jsonBody == [
            "body": "Keep the old route as a fallback.",
            "position": [
                "position_type": "text", "base_sha": "692fd6fe604c83b17f43add580edf95526124794",
                "start_sha": "692fd6fe604c83b17f43add580edf95526124794", "head_sha": .string(IDs.head7),
                "new_path": "src/routes.ts", "old_path": "src/routes.ts", "new_line": 14, "old_line": 12,
            ],
        ])
        #expect(comment.body == "Keep the old route as a fallback.")
        #expect(comment.author.remoteID == "7001")
        #expect(comment.inReplyToID == nil)
        // An added line carries no old_line; a renamed file keeps its old path.
        _ = try await harness.provider.createReviewComment(
            NewLineComment(path: "src/new.ts", line: 3, oldPath: "src/old.ts", body: "x", headSHA: IDs.head7), on: GitLabFixtures.mr7Key
        )
        let second = try #require(harness.transport.requests("POST", path: "/projects/278990/merge_requests/7/discussions").last)
        #expect(second.jsonBody?["position"]?["old_line"] == nil)
        #expect(second.jsonBody?["position"]?["old_path"] == "src/old.ts")
        #expect(GitLabProvider.capabilityManifest.support(for: .createReviewComment) == .supported)
    }

    @Test func aMovedHeadIsAConflictAndNothingIsPosted() async throws {
        let harness = GitLabHarness()
        await #expect(throws: ProviderError.conflict("The merge request changed since it was reviewed. Refresh and review the new commits.")) {
            try await harness.provider.createReviewComment(
                NewLineComment(path: "src/routes.ts", line: 14, body: "x", headSHA: "0000000000000000000000000000000000000000"),
                on: GitLabFixtures.mr7Key
            )
        }
        #expect(harness.transport.requests("POST", path: "/projects/278990/merge_requests/7/discussions").isEmpty)
    }
}
