import AgentHandoff
import AppKit
import Foundation
import MergeCueCore
import MergeCueLicensing
import Observation
import SwiftUI

/// Main window screens (⌘1–⌘6).
public nonisolated enum MainScreen: String, Sendable, Hashable, CaseIterable, Identifiable {
    case inbox, reviews, changeRequests, tasks, rules, settings

    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .inbox: "Inbox"
        case .reviews: "Reviews"
        case .changeRequests: "Pull requests"
        case .tasks: "Tasks"
        case .rules: "Rules"
        case .settings: "Settings"
        }
    }

    public var symbol: String {
        switch self {
        case .inbox: "tray"
        case .reviews: "checkmark.bubble"
        case .changeRequests: "arrow.triangle.pull"
        case .tasks: "checklist.checked"
        case .rules: "wand.and.stars"
        case .settings: "gearshape"
        }
    }

    /// "1"…"6" for ⌘1–⌘6.
    public var shortcutDigit: Character {
        switch self {
        case .inbox: "1"
        case .reviews: "2"
        case .changeRequests: "3"
        case .tasks: "4"
        case .rules: "5"
        case .settings: "6"
        }
    }
}

/// Tabs of the change request panel (Conversation / Files / Checks / Timeline).
public nonisolated enum ChangeRequestTab: String, Sendable, Hashable, CaseIterable, Identifiable {
    case conversation, files, checks, timeline

    public var id: String { rawValue }
    public var title: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() }
}

/// Tabs of the result review (Changes / Tests / Reply).
public nonisolated enum ReviewTab: String, Sendable, Hashable, CaseIterable, Identifiable {
    case changes, tests, reply

    public var id: String { rawValue }
    public var title: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() }
}

public nonisolated enum SettingsTab: String, Sendable, Hashable, CaseIterable, Identifiable {
    case accounts, repositories, agents, notifications, general, data, license, about

    public var id: String { rawValue }
    public var title: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() }
    public var symbol: String {
        switch self {
        case .accounts: "person.crop.circle"
        case .repositories: "folder"
        case .agents: "terminal"
        case .notifications: "bell"
        case .general: "gearshape"
        case .data: "externaldrive"
        case .license: "checkmark.seal"
        case .about: "info.circle"
        }
    }
}

/// A transient message shown at the top of the popover and the window.
public nonisolated struct Banner: Sendable, Hashable, Identifiable {
    public var id: UUID
    public var tone: Tone
    public var message: String
    /// A button on the banner, such as Undo (D92).
    public var action: BannerAction?

    public init(id: UUID = UUID(), tone: Tone, message: String, action: BannerAction? = nil) {
        self.id = id
        self.tone = tone
        self.message = message
        self.action = action
    }
}

/// What a banner's button does (`AppModel.performBannerAction`).
public nonisolated enum BannerAction: Sendable, Hashable {
    /// Takes back the archive `AppModel.archiveUndos[id]` (D92).
    case undoArchive(UUID)
    /// Opens Settings › License (calm upgrade prompts, D96).
    case showLicense

    public var title: String {
        switch self {
        case .undoArchive: "Undo"
        case .showLicense: "See Pro"
        }
    }
}

/// Offered right after a task was created: copy the command or open the agent.
public nonisolated struct HandoffOffer: Sendable, Hashable {
    public var taskID: TaskID

    public init(taskID: TaskID) {
        self.taskID = taskID
    }
}

/// A provider link to an unfamiliar host, waiting for the user to confirm before it opens (`WebLinkPolicy`).
public nonisolated struct LinkConfirmation: Sendable, Hashable, Identifiable {
    public var url: URL
    public var host: String
    public var id: String { url.absoluteString }

    public init(url: URL, host: String) {
        self.url = url
        self.host = host
    }
}

/// The rule being edited in the rule editor sheet.
public nonisolated struct RuleEditorContext: Sendable, Hashable, Identifiable {
    public var rule: Rule
    public var isNew: Bool
    public var id: String { rule.id }
}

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
        environment.desktopAppURL = { scheme in
            URL(string: scheme + "://").flatMap { NSWorkspace.shared.urlForApplication(toOpen: $0) }
        }
        return environment
    }
}

/// The observable UI model: holds the `AppState`, derived popover sections, filters, selection/navigation state and
/// banners, and routes every user action through `send(_:)` to the `AppBackend`.
@MainActor
@Observable
public final class AppModel {
    public let backend: any AppBackend
    public let mode: BackendMode
    public private(set) var state: AppState
    public private(set) var now: Date
    public private(set) var sections: PopoverSections
    public private(set) var isLoaded: Bool
    public private(set) var isRefreshing = false
    public private(set) var logExcerpts: [String: LogExcerpt] = [:]
    public private(set) var loadingLogIDs: Set<String> = []
    /// Parsed change request diffs by `ChangeRequestKey.id` (code context for comments without a provider hunk).
    var changeRequestDiffs: [String: LoadedDiff] = [:]
    var loadingDiffIDs: Set<String> = []
    private(set) var indexes: Indexes

