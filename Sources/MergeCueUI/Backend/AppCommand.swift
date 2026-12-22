import AgentHandoff
import Foundation
import MergeCueCore
import MergeCueEngine

/// An opaque secret typed into a `SecureField`. It never prints, reflects or encodes its value; only the
/// credential store should call `exposeForCredentialStore()`.
public nonisolated struct SecretValue: Sendable, Hashable, CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    private let storage: String

    public init(_ value: String) {
        storage = value.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public var isEmpty: Bool { storage.isEmpty }

    /// The raw value, for handing to the Keychain-backed credential store only. Never log or display it.
    public func exposeForCredentialStore() -> String { storage }

    public var description: String { "SecretValue(<redacted>)" }
    public var debugDescription: String { description }
    public var customMirror: Mirror { Mirror(self, children: ["value": "<redacted>"]) }
}

/// Input of the "Connect account" sheet.
public nonisolated struct ConnectAccountRequest: Sendable, Hashable, CustomStringConvertible {
    public var kind: ProviderKind
    public var method: AuthMethod
    public var instance: ProviderInstance
    /// Personal access token / API token / access token. Nil for `githubCLIImport` and device flows.
    public var token: SecretValue?
    /// Atlassian account email (Bitbucket API tokens use email + token).
    public var email: String?
    public var label: String?

    public init(kind: ProviderKind, method: AuthMethod, instance: ProviderInstance? = nil, token: SecretValue? = nil, email: String? = nil, label: String? = nil) {
        self.kind = kind
        self.method = method
        self.instance = instance ?? kind.defaultInstance
        self.token = token
        self.email = email
        self.label = label
    }

    public var description: String {
        "ConnectAccountRequest(\(kind.rawValue), \(method.rawValue), token: \(token == nil ? "none" : "<redacted>"))"
    }
}

/// What the user will approve: the exact content of a local or remote action, fingerprinted so the approval
/// matches what was shown.
public nonisolated struct ActionPreview: Sendable, Hashable, Identifiable {
    public var id: String
    public var taskID: TaskID
    public var action: RemoteActionKind
    /// "Post reply on acme/payments-api #61".
    public var title: String
    /// Where the action lands (thread, file, checkout).
    public var target: String
    /// The exact reply text, or the patch to apply.
    public var body: String
    public var headSHA: String?
    public var fingerprint: String
    public var warnings: [String]
    /// False when the action cannot be approved (writes disabled, policy, stale head); `blockedReason` says why.
    public var canApprove: Bool
    public var blockedReason: String?
    public var createdAt: Date
    /// True for preview/demo backends: approving records the decision but nothing is written anywhere.
    public var isSimulated: Bool
    /// Agent (and run id) that claimed the task and produced the content, as it identified itself.
    public var claimant: String?
    /// For a patch: every file it writes, from the raw patch (H1). Empty for other actions.
    public var files: [String]
    /// For a reply or a resolution: the thread it lands on (a "Fix all feedback" task covers several, D99).
    public var thread: ThreadKey?
    /// For posting review findings: the findings it posts, in order (D101).
    public var findingIDs: [String]

    public init(
        id: String,
        taskID: TaskID,
        action: RemoteActionKind,
        title: String,
        target: String,
        body: String,
        headSHA: String? = nil,
        fingerprint: String,
        warnings: [String] = [],
        canApprove: Bool = true,
        blockedReason: String? = nil,
        createdAt: Date,
        isSimulated: Bool,
        claimant: String? = nil,
        files: [String] = [],
        thread: ThreadKey? = nil,
        findingIDs: [String] = []
    ) {
        self.thread = thread
        self.findingIDs = findingIDs
        self.claimant = claimant
        self.files = files
        self.id = id
        self.taskID = taskID
        self.action = action
        self.title = title
        self.target = target
        self.body = body
        self.headSHA = headSHA
        self.fingerprint = fingerprint
        self.warnings = warnings
        self.canApprove = canApprove
        self.blockedReason = blockedReason
        self.createdAt = createdAt
        self.isSimulated = isSimulated
    }
}

