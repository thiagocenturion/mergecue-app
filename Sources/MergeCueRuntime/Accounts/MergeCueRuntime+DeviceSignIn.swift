import Foundation
import MergeCueCore
import MergeCueEngine
import MergeCueNetworking

/// A browser sign-in in progress: what the owner sees (user code, verification page, expiry) and what MergeCue
/// polls with. The device code inside stays in the app process and is redacted when printed (D118).
public struct DeviceSignInSession: Sendable, Hashable, CustomStringConvertible {
    public let configuration: OAuthClientConfiguration
    public let authorization: DeviceAuthorization

    public init(configuration: OAuthClientConfiguration, authorization: DeviceAuthorization) {
        self.configuration = configuration
        self.authorization = authorization
    }

    public var kind: ProviderKind { configuration.kind }
    public var instance: ProviderInstance { configuration.instance }
    public var userCode: String { authorization.userCode }
    public var verificationURI: URL { authorization.verificationURI }
    public var expiresAt: Date { authorization.expiresAt }
    public var scopes: [String] { configuration.scopes }

    public var description: String {
        "DeviceSignInSession(\(kind.rawValue), userCode: \(userCode), deviceCode: <redacted>)"
    }
}

extension MergeCueRuntime {
    /// Whether "Sign in with GitHub/GitLab" can be offered for `instance`: live mode, a configured client ID, and
    /// the hosted service (GitHub.com, GitLab.com).
    public func isBrowserSignInAvailable(for instance: ProviderInstance) -> Bool {
        mode == .live && options.oauthClientIDs.configuration(for: instance) != nil
    }

    /// Step 1 of browser sign-in: asks the provider for a code to show the owner. Nothing is opened in the browser
    /// here; the UI opens the verification page only when the owner clicks.
    public func beginDeviceSignIn(instance: ProviderInstance, wantsWrites: Bool = false) async throws -> DeviceSignInSession {
        guard mode == .live else {
            throw RuntimeError.failed("Demo mode doesn't contact real providers. Switch off Demo mode in Settings › General to sign in.")
        }
        guard let configuration = options.oauthClientIDs.configuration(for: instance, wantsWrites: wantsWrites) else {
            throw DeviceFlowError.notConfigured(instance.kind)
        }
        let client = OAuthDeviceFlowClient(configuration: configuration, transport: providers.authTransport(for: instance),
                                           clock: options.clock)
        let authorization = try await client.requestDeviceAuthorization()
        return DeviceSignInSession(configuration: configuration, authorization: authorization)
    }

    /// Step 2: waits for the owner to approve in the browser (polling as the provider asks), then connects the
    /// account exactly like a pasted token: identity check, credential to the Keychain first, writes off for a new
    /// account. Cancel the calling task to stop waiting.
    @discardableResult
    public func completeDeviceSignIn(_ session: DeviceSignInSession, label: String? = nil) async throws -> Account {
        let client = OAuthDeviceFlowClient(configuration: session.configuration,
                                           transport: providers.authTransport(for: session.instance), clock: options.clock)
        let grant = try await client.pollForToken(session.authorization)
        try Task.checkCancellation()
        let account = try await engine.connectAccount(AccountConnectionRequest(
            instance: session.instance, method: .oauthDeviceFlow, credential: grant.credential, label: label,
            issuedScopes: grant.scopes
        ))
        await tokenRefresher.forget(account.id)
        return account
    }

    /// Checks every OAuth sign-in now and renews the ones about to expire (also runs at start, on wake and on a
    /// timer).
    public func renewExpiringSignIns() async {
        await tokenRefresher.refreshDue()
    }
}
