import Foundation
import MergeCueCore
import MergeCueRuntime
import Testing
@testable import MergeCueUI

/// AM4: Settings › Accounts says what each token can do, from the scopes MergeCue already probes, and disables the
/// writes switch when the token can't write. Manifests come from the real `WriteCapabilityPolicy`.
@Suite("Account write access")
struct AccountWriteAccessTests {
    static let at = Date(timeIntervalSince1970: 1_767_225_600)

    static func state(_ kind: ProviderKind, scopes: [String], writes: Bool, denied: [Capability: String]? = nil) -> AccountState {
        let account = Account(
            id: AccountKey(kind: kind, host: ProviderInstance.default(for: kind).host, remoteUserID: "1"),
            instance: ProviderInstance.default(for: kind), username: "me", authMethod: .personalAccessToken,
            grantedScopes: scopes, writesEnabled: writes, connectedAt: at, deniedWrites: denied
        )
        let manifest = account.applyingLearnedDenials(to: WriteCapabilityPolicy.manifest(for: account))
        return AccountState(account: account, status: AccountSyncStatus(account: account.id), capabilities: manifest)
    }

    @Test("Read-only tokens can't write and disable the switch, per provider")
    func readOnlyTokens() {
        let cases: [(ProviderKind, [String], String)] = [
            (.gitlab, ["read_api"], "api"),
            (.bitbucketCloud, ["read:pullrequest:bitbucket", "read:repository:bitbucket"], "write:pullrequest:bitbucket"),
            (.github, ["read:org"], "repo"),
        ]
        for (kind, scopes, missing) in cases {
            for writes in [false, true] {
                let access = AccountWriteAccess.of(Self.state(kind, scopes: scopes, writes: writes))
                #expect(access == .tokenCannotWrite(missing: missing), "\(kind) \(writes)")
                #expect(access.disablesSwitch)
                let summary = access.summary(provider: kind)
                #expect(summary.contains("Read-only token") && summary.contains(kind.displayName))
                #expect(!summary.contains("\u{2014}"))
            }
        }
    }

    @Test("Write tokens: off, then in the app")
    func writeTokens() {
        let cases: [(ProviderKind, [String])] = [
            (.github, ["repo", "read:org"]), (.gitlab, ["api"]), (.bitbucketCloud, ["write:pullrequest:bitbucket"]),
        ]
        for (kind, scopes) in cases {
            #expect(AccountWriteAccess.of(Self.state(kind, scopes: scopes, writes: false)) == .off)
            let on = AccountWriteAccess.of(Self.state(kind, scopes: scopes, writes: true))
            #expect(on == .inApp || { if case .unknown = on { true } else { false } }(), "\(kind)")
            #expect(!on.disablesSwitch)
        }
    }

    @Test("GitHub fine-grained: unknown until a refusal is learned, then read-only")
    func fineGrainedLearnsDenial() {
        let unknown = AccountWriteAccess.of(Self.state(.github, scopes: [], writes: true))
        guard case .unknown = unknown else {
            Issue.record("expected unknown, got \(unknown)")
            return
        }
        #expect(!unknown.disablesSwitch)
        let all: [Capability: String] = [.createReply: "Pull requests: Read and write", .resolveThread: "Pull requests: Read and write",
                                         .approve: "Pull requests: Read and write"]
        let learned = Self.state(.github, scopes: [], writes: true, denied: all)
        #expect(AccountWriteAccess.of(learned) == .tokenCannotWrite(missing: "Pull requests: Read and write"))
        // One learned denial routes that action to the browser even while the others still try.
        let approveOnly = Self.state(.github, scopes: [], writes: true, denied: [.approve: "Pull requests: Read and write"])
        #expect(!approveOnly.capabilities.support(for: .approve).isUsable)
        #expect(approveOnly.capabilities.support(for: .createReply).isUsable)
    }

    @Test("Token abilities list reads, checks and writes")
    func abilities() {
        let readOnly = AccountTokenAbility.abilities(of: Self.state(.gitlab, scopes: ["read_api"], writes: false))
        #expect(readOnly.map(\.title) == ["Read merge requests", "Read checks and CI logs", "Reply and resolve threads", "Approve"])
        #expect(readOnly.map(\.isAvailable) == [true, true, false, false])
        #expect(readOnly[2].detail.contains("api"))
        let write = AccountTokenAbility.abilities(of: Self.state(.gitlab, scopes: ["api"], writes: true))
        #expect(write.allSatisfy { $0.isAvailable })
    }

    @Test("Bot tokens are explained without an em dash")
    func botWarning() {
        for kind in ProviderKind.allCases {
            let text = AccountBotWarning.text(kind)
            #expect(text.contains("Use a personal token"))
            #expect(!text.contains("\u{2014}"))
        }
        #expect(AccountBotWarning.text(.github).hasPrefix("This is a bot or machine account, not you."))
        #expect(AccountBotWarning.text(.gitlab).hasPrefix("This is a group or project access token, not you."))
        #expect(AccountBotWarning.text(.bitbucketCloud).hasPrefix("This is a workspace or repository token, not you."))
        #expect(!AccountBotWarning.text(.github).contains("token, not you"), "GitHub has no group or project tokens")
        #expect(AccountBotWarning.text(.gitlab).contains("merge requests"))
    }

    @Test("GitHub read-only token link asks for read permissions only")
    func githubReadOnlyLink() {
        let url = ConnectGuide.githubReadOnlyTokenPage.absoluteString
        #expect(url.hasPrefix("https://github.com/settings/personal-access-tokens/new"))
        #expect(url.contains("pull_requests=read"))
        #expect(!url.contains("write"))
    }

    @Test("SSO hint in a sync message offers Authorize for the organization")
    func ssoHint() throws {
        let url = try #require(URL(string: "https://github.com/orgs/acme/sso?authorization_request=AbC123"))
        let message = SSOAuthorizationHint(kind: .required, organization: "acme", authorizeURL: url).userMessage
        let state = AccountSyncState(providerError: .forbidden(missingScope: nil, message: message), now: Self.at)
        guard case .permissionDenied(let stored) = state else {
            Issue.record("expected permissionDenied")
            return
        }
        let hint = try #require(SSOAuthorizationHint.find(in: stored))
        #expect(hint.actionTitle == "Authorize for acme")
        #expect(hint.authorizeURL == url)
    }
}
