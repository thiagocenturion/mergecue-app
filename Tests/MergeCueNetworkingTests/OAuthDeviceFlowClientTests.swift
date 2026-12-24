import Foundation
import MergeCueCore
import Synchronization
import Testing
@testable import MergeCueNetworking

/// A clock whose `sleep` returns at once and moves `now` forward, recording every wait (deterministic polling).
final class SteppingClock: MCClock {
    private let state: Mutex<(now: Date, sleeps: [TimeInterval])>

    init(now: Date = Date(timeIntervalSince1970: 1_790_000_000)) {
        state = Mutex((now, []))
    }

    var now: Date { state.withLock { $0.now } }
    var sleeps: [TimeInterval] { state.withLock { $0.sleeps } }

    func sleep(for seconds: TimeInterval) async throws {
        try Task.checkCancellation()
        state.withLock {
            $0.sleeps.append(seconds)
            $0.now = $0.now.addingTimeInterval(seconds)
        }
    }
}

@Suite("OAuth device flow (D118)")
struct OAuthDeviceFlowClientTests {
    static let accessToken = "gho_" + String(repeating: "Zq9", count: 12)
    static let refreshToken = "ghr_" + String(repeating: "Rf7", count: 12)
    static let deviceCode = "3584d83530557fdd1f46af8289938c8ef79f9dc5"
    static let github = OAuthClientConfiguration.github(clientID: "Ov23liTestClient01")
    static let gitlab = OAuthClientConfiguration.gitlab(clientID: "a1b2c3d4e5f60718293a4b5c6d7e8f90", wantsWrites: false)

    static func deviceCodeJSON(host: String = "github.com", expiresIn: Int = 900, interval: Int = 5) -> String {
        """
        {"device_code":"\(deviceCode)","user_code":"WDJB-MJHT","verification_uri":"https://\(host)/login/device","expires_in":\(expiresIn),"interval":\(interval)}
        """
    }

    static func error(_ code: String, interval: Int? = nil, status: Int = 200) -> HTTPResponse {
        let extra = interval.map { ",\"interval\":\($0)" } ?? ""
        return StubTransport.json("{\"error\":\"\(code)\",\"error_description\":\"text from the provider \(accessToken)\"\(extra)}", status: status)
    }

    static let githubToken = StubTransport.json("{\"access_token\":\"\(accessToken)\",\"token_type\":\"bearer\",\"scope\":\"repo,read:org\"}")

    static func client(_ configuration: OAuthClientConfiguration, _ transport: StubTransport, _ clock: any MCClock) -> OAuthDeviceFlowClient {
        OAuthDeviceFlowClient(configuration: configuration, transport: transport, clock: clock)
    }

    static func authorization(clock: any MCClock, expiresIn: TimeInterval = 900, interval: TimeInterval = 5) -> DeviceAuthorization {
        DeviceAuthorization(deviceCode: deviceCode, userCode: "WDJB-MJHT", verificationURI: URL(string: "https://github.com/login/device")!,
                            expiresAt: clock.now.addingTimeInterval(expiresIn), interval: interval)
    }

    static func form(_ request: HTTPRequest) -> [String: String] {
        let text = String(decoding: request.body ?? Data(), as: UTF8.self)
        var fields: [String: String] = [:]
        for pair in text.split(separator: "&") {
            let parts = pair.split(separator: "=", maxSplits: 1).map { String($0).removingPercentEncoding ?? "" }
            fields[parts[0]] = parts.count > 1 ? parts[1] : ""
        }
        return fields
    }

    // MARK: Device code

    @Test func requestsADeviceCodeWithTheClientIDOnly() async throws {
        let clock = SteppingClock()
        let transport = StubTransport(routes: [
            .fixed("POST", "/login/device/code", response: StubTransport.json(Self.deviceCodeJSON())),
        ], baseURL: URL(string: "https://github.com")!)
        let authorization = try await Self.client(Self.github, transport, clock).requestDeviceAuthorization()
        #expect(authorization.userCode == "WDJB-MJHT")
        #expect(authorization.verificationURI.absoluteString == "https://github.com/login/device")
        #expect(authorization.expiresAt == clock.now.addingTimeInterval(900))
        #expect(authorization.interval == 5)
        let request = try #require(transport.requests.first)
        #expect(request.header("Accept") == "application/json")
        #expect(request.header("Content-Type") == "application/x-www-form-urlencoded")
        #expect(Self.form(request) == ["client_id": "Ov23liTestClient01", "scope": "repo read:org"])
        #expect(request.header("Authorization") == nil)
    }

