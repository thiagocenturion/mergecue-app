import Foundation

/// How an account authenticates with its provider.
public enum AuthMethod: String, Codable, Sendable, CaseIterable {
    case personalAccessToken
    case oauthDeviceFlow
    case githubCLIImport
    /// Atlassian API token used with the account email (HTTP Basic).
    case bitbucketAPIToken
    /// Bitbucket workspace/repository access token (Bearer).
    case bitbucketAccessToken

    public var displayName: String {
        switch self {
        case .personalAccessToken: "Personal access token"
        case .oauthDeviceFlow: "OAuth device flow"
        case .githubCLIImport: "Imported from GitHub CLI"
        case .bitbucketAPIToken: "Atlassian API token"
        case .bitbucketAccessToken: "Bitbucket access token"
        }
    }
}

/// A connected provider account. Contains no secrets (credentials live in the Keychain).
public struct Account: Codable, Sendable, Hashable, Identifiable {
    public var id: AccountKey
    public var instance: ProviderInstance
    public var username: String
    public var displayName: String?
    public var avatarURL: URL?
    public var authMethod: AuthMethod
    public var grantedScopes: [String]
    /// Remote writes (reply, resolve, request changes, merge) are disabled until the user enables them.
    public var writesEnabled: Bool
    public var label: String?
    /// Namespaces (org/group/workspace paths) to sync. Empty = all accessible.
    public var selectedNamespaces: [String]
    public var connectedAt: Date
    public var isDemo: Bool
    /// Repositories whose PRs/MRs are synced (DECISIONS D36). nil = never chosen: the repositories mapped to a
    /// local checkout, or all when none is mapped; empty = all repositories. Resolve with
    /// `WatchedRepositories.effective(for:mapped:)`.
    public var watchedRepositories: [RepoKey]?
    /// How often the account checks for updates. nil = `RefreshInterval.default` (15 min).
    public var refreshInterval: RefreshInterval?
    /// Writes the provider refused with a token-level 403 (missing scope or permission), with what the token lacks.
    /// They route to the provider page from then on; reconnecting (a new token) clears them (access modes §5.1).
    public var deniedWrites: [Capability: String]?
    /// The token signed in as a bot (group/workspace access token), so the inbox finds none of the owner's work.
    public var signedInAsBot: Bool?

    public init(
        id: AccountKey,
        instance: ProviderInstance,
        username: String,
        displayName: String? = nil,
        avatarURL: URL? = nil,
        authMethod: AuthMethod,
        grantedScopes: [String] = [],
        writesEnabled: Bool = false,
        label: String? = nil,
        selectedNamespaces: [String] = [],
        connectedAt: Date,
        isDemo: Bool = false,
        watchedRepositories: [RepoKey]? = nil,
        refreshInterval: RefreshInterval? = nil,
        deniedWrites: [Capability: String]? = nil,
        signedInAsBot: Bool? = nil
    ) {
        self.id = id
        self.instance = instance
        self.username = username
        self.displayName = displayName
        self.avatarURL = avatarURL
        self.authMethod = authMethod
        self.grantedScopes = grantedScopes
        self.writesEnabled = writesEnabled
        self.label = label
        self.selectedNamespaces = selectedNamespaces
        self.connectedAt = connectedAt
        self.isDemo = isDemo
        self.watchedRepositories = watchedRepositories
        self.refreshInterval = refreshInterval
        self.deniedWrites = deniedWrites
        self.signedInAsBot = signedInAsBot
    }

    /// `manifest` with the writes the provider refused marked `requiresWriteAccess` (learned denials).
    public func applyingLearnedDenials(to manifest: CapabilityManifest) -> CapabilityManifest {
        guard let deniedWrites, !deniedWrites.isEmpty else { return manifest }
        var manifest = manifest
        for (capability, missing) in deniedWrites where capability.isWrite {
            manifest.entries[capability] = .requiresWriteAccess(scope: missing)
        }
        return manifest
    }

    public var kind: ProviderKind { id.kind }

    /// The account's refresh interval (`RefreshInterval.default` when never chosen).
    public var effectiveRefreshInterval: RefreshInterval { refreshInterval ?? .default }

    /// User label if set, otherwise the username.
    public var displayLabel: String { label ?? username }
}

/// The authenticated user as reported by a provider probe.
public struct ProviderUser: Codable, Sendable, Hashable {
    public var remoteID: String
    public var username: String
    public var displayName: String?
    public var avatarURL: URL?
    public var grantedScopes: [String]
    public var email: String?
    /// The token signs in as a bot (GitLab group/project access token, Bitbucket workspace/repository access
    /// token, GitHub app), not as a person. MergeCue lists change requests by who wrote or reviews them, so such
    /// an identity sees none of the owner's work (access-modes report §4.3).
    public var isBot: Bool

    public init(
        remoteID: String,
        username: String,
        displayName: String? = nil,
        avatarURL: URL? = nil,
        grantedScopes: [String] = [],
        email: String? = nil,
        isBot: Bool = false
    ) {
        self.remoteID = remoteID
        self.username = username
        self.displayName = displayName
        self.avatarURL = avatarURL
        self.grantedScopes = grantedScopes
        self.email = email
        self.isBot = isBot
    }

    private enum CodingKeys: String, CodingKey {
        case remoteID, username, displayName, avatarURL, grantedScopes, email, isBot
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        remoteID = try container.decode(String.self, forKey: .remoteID)
        username = try container.decode(String.self, forKey: .username)
        displayName = try container.decodeIfPresent(String.self, forKey: .displayName)
        avatarURL = try container.decodeIfPresent(URL.self, forKey: .avatarURL)
        grantedScopes = try container.decodeIfPresent([String].self, forKey: .grantedScopes) ?? []
        email = try container.decodeIfPresent(String.self, forKey: .email)
        isBot = try container.decodeIfPresent(Bool.self, forKey: .isBot) ?? false
    }
}