    // MARK: Navigation and selection
    public var screen: MainScreen = .inbox {
        didSet { if screen != oldValue { reviewHandoff = nil } }
    }
    /// The "Review with AI" side panel (D60, D72) on Reviews or Pull requests; cleared when the screen changes.
    public var reviewHandoff: ReviewHandoffRequest?
    public var selectedAttentionID: String? {
        didSet {
            guard let selectedAttentionID, selectedAttentionID != oldValue else { return }
            openDetailTab(selectedAttentionID, in: &inboxTabs)
            // Opening an item scrolls its detail to the conversation and highlights it (D51).
            if let item = attentionItem(selectedAttentionID) { focusInboxItem(item) }
        }
    }
    public var selectedChangeRequestID: String? {
        didSet {
            if oldValue != selectedChangeRequestID {
                if let oldValue { selectionFlags[oldValue]?.isSelected = false }
                if let selectedChangeRequestID { selectionFlags[selectedChangeRequestID]?.isSelected = true }
            }
            if let selectedChangeRequestID { openDetailTab(selectedChangeRequestID, in: &prTabs) }
            // The open "Review with AI" panel follows the selection (D72), so several reviews go out in a row.
            if let selectedChangeRequestID, reviewHandoff != nil, reviewHandoff?.changeRequestID != selectedChangeRequestID {
                // A thread's panel belongs to its change request (D76); a review follows the selection (D72).
                if reviewHandoff?.thread != nil {
                    reviewHandoff = nil
                } else {
                    reviewHandoff?.changeRequestID = selectedChangeRequestID
                }
            }
        }
    }
    /// Open detail tabs (D48): Inbox item ids and pull request ids, in opening order. Only used with tabs on.
    public var inboxTabs: [String] = []
    public var prTabs: [String] = []
    /// Detail tabs on or off (persisted); nil until the owner answered the first-time question.
    public var detailTabsEnabled: Bool? {
        didSet {
            environment.preferences.save(UIPreferenceKeys.detailTabs, detailTabsEnabled.map { $0 ? "1" : "0" })
            if detailTabsEnabled != true {
                inboxTabs = []
                prTabs = []
            } else {
                if let selectedAttentionID { openDetailTab(selectedAttentionID, in: &inboxTabs) }
                if let selectedChangeRequestID { openDetailTab(selectedChangeRequestID, in: &prTabs) }
            }
        }
    }
    public var selectedTaskID: TaskID?
    /// Tasks screen shows the finished tasks (done, cancelled, dismissed) instead of the open ones.
    public var showsFinishedTasks = false
    public var selectedRuleID: String?
    public var settingsTab: SettingsTab = .accounts
    /// Keyboard selection in the popover (`PopoverItem.id`).
    public var popoverSelection: String?

    // MARK: Filters
    public var inboxFilter = InboxFilter()
    public var showReadInInbox = false
    /// Pull requests screen: your own PRs/MRs only; others' are on the Reviews screen (D54).
    public var changeRequestFilter = ChangeRequestFilter(scope: .mine)
    /// Reviews screen filters (provider, account, search; D53).
    public var reviewFilter = ChangeRequestFilter()
    /// Collapsed lanes of the Reviews screen ("Approved, watching" starts collapsed).
    public var collapsedReviewLanes: Set<ReviewLane> = [.approved]

    // MARK: Presentation
    public var banners: [Banner] = []
    /// The error message of the most recent failed `send` (also shown as a banner), for inline error states.
    public internal(set) var lastCommandError: String?
    /// Presented as the approval sheet.
    public var pendingPreview: ActionPreview?
    /// "Fix all feedback" results: every proposed reply of a task, approved together in one sheet.
    public var replyBatch: ReplyBatch?
    /// The snooze choice (1 h, tomorrow 9:00, Monday 9:00) the S key opened (N2).
    public var snoozeRequest: SnoozeRequest?
    /// Where the `?` key's keyboard shortcut list shows, if anywhere (N2).
    public var triageCheatSheet: TriageSurface?
    /// Licensing hook for "Fix all feedback" (Pro). nil allows it; the licensing wiring sets it to the
    /// `FeatureGate.canUseFixAll` answer.
    public var fixAllFeedbackGate: (@MainActor () -> Bool)?
    public var handoffOffer: HandoffOffer?
    /// A link to an unfamiliar host, presented as a confirmation alert before it opens.
    public var pendingLinkConfirmation: LinkConfirmation?
    /// A PR/MR the owner is about to approve from the app; the confirmation alert is showing (D59).
    public var pendingApproval: ChangeRequestKey?
    public var ruleEditor: RuleEditorContext?
    /// Presented as the connect-account sheet.
    public var connectSheetKind: ProviderKind?
    public var showCountInMenuBar = true
    /// Agent picked in the handoff screen and the "Fix now" menu.
    public var selectedAgentKind: AgentKind?
    /// Tab of the change request panel next to the inbox list.
    public var changeRequestTab: ChangeRequestTab = .conversation
    /// Tab of the result review (Changes / Tests / Reply).
    public var reviewTab: ReviewTab = .changes
    /// File selected in the result review's diff.
    public var reviewSelectedFile: String?
    /// Collapsed popover sections.
    public var collapsedPopoverSections: Set<PopoverSection> = []
    /// Approvals the owner has seen, per change request id (persisted; D47).
    public var seenApprovals: [String: Set<String>] = [:] {
        didSet {
            let encoded = (try? JSONEncoder().encode(seenApprovals)).flatMap { String(data: $0, encoding: .utf8) }
            environment.preferences.save(UIPreferenceKeys.seenApprovals, encoded)
        }
    }
    /// Local review marks by change request id (persisted; D68, `ReviewMarks.swift`).
    public var reviewMarks: [String: ReviewMark] = [:] {
        didSet { saveReviewMarks() }
    }
    /// Bumped whenever `state` is replaced, so a reload prepared off the main thread knows it is still current.
    @ObservationIgnored private var stateRevision = 0
    /// Per change request selection flags (D86): a board card observes only its own, so a new selection redraws the
    /// card it left and the card it reached, not every card.
    @ObservationIgnored var selectionFlags: [String: SelectionFlag] = [:]
    /// Each board block's column placement (D86), kept while its cards and column count stay the same.
    @ObservationIgnored var boardColumnPlacements: [String: BoardColumnPlacement] = [:]
    /// Board cards' measured heights, for placing them in columns (D86).
    @ObservationIgnored var boardCardHeights: [String: Double] = [:]
    /// Archived and kept merged or closed pull requests and the board's window (persisted; D81).
    public var finishedPullRequests = FinishedPullRequests() {
        didSet { saveFinishedPullRequests() }
    }
    /// Pull requests waiting for the owner to confirm archiving them, because one is still open (D89).
    public var pendingArchive: [String]?
    /// Undo and redo of the main window (it hands this out, `MainWindowController`): archiving registers here, so
    /// ⌘Z and ⌘⇧Z take it back and redo it (D93).
    @ObservationIgnored public let undoManager = UndoManager()

