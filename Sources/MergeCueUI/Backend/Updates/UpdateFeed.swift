import Foundation

// "Check for Updates" without a new dependency (docs/launch/release/updates.md): read the website's version.json,
// compare builds, and offer the download page. MergeCue never downloads or installs anything itself.

/// `version.json` on the website.
public nonisolated struct UpdateFeed: Sendable, Hashable {
    public var schema: Int
    public var version: String
    public var build: Int
    public var minimumSystemVersion: String
    public var downloadURL: URL
    public var sha256: String?
    public var releaseNotesURL: URL?
    public var date: String?

    /// The schema this client understands; a newer feed is ignored ("couldn't check").
    public static let supportedSchema = 1
    /// A larger response is refused.
    public static let maxBytes = 64 * 1024
    /// The only GitHub location a download or release-notes link may point to: this project's releases (S2-H2). No
    /// website host is built in: links on a site are trusted only when the build configures that site.
    public static let githubHost = "github.com"
    public static let githubReleasesPath = "/thiagocenturion/mergecue-app/releases/"

    /// The hosts a build trusts for links: its configured website (and the `www.` / bare twin) and the feed's host.
    /// Empty when neither is configured.
    public static func siteHosts(website: URL?, feed: URL?) -> Set<String> {
        var hosts = Set<String>()
        for host in [website?.host, feed?.host].compactMap({ $0?.lowercased() }) where !host.isEmpty {
            hosts.insert(host)
        }
        if let site = website?.host?.lowercased(), !site.isEmpty {
            hosts.insert(site.hasPrefix("www.") ? String(site.dropFirst(4)) : "www." + site)
        }
        return hosts
    }

    public init(schema: Int = 1, version: String, build: Int, minimumSystemVersion: String, downloadURL: URL,
                sha256: String? = nil, releaseNotesURL: URL? = nil, date: String? = nil) {
        self.schema = schema
        self.version = version
        self.build = build
        self.minimumSystemVersion = minimumSystemVersion
        self.downloadURL = downloadURL
        self.sha256 = sha256
        self.releaseNotesURL = releaseNotesURL
        self.date = date
    }

    /// Why a feed was refused (never shown as an error dialog).
    public enum ParseError: Error, Sendable, Equatable {
        case tooLarge, notJSON, unknownSchema(Int), invalid(String)
    }

    private struct Wire: Decodable {
        var schema: Int?
        var version: String?
        var build: Int?
        var minimumSystemVersion: String?
        var downloadURL: String?
        var sha256: String?
        var releaseNotesURL: String?
        var date: String?
    }

    /// Strict parse: https links on the build's own site hosts (`siteHosts`) or under this project's GitHub releases,
    /// a MAJOR.MINOR.PATCH version, a positive build. Unknown fields are ignored.
    public static func parse(_ data: Data, siteHosts: Set<String> = []) throws(ParseError) -> UpdateFeed {
        guard data.count <= maxBytes else { throw .tooLarge }
        let wire: Wire
        do { wire = try JSONDecoder().decode(Wire.self, from: data) } catch { throw .notJSON }
        let schema = wire.schema ?? 1
        guard schema <= supportedSchema else { throw .unknownSchema(schema) }
        guard let version = wire.version, SemanticVersion(version) != nil else { throw .invalid("version") }
        guard let build = wire.build, build > 0 else { throw .invalid("build") }
        guard let minimum = wire.minimumSystemVersion, SemanticVersion(minimum, allowShort: true) != nil else { throw .invalid("minimumSystemVersion") }
        let hosts = Set(siteHosts.map { $0.lowercased() })
        guard let download = wire.downloadURL.flatMap({ allowedURL($0, hosts: hosts) }) else { throw .invalid("downloadURL") }
        var notes: URL?
        if let raw = wire.releaseNotesURL, !raw.isEmpty {
            guard let url = allowedURL(raw, hosts: hosts) else { throw .invalid("releaseNotesURL") }
            notes = url
        }
        var sha: String?
        if let raw = wire.sha256, !raw.isEmpty {
            guard raw.count == 64, raw.allSatisfy({ $0.isHexDigit && !$0.isUppercase }) else { throw .invalid("sha256") }
            sha = raw
        }
        return UpdateFeed(schema: schema, version: version, build: build, minimumSystemVersion: minimum, downloadURL: download,
                          sha256: sha, releaseNotesURL: notes, date: wire.date.map { String($0.prefix(10)) })
    }

    static func allowedURL(_ string: String, hosts: Set<String>) -> URL? {
        guard let url = URL(string: string), url.scheme?.lowercased() == "https", let host = url.host?.lowercased(),
              url.user == nil, url.password == nil, url.port == nil || url.port == 443 else { return nil }
        if hosts.contains(host) { return url }
        // GitHub only under this project's releases; no `..` or encoded separators that could leave that path.
        let path = url.path(percentEncoded: true)
        guard host == githubHost, path.hasPrefix(githubReleasesPath), !path.contains("%2F"), !path.contains("%2f"),
              !path.split(separator: "/").contains(where: { $0 == ".." || $0 == "." || $0.contains("%2E") || $0.contains("%2e") })
        else { return nil }
        return url
    }
}

