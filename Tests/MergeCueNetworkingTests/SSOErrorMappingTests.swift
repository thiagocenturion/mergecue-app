import Foundation
import MergeCueCore
import Testing
@testable import MergeCueNetworking

@Suite("GitHub SSO 403 mapping")
struct SSOErrorMappingTests {
    static let url = "https://github.com/orgs/acme/sso?authorization_request=A5PDAZQXK7WTB3NWQGEOLKTHYJAKF"
    static let samlBody = #"{"message":"Resource protected by organization SAML enforcement. You must grant your Personal Access token access to this organization.","documentation_url":"https://docs.github.com/articles/authenticating-to-a-github-organization-with-saml-single-sign-on/"}"#

    private func map(_ status: Int, headers: [String: String], body: String = samlBody) -> ProviderError? {
        mapHTTPError(NetFixture.response(status, headers: headers, body: body), parser: GitHubRateLimitParser())
    }

    @Test(arguments: ["X-GitHub-SSO", "x-github-sso", "X-GITHUB-SSO"])
    func requiredMapsToForbiddenWithHint(_ headerName: String) throws {
        let error = try #require(map(403, headers: [headerName: "required; url=\(Self.url)", "X-RateLimit-Remaining": "4999"]))
        let hint = try #require(SSOAuthorizationHint.parse(headerValue: "required; url=\(Self.url)"))
        #expect(error == .forbidden(missingScope: nil, message: hint.userMessage))
        guard case .forbidden(_, let message) = error else { return }
        let found = try #require(SSOAuthorizationHint.find(in: SecretRedactor.redact(message)))
        #expect(found.organization == "acme")
        #expect(found.authorizeURL?.absoluteString == Self.url)
        #expect(!message.contains("\u{2014}"))
    }

    @Test func requiredWinsOverScopeHeaders() throws {
        let error = try #require(map(403, headers: [
            "X-GitHub-SSO": "required; url=\(Self.url)", "X-Accepted-OAuth-Scopes": "repo", "X-OAuth-Scopes": "read:org",
        ]))
        guard case .forbidden(let scope, let message) = error else {
            Issue.record("expected forbidden, got \(error)")
            return
        }
        #expect(scope == nil)
        #expect(SSOAuthorizationHint.find(in: message)?.organization == "acme")
    }

    @Test func rateLimitStillWins() {
        let error = map(403, headers: ["X-GitHub-SSO": "required; url=\(Self.url)", "Retry-After": "60"])
        #expect(error == .rateLimited(resetAt: nil, retryAfter: 60))
    }

    @Test func partialResultsHeaderDoesNotChangeA403() {
        let error = map(403, headers: ["X-GitHub-SSO": "partial-results; organizations=1,2"],
                        body: #"{"message":"Must have admin rights"}"#)
        #expect(error == .forbidden(missingScope: nil, message: "Must have admin rights"))
    }

    @Test func forbiddenWithoutHeaderIsUnchanged() {
        let error = map(403, headers: [:], body: #"{"message":"Must have admin rights"}"#)
        #expect(error == .forbidden(missingScope: nil, message: "Must have admin rights"))
    }

    @Test func headerOnOtherStatusesIsIgnored() {
        let error = map(404, headers: ["X-GitHub-SSO": "required; url=\(Self.url)"], body: #"{"message":"Not Found"}"#)
        #expect(error == .notFound("Not Found"))
    }
}
