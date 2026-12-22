import Foundation
import MergeCueCore
import MergeCueRuntime

/// The build's release configuration, read in one place from the app's Info.plist (docs/legal/app-notices.md §1,
/// docs/launch/release/updates.md, payments.md P1). Every value is optional: a missing, empty, non-https or
/// unexpanded `$(…)` value means "not configured", and the feature that needs it is hidden (development builds).
/// Licensing keys stay with `LicensingConfiguration` (MergeCueLicensing), which reads the same dictionary.
public nonisolated struct AppConfiguration: Sendable, Hashable {
    /// Info.plist keys.
    public static let websiteURLKey = "MCWebsiteURL"
    public static let updateFeedURLKey = "MCUpdateFeedURL"
    public static let supportEmailKey = "MCSupportEmail"
    public static let githubOAuthClientIDKey = "MCGitHubOAuthClientID"
    public static let gitlabOAuthClientIDKey = "MCGitLabOAuthClientID"

    /// The website, https, no trailing slash (`https://mergecue.app`). nil hides every web link.
    public var websiteURL: URL?
    /// `version.json` for "Check for Updates" (https). nil hides the menu item, the About button and the toggle.
    public var updateFeedURL: URL?
    /// Where "Contact Support" writes to. nil hides it.
    public var supportEmail: String?
    /// `NSHumanReadableCopyright`.
    public var copyright: String?
    /// `CFBundleShortVersionString` / `CFBundleVersion`; nil outside an app bundle (tests, snapshots, `swift run`).
    public var version: String?
    public var build: String?
    /// OAuth app client IDs for "Sign in with GitHub/GitLab" (device flow, D118). Empty hides the option.
    public var oauthClientIDs: OAuthClientIDs

    public init(websiteURL: URL? = nil, updateFeedURL: URL? = nil, supportEmail: String? = nil, copyright: String? = nil,
                version: String? = nil, build: String? = nil, oauthClientIDs: OAuthClientIDs = OAuthClientIDs()) {
        self.oauthClientIDs = oauthClientIDs
        self.websiteURL = websiteURL
        self.updateFeedURL = updateFeedURL
        self.supportEmail = supportEmail
        self.copyright = copyright
        self.version = version
        self.build = build
    }

    /// Nothing configured (tests and snapshots).
    public static let unconfigured = AppConfiguration()

    /// The running app's configuration.
    public static var main: AppConfiguration { fromInfoDictionary(Bundle.main.infoDictionary) }

    public static func fromInfoDictionary(_ info: [String: Any]?) -> AppConfiguration {
        guard let info else { return .unconfigured }
        func value(_ key: String) -> String? {
            guard let raw = info[key] as? String else { return nil }
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, !trimmed.contains("$(") else { return nil }
            return trimmed
        }
        return AppConfiguration(
            websiteURL: value(websiteURLKey).flatMap(httpsURL).map(withoutTrailingSlash),
            updateFeedURL: value(updateFeedURLKey).flatMap(httpsURL),
            supportEmail: value(supportEmailKey).flatMap(emailAddress),
            copyright: value("NSHumanReadableCopyright"),
            version: value("CFBundleShortVersionString"),
            build: value("CFBundleVersion"),
            oauthClientIDs: OAuthClientIDs(github: value(githubOAuthClientIDKey), gitlab: value(gitlabOAuthClientIDKey))
        )
    }

    /// An https URL with a host, else nil.
    static func httpsURL(_ string: String) -> URL? {
        guard let url = URL(string: string), url.scheme?.lowercased() == "https", let host = url.host, !host.isEmpty else { return nil }
        return url
    }

    static func withoutTrailingSlash(_ url: URL) -> URL {
        var string = url.absoluteString
        while string.hasSuffix("/") { string.removeLast() }
        return URL(string: string) ?? url
    }

    /// A plain `name@domain.tld` address (no spaces, one @, a dot in the domain), else nil.
    static func emailAddress(_ string: String) -> String? {
        let parts = string.split(separator: "@", omittingEmptySubsequences: false)
        guard parts.count == 2, !parts[0].isEmpty, parts[1].contains("."), !parts[1].hasPrefix("."), !parts[1].hasSuffix("."),
              !string.contains(where: { $0.isWhitespace || "<>\"(),;:\\[]?&=".contains($0) })
        else { return nil }
        return string
    }

    /// Whether "Sign in with GitHub/GitLab" is offered for `instance` (a client ID for its hosted service).
    public func offersBrowserSignIn(for instance: ProviderInstance) -> Bool {
        oauthClientIDs.configuration(for: instance) != nil
    }

    // MARK: Links

    /// Legal pages (paths fixed by the Legal lane); nil when the website isn't configured.
    public var legal: LegalLinks? { websiteURL.map(LegalLinks.init(base:)) }

    /// The website's help center (Help menu); nil when the website isn't configured (D120).
    public var helpURL: URL? { websiteURL.flatMap { URL(string: $0.absoluteString + "/help/") } }

    /// `mailto:` for Contact Support, with a subject naming the version (nothing else).
    public var supportMailURL: URL? {
        guard let supportEmail else { return nil }
        var components = URLComponents()
        components.scheme = "mailto"
        components.path = supportEmail
        let versionText = version.map { " \($0)\(build.map { " (\($0))" } ?? "")" } ?? ""
        components.queryItems = [URLQueryItem(name: "subject", value: "MergeCue\(versionText) support")]
        return components.url
    }

    /// "Version 1.0.0 (100)", or "Development build" outside an app bundle.
    public var versionText: String {
        guard let version else { return "Development build" }
        return "Version \(version)\(build.map { " (\($0))" } ?? "")"
    }
}

/// The website's legal pages (docs/legal/app-notices.md §1).
public nonisolated struct LegalLinks: Sendable, Hashable {
    public var privacy: URL
    public var terms: URL
    public var refund: URL
    public var eula: URL
    public var acknowledgements: URL
    public var overview: URL

    public init(base: URL) {
        func page(_ path: String) -> URL { URL(string: base.absoluteString + path) ?? base }
        privacy = page("/legal/privacy.html")
        terms = page("/legal/terms.html")
        refund = page("/legal/refund.html")
        eula = page("/legal/eula.html")
        acknowledgements = page("/legal/acknowledgements.html")
        overview = page("/legal/")
    }
}

/// The third-party notices bundled with the app (MIT and Apache-2.0 require the texts to ship with the binary).
public nonisolated enum ThirdPartyNotices {
    public static var text: String? {
        guard let url = Bundle.module.url(forResource: "ThirdPartyNotices", withExtension: "txt") else { return nil }
        return try? String(contentsOf: url, encoding: .utf8)
    }
}
