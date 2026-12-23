import Foundation
import MergeCueCore
import MergeCueStore

extension MergeCueEngine {
    // MARK: Read

    /// Tasks in `states` (every task when nil), most recently updated first.
    public func tasks(states: Set<TaskState>? = nil) async throws(EngineError) -> [MCTask] {
        try await uiCall { try await database.tasks(states: states) }
    }

    /// A task with its activities, artifacts and approvals.
    public func taskDetail(_ id: TaskID) async throws(EngineError) -> TaskDetail {
        try await uiCall { try await loadDetail(id) }
    }

    /// Every task with its history (for the Tasks view and the popover sections). This runs on every UI reload
    /// (BP-M7): the history of the tasks that need it is read in three queries, not three per task, and finished
    /// tasks reuse their details from the last reload until they change.
    public func taskDetails(states: Set<TaskState>? = nil) async throws(EngineError) -> [TaskDetail] {
        try await uiCall {
            let generation = finishedDetailGeneration
            let tasks = try await database.tasks(states: states)
            var cached: [TaskID: TaskDetail] = [:]
            for task in tasks where task.isTerminal {
                if let detail = finishedDetailCache[task.id], detail.task.version == task.version { cached[task.id] = detail }
            }
            let history = try await database.history(tasks: tasks.filter { cached[$0.id] == nil }.map(\.id))
            let details = tasks.map { task in
                if let detail = cached[task.id] {
                    return TaskDetail(task: task, activities: detail.activities, artifacts: detail.artifacts, approvals: detail.approvals)
                }
                let rows = history[task.id] ?? TaskHistoryRows()
                return TaskDetail(task: task, activities: rows.activities, artifacts: rows.artifacts, approvals: rows.approvals)
            }
            // Keep what was read unless a task changed while it was being read.
            if generation == finishedDetailGeneration {
                for detail in details where detail.task.isTerminal && cached[detail.task.id] == nil {
                    finishedDetailCache[detail.task.id] = detail
                }
            }
            if states == nil, finishedDetailCache.count > cached.count {
                // Tasks deleted with their account leave no entry behind.
                let present = Set(tasks.map(\.id))
                finishedDetailCache = finishedDetailCache.filter { present.contains($0.key) }
            }
            return details
        }
    }

    /// Forgets the cached details of finished task `id`, or of every task when nil.
    func dropFinishedDetails(_ id: TaskID?) {
        finishedDetailGeneration &+= 1
        if let id { finishedDetailCache[id] = nil } else { finishedDetailCache.removeAll() }
    }

    func loadDetail(_ id: TaskID, task: MCTask? = nil) async throws -> TaskDetail {
        let loaded: MCTask
        if let task { loaded = task } else { loaded = try await requireTask(id) }
        return TaskDetail(
            task: loaded,
            activities: try await database.activities(task: id),
            artifacts: try await database.artifacts(task: id),
            approvals: try await database.approvals(task: id)
        )
    }

    // MARK: User transitions

    /// Cancels a non-terminal task and releases its lease.
    @discardableResult
    public func cancelTask(_ id: TaskID) async throws(EngineError) -> MCTask {
        try await userTransition(id, .cancel, message: "Cancelled by you; the agent lease was released.") { $0.lease = nil }
    }

    /// Dismisses a non-terminal task.
    @discardableResult
    public func dismissTask(_ id: TaskID) async throws(EngineError) -> MCTask {
        try await userTransition(id, .dismiss, message: "Dismissed by you.") { $0.lease = nil }
    }

    /// `failed` / `blocked` / `stale` / `working` → `waiting_for_agent` (lease cleared).
    @discardableResult
    public func retryTask(_ id: TaskID) async throws(EngineError) -> MCTask {
        await renewCheckout(id, replacingOutdated: false)
        return try await userTransition(id, .retry, message: "Retry requested; task ready to start again.") {
            $0.lease = nil
            $0.lastError = nil
        }
    }

    /// `blocked` → `waiting_for_agent`.
    @discardableResult
    public func unblockTask(_ id: TaskID) async throws(EngineError) -> MCTask {
        await renewCheckout(id, replacingOutdated: true)
        return try await userTransition(id, .unblock, message: "Unblocked by you; task ready to start again.") { $0.lease = nil }
    }

