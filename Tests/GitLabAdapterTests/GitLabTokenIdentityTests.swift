import Foundation
@testable import GitLabAdapter
import MergeCueCore
import MergeCueFixtures
import MergeCueNetworking
import Testing

/// `/user` identity for group/project access tokens (access-modes report §4.3).
@Suite("GitLab token identity")
struct GitLabTokenIdentityTests {
    private func user(_ json: String, tokenScopes: String? = #"{"id": 1, "name": "t", "scopes": ["read_api"], "active": true}"#) async throws -> ProviderUser {
        var routes: [StubTransport.Route] = [.getJSON("/user", json)]
        if let tokenScopes {
            routes.append(.getJSON("/personal_access_tokens/self", tokenScopes))
        } else {
            routes.append(.getJSON("/personal_access_tokens/self", #"{"message":"404 Not Found"}"#, status: 404))
        }
        let transport = StubTransport(routes: routes, baseURL: GitLabFixtures.instance.apiURL)
        let provider = GitLabProvider(
            instance: GitLabFixtures.instance, credential: GitLabFixtures.credential, transport: transport, clock: ImmediateClock()
        )
        return try await provider.currentUser()
    }

    @Test(arguments: [
        #"{"id": 501, "username": "group_123_bot_5f3e9a1c2b7d4e6f8a9b0c1d2e3f4a5b", "name": "Group token", "bot": true}"#,
        #"{"id": 502, "username": "project_278964_bot_0a1b2c3d4e5f60718293a4b5c6d7e8f9", "name": "Project token"}"#,
        #"{"id": 503, "username": "group_9_bot", "name": "Old group token"}"#,
    ])
    func groupAndProjectTokenUsersAreBots(_ json: String) async throws {
        let user = try await user(json)
        #expect(user.isBot)
        #expect(user.grantedScopes == ["read_api"])
    }

    @Test func aPersonIsNotABot() async throws {
        let person = try await user(#"{"id": 9120334, "username": "mona-dev", "name": "Mona Dev", "bot": false}"#)
        #expect(person.isBot == false)
        let noFlag = try await user(#"{"id": 9120335, "username": "robotics-fan", "name": "Robin"}"#)
        #expect(noFlag.isBot == false)
    }

    @Test func explicitBotFlagWins() async throws {
        #expect(try await user(#"{"id": 7, "username": "release-helper", "bot": true}"#).isBot)
    }

    @Test func failedTokenLookupLeavesScopesEmpty() async throws {
        let user = try await user(#"{"id": 502, "username": "project_278964_bot_0a1b2c3d", "name": "Project token"}"#, tokenScopes: nil)
        #expect(user.grantedScopes.isEmpty)
        #expect(user.isBot)
    }

    @Test func fixtureUserIsAPerson() async throws {
        #expect(try await GitLabHarness().provider.currentUser().isBot == false)
    }
}
