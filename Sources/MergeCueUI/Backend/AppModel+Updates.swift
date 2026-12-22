import Foundation

/// Where a manual check stands (Settings › About).
public nonisolated enum UpdateStatus: Sendable, Hashable {
    case idle
    case checking
    case checked(UpdateAvailability)
}

/// Check for Updates (B11, docs/launch/release/updates.md): reads the website's version.json, tells the owner about
/// a newer build and opens its download page. Never downloads or installs anything.
extension AppModel {
    /// Hidden (menu item, About button, Settings toggle) when the build has no https feed URL.
    public var updatesConfigured: Bool { configuration.updateFeedURL != nil }

    private var updateChecker: UpdateChecker? {
        guard let url = configuration.updateFeedURL, let fetch = environment.updateFetch else { return nil }
        return UpdateChecker(feedURL: url, fetch: fetch)
    }

    /// The build's own site hosts (S2-H2): nothing is trusted that the build doesn't configure.
    private var updateSiteHosts: Set<String> {
        UpdateFeed.siteHosts(website: configuration.websiteURL, feed: configuration.updateFeedURL)
    }

    /// App menu › Check for Updates…: Settings › About shows the result inline (no alert).
    public func checkForUpdatesFromMenu() {
        showSettings(.about)
        Task { await checkForUpdates() }
    }

    /// A check the owner asked for. The result stays in Settings › About.
    @discardableResult
    public func checkForUpdates() async -> UpdateAvailability {
        guard updatesConfigured else { return .failed }
        updateStatus = .checking
        let result = await runUpdateCheck()
        updateStatus = .checked(result)
        // A manual check found what the banner would say: no need for both.
        if case .available = result { updateBanner = nil }
        return result
    }

    /// Automatic: at most once every 7 days, only when on. A newer build shows the banner unless that build was
    /// dismissed.
    public func checkForUpdatesIfDue() async {
        guard updatesConfigured, automaticUpdateChecks,
              UpdateComparison.isDue(lastCheck: lastUpdateCheckAt, now: environment.now()) else { return }
        let result = await runUpdateCheck()
        if case .available(let offer) = result, offer.build != dismissedUpdateBuild {
            updateBanner = offer
        }
    }

    /// Launch, then an hourly look that only asks when a check is due.
    func startUpdateChecks() {
        guard updatesConfigured, updateTimerTask == nil else { return }
        updateTimerTask = Task { [weak self] in
            await self?.checkForUpdatesIfDue()
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(3600))
                guard !Task.isCancelled else { return }
                await self?.checkForUpdatesIfDue()
            }
        }
    }

    /// Opens the download page in the browser (https, allowed hosts only: the feed was validated).
    public func downloadUpdate(_ offer: UpdateOffer) {
        openAppLink(offer.downloadURL)
    }

    public func openReleaseNotes(_ offer: UpdateOffer) {
        if let url = offer.releaseNotesURL { openAppLink(url) }
    }

    /// Closes the banner and remembers the build, so only a newer one shows again.
    public func dismissUpdateBanner() {
        if let build = updateBanner?.build {
            environment.preferences.save(UIPreferenceKeys.dismissedUpdateBuild, String(build))
        }
        updateBanner = nil
    }

    // MARK: Internals

    private func runUpdateCheck() async -> UpdateAvailability {
        guard let checker = updateChecker else { return .failed }
        let result = await checker.check(currentVersion: configuration.version, currentBuild: configuration.build,
                                         system: environment.systemVersion, siteHosts: updateSiteHosts)
        if result != .failed {
            environment.preferences.save(UIPreferenceKeys.lastUpdateCheckAt, String(environment.now().timeIntervalSince1970))
        }
        return result
    }

    var lastUpdateCheckAt: Date? {
        environment.preferences.load(UIPreferenceKeys.lastUpdateCheckAt).flatMap(TimeInterval.init).map(Date.init(timeIntervalSince1970:))
    }

    var dismissedUpdateBuild: Int? {
        environment.preferences.load(UIPreferenceKeys.dismissedUpdateBuild).flatMap { Int($0) }
    }
}
