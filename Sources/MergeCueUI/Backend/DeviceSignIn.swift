import Foundation
import MergeCueCore

/// Input of "Sign in with GitHub/GitLab" (OAuth device flow, D118).
public nonisolated struct DeviceSignInRequest: Sendable, Hashable {
    public var kind: ProviderKind
    public var instance: ProviderInstance
    /// GitLab: ask for `api` (replies, thread resolution) instead of `read_api`.
    public var wantsWrites: Bool

    public init(kind: ProviderKind, instance: ProviderInstance? = nil, wantsWrites: Bool = false) {
        self.kind = kind
        self.instance = instance ?? kind.defaultInstance
        self.wantsWrites = wantsWrites
    }
}

/// What the device-code step shows: the code to type, the page to type it on, and when it expires. The device
/// code itself stays in the backend (`id` names the pending sign-in).
public nonisolated struct DeviceSignInPrompt: Sendable, Hashable, Identifiable {
    public var id: String
    public var kind: ProviderKind
    public var userCode: String
    public var verificationURL: URL
    public var expiresAt: Date
    /// The scopes asked for (shown under the code).
    public var scopes: [String]
    /// Preview backend: nothing reaches a provider.
    public var isSimulated: Bool

    public init(id: String, kind: ProviderKind, userCode: String, verificationURL: URL, expiresAt: Date, scopes: [String],
                isSimulated: Bool = false) {
        self.id = id
        self.kind = kind
        self.userCode = userCode
        self.verificationURL = verificationURL
        self.expiresAt = expiresAt
        self.scopes = scopes
        self.isSimulated = isSimulated
    }

    /// A fixed preview prompt (snapshots, preview backend). Labeled simulated.
    public static func sample(kind: ProviderKind, now: Date) -> DeviceSignInPrompt {
        DeviceSignInPrompt(
            id: "preview-\(kind.rawValue)", kind: kind, userCode: kind == .gitlab ? "QKPF-HRWT" : "WDJB-MJHT",
            verificationURL: kind == .gitlab
                ? URL(staticString: "https://gitlab.com/oauth/device")
                : URL(staticString: "https://github.com/login/device"),
            expiresAt: now.addingTimeInterval(14 * 60 + 32),
            scopes: kind == .gitlab ? ["read_api"] : ["repo", "read:org"],
            isSimulated: true
        )
    }
}

/// Copy of the browser sign-in (no em dashes; checked by the copy scan).
nonisolated enum DeviceSignInCopy {
    static func providerName(_ kind: ProviderKind) -> String {
        kind == .gitlab ? "GitLab" : kind.displayName
    }

    static func signInTitle(_ kind: ProviderKind) -> String {
        "Sign in with \(providerName(kind))"
    }

    static func signInCaption(_ kind: ProviderKind, wantsWrites: Bool) -> String {
        switch kind {
        case .gitlab:
            "Approve MergeCue on GitLab.com in your browser. Asks for \(wantsWrites ? "api" : "read_api"). No token to create or paste; MergeCue renews the sign-in on its own."
        default:
            "Approve MergeCue on github.com in your browser. Asks for repo and read:org, like the classic token. No token to create or paste."
        }
    }

    static func codeHeadline(_ kind: ProviderKind) -> String {
        "Enter this code on \(providerName(kind))"
    }

    static func openTitle(_ kind: ProviderKind) -> String {
        "Open \(providerName(kind))"
    }

    static let waiting = "Waiting for you to approve in the browser…"

    static func expiry(_ remaining: TimeInterval) -> String {
        guard remaining > 0 else { return "The code expired" }
        let seconds = Int(remaining.rounded(.up))
        return String(format: "Code expires in %d:%02d", seconds / 60, seconds % 60)
    }

    static let keychainNote = "The sign-in is stored only in your Keychain. Remote writes stay off until you turn them on per account."
    static let otherWays = "Other ways to connect"
    static let gitlabHostedOnly = "Browser sign-in is for GitLab.com. For a self-managed instance, use Other ways to connect."
}