/// Every user action available in the menu bar popover and the main window (PLAN §1 user stories, §4).
public nonisolated enum AppCommand: Sendable, CustomStringConvertible {
    // MARK: Attention
    case markRead(attentionID: String, read: Bool)
    case acknowledge(attentionID: String)
    case snooze(attentionID: String, until: Date)
    case dismissAttention(attentionID: String)

    // MARK: Reviews
    /// Approves someone else's PR/MR as the owner from the app (D59), after their confirmation. Only sent when
    /// `AppModel.approvalRoute` is `.inApp`; otherwise the provider page opens instead.
    case approveChangeRequest(ChangeRequestKey)

    // MARK: Tasks
    /// "Fix now" / "Investigate with AI" / "Draft reply" / "Address with AI". Creates `waiting_for_agent` only.
    case createTask(attentionID: String, type: TaskType)
    case cancelTask(TaskID)
    case retryTask(TaskID)
    case reopenTask(TaskID)
    case dismissTask(TaskID)
    case unblockTask(TaskID)
    case markTaskDone(TaskID)
    /// "In progress" set by hand (D40).
    case startTaskManually(TaskID)
    /// Adds inbox items (same change request) to an active task; an item attached elsewhere moves (D38).
    case attachToTask(TaskID, attentionIDs: [String])
    /// Removes an attached item from a task; the item returns to the inbox without a task.
    case detachFromTask(TaskID, attentionID: String)
    /// Merges the first task into the second (same change request); the first is dismissed.
    case mergeTask(TaskID, into: TaskID)
    /// "Fix all feedback" (D99): one task for every unresolved review thread and failing check of your own open
    /// change request (or its active Fix all task). Creates `waiting_for_agent` only.
    /// `only`: the chosen feedback (`FixAllFeedback.attachmentID`), nil for all of it.
    case fixAllFeedback(ChangeRequestKey, only: Set<String>? = nil)
    /// "Discard and retry": rejects the submitted result and returns the task to `waiting_for_agent`.
    case rejectResult(TaskID, note: String?)
    /// Builds the exact preview of an action for the review gate.
    case requestActionPreview(TaskID, RemoteActionKind)
    /// The preview of a reply or resolution on one of the task's threads ("Fix all feedback", D99).
    case requestThreadActionPreview(TaskID, RemoteActionKind, thread: ThreadKey)
    /// "Paste the agent's answer" (D102): a task handed over Without MCP gets the agent's reply (and optionally its
    /// patch) from the owner and moves to `ready_for_review`; the review gate works as for an agent's result.
    case submitOwnerResult(TaskID, reply: String?, patch: String?, threadReplies: [ThreadReplyProposal] = [])

    // MARK: Review with AI (D101)
    /// The review task of an open change request: the active one, or a new one in `waiting_for_agent`.
    case startReviewTask(ChangeRequestKey)
    /// "Paste findings": the findings block the agent printed Without MCP (schema checked strictly, every file and
    /// line checked against the diff).
    case submitPastedFindings(TaskID, text: String)
    /// The text a draft finding posts (empty: the agent's text again).
    case editFinding(TaskID, findingID: String, body: String)
    /// The owner's words in place of the agent's proposed reply (nil thread: the task's own). Saved, never posted.
    case editReply(TaskID, thread: ThreadKey?, body: String)
    /// Discards a draft finding, or brings a discarded one back.
    case setFindingDiscarded(TaskID, findingID: String, discarded: Bool)
    /// The preview of posting these draft findings (nil: every draft) as inline comments.
    case requestFindingsPreview(TaskID, findingIDs: [String]?)
    /// Approves exactly the previewed content (matched by id + fingerprint).
    case approvePreview(ActionPreview)
    /// Declines a preview; nothing is written and the decision is recorded.
    case declinePreview(ActionPreview)

    // MARK: Sync and notifications
    case refresh(account: AccountKey?)
    /// nil resumes notifications.
    case pauseNotifications(until: Date?)
    case setQuietHours(QuietHours?)
    /// Settings ▸ Notifications ▸ "Notify me about" (persisted by the engine, honoured by Sync).
    case setNotificationCategory(NotificationCategory, enabled: Bool)
    /// Which PRs/MRs besides the user's own are tracked (Settings ▸ General ▸ Tracking).
    case setTrackingPreferences(TrackingPreferences)
    /// Settings ▸ Agents ▸ "Agent read access" (engine setting; default: only their tasks).
    case setAgentReadAccess(AgentReadAccess)
    /// Settings ▸ Agents ▸ "Agent integration": MCP and prompts, prompts only, or no AI.
    case setAgentIntegration(AgentIntegration)
    /// The license's limits for the engine (rules, MCP task loop); sent by the app after each license check.
    case setFeatureLimits(EngineFeatureLimits)

    // MARK: Data
    /// Removes the isolated worktrees of these finished tasks (Settings ▸ Data ▸ Clean up, after confirmation).
    case cleanUpWorktrees([TaskID])

    // MARK: Rules
    case saveRule(Rule)
    case deleteRule(id: String)
    /// Only the user can activate a rule (agent proposals stay pending until then).
    case activateRule(id: String, active: Bool)

    // MARK: Accounts
    case connectAccount(ConnectAccountRequest)
    /// Browser sign-in, step 1 (D118): asks the provider for a code. The result's `deviceSignIn` is shown; nothing
    /// opens in the browser until the owner clicks.
    case beginDeviceSignIn(DeviceSignInRequest)
    /// Step 2: waits for the owner's approval in the browser, then connects like a pasted token. Cancelling the
    /// calling task stops waiting (no banner).
    case finishDeviceSignIn(id: String, label: String?)
    case disconnectAccount(AccountKey)
    case setWritesEnabled(AccountKey, Bool)
    /// Settings ▸ Accounts ▸ "Repositories to watch": only these repositories are synced (nil follows the
    /// mapped checkouts again; an empty list syncs every repository).
    case setWatchedRepositories(AccountKey, [RepoKey]?)
    /// Settings ▸ Accounts ▸ "Check for updates".
    case setRefreshInterval(AccountKey, RefreshInterval)

    // MARK: Repository mappings
    case addMapping(repo: RepoKey, repoFullPath: String, checkoutPath: String)
    /// "Choose Folder…": inspects the folder (a subfolder maps its checkout's top level) and matches its remotes.
    /// Exact → saved and confirmed; probable → saved, needs Confirm; mismatch or not a checkout → nothing saved,
    /// the result carries `mappingPreview` (remotes found vs expected). `mapAnyway` saves a mismatched checkout
    /// confirmed (only offered when `MappingPreview.canMapAnyway`).
    case mapCheckoutFolder(repo: RepoKey, repoFullPath: String, checkoutPath: String, mapAnyway: Bool)
    case confirmMapping(id: String)
    case removeMapping(id: String)

    // MARK: Handoff and links
    /// Copies the MCP handoff command. `prompt` replaces the generated command when the owner added custom
    /// instructions or edited it in the handoff panel (D70).
    case copyHandoffCommand(TaskID, agent: AgentKind?, prompt: String? = nil)
    /// Opens the agent with the MCP handoff prompt in `directory`, the repository's local checkout (D61); `prompt`
    /// as in `copyHandoffCommand` (D70).
    case openInAgent(TaskID, agent: AgentKind, directory: String, prompt: String? = nil)
    /// "Without MCP" (D60): opens the agent in `directory` with a self-contained prompt.
    case openPromptInAgent(TaskID, agent: AgentKind, directory: String, prompt: String)
    /// "Review with AI" (D60): opens the agent in `directory` with a review prompt.
    case openReviewInAgent(ChangeRequestKey, agent: AgentKind, directory: String, prompt: String)
    /// "Address with AI" / "Write tests with AI" on a thread of your own change request (D76): the prompt in a new
    /// Terminal window at the repository's folder, like a review.
    case openThreadPromptInAgent(ChangeRequestKey, agent: AgentKind, directory: String, prompt: String)
    /// On-demand CI log excerpt for a failing check (bounded, redacted).
    case loadCheckLog(CheckKey)
    /// On-demand unified diff of a change request (bounded, redacted): code context for comments whose provider
    /// sends no diff hunk (Bitbucket, GitLab).
    case loadDiff(ChangeRequestKey)
    /// The stored CI log excerpt of a check, without contacting the provider (D66): `logExcerpt` + `cached`, or
    /// neither when nothing is stored.
    case cachedCheckLog(CheckKey)
    /// The stored diff of a change request, without contacting the provider (D66): `diff` + `cached`, or neither.
    case cachedDiff(ChangeRequestKey)
    case openURL(URL)

    // MARK: Agent setup (wizard)
    /// Detects installed agents and their registration again.
    case refreshAgents
    /// Builds the exact plan (command, config snippet, files touched, backup folder) shown before consent.
    case prepareAgentRegistration(AgentKind, RegistrationAction)
    /// Applies a plan the owner confirmed in the UI (`RegistrationConsent.userConfirmed`). Backs up first.
    case applyAgentRegistration(MCPRegistrationPlan, RegistrationConsent)
    /// Spawns the bundled helper, lists its tools and makes a read-only round trip; only then "Connected".
    case verifyAgent(AgentKind)
    /// Settings ▸ Agents: deletes every agent-config backup MergeCue kept.
    case deleteAgentConfigBackups

    // MARK: Checkouts
    /// Local checkouts whose remotes match a repository (with confidence).
    case findCheckouts(RepoKey)
    /// Lists every repository of an account through the provider (cached; `forceRefresh` asks again). Runs in the
    /// background; progress and the result arrive in `AppState.repositoryLists`.
    case loadRepositories(AccountKey, forceRefresh: Bool)
    /// Searches the default folders for checkouts of these (unmapped) repositories, in order, bounded; exact remote
    /// matches are mapped automatically. Runs in the background; progress is in `AppState.checkoutScan`.
    case scanCheckouts([RepoKey])
    /// Stops the running checkout scan (nothing is mapped by a cancelled scan).
    case cancelCheckoutScan
    /// Settings ▸ Repositories ▸ Search folders (nil restores the defaults).
    case setCheckoutSearchFolders([String]?)

    // MARK: App and data
    case setLaunchAtLogin(Bool)
    /// Asks macOS for notification permission (onboarding; never silently at launch).
    case requestNotificationPermission
    /// Settings › Notifications › Send Test Notification.
    case sendTestNotification
    /// Writes a copy of the local database (no credentials) to a file the owner picked.
    case exportDatabase(to: URL)
    /// Deletes every stored credential and record (after the owner confirmed).
    case resetAllData

    /// Safe, secret-free name for logs and diagnostics.
    public var description: String {
        switch self {
        case .markRead: "markRead"
        case .acknowledge: "acknowledge"
        case .snooze: "snooze"
        case .dismissAttention: "dismissAttention"
        case .approveChangeRequest: "approveChangeRequest"
        case .createTask(_, let type): "createTask(\(type.rawValue))"
        case .cancelTask: "cancelTask"
        case .retryTask: "retryTask"
        case .reopenTask: "reopenTask"
        case .dismissTask: "dismissTask"
        case .unblockTask: "unblockTask"
        case .markTaskDone: "markTaskDone"
        case .startTaskManually: "startTaskManually"
        case .attachToTask(_, let ids): "attachToTask(\(ids.count))"
        case .detachFromTask: "detachFromTask"
        case .mergeTask: "mergeTask"
        case .fixAllFeedback: "fixAllFeedback"
        case .requestThreadActionPreview(_, let kind, _): "requestThreadActionPreview(\(kind.rawValue))"
        case .rejectResult: "rejectResult"
        case .requestActionPreview(_, let kind): "requestActionPreview(\(kind.rawValue))"
        case .approvePreview: "approvePreview"
        case .submitOwnerResult(_, let reply, let patch, let replies): "submitOwnerResult(reply: \(reply != nil), patch: \(patch != nil), replies: \(replies.count))"
        case .startReviewTask: "startReviewTask"
        case .submitPastedFindings: "submitPastedFindings"
        case .editFinding: "editFinding"
        case .editReply: "editReply"
        case .setFindingDiscarded(_, _, let discarded): "setFindingDiscarded(\(discarded))"
        case .requestFindingsPreview(_, let ids): "requestFindingsPreview(\(ids?.count ?? -1))"
        case .declinePreview: "declinePreview"
        case .refresh: "refresh"
        case .pauseNotifications: "pauseNotifications"
        case .setQuietHours: "setQuietHours"
        case .setNotificationCategory(let category, _): "setNotificationCategory(\(category.rawValue))"
        case .setTrackingPreferences: "setTrackingPreferences"
        case .cleanUpWorktrees(let ids): "cleanUpWorktrees(\(ids.count))"
        case .setAgentReadAccess(let access): "setAgentReadAccess(\(access.rawValue))"
        case .setAgentIntegration(let integration): "setAgentIntegration(\(integration.rawValue))"
        case .setFeatureLimits: "setFeatureLimits"
        case .saveRule: "saveRule"
        case .deleteRule: "deleteRule"
        case .activateRule: "activateRule"
        case .connectAccount(let request): "connectAccount(\(request.kind.rawValue))"
        case .beginDeviceSignIn(let request): "beginDeviceSignIn(\(request.kind.rawValue))"
        case .finishDeviceSignIn: "finishDeviceSignIn"
        case .disconnectAccount: "disconnectAccount"
        case .setWritesEnabled: "setWritesEnabled"
        case .setWatchedRepositories(_, let repos): "setWatchedRepositories(\(repos?.count ?? -1))"
        case .setRefreshInterval(_, let interval): "setRefreshInterval(\(interval.rawValue))"
        case .addMapping: "addMapping"
        case .mapCheckoutFolder(_, _, _, let anyway): "mapCheckoutFolder(anyway: \(anyway))"
        case .cancelCheckoutScan: "cancelCheckoutScan"
        case .setCheckoutSearchFolders(let folders): "setCheckoutSearchFolders(\(folders?.count ?? -1))"
        case .confirmMapping: "confirmMapping"
        case .removeMapping: "removeMapping"
        case .copyHandoffCommand: "copyHandoffCommand"
        case .openInAgent(_, let agent, _, _): "openInAgent(\(agent.rawValue))"
        case .openPromptInAgent(_, let agent, _, _): "openPromptInAgent(\(agent.rawValue))"
        case .openReviewInAgent(_, let agent, _, _): "openReviewInAgent(\(agent.rawValue))"
        case .openThreadPromptInAgent(_, let agent, _, _): "openThreadPromptInAgent(\(agent.rawValue))"
        case .loadCheckLog: "loadCheckLog"
        case .loadDiff: "loadDiff"
        case .cachedCheckLog: "cachedCheckLog"
        case .cachedDiff: "cachedDiff"
        case .openURL: "openURL"
        case .refreshAgents: "refreshAgents"
        case .prepareAgentRegistration(let kind, let action): "prepareAgentRegistration(\(kind.rawValue), \(action.rawValue))"
        case .applyAgentRegistration(let plan, _): "applyAgentRegistration(\(plan.agent.rawValue), \(plan.action.rawValue))"
        case .verifyAgent(let kind): "verifyAgent(\(kind.rawValue))"
        case .deleteAgentConfigBackups: "deleteAgentConfigBackups"
        case .findCheckouts: "findCheckouts"
        case .loadRepositories(_, let force): "loadRepositories(force: \(force))"
        case .scanCheckouts(let repos): "scanCheckouts(\(repos.count))"
        case .setLaunchAtLogin(let enabled): "setLaunchAtLogin(\(enabled))"
        case .requestNotificationPermission: "requestNotificationPermission"
        case .sendTestNotification: "sendTestNotification"
        case .exportDatabase: "exportDatabase"
        case .resetAllData: "resetAllData"
        }
    }
}

