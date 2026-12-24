import Foundation
import Testing
@testable import MergeCueUI

/// B11 (docs/launch/release/updates.md): feed parsing, comparison, OS gate, weekly throttle, banner memory, menus.
@Suite("Check for Updates (B11)")
@MainActor
struct UpdateCheckTests {
    static let macOS15 = OperatingSystemVersion(majorVersion: 15, minorVersion: 4, patchVersion: 0)

    static func feed(build: Int = 101, version: String = "1.0.1", minimum: String = "15.0",
                     download: String = "https://github.com/thiagocenturion/mergecue-app/releases/download/v1.0.1/MergeCue-1.0.1.dmg",
                     notes: String = "https://github.com/thiagocenturion/mergecue-app/releases/tag/v1.0.1",
                     schema: Int? = 1, extra: String = "") -> Data {
        let schemaField = schema.map { "\"schema\": \($0)," } ?? ""
        return Data("""
        {\(schemaField) "version": "\(version)", "build": \(build), "minimumSystemVersion": "\(minimum)",
         "downloadURL": "\(download)", "sha256": "", "releaseNotesURL": "\(notes)", "date": "2026-12-27"\(extra)}
        """.utf8)
    }

    // MARK: Parsing

    @Test func parsesAValidFeedAndIgnoresUnknownFields() throws {
        let feed = try UpdateFeed.parse(Self.feed(extra: ", \"channel\": \"stable\""))
        #expect(feed.version == "1.0.1")
        #expect(feed.build == 101)
        #expect(feed.downloadURL.host == "github.com")
        #expect(feed.date == "2026-12-27")
        #expect(try UpdateFeed.parse(Self.feed(schema: nil)).schema == 1, "missing schema = 1")
    }

