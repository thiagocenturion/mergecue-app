import Foundation
import MergeCueCore
import MergeCueNetworking

/// The OAuth app client IDs this build was configured with (Info.plist `MCGitHubOAuthClientID`,
/// `MCGitLabOAuthClientID`; D118). Public by design: device-flow apps are public clients and ship no secret.
public struct OAuthClientIDs: Sendable, Hashable {
    /// GitHub.com OAuth app (device flow enabled).
    public var github: String?
    /// GitLab.com application (non-confidential). Self-managed instances need their own app, so they keep tokens.
    public var gitlab: String?

    public init(github: String? = nil, gitlab: String? = nil) {
        self.github = Self.clean(github)
        self.gitlab = Self.clean(gitlab)
    }

    public var isEmpty: Bool { github == nil && gitlab == nil }

    /// The device-flow configuration for `instance`, or nil when browser sign-in isn't available there (no client
    /// ID, Bitbucket, a GitHub Enterprise or self-managed GitLab instance).
    public func configuration(for instance: ProviderInstance, wantsWrites: Bool = false) -> OAuthClientConfiguration? {
        guard instance.isHostedService else { return nil }
        switch instance.kind {
        case .github: return github.map { .github(clientID: $0) }
        case .gitlab: return gitlab.map { .gitlab(instance: instance, clientID: $0, wantsWrites: wantsWrites) }
        case .bitbucketCloud: return nil
        }
    }

    /// A client ID is a short run of `[A-Za-z0-9._-]` (GitHub `Ov23li…` / `Iv1.…`, GitLab 64 hex). Anything else,
    /// including an unexpanded `$(MC_…)` build setting, counts as not configured.
    static func clean(_ value: String?) -> String? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines), (8...128).contains(trimmed.count),
              trimmed.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || "._-".contains($0)) })
        else { return nil }
        return trimmed
    }
}

