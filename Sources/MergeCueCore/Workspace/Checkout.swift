import Foundation

/// A configured git remote. URLs are stored **sanitized** (`CanonicalRemote.sanitizedURL`): remotes such as
/// `https://user:TOKEN@github.com/…` are common, and this value is persisted and displayed.
public struct GitRemote: Codable, Sendable, Hashable {
    public var name: String
    /// Sanitized fetch URL (no credentials).
    public private(set) var fetchURL: String
    /// Sanitized push URL (no credentials).
    public private(set) var pushURL: String?
    public var canonical: CanonicalRemote?

    /// Sanitizes both URLs. `canonical` defaults to `CanonicalRemote.parse(fetchURL)` of the raw URL.
    public init(name: String, fetchURL: String, pushURL: String? = nil, canonical: CanonicalRemote? = nil) {
        self.name = name
        self.fetchURL = CanonicalRemote.sanitizedURL(fetchURL)
        self.pushURL = pushURL.map(CanonicalRemote.sanitizedURL)
        self.canonical = canonical ?? CanonicalRemote.parse(fetchURL)
    }

    private enum CodingKeys: String, CodingKey {
        case name, fetchURL, pushURL, canonical
    }

    /// Re-sanitizes on decode, so values written by older builds cannot carry credentials forward.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decode(String.self, forKey: .name)
        fetchURL = CanonicalRemote.sanitizedURL(try c.decode(String.self, forKey: .fetchURL))
        pushURL = try c.decodeIfPresent(String.self, forKey: .pushURL).map(CanonicalRemote.sanitizedURL)
        canonical = try c.decodeIfPresent(CanonicalRemote.self, forKey: .canonical)
    }
}

/// GitButler workspace detection result.
public struct GitButlerStatus: Codable, Sendable, Hashable {
    public var isManaged: Bool
    public var workspaceBranch: String?
    /// Human-readable evidence ("gitbutler/workspace branch checked out", ".git/gitbutler exists", …).
    public var evidence: [String]

    public init(isManaged: Bool, workspaceBranch: String? = nil, evidence: [String] = []) {
        self.isManaged = isManaged
        self.workspaceBranch = workspaceBranch
        self.evidence = evidence
    }

    public static let notManaged = GitButlerStatus(isManaged: false)
}

/// Whether a checkout may be written to directly.
public enum CheckoutSafety: String, Codable, Sendable, CaseIterable {
    case safe, dirty
    case gitButlerWorkspace = "gitbutler_workspace"
    case detached
    case notARepository = "not_a_repository"
    case missing

    public var displayName: String {
        switch self {
        case .safe: "Clean checkout"
        case .dirty: "Uncommitted changes"
        case .gitButlerWorkspace: "GitButler workspace"
        case .detached: "Detached HEAD"
        case .notARepository: "Not a git repository"
        case .missing: "Folder not found"
        }
    }
}

/// Result of inspecting a local path.
public struct CheckoutInfo: Codable, Sendable, Hashable {
    public var path: String
    public var isRepository: Bool
    public var topLevel: String?
    public var remotes: [GitRemote]
    public var currentBranch: String?
    public var headSHA: String?
    public var isDirty: Bool
    public var dirtyPaths: [String]
    public var worktrees: [String]
    public var gitButler: GitButlerStatus
    public var safety: CheckoutSafety

    public init(
        path: String,
        isRepository: Bool,
        topLevel: String? = nil,
        remotes: [GitRemote] = [],
        currentBranch: String? = nil,
        headSHA: String? = nil,
        isDirty: Bool = false,
        dirtyPaths: [String] = [],
        worktrees: [String] = [],
        gitButler: GitButlerStatus = .notManaged,
        safety: CheckoutSafety
    ) {
        self.path = path
        self.isRepository = isRepository
        self.topLevel = topLevel
        self.remotes = remotes
        self.currentBranch = currentBranch
        self.headSHA = headSHA
        self.isDirty = isDirty
        self.dirtyPaths = dirtyPaths
        self.worktrees = worktrees
        self.gitButler = gitButler
        self.safety = safety
    }
}

/// Request to create an isolated worktree at a change request head.
public struct WorktreeRequest: Codable, Sendable, Hashable {
    public var taskID: TaskID
    public var checkoutPath: String
    public var fetch: FetchHeadSpec
    public var destinationRoot: String

    public init(taskID: TaskID, checkoutPath: String, fetch: FetchHeadSpec, destinationRoot: String) {
        self.taskID = taskID
        self.checkoutPath = checkoutPath
        self.fetch = fetch
        self.destinationRoot = destinationRoot
    }
}