    // MARK: License (D96, `AppModel+License.swift`)
    /// What the license allows right now (`.licensingOff` unless the build configures licensing).
    public internal(set) var licenseState: LicenseState = .licensingOff
    /// The anonymous license code (Settings › License); nil when licensing is off.
    public internal(set) var licenseCode: String?
    /// The last check could not reach the license server (the cached state still applies).
    public internal(set) var licenseCheckFailed = false
    public internal(set) var isCheckingLicense = false
    /// The trial banner was closed for this launch.
    public var licenseBannerDismissed = false
    @ObservationIgnored var licenseTimerTask: Task<Void, Never>?
    /// When Buy Pro opened the checkout (payments.md P2): for 30 minutes MergeCue looks for the purchase often.
    @ObservationIgnored var checkoutOpenedAt: Date?
    @ObservationIgnored var purchaseWatchTask: Task<Void, Never>?
    /// How often the purchase watch asks (20 s; tests shorten it).
    @ObservationIgnored var purchaseWatchInterval: Duration = .seconds(20)
    /// The engine has been told the license's limits at least once.
    @ObservationIgnored var licenseLimitsSent = false
    /// Recent archives that can still be undone, by id (a banner's Undo names one); the newest 30 (D93).
    @ObservationIgnored var archiveUndos: [UUID: ArchiveUndo] = [:]
    @ObservationIgnored var archiveUndoOrder: [UUID] = []
    /// True once existing approvals were recorded as seen (stored with them, so a fresh install starts quiet).
    var approvalsBaselined: Bool {
        get { environment.preferences.load(UIPreferenceKeys.seenApprovals) != nil }
        set { if newValue, environment.preferences.load(UIPreferenceKeys.seenApprovals) == nil { environment.preferences.save(UIPreferenceKeys.seenApprovals, "{}") } }
    }
    /// Column widths the owner set by dragging a split line, per screen (persisted; D49).
    public var splitWidths: [String: Double] = [:] {
        didSet {
            let encoded = (try? JSONEncoder().encode(splitWidths)).flatMap { String(data: $0, encoding: .utf8) }
            environment.preferences.save(UIPreferenceKeys.splitWidths, splitWidths.isEmpty ? nil : encoded)
        }
    }
    /// Reviews and Pull requests as a grid (the default) or a list, per screen (persisted; D74).
    public var pullRequestViewModes: [BoardKey: PullRequestViewMode] = [:] {
        didSet { saveBoardPreferences() }
    }
    /// The owner's groups and card order on each board (persisted; D74, `AppModel+Board.swift`).
    public var boardLayouts: [BoardKey: BoardLayout] = [:] {
        didSet { saveBoardPreferences() }
    }
    /// The owner's own prompts and which one each scenario starts with (persisted; D77).
    public var promptLibrary = PromptLibrary() {
        didSet {
            let encoded = (try? JSONEncoder().encode(promptLibrary)).flatMap { String(data: $0, encoding: .utf8) }
            environment.preferences.save(UIPreferenceKeys.promptLibrary, promptLibrary == PromptLibrary() ? nil : encoded)
        }
    }
    /// Which skill folders the owner allowed MergeCue to read (D106, persisted); nil until they answered.
    public var skillAccess: SkillAccess? {
        didSet {
            let encoded = skillAccess.flatMap { try? JSONEncoder().encode($0) }.flatMap { String(data: $0, encoding: .utf8) }
            environment.preferences.save(UIPreferenceKeys.skillAccess, encoded)
        }
    }
    /// The skills found the last time they were read (D106); only scopes the owner allows.
    public internal(set) var skillCatalog = SkillCatalog.empty
    /// Snapshots: show the skills UI with a synthetic catalog, without reading any folder.
    @ObservationIgnored var showsPreviewSkills = false
    /// Collapsed sections of the Pull requests board (`BoardSection.id`); Reviews uses `collapsedReviewLanes`.
    public var collapsedBoardSections: Set<String> = []
    /// A pending "scroll to this thread / to the approvals" for the detail panel (D51).
    public var detailFocusRequest: DetailFocusRequest?
    /// Attention edits shown before the backend confirms them, by attention id (`sendAttentionBatch`, D62).
    var pendingAttentionEdits: [String: PendingAttentionEdit] = [:]
    /// The popover's view: Inbox sections or open pull requests (D48).
    public var popoverTab: PopoverTab = .inbox
    /// Collapsed change request groups in the Inbox (change request ids; expanded by default).
    public var collapsedInboxGroups: Set<String> = []
    /// Collapsed change request groups in the popover (`PopoverPRGroup.id`; expanded by default).
    public var collapsedPopoverGroups: Set<String> = []
    /// Presents the setup assistant (first live launch without accounts, or Settings › General).
    public var showsOnboarding = false
    /// The Inbox's "what next" card after the setup assistant connected an account (B1); dismissible, this launch only.
    public var showsFirstRunCoach = false
    /// Website, update feed, support e-mail and version from the build (Info.plist); settable for snapshots.
    public var configuration: AppConfiguration
    /// The bundled third-party notices sheet (About, Help menu).
    public var showsAcknowledgements = false
    /// Check for Updates (B11): idle, checking, or the last result (Settings › About).
    public var updateStatus: UpdateStatus = .idle
    /// A newer version found by an automatic check and not dismissed: the bottom-right banner.
    public var updateBanner: UpdateOffer?
    /// Settings › General › "Check for updates automatically" (on by default, weekly; updates.md).
    public var automaticUpdateChecks = true {
        didSet { environment.preferences.save(UIPreferenceKeys.automaticUpdateChecks, automaticUpdateChecks ? nil : "0") }
    }
    @ObservationIgnored var updateTimerTask: Task<Void, Never>?
    /// "Fix Registration" in a handoff (B3): Settings › Agents opens on this agent's fix (old entry out, this copy in).
    public var pendingRegistrationFix: AgentKind?
    /// The just-in-time notification question was answered or can't be asked; not asked again this launch.
    var notificationAskSettled = false
    /// A notification question is being asked (several reloads may try at once).
    var notificationAskInFlight = false
    /// Settings › General › Text size (persisted; applied at the window and popover roots).
    public var textSize: TextSizePreference = .standard {
        didSet { environment.preferences.save(UIPreferenceKeys.textSize, textSize.rawValue) }
    }
    /// Settings › General › Appearance: follow macOS, or always light / dark (persisted).
    public var appearance: AppearancePreference = .system {
        didSet {
            environment.preferences.save(UIPreferenceKeys.appearance, appearance.rawValue)
            environment.applyAppearance(appearance)
        }
    }
    /// Settings › General › Dark mode style (persisted). Root views re-render with `.id(darkStyle)` when it changes.
    public var darkStyle: DarkStyle = .graphite {
        didSet {
            DarkStyle.current = darkStyle
            environment.preferences.save(UIPreferenceKeys.darkStyle, darkStyle.rawValue)
        }
    }
    /// The account whose avatar the sidebar shows (persisted; nil = the first account with an avatar).
    public var avatarAccountID: String? {
        didSet { environment.preferences.save(UIPreferenceKeys.avatarAccount, avatarAccountID) }
    }
    /// Sidebar collapsed to icons by the owner with the title bar toggle (persisted; D48).
    public var sidebarCollapsed = false {
        didSet { environment.preferences.save(UIPreferenceKeys.sidebarCollapsed, sidebarCollapsed ? "1" : nil) }
    }