    @Test func refusesBadFeeds() {
        #expect(throws: UpdateFeed.ParseError.unknownSchema(2)) { try UpdateFeed.parse(Self.feed(schema: 2)) }
        #expect(throws: UpdateFeed.ParseError.notJSON) { try UpdateFeed.parse(Data("<html>".utf8)) }
        #expect(throws: UpdateFeed.ParseError.invalid("downloadURL")) {
            try UpdateFeed.parse(Self.feed(download: "http://github.com/x.dmg"))
        }
        #expect(throws: UpdateFeed.ParseError.invalid("downloadURL")) {
            try UpdateFeed.parse(Self.feed(download: "https://evil.example/MergeCue.dmg"))
        }
        #expect(throws: UpdateFeed.ParseError.invalid("releaseNotesURL")) {
            try UpdateFeed.parse(Self.feed(notes: "https://evil.example/notes"))
        }
        #expect(throws: UpdateFeed.ParseError.invalid("version")) { try UpdateFeed.parse(Self.feed(version: "1.0")) }
        #expect(throws: UpdateFeed.ParseError.invalid("build")) { try UpdateFeed.parse(Self.feed(build: 0)) }
        #expect(throws: UpdateFeed.ParseError.invalid("build")) { try UpdateFeed.parse(Data(#"{"version":"1.0.0"}"#.utf8)) }
        #expect(throws: UpdateFeed.ParseError.tooLarge) { try UpdateFeed.parse(Data(count: UpdateFeed.maxBytes + 1)) }
        // The configured website's own host is allowed too.
        #expect((try? UpdateFeed.parse(Self.feed(download: "https://get.example.dev/MergeCue.dmg"), siteHosts: ["get.example.dev"])) != nil)
    }

    // MARK: Trust (S2-H2)

    @Test func noSiteHostIsBuiltIn() {
        // An unconfigured build trusts no website, not even the planned domain.
        #expect(throws: UpdateFeed.ParseError.invalid("downloadURL")) {
            try UpdateFeed.parse(Self.feed(download: "https://mergecue.app/download/1.0.1"))
        }
        let site = UpdateFeed.siteHosts(website: URL(string: "https://mergecue.app"), feed: URL(string: "https://mergecue.app/version.json"))
        #expect(site == ["mergecue.app", "www.mergecue.app"])
        #expect((try? UpdateFeed.parse(Self.feed(download: "https://www.mergecue.app/download/1.0.1"), siteHosts: site)) != nil)
        #expect(UpdateFeed.siteHosts(website: nil, feed: nil).isEmpty)
        #expect(UpdateFeed.siteHosts(website: URL(string: "https://www.example.dev"), feed: nil) == ["www.example.dev", "example.dev"])
    }

    @Test func githubOnlyUnderThisProjectsReleases() {
        let refused = [
            "https://github.com/someone-else/mergecue-app/releases/download/v1.0.1/MergeCue.dmg",
            "https://github.com/thiagocenturion/mergecue-app/archive/main.zip",
            "https://github.com/thiagocenturion/mergecue-app/releases/../../evil/x.dmg",
            "https://github.com/thiagocenturion/mergecue-app/releases/%2E%2E/%2E%2E/evil/x.dmg",
            "https://github.com/thiagocenturion/mergecue-app/releases%2F..%2F..%2Fevil",
            "https://github.com:8443/thiagocenturion/mergecue-app/releases/download/v1.0.1/MergeCue.dmg",
            "https://user@github.com/thiagocenturion/mergecue-app/releases/download/v1.0.1/MergeCue.dmg",
            "https://gist.github.com/thiagocenturion/mergecue-app/releases/x",
        ]
        for link in refused {
            #expect(UpdateFeed.allowedURL(link, hosts: []) == nil, "\(link)")
        }
        #expect(UpdateFeed.allowedURL("https://github.com/thiagocenturion/mergecue-app/releases/download/v1.0.1/MergeCue-1.0.1.dmg", hosts: []) != nil)
        #expect(UpdateFeed.allowedURL("https://github.com/thiagocenturion/mergecue-app/releases/tag/v1.0.1", hosts: []) != nil)
    }

    @Test func feedBodyIsCappedWhileStreaming() async throws {
        struct Bytes: AsyncSequence {
            typealias Element = UInt8
            let count: Int
            struct AsyncIterator: AsyncIteratorProtocol {
                var left: Int
                mutating func next() async -> UInt8? {
                    guard left > 0 else { return nil }
                    left -= 1
                    return 0x20
                }
            }
            func makeAsyncIterator() -> AsyncIterator { AsyncIterator(left: count) }
        }
        let small = try await UpdateChecker.boundedBody(Bytes(count: 10), expectedLength: 10)
        #expect(small.count == 10)
        await #expect(throws: URLError.self) {
            try await UpdateChecker.boundedBody(Bytes(count: UpdateFeed.maxBytes + 1), expectedLength: -1)
        }
        await #expect(throws: URLError.self) {
            try await UpdateChecker.boundedBody(Bytes(count: 1), expectedLength: Int64(UpdateFeed.maxBytes) + 1)
        }
    }

    @Test func emptyReleaseValuesHideUpdatesAndWebLinks() {
        let configuration = AppConfiguration.fromInfoDictionary([
            "MCWebsiteURL": "", "MCUpdateFeedURL": "", "MCSupportEmail": "",
        ])
        #expect(configuration.websiteURL == nil)
        #expect(configuration.updateFeedURL == nil)
        #expect(configuration.legal == nil)
        #expect(configuration.helpURL == nil)
        #expect(configuration.supportMailURL == nil)
        var environment = EnvironmentRecorder().environment
        environment.configuration = configuration
        let model = AppModel(backend: MergeCuePreview.makeBackend(variant: .standard, now: testNow), environment: environment)
        #expect(!model.updatesConfigured)
    }

    // MARK: Comparison

    @Test func buildDecides() throws {
        let feed = try UpdateFeed.parse(Self.feed(build: 101))
        #expect(UpdateComparison.availability(feed: feed, currentVersion: "1.0.0", currentBuild: "100", system: Self.macOS15)
            == .available(UpdateOffer(version: "1.0.1", build: 101, downloadURL: feed.downloadURL, releaseNotesURL: feed.releaseNotesURL)))
        #expect(UpdateComparison.availability(feed: feed, currentVersion: "1.0.1", currentBuild: "101", system: Self.macOS15)
            == .upToDate(version: "1.0.1"))
        // A rollback feed is "up to date".
        #expect(UpdateComparison.availability(feed: feed, currentVersion: "1.0.2", currentBuild: "102", system: Self.macOS15)
            == .upToDate(version: "1.0.2"))
    }

    @Test func nonNumericBuildFallsBackToVersions() throws {
        let feed = try UpdateFeed.parse(Self.feed(build: 101, version: "1.0.1"))
        if case .available = UpdateComparison.availability(feed: feed, currentVersion: "1.0.0", currentBuild: "abc", system: Self.macOS15) {} else {
            Issue.record("1.0.1 > 1.0.0")
        }
        #expect(UpdateComparison.availability(feed: feed, currentVersion: "1.0.10", currentBuild: nil, system: Self.macOS15)
            == .upToDate(version: "1.0.10"))
    }

    @Test func olderMacOSIsToldInsteadOfOfferedTheDownload() throws {
        let feed = try UpdateFeed.parse(Self.feed(minimum: "16.0"))
        #expect(UpdateComparison.availability(feed: feed, currentVersion: "1.0.0", currentBuild: "100", system: Self.macOS15)
            == .requiresNewerMacOS(version: "1.0.1", minimum: "16.0"))
        #expect(UpdateCopy.result(.requiresNewerMacOS(version: "1.0.1", minimum: "16.0")) == "MergeCue 1.0.1 needs macOS 16.0 or later.")
    }

    @Test func weeklyThrottle() {
        let now = testNow
        #expect(UpdateComparison.isDue(lastCheck: nil, now: now))
        #expect(!UpdateComparison.isDue(lastCheck: now.addingTimeInterval(-6 * 86_400), now: now))
        #expect(UpdateComparison.isDue(lastCheck: now.addingTimeInterval(-7 * 86_400), now: now))
        #expect(UpdateComparison.isDue(lastCheck: now.addingTimeInterval(3_600), now: now), "a clock moved back checks again")
    }

    @Test func requestCarriesNoIdentifiers() {
        let request = UpdateChecker.request(for: URL(string: "https://mergecue.app/version.json")!)
        #expect(request.httpMethod == "GET")
        #expect(request.url?.query == nil)
        #expect(request.value(forHTTPHeaderField: "Accept") == "application/json")
        #expect(!request.httpShouldHandleCookies)
        #expect(request.timeoutInterval == 15)
    }

    // MARK: Model

    func model(feed: Data, status: Int = 200, preferences: PreferenceStore = .inMemory(), build: String = "100") async -> AppModel {
        var environment = EnvironmentRecorder().environment
        environment.preferences = preferences
        environment.configuration = AppConfiguration(websiteURL: URL(string: "https://mergecue.app"),
                                                     updateFeedURL: URL(string: "https://mergecue.app/version.json"),
                                                     version: "1.0.0", build: build)
        environment.systemVersion = Self.macOS15
        environment.updateFetch = { request in
            (feed, HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
        }
        let model = AppModel(backend: MergeCuePreview.makeBackend(variant: .standard, now: testNow), environment: environment)
        await model.reload()
        return model
    }

    @Test func manualCheckShowsTheResult() async {
        let model = await model(feed: Self.feed())
        let result = await model.checkForUpdates()
        guard case .available(let offer) = result else {
            Issue.record("expected available, got \(result)")
            return
        }
        #expect(model.updateStatus == .checked(result))
        #expect(UpdateCopy.result(result) == "MergeCue 1.0.1 is available.")
        #expect(offer.downloadURL.absoluteString.hasSuffix("MergeCue-1.0.1.dmg"))
        let failing = await self.model(feed: Self.feed(), status: 404)
        #expect(await failing.checkForUpdates() == .failed)
        #expect(UpdateCopy.result(.failed) == "Couldn't check for updates. Try again later.")
    }

    @Test func automaticCheckShowsTheBannerOnceAWeekAndRemembersADismissedBuild() async {
        let preferences = PreferenceStore.inMemory()
        let model = await model(feed: Self.feed(build: 101), preferences: preferences)
        await model.checkForUpdatesIfDue()
        #expect(model.updateBanner?.build == 101)
        model.dismissUpdateBanner()
        #expect(model.updateBanner == nil)
        #expect(preferences.load(UIPreferenceKeys.dismissedUpdateBuild) == "101")
        #expect(preferences.load(UIPreferenceKeys.lastUpdateCheckAt) != nil)
        // Not due again for a week.
        await model.checkForUpdatesIfDue()
        #expect(model.updateBanner == nil)
        // Due, same build: still dismissed. A newer build shows again.
        preferences.save(UIPreferenceKeys.lastUpdateCheckAt, nil)
        await model.checkForUpdatesIfDue()
        #expect(model.updateBanner == nil)
        let newer = await self.model(feed: Self.feed(build: 102, version: "1.0.2"), preferences: preferences)
        preferences.save(UIPreferenceKeys.lastUpdateCheckAt, nil)
        await newer.checkForUpdatesIfDue()
        #expect(newer.updateBanner?.build == 102)
    }

    @Test func automaticChecksCanBeTurnedOff() async {
        let preferences = PreferenceStore.inMemory()
        let model = await model(feed: Self.feed(), preferences: preferences)
        #expect(model.automaticUpdateChecks, "on by default")
        model.automaticUpdateChecks = false
        #expect(preferences.load(UIPreferenceKeys.automaticUpdateChecks) == "0")
        await model.checkForUpdatesIfDue()
        #expect(model.updateBanner == nil)
        #expect(preferences.load(UIPreferenceKeys.lastUpdateCheckAt) == nil)
    }

    // MARK: Menus

    @Test func menusFollowTheConfiguration() {
        #expect(!AppMenuContent.showsCheckForUpdates(.unconfigured))
        #expect(AppMenuContent.showsCheckForUpdates(.preview))
        let bare = AppMenuContent.helpItems(.unconfigured).compactMap { $0?.title }
        #expect(bare == ["How to Use This Screen", "Acknowledgements"], "only the bundled notices without a website")
        let full = AppMenuContent.helpItems(.preview).map { $0?.title }
        #expect(full == ["How to Use This Screen", "MergeCue Help", "Contact Support…", nil, "Privacy Policy", "Terms and License Agreement", "Acknowledgements"])
        #expect(AppConfiguration.preview.helpURL?.absoluteString == "https://mergecue.app/help/")
        let slashed = AppConfiguration.fromInfoDictionary(["MCWebsiteURL": "https://example.test/"])
        #expect(slashed.helpURL?.absoluteString == "https://example.test/help/", "the help center, one slash")
        let mail = AppConfiguration.preview.supportMailURL?.absoluteString ?? ""
        #expect(mail.hasPrefix("mailto:support@mergecue.app?subject="))
        #expect(mail.contains("1.0.0"))
    }

    @Test func supportEmailIsValidated() {
        #expect(AppConfiguration.fromInfoDictionary(["MCSupportEmail": "support@mergecue.app"]).supportEmail == "support@mergecue.app")
        #expect(AppConfiguration.fromInfoDictionary(["MCSupportEmail": "not an email"]).supportEmail == nil)
        #expect(AppConfiguration.fromInfoDictionary(["MCSupportEmail": "a@b.c?cc=x@y.z"]).supportEmail == nil)
        #expect(AppConfiguration.fromInfoDictionary(["MCUpdateFeedURL": "http://mergecue.app/version.json"]).updateFeedURL == nil)
    }
}
