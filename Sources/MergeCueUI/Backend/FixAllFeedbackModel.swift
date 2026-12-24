import Foundation
import MergeCueCore

/// Copy for "Fix all feedback" (D99).
public nonisolated enum FixAllFeedbackText {
    public static let title = "Fix all feedback"

    /// "Task mc_ab12cd covers 3 review threads and 1 failing check. Ready to start, awaiting an agent."
    public static func created(_ task: MCTask) -> String {
        let threads = task.coveredThreads.count
        let checks = ([task.origin.check] + task.attachments.map(\.check)).compactMap(\.self).count
        return "Task \(task.id) covers \(counts(threads: threads, checks: checks)). Ready to start, awaiting an agent."
    }

    /// "3 review threads and 1 failing check", "2 review threads", "1 failing check".
    public static func counts(threads: Int, checks: Int) -> String {
        var parts: [String] = []
        if threads > 0 { parts.append("\(threads) review thread\(threads == 1 ? "" : "s")") }
        if checks > 0 { parts.append("\(checks) failing check\(checks == 1 ? "" : "s")") }
        return parts.isEmpty ? "nothing" : parts.joined(separator: " and ")
    }
}

/// What the Fix all action would cover on a change request, or the task already doing it.
public nonisolated struct FixAllSummary: Sendable, Hashable {
    public var threads: Int
    public var checks: Int
    /// The active Fix all task, if one exists (the action opens it instead of creating another).
    public var activeTask: TaskID?

    public var total: Int { threads + checks }

    /// "Fix all feedback (4)" or "View Fix all task".
    public var buttonTitle: String {
        activeTask == nil ? "\(FixAllFeedbackText.title) (\(total))" : "View Fix all task"
    }

    /// The button's words where room is short: "Fix all (4)" or "View Fix all task".
    public var shortTitle: String {
        activeTask == nil ? "Fix all (\(total))" : "View Fix all task"
    }

    /// Tooltip and VoiceOver hint.
    public var help: String {
        if activeTask != nil { return "A task already covers all the open feedback. Open it." }
        return "Choose what goes into one task: \(FixAllFeedbackText.counts(threads: threads, checks: checks)). "
            + "Your coding agent works on it and you approve every reply before it is posted."
    }

    /// Pure derivation: your own open change request with open feedback (or an active Fix all task); nil otherwise.
    public static func make(snapshot: ChangeRequestSnapshot?, tasks: [TaskRecord], isOwn: Bool) -> FixAllSummary? {
        guard let snapshot, isOwn, snapshot.summary.state == .open else { return nil }
        if let active = tasks.first(where: { !$0.task.isTerminal && $0.task.coversAllFeedback }) {
            return FixAllSummary(threads: active.task.coveredThreads.count, checks: 0, activeTask: active.id)
        }
        let targets = FixAllFeedback.targets(snapshot, viewerRemoteID: snapshot.key.account.remoteUserID)
        guard !targets.threads.isEmpty || !targets.checks.isEmpty else { return nil }
        return FixAllSummary(threads: targets.threads.count, checks: targets.checks.count, activeTask: nil)
    }
}

// MARK: - Choosing the feedback

