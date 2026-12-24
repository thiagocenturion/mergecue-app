import Foundation
import MergeCueCore

/// How licensing is set up for this build. Licensing is **off** unless a configuration exists: no RevenueCat public
/// key and checkout URL means every feature stays available (`LicenseState.licensingOff`).
///
/// The values are public by design: a RevenueCat *public* app key (never a secret key) and the Paddle checkout
/// (RevenueCat Web Purchase Link). Nothing here identifies the owner's provider accounts.
public struct LicensingConfiguration: Sendable, Hashable {
    /// Info.plist key holding the RevenueCat public app key.
    public static let publicKeyInfoKey = "MCLicensingRCPublicKey"
    /// Info.plist key holding the checkout URL (RevenueCat Web Purchase Link backed by Paddle).
    public static let checkoutURLInfoKey = "MCLicensingCheckoutURL"
    /// Optional Info.plist key overriding the RevenueCat REST base URL.
    public static let apiBaseURLInfoKey = "MCLicensingRCAPIBaseURL"
    /// Placeholder in the checkout URL replaced by the app user ID. Without it the ID is appended as a path component.
    public static let appUserIDPlaceholder = "{app_user_id}"

    public static let defaultAPIBaseURL = URL(staticString: "https://api.revenuecat.com/v1")

    /// RevenueCat public app key (`Authorization: Bearer <key>`).
    public var publicAPIKey: String
    /// Checkout page opened in the browser to buy Pro.
    public var checkoutURL: URL
    /// RevenueCat REST v1 base URL.
    public var apiBaseURL: URL
    /// Entitlement identifier that unlocks Pro.
    public var entitlementID: String
    /// Length of the free Pro trial that starts at first launch.
    public var trialLength: TimeInterval
    /// How long a verified Pro stays Pro without a successful re-check (offline grace, plan §5.4: 7 days).
    public var offlineGracePeriod: TimeInterval
    /// How often a verified Pro is re-checked (plan §5.4: every 24 h and on launch).
    public var recheckInterval: TimeInterval

    public init(
        publicAPIKey: String,
        checkoutURL: URL,
        apiBaseURL: URL = LicensingConfiguration.defaultAPIBaseURL,
        entitlementID: String = "pro",
        trialLength: TimeInterval = 14 * 86_400,
        offlineGracePeriod: TimeInterval = 7 * 86_400,
        recheckInterval: TimeInterval = 86_400
    ) {
        self.publicAPIKey = publicAPIKey
        self.checkoutURL = checkoutURL
        self.apiBaseURL = apiBaseURL
        self.entitlementID = entitlementID
        self.trialLength = trialLength
        self.offlineGracePeriod = offlineGracePeriod
        self.recheckInterval = recheckInterval
    }

    /// Reads the configuration from an Info.plist dictionary (`Bundle.main.infoDictionary`). Returns nil (licensing
    /// off) when the public key or the checkout URL is missing, empty, or not an https URL.
    public static func fromInfoDictionary(_ info: [String: Any]?) -> LicensingConfiguration? {
        guard let info else { return nil }
        func value(_ key: String) -> String? {
            guard let raw = info[key] as? String else { return nil }
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            // An unexpanded build setting such as "$(MC_LICENSING_KEY)" counts as empty.
            guard !trimmed.isEmpty, !trimmed.hasPrefix("$(") else { return nil }
            return trimmed
        }
        guard let key = value(publicKeyInfoKey),
              let checkoutString = value(checkoutURLInfoKey),
              let checkout = URL(string: checkoutString), checkout.scheme?.lowercased() == "https", checkout.host != nil
        else { return nil }
        var configuration = LicensingConfiguration(publicAPIKey: key, checkoutURL: checkout)
        if let baseString = value(apiBaseURLInfoKey), let base = URL(string: baseString),
           base.scheme?.lowercased() == "https", base.host != nil
        {
            configuration.apiBaseURL = base
        }
        return configuration
    }

    /// The checkout URL for `appUserID`: `{app_user_id}` is replaced when present, otherwise the ID is appended as
    /// the last path component (RevenueCat Web Purchase Link format).
    public func purchaseURL(appUserID: String) -> URL {
        let encoded = appUserID.addingPercentEncoding(withAllowedCharacters: .mcPathSegmentAllowed) ?? appUserID
        let string = checkoutURL.absoluteString
        // `URL(string:)` may have percent-encoded the braces.
        for placeholder in [Self.appUserIDPlaceholder, "%7Bapp_user_id%7D", "%7bapp_user_id%7d"]
        where string.contains(placeholder) {
            let replaced = string.replacingOccurrences(of: placeholder, with: encoded)
            if let url = URL(string: replaced) { return url }
        }
        return checkoutURL.appendingPathComponent(appUserID)
    }
}

extension CharacterSet {
    /// URL path segment characters (no `/`).
    static let mcPathSegmentAllowed: CharacterSet = {
        var set = CharacterSet.urlPathAllowed
        set.remove(charactersIn: "/")
        return set
    }()
}
