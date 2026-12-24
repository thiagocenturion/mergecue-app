import Foundation
import MergeCueCore
import MergeCueIPC
import MergeCueStore
import Testing
@testable import MergeCueEngine

@Suite("Fix all feedback (D99)")
struct FixAllFeedbackTests {
    static let second = ThreadKey(changeRequest: Fixture.cr(), remoteID: "T2", kind: .diffThread)
    static let resolved = ThreadKey(changeRequest: Fixture.cr(), remoteID: "T3", kind: .diffThread)
    static let ownNote = ThreadKey(changeRequest: Fixture.cr(), remoteID: "T4", kind: .diffThread)

    /// CR 42 with three more threads: one more open reviewer thread (no inbox item), a resolved one and one with
    /// only the owner's own comment. Only the first two threads and the failing check are feedback to fix.
    static func harness(writesEnabled: Bool = true) async throws -> Harness {
        let h = try await Harness.make(.init(writesEnabled: writesEnabled))
        var snapshot = Fixture.snapshot()
        let me = Person(remoteID: Fixture.github.remoteUserID, username: "mona-dev")
        func thread(_ key: ThreadKey, by author: Person, resolved: Bool, minutes: Double) -> ReviewThread {
            ReviewThread(key: key, anchor: DiffAnchor(path: "Sources/Retry.swift", line: 30, side: .new, commitSHA: Fixture.base),
                         isResolved: resolved, isResolvable: true,
                         comments: [ReviewComment(id: "c-\(key.remoteID)", author: author, body: "Rename this.", createdAt: Fixture.start, kind: .comment)],
                         lastActivityAt: Fixture.start.addingTimeInterval(minutes * 60))
        }
        snapshot.threads += [
            thread(second, by: Fixture.reviewer, resolved: false, minutes: 5),
            thread(resolved, by: Fixture.reviewer, resolved: true, minutes: 6),
            thread(ownNote, by: me, resolved: false, minutes: 7),
        ]
        try await h.db.applySyncBatch(SyncBatch(account: Fixture.github, snapshots: [snapshot], events: [], attentionUpserts: [], syncedAt: Fixture.start))
        for extra in snapshot.threads.dropFirst() { h.world.setThread(extra) }
        return h
    }

    @Test("one task covers every unresolved reviewer thread and the failing check; asking again returns it")
    func createsOneTask() async throws {
        let h = try await Self.harness()
        let task = try await h.engine.createFixAllTask(Fixture.cr())

        #expect(task.coversAllFeedback)
        #expect(task.state == .waitingForAgent)
        #expect(task.type == .fixReview)
        #expect(task.coveredThreads == [Fixture.thread(), Self.second])
        #expect(task.origin.attentionItemID == h.threadItemID)
        #expect(task.coveredAttentionIDs == [h.threadItemID, FixAllFeedback.attachmentID(thread: Self.second), h.checkItemID])
        #expect(task.attachments.allSatisfy { !$0.quoted.isEmpty })
        #expect(try await h.db.attentionItem(id: h.checkItemID)?.linkedTaskID == task.id)

        let again = try await h.engine.createFixAllTask(Fixture.cr())
        #expect(again.id == task.id)

        let context = try await h.ok(GetTaskParams(taskID: task.id))
        #expect(context.instructions.contains { $0.contains("thread_replies") })
        #expect(context.instructions.contains { $0.contains("all open feedback") })
        #expect(context.attachedItems?.count == 2)
    }

    @Test("a clean or someone else's change request is refused")
    func refusesWithoutFeedback() async throws {
        let h = try await Harness.make()
        var snapshot = Fixture.snapshot()
        snapshot.threads = snapshot.threads.map { var thread = $0; thread.isResolved = true; return thread }
        snapshot.checks = []
        try await h.db.applySyncBatch(SyncBatch(account: Fixture.github, snapshots: [snapshot], events: [], attentionUpserts: [], syncedAt: Fixture.start))
        await #expect(throws: EngineError.self) { try await h.engine.createFixAllTask(Fixture.cr()) }
        await #expect(throws: EngineError.self) { try await h.engine.createFixAllTask(Fixture.cr(number: 99)) }
    }

    /// Claims the Fix all task and submits one reply per thread.
    static func submitted(_ h: Harness, replies: [ThreadReplyDTO]) async throws -> MCTask {
        let task = try await h.engine.createFixAllTask(Fixture.cr())
        let claim = try await h.ok(ClaimTaskParams(taskID: task.id, agentName: "claude-code", expectedVersion: task.version))
        _ = try await h.ok(SubmitResultParams(
            taskID: task.id, leaseID: claim.leaseID, expectedVersion: claim.version, summary: "Renamed and explained.",
            noChangesReason: "Explained in replies.", threadReplies: replies
        ))
        return try await h.task(task.id)
    }