/// Every open review comment and failing check of your pull request, each with a checkbox (D128): the checked ones
/// become one task. Starts with everything "Fix all" covers; comments on outdated code are listed unchecked.
public nonisolated struct FeedbackSelection: Sendable, Hashable, Identifiable {
    public struct Row: Sendable, Hashable, Identifiable {
        /// `FixAllFeedback.attachmentID`.
        public var id: String
        public var isCheck: Bool
        /// "RefundController.swift:88", "Conversation", or the check's name.
        public var title: String
        public var reviewer: String?
        /// The first line of the comment, or the check's summary.
        public var quote: String?
        public var isOutdated = false
        /// The active task already working on it; it can't be chosen again.
        public var task: TaskID?
    }

    public var changeRequest: ChangeRequestKey
    public var title: String
    public var rows: [Row]
    public var selected: Set<String>

    public var id: String { changeRequest.id }
    public var available: [Row] { rows.filter { $0.task == nil } }

    /// "4 open comments from 2 reviewers · 1 failing check".
    public var overview: String {
        let comments = rows.filter { !$0.isCheck }
        let checks = rows.count - comments.count
        let reviewers = Set(comments.compactMap(\.reviewer)).count
        let from = reviewers > 0 ? " from \(reviewers) reviewer\(reviewers == 1 ? "" : "s")" : ""
        return [comments.isEmpty ? nil : "\(comments.count) open comment\(comments.count == 1 ? "" : "s")\(from)",
                checks == 0 ? nil : "\(checks) failing check\(checks == 1 ? "" : "s")"].compactMap(\.self).joined(separator: " · ")
    }

    /// "Fix 3 Comments", "Fix 2 Comments and 1 Check", "Fix 1 Check".
    public var actionTitle: String {
        let chosen = rows.filter { selected.contains($0.id) }
        let checks = chosen.filter(\.isCheck).count
        let comments = chosen.count - checks
        let parts = [comments > 0 ? "\(comments) Comment\(comments == 1 ? "" : "s")" : nil, checks > 0 ? "\(checks) Check\(checks == 1 ? "" : "s")" : nil]
        let what = parts.compactMap(\.self).joined(separator: " and ")
        return what.isEmpty ? "Fix" : "Fix \(what)"
    }

    public static func make(_ snapshot: ChangeRequestSnapshot, tasks: [TaskRecord]) -> FeedbackSelection {
        let viewer = snapshot.key.account.remoteUserID
        let targets = FixAllFeedback.targets(snapshot, viewerRemoteID: viewer, includesOutdated: true)
        let active = tasks.filter { !$0.task.isTerminal && $0.task.type != .review }
        let threads = targets.threads.map { thread in
            Row(id: FixAllFeedback.attachmentID(thread: thread.key), isCheck: false, title: Presentation.threadLocation(thread),
                reviewer: thread.comments.first { $0.author.remoteID != viewer }.map { Presentation.shortName($0.author) },
                quote: thread.rootComment.map { Presentation.firstLine($0.body, limit: 160) }, isOutdated: thread.isOutdated,
                task: active.first { $0.task.covers(thread: thread.key) }?.id)
        }
        let checks = targets.checks.map { check in
            Row(id: FixAllFeedback.attachmentID(check: check.key), isCheck: true, title: UIFormat.untrustedDisplay(check.name),
                quote: check.summary.map { Presentation.firstLine($0, limit: 160) },
                task: active.first { $0.task.covers(check: check.key) }?.id)
        }
        let rows = threads + checks
        return FeedbackSelection(changeRequest: snapshot.key, title: "Fix feedback on \(snapshot.summary.ref.shortLabel)", rows: rows,
                                 selected: Set(rows.filter { $0.task == nil && !$0.isOutdated }.map(\.id)))
    }
}

extension Presentation {
    /// "RefundController.swift:88", or "Conversation" for a comment outside the diff.
    nonisolated static func threadLocation(_ thread: ReviewThread?) -> String {
        thread?.anchor.map { "\(($0.path as NSString).lastPathComponent)\($0.line.map { ":\($0)" } ?? "")" } ?? "Conversation"
    }
}

// MARK: - Reply batch

/// The one-sheet approval of a Fix all result (D99): every proposed reply with a checkbox. Each checked reply is still
/// posted through its own preview, approval and the account's write policy; the head and thread are re-checked right
/// before each write.
public nonisolated struct ReplyBatch: Sendable, Hashable, Identifiable {
    public enum Phase: Sendable, Hashable { case reviewing, posting, finished }

    public var taskID: TaskID
    public var title: String
    public var entries: [ReplyBatchEntry]
    public var phase: Phase = .reviewing
    /// Why posting stopped early (stale head, writes off), if it did.
    public var stopReason: String?

    public var id: String { taskID.rawValue }

    public var includedCount: Int { entries.filter { $0.isIncluded && $0.canPost }.count }

    /// The batch of a task's result: one entry per covered thread, in the task's thread order. Replies the agent
    /// marked `needs_human` start unchecked.
    public static func make(_ record: TaskRecord, snapshot: ChangeRequestSnapshot?) -> ReplyBatch {
        let task = record.task
        let posted = record.settledTargets("performed_target")
        let entries = task.coveredThreads.map { key -> ReplyBatchEntry in
            let proposal = task.threadReplies.first { $0.thread == key }
            let reply = task.proposedReply(for: key)
            let thread = snapshot?.thread(key)
            let location = Presentation.threadLocation(thread)
            let reviewer = thread?.comments.first { $0.author.remoteID != key.changeRequest.account.remoteUserID }?.author
            var entry = ReplyBatchEntry(
                thread: key, outcome: proposal?.outcome ?? (reply == nil ? .needsHuman : .addressed), reply: reply,
                reason: proposal?.reason, location: location, reviewer: reviewer.map(Presentation.shortName),
                quote: thread?.rootComment.map { Presentation.firstLine($0.body, limit: 140) },
                isIncluded: reply != nil && proposal?.outcome != .needsHuman
            )
            // Posted when this sheet was open before: shown, never posted again.
            if posted.contains("\(RemoteActionKind.postReply.rawValue):\(key.id)") {
                entry.status = .posted("Posted")
                entry.isIncluded = false
            }
            return entry
        }
        return ReplyBatch(taskID: task.id, title: "Approve replies on \(task.origin.changeRequestRef.shortLabel)", entries: entries)
    }
}

