@_exported import AgentHandoff
import Foundation
import MergeCueCore
import MergeCueEngine

/// A connected account together with its independent sync status and the adapter's capability manifest.
public nonisolated struct AccountState: Sendable, Hashable, Identifiable {
    public var account: Account
    public var status: AccountSyncStatus
    public var capabilities: CapabilityManifest

    public init(account: Account, status: AccountSyncStatus, capabilities: CapabilityManifest) {
        self.account = account
        self.status = status
        self.capabilities = capabilities
    }

    public var id: AccountKey { account.id }
    public var kind: ProviderKind { account.kind }
}

/// A task with its append-only activity history and its artifacts.
public nonisolated struct TaskRecord: Sendable, Hashable, Identifiable {
    public var task: MCTask
    /// Chronological (oldest first).
    public var activities: [TaskActivity]
    public var artifacts: [Artifact]

    public init(task: MCTask, activities: [TaskActivity] = [], artifacts: [Artifact] = []) {
        self.task = task
        self.activities = activities
        self.artifacts = artifacts
    }

    public var id: TaskID { task.id }
    public var state: TaskState { task.state }

    /// The most recent artifact of `kind`.
    public func artifact(_ kind: ArtifactKind) -> Artifact? {
        artifacts.last { $0.kind == kind }
    }

    /// What was really done with the latest result (never just approved): a failed or stopped write can be tried again.
    public var performedActions: Set<RemoteActionKind> {
        Set(TaskActivity.sinceLatestResult(activities).compactMap { $0.data["performed_action"].flatMap(RemoteActionKind.init(rawValue:)) })
    }

    /// "post_reply:<thread id>" of the latest result's replies already posted (`performed`) or declined.
    public func settledTargets(_ key: String) -> Set<String> {
        Set(TaskActivity.sinceLatestResult(activities).compactMap { $0.data[key] })
    }

    /// The most recent agent-reported progress entry.
    public var latestProgress: TaskActivity? {
        activities.last { $0.kind == .progress }
    }

    /// Whether an agent really holds the task (a successful `claim_task` produced a lease).
    public var hasRealClaim: Bool {
        task.state == .working && task.lease != nil
    }

    /// `working` because the owner set "In progress" by hand (no agent lease).
    public var isManuallyInProgress: Bool {
        task.state == .working && task.lease == nil
            && activities.last(where: { $0.toState == .working })?.kind == .startedManually
    }
}

/// Whether the MergeCue MCP server is registered with (and verified for) an agent. The agent kinds and the
/// detection result are AgentHandoff's (`AgentKind`, `DetectedAgent`); this is the UI's summary of the setup.
public nonisolated enum MCPConnectionState: Sendable, Hashable {
    case notRegistered
    /// Registered with this Mac's helper; `verifiedAt` is set once a `tools/list` + read-only round trip succeeded.
    case registered(verifiedAt: Date?)
    /// A `mergecue` entry exists but launches another copy of the helper (an old install, a development build).
    /// `command` is the abbreviated path, shown only behind a "Details" disclosure (B3).
    case registeredElsewhere(command: String)
    /// The agent's CLI could not be queried; `detail` is the redacted CLI message, shown only behind "Details".
    case unreadable(detail: String)
    /// Anything else that needs the owner (the helper is missing next to the app).
    case needsAttention(String)

    /// Short plain-language status for chips and notes. Never a path or a CLI message (B3).
    public var displayText: String {
        switch self {
        case .notRegistered: "Not set up yet"
        case .registered(let verifiedAt): verifiedAt == nil ? "Set up, not verified yet" : "Connected"
        case .registeredElsewhere: "Points to another copy of MergeCue"
        case .unreadable: "Couldn't check the setup"
        case .needsAttention(let message): message
        }
    }

    /// One sentence on what is wrong and what fixes it, for the setup card and the handoff note.
    public func explanation(agent: String) -> String {
        switch self {
        case .notRegistered:
            "\(agent) doesn't know about MergeCue yet. Set it up once so it can fetch tasks and report progress."
        case .registered(let verifiedAt):
            verifiedAt == nil ? "\(agent) is set up. Verify the connection to make sure it reaches this MergeCue."
                : "\(agent) reaches this MergeCue."
        case .registeredElsewhere:
            "\(agent) is set up with another copy of MergeCue, so tasks you hand it from here won't reach this app. "
                + "Fix the registration to point it at this copy."
        case .unreadable:
            "MergeCue couldn't ask \(agent) how it is set up. Detect agents again, or check that \(agent) runs in Terminal."
        case .needsAttention(let message):
            message
        }
    }

    /// The technical detail behind the plain status (a path or a CLI message), for a "Details" disclosure.
    public var technicalDetail: String? {
        switch self {
        case .registeredElsewhere(let command): "Registered command: \(command)"
        case .unreadable(let detail): detail.isEmpty ? nil : detail
        case .notRegistered, .registered, .needsAttention: nil
        }
    }

    /// "Fix Registration" is the next step: the existing entry has to be replaced before a handoff can work.
    public var needsFix: Bool {
        if case .registeredElsewhere = self { return true }
        return false
    }

    /// Only a verified registration counts as connected.
    public var isVerified: Bool {
        if case .registered(let verifiedAt) = self { return verifiedAt != nil }
        return false
    }

    public var isRegistered: Bool {
        if case .registered = self { return true }
        return false
    }
}

