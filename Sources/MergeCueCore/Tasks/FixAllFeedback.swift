import Foundation

/// What the agent says it did about one review thread of a "Fix all feedback" task.
public enum ThreadReplyOutcome: String, Codable, Sendable, Hashable, CaseIterable {
    /// The feedback was addressed (code changed or explained); the reply says how.
    case addressed
    /// The agent could not decide; the owner should answer this one.
    case needsHuman = "needs_human"
    /// The agent disagrees and says why in the reply.
    case declined

    public var displayName: String {
        switch self {
        case .addressed: "Addressed"
        case .needsHuman: "Needs you"
        case .declined: "Declined"
        }
    }
}

/// The agent's proposed reply to one review thread the task covers (`submit_result.thread_replies`). Agent text:
/// redacted on arrival, posted only after the owner approves its own preview.
public struct ThreadReplyProposal: Codable, Sendable, Hashable, Identifiable {
    public var thread: ThreadKey
    public var outcome: ThreadReplyOutcome
    /// The reply to post (nil when the agent proposes none, e.g. `needs_human`).
    public var reply: String?
    /// Why (for `needs_human` and `declined`); shown to the owner, never posted.
    public var reason: String?

    public init(thread: ThreadKey, outcome: ThreadReplyOutcome, reply: String? = nil, reason: String? = nil) {
        self.thread = thread
        self.outcome = outcome
        self.reply = reply
        self.reason = reason
    }

    public var id: String { thread.id }

    /// The reply with content, if any.
    public var postableReply: String? {
        guard let reply, !reply.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return reply
    }
}

/// "Fix all feedback" (market plan feature 1): one task for every unresolved review thread and failing check of the
/// owner's own open change request. Shared by the engine (which builds the task) and the UI (which shows the count).
public enum FixAllFeedback {
    /// One origin plus `TaskMerging.maxAttachments` attachments.
    public static let maxItems = TaskMerging.maxAttachments + 1

    /// The feedback a Fix all task covers: unresolved, current threads with a comment by someone other than the
    /// owner (`viewerRemoteID`), then the failing checks of the current head (newest run per check name). Bounded
    /// to `maxItems`, threads first. `includesOutdated` adds open threads on code that changed since: offered when the
    /// owner chooses the feedback, never picked for them.
    public static func targets(_ snapshot: ChangeRequestSnapshot, viewerRemoteID: String?, includesOutdated: Bool = false) -> (threads: [ReviewThread], checks: [CheckRun]) {
        let threads = snapshot.threads
            .filter { thread in
                thread.isUnresolved && (includesOutdated || !thread.isOutdated)
                    && thread.comments.contains { viewerRemoteID == nil || $0.author.remoteID != viewerRemoteID }
            }
            .sorted { ($0.lastActivityAt, $0.key.id) < ($1.lastActivityAt, $1.key.id) }
        let checks = CheckRun.currentRuns(snapshot.checks)
            .filter(\.status.isFailing)
            .sorted { $0.key.id < $1.key.id }
        let keptThreads = Array(threads.prefix(maxItems))
        let keptChecks = Array(checks.prefix(max(0, maxItems - keptThreads.count)))
        return (keptThreads, keptChecks)
    }

    /// Synthetic attachment id for feedback that has no inbox item (cleared from the inbox but still open on the
    /// provider). Never matches a real attention item id.
    public static func attachmentID(thread: ThreadKey) -> String { "fixall:thread:\(thread.id)" }
    public static func attachmentID(check: CheckKey) -> String { "fixall:check:\(check.id)" }
}

extension MCTask {
    /// Every review thread the task covers: the main one, then the attached ones.
    public var coveredThreads: [ThreadKey] {
        var seen = Set<String>()
        return ([origin.thread] + attachments.map(\.thread)).compactMap { $0 }.filter { seen.insert($0.id).inserted }
    }

    /// Whether the task already works on this thread or check (by key, so feedback without an inbox item counts too).
    public func covers(thread: ThreadKey? = nil, check: CheckKey? = nil) -> Bool {
        if let thread { return coveredThreads.contains(thread) }
        if let check { return origin.check?.id == check.id || attachments.contains { $0.check?.id == check.id } }
        return false
    }

    /// The threads a prompt numbers (`AgentPrompts`): item 1 is the main one, then the attachments in order. Checks
    /// keep their number and have no thread.
    public var numberedThreads: [(number: Int, thread: ThreadKey)] {
        var seen = Set<String>()
        return ([origin.thread] + attachments.map(\.thread)).enumerated().compactMap { index, thread in
            guard let thread, seen.insert(thread.id).inserted else { return nil }
            return (index + 1, thread)
        }
    }

    /// The reply the agent proposed for `thread`: its `threadReplies` entry, else `proposedReply` for the main thread.
    public func proposedReply(for thread: ThreadKey) -> String? {
        if let entry = threadReplies.first(where: { $0.thread == thread }) { return entry.postableReply }
        return thread == origin.thread ? proposedReply : nil
    }
}