/// Outcome of an `AppCommand`.
public nonisolated struct AppCommandResult: Sendable {
    /// Short confirmation shown as a banner.
    public var message: String?
    /// An approved action the gate stopped because its thread or the head changed: nothing was written, and other
    /// replies may still be posted.
    public var stoppedBeforeWriting = false
    /// Set by `.requestActionPreview`; the UI shows it in the approval sheet.
    public var preview: ActionPreview?
    /// Set by `.copyHandoffCommand`; the UI copies it to the pasteboard.
    public var handoffCommand: String?
    /// A URL the UI should open (provider link, token page).
    public var urlToOpen: URL?
    /// Set by `.createTask`.
    public var createdTaskID: TaskID?
    /// Set by `.loadCheckLog`.
    public var logExcerpt: LogExcerpt?
    /// Set by `.loadDiff`.
    public var diff: DiffPayload?
    /// Set by `.cachedCheckLog` / `.cachedDiff` with the stored value: when it was fetched and whether it still
    /// matches the change request (D66).
    public var cached: CacheStamp?
    /// Set by `.prepareAgentRegistration`: shown in full before the owner consents.
    public var registrationPlan: MCPRegistrationPlan?
    /// Set by `.verifyAgent`.
    public var verification: AgentVerification?
    /// Set by `.beginDeviceSignIn`: the code the owner types in the browser.
    public var deviceSignIn: DeviceSignInPrompt?
    /// Set by `.findCheckouts`.
    public var mappingSuggestions: [MappingSuggestion]?
    /// Set by `.mapCheckoutFolder` when nothing was saved (mismatch / not a checkout): what was found vs expected.
    public var mappingPreview: MappingPreview?
    /// Set by `.mapCheckoutFolder` when a mapping was saved.
    public var savedMapping: RepoMapping?
    /// Banner tone for `message` (nil = derived: success for handoffs/new tasks, neutral otherwise). Recorded
    /// refusals (an approved action blocked by fresh state, a failed write) use `.critical`.
    public var tone: Tone?

    public init(
        message: String? = nil,
        preview: ActionPreview? = nil,
        handoffCommand: String? = nil,
        urlToOpen: URL? = nil,
        createdTaskID: TaskID? = nil,
        logExcerpt: LogExcerpt? = nil,
        diff: DiffPayload? = nil,
        cached: CacheStamp? = nil,
        registrationPlan: MCPRegistrationPlan? = nil,
        verification: AgentVerification? = nil,
        mappingSuggestions: [MappingSuggestion]? = nil,
        mappingPreview: MappingPreview? = nil,
        savedMapping: RepoMapping? = nil,
        deviceSignIn: DeviceSignInPrompt? = nil,
        tone: Tone? = nil
    ) {
        self.deviceSignIn = deviceSignIn
        self.mappingPreview = mappingPreview
        self.savedMapping = savedMapping
        self.message = message
        self.preview = preview
        self.handoffCommand = handoffCommand
        self.urlToOpen = urlToOpen
        self.createdTaskID = createdTaskID
        self.logExcerpt = logExcerpt
        self.diff = diff
        self.cached = cached
        self.registrationPlan = registrationPlan
        self.verification = verification
        self.mappingSuggestions = mappingSuggestions
        self.tone = tone
    }

    public static let none = AppCommandResult()
}