    @Test("each thread's reply goes through its own preview and approval; the last one finishes the task")
    func postsPerThread() async throws {
        let h = try await Self.harness()
        let task = try await Self.submitted(h, replies: [
            ThreadReplyDTO(threadID: Fixture.thread().shortID, outcome: .addressed, reply: "Capped the backoff."),
            ThreadReplyDTO(threadID: Self.second.shortID, outcome: .declined, reply: "Kept the name: it matches the API.", reason: "Public API"),
        ])
        #expect(task.state == .readyForReview)
        #expect(task.threadReplies.map(\.outcome) == [.addressed, .declined])
        #expect(task.threadReplies.last?.reason == "Public API")

        let second = try await h.engine.previewAction(task.id, .postReply, thread: Self.second)
        #expect(second.body == "Kept the name: it matches the API.")
        #expect(second.thread == Self.second)
        let first = try await h.engine.previewAction(task.id, .postReply, thread: nil)
        #expect(first.body == "Capped the backoff.")
        #expect(first.fingerprint != second.fingerprint)

        let outcome = try await h.engine.perform(previewID: second.id, approval: PreviewApproval(fingerprint: second.fingerprint))
        guard case .performed(let state, _) = outcome else { Issue.record("expected performed, got \(outcome)"); return }
        #expect(state == .readyForReview)
        #expect(h.world.writes.map(\.target) == [Self.second.id])

        // The first preview was built before the task changed: it is refused, a fresh one is not.
        await #expect(throws: EngineError.previewExpired) {
            try await h.engine.perform(previewID: first.id, approval: PreviewApproval(fingerprint: first.fingerprint))
        }
        let fresh = try await h.engine.previewAction(task.id, .postReply, thread: Fixture.thread())
        let done = try await h.engine.perform(previewID: fresh.id, approval: PreviewApproval(fingerprint: fresh.fingerprint))
        guard case .performed(let final, _) = done else { Issue.record("expected performed, got \(done)"); return }
        #expect(final == .done)
        #expect(h.world.writes.count == 2)
    }

    @Test("a declined reply no longer holds the task open")
    func declineSettlesAThread() async throws {
        let h = try await Self.harness()
        let task = try await Self.submitted(h, replies: [
            ThreadReplyDTO(threadID: Fixture.thread().shortID, outcome: .addressed, reply: "Done."),
            ThreadReplyDTO(threadID: Self.second.shortID, outcome: .addressed, reply: "Renamed."),
        ])
        let declined = try await h.engine.previewAction(task.id, .postReply, thread: Fixture.thread())
        try await h.engine.declinePreview(previewID: declined.id, approval: PreviewApproval(fingerprint: declined.fingerprint))
        let posted = try await h.engine.previewAction(task.id, .postReply, thread: Self.second)
        let outcome = try await h.engine.perform(previewID: posted.id, approval: PreviewApproval(fingerprint: posted.fingerprint))
        guard case .performed(let state, _) = outcome else { Issue.record("expected performed, got \(outcome)"); return }
        #expect(state == .done)
        #expect(h.world.writes.map(\.target) == [Self.second.id])
    }

    @Test("a head that moved blocks the reply; nothing is posted")
    func staleHeadBlocks() async throws {
        let h = try await Self.harness()
        let task = try await Self.submitted(h, replies: [ThreadReplyDTO(threadID: Self.second.shortID, outcome: .addressed, reply: "Renamed.")])
        let preview = try await h.engine.previewAction(task.id, .postReply, thread: Self.second)
        h.world.setHead(Fixture.cr(), sha: "forcepushed999", at: Fixture.start)
        let outcome = try await h.engine.perform(previewID: preview.id, approval: PreviewApproval(fingerprint: preview.fingerprint))
        guard case .blocked = outcome else { Issue.record("expected blocked, got \(outcome)"); return }
        #expect(h.world.writes.isEmpty)
    }

    @Test("thread_replies must name the task's own threads, once each; replies are redacted")
    func validatesThreads() async throws {
        let h = try await Self.harness()
        let task = try await h.engine.createFixAllTask(Fixture.cr())
        let claim = try await h.ok(ClaimTaskParams(taskID: task.id, agentName: "claude-code", expectedVersion: task.version))
        let foreign = await h.errorCode(SubmitResultParams(
            taskID: task.id, leaseID: claim.leaseID, expectedVersion: claim.version, summary: "x", noChangesReason: "y",
            threadReplies: [ThreadReplyDTO(threadID: Self.resolved.shortID, outcome: .addressed, reply: "Hi")]
        ))
        #expect(foreign == .crossScopeReference)
        let twice = await h.errorCode(SubmitResultParams(
            taskID: task.id, leaseID: claim.leaseID, expectedVersion: claim.version, summary: "x", noChangesReason: "y",
            threadReplies: [ThreadReplyDTO(threadID: Self.second.shortID, outcome: .addressed, reply: "a"),
                            ThreadReplyDTO(threadID: Self.second.shortID, outcome: .declined, reply: "b")]
        ))
        #expect(twice == .validationFailed)
        _ = try await h.ok(SubmitResultParams(
            taskID: task.id, leaseID: claim.leaseID, expectedVersion: claim.version, summary: "x", noChangesReason: "y",
            threadReplies: [ThreadReplyDTO(threadID: Self.second.shortID, outcome: .addressed, reply: "token \(Fixture.token)")]
        ))
        let stored = try await h.task(task.id)
        #expect(stored.threadReplies.first?.reply?.contains(Fixture.token) == false)
    }

    @Test("tasks stored before D99 decode as plain tasks")
    func decodesLegacyTasks() async throws {
        let h = try await Self.harness()
        let task = try await h.engine.createFixAllTask(Fixture.cr())
        var json = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(task)) as? [String: Any])
        json["coversAllFeedback"] = nil
        json["threadReplies"] = nil
        let legacy = try JSONDecoder().decode(MCTask.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(!legacy.coversAllFeedback)
        #expect(legacy.threadReplies.isEmpty)
    }
}