/// A coding agent found on this Mac, with the state of its MergeCue MCP setup.
public nonisolated struct AgentStatus: Sendable, Hashable, Identifiable {
    public var kind: AgentKind
    /// AgentHandoff's detection result (executable, version, how it was found).
    public var detected: DetectedAgent
    public var mcpRegistration: MCPConnectionState
    /// A tested launcher can open the task's checkout in a new Terminal window without touching existing sessions.
    public var canOpenTasks: Bool

    public init(detected: DetectedAgent, mcpRegistration: MCPConnectionState, canOpenTasks: Bool = true) {
        self.kind = detected.kind
        self.detected = detected
        self.mcpRegistration = mcpRegistration
        self.canOpenTasks = canOpenTasks
    }

    public var id: String { kind.rawValue + ":" + detected.executablePath }
    public var name: String { kind.displayName }
    public var version: String? { detected.version }
    /// Executable path with `~` for the home directory.
    public var path: String { UIFormat.abbreviatedPath(detected.executablePath) }
}

/// Launch-at-login state (mirrors `MergeCueRuntime.LoginItemStatus`).
public nonisolated enum LoginItemState: String, Sendable, Hashable {
    case enabled, disabled, requiresApproval, unavailable
    /// Running from a disk image or a translocated copy: waits until MergeCue is in Applications (F2).
    case notInstalled
}

/// Where the running backend keeps its data and how agents reach it (Settings › Data, onboarding, agent setup).
public nonisolated struct RuntimeInfo: Sendable, Hashable {
    /// Data root (`~/Library/Application Support/MergeCue`, `<root>/demo` in demo mode, or `MERGECUE_HOME`).
    public var dataRoot: String
    public var databasePath: String
    public var worktreesPath: String
    public var logsPath: String
    /// Where agent config backups go before MergeCue changes an agent's MCP configuration.
    public var backupsPath: String
    public var socketPath: String
    public var ipcRunning: Bool
    /// The bundled `mergecue-mcp` agents are configured with (nil when not found).
    public var helperPath: String?
    /// `MERGECUE_HOME` the helper needs when this runtime does not use the default location.
    public var helperHome: String?
    public var loginItem: LoginItemState
    /// Agent-config backups currently kept (Settings ▸ Agents; at most 3 per agent).
    public var agentBackupCount: Int

    public init(dataRoot: String, databasePath: String, worktreesPath: String, logsPath: String, backupsPath: String,
                socketPath: String, ipcRunning: Bool, helperPath: String?, helperHome: String? = nil,
                loginItem: LoginItemState, agentBackupCount: Int = 0) {
        self.agentBackupCount = agentBackupCount
        self.dataRoot = dataRoot
        self.databasePath = databasePath
        self.worktreesPath = worktreesPath
        self.logsPath = logsPath
        self.backupsPath = backupsPath
        self.socketPath = socketPath
        self.ipcRunning = ipcRunning
        self.helperPath = helperPath
        self.helperHome = helperHome
        self.loginItem = loginItem
    }
}

