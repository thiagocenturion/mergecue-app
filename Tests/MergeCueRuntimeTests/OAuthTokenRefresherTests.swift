import Foundation
import MergeCueCore
import MergeCueNetworking
import Synchronization
import Testing
@testable import MergeCueRuntime

@Suite("OAuth sign-in renewal (D118)")
struct OAuthTokenRefresherTests {
    static let clientIDs = OAuthClientIDs(github: "Ov23liTestClient01", gitlab: "a1b2c3d4e5f60718293a4b5c6d7e8f90")
    static let now = Date(timeIntervalSince1970: 1_790_000_000)

    struct FixedClock: MCClock {
        var now: Date
        func sleep(for seconds: TimeInterval) async throws { try Task.checkCancellation() }
    }

    final class Counter: Sendable {
        private let value = Mutex(0)
        func increment() { value.withLock { $0 += 1 } }
        var count: Int { value.withLock { $0 } }
    }

    static func account(_ method: AuthMethod = .oauthDeviceFlow, instance: ProviderInstance = .gitlabCom, id: String = "42") -> Account {
        Account(id: AccountKey(instance: instance, remoteUserID: id), instance: instance, username: "mona", authMethod: method,
                connectedAt: now)
    }

    static func refresher(
        accounts: [Account], credentials: InMemoryCredentialStore, transport: StubTransport, clientIDs: OAuthClientIDs = clientIDs,
        renewed: Counter = Counter(), now: Date = now
    ) -> OAuthTokenRefresher {
        OAuthTokenRefresher(
            accounts: { accounts }, credentials: credentials, clientIDs: clientIDs, transport: { _ in transport },
            clock: FixedClock(now: now), onRenewed: { renewed.increment() }
        )
    }

    static let renewedBody = StubTransport.json(
        #"{"access_token":"glo-access-2","token_type":"Bearer","expires_in":7200,"refresh_token":"glo-refresh-2","scope":"read_api"}"#
    )

    @Test func renewsATokenAboutToExpireAndSavesTheNewPair() async throws {
        let account = Self.account()
        let store = InMemoryCredentialStore()
        try store.save(.bearer("glo-access-1", refreshToken: "glo-refresh-1", expiresAt: Self.now.addingTimeInterval(300)), for: account.id)
        let transport = StubTransport(routes: [.fixed("POST", "/oauth/token", response: Self.renewedBody)], baseURL: URL(string: "https://gitlab.com")!)
        let renewed = Counter()
        let refresher = Self.refresher(accounts: [account], credentials: store, transport: transport, renewed: renewed)

        let next = await refresher.refreshDue()
        let saved = try #require(try store.load(for: account.id))
        #expect(saved == .bearer("glo-access-2", refreshToken: "glo-refresh-2", expiresAt: Self.now.addingTimeInterval(7200)))
        #expect(renewed.count == 1)
        #expect(await refresher.lastRenewed == [account.id])
        #expect(next == Self.now.addingTimeInterval(7200 - 600))
        let body = String(decoding: transport.requests.first?.body ?? Data(), as: UTF8.self)
        #expect(body.contains("grant_type=refresh_token"))
        #expect(!body.contains("client_secret"))

        // Not due again: no second request.
        await refresher.refreshDue()
        #expect(transport.requests.count == 1)
    }

    @Test func leavesTokensThatAreNotDue() async throws {
        let account = Self.account()
        let store = InMemoryCredentialStore()
        try store.save(.bearer("a", refreshToken: "r", expiresAt: Self.now.addingTimeInterval(7000)), for: account.id)
        let transport = StubTransport(baseURL: URL(string: "https://gitlab.com")!)
        let next = await Self.refresher(accounts: [account], credentials: store, transport: transport).refreshDue()
        #expect(transport.requests.isEmpty)
        #expect(next == Self.now.addingTimeInterval(7000 - 600))
    }

