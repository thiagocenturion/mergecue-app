import Foundation

/// The provider's answer to an OAuth 2.0 Device Authorization request (RFC 8628 §3.2): the code the owner types in
/// the browser and the opaque device code MergeCue polls with (DECISIONS D118).
///
/// - Important: `deviceCode` lets whoever holds it collect the access token once the owner approves, so it is
///   treated like a secret: `description`, `debugDescription` and the reflection mirror never show it, and it never
///   leaves the app process (the UI only gets the user code and the verification page).
public struct DeviceAuthorization: Sendable, Hashable, CustomStringConvertible, CustomDebugStringConvertible,
    CustomReflectable
{
    /// Polled with; never shown, logged or persisted.
    public var deviceCode: String
    /// Shown big to the owner (`WDJB-MJHT`). Not a secret: it only works together with the owner's browser session.
    public var userCode: String
    /// The page where the owner enters `userCode` (`https://github.com/login/device`).
    public var verificationURI: URL
    /// The same page with the code filled in, when the provider offers one (GitLab).
    public var verificationURIComplete: URL?
    /// When the codes stop working.
    public var expiresAt: Date
    /// Minimum seconds between token requests (raised by `slow_down`).
    public var interval: TimeInterval

    public init(deviceCode: String, userCode: String, verificationURI: URL, verificationURIComplete: URL? = nil,
                expiresAt: Date, interval: TimeInterval) {
        self.deviceCode = deviceCode
        self.userCode = userCode
        self.verificationURI = verificationURI
        self.verificationURIComplete = verificationURIComplete
        self.expiresAt = expiresAt
        self.interval = interval
    }

    public var description: String {
        "DeviceAuthorization(userCode: \(userCode), verificationURI: \(verificationURI.absoluteString), deviceCode: <redacted>)"
    }
    public var debugDescription: String { description }
    public var customMirror: Mirror {
        Mirror(self, children: ["userCode": userCode, "verificationURI": verificationURI, "deviceCode": "<redacted>"])
    }
}

/// Why browser sign-in (OAuth device flow) or a token refresh did not produce a credential. Messages are
/// user-facing, never contain token material and never quote provider response bodies.
public enum DeviceFlowError: Error, Sendable, Hashable, LocalizedError {
    /// No client ID is configured for this provider (the browser option is hidden then).
    case notConfigured(ProviderKind)
    /// The code expired before the owner approved it (`expired_token`, or `expires_in` passed).
    case expired
    /// The owner clicked Cancel on the provider's page (`access_denied`).
    case denied
    /// The OAuth app does not have the device flow turned on (GitHub `device_flow_disabled`).
    case deviceFlowDisabled
    /// The provider does not know the client ID or refuses it for this grant.
    case invalidClient
    /// The refresh token was refused (revoked, expired or already used): the owner signs in again.
    case refreshRejected
    /// The credential has no refresh token, so it cannot be renewed.
    case notRefreshable
    /// The provider answered something that is not a device-flow response.
    case invalidResponse
    /// An HTTP error without a recognised OAuth error code.
    case server(status: Int)
    /// The network failed (offline, timeout).
    case network
    /// Another OAuth error code (`invalid_scope`, …); only codes made of `[a-z_]` are kept.
    case provider(code: String)

    public var errorDescription: String? {
        switch self {
        case .notConfigured(let kind):
            "Signing in with the browser isn't set up for \(kind.displayName) in this build. Use another way to connect."
        case .expired:
            "The sign-in code expired before it was approved. Start again to get a new code."
        case .denied:
            "Sign-in was cancelled in the browser. Nothing was connected."
        case .deviceFlowDisabled:
            "This build's OAuth app doesn't allow device sign-in yet. Use another way to connect."
        case .invalidClient:
            "The provider didn't accept this build's OAuth app. Use another way to connect."
        case .refreshRejected:
            "The sign-in can't be renewed anymore. Reconnect the account."
        case .notRefreshable:
            "This sign-in can't be renewed. Reconnect the account."
        case .invalidResponse:
            "The provider sent an unexpected answer. Try again in a moment."
        case .server(let status):
            "The provider answered with HTTP \(status). Try again in a moment."
        case .network:
            "The provider couldn't be reached. Check the connection and try again."
        case .provider(let code):
            "The provider refused the sign-in (\(code)). Use another way to connect."
        }
    }

    /// Worth retrying later without the owner (network, server errors). Refusals are not.
    public var isTransient: Bool {
        switch self {
        case .network, .invalidResponse: true
        case .server(let status): status >= 500 || status == 429
        default: false
        }
    }
}