public nonisolated struct ReplyBatchEntry: Sendable, Hashable, Identifiable {
    public enum Status: Sendable, Hashable {
        case pending, posted(String), declined, skipped(String), failed(String)
    }

    public var thread: ThreadKey
    public var outcome: ThreadReplyOutcome
    /// The agent's reply (what its preview will show and post), nil when it proposed none.
    public var reply: String?
    public var reason: String?
    /// "RefundController.swift:88", "Conversation".
    public var location: String
    public var reviewer: String?
    /// The reviewer's first line, for context.
    public var quote: String?
    public var isIncluded: Bool
    /// From the gate's preview: why this reply cannot be posted (writes off, thread gone), nil when it can.
    public var blockedReason: String?
    public var warnings: [String] = []
    /// The head the reply was reviewed against; posting stops when it moved since.
    public var headSHA: String?
    public var status: Status = .pending

    public var id: String { thread.id }
    public var canPost: Bool {
        if case .posted = status { return false }
        return reply != nil && blockedReason == nil
    }
}

extension AppModel {
    /// Whether "Fix all feedback" may run (Pro, D96). The licensing wiring sets `fixAllFeedbackGate`; without it
    /// every user may.
    public var canUseFixAllFeedback: Bool { fixAllFeedbackGate?() ?? true }

    /// What Fix all would cover on `key`, nil when it is not offered (someone else's, closed, nothing open, AI off).
    public func fixAllFeedbackSummary(_ key: ChangeRequestKey) -> FixAllSummary? {
        guard showsAIActions else { return nil }
        return FixAllSummary.make(snapshot: snapshot(key), tasks: tasks(for: key), isOwn: isOwnChangeRequest(key))
    }

    /// The Fix all button on cards, the detail header and the Inbox group: shown for two or more pieces of open
    /// feedback (one is the item's own "Fix now"), or while a Fix all task is active.
    public func fixAllFeedbackOffer(_ key: ChangeRequestKey) -> FixAllSummary? {
        guard let summary = fixAllFeedbackSummary(key), summary.total > 1 || summary.activeTask != nil else { return nil }
        return summary
    }

    /// Runs "Fix all feedback": opens the active Fix all task, or lets you choose what goes into a new one, with
    /// everything checked (D128). A single piece of feedback has nothing to choose and starts right away.
    public func fixAllFeedback(_ key: ChangeRequestKey) async {
        guard let summary = fixAllFeedbackSummary(key) else { return }
        if let task = summary.activeTask {
            showTask(task)
            return
        }
        guard canUseFixAllFeedback else {
            showBanner(.attention, "Fix all feedback is part of MergeCue Pro. You can still hand each comment to your agent one by one.")
            return
        }
        if let snapshot = snapshot(key) {
            let selection = FeedbackSelection.make(snapshot, tasks: tasks(for: key))
            if selection.rows.count > 1 {
                feedbackSelection = selection
                openMainWindow()
                return
            }
        }
        await startFixAll(key, only: nil)
    }

    /// Hands the checked feedback over as one task and opens its handoff screen.
    public func startSelectedFeedback() async {
        guard let selection = feedbackSelection, !selection.selected.isEmpty else { return }
        feedbackSelection = nil
        await startFixAll(selection.changeRequest, only: selection.selected)
    }

    private func startFixAll(_ key: ChangeRequestKey, only selection: Set<String>?) async {
        guard let result = await send(.fixAllFeedback(key, only: selection)), let taskID = result.createdTaskID else { return }
        if handoffOffer?.taskID == taskID { handoffOffer = nil }
        showTask(taskID)
    }

    // MARK: Reply batch