    public func toggleSidebar() {
        withAnimation(Motion.smooth) { sidebarCollapsed.toggle() }
    }

    /// Task screen: "Open in your coding agent" shown as a compact card (persisted).
    public var handoffCollapsed = false {
        didSet { environment.preferences.save(UIPreferenceKeys.handoffCollapsed, handoffCollapsed ? "1" : nil) }
    }
    /// Agent handoffs: through MergeCue MCP or with a self-contained prompt (D60, persisted). Always `.standalone`
    /// while the agent integration is "Prompts only"; the remembered choice comes back with MCP.
    public var agentPromptMode: AgentPromptMode {
        get { mcpEnabled ? rememberedAgentPromptMode : .standalone }
        set { rememberedAgentPromptMode = newValue }
    }
    /// The owner's own With MCP / Without MCP choice.
    var rememberedAgentPromptMode: AgentPromptMode = .mcp {
        didSet {
            environment.preferences.save(UIPreferenceKeys.agentPromptMode,
                                         rememberedAgentPromptMode == .mcp ? nil : rememberedAgentPromptMode.rawValue)
        }
    }
    /// Without MCP prompts copy the pull request's details (title, author, description, comments, logs) or, off,
    /// only locate it for an agent that reads the provider itself (D69, persisted).
    public var agentPromptIncludesDetails = true {
        didSet { environment.preferences.save(UIPreferenceKeys.agentPromptDetails, agentPromptIncludesDetails ? nil : "0") }
    }
    /// Settings › Agents › Custom instructions: the owner's own text added at the end of every agent prompt (D70,
    /// persisted; empty by default).
    public var agentCustomInstructions = "" {
        didSet { environment.preferences.save(UIPreferenceKeys.agentCustomInstructions, agentCustomInstructions.isEmpty ? nil : agentCustomInstructions) }
    }
    /// Where "Open in <agent>" starts each agent: Terminal (the default) or its desktop app (D71, persisted).
    public var agentOpenTargets: [AgentKind: AgentOpenTarget] = [:] {
        didSet { saveAgentOpenTargets() }
    }
    /// Settings › General › Global shortcut that opens the popover from anywhere (persisted).
    public var globalHotKey: HotKeyPreset = .defaultPreset {
        didSet { environment.preferences.save(UIPreferenceKeys.globalHotKey, globalHotKey.rawValue) }
    }
    /// Incremented whenever the popover is shown, so it resets keyboard focus each time.
    public internal(set) var popoverPresentationCount = 0
    /// The app's notification permission as macOS reports it (Settings › Notifications).
    public internal(set) var notificationPermission: NotificationPermission = .unknown

    // MARK: Hooks installed by the app shell
    @ObservationIgnored public var openMainWindowHandler: (() -> Void)?
    @ObservationIgnored public var closePopoverHandler: (() -> Void)?
    /// Relaunches the app with another backend (Settings › General › Demo mode). Nil where switching isn't possible.
    @ObservationIgnored public var switchModeHandler: ((BackendMode) -> Void)?
    /// Called when the owner finishes (or skips) the setup assistant.
    @ObservationIgnored public var onboardingCompletedHandler: (() -> Void)?
    /// Quits the app (popover footer menu). Nil where quitting isn't possible (snapshots, tests).
    @ObservationIgnored public var quitHandler: (() -> Void)?
    /// Banners whose auto-dismiss timer is paused (pointer over them or keyboard focus inside).
    @ObservationIgnored var heldBanners: Set<UUID> = []