/// A prepared isolated worktree.
/// The git directories of a task worktree, recorded when MergeCue creates it (before any agent runs there). Every
/// later git command on the worktree is pinned to them (`GIT_DIR`), so an agent that rewrites the worktree's `.git`
/// file cannot redirect MergeCue to a repository (and config) it controls.
public struct WorktreeGitDirs: Codable, Sendable, Hashable {
    /// Absolute git dir of the worktree (`<repo>/.git/worktrees/<id>` for a linked worktree).
    public var gitDir: String
    /// Absolute common dir (the repository's `.git`).
    public var commonDir: String

    public init(gitDir: String, commonDir: String) {
        self.gitDir = gitDir
        self.commonDir = commonDir
    }
}

public struct PreparedWorktree: Codable, Sendable, Hashable {
    public var path: String
    public var baseSHA: String
    /// `refs/mergecue/tasks/<task id>`.
    public var localRef: String
    /// Git directories recorded at creation (nil from implementations that do not report them).
    public var gitDirs: WorktreeGitDirs?

    public init(path: String, baseSHA: String, localRef: String, gitDirs: WorktreeGitDirs? = nil) {
        self.path = path
        self.baseSHA = baseSHA
        self.localRef = localRef
        self.gitDirs = gitDirs
    }

    /// The local ref MergeCue uses for a task.
    public static func localRef(for taskID: TaskID) -> String {
        "refs/mergecue/tasks/\(taskID.rawValue)"
    }
}

public struct ChangedPath: Codable, Sendable, Hashable {
    public var path: String
    public var status: FileChangeStatus

    public init(path: String, status: FileChangeStatus) {
        self.path = path
        self.status = status
    }
}

/// Changes in a worktree relative to a base SHA, recomputed by the app (never trusted from the agent).
public struct WorkspaceChanges: Codable, Sendable, Hashable {
    public var changedPaths: [ChangedPath]
    public var unifiedDiff: String
    public var truncated: Bool
    public var headSHA: String?
    public var hasUncommittedChanges: Bool

    public init(changedPaths: [ChangedPath], unifiedDiff: String, truncated: Bool, headSHA: String? = nil, hasUncommittedChanges: Bool) {
        self.changedPaths = changedPaths
        self.unifiedDiff = unifiedDiff
        self.truncated = truncated
        self.headSHA = headSHA
        self.hasUncommittedChanges = hasUncommittedChanges
    }
}

/// Whether a patch applies cleanly to a checkout.
public struct PatchApplyCheck: Codable, Sendable, Hashable {
    public var canApply: Bool
    public var problems: [String]
    public var targetHeadSHA: String?
    public var targetSafety: CheckoutSafety
    /// What `git apply --numstat` counts in the patch, per file (S2-H1): compared with the rows the preview shows.
    /// nil when git didn't count (an earlier problem, or an inspector that doesn't run git).
    public var numstat: [PatchFileCount]?

    public init(canApply: Bool, problems: [String] = [], targetHeadSHA: String? = nil, targetSafety: CheckoutSafety,
                numstat: [PatchFileCount]? = nil) {
        self.canApply = canApply
        self.problems = problems
        self.targetHeadSHA = targetHeadSHA
        self.targetSafety = targetSafety
        self.numstat = numstat
    }
}

/// One line of `git apply --numstat`: added and removed lines of a file (nil for a binary change).
public struct PatchFileCount: Codable, Sendable, Hashable {
    public var path: String
    public var added: Int?
    public var removed: Int?

    public init(path: String, added: Int?, removed: Int?) {
        self.path = path
        self.added = added
        self.removed = removed
    }

    /// Parses `git apply --numstat` output (`3\t1\tpath`, `-\t-\tpath` for binary).
    public static func parse(numstat: String) -> [PatchFileCount] {
        numstat.split(separator: "\n").compactMap { line in
            let parts = line.split(separator: "\t", maxSplits: 2, omittingEmptySubsequences: false)
            guard parts.count == 3 else { return nil }
            return PatchFileCount(path: String(parts[2]), added: Int(parts[0]), removed: Int(parts[1]))
        }
    }
}

/// Result of a user-approved command.
public struct CommandResult: Codable, Sendable, Hashable {
    public var exitCode: Int32
    public var stdout: String
    public var stderr: String
    public var durationMs: Int

    public init(exitCode: Int32, stdout: String, stderr: String, durationMs: Int) {
        self.exitCode = exitCode
        self.stdout = stdout
        self.stderr = stderr
        self.durationMs = durationMs
    }

    public var succeeded: Bool { exitCode == 0 }
}
