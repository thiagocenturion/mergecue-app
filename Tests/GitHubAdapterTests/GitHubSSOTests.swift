import Foundation
@testable import GitHubAdapter
import MergeCueCore
import MergeCueFixtures
import MergeCueNetworking
import Testing

/// SAML SSO and missing-optional-scope handling (access-modes report §4.1, §4.2).
@Suite("GitHub SSO and partial GraphQL results")
struct GitHubSSOTests {
    static let authorizeURL = "https://github.com/orgs/acme/sso?authorization_request=A5PDAZQXK7WTB3NWQGEOLKTHYJAKF"
    static let samlMessage = "Resource protected by organization SAML enforcement. You must grant your Personal Access token access to this organization."
    static let checksForbidden = "Resource not accessible by personal access token"

    /// The fixture provider, with `edit` applied to the JSON of every `operations` GraphQL response.
    private static func provider(
        editing operations: Set<String>,
        headers: [String: String] = [:],
        _ edit: @escaping @Sendable (JSONValue) -> JSONValue
    ) throws -> (provider: GitHubProvider, transport: StubTransport) {
        var routes = GitHubFixtures.routes(step: 0)
        let graphQL = try #require(routes.first { $0.pathPattern == "/graphql" })
        routes.removeAll { $0.pathPattern == "/graphql" }
        let original = graphQL.handler
        routes.append(StubTransport.Route(method: "POST", pathPattern: "/graphql") { request, match in
            let response = try original(request, match)
            guard let operation = request.jsonBody?["operationName"]?.stringValue, operations.contains(operation),
                  let json = try? JSONValue.defaultDecoder().decode(JSONValue.self, from: response.body)
            else { return response }
            return StubTransport.json(value: edit(json), status: response.status, headers: response.headers.merging(headers) { _, new in new })
        })
        let transport = StubTransport(routes: routes, baseURL: GitHubFixtures.instance.apiURL)
        return GitHubFixtures.provider(transport: transport)
    }

    /// `json` with every `statusCheckRollup` value replaced by null (what GitHub returns for a field it refused).
    private static func nullingRollups(_ json: JSONValue) -> JSONValue {
        switch json {
        case .object(let object):
            var result: [String: JSONValue] = [:]
            for (key, value) in object {
                result[key] = key == "statusCheckRollup" ? .null : nullingRollups(value)
            }
            return .object(result)
        case .array(let items):
            return .array(items.map(nullingRollups))
        default:
            return json
        }
    }

    private static func adding(_ errors: [JSONValue], to json: JSONValue) -> JSONValue {
        guard case .object(var object) = json else { return json }
        object["errors"] = .array(errors)
        return .object(object)
    }

    private static func error(_ type: String, _ message: String, path: [JSONValue]) -> JSONValue {
        .object(["type": .string(type), "message": .string(message), "path": .array(path), "locations": .array([])])
    }

    private static let rollupPath: [JSONValue] = [
        "repository", "pullRequest", "headCommit", "nodes", .number(0), "commit", "statusCheckRollup",
    ]

    // MARK: REST

