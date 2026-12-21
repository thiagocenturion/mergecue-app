import Foundation
import Testing
@testable import MergeCueCore

@Suite("GitHub SSO authorization hint")
struct SSOAuthorizationHintTests {
    static let authorizeURL = "https://github.com/orgs/acme/sso?authorization_request=A5PDAZQXK7WTB3NWQGEOLKTHYJAKF"

    @Test func parsesRequiredWithOrganizationAndURL() throws {
        let hint = try #require(SSOAuthorizationHint.parse(headerValue: "required; url=\(Self.authorizeURL)"))
        #expect(hint.kind == .required)
        #expect(hint.organization == "acme")
        #expect(hint.authorizeURL?.absoluteString == Self.authorizeURL)
        #expect(hint.actionTitle == "Authorize for acme")
        #expect(hint.userMessage.contains("acme's single sign-on"))
        #expect(hint.userMessage.hasSuffix(Self.authorizeURL))
    }

    @Test func parsingIsCaseAndSpaceTolerant() throws {
        let hint = try #require(SSOAuthorizationHint.parse(headerValue: "  Required ;URL= \(Self.authorizeURL) "))
        #expect(hint.kind == .required)
        #expect(hint.organization == "acme")
    }

    @Test func parsesPartialResults() throws {
        let hint = try #require(SSOAuthorizationHint.parse(headerValue: "partial-results; organizations=21955855, 20582480"))
        #expect(hint.kind == .partialResults)
        #expect(hint.organizationIDs == ["21955855", "20582480"])
        #expect(hint.authorizeURL == nil)
        #expect(hint.actionTitle == "Authorize single sign-on")
    }

    @Test(arguments: ["", "   ", "garbage", "optional; url=https://github.com/orgs/acme/sso", ";;;"])
    func rejectsGarbage(_ value: String) {
        #expect(SSOAuthorizationHint.parse(headerValue: value) == nil)
    }

    @Test(arguments: [
        "http://github.com/orgs/acme/sso?authorization_request=x",
        "javascript:alert(1)",
        "file:///etc/passwd",
        "https://user:pass@github.com/orgs/acme/sso",
    ])
    func unsafeURLIsDropped(_ url: String) throws {
        let hint = try #require(SSOAuthorizationHint.parse(headerValue: "required; url=\(url)"))
        #expect(hint.kind == .required)
        #expect(hint.authorizeURL == nil)
        #expect(hint.organization == nil)
        #expect(!hint.userMessage.contains("http:"))
        #expect(hint.actionTitle == "Authorize single sign-on")
    }

    @Test func urlWithoutOrgsSegmentHasNoOrganization() throws {
        let hint = try #require(SSOAuthorizationHint.parse(headerValue: "required; url=https://github.com/enterprises/big/sso"))
        #expect(hint.organization == nil)
        #expect(hint.authorizeURL != nil)
    }

    @Test func userMessagesHaveNoEmDash() {
        let hints = [
            SSOAuthorizationHint(kind: .required),
            SSOAuthorizationHint(kind: .required, organization: "acme", authorizeURL: URL(string: Self.authorizeURL)),
            SSOAuthorizationHint(kind: .partialResults, organizationIDs: ["1"]),
        ]
        for hint in hints {
            #expect(!hint.userMessage.contains("\u{2014}"))
            #expect(!hint.actionTitle.contains("\u{2014}"))
        }
    }

    @Test func findRoundTripsTheUserMessage() throws {
        let original = try #require(SSOAuthorizationHint.parse(headerValue: "required; url=\(Self.authorizeURL)"))
        let found = try #require(SSOAuthorizationHint.find(in: original.userMessage))
        #expect(found.kind == .required)
        #expect(found.organization == "acme")
        #expect(found.authorizeURL == original.authorizeURL)
    }

    @Test func findSurvivesRedactionAndRepeatedRedaction() throws {
        let original = try #require(SSOAuthorizationHint.parse(headerValue: "required; url=\(Self.authorizeURL)"))
        let once = SecretRedactor.redact(original.userMessage)
        #expect(once == original.userMessage)
        let twice = SecretRedactor.redact(once)
        let found = try #require(SSOAuthorizationHint.find(in: twice))
        #expect(found.authorizeURL == original.authorizeURL)
        #expect(found.organization == "acme")
    }

    @Test func findRoundTripsPartialResultsAndURLlessRequired() throws {
        let partial = SSOAuthorizationHint(kind: .partialResults, organizationIDs: ["1"])
        #expect(SSOAuthorizationHint.find(in: SecretRedactor.redact(partial.userMessage))?.kind == .partialResults)
        let bare = SSOAuthorizationHint(kind: .required)
        let found = try #require(SSOAuthorizationHint.find(in: bare.userMessage))
        #expect(found.kind == .required)
        #expect(found.authorizeURL == nil)
    }

    @Test func findRecognizesGitHubsOwnSAMLMessage() throws {
        let found = try #require(SSOAuthorizationHint.find(
            in: "Resource protected by organization SAML enforcement. You must grant your Personal Access token access to this organization."
        ))
        #expect(found.kind == .required)
    }

    @Test func findIgnoresUnrelatedMessages() {
        #expect(SSOAuthorizationHint.find(in: "Resource not accessible by personal access token") == nil)
        #expect(SSOAuthorizationHint.find(in: "Must have admin rights https://github.com/orgs/acme/sso") == nil)
    }
}
