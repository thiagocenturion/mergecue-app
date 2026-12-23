import AppKit
import MergeCueCore
import MergeCueRuntime
import SwiftUI
import Synchronization
import UserNotifications

/// Keys of the app's own preferences (UserDefaults).
public nonisolated enum LaunchPreferences {
    /// "live" or "demo": the mode chosen with Settings › General › Demo mode (launch arguments and
    /// `MERGECUE_BACKEND` take precedence).
    public static let backendModeKey = "MergeCueBackendMode"
    /// Set once the owner finished or closed the setup assistant.
    public static let onboardingCompletedKey = "MergeCueOnboardingCompleted.v1"
}

/// The app shell: builds the backend (async: the engine runtime starts its IPC server), the `AppModel`, the menu
/// bar status item + popover and the main window; forwards wake-ups, notification clicks and quitting to the backend.
///
/// ```swift
/// let delegate = MergeCueAppDelegate(asyncBackendFactory: { try await EngineBackend.launch(mode: .live, appVersion: "1.0") })
/// NSApplication.shared.delegate = delegate
/// NSApplication.shared.run()
/// ```
public final class MergeCueAppDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    public typealias BackendFactory = @MainActor () async throws -> any AppBackend

    private let backendFactory: BackendFactory
    public private(set) var model: AppModel?
    public private(set) var backend: (any AppBackend)?
    private var statusController: StatusItemController?
    private var windowController: MainWindowController?
    private var wakeObserver: NSObjectProtocol?
    private var activeObserver: NSObjectProtocol?
    private var pendingNotification: (changeRequestID: String?, attentionIDs: [String], topics: [String])?
    private var isTerminating = false
    private var backendStopped = false
    /// SIGTERM/SIGINT (`kill`, `pkill`, logout scripts) quit through `applicationShouldTerminate`, so the runtime
    /// stops and removes its IPC socket instead of leaving it behind.
    private var signalSources: [DispatchSourceSignal] = []
    /// Opens the main window right after launch (otherwise the app starts in the menu bar only).
    public var showsWindowOnLaunch = false
    /// Offer the setup assistant on the first live launch without accounts.
    public var offersOnboarding = true
    /// Arguments for relaunching into another mode (Settings › General › Demo mode). Nil disables switching.
    public var relaunchArguments: ((BackendMode) -> [String])? = { mode in ["--\(mode.rawValue)", "--show-window"] }

    /// A synchronous backend (preview, snapshots).
    public convenience init(backendFactory: @escaping @MainActor () -> any AppBackend) {
        self.init(asyncBackendFactory: { backendFactory() })
    }

    public init(asyncBackendFactory: @escaping BackendFactory) {
        self.backendFactory = asyncBackendFactory
        super.init()
    }

    public func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        if Bundle.main.bundleURL.pathExtension != "app", let icon = AppIconImage.image {
            NSApp.applicationIconImage = icon
        }
        if UserNotificationDeliverer.isAvailable {
            // Set before launch finishes so a click that launched the app is delivered too.
            UNUserNotificationCenter.current().delegate = self
        }
        installTerminationSignalHandlers()
        Task { await launch() }
    }

    private func installTerminationSignalHandlers() {
        for signalNumber in [SIGTERM, SIGINT] {
            signal(signalNumber, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: signalNumber, queue: .main)
            source.setEventHandler {
                MCLog(category: "ui").notice("signal \(signalNumber) received; quitting")
                NSApp.terminate(nil)
            }
            source.resume()
            signalSources.append(source)
        }
    }

    private func launch() async {
        let backend: any AppBackend
        do {
            backend = try await backendFactory()
        } catch {
            if resolveLaunchError(error) {
                // A new database has no accounts: show the window, not just the menu bar icon.
                showsWindowOnLaunch = true
                await launch()
            } else {
                NSApp.terminate(nil)
            }
            return
        }
        self.backend = backend
        let model = AppModel(backend: backend, environment: .withSystemServices())
        self.model = model
        model.quitHandler = { NSApp.terminate(nil) }

        let windowController = MainWindowController(model: model)
        self.windowController = windowController
        model.openMainWindowHandler = { [weak windowController] in windowController?.show() }
        model.onboardingCompletedHandler = { UserDefaults.standard.set(true, forKey: LaunchPreferences.onboardingCompletedKey) }
        if relaunchArguments != nil, backend.mode != .preview {
            model.switchModeHandler = { [weak self] mode in self?.relaunch(into: mode) }
        }

        let statusController = StatusItemController(model: model, actions: StatusMenuActions(
            openMainWindow: { [weak model] in model?.showScreen(model?.screen ?? .inbox) },
            openSettings: { [weak model] in model?.showSettings() },
            quit: { NSApp.terminate(nil) }
        ))
        self.statusController = statusController
        model.closePopoverHandler = { [weak statusController] in statusController?.closePopover() }
        NSApp.mainMenu = MainMenuBuilder.makeMenu(model: model)

        activeObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { [weak model] _ in
            // Back from the checkout in the browser (payments.md P2).
            Task { @MainActor in await model?.checkPurchaseIfWaiting() }
        }
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak model] _ in
            Task { await backend.handleSystemWake() }
            Task { await model?.refreshLicenseIfDue() }
        }

        model.offersScreenGuides = true
        await model.start()
        let needsOnboarding = offersOnboarding && backend.mode == .live && model.state.accounts.isEmpty
            && !UserDefaults.standard.bool(forKey: LaunchPreferences.onboardingCompletedKey)
        if needsOnboarding {
            model.showOnboarding()
        } else if showsWindowOnLaunch || !model.installLocation.isInstalled {
            // Opened from the disk image (F2): show the window, so the move-to-Applications banner is seen at launch.
            model.showScreen(.inbox, offersGuide: pendingNotification == nil)
        }
        if let pending = pendingNotification {
            pendingNotification = nil
            model.openNotification(changeRequestID: pending.changeRequestID, attentionIDs: pending.attentionIDs, topics: pending.topics)
        }
    }

    public func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        model?.showScreen(model?.screen ?? .inbox)
        return true
    }

    public func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    /// Stops the backend (IPC socket removed) before quitting, bounded so quitting never hangs. The first request
    /// is cancelled, the backend stops outside AppKit's termination loop, then the app terminates for real.
    public func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let backend, !backendStopped else { return .terminateNow }
        guard !isTerminating else { return .terminateCancel }
        isTerminating = true
        model?.stop()
        let log = MCLog(category: "ui")
        log.notice("quitting: stopping the backend")
        Task {
            await Self.shutdown(backend, timeout: .seconds(5))
            log.notice("backend stopped; terminating")
            self.backendStopped = true
            NSApp.terminate(nil)
        }
        return .terminateCancel
    }

    public func applicationWillTerminate(_ notification: Notification) {
        model?.stop()
        if let wakeObserver { NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver) }
        if let activeObserver { NotificationCenter.default.removeObserver(activeObserver) }
    }

    /// Opens the main window (e.g. from a notification or URL handler).
    public func showMainWindow() {
        model?.showScreen(model?.screen ?? .inbox)
    }

    /// Waits for `backend.shutdown()` at most `timeout` (a hung stop must not keep the app from quitting).
    private static func shutdown(_ backend: any AppBackend, timeout: Duration) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let resumed = Mutex(false)
            let finish: @Sendable () -> Void = {
                let first = resumed.withLock { done in
                    defer { done = true }
                    return !done
                }
                if first { continuation.resume() }
            }
            Task.detached {
                await backend.shutdown()
                finish()
            }
            Task.detached {
                try? await Task.sleep(for: timeout)
                finish()
            }
        }
    }

    // MARK: Mode switching

    /// Stops this instance's backend, starts a new instance in `mode` and quits.
    private func relaunch(into mode: BackendMode) {
        guard let arguments = relaunchArguments?(mode) else { return }
        UserDefaults.standard.set(mode.rawValue, forKey: LaunchPreferences.backendModeKey)
        let bundleURL = Bundle.main.bundleURL
        guard bundleURL.pathExtension == "app" else {
            model?.showBanner(.attention, "Saved. Relaunch MergeCue with \(arguments.first ?? "") to switch (development build).")
            return
        }
        isTerminating = true
        model?.stop()
        Task {
            if let backend { await Self.shutdown(backend, timeout: .seconds(5)) }
            self.backendStopped = true
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.createsNewApplicationInstance = true
            configuration.arguments = arguments
            do {
                _ = try await NSWorkspace.shared.openApplication(at: bundleURL, configuration: configuration)
            } catch {
                MCLog(category: "ui").error("Relaunch failed: \(error.localizedDescription)")
            }
            NSApp.terminate(nil)
        }
    }

    // MARK: Launch errors

    /// Explains why MergeCue can't open. Returns true when the owner chose a way out and launching can be tried again.
    private func resolveLaunchError(_ error: any Error) -> Bool {
        let others = NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "")
            .filter { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }
        let problem = LaunchProblem(error, otherCopyIsRunning: !others.isEmpty)
        NSApp.activate()
        while true {
            let alert = NSAlert()
            alert.alertStyle = problem.isCritical ? .critical : .warning
            alert.messageText = problem.title
            alert.informativeText = problem.message
            for action in problem.actions { alert.addButton(withTitle: action.title) }
            let index = alert.runModal().rawValue - NSApplication.ModalResponse.alertFirstButtonReturn.rawValue
            switch problem.actions.indices.contains(index) ? problem.actions[index] : .quit {
            case .startNewDatabase(let path):
                do {
                    try MergeCueRuntime.setAsideDatabase(atPath: path)
                    return true
                } catch {
                    return resolveLaunchError(error)
                }
            case .showInFinder(let path):
                NSWorkspace.shared.activateFileViewerSelecting([URL(filePath: path)])
            case .quit:
                if case RuntimeError.alreadyRunning? = error as? RuntimeError { others.first?.activate() }
                return false
            }
        }
    }

    // MARK: Notifications

    /// Notification click → the item (or change request) in the main window, via the deep-link `userInfo`.
    public nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let info = response.notification.request.content.userInfo
        let changeRequestID = info[UserNotificationDeliverer.Keys.changeRequestID] as? String
            ?? (info[UserNotificationDeliverer.Keys.deepLink] as? String).flatMap(Self.changeRequestID(fromDeepLink:))
        let attentionIDs = info[UserNotificationDeliverer.Keys.attentionItemIDs] as? [String] ?? []
        let topics = info[UserNotificationDeliverer.Keys.topics] as? [String] ?? []
        await MainActor.run {
            self.openNotification(changeRequestID: changeRequestID, attentionIDs: attentionIDs, topics: topics)
        }
    }

    /// Show banners while MergeCue is frontmost too.
    public nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async
        -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    nonisolated static func changeRequestID(fromDeepLink link: String) -> String? {
        guard let url = URL(string: link), url.scheme == "mergecue", url.host() == "change-request" else { return nil }
        let id = String(url.path(percentEncoded: false).drop(while: { $0 == "/" }))
        return id.isEmpty ? nil : id
    }

    private func openNotification(changeRequestID: String?, attentionIDs: [String], topics: [String]) {
        guard let model else {
            pendingNotification = (changeRequestID, attentionIDs, topics)
            return
        }
        model.openNotification(changeRequestID: changeRequestID, attentionIDs: attentionIDs, topics: topics)
    }
}