/// Everything the UI shows, as one consistent value built from Core domain types.
public nonisolated struct AppState: Sendable, Hashable {
    public var accounts: [AccountState]
    public var attention: [AttentionItem]
    public var tasks: [TaskRecord]
    public var changeRequests: [ChangeRequestSnapshot]
    public var rules: [Rule]
    public var mappings: [RepoMapping]
    /// Agents found on this Mac (only detected ones).
    public var agents: [AgentStatus]
    /// Project instruction files (`AGENTS.md`, `CLAUDE.md`) found at the root of each mapped checkout, keyed by
    /// checkout path. MergeCue only checks that they exist; it never reads them into the agent's context.
    public var instructionFiles: [String: [String]]
    /// nil for the in-memory preview.
    public var runtime: RuntimeInfo?
    public var notificationsPausedUntil: Date?
    public var quietHours: QuietHours?
    public var notificationPreferences: NotificationPreferences
    /// Which PRs/MRs besides the user's own are tracked.
    public var trackingPreferences: TrackingPreferences
    public var lastRefreshAt: Date?
    /// Last scheduled housekeeping (history retention) run; nil = never / preview.
    public var lastMaintenance: MaintenanceReport?
    /// Worktrees of finished tasks listed in Settings ▸ Data (removed only when the owner clicks Clean up).
    public var worktreeCleanupCandidates: [WorktreeCleanupCandidate]
    /// Every repository of each account (`.loadRepositories`), for mapping repositories without open PRs/MRs.
    public var repositoryLists: [AccountKey: RepositoryListState]
    /// The local checkout scan (`.scanCheckouts`).
    public var checkoutScan: CheckoutScanState
    /// Settings ▸ Repositories ▸ Search folders (engine setting; the scan walks these).
    public var checkoutSearchFolders: [String]
    /// Settings ▸ Agents ▸ "Agent read access" (engine setting).
    public var agentReadAccess: AgentReadAccess
    /// Settings ▸ Agents ▸ "Agent integration" (engine setting; access modes).
    public var agentIntegration: AgentIntegration

    public init(
        accounts: [AccountState] = [],
        attention: [AttentionItem] = [],
        tasks: [TaskRecord] = [],
        changeRequests: [ChangeRequestSnapshot] = [],
        rules: [Rule] = [],
        mappings: [RepoMapping] = [],
        agents: [AgentStatus] = [],
        instructionFiles: [String: [String]] = [:],
        runtime: RuntimeInfo? = nil,
        notificationsPausedUntil: Date? = nil,
        quietHours: QuietHours? = nil,
        notificationPreferences: NotificationPreferences = .allEnabled,
        trackingPreferences: TrackingPreferences = .all,
        lastRefreshAt: Date? = nil,
        lastMaintenance: MaintenanceReport? = nil,
        worktreeCleanupCandidates: [WorktreeCleanupCandidate] = [],
        repositoryLists: [AccountKey: RepositoryListState] = [:],
        checkoutScan: CheckoutScanState = .idle,
        checkoutSearchFolders: [String] = [],
        agentReadAccess: AgentReadAccess = .default,
        agentIntegration: AgentIntegration = .default
    ) {
        self.repositoryLists = repositoryLists
        self.checkoutScan = checkoutScan
        self.checkoutSearchFolders = checkoutSearchFolders
        self.accounts = accounts
        self.attention = attention
        self.tasks = tasks
        self.changeRequests = changeRequests
        self.rules = rules
        self.mappings = mappings
        self.agents = agents
        self.instructionFiles = instructionFiles
        self.runtime = runtime
        self.notificationsPausedUntil = notificationsPausedUntil
        self.quietHours = quietHours
        self.notificationPreferences = notificationPreferences
        self.trackingPreferences = trackingPreferences
        self.lastMaintenance = lastMaintenance
        self.worktreeCleanupCandidates = worktreeCleanupCandidates
        self.lastRefreshAt = lastRefreshAt
        self.agentReadAccess = agentReadAccess
        self.agentIntegration = agentIntegration
    }

    public static let empty = AppState()

    /// Whether notifications are paused at `now`.
    public func notificationsPaused(at now: Date) -> Bool {
        guard let until = notificationsPausedUntil else { return false }
        return until > now
    }
}