/// `MAJOR.MINOR.PATCH` (or `MAJOR.MINOR` for macOS versions), compared numerically.
public nonisolated struct SemanticVersion: Sendable, Hashable, Comparable {
    public var components: [Int]

    public init?(_ string: String, allowShort: Bool = false) {
        let parts = string.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3 || (allowShort && (1...3).contains(parts.count)) else { return nil }
        var numbers: [Int] = []
        for part in parts {
            guard !part.isEmpty, part.allSatisfy({ $0.isASCII && $0.isNumber }), let number = Int(part) else { return nil }
            numbers.append(number)
        }
        while numbers.count < 3 { numbers.append(0) }
        components = numbers
    }

    public init(_ os: OperatingSystemVersion) {
        components = [os.majorVersion, os.minorVersion, os.patchVersion]
    }

    public static func < (lhs: SemanticVersion, rhs: SemanticVersion) -> Bool {
        lhs.components.lexicographicallyPrecedes(rhs.components)
    }
}

/// What a check found.
public nonisolated enum UpdateAvailability: Sendable, Hashable {
    case upToDate(version: String)
    case available(UpdateOffer)
    /// A newer version exists but needs a newer macOS (`minimum`, e.g. "16.0").
    case requiresNewerMacOS(version: String, minimum: String)
    case failed
}

public nonisolated struct UpdateOffer: Sendable, Hashable {
    public var version: String
    public var build: Int
    public var downloadURL: URL
    public var releaseNotesURL: URL?

    public init(version: String, build: Int, downloadURL: URL, releaseNotesURL: URL? = nil) {
        self.version = version
        self.build = build
        self.downloadURL = downloadURL
        self.releaseNotesURL = releaseNotesURL
    }
}

/// Pure comparison (updates.md "Compare"): the build number decides; when the running build isn't a number, the
/// versions are compared instead. A lower feed (rollback) is "up to date".
public nonisolated enum UpdateComparison {
    public static func availability(feed: UpdateFeed, currentVersion: String?, currentBuild: String?,
                                    system: OperatingSystemVersion) -> UpdateAvailability {
        let current = currentVersion ?? "0.0.0"
        let newer: Bool
        if let build = currentBuild.flatMap({ Int($0) }) {
            newer = feed.build > build
        } else if let running = SemanticVersion(current, allowShort: true), let offered = SemanticVersion(feed.version) {
            newer = offered > running
        } else {
            newer = true
        }
        guard newer else { return .upToDate(version: current) }
        if let minimum = SemanticVersion(feed.minimumSystemVersion, allowShort: true), SemanticVersion(system) < minimum {
            return .requiresNewerMacOS(version: feed.version, minimum: feed.minimumSystemVersion)
        }
        return .available(UpdateOffer(version: feed.version, build: feed.build, downloadURL: feed.downloadURL,
                                      releaseNotesURL: feed.releaseNotesURL))
    }

    /// Automatic checks run at most once every 7 days.
    public static let automaticInterval: TimeInterval = 7 * 86_400

    public static func isDue(lastCheck: Date?, now: Date, interval: TimeInterval = automaticInterval) -> Bool {
        guard let lastCheck else { return true }
        return now.timeIntervalSince(lastCheck) >= interval || now < lastCheck
    }
}

/// Fetches the feed: GET, `Accept: application/json`, 15 s, no cookies, no query or identifiers, at most 64 KB.
public nonisolated struct UpdateChecker: Sendable {
    public typealias Fetch = @Sendable (URLRequest) async throws -> (Data, URLResponse)
    public var feedURL: URL
    public var fetch: Fetch

    public init(feedURL: URL, fetch: @escaping Fetch) {
        self.feedURL = feedURL
        self.fetch = fetch
    }

    public static func request(for url: URL) -> URLRequest {
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpShouldHandleCookies = false
        return request
    }

    /// The live fetch: an ephemeral session (no cookies, no cache on disk), streamed and stopped past
    /// `UpdateFeed.maxBytes` (S2-L2), so a hostile host can't push a large body into memory.
    public static let liveFetch: Fetch = { request in
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.urlCache = nil
        configuration.timeoutIntervalForRequest = 15
        configuration.timeoutIntervalForResource = 20
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let (bytes, response) = try await session.bytes(for: request)
        return (try await boundedBody(bytes, expectedLength: response.expectedContentLength), response)
    }

    /// Reads at most `limit` bytes; a longer (or announced-longer) body throws instead of being buffered.
    static func boundedBody<S: AsyncSequence>(_ bytes: S, expectedLength: Int64, limit: Int = UpdateFeed.maxBytes) async throws -> Data
        where S.Element == UInt8 {
        if expectedLength > Int64(limit) { throw URLError(.dataLengthExceedsMaximum) }
        var data = Data()
        for try await byte in bytes {
            data.append(byte)
            if data.count > limit { throw URLError(.dataLengthExceedsMaximum) }
        }
        return data
    }

    public func check(currentVersion: String?, currentBuild: String?, system: OperatingSystemVersion,
                      siteHosts: Set<String> = []) async -> UpdateAvailability {
        do {
            let (data, response) = try await fetch(Self.request(for: feedURL))
            if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) { return .failed }
            let feed = try UpdateFeed.parse(data, siteHosts: siteHosts)
            return UpdateComparison.availability(feed: feed, currentVersion: currentVersion, currentBuild: currentBuild, system: system)
        } catch {
            return .failed
        }
    }
}

/// User-facing update copy (updates.md). Pure, so tests read it.
public nonisolated enum UpdateCopy {
    public static func result(_ availability: UpdateAvailability) -> String {
        switch availability {
        case .upToDate(let version): "You're up to date. MergeCue \(version) is the newest version."
        case .available(let offer): "MergeCue \(offer.version) is available."
        case .requiresNewerMacOS(let version, let minimum): "MergeCue \(version) needs macOS \(minimum) or later."
        case .failed: "Couldn't check for updates. Try again later."
        }
    }

    public static func banner(_ offer: UpdateOffer) -> String { "MergeCue \(offer.version) is available." }
}