    /// → `done` without any remote action: from `ready_for_review`, or set by hand from `waiting_for_agent`,
    /// `working`, `blocked`, `failed` or `stale` (D40). Items the task covers that still need you are acknowledged.
    @discardableResult
    public func markTaskDone(_ id: TaskID) async throws(EngineError) -> MCTask {
        let done = try await userTransition(id, .markDone, message: "Marked done by you (no remote action).") { $0.lease = nil }
        for attentionID in done.coveredAttentionIDs {
            guard let item = try? await database.attentionItem(id: attentionID), item.isActionable(now: now) else { continue }
            try? await acknowledgeAttention(attentionID)
        }
        return done
    }

    /// "In progress" set by hand (`waiting_for_agent`, `stale`, `failed`, `blocked` → `working`, no lease, never stale).
    @discardableResult
    public func startTaskManually(_ id: TaskID) async throws(EngineError) -> MCTask {
        try await userTransition(id, .startManually, message: "Marked in progress by you.") {
            $0.lease = nil
            $0.lastError = nil
        }
    }

    /// "Discard and retry" / "Send Back with Notes" (D108): rejects the submitted result (`ready_for_review` →
    /// `waiting_for_agent`). Nothing is written anywhere; artifacts are kept for the history. A note becomes the
    /// task's `ownerFeedback` (redacted, bounded), which `get_task` and the regenerated prompt hand to the agent; a
    /// send-back without a note clears an older one.
    @discardableResult
    public func rejectResult(_ id: TaskID, note: String? = nil) async throws(EngineError) -> MCTask {
        let rejected = try? await requireTask(id)
        if rejected?.state == .readyForReview { await renewCheckout(id, replacingOutdated: true) }
        var reviewHead: String?
        if let rejected { reviewHead = await reviewStartHead(rejected) }
        let at = now
        let preview = OwnerFeedback.make(note: note, createdAt: at, previousSummary: nil)
        let message = preview == nil
            ? "Result discarded by you; nothing was written. Task ready to start again."
            : "Sent back to the agent with your notes; nothing was written. Note: \(preview?.note ?? "")"
        return try await userTransition(id, .rejectResult, message: message) { [reviewHead] in
            if let reviewHead { $0.trigger.headSHA = reviewHead }
            $0.ownerFeedback = OwnerFeedback.make(note: note, createdAt: at, previousSummary: $0.resultSummary)
            $0.lease = nil
            $0.resultSummary = nil
            $0.proposedReply = nil
            $0.threadReplies = []
            $0.knownRisks = []
        }
    }

    /// Reopens a `done` / `cancelled` / `dismissed` task (user only). Refused while another active task exists
    /// for the same attention item (one active task per item).
    @discardableResult
    public func reopenTask(_ id: TaskID) async throws(EngineError) -> MCTask {
        try await uiCall {
            let task = try await requireTask(id)
            if let attentionID = task.origin.attentionItemID,
               let item = try await database.attentionItem(id: attentionID),
               let active = try await activeTask(forAttention: item), active.id != id
            {
                throw EngineError.invalidTransition("Task \(active.id.rawValue) is already active for this item.")
            }
            let reopened = try await transition(task, on: .reopen, by: .user, message: "Reopened by you; task ready to start.") {
                $0.lease = nil
                $0.lastError = nil
            }
            if let attentionID = task.origin.attentionItemID {
                try? await database.linkAttention(id: attentionID, taskID: id)
                emit(.attention)
            }
            return reopened
        }
    }

    /// Removes the isolated worktree of a finished task (the user's mapped checkout is never touched).
    public func cleanupWorktree(_ id: TaskID) async throws(EngineError) {
        try await uiCall {
            let task = try await requireTask(id)
            guard task.isTerminal else {
                throw EngineError.invalidTransition("Only finished tasks can be cleaned up.")
            }
            guard let checkout = task.checkout, let worktree = checkout.worktreePath, let mapped = checkout.mappedCheckoutPath else {
                return
            }
            try await env.workspace.removeWorktree(path: worktree, checkoutPath: mapped)
            await recordActivity(id, actor: .user, kind: .note, message: "Isolated worktree removed.")
            try await persistUpdate(task) { $0.checkout?.worktreePath = nil }
        }
    }

    private func userTransition(
        _ id: TaskID,
        _ trigger: TaskTrigger,
        message: String,
        mutate: (inout MCTask) -> Void = { _ in }
    ) async throws(EngineError) -> MCTask {
        try await uiCall {
            let task = try await requireTask(id)
            let updated = try await transition(task, on: trigger, by: .user, message: message, mutate: mutate)
            forgetPreviews(for: id)
            return updated
        }
    }
}