    @ObservationIgnored let environment: AppEnvironment
    @ObservationIgnored private var changeTask: Task<Void, Never>?
    @ObservationIgnored private var tickTask: Task<Void, Never>?

    public init(backend: any AppBackend, initialState: AppState? = nil, environment: AppEnvironment = .system) {
        self.backend = backend
        self.mode = backend.mode
        self.environment = environment
        self.configuration = environment.configuration
        let now = environment.now()
        let state = initialState ?? .empty
        self.now = now
        self.state = state
        self.indexes = Indexes(state)
        self.sections = PopoverDerivation.derive(from: state, now: now)
        self.isLoaded = initialState != nil
        self.textSize = environment.preferences.load(UIPreferenceKeys.textSize).flatMap(TextSizePreference.init(rawValue:)) ?? .standard
        self.globalHotKey = environment.preferences.load(UIPreferenceKeys.globalHotKey).flatMap(HotKeyPreset.init(rawValue:)) ?? .defaultPreset
        self.appearance = environment.preferences.load(UIPreferenceKeys.appearance).flatMap(AppearancePreference.init(rawValue:)) ?? .system
        self.darkStyle = environment.preferences.load(UIPreferenceKeys.darkStyle).flatMap(DarkStyle.init(rawValue:)) ?? .graphite
        DarkStyle.current = darkStyle
        environment.applyAppearance(appearance)
        self.handoffCollapsed = environment.preferences.load(UIPreferenceKeys.handoffCollapsed) == "1"
        self.automaticUpdateChecks = environment.preferences.load(UIPreferenceKeys.automaticUpdateChecks) != "0"
        self.rememberedAgentPromptMode = environment.preferences.load(UIPreferenceKeys.agentPromptMode).flatMap(AgentPromptMode.init(rawValue:)) ?? .mcp
        self.agentPromptIncludesDetails = environment.preferences.load(UIPreferenceKeys.agentPromptDetails) != "0"
        self.agentCustomInstructions = environment.preferences.load(UIPreferenceKeys.agentCustomInstructions) ?? ""
        self.agentOpenTargets = Self.loadAgentOpenTargets(environment.preferences)
        self.sidebarCollapsed = environment.preferences.load(UIPreferenceKeys.sidebarCollapsed) == "1"
        self.detailTabsEnabled = environment.preferences.load(UIPreferenceKeys.detailTabs).map { $0 == "1" }
        if let stored = environment.preferences.load(UIPreferenceKeys.splitWidths)?.data(using: .utf8),
           let decoded = try? JSONDecoder().decode([String: Double].self, from: stored) {
            self.splitWidths = decoded
        }
        self.avatarAccountID = environment.preferences.load(UIPreferenceKeys.avatarAccount)
        (self.pullRequestViewModes, self.boardLayouts) = Self.loadBoardPreferences(environment.preferences)
        if let stored = environment.preferences.load(UIPreferenceKeys.promptLibrary)?.data(using: .utf8),
           let decoded = try? JSONDecoder().decode(PromptLibrary.self, from: stored) {
            self.promptLibrary = decoded
        }
        self.skillAccess = environment.preferences.load(UIPreferenceKeys.skillAccess)?.data(using: .utf8)
            .flatMap { try? JSONDecoder().decode(SkillAccess.self, from: $0) }
        self.reviewMarks = Self.loadReviewMarks(environment.preferences)
        self.finishedPullRequests = Self.loadFinishedPullRequests(environment.preferences)
        if let stored = environment.preferences.load(UIPreferenceKeys.seenApprovals)?.data(using: .utf8),
           let decoded = try? JSONDecoder().decode([String: Set<String>].self, from: stored) {
            self.seenApprovals = decoded
        }
    }

    // MARK: Lifecycle