    @Test func ignoresTokensAndNonExpiringSignIns() async throws {
        let pat = Self.account(.personalAccessToken, id: "1")
        let github = Self.account(instance: .githubCom, id: "2")
        let store = InMemoryCredentialStore()
        try store.save(.bearer("glpat-x", refreshToken: "r", expiresAt: Self.now), for: pat.id)
        try store.save(.bearer("gho_x"), for: github.id)
        let transport = StubTransport(baseURL: URL(string: "https://gitlab.com")!)
        let next = await Self.refresher(accounts: [pat, github], credentials: store, transport: transport).refreshDue()
        #expect(transport.requests.isEmpty)
        #expect(next == nil)
    }

    @Test func aRefusedRenewalIsNotRetriedAndKeepsTheCredential() async throws {
        let account = Self.account()
        let store = InMemoryCredentialStore()
        let old = Credential.bearer("glo-access-1", refreshToken: "glo-refresh-1", expiresAt: Self.now.addingTimeInterval(-60))
        try store.save(old, for: account.id)
        let transport = StubTransport(routes: [
            .fixed("POST", "/oauth/token", response: StubTransport.json(#"{"error":"invalid_grant"}"#, status: 400)),
        ], baseURL: URL(string: "https://gitlab.com")!)
        let renewed = Counter()
        let refresher = Self.refresher(accounts: [account], credentials: store, transport: transport, renewed: renewed)
        await refresher.refreshDue()
        await refresher.refreshDue()
        #expect(transport.requests.count == 1)
        #expect(try store.load(for: account.id) == old)
        #expect(renewed.count == 0)
        // A new sign-in (forget) makes it eligible again.
        await refresher.forget(account.id)
        await refresher.refreshDue()
        #expect(transport.requests.count == 2)
    }

    @Test func networkFailuresRetryLater() async throws {
        let account = Self.account()
        let store = InMemoryCredentialStore()
        try store.save(.bearer("a", refreshToken: "r", expiresAt: Self.now), for: account.id)
        let transport = StubTransport(routes: [.failing("POST", "/oauth/token", error: URLError(.timedOut))],
                                      baseURL: URL(string: "https://gitlab.com")!)
        let refresher = Self.refresher(accounts: [account], credentials: store, transport: transport)
        let next = await refresher.refreshDue()
        #expect(next == Self.now.addingTimeInterval(60))
        await refresher.refreshDue()
        #expect(transport.requests.count == 1) // waits for the retry time
    }

    @Test func concurrentChecksRenewOnce() async throws {
        let account = Self.account()
        let store = InMemoryCredentialStore()
        try store.save(.bearer("a", refreshToken: "r", expiresAt: Self.now), for: account.id)
        let transport = StubTransport(routes: [.fixed("POST", "/oauth/token", response: Self.renewedBody)], baseURL: URL(string: "https://gitlab.com")!)
        let refresher = Self.refresher(accounts: [account], credentials: store, transport: transport)
        async let first = refresher.refreshDue()
        async let second = refresher.refreshDue()
        _ = await (first, second)
        #expect(transport.requests.count == 1)
    }

    @Test func nothingHappensWithoutClientIDs() async throws {
        let account = Self.account()
        let store = InMemoryCredentialStore()
        try store.save(.bearer("a", refreshToken: "r", expiresAt: Self.now), for: account.id)
        let transport = StubTransport(baseURL: URL(string: "https://gitlab.com")!)
        await Self.refresher(accounts: [account], credentials: store, transport: transport, clientIDs: OAuthClientIDs()).refreshDue()
        #expect(transport.requests.isEmpty)
    }

    // MARK: The account changes while the provider answers (S3-L1)

    /// A provider that answers a renewal with `response` after `meanwhile` ran, i.e. while the request is in flight.
    static func transport(_ response: HTTPResponse, meanwhile: @escaping @Sendable () throws -> Void) -> StubTransport {
        StubTransport(routes: [.init(method: "POST", pathPattern: "/oauth/token", handler: { _, _ in
            try meanwhile()
            return response
        })], baseURL: URL(string: "https://gitlab.com")!)
    }

    @Test func aDisconnectDuringARenewalLeavesNoTokenBehind() async throws {
        let account = Self.account()
        let store = InMemoryCredentialStore()
        try store.save(.bearer("glo-access-1", refreshToken: "glo-refresh-1", expiresAt: Self.now), for: account.id)
        let renewed = Counter()
        let transport = Self.transport(Self.renewedBody) { try store.delete(for: account.id) }
        let refresher = Self.refresher(accounts: [account], credentials: store, transport: transport, renewed: renewed)
        await refresher.refreshDue()
        #expect(transport.requests.count == 1)
        let left = try store.load(for: account.id)
        #expect(left == nil)
        #expect(renewed.count == 0)
        #expect(await refresher.lastRenewed.isEmpty)
    }

    @Test func anAccountRemovedDuringARenewalGetsNoToken() async throws {
        let account = Self.account()
        let store = InMemoryCredentialStore()
        let old = Credential.bearer("glo-access-1", refreshToken: "glo-refresh-1", expiresAt: Self.now)
        try store.save(old, for: account.id)
        let connected = Mutex([account])
        let transport = Self.transport(Self.renewedBody) { connected.withLock { $0 = [] } }
        let refresher = OAuthTokenRefresher(
            accounts: { connected.withLock { $0 } }, credentials: store, clientIDs: Self.clientIDs, transport: { _ in transport },
            clock: FixedClock(now: Self.now), onRenewed: {}
        )
        await refresher.refreshDue()
        #expect(try store.load(for: account.id) == old)
    }

    /// Both answers, a new pair and a refusal, are about the old sign-in: the new one stays and is renewed when due.
    @Test(arguments: [renewedBody, StubTransport.json(#"{"error":"invalid_grant"}"#, status: 400)])
    func aNewSignInDuringARenewalWins(answer: HTTPResponse) async throws {
        let account = Self.account()
        let store = InMemoryCredentialStore()
        try store.save(.bearer("glo-access-1", refreshToken: "glo-refresh-1", expiresAt: Self.now), for: account.id)
        let newer = Credential.bearer("glo-access-9", refreshToken: "glo-refresh-9", expiresAt: Self.now.addingTimeInterval(60))
        let calls = Counter()
        let transport = Self.transport(answer) {
            calls.increment()
            if calls.count == 1 { try store.save(newer, for: account.id) }
        }
        let refresher = Self.refresher(accounts: [account], credentials: store, transport: transport)
        await refresher.refreshDue()
        #expect(try store.load(for: account.id) == newer)
        await refresher.refreshDue()
        #expect(transport.requests.count == 2)
        let body = String(decoding: transport.requests.last?.body ?? Data(), as: UTF8.self)
        #expect(body.contains("glo-refresh-9"))
    }

    // MARK: Client IDs

    @Test func clientIDsAreValidated() {
        #expect(OAuthClientIDs(github: "", gitlab: nil).isEmpty)
        #expect(OAuthClientIDs(github: "$(MC_GITHUB_OAUTH_CLIENT_ID)").isEmpty)
        #expect(OAuthClientIDs(github: "short").isEmpty)
        #expect(OAuthClientIDs(github: "Ov23li ab\"cdef").isEmpty)
        #expect(OAuthClientIDs(github: " Ov23liAbCdEf0123 ").github == "Ov23liAbCdEf0123")
        #expect(OAuthClientIDs(github: "Iv1.0123456789abcdef").github == "Iv1.0123456789abcdef")
    }

    @Test func browserSignInOnlyOnHostedServices() {
        let ids = Self.clientIDs
        #expect(ids.configuration(for: .githubCom) != nil)
        #expect(ids.configuration(for: .gitlabCom)?.scopes == ["read_api"])
        #expect(ids.configuration(for: .gitlabCom, wantsWrites: true)?.scopes == ["api"])
        let selfManaged = ProviderInstance(kind: .gitlab, webURL: URL(string: "https://gitlab.example.com")!,
                                           apiURL: URL(string: "https://gitlab.example.com/api/v4")!)
        #expect(ids.configuration(for: selfManaged) == nil)
        #expect(ids.configuration(for: .bitbucketCloud) == nil)
        #expect(OAuthClientIDs(gitlab: ids.gitlab).configuration(for: .githubCom) == nil)
    }
}
