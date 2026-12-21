import Foundation
@testable import GitHubAdapter
import MergeCueCore
import MergeCueFixtures
import MergeCueNetworking
import Testing

/// Posting a review finding as a new line comment (D101).
@Suite("GitHub line comments")
struct GitHubLineCommentTests {
    @Test func postsOnTheNewSidePinnedToTheReviewedHead() async throws {
        let (provider, transport) = GH.provider()
        let snapshot = try await GH.snapshot(provider)
        transport.clearRequests()
        let comment = try await provider.createReviewComment(
            NewLineComment(path: "Sources/Payments/ChargeService.swift", line: 82, oldLine: nil, body: "Bound the retries.", headSHA: GH.IDs.head42),
            on: snapshot.key
        )
        let post = try #require(transport.requests("POST", path: "/repos/acme/payments-api/pulls/42/comments").first)
        #expect(post.jsonBody == [
            "body": "Bound the retries.", "commit_id": .string(GH.IDs.head42), "path": "Sources/Payments/ChargeService.swift",
            "line": 82, "side": "RIGHT",
        ])
        #expect(comment.id == "2400001001")
        #expect(comment.body == "Bound the retries.")
        #expect(comment.inReplyToID == nil)
        #expect(comment.webURL?.absoluteString.hasSuffix("#discussion_r2400001001") == true)
        #expect(transport.requests(path: "/graphql").isEmpty)
    }

    @Test func aMovedHeadIsAConflictAndTheCapabilityNeedsWriteAccess() async throws {
        let (provider, transport) = GH.provider()
        let snapshot = try await GH.snapshot(provider)
        await #expect(throws: ProviderError.self) {
            try await provider.createReviewComment(
                NewLineComment(path: "a.swift", line: 1, body: "x", headSHA: "0000000000000000000000000000000000000000"), on: snapshot.key
            )
        }
        do {
            _ = try await provider.createReviewComment(NewLineComment(path: "a.swift", line: 1, body: "x", headSHA: "0000000000000000000000000000000000000000"), on: snapshot.key)
        } catch let error as ProviderError {
            #expect(error.code == "conflict")
        }
        await #expect(throws: ProviderError.self) {
            try await provider.createReviewComment(NewLineComment(path: "a.swift", line: 1, body: "  ", headSHA: GH.IDs.head42), on: snapshot.key)
        }
        // Writes are never retried: one request per attempt that reached GitHub.
        #expect(transport.requests("POST", path: "/repos/acme/payments-api/pulls/42/comments").count == 2)
        #expect(GitHubProvider.capabilityManifest.support(for: .createReviewComment) == .requiresWriteAccess(scope: "repo"))
        #expect(GitHubProvider.capabilities(grantedScopes: ["repo"]).support(for: .createReviewComment) == .supported)
    }
}
