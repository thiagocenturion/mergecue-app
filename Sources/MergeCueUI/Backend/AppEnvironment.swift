import AgentHandoff
import AppKit
import Foundation
import MergeCueCore
import MergeCueLicensing
import Observation
import SwiftUI

/// Side effects the model performs outside the backend (injectable for tests and snapshots).
public struct AppEnvironment {
    public var now: () -> Date
    public var copyToPasteboard: (String) -> Void
    public var openURL: (URL) -> Void
    public var autoDismissBanners: Bool
    /// How often relative times refresh; nil disables the ticker.
    public var tickInterval: Duration?
    /// The Mac user's full name for the greeting (`NSFullUserName()`); nil falls back to the account display name.
    public var userFullName: String?
    /// Where UI preferences (text size, global shortcut) persist. In memory unless `withSystemServices()`.
    public var preferences: PreferenceStore = .inMemory()
    /// Speaks a message to assistive technologies (VoiceOver announcement). Inert unless `withSystemServices()`.
    public var announce: (String, Tone) -> Void = { _, _ in }
    /// Reads the app's notification permission from macOS; nil where it can't be known (no app bundle, tests).
    public var notificationPermission: (() async -> NotificationPermission)?
    /// Opens System Settings › Notifications › MergeCue.
    public var openNotificationSettings: (() -> Void)?
    /// Animates state changes (off in tests and snapshots, which render a single frame).
    public var animatesChanges = false
    /// Applies Settings › General › Appearance to the whole app (`NSApp.appearance`). Inert in tests and snapshots.
    public var applyAppearance: (AppearancePreference) -> Void = { _ in }
    /// The app on this Mac that opens links of a URL scheme ("claude", "codex"), for "Open in" the agent's desktop
    /// app (D71). Finds nothing unless `withSystemServices()`, so tests and snapshots never see or launch an app.
    public var desktopAppURL: (String) -> URL? = { _ in nil }
    /// Licensing (D96). nil in tests and snapshots (licensing off, no Keychain); `withSystemServices()` uses
    /// `LicenseService.live()`, which is itself off unless the build's Info.plist configures it.
    public var licenseService: LicenseService?
    /// Reads the owner's Claude Code and Codex skills once they allow it (D106). nil in tests and snapshots unless
    /// injected (temporary folders), so the real home is never read there.
    public var skillDiscovery: SkillDiscovery?
    /// Shows a file in Finder (a skill's "Reveal in Finder"). Inert unless `withSystemServices()`.
    public var revealInFinder: (URL) -> Void = { _ in }
    /// The build's website, update feed, support e-mail and version (Info.plist). Unconfigured in tests and
    /// snapshots; `.system` reads the running app's.
    public var configuration: AppConfiguration = .unconfigured
    /// Fetches the update feed (B11). nil in tests and snapshots unless injected; `withSystemServices()` uses an
    /// ephemeral URLSession.
    public var updateFetch: UpdateChecker.Fetch?
    /// Days, weekends and the digest time are evaluated in this calendar (tests pin one).
    public var calendar: Calendar = .current
    /// Delivers the morning digest (D116). nil in tests and snapshots unless injected; `withSystemServices()`
    /// posts a macOS notification.
    public var deliverMorningDigest: ((MorningDigestNotification) async -> Void)?
    /// Where the running app bundle lives (F2): `.installed` in tests and snapshots unless injected;
    /// `withSystemServices()` reads `Bundle.main`.
    public var installLocation: InstallLocation = .installed
    /// The running app bundle, shown in Finder by the move-to-Applications banner. nil in tests and snapshots.
    public var appBundleURL: URL?
    /// Whether git can run (F6). Always available in tests and snapshots unless injected; `withSystemServices()` asks
    /// `GitAvailability.current()` (never the /usr/bin/git shim itself).
    public var gitAvailability: () -> GitAvailability = { .available }
    /// Opens Apple's Command Line Tools installer (`xcode-select --install`). Inert unless `withSystemServices()`.
    public var installCommandLineTools: () -> Void = {}
    /// The running macOS, for the feed's minimum system version.
    public var systemVersion: OperatingSystemVersion = ProcessInfo.processInfo.operatingSystemVersion

    public init(now: @escaping () -> Date, copyToPasteboard: @escaping (String) -> Void, openURL: @escaping (URL) -> Void,
                autoDismissBanners: Bool, tickInterval: Duration?, userFullName: String? = nil) {
        self.now = now
        self.copyToPasteboard = copyToPasteboard
        self.openURL = openURL
        self.autoDismissBanners = autoDismissBanners
        self.tickInterval = tickInterval
        self.userFullName = userFullName
    }

    /// Real clock, the general pasteboard and the default browser.
    public static var system: AppEnvironment {
        AppEnvironment(
            now: { Date() },
            copyToPasteboard: { text in
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(text, forType: .string)
            },
            openURL: { url in NSWorkspace.shared.open(url) },
            autoDismissBanners: true,
            tickInterval: .seconds(30),
            userFullName: NSFullUserName()
        )
        .configured(.main)
        .animating()
    }

    /// Frozen clock, no side effects (tests, snapshots).
    public static func fixed(now: Date, copied: ((String) -> Void)? = nil, userFullName: String? = nil) -> AppEnvironment {
        AppEnvironment(now: { now }, copyToPasteboard: copied ?? { _ in }, openURL: { _ in }, autoDismissBanners: false, tickInterval: nil,
                       userFullName: userFullName)
    }
}

extension AppEnvironment {
    /// The same environment with `configuration`.
    func configured(_ configuration: AppConfiguration) -> AppEnvironment {
        var copy = self
        copy.configuration = configuration
        return copy
    }

    /// The same environment with animated state changes.
    func animating() -> AppEnvironment {
        var copy = self
        copy.animatesChanges = true
        return copy
    }

    /// `.system` plus the services only the installed app uses: persisted preferences, VoiceOver announcements and
    /// the real notification permission.
    public static func withSystemServices() -> AppEnvironment {
        var environment = AppEnvironment.system
        environment.preferences = .userDefaults
        environment.announce = { message, tone in AccessibilityAnnouncer.announce(message, tone: tone) }
        environment.applyAppearance = { preference in NSApp?.appearance = preference.nsAppearance }
        environment.notificationPermission = { await NotificationPermission.current() }
        environment.openNotificationSettings = { NotificationPermission.openSystemSettings() }
        environment.licenseService = LicenseService.live()
        environment.updateFetch = UpdateChecker.liveFetch
        environment.skillDiscovery = SkillDiscovery(configuration: .live())
        environment.revealInFinder = { url in NSWorkspace.shared.activateFileViewerSelecting([url]) }
        environment.deliverMorningDigest = { await MorningDigestNotification.deliver($0) }
        environment.appBundleURL = Bundle.main.bundleURL
        environment.installLocation = .of(bundleURL: Bundle.main.bundleURL)
        environment.gitAvailability = { GitAvailability.current() }
        environment.installCommandLineTools = {
            let process = Process()
            process.executableURL = URL(filePath: "/usr/bin/xcode-select")
            process.arguments = ["--install"]
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            try? process.run()
        }
        environment.desktopAppURL = { scheme in
            URL(string: scheme + "://").flatMap { NSWorkspace.shared.urlForApplication(toOpen: $0) }
        }
        return environment
    }
}
