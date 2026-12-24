import Foundation

/// A RevenueCat entitlement as last reported by the server.
public struct Entitlement: Sendable, Codable, Hashable {
    /// Entitlement identifier (e.g. `pro`).
    public var identifier: String
    /// End of the current period; nil for lifetime purchases.
    public var expiresAt: Date?
    /// Billing-issue grace end reported by the store, if any.
    public var gracePeriodExpiresAt: Date?
    public var productIdentifier: String?
    public var purchasedAt: Date?
    /// The subscriber's self-service page (`subscriber.management_url`, a Paddle customer portal), https only. Not
    /// secret; nil when RevenueCat sends none.
    public var managementURL: URL?

    public init(
        identifier: String, expiresAt: Date? = nil, gracePeriodExpiresAt: Date? = nil,
        productIdentifier: String? = nil, purchasedAt: Date? = nil, managementURL: URL? = nil
    ) {
        self.managementURL = managementURL
        self.identifier = identifier
        self.expiresAt = expiresAt
        self.gracePeriodExpiresAt = gracePeriodExpiresAt
        self.productIdentifier = productIdentifier
        self.purchasedAt = purchasedAt
    }

    /// Whether the entitlement grants access at `date` (no expiry, expiry in the future, or inside the store's
    /// billing grace period).
    public func isActive(at date: Date) -> Bool {
        if let expiresAt, expiresAt <= date {
            guard let gracePeriodExpiresAt else { return false }
            return gracePeriodExpiresAt > date
        }
        return true
    }
}

/// The result of the last successful remote check. `entitlement` nil means the server answered "no Pro".
public struct VerifiedEntitlement: Sendable, Codable, Hashable {
    public var entitlement: Entitlement?
    public var verifiedAt: Date

    public init(entitlement: Entitlement?, verifiedAt: Date) {
        self.entitlement = entitlement
        self.verifiedAt = verifiedAt
    }
}

/// Plan tier used by the gate.
public enum LicenseTier: String, Sendable, Codable, Hashable {
    case free, pro
}

/// What the app may do right now.
public enum LicenseState: Sendable, Codable, Hashable {
    /// No licensing configuration in this build: everything is allowed.
    case licensingOff
    /// The 14-day Pro trial is running.
    case trial(daysLeft: Int, endsAt: Date)
    /// The trial ended and Pro was never bought: Free tier.
    case trialExpired(endedAt: Date)
    /// Pro, verified recently.
    case pro(expiresAt: Date?)
    /// Pro from the cache: the last re-check could not reach RevenueCat, still inside the offline grace window.
    case proOfflineGrace(lastVerifiedAt: Date, graceEndsAt: Date)
    /// Free tier after Pro lapsed (cancelled, refunded or offline grace ran out).
    case free

    /// Effective tier for feature gating.
    public var tier: LicenseTier {
        switch self {
        case .licensingOff, .trial, .pro, .proOfflineGrace: .pro
        case .trialExpired, .free: .free
        }
    }

    /// Whether Pro features are available.
    public var hasProAccess: Bool { tier == .pro }

    /// Whether the user has paid (Pro or Pro in offline grace).
    public var isPaidPro: Bool {
        switch self {
        case .pro, .proOfflineGrace: true
        default: false
        }
    }
}