    /// Opens the one-sheet approval of a task's replies, with each reply's gate status read from its preview.
    public func openReplyBatch(_ taskID: TaskID) async {
        guard await saveReplies(of: taskID), let record = task(taskID) else { return }
        var batch = ReplyBatch.make(record, snapshot: snapshot(record.task.origin.changeRequest))
        for index in batch.entries.indices where batch.entries[index].reply != nil && batch.entries[index].status == .pending {
            do {
                let result = try await backend.perform(.requestThreadActionPreview(taskID, .postReply, thread: batch.entries[index].thread))
                if let preview = result.preview {
                    batch.entries[index].reply = preview.body
                    batch.entries[index].blockedReason = preview.canApprove ? nil : (preview.blockedReason ?? "This reply can't be posted.")
                    batch.entries[index].warnings = preview.warnings
                    batch.entries[index].headSHA = preview.headSHA
                }
            } catch {
                batch.entries[index].blockedReason = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            }
            if batch.entries[index].blockedReason != nil { batch.entries[index].isIncluded = false }
        }
        replyBatch = batch
    }

    /// Posts the checked replies one by one, each through a fresh preview and approval (the engine re-reads the head
    /// and the thread right before writing), and declines the unchecked ones so the task can finish. A
    /// changed thread skips that reply; a moved head or a write error stops, and nothing after it is written.
    public func postReplyBatch() async {
        guard let reviewed = replyBatch, reviewed.phase == .reviewing, await saveReplies(of: reviewed.taskID) else { return }
        guard var batch = replyBatch, batch.phase == .reviewing else { return }
        batch.phase = .posting
        replyBatch = batch
        // Declines first: they don't change the task's state, and the last posted reply can then finish it.
        for index in batch.entries.indices where batch.entries[index].reply != nil && batch.entries[index].status == .pending && !(batch.entries[index].isIncluded && batch.entries[index].canPost) {
            if let preview = try? await backend.perform(.requestThreadActionPreview(batch.taskID, .postReply, thread: batch.entries[index].thread)).preview,
               (try? await backend.perform(.declinePreview(preview))) != nil {
                batch.entries[index].status = .declined
            } else {
                batch.entries[index].status = .skipped("Not posted")
            }
            replyBatch = batch
        }
        for index in batch.entries.indices where batch.entries[index].isIncluded && batch.entries[index].canPost {
            let entry = batch.entries[index]
            do {
                guard let preview = try await backend.perform(.requestThreadActionPreview(batch.taskID, .postReply, thread: entry.thread)).preview else {
                    throw AppBackendError.failed("No preview was returned.")
                }
                guard preview.canApprove else {
                    // This thread only (resolved, gone): the other replies can still be posted.
                    batch.entries[index].status = .failed(preview.blockedReason ?? "This reply can't be posted.")
                    replyBatch = batch
                    continue
                }
                guard preview.body == entry.reply else {
                    throw AppBackendError.invalidInput("The reply changed since you reviewed it. Open the batch again to review it.")
                }
                if let reviewed = entry.headSHA, let current = preview.headSHA, !CommitID.same(reviewed, current) {
                    throw AppBackendError.invalidInput("New commits were pushed since you opened these replies. Open them again to check they still fit.")
                }
                let result = try await backend.perform(.approvePreview(preview))
                if result.tone == .critical {
                    batch.entries[index].status = .failed(result.message ?? "Not posted.")
                    // One changed thread doesn't hold back the rest. A moved head does: the next preview shows it.
                    if result.stoppedBeforeWriting {
                        replyBatch = batch
                        continue
                    }
                    batch.stopReason = result.message
                    replyBatch = batch
                    break
                }
                batch.entries[index].status = .posted(result.message ?? "Posted")
            } catch {
                let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                batch.entries[index].status = .failed(message)
                batch.stopReason = message
                replyBatch = batch
                break
            }
            replyBatch = batch
        }
        batch.phase = .finished
        replyBatch = batch
        await reload()
        let posted = batch.entries.filter { if case .posted = $0.status { true } else { false } }.count
        let failed = batch.entries.filter { if case .failed = $0.status { true } else { false } }.count
        if batch.stopReason == nil {
            let text = posted == 1 ? "1 reply posted." : "\(posted) replies posted."
            showBanner(failed == 0 ? .success : .attention, failed == 0 ? text : text + " \(failed) not posted: open the replies again to see why.")
        }
    }
}
