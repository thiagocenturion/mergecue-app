import Foundation
import MergeCueCore

/// Where and how one provider's OAuth app runs the device flow (RFC 8628) for a public client: a client ID only,
/// never a client secret (DECISIONS D118).
public struct OAuthClientConfiguration: Sendable, Hashable {
    public var instance: ProviderInstance
    public var clientID: String
    public var deviceAuthorizationURL: URL
    public var tokenURL: URL
    /// Requested scopes (space-joined on the wire).
    public var scopes: [String]

    public init(instance: ProviderInstance, clientID: String, deviceAuthorizationURL: URL, tokenURL: URL, scopes: [String]) {
        self.instance = instance
        self.clientID = clientID
        self.deviceAuthorizationURL = deviceAuthorizationURL
        self.tokenURL = tokenURL
        self.scopes = scopes
    }

    public var kind: ProviderKind { instance.kind }

    /// GitHub.com: `POST /login/device/code`, `POST /login/oauth/access_token`. Default scopes match the classic
    /// token MergeCue asks for (`repo read:org`).
    public static func github(clientID: String, scopes: [String] = OAuthClientConfiguration.githubScopes) -> OAuthClientConfiguration {
        OAuthClientConfiguration(
            instance: .githubCom, clientID: clientID,
            deviceAuthorizationURL: URL(staticString: "https://github.com/login/device/code"),
            tokenURL: URL(staticString: "https://github.com/login/oauth/access_token"),
            scopes: scopes
        )
    }

    /// GitLab (17.2+; GitLab.com): `POST /oauth/authorize_device`, `POST /oauth/token`. `read_api` reads; `api` is
    /// requested only when the owner wants replies and thread resolution.
    public static func gitlab(instance: ProviderInstance = .gitlabCom, clientID: String, wantsWrites: Bool) -> OAuthClientConfiguration {
        let base = instance.webURL
        return OAuthClientConfiguration(
            instance: instance, clientID: clientID,
            deviceAuthorizationURL: base.appending(path: "oauth/authorize_device"),
            tokenURL: base.appending(path: "oauth/token"),
            scopes: wantsWrites ? ["api"] : ["read_api"]
        )
    }

    public static let githubScopes = ["repo", "read:org"]
}

/// What a successful token request returned: the credential to store in the Keychain and the scopes the
/// provider says it granted (GitLab reports them here only). Redacted when printed.
public struct OAuthTokenGrant: Sendable, Hashable, CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    public var credential: Credential
    public var scopes: [String]

    public init(credential: Credential, scopes: [String]) {
        self.credential = credential
        self.scopes = scopes
    }

    public var description: String { "OAuthTokenGrant(<redacted>, scopes: \(scopes.joined(separator: " ")))" }
    public var debugDescription: String { description }
    public var customMirror: Mirror { Mirror(self, children: ["scopes": scopes], displayStyle: .struct) }
}

/// The OAuth 2.0 Device Authorization Grant (RFC 8628) and refresh (RFC 6749 §6) for GitHub and GitLab.
///
/// - Requests are `application/x-www-form-urlencoded` with `Accept: application/json` (GitHub answers form-encoded
///   otherwise). GitHub reports polling errors with HTTP 200, GitLab with 400: both are read from the JSON body.
/// - Polling waits `interval` before every request; `slow_down` adds 5 s (or takes the provider's new interval if
///   larger); network failures and 5xx double the interval (max 60 s) and keep polling until `expiresAt`.
/// - Errors are `DeviceFlowError` (never a response body, never token material) or `CancellationError`.
public struct OAuthDeviceFlowClient: Sendable {
    public let configuration: OAuthClientConfiguration
    private let transport: any HTTPTransport
    private let clock: any MCClock

    public static let grantTypeDeviceCode = "urn:ietf:params:oauth:grant-type:device_code"
    /// Longest wait between two polls.
    public static let maxInterval: TimeInterval = 60

    public init(configuration: OAuthClientConfiguration, transport: any HTTPTransport, clock: any MCClock = SystemClock()) {
        self.configuration = configuration
        self.transport = transport
        self.clock = clock
    }

    // MARK: Device authorization

