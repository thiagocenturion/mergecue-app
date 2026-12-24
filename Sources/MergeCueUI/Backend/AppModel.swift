import AgentHandoff
import AppKit
import Foundation
import MergeCueCore
import MergeCueLicensing
import Observation
import SwiftUI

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
    public internal(set) var isRefreshing = false
    public internal(set) var logExcerpts: [String: LogExcerpt] = [:]
    public internal(set) var loadingLogIDs: Set<String> = []
    /// Parsed change request diffs by `ChangeRequestKey.id` (code context for comments without a provider hunk).
    var changeRequestDiffs: [String: LoadedDiff] = [:]
    var loadingDiffIDs: Set<String> = []
    private(set) var indexes: Indexes

    // MARK: Navigation and selection
    public var screen: MainScreen = .inbox {
        didSet { if screen != oldValue { reviewHandoff = nil; screenGuide = nil } }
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
    /// Replies being edited, and their pending saves (D136).
    var replyDrafts: [String: ReplyDraft] = [:]
    @ObservationIgnored var replySaves: [String: Task<Void, Never>] = [:]
    /// The split view beside the open task (D135).
    public var taskSidePanel: TaskSidePanel?
    /// Places the window came from, newest last (D135).
    var screenHistory: [ScreenLocation] = []
    /// Tasks screen shows the finished tasks (done, cancelled, dismissed) instead of the open ones.
    public var showsFinishedTasks = false
    public var selectedRuleID: String?
    public var settingsTab: SettingsTab = .accounts
    /// Keyboard selection in the popover (`PopoverItem.id`).
    public var popoverSelection: String?
    /// The popover row under the mouse: E, S and the other keys act on it until the arrow keys move the selection.
    public var popoverHover: String?
    /// Set by ⌘K; the Inbox focuses its search field and clears it.
    public var wantsInboxSearch = false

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
    /// The feedback being chosen for one Fix all task (D128), shown as a sheet.
    public var feedbackSelection: FeedbackSelection?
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
    /// The guide in front of the current screen (D132).
    var screenGuide: ScreenGuide?
    /// Screens whose guide was shown; each opens by itself only once.
    var seenScreenGuides: Set<MainScreen> = [] {
        didSet { saveSeenScreenGuides() }
    }
    /// The installed app offers guides; tests and snapshots ask for them.
    @ObservationIgnored public var offersScreenGuides = false
    /// Website, update feed, support e-mail and version from the build (Info.plist); settable for snapshots.
    public var configuration: AppConfiguration
    /// The bundled third-party notices sheet (About, Help menu).
    public var showsAcknowledgements = false
    /// Check for Updates (B11): idle, checking, or the last result (Settings › About).
    public var updateStatus: UpdateStatus = .idle
    /// Where the running app lives (F2); anything but `.installed` shows the move-to-Applications banner.
    public var installLocation: InstallLocation
    /// The move-to-Applications banner was closed (this launch only: the next launch from the disk image asks again).
    public var moveToApplicationsDismissed = false
    /// No Command Line Tools, so no git (F6): the install notice shows. Checked at start and on every tick while true.
    public var gitMissing = false
    /// The git notice was closed (this launch only).
    public var gitNoticeDismissed = false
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
    /// Handoffs switched to the full prompt although MCP is set up (D130, persisted; see `promptMode(for:)`).
    var fullPromptSubjects: [String] = [] {
        didSet {
            environment.preferences.save(UIPreferenceKeys.fullPromptHandoffs,
                                         fullPromptSubjects.isEmpty ? nil : fullPromptSubjects.joined(separator: "\n"))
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
    /// The shortcut macOS refused because another app owns it (Settings › General › Keyboard shows it); nil when
    /// the chosen one is registered or off.
    public var globalHotKeyUnavailable: HotKeyPreset?
    /// Settings › Notifications › Morning digest (D116, persisted).
    public var morningDigest: MorningDigestSettings = .standard {
        didSet { saveMorningDigest() }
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
        self.installLocation = environment.installLocation
        let now = environment.now()
        let state = initialState ?? .empty
        self.now = now
        self.state = state
        self.indexes = Indexes(state)
        self.sections = PopoverDerivation.derive(from: state, now: now)
        self.isLoaded = initialState != nil
        self.textSize = environment.preferences.load(UIPreferenceKeys.textSize).flatMap(TextSizePreference.init(rawValue:)) ?? .standard
        self.globalHotKey = environment.preferences.load(UIPreferenceKeys.globalHotKey).flatMap(HotKeyPreset.init(rawValue:)) ?? .defaultPreset
        self.morningDigest = Self.loadMorningDigest(environment.preferences)
        self.appearance = environment.preferences.load(UIPreferenceKeys.appearance).flatMap(AppearancePreference.init(rawValue:)) ?? .system
        self.darkStyle = environment.preferences.load(UIPreferenceKeys.darkStyle).flatMap(DarkStyle.init(rawValue:)) ?? .graphite
        DarkStyle.current = darkStyle
        environment.applyAppearance(appearance)
        self.handoffCollapsed = environment.preferences.load(UIPreferenceKeys.handoffCollapsed) == "1"
        self.automaticUpdateChecks = environment.preferences.load(UIPreferenceKeys.automaticUpdateChecks) != "0"
        self.fullPromptSubjects = environment.preferences.load(UIPreferenceKeys.fullPromptHandoffs)?.split(separator: "\n").map(String.init) ?? []
        self.agentPromptIncludesDetails = environment.preferences.load(UIPreferenceKeys.agentPromptDetails) != "0"
        self.agentCustomInstructions = environment.preferences.load(UIPreferenceKeys.agentCustomInstructions) ?? ""
        self.agentOpenTargets = Self.loadAgentOpenTargets(environment.preferences)
        self.sidebarCollapsed = environment.preferences.load(UIPreferenceKeys.sidebarCollapsed) == "1"
        self.detailTabsEnabled = environment.preferences.load(UIPreferenceKeys.detailTabs).map { $0 == "1" }
        if let stored = environment.preferences.load(UIPreferenceKeys.splitWidths)?.data(using: .utf8),
           let decoded = try? JSONDecoder().decode([String: Double].self, from: stored) {
            self.splitWidths = decoded
        }
        self.seenScreenGuides = Self.loadSeenScreenGuides(environment.preferences)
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
        refreshGitAvailability()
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
        checkMorningDigest()
        if gitMissing { refreshGitAvailability() }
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