    @Test func restSSORequiredMapsToForbiddenWithHint() async throws {
        let (provider, _) = GH.bareProvider([
            .fixed("GET", "/user", response: GH.response(
                #"{"message":"\#(Self.samlMessage)"}"#, status: 403, headers: ["X-GitHub-SSO": "required; url=\(Self.authorizeURL)"]
            )),
        ])
        let hint = try #require(SSOAuthorizationHint.parse(headerValue: "required; url=\(Self.authorizeURL)"))
        await #expect(throws: ProviderError.forbidden(missingScope: nil, message: hint.userMessage)) {
            try await provider.currentUser()
        }
        do {
            _ = try await provider.currentUser()
        } catch let ProviderError.forbidden(_, message) {
            let found = try #require(SSOAuthorizationHint.find(in: SecretRedactor.redact(message)))
            #expect(found.organization == "acme")
            #expect(found.authorizeURL?.absoluteString == Self.authorizeURL)
        }
    }

    // MARK: GraphQL: checks the token cannot read

    @Test func forbiddenStatusCheckRollupHydratesWithUnknownChecks() async throws {
        let (provider, _) = try Self.provider(editing: ["MergeCueSearch", "MergeCuePullRequest"]) { json in
            Self.adding([Self.error("FORBIDDEN", Self.checksForbidden, path: Self.rollupPath)], to: Self.nullingRollups(json))
        }
        let snapshot = try await GH.snapshot(provider, number: 42)
        #expect(snapshot.summary.key.number == 42)
        #expect(snapshot.checks.isEmpty)
        #expect(snapshot.aggregateCheckState == .none)
        #expect(!snapshot.threads.isEmpty)
    }

    @Test func forbiddenStatusCheckRollupInSearchKeepsTheListing() async throws {
        let searchPath: [JSONValue] = ["search", "nodes", .number(0), "headCommit", "nodes", .number(0), "commit", "statusCheckRollup"]
        let (provider, _) = try Self.provider(editing: ["MergeCueSearch"]) { json in
            Self.adding([
                Self.error("FORBIDDEN", Self.checksForbidden, path: searchPath),
                Self.error("FORBIDDEN", Self.checksForbidden, path: ["search", "nodes", .number(1), "headCommit", "nodes", .number(0), "commit", "statusCheckRollup"]),
            ], to: Self.nullingRollups(json))
        }
        let page = try await provider.listChangeRequests(ChangeRequestQuery(scope: .authored))
        #expect(Set(page.items.map(\.key.number)) == [42, 12])
    }

    @Test func unrelatedGraphQLErrorStillThrows() async throws {
        let (provider, _) = try Self.provider(editing: ["MergeCuePullRequest"]) { json in
            Self.adding([
                Self.error("FORBIDDEN", Self.checksForbidden, path: Self.rollupPath),
                Self.error("FORBIDDEN", "Resource not accessible by personal access token",
                           path: ["repository", "pullRequest", "reviewThreads"]),
            ], to: json)
        }
        await #expect(throws: ProviderError.self) { try await GH.snapshot(provider, number: 42) }
        do {
            _ = try await GH.snapshot(provider, number: 42)
            Issue.record("expected a failure")
        } catch let error as ProviderError {
            guard case .forbidden = error else {
                Issue.record("expected forbidden, got \(error)")
                return
            }
        }
    }

    @Test func rateLimitUnderRollupStillThrows() async throws {
        let (provider, _) = try Self.provider(editing: ["MergeCuePullRequest"]) { json in
            Self.adding([Self.error("RATE_LIMITED", "API rate limit exceeded", path: Self.rollupPath)], to: json)
        }
        await #expect(throws: ProviderError.self) { try await GH.snapshot(provider, number: 42) }
    }

    // MARK: GraphQL: SAML

    @Test func samlRefusedSearchNodeIsSkippedAndTheRestKept() async throws {
        let (provider, _) = try Self.provider(editing: ["MergeCueSearch"]) { json in
            var edited = json
            if case .object(var root) = json, case .object(var data)? = root["data"], case .object(var search)? = data["search"],
               case .array(var nodes)? = search["nodes"], !nodes.isEmpty
            {
                nodes[0] = .null
                search["nodes"] = .array(nodes)
                data["search"] = .object(search)
                root["data"] = .object(data)
                edited = .object(root)
            }
            return Self.adding([Self.error("FORBIDDEN", Self.samlMessage, path: ["search", "nodes", .number(0)])], to: edited)
        }
        let page = try await provider.listChangeRequests(ChangeRequestQuery(scope: .authored))
        #expect(page.items.map(\.key.number) == [12])
    }

    @Test func samlRefusedPullRequestWithSSOHeaderMapsToForbiddenWithHint() async throws {
        let (provider, _) = try Self.provider(
            editing: ["MergeCuePullRequest"], headers: ["X-GitHub-SSO": "required; url=\(Self.authorizeURL)"]
        ) { _ in
            .object([
                "data": .object(["repository": .null]),
                "errors": .array([Self.error("FORBIDDEN", Self.samlMessage, path: ["repository"])]),
            ])
        }
        let hint = try #require(SSOAuthorizationHint.parse(headerValue: "required; url=\(Self.authorizeURL)"))
        await #expect(throws: ProviderError.forbidden(missingScope: nil, message: hint.userMessage)) {
            try await GH.snapshot(provider, number: 42)
        }
    }

    @Test func samlRefusedPullRequestWithoutHeaderIsForbiddenAndRecognizable() async throws {
        let (provider, _) = try Self.provider(editing: ["MergeCuePullRequest"]) { _ in
            .object([
                "data": .object(["repository": .null]),
                "errors": .array([Self.error("FORBIDDEN", Self.samlMessage, path: ["repository"])]),
            ])
        }
        do {
            _ = try await GH.snapshot(provider, number: 42)
            Issue.record("expected a failure")
        } catch let ProviderError.forbidden(_, message) {
            #expect(SSOAuthorizationHint.find(in: message)?.kind == .required)
        }
    }

    // MARK: Identity

    @Test func botUserIsFlagged() async throws {
        let (bot, _) = GH.bareProvider([.getJSON("/user", #"{"id": 41898282, "login": "mergecue-ci[bot]", "type": "Bot"}"#)])
        #expect(try await bot.currentUser().isBot)
        let (person, _) = GH.bareProvider([.getJSON("/user", #"{"id": 1, "login": "octocat", "type": "User"}"#)])
        #expect(try await person.currentUser().isBot == false)
    }
}