    /// Step 1: asks for a device code and a user code. The verification page must be https on the provider's host.
    public func requestDeviceAuthorization() async throws -> DeviceAuthorization {
        var fields = [("client_id", configuration.clientID)]
        if !configuration.scopes.isEmpty {
            fields.append(("scope", configuration.scopes.joined(separator: " ")))
        }
        let response = try await post(configuration.deviceAuthorizationURL, fields: fields)
        let body = try Self.decode(DeviceCodeBody.self, from: response)
        if let code = body.error {
            throw Self.error(forCode: code)
        }
        guard (200..<300).contains(response.status) else { throw DeviceFlowError.server(status: response.status) }
        guard let deviceCode = body.deviceCode, !deviceCode.isEmpty,
              let userCode = body.userCode?.trimmingCharacters(in: .whitespacesAndNewlines), !userCode.isEmpty, userCode.count <= 32,
              let verification = body.verificationURI.flatMap(URL.init(string:)), isProviderPage(verification)
        else { throw DeviceFlowError.invalidResponse }
        let complete = body.verificationURIComplete.flatMap(URL.init(string:)).flatMap { isProviderPage($0) ? $0 : nil }
        let lifetime = body.expiresIn.map { max(1, $0) } ?? 900
        return DeviceAuthorization(
            deviceCode: deviceCode, userCode: userCode, verificationURI: verification, verificationURIComplete: complete,
            expiresAt: clock.now.addingTimeInterval(lifetime),
            interval: Self.clampInterval(body.interval ?? 5)
        )
    }

    // MARK: Polling

    /// Step 3: polls the token endpoint until the owner approves, denies or the code expires. Cancel the calling task
    /// to stop (throws `CancellationError`).
    public func pollForToken(_ authorization: DeviceAuthorization) async throws -> OAuthTokenGrant {
        var interval = Self.clampInterval(authorization.interval)
        while true {
            if clock.now >= authorization.expiresAt { throw DeviceFlowError.expired }
            try await clock.sleep(for: min(interval, max(0, authorization.expiresAt.timeIntervalSince(clock.now))))
            try Task.checkCancellation()
            if clock.now >= authorization.expiresAt { throw DeviceFlowError.expired }
            let response: HTTPResponse
            do {
                response = try await post(configuration.tokenURL, fields: [
                    ("client_id", configuration.clientID),
                    ("device_code", authorization.deviceCode),
                    ("grant_type", Self.grantTypeDeviceCode),
                ])
            } catch DeviceFlowError.network {
                interval = min(interval * 2, Self.maxInterval)
                continue
            }
            let body: TokenBody
            do {
                body = try Self.decode(TokenBody.self, from: response)
            } catch {
                if response.status >= 500 || response.status == 429 {
                    interval = min(interval * 2, Self.maxInterval)
                    continue
                }
                throw error
            }
            if let code = body.error {
                switch code {
                case "authorization_pending":
                    continue
                case "slow_down":
                    interval = Self.clampInterval(max(interval + 5, body.interval ?? 0))
                    continue
                default:
                    throw Self.error(forCode: code)
                }
            }
            guard (200..<300).contains(response.status) else {
                if response.status >= 500 || response.status == 429 {
                    interval = min(interval * 2, Self.maxInterval)
                    continue
                }
                throw DeviceFlowError.server(status: response.status)
            }
            return try grant(from: body, previousRefreshToken: nil)
        }
    }

    // MARK: Refresh

    /// Exchanges the credential's refresh token for a new access token (and, usually, a new refresh token: both
    /// providers rotate them, so the old pair stops working). Device-flow tokens need no client secret.
    public func refresh(_ credential: Credential) async throws -> OAuthTokenGrant {
        guard let refreshToken = credential.refreshToken, !refreshToken.isEmpty else { throw DeviceFlowError.notRefreshable }
        let response = try await post(configuration.tokenURL, fields: [
            ("client_id", configuration.clientID),
            ("grant_type", "refresh_token"),
            ("refresh_token", refreshToken),
        ])
        let body: TokenBody
        do {
            body = try Self.decode(TokenBody.self, from: response)
        } catch {
            if !(200..<300).contains(response.status) { throw DeviceFlowError.server(status: response.status) }
            throw error
        }
        if let code = body.error {
            switch code {
            case "invalid_grant", "bad_refresh_token", "unauthorized_client", "invalid_client", "incorrect_client_credentials",
                 "invalid_request", "invalid_token":
                throw DeviceFlowError.refreshRejected
            default:
                throw Self.error(forCode: code)
            }
        }
        guard (200..<300).contains(response.status) else {
            throw response.status == 401 || response.status == 400 ? DeviceFlowError.refreshRejected : DeviceFlowError.server(status: response.status)
        }
        return try grant(from: body, previousRefreshToken: refreshToken)
    }