    /// Loads the state and keeps it current (backend change stream + relative-time ticker).
    public func start() async {
        if changeTask == nil {
            let stream = backend.changes()
            changeTask = Task { [weak self] in
                for await _ in stream {
                    guard let self else { return }
                    await self.reload()
                }
            }
        }
        if tickTask == nil, let interval = environment.tickInterval {
            tickTask = Task { [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: interval)
                    self?.tick()
                }
            }
        }
        await reload()
        await startLicensing()
        startUpdateChecks()
        await askForNotificationsIfNeeded()
    }

    /// Stops observing the backend.
    public func stop() {
        changeTask?.cancel()
        tickTask?.cancel()
        licenseTimerTask?.cancel()
        purchaseWatchTask?.cancel()
        purchaseWatchTask = nil
        updateTimerTask?.cancel()
        updateTimerTask = nil
        changeTask = nil
        tickTask = nil
        licenseTimerTask = nil
    }

    /// Loads the state and applies it. Comparing it with the current one, its lookup indexes, the popover's sections
    /// and whether anything moved are worked out off the main thread (D86); the main thread only assigns them. If the
    /// state changed in the meantime (a command applied its own), it is applied here as usual.
    public func reload() async {
        let incoming = withPendingAttentionEdits(await backend.loadState())
        let previous = state
        let revision = stateRevision
        let wasLoaded = isLoaded
        let now = environment.now()
        let prepared = await Task.detached(priority: .userInitiated) {
            PreparedState(incoming, previous: previous, isFirst: !wasLoaded, now: now)
        }.value
        guard revision == stateRevision else {
            applyAnimated(incoming)
            return
        }
        if prepared.moves, wasLoaded, environment.animatesChanges, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            withAnimation(Motion.smooth) { commit(prepared) }
        } else {
            commit(prepared)
        }
    }

    /// Assigns a prepared state (`reload`).
    private func commit(_ prepared: PreparedState) {
        if prepared.changed {
            now = prepared.now
            setState(prepared.state, indexes: prepared.indexes)
            if prepared.sections != sections { sections = prepared.sections }
        }
        finishApply()
    }

    private func setState(_ newState: AppState, indexes newIndexes: Indexes) {
        state = newState
        indexes = newIndexes
        stateRevision &+= 1
    }

    /// Cards slide in and out and counters roll when sync or a command changes the state (D41). Only changes that
    /// move something animate (an item, task or pull request appearing, leaving or changing state): a sync that only
    /// refreshed content applies at once, since animating it re-laid out whole boards on every sync (D85).
    func applyAnimated(_ newState: AppState) {
        let moves = isLoaded && LayoutSignature(newState) != LayoutSignature(state)
        if moves, environment.animatesChanges, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            withAnimation(Motion.smooth) { apply(newState) }
        } else {
            apply(newState)
        }
    }

    /// Replaces the state and recomputes everything derived from it. Attention edits that wait for the backend
    /// stay applied (D62).
    public func apply(_ loaded: AppState) {
        let newState = withPendingAttentionEdits(loaded)
        // A reload that changed nothing keeps every derived value, and so every view reading it, as it is (D85):
        // not even the clock moves (every card's age reads it); `tick()` does that on its own rhythm.
        if newState != state || !isLoaded {
            now = environment.now()
            setState(newState, indexes: Indexes(newState))
            let derived = PopoverDerivation.derive(from: newState, now: now)
            if derived != sections { sections = derived }
        }
        finishApply()
    }

    /// What follows every apply: the model is loaded, and marks and choices about pull requests that are gone or
    /// moved on are dropped.
    private func finishApply() {
        isLoaded = true
        if needsNotificationAsk { Task { await askForNotificationsIfNeeded() } }
        baselineApprovalsIfNeeded()
        pruneReviewMarks()
        pruneFinishedPullRequests()
        if let selection = popoverSelection, !popoverRows.contains(where: { $0.id == selection }) {
            popoverSelection = nil
        }
    }

    /// Advances the clock for relative times and snooze expiry.
    public func tick() {
        now = environment.now()
        // `@Observable` notifies on every assignment: only replace the sections (popover, status item) when a snooze
        // expiry or another time-based change actually moved something.
        let derived = PopoverDerivation.derive(from: state, now: now)
        if derived != sections { sections = derived }
    }

    // MARK: Commands

    /// Sends a command to the backend, applies its result (banner, pasteboard, URL, preview sheet) and reloads the
    /// state. Errors become banners; returns nil on failure.
    @discardableResult
    public func send(_ command: AppCommand) async -> AppCommandResult? {
        // Pro features (D96): a calm banner instead of the command; reading and existing work never stop.
        if let feature = command.proFeature, !requirePro(feature) { return nil }
        if case .refresh = command { isRefreshing = true }
        defer { if case .refresh = command { isRefreshing = false } }
        do {
            let result = try await backend.perform(command)
            handle(result, for: command)
            if case .markTaskDone(let id) = command { await acknowledgeConversations(coveredBy: id) }
            await reload()
            return result
        } catch {
            let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            lastCommandError = message
            showBanner(.critical, message)
            await reload()
            return nil
        }
    }

    /// The single choke point for opening links in the browser: only https (http only to a connected instance
    /// configured with http); the account instances and well-known CI hosts open directly, any other host needs
    /// confirmation (`pendingLinkConfirmation`), everything else is refused with a banner.
    public func openLink(_ url: URL) {
        switch WebLinkPolicy.decision(for: url, instances: state.accounts.map(\.account.instance)) {
        case .open(let safe):
            environment.openURL(safe)
        case .confirm(let safe, let host):
            pendingLinkConfirmation = LinkConfirmation(url: safe, host: host)
        case .reject(let reason):
            showBanner(.attention, reason)
        }
    }

    /// Opens the link the user confirmed (re-checked: it must still be a web link).
    public func confirmPendingLink() {
        guard let pending = pendingLinkConfirmation else { return }
        pendingLinkConfirmation = nil
        guard let url = WebLinkPolicy.webURL(pending.url) else { return }
        environment.openURL(url)
    }

    /// Drops the pending link without opening it.
    public func cancelPendingLink() {
        pendingLinkConfirmation = nil
    }

    private func handle(_ result: AppCommandResult, for command: AppCommand) {
        if let command = result.handoffCommand {
            environment.copyToPasteboard(command)
        }
        if let url = result.urlToOpen {
            openLink(url)
        }
        if let preview = result.preview {
            pendingPreview = preview
        }
        if let taskID = result.createdTaskID {
            handoffOffer = HandoffOffer(taskID: taskID)
        }
        if case .approvePreview = command { pendingPreview = nil }
        if case .declinePreview = command { pendingPreview = nil }
        let tone = result.tone ?? (result.handoffCommand != nil || result.createdTaskID != nil ? .success : .neutral)
        if let message = result.message, result.showsBanner(after: command, tone: tone) {
            showBanner(tone, message)
        }
    }

    /// Refreshes all accounts.
    public func refresh() async {
        await send(.refresh(account: nil))
    }

    /// Fetches (once) the bounded CI log excerpt of a check, cache-first (D66): a stored excerpt shows at once; it is
    /// read again from the provider only when the check run changed since (re-run, new attempt or commit), and
    /// replaced when that succeeds. With nothing stored the log card shimmers while the provider is read. The read
    /// runs to completion even when the card goes away, so the next visit finds it stored.
    public func loadLog(for check: CheckKey) async {
        guard logExcerpts[check.id] == nil, !loadingLogIDs.contains(check.id) else { return }
        loadingLogIDs.insert(check.id)
        defer { loadingLogIDs.remove(check.id) }
        let stored = try? await backend.perform(.cachedCheckLog(check))
        if let excerpt = stored?.logExcerpt, let stamp = stored?.cached {
            logExcerpts[check.id] = excerpt
            if stamp.isCurrent { return }
        }
        let backend = backend
        let fetched = await Task { () -> Result<AppCommandResult, any Error> in
            do { return .success(try await backend.perform(.loadCheckLog(check))) } catch { return .failure(error) }
        }.value
        switch fetched {
        case .success(let result):
            if let excerpt = result.logExcerpt { logExcerpts[check.id] = excerpt }
        case .failure(let error) where logExcerpts[check.id] == nil:
            showBanner(.critical, (error as? LocalizedError)?.errorDescription ?? error.localizedDescription)
        case .failure:
            break // The stored excerpt stays; a failed background refresh is not worth a banner.
        }
    }

    /// Seeds a log excerpt by `CheckKey.id` (snapshots render without waiting for the backend).
    public func seedLogExcerpt(_ excerpt: LogExcerpt, checkID: String) {
        logExcerpts[checkID] = excerpt
    }

    /// Copies user-visible text (redacted) and confirms with a banner.
    public func copyToPasteboard(_ text: String, confirmation: String = "Copied to the clipboard") {
        environment.copyToPasteboard(SecretRedactor.redact(text))
        showBanner(.success, confirmation)
    }

    /// Shows a banner and announces it to VoiceOver. Critical banners stay until dismissed; others dismiss
    /// themselves after `Banner.autoDismissDelay(for:)`, with the timer paused while the banner is held.
    /// A banner with an action stays a little longer (8 s), so there is time to reach its button.
    public func showBanner(_ tone: Tone, _ message: String, action: BannerAction? = nil) {
        let banner = Banner(tone: tone, message: message, action: action)
        banners.append(banner)
        if banners.count > 3 { banners.removeFirst(banners.count - 3) }
        environment.announce(message, tone)
        guard environment.autoDismissBanners, var delay = Banner.autoDismissDelay(for: tone) else { return }
        if action != nil { delay = max(delay, .seconds(8)) }
        Task { [weak self] in await self?.autoDismissBanner(banner.id, after: delay) }
    }

    /// Runs a banner's button and dismisses the banner.
    public func performBannerAction(_ banner: Banner) {
        dismissBanner(banner.id)
        switch banner.action {
        case .undoArchive(let id)?: undoArchiveFromBanner(id)
        case .showLicense?: showSettings(.license)
        case nil: break
        }
    }

    public func dismissBanner(_ id: UUID) {
        banners.removeAll { $0.id == id }
        heldBanners.remove(id)
    }

    // MARK: Lookups

    public func attentionItem(_ id: String?) -> AttentionItem? {
        id.flatMap { indexes.attention[$0] }
    }

    public func task(_ id: TaskID?) -> TaskRecord? {
        id.flatMap { indexes.tasks[$0] }
    }

    public func snapshot(_ key: ChangeRequestKey?) -> ChangeRequestSnapshot? {
        key.flatMap { indexes.snapshots[$0.id] }
    }

    public func snapshot(id: String?) -> ChangeRequestSnapshot? {
        id.flatMap { indexes.snapshots[$0] }
    }

    public func account(_ key: AccountKey?) -> AccountState? {
        key.flatMap { indexes.accounts[$0] }
    }

    /// Non-terminal task linked to an attention item, if any.
    public func activeTask(for item: AttentionItem) -> TaskRecord? {
        conversationIndex.activeTask(for: item)
    }

    /// Tasks created from a change request (newest first).
    public func tasks(for changeRequest: ChangeRequestKey) -> [TaskRecord] {
        (indexes.tasksByChangeRequest[changeRequest.id] ?? []).filter { $0.task.origin.changeRequest == changeRequest }
    }

    /// Attention items of a change request.
    func attention(for changeRequest: ChangeRequestKey) -> [AttentionItem] {
        (indexes.attentionByChangeRequest[changeRequest.id] ?? []).filter { $0.changeRequest == changeRequest }
    }

    public func mapping(for repo: RepoKey) -> RepoMapping? {
        state.mappings.first { $0.repo == repo }
    }

    /// The agent used for "Open in …" and handoff commands: the one picked by the user, else a verified one first.
    public var preferredAgent: AgentStatus? {
        if let kind = selectedAgentKind, let agent = state.agents.first(where: { $0.kind == kind }) { return agent }
        return state.agents.first { $0.mcpRegistration.isVerified } ?? state.agents.first
    }

    /// The agent kind shown as selected in pickers (even when that agent is not installed).
    public var effectiveAgentKind: AgentKind {
        selectedAgentKind ?? preferredAgent?.kind ?? .claudeCode
    }

    /// The Mac user's full name, only with live data: demo and preview data greet their sample account instead, so
    /// screenshots and recordings of synthetic data never show the owner's identity.
    var ownerFullName: String? { mode.isLive ? environment.userFullName : nil }

    /// First name for the greeting: the Mac user's name (live data only), else the first account's display name.
    public var userFirstName: String? {
        Presentation.firstName(ownerFullName)
            ?? state.accounts.lazy.compactMap { Presentation.firstName($0.account.displayName) }.first
    }

    // MARK: Menu bar

    /// The one "needs you" number (B5) for the sidebar badge, the Inbox headline and tile, and the menu bar.
    public var needsYou: NeedsYouCount { NeedsYouCount(sections) }

    public var needsYouCount: Int { needsYou.total }

    /// "MergeCue, 3 need you, 1 ready" (+ preview/demo marker).
    public var menuBarAccessibilityLabel: String {
        var parts = ["MergeCue"]
        if let badge = mode.badgeText { parts[0] += " (\(badge.lowercased()))" }
        let needs = needsYouCount
        let ready = sections.count(.ready)
        let working = sections.count(.inProgress)
        if needs > 0 { parts.append("\(needs) need\(needs == 1 ? "s" : "") you") }
        if working > 0 { parts.append("\(working) in progress") }
        if ready > 0 { parts.append("\(ready) ready") }
        if needs == 0 && ready == 0 && working == 0 { parts.append("all caught up") }
        return parts.joined(separator: ", ")
    }

    /// Hover tooltip: counts only.
    public var menuBarToolTip: String {
        PopoverSection.allCases.map { "\($0.title): \(sections.count($0))" }.joined(separator: " · ")
    }

    public var notificationsPaused: Bool { state.notificationsPaused(at: now) }

    // MARK: Popover keyboard navigation

    /// Rows visible in the popover (top 3 per section), in keyboard order.
    /// The popover's Inbox rows after the shared All / Mine / Reviews filter (`inboxFilter.scope`, D54). Counts,
    /// badges and the menu bar keep using the unfiltered `sections`.
    public var popoverSections: PopoverSections {
        let scope = inboxFilter.scope
        guard scope != .all else { return sections }
        let involvement = Dictionary(state.changeRequests.map { ($0.key, $0.summary.involvement) }, uniquingKeysWith: { first, _ in first })
        let keep = { (item: PopoverItem) in scope.includes(involvement[item.changeRequest]) }
        return PopoverSections(needsYou: sections.needsYou.filter(keep), inProgress: sections.inProgress.filter(keep),
                               ready: sections.ready.filter(keep))
    }

    /// Whether the popover shows the review lanes: the Reviews tab, or the Inbox under the Reviews filter (D56).
    public var popoverShowsReviewLanes: Bool {
        popoverTab == .reviews || (popoverTab == .inbox && inboxFilter.scope == .reviewing)
    }

    public var popoverRows: [PopoverItem] {
        guard popoverTab == .inbox, inboxFilter.scope != .reviewing else { return [] }
        return PopoverSection.allCases.filter { !collapsedPopoverSections.contains($0) }.flatMap { section in
            popoverGroups(section).filter { !collapsedPopoverGroups.contains($0.id) }.flatMap(\.items)
        }
    }

    public static let popoverRowLimit = 3

    public func movePopoverSelection(by delta: Int) {
        let rows = popoverRows
        guard !rows.isEmpty else { popoverSelection = nil; return }
        guard let current = popoverSelection, let index = rows.firstIndex(where: { $0.id == current }) else {
            popoverSelection = (delta >= 0 ? rows.first : rows.last)?.id
            return
        }
        popoverSelection = rows[min(max(index + delta, 0), rows.count - 1)].id
    }

    /// ⌘↩: runs the selected row's primary action (Return and Space open its details, see `openPopoverSelection`).
    public func activatePopoverSelection() async {
        guard let id = popoverSelection, let row = popoverRows.first(where: { $0.id == id }) else { return }
        await perform(row.primaryAction)
    }
}

