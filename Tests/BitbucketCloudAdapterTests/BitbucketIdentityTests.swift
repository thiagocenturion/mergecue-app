import Foundation
import MergeCueCore
import MergeCueFixtures
import MergeCueNetworking
import Testing
@testable import BitbucketCloudAdapter

/// `/user` identity: granted scopes and access-token (bot) identities (access-modes report §3.A gap 1, §4.3).
@Suite("Bitbucket identity")
struct BitbucketIdentityTests {
    static let person = #"{"type": "user", "uuid": "{8a6f0b4e-2c1d-4c8e-9f3a-5b7d1e2c3a40}", "nickname": "mona-dev", "display_name": "Mona Dev", "account_id": "712020:0f5b6c1e"}"#
    static let appUser = #"{"type": "app_user", "uuid": "{1b2c3d4e-0000-4000-8000-00000000abcd}", "nickname": "Payments repo token", "display_name": "Payments repo token", "account_id": "712020:app-user"}"#

    private func user(_ json: String, headers: [String: String] = [:]) async throws -> ProviderUser {
        let transport = StubTransport(
            routes: [.getJSON("/user", json, headers: headers)], baseURL: BitbucketFixtures.instance.apiURL
        )
        let provider = BitbucketCloudProvider(
            instance: BitbucketFixtures.instance, credential: .bearer("fixture-bitbucket-token"), transport: transport,
            clock: TestClock(), directory: BitbucketRepositoryDirectory()
        )
        return try await provider.currentUser()
    }

    @Test func grantedScopesComeFromXOAuthScopes() async throws {
        let user = try await user(Self.person, headers: [
            "X-OAuth-Scopes": "read:user:bitbucket, read:pullrequest:bitbucket, write:pullrequest:bitbucket",
            "X-Accepted-OAuth-Scopes": "read:user:bitbucket",
        ])
        #expect(user.grantedScopes == ["read:user:bitbucket", "read:pullrequest:bitbucket", "write:pullrequest:bitbucket"])
        #expect(user.isBot == false)
    }

    @Test func acceptedScopesAloneAreNotGranted() async throws {
        let user = try await user(Self.person, headers: ["X-Accepted-OAuth-Scopes": "read:user:bitbucket"])
        #expect(user.grantedScopes.isEmpty)
    }

    @Test func noScopeHeadersMeansUnknownScopes() async throws {
        let user = try await user(Self.person)
        #expect(user.grantedScopes.isEmpty)
        #expect(user.username == "mona-dev")
    }

    @Test func appUserIsFlaggedAsBot() async throws {
        let user = try await user(Self.appUser, headers: ["X-OAuth-Scopes": "pullrequest"])
        #expect(user.isBot)
        #expect(user.grantedScopes == ["pullrequest"])
    }

    @Test func fixtureUserIsAPerson() async throws {
        let harness = Harness()
        let user = try await harness.provider.currentUser()
        #expect(user.isBot == false)
    }
}