/// Renews expiring OAuth credentials (GitLab: 2 h; GitHub apps with expiring tokens: 8 h) before they expire, so
/// browser sign-in keeps working without the owner (D118).
///
/// - Checks at start, on wake and every `checkInterval` (sooner when a token is due), renewing tokens that expire
///   within `leeway`. Only accounts signed in with `.oauthDeviceFlow` whose credential has a refresh token and an
///   expiry are touched; the new pair is saved to the credential store (Keychain) exactly like a pasted token,
///   then `onRenewed` makes Sync rebuild those accounts' providers with it.
/// - A refused renewal (revoked app, expired or reused refresh token) is not retried: the access token then fails
///   with 401, the account shows "Sign-in expired" and its Reconnect button. Network and server errors retry in
///   `retryDelay`.
/// - A disconnect or a new sign-in while the provider answers wins: the answer is dropped, whatever it says.
/// - One renewal at a time: both providers rotate the refresh token, so a second concurrent use would fail.
/// - Nothing here logs, prints or returns token material.
actor OAuthTokenRefresher {
    typealias AccountSource = @Sendable () async throws -> [Account]

    private let accounts: AccountSource
    private let credentials: any CredentialStoring
    private let clientIDs: OAuthClientIDs
    private let transport: @Sendable (ProviderInstance) -> any HTTPTransport
    private let clock: any MCClock
    private let leeway: TimeInterval
    private let checkInterval: TimeInterval
    private let retryDelay: TimeInterval
    private let onRenewed: @Sendable () async -> Void
    private let log = MCLog(category: "oauth")

    /// Expiry last read per account (`.distantFuture`: never expires or can't be renewed).
    private var knownExpiry: [AccountKey: Date] = [:]
    /// Accounts whose renewal was refused; skipped until `forget(_:)` (a new sign-in).
    private var refused: Set<AccountKey> = []
    private var retryAt: [AccountKey: Date] = [:]
    private var running: Task<Date?, Never>?
    private var loop: Task<Void, Never>?

    /// Result of the last `refreshDue()` (tests).
    private(set) var lastRenewed: [AccountKey] = []

    init(
        accounts: @escaping AccountSource, credentials: any CredentialStoring, clientIDs: OAuthClientIDs,
        transport: @escaping @Sendable (ProviderInstance) -> any HTTPTransport, clock: any MCClock,
        leeway: TimeInterval = 600, checkInterval: TimeInterval = 300, retryDelay: TimeInterval = 60,
        onRenewed: @escaping @Sendable () async -> Void
    ) {
        self.accounts = accounts
        self.credentials = credentials
        self.clientIDs = clientIDs
        self.transport = transport
        self.clock = clock
        self.leeway = leeway
        self.checkInterval = max(1, checkInterval)
        self.retryDelay = retryDelay
        self.onRenewed = onRenewed
    }

    /// Starts the background check loop (idempotent). Does nothing when no client ID is configured.
    func start() {
        guard loop == nil, !clientIDs.isEmpty else { return }
        loop = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                let next = await self.refreshDue()
                let now = self.clock.now
                let delay = min(self.checkInterval, max(5, (next ?? .distantFuture).timeIntervalSince(now)))
                do {
                    try await self.clock.sleep(for: delay)
                } catch {
                    return
                }
            }
        }
    }

    func stop() {
        loop?.cancel()
        loop = nil
    }

    /// Forgets what is known about `account` (after a new sign-in or a disconnect).
    func forget(_ account: AccountKey) {
        knownExpiry[account] = nil
        refused.remove(account)
        retryAt[account] = nil
    }

    /// Renews every credential that is due. Returns when the next one is due (nil: none can expire).
    @discardableResult
    func refreshDue() async -> Date? {
        if let running { return await running.value }
        let task = Task { await self.performRefresh() }
        running = task
        let next = await task.value
        running = nil
        return next
    }

    private func performRefresh() async -> Date? {
        guard !clientIDs.isEmpty else { return nil }
        let candidates: [Account]
        do {
            candidates = try await accounts().filter { $0.authMethod == .oauthDeviceFlow && !$0.isDemo }
        } catch {
            log.error("OAuth renewal: accounts could not be read.")
            return clock.now.addingTimeInterval(retryDelay)
        }
        var next: Date?
        var renewed: [AccountKey] = []
        func consider(_ date: Date) { next = min(next ?? date, date) }

        for account in candidates where !refused.contains(account.id) {
            let now = clock.now
            if let retry = retryAt[account.id], retry > now {
                consider(retry)
                continue
            }
            if let known = knownExpiry[account.id], known.addingTimeInterval(-leeway) > now {
                if known != .distantFuture { consider(known.addingTimeInterval(-leeway)) }
                continue
            }
            let loaded: Credential?
            do {
                loaded = try credentials.load(for: account.id)
            } catch {
                log.error("OAuth renewal: the credential of a \(account.kind.rawValue) account could not be read.")
                retryAt[account.id] = now.addingTimeInterval(retryDelay)
                consider(now.addingTimeInterval(retryDelay))
                continue
            }
            guard let credential = loaded, let expiresAt = credential.expiresAt,
                  !(credential.refreshToken ?? "").isEmpty else {
                knownExpiry[account.id] = .distantFuture
                continue
            }
            let due = expiresAt.addingTimeInterval(-leeway)
            if due > now {
                knownExpiry[account.id] = expiresAt
                consider(due)
                continue
            }
            guard let configuration = clientIDs.configuration(for: account.instance) else {
                knownExpiry[account.id] = .distantFuture
                continue
            }
            let client = OAuthDeviceFlowClient(configuration: configuration, transport: transport(account.instance), clock: clock)
            do {
                let grant = try await client.refresh(credential)
                guard await isCurrent(credential, of: account.id) else {
                    knownExpiry[account.id] = nil
                    log.info("OAuth renewal: a \(account.kind.rawValue) account changed meanwhile; the renewed sign-in was dropped.")
                    continue
                }
                do {
                    try credentials.save(grant.credential, for: account.id)
                } catch {
                    // The old pair was rotated away: the account has to sign in again.
                    refused.insert(account.id)
                    log.error("OAuth renewal: the renewed \(account.kind.rawValue) credential could not be saved to the Keychain. Reconnect needed.")
                    continue
                }
                retryAt[account.id] = nil
                knownExpiry[account.id] = grant.credential.expiresAt ?? .distantFuture
                if let newExpiry = grant.credential.expiresAt { consider(newExpiry.addingTimeInterval(-leeway)) }
                renewed.append(account.id)
                log.info("OAuth renewal: renewed the sign-in of a \(account.kind.rawValue) account.")
            } catch is CancellationError {
                return next
            } catch let error as DeviceFlowError where error.isTransient {
                retryAt[account.id] = clock.now.addingTimeInterval(retryDelay)
                consider(clock.now.addingTimeInterval(retryDelay))
                log.info("OAuth renewal of a \(account.kind.rawValue) account will be retried (\(error.errorDescription ?? "error")).")
            } catch {
                // The refusal is about the sign-in that was sent, not about a newer one.
                guard await isCurrent(credential, of: account.id) else { continue }
                refused.insert(account.id)
                log.error("OAuth renewal of a \(account.kind.rawValue) account was refused. The account will ask to reconnect.")
            }
        }
        lastRenewed = renewed
        if !renewed.isEmpty { await onRenewed() }
        return next
    }

    /// Whether the account is still connected with the sign-in a renewal started from. The credential is read last,
    /// with nothing awaited between that and the save: Disconnect deletes it before the account.
    private func isCurrent(_ sent: Credential, of account: AccountKey) async -> Bool {
        guard let connected = try? await accounts(), connected.contains(where: { $0.id == account }),
              let stored = try? credentials.load(for: account) else { return false }
        return stored.refreshToken == sent.refreshToken
    }
}