/// Lookup tables rebuilt with every state change.
nonisolated struct Indexes: Sendable {
    var attention: [String: AttentionItem] = [:]
    var tasks: [TaskID: TaskRecord] = [:]
    var snapshots: [String: ChangeRequestSnapshot] = [:]
    var accounts: [AccountKey: AccountState] = [:]
    /// Tasks per change request id, newest first (board cards ask per card, D85).
    var tasksByChangeRequest: [String: [TaskRecord]] = [:]
    /// Attention items per change request id.
    var attentionByChangeRequest: [String: [AttentionItem]] = [:]

    nonisolated init(_ state: AppState) {
        attention = Dictionary(state.attention.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        tasks = Dictionary(state.tasks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        tasksByChangeRequest = Dictionary(grouping: state.tasks, by: { $0.task.origin.changeRequest.id })
            .mapValues { $0.sorted { $0.task.createdAt > $1.task.createdAt } }
        attentionByChangeRequest = Dictionary(grouping: state.attention, by: { $0.changeRequest.id })
        snapshots = Dictionary(state.changeRequests.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        accounts = Dictionary(state.accounts.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }
}

/// What decides whether a reload animates (D85): which pull requests, attention items and tasks exist and their state.
/// Content refreshed by sync (comments, checks, fetch times) leaves it unchanged.
nonisolated struct LayoutSignature: Equatable {
    var changeRequests: [String]
    var attention: [String]
    var tasks: [String]

    nonisolated init(_ state: AppState) {
        changeRequests = state.changeRequests.map { "\($0.id)|\($0.summary.state.rawValue)|\($0.summary.isDraft)" }
        attention = state.attention.map { "\($0.id)|\($0.disposition.hashValue)" }
        tasks = state.tasks.map { "\($0.id.rawValue)|\($0.task.state.rawValue)" }
    }
}

/// Whether one change request is the selected one (`AppModel.selectionFlag`, D86).
@MainActor
@Observable
final class SelectionFlag {
    var isSelected: Bool

    init(isSelected: Bool) {
        self.isSelected = isSelected
    }
}

/// A loaded state with what the main thread needs to apply it, worked out off the main thread (D86): whether it
/// differs from the current one, its lookup indexes, the popover's sections, and whether anything moved.
nonisolated struct PreparedState: Sendable {
    var state: AppState
    var changed: Bool
    var moves: Bool
    var indexes: Indexes
    var sections: PopoverSections
    var now: Date

    nonisolated init(_ state: AppState, previous: AppState, isFirst: Bool, now: Date) {
        self.state = state
        self.now = now
        changed = isFirst || state != previous
        moves = changed && LayoutSignature(state) != LayoutSignature(previous)
        indexes = changed ? Indexes(state) : Indexes(AppState())
        sections = changed ? PopoverDerivation.derive(from: state, now: now) : PopoverSections()
    }
}