/// When a cached detail was fetched and whether it is still current (D66).
public nonisolated struct CacheStamp: Sendable, Hashable {
    public var fetchedAt: Date
    /// Fetched for the current head / check run. A stale value is shown while a refresh runs.
    public var isCurrent: Bool

    public init(fetchedAt: Date, isCurrent: Bool) {
        self.fetchedAt = fetchedAt
        self.isCurrent = isCurrent
    }
}

/// The short, agent-agnostic handoff command (PLAN §7). It carries only the task id and its handoff code (S7); the
/// agent fetches context through MergeCue MCP.
public nonisolated enum HandoffText {
    public static func command(for taskID: TaskID, handoffCode: String? = nil) -> String {
        "Work on MergeCue task \(taskID.rawValue)\(HandoffCode.promptFragment(handoffCode)). Use MergeCue MCP for context and status updates. "
            + "Work only in the designated checkout. Stop before publishing anything."
    }
}

/// Outcome of the agent wizard's verification step (`tools/list` + a read-only round trip through the helper).
public nonisolated struct AgentVerification: Sendable, Hashable {
    public var agent: AgentKind
    /// True only when the helper answered as `mergecue` with every required tool and the read-only call succeeded.
    public var succeeded: Bool
    public var toolCount: Int
    public var missingTools: [String]
    /// "list_attention answered", "MergeCue is not running", …
    public var roundTrip: String
    public var checkedAt: Date

    public init(agent: AgentKind, succeeded: Bool, toolCount: Int, missingTools: [String], roundTrip: String, checkedAt: Date) {
        self.agent = agent
        self.succeeded = succeeded
        self.toolCount = toolCount
        self.missingTools = missingTools
        self.roundTrip = roundTrip
        self.checkedAt = checkedAt
    }
}