    @Test func refusesAVerificationPageOnAnotherHost() async {
        let transport = StubTransport(routes: [
            .fixed("POST", "/login/device/code", response: StubTransport.json(Self.deviceCodeJSON(host: "github.com.evil.example"))),
        ], baseURL: URL(string: "https://github.com")!)
        await #expect(throws: DeviceFlowError.invalidResponse) {
            try await Self.client(Self.github, transport, SteppingClock()).requestDeviceAuthorization()
        }
    }

    @Test func deviceFlowDisabledIsReported() async {
        let transport = StubTransport(routes: [
            .fixed("POST", "/login/device/code", response: Self.error("device_flow_disabled")),
        ], baseURL: URL(string: "https://github.com")!)
        await #expect(throws: DeviceFlowError.deviceFlowDisabled) {
            try await Self.client(Self.github, transport, SteppingClock()).requestDeviceAuthorization()
        }
    }

    @Test func gitlabAsksForReadAPIOrAPI() {
        #expect(Self.gitlab.scopes == ["read_api"])
        #expect(OAuthClientConfiguration.gitlab(clientID: "x", wantsWrites: true).scopes == ["api"])
        #expect(Self.gitlab.deviceAuthorizationURL.absoluteString == "https://gitlab.com/oauth/authorize_device")
        #expect(Self.gitlab.tokenURL.absoluteString == "https://gitlab.com/oauth/token")
    }

    // MARK: Polling

    @Test func pendingThenSuccess() async throws {
        let clock = SteppingClock()
        let transport = StubTransport(routes: [
            .sequence("POST", "/login/oauth/access_token", responses: [
                Self.error("authorization_pending"), Self.error("authorization_pending"), Self.githubToken,
            ]),
        ], baseURL: URL(string: "https://github.com")!)
        let grant = try await Self.client(Self.github, transport, clock).pollForToken(Self.authorization(clock: clock))
        #expect(grant.credential.authorizationHeaderValue() == "Bearer \(Self.accessToken)")
        #expect(grant.credential.expiresAt == nil)
        #expect(grant.credential.refreshToken == nil)
        #expect(grant.scopes == ["repo", "read:org"])
        #expect(clock.sleeps == [5, 5, 5])
        let polls = transport.requests
        #expect(polls.count == 3)
        #expect(Self.form(polls[0]) == [
            "client_id": "Ov23liTestClient01", "device_code": Self.deviceCode,
            "grant_type": "urn:ietf:params:oauth:grant-type:device_code",
        ])
    }

    @Test func slowDownRaisesTheInterval() async throws {
        let clock = SteppingClock()
        let transport = StubTransport(routes: [
            .sequence("POST", "/login/oauth/access_token", responses: [
                Self.error("slow_down", interval: 10), Self.error("slow_down"), Self.githubToken,
            ]),
        ], baseURL: URL(string: "https://github.com")!)
        _ = try await Self.client(Self.github, transport, clock).pollForToken(Self.authorization(clock: clock))
        // 5 s, then GitHub's new interval (10), then +5 when no interval is given.
        #expect(clock.sleeps == [5, 10, 15])
    }

    @Test func expiredTokenStops() async {
        let clock = SteppingClock()
        let transport = StubTransport(routes: [
            .sequence("POST", "/login/oauth/access_token", responses: [Self.error("authorization_pending"), Self.error("expired_token")]),
        ], baseURL: URL(string: "https://github.com")!)
        await #expect(throws: DeviceFlowError.expired) {
            try await Self.client(Self.github, transport, clock).pollForToken(Self.authorization(clock: clock))
        }
    }

    @Test func stopsAtExpiryWithoutAnAnswer() async {
        let clock = SteppingClock()
        let transport = StubTransport(routes: [
            .fixed("POST", "/login/oauth/access_token", response: Self.error("authorization_pending")),
        ], baseURL: URL(string: "https://github.com")!)
        await #expect(throws: DeviceFlowError.expired) {
            try await Self.client(Self.github, transport, clock).pollForToken(Self.authorization(clock: clock, expiresIn: 12))
        }
        #expect(clock.sleeps == [5, 5, 2])
        #expect(transport.requests.count == 2)
    }

    @Test func deniedStops() async {
        let clock = SteppingClock()
        let transport = StubTransport(routes: [
            .fixed("POST", "/login/oauth/access_token", response: Self.error("access_denied")),
        ], baseURL: URL(string: "https://github.com")!)
        await #expect(throws: DeviceFlowError.denied) {
            try await Self.client(Self.github, transport, clock).pollForToken(Self.authorization(clock: clock))
        }
    }

    @Test func networkFailuresKeepPollingWithBackoff() async throws {
        let clock = SteppingClock()
        let calls = Mutex(0)
        let transport = StubTransport(routes: [
            StubTransport.Route(method: "POST", pathPattern: "/login/oauth/access_token") { _, _ in
                let n = calls.withLock { $0 += 1; return $0 }
                if n <= 2 { throw URLError(.notConnectedToInternet) }
                return Self.githubToken
            },
        ], baseURL: URL(string: "https://github.com")!)
        _ = try await Self.client(Self.github, transport, clock).pollForToken(Self.authorization(clock: clock))
        #expect(clock.sleeps == [5, 10, 20])
    }

    @Test func cancelStopsPolling() async throws {
        let clock = TestClock()
        let transport = StubTransport(routes: [
            .fixed("POST", "/login/oauth/access_token", response: Self.error("authorization_pending")),
        ], baseURL: URL(string: "https://github.com")!)
        let client = Self.client(Self.github, transport, clock)
        let authorization = Self.authorization(clock: clock)
        let task = Task { try await client.pollForToken(authorization) }
        await clock.waitForSleepers(count: 1)
        clock.advance(by: 5)
        await clock.waitForSleepers(count: 1)
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(transport.requests.count == 1)
    }

    @Test func gitlabErrorsComeWithHTTP400AndTokensExpire() async throws {
        let clock = SteppingClock()
        let transport = StubTransport(routes: [
            .sequence("POST", "/oauth/token", responses: [
                Self.error("authorization_pending", status: 400),
                StubTransport.json(#"{"access_token":"glo-access-1","token_type":"Bearer","expires_in":7200,"refresh_token":"glo-refresh-1","scope":"read_api","created_at":1790000000}"#),
            ]),
        ], baseURL: URL(string: "https://gitlab.com")!)
        let grant = try await Self.client(Self.gitlab, transport, clock).pollForToken(Self.authorization(clock: clock))
        #expect(grant.scopes == ["read_api"])
        #expect(grant.credential.refreshToken == "glo-refresh-1")
        #expect(grant.credential.expiresAt == clock.now.addingTimeInterval(7200))
    }

    // MARK: Refresh

    @Test func refreshSendsTheRefreshTokenAndNoSecret() async throws {
        let clock = SteppingClock()
        let transport = StubTransport(routes: [
            .fixed("POST", "/oauth/token", response: StubTransport.json(
                #"{"access_token":"glo-access-2","token_type":"Bearer","expires_in":7200,"refresh_token":"glo-refresh-2","scope":"read_api"}"#
            )),
        ], baseURL: URL(string: "https://gitlab.com")!)
        let old = Credential.bearer("glo-access-1", refreshToken: "glo-refresh-1", expiresAt: clock.now)
        let grant = try await Self.client(Self.gitlab, transport, clock).refresh(old)
        #expect(grant.credential == .bearer("glo-access-2", refreshToken: "glo-refresh-2", expiresAt: clock.now.addingTimeInterval(7200)))
        let request = try #require(transport.requests.first)
        #expect(Self.form(request) == [
            "client_id": Self.gitlab.clientID, "grant_type": "refresh_token", "refresh_token": "glo-refresh-1",
        ])
        #expect(request.header("Authorization") == nil)
    }

    @Test func refreshKeepsTheRefreshTokenWhenNoneIsReturned() async throws {
        let clock = SteppingClock()
        let transport = StubTransport(routes: [
            .fixed("POST", "/oauth/token", response: StubTransport.json(#"{"access_token":"a2","token_type":"bearer","expires_in":60}"#)),
        ], baseURL: URL(string: "https://gitlab.com")!)
        let grant = try await Self.client(Self.gitlab, transport, clock).refresh(.bearer("a1", refreshToken: "r1", expiresAt: clock.now))
        #expect(grant.credential.refreshToken == "r1")
    }

    @Test(arguments: [
        (400, "invalid_grant"), (200, "bad_refresh_token"), (401, "invalid_client"),
    ])
    func refusedRefreshes(status: Int, code: String) async {
        let transport = StubTransport(routes: [
            .fixed("POST", "/oauth/token", response: Self.error(code, status: status)),
        ], baseURL: URL(string: "https://gitlab.com")!)
        await #expect(throws: DeviceFlowError.refreshRejected) {
            try await Self.client(Self.gitlab, transport, SteppingClock()).refresh(.bearer("a", refreshToken: "r", expiresAt: Date()))
        }
    }

    @Test func serverErrorsOnRefreshAreTransient() async {
        let transport = StubTransport(routes: [
            .fixed("POST", "/oauth/token", response: StubTransport.text("upstream down", status: 503)),
        ], baseURL: URL(string: "https://gitlab.com")!)
        do {
            _ = try await Self.client(Self.gitlab, transport, SteppingClock()).refresh(.bearer("a", refreshToken: "r", expiresAt: Date()))
            Issue.record("expected an error")
        } catch let error as DeviceFlowError {
            #expect(error == .server(status: 503))
            #expect(error.isTransient)
        } catch {
            Issue.record("unexpected \(error)")
        }
    }

    @Test func refreshWithoutARefreshTokenIsRefusedLocally() async {
        let transport = StubTransport(baseURL: URL(string: "https://gitlab.com")!)
        await #expect(throws: DeviceFlowError.notRefreshable) {
            try await Self.client(Self.gitlab, transport, SteppingClock()).refresh(.bearer("a"))
        }
        #expect(transport.requests.isEmpty)
    }

    // MARK: Redaction

    @Test func tokensNeverAppearInDescriptionsOrErrors() async throws {
        let clock = SteppingClock()
        let token = StubTransport.json(
            "{\"access_token\":\"\(Self.accessToken)\",\"token_type\":\"bearer\",\"expires_in\":28800,\"refresh_token\":\"\(Self.refreshToken)\"}"
        )
        let transport = StubTransport(routes: [.fixed("POST", "/login/oauth/access_token", response: token)],
                                      baseURL: URL(string: "https://github.com")!)
        let authorization = Self.authorization(clock: clock)
        let grant = try await Self.client(Self.github, transport, clock).pollForToken(authorization)
        var dumped = ""
        dump(grant, to: &dumped)
        var dumpedAuthorization = ""
        dump(authorization, to: &dumpedAuthorization)
        let texts = [
            grant.description, grant.debugDescription, String(describing: grant), dumped, String(reflecting: grant.credential),
            authorization.description, String(reflecting: authorization), dumpedAuthorization,
        ]
        for text in texts {
            #expect(!text.contains(Self.accessToken))
            #expect(!text.contains(Self.refreshToken))
            #expect(!text.contains(Self.deviceCode))
        }
        #expect(authorization.description.contains("WDJB-MJHT"))

        // Provider error text (which here quotes a token) never reaches the error.
        let failing = StubTransport(routes: [.fixed("POST", "/login/oauth/access_token", response: Self.error("invalid_scope"))],
                                    baseURL: URL(string: "https://github.com")!)
        do {
            _ = try await Self.client(Self.github, failing, clock).pollForToken(authorization)
            Issue.record("expected an error")
        } catch {
            let text = "\(error) \(error.localizedDescription) \(String(reflecting: error))"
            #expect(error as? DeviceFlowError == .provider(code: "invalid_scope"))
            #expect(!text.contains(Self.accessToken))
            #expect(!text.contains("text from the provider"))
        }
    }

    @Test func oddErrorCodesAreNotEchoed() {
        #expect(OAuthDeviceFlowClient.error(forCode: "Visit evil.example now") == .invalidResponse)
        #expect(OAuthDeviceFlowClient.error(forCode: "invalid_scope") == .provider(code: "invalid_scope"))
    }

    @Test func userFacingMessagesHaveNoEmDash() {
        let all: [DeviceFlowError] = [
            .notConfigured(.github), .expired, .denied, .deviceFlowDisabled, .invalidClient, .refreshRejected, .notRefreshable,
            .invalidResponse, .server(status: 500), .network, .provider(code: "x"),
        ]
        for error in all {
            let text = error.errorDescription ?? ""
            #expect(!text.isEmpty)
            #expect(!text.contains("\u{2014}"))
        }
    }
}
