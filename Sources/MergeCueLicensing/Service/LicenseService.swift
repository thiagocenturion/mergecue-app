import Foundation
import MergeCueCore
import MergeCueNetworking

/// Combines the local trial, the cached last-verified entitlement and the RevenueCat check into a `LicenseState`.
///
/// Rules (plan §5.4):
/// - No configuration: `.licensingOff`, no storage, no network.
/// - A cached active Pro verified within `recheckInterval` is `.pro`; older but within `offlineGracePeriod` it is
///   `.proOfflineGrace` until a check succeeds. A failed check never changes the cache, so a network failure never
///   downgrades a recently verified Pro. Only a successful answer without the entitlement removes Pro.
/// - Otherwise the 14-day trial from first launch, then `.trialExpired` (never bought) or `.free` (Pro lapsed).
public actor LicenseService {
    public nonisolated let configuration: LicensingConfiguration?
    private let vault: any LicenseRecordStoring
    private let client: (any EntitlementChecking)?
    private let clock: any MCClock
    private let makeAppUserID: @Sendable () -> String

    /// The record in use. Kept in memory when the vault cannot be read or written (e.g. a locked Keychain) so the
    /// session still works; a stored record is never overwritten after a read error.
    private var record: LicenseRecord?
    private var canPersist = true
    /// The last failed check since the last success (nil after a success).
    public private(set) var lastCheckError: EntitlementCheckError?

    /// - Parameters:
    ///   - configuration: nil turns licensing off.
    ///   - vault: Keychain-backed in production (`CredentialStoreLicenseVault`), in-memory in tests.
    ///   - client: Remote check; defaults to `RevenueCatEntitlementClient` over `URLSessionTransport`.
    public init(
        configuration: LicensingConfiguration?,
        vault: any LicenseRecordStoring,
        client: (any EntitlementChecking)? = nil,
        clock: any MCClock = SystemClock(),
        makeAppUserID: @escaping @Sendable () -> String = LicenseRecord.makeAppUserID
    ) {
        self.configuration = configuration
        self.vault = vault
        self.clock = clock
        self.makeAppUserID = makeAppUserID
        if let configuration {
            self.client = client ?? RevenueCatEntitlementClient(configuration: configuration)
        } else {
            self.client = nil
        }
    }

    /// Production service: configuration from the main bundle's Info.plist, record in the Keychain.
    public static func live(infoDictionary: [String: Any]? = Bundle.main.infoDictionary) -> LicenseService {
        LicenseService(
            configuration: LicensingConfiguration.fromInfoDictionary(infoDictionary),
            vault: CredentialStoreLicenseVault(
                store: KeychainCredentialStore(service: CredentialStoreLicenseVault.keychainService)
            )
        )
    }

    // MARK: Reading

    /// Whether licensing is on for this build.
    public nonisolated var isEnabled: Bool { configuration != nil }

    /// The current state from local data only (no network). Starts the trial on first call.
    public func currentState() -> LicenseState {
        guard let configuration else { return .licensingOff }
        return Self.evaluate(record: ensureRecord(), configuration: configuration, now: clock.now)
    }

    /// The gate for the current state.
    public func featureGate() -> FeatureGate {
        FeatureGate(state: currentState())
    }

    /// The license code (the anonymous app user ID) shown in Settings ▸ License; nil when licensing is off.
    public func licenseCode() -> String? {
        guard configuration != nil else { return nil }
        return ensureRecord().appUserID
    }

    /// Where a paying subscriber manages the subscription: RevenueCat's `management_url` from the last check, when it
    /// sent one (payments.md P3). nil otherwise; the app then falls back to Paddle's buyer portal.
    public func managementURL() -> URL? {
        guard isEnabled else { return nil }
        return ensureRecord().lastVerified?.entitlement?.managementURL
    }

    /// Checkout URL carrying the app user ID; nil when licensing is off.
    public func purchaseURL() -> URL? {
        guard let configuration else { return nil }
        return configuration.purchaseURL(appUserID: ensureRecord().appUserID)
    }

    /// Whether a remote check is due: never verified, the last verification is older than `recheckInterval`, or
    /// the state is offline grace.
    public func isRefreshDue() -> Bool {
        guard let configuration else { return false }
        let record = ensureRecord()
        guard let verified = record.lastVerified else { return true }
        return clock.now.timeIntervalSince(verified.verifiedAt) >= configuration.recheckInterval
    }

    // MARK: Checking

    /// Asks RevenueCat now (launch, "I've paid", return from checkout) and returns the new state. A failure keeps
    /// the cache and is reported through `lastCheckError`.
    @discardableResult
    public func refresh() async -> LicenseState {
        guard let configuration, let client else { return .licensingOff }
        let appUserID = ensureRecord().appUserID
        do {
            let entitlement = try await client.fetchEntitlement(appUserID: appUserID)
            let now = clock.now
            // The ID may have changed while awaiting (license code adopted); drop a stale answer.
            guard var current = record, current.appUserID == appUserID else { return currentState() }
            current.lastVerified = VerifiedEntitlement(entitlement: entitlement, verifiedAt: now)
            if entitlement?.isActive(at: now) == true { current.hasEverBeenPro = true }
            store(current)
            lastCheckError = nil
        } catch {
            lastCheckError = error
        }
        return Self.evaluate(record: ensureRecord(), configuration: configuration, now: clock.now)
    }

    /// Refreshes only when `isRefreshDue()`; otherwise returns the local state. Call on a 24 h timer and on wake.
    @discardableResult
    public func refreshIfDue() async -> LicenseState {
        isRefreshDue() ? await refresh() : currentState()
    }

    /// Adopts a license code from another Mac: the app user ID becomes `code`, the cache is cleared and RevenueCat
    /// is asked. The trial start is kept. Returns nil when the code is not valid or licensing is off.
    public func adoptLicenseCode(_ code: String) async -> LicenseState? {
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard configuration != nil, LicenseRecord.isValidAppUserID(trimmed) else { return nil }
        var current = ensureRecord()
        if current.appUserID != trimmed {
            current.appUserID = trimmed
            current.lastVerified = nil
            store(current)
        }
        return await refresh()
    }

    // MARK: Evaluation

    /// Pure state computation (exposed for tests and previews).
    public static func evaluate(record: LicenseRecord, configuration: LicensingConfiguration, now: Date) -> LicenseState {
        if let verified = record.lastVerified, let entitlement = verified.entitlement,
           entitlement.isActive(at: verified.verifiedAt)
        {
            let age = max(0, now.timeIntervalSince(verified.verifiedAt))
            if age < configuration.recheckInterval, entitlement.isActive(at: now) {
                return .pro(expiresAt: entitlement.expiresAt)
            }
            if age < configuration.offlineGracePeriod {
                return .proOfflineGrace(
                    lastVerifiedAt: verified.verifiedAt,
                    graceEndsAt: verified.verifiedAt.addingTimeInterval(configuration.offlineGracePeriod)
                )
            }
        }
        let trialEnd = record.trialStartedAt.addingTimeInterval(configuration.trialLength)
        if now < trialEnd {
            let maxDays = Int((configuration.trialLength / 86_400).rounded(.up))
            let days = Int((trialEnd.timeIntervalSince(now) / 86_400).rounded(.up))
            return .trial(daysLeft: min(max(days, 1), maxDays), endsAt: trialEnd)
        }
        return record.hasEverBeenPro ? .free : .trialExpired(endedAt: trialEnd)
    }

    // MARK: Storage

    private func ensureRecord() -> LicenseRecord {
        if let record { return record }
        let loaded: LicenseRecord?
        do {
            loaded = try vault.loadRecord()
        } catch CredentialStoreError.corruptedPayload {
            loaded = nil
        } catch {
            // Unreadable (locked keychain): run on a session-only record and never overwrite the stored one.
            canPersist = false
            loaded = nil
        }
        let result = loaded ?? LicenseRecord(appUserID: makeAppUserID(), trialStartedAt: clock.now)
        record = result
        if loaded == nil { store(result) }
        return result
    }

    private func store(_ updated: LicenseRecord) {
        record = updated
        guard canPersist else { return }
        try? vault.saveRecord(updated)
    }
}