/// The main menu: app menu (About, Check for Updates), File (close tab, all tabs or the window), Edit (text editing in
/// fields), View (⌘1–⌘6, ⌘R), Window and Help (help, support, legal pages, acknowledgements).
enum MainMenuBuilder {
    static func makeMenu(model: AppModel) -> NSMenu {
        let main = NSMenu()

        let appItem = NSMenuItem()
        let appMenu = NSMenu(title: "MergeCue")
        appMenu.addItem(MenuItemFactory.item(title: "About MergeCue") { model.showSettings(.about) })
        if AppMenuContent.showsCheckForUpdates(model.configuration) {
            appMenu.addItem(MenuItemFactory.item(title: "Check for Updates…") { model.checkForUpdatesFromMenu() })
        }
        appMenu.addItem(.separator())
        appMenu.addItem(MenuItemFactory.item(title: "Settings…", key: ",") { model.showSettings() })
        appMenu.addItem(.separator())
        appMenu.addItem(NSMenuItem(title: "Hide MergeCue", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h"))
        let hideOthers = NSMenuItem(title: "Hide Others", action: #selector(NSApplication.hideOtherApplications(_:)), keyEquivalent: "h")
        hideOthers.keyEquivalentModifierMask = [.command, .option]
        appMenu.addItem(hideOthers)
        appMenu.addItem(NSMenuItem(title: "Show All", action: #selector(NSApplication.unhideAllApplications(_:)), keyEquivalent: ""))
        appMenu.addItem(.separator())
        appMenu.addItem(NSMenuItem(title: "Quit MergeCue", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        appItem.submenu = appMenu
        main.addItem(appItem)

        let fileItem = NSMenuItem()
        let file = NSMenu(title: "File")
        // ⌘W closes the open detail tab and, with none open, the window, as in a browser (D73).
        file.addItem(MenuItemFactory.item(title: "Close Tab", key: "w") {
            if NSApp.keyWindow?.windowController is MainWindowController, model.closeCurrentDetail() { return }
            NSApp.sendAction(#selector(NSWindow.performClose(_:)), to: nil, from: nil)
        })
        file.addItem(MenuItemFactory.item(title: "Close All Tabs", key: "w", modifiers: [.command, .option]) {
            guard NSApp.keyWindow?.windowController is MainWindowController else { return }
            model.closeAllDetailTabs()
        })
        file.addItem(NSMenuItem(title: "Close Window", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "W"))
        fileItem.submenu = file
        main.addItem(fileItem)

        let editItem = NSMenuItem()
        let edit = NSMenu(title: "Edit")
        edit.addItem(NSMenuItem(title: "Undo", action: Selector(("undo:")), keyEquivalent: "z"))
        let redo = NSMenuItem(title: "Redo", action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        edit.addItem(redo)
        edit.addItem(.separator())
        edit.addItem(NSMenuItem(title: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x"))
        edit.addItem(NSMenuItem(title: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c"))
        edit.addItem(NSMenuItem(title: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v"))
        edit.addItem(NSMenuItem(title: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a"))
        editItem.submenu = edit
        main.addItem(editItem)

        let viewItem = NSMenuItem()
        let view = NSMenu(title: "View")
        for screen in MainScreen.allCases {
            view.addItem(MenuItemFactory.item(title: screen.title, key: String(screen.shortcutDigit)) { model.showScreen(screen) })
        }
        view.addItem(.separator())
        view.addItem(MenuItemFactory.item(title: "Search Inbox", key: "k") { model.searchInbox() })
        view.addItem(MenuItemFactory.item(title: "Refresh", key: "r") { Task { await model.refresh() } })
        viewItem.submenu = view
        main.addItem(viewItem)

        let windowItem = NSMenuItem()
        let window = NSMenu(title: "Window")
        window.addItem(NSMenuItem(title: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m"))
        windowItem.submenu = window
        main.addItem(windowItem)
        NSApp.windowsMenu = window

        let helpItem = NSMenuItem()
        let help = AppMenuContent.helpMenu(model: model)
        helpItem.submenu = help
        main.addItem(helpItem)
        NSApp.helpMenu = help
        return main
    }
}