    // MARK: Helpers

    private func grant(from body: TokenBody, previousRefreshToken: String?) throws -> OAuthTokenGrant {
        guard let access = body.accessToken, !access.isEmpty else { throw DeviceFlowError.invalidResponse }
        if let type = body.tokenType, type.lowercased() != "bearer" { throw DeviceFlowError.invalidResponse }
        let refresh = body.refreshToken.flatMap { $0.isEmpty ? nil : $0 } ?? previousRefreshToken
        let expiresAt = body.expiresIn.flatMap { $0 > 0 ? clock.now.addingTimeInterval($0) : nil }
        let scopes = (body.scope ?? "")
            .split(whereSeparator: { $0 == " " || $0 == "," })
            .map(String.init)
        return OAuthTokenGrant(credential: .bearer(access, refreshToken: refresh, expiresAt: expiresAt), scopes: scopes)
    }

    /// https on the configured provider's host (a response can't send the owner to another site).
    private func isProviderPage(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == "https", let host = url.host(percentEncoded: false)?.lowercased() else { return false }
        return host == configuration.instance.webURL.host(percentEncoded: false)?.lowercased()
    }

    private func post(_ url: URL, fields: [(String, String)]) async throws -> HTTPResponse {
        let request = HTTPRequest(
            method: "POST", url: url,
            headers: ["Accept": "application/json", "Content-Type": "application/x-www-form-urlencoded"],
            body: Data(Self.formEncode(fields).utf8)
        )
        do {
            return try await transport.send(request)
        } catch {
            if isCancellation(error) || Task.isCancelled { throw CancellationError() }
            // Never surface the underlying error: its text could echo the request.
            throw DeviceFlowError.network
        }
    }

    static func formEncode(_ fields: [(String, String)]) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return fields.map { name, value in
            "\(name.addingPercentEncoding(withAllowedCharacters: allowed) ?? "")=\(value.addingPercentEncoding(withAllowedCharacters: allowed) ?? "")"
        }.joined(separator: "&")
    }

    static func clampInterval(_ seconds: TimeInterval) -> TimeInterval {
        guard seconds.isFinite else { return 5 }
        return min(max(seconds, 1), maxInterval)
    }

    private static func decode<T: Decodable>(_ type: T.Type, from response: HTTPResponse) throws -> T {
        do {
            return try JSONDecoder().decode(T.self, from: response.body)
        } catch {
            if response.status >= 400 { throw DeviceFlowError.server(status: response.status) }
            throw DeviceFlowError.invalidResponse
        }
    }

    static func error(forCode code: String) -> DeviceFlowError {
        switch code {
        case "expired_token": .expired
        case "access_denied": .denied
        case "device_flow_disabled": .deviceFlowDisabled
        case "incorrect_client_credentials", "invalid_client", "unauthorized_client": .invalidClient
        case "authorization_pending", "slow_down": .invalidResponse
        default:
            // Keep only a short, plain code; anything else could be provider-controlled text.
            code.count <= 40 && code.allSatisfy({ $0 == "_" || ("a"..."z").contains($0) }) ? .provider(code: code) : .invalidResponse
        }
    }

    private struct DeviceCodeBody: Decodable {
        var deviceCode: String?
        var userCode: String?
        var verificationURI: String?
        var verificationURIComplete: String?
        var expiresIn: TimeInterval?
        var interval: TimeInterval?
        var error: String?

        enum CodingKeys: String, CodingKey {
            case deviceCode = "device_code", userCode = "user_code", verificationURI = "verification_uri"
            case verificationURIComplete = "verification_uri_complete", expiresIn = "expires_in", interval, error
        }
    }

    private struct TokenBody: Decodable {
        var accessToken: String?
        var tokenType: String?
        var refreshToken: String?
        var expiresIn: TimeInterval?
        var scope: String?
        var interval: TimeInterval?
        var error: String?

        enum CodingKeys: String, CodingKey {
            case accessToken = "access_token", tokenType = "token_type", refreshToken = "refresh_token"
            case expiresIn = "expires_in", scope, interval, error
        }
    }
}
