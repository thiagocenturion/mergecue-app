import Foundation
import MergeCueCore
import MergeCueIPC
import MergeCueStore
import Testing
@testable import MergeCueEngine

/// Choosing the feedback for one task and answering it without MCP (D128), and what the site promises around it (D129).
@Suite("Chosen feedback, without MCP, and safe retries")
struct ChosenFeedbackTests {
    static let first = FixAllFeedback.attachmentID(thread: Fixture.thread())
    static let second = FixAllFeedback.attachmentID(thread: FixAllFeedbackTests.second)
    static let check = FixAllFeedback.attachmentID(check: Fixture.check(Fixture.cr()))

    private func approve(_ h: Harness, _ preview: ReviewPreview) async throws -> ActionOutcome {
        try await h.engine.perform(previewID: preview.id, approval: PreviewApproval(fingerprint: preview.fingerprint))
    }

    @Test("only the chosen comments go into the task; the rest can be another one")
    func chosenOnly() async throws {
        let h = try await FixAllFeedbackTests.harness()
        let task = try await h.engine.createFixAllTask(Fixture.cr(), only: [Self.second])
        #expect(task.coveredThreads == [FixAllFeedbackTests.second])
        #expect(!task.coversAllFeedback)
        let rest = try await h.engine.createFixAllTask(Fixture.cr(), only: [Self.first, Self.second, Self.check])
        #expect(rest.id != task.id)
        #expect(rest.coveredThreads == [Fixture.thread()])
        #expect(rest.attachments.map(\.attentionItemID) == [h.checkItemID])
        await #expect(throws: EngineError.self) { try await h.engine.createFixAllTask(Fixture.cr(), only: ["nothing"]) }
    }

    @Test("choosing everything is Fix all")
    func everythingChosen() async throws {
        let h = try await FixAllFeedbackTests.harness()
        let task = try await h.engine.createFixAllTask(Fixture.cr(), only: [Self.first, Self.second, Self.check])
        #expect(task.coversAllFeedback)
        #expect(try await h.engine.createFixAllTask(Fixture.cr()).id == task.id)
    }

    @Test("without MCP: one pasted answer posts a reply on every comment")
    func pastedRepliesPerThread() async throws {
        let h = try await FixAllFeedbackTests.harness()
        try await h.engine.setAgentIntegration(.promptsOnly)
        let task = try await h.engine.createFixAllTask(Fixture.cr())
        #expect(task.numberedThreads.map(\.number) == [1, 2])
        let answer = PastedAgentAnswer.split("Reply 1: Capped it. Token \(Fixture.token)\nReply 2 (declined): Kept the name.")
        let replies = task.numberedThreads.compactMap { entry in
            answer.replies.first { $0.number == entry.number }.map { ThreadReplyProposal(thread: entry.thread, outcome: $0.outcome, reply: $0.text) }
        }
        let ready = try await h.engine.submitOwnerResult(task.id, reply: nil, threadReplies: replies)
        #expect(ready.state == .readyForReview)
        #expect(ready.threadReplies.map(\.outcome) == [.addressed, .declined])
        #expect(ready.threadReplies.allSatisfy { $0.reply?.contains(Fixture.token) == false }, "secrets are redacted when stored")
        for thread in ready.coveredThreads {
            let outcome = try await approve(h, try await h.engine.previewAction(task.id, .postReply, thread: thread))
            guard case .performed = outcome else { Issue.record("expected performed, got \(outcome)"); return }
        }
        #expect(h.world.writes.map(\.target) == ready.coveredThreads.map(\.id))
        #expect(try await h.task(task.id).state == .done)
    }

    @Test("a pasted reply for a thread outside the task is refused")
    func foreignThreadRefused() async throws {
        let h = try await FixAllFeedbackTests.harness()
        let task = try await h.engine.createFixAllTask(Fixture.cr(), only: [Self.first])
        await #expect(throws: EngineError.self) {
            try await h.engine.submitOwnerResult(task.id, reply: nil, threadReplies: [ThreadReplyProposal(thread: FixAllFeedbackTests.second, outcome: .addressed, reply: "x")])
        }
        #expect(try await h.task(task.id).state == .waitingForAgent)
    }

    @Test("uncommitted work or a detached HEAD doesn't stop the agent", arguments: [CheckoutSafety.dirty, .detached])
    func dirtyCheckoutStillGetsAWorktree(_ safety: CheckoutSafety) async throws {
        let h = try await Harness.make(.init(checkoutSafety: safety))
        let task = try await h.engine.createTask(fromAttention: h.threadItemID)
        #expect(task.checkout?.policy == .isolatedWorktree)
        #expect(h.workspace.appliedPatches.isEmpty)
    }

    @Test("mapping the repository later prepares the tasks that were waiting for it")
    func mappingPreparesWaitingTasks() async throws {
        let h = try await Harness.make(.init(mapCheckout: false))
        let task = try await h.engine.createTask(fromAttention: h.threadItemID)
        #expect(task.checkout?.policy == .blocked)
        try await h.engine.addMapping(repo: Fixture.repo(Fixture.github), repoFullPath: "acme/payments-api", checkoutPath: Fixture.checkoutPath)
        #expect(try await h.task(task.id).checkout?.policy == .isolatedWorktree)
    }

    @Test("new commits: the patch can't be approved, and sending it back rebuilds the worktree")
    func movedHeadRebuildsTheWorktree() async throws {
        let h = try await Harness.make()
        let task = try await h.submittedTask()
        let moved = "feedface00000000000000000000000000000000"
        h.world.setHead(Fixture.cr(), sha: moved, at: Fixture.start)
        let preview = try await h.engine.previewAction(task.id, .applyPatch)
        #expect(!preview.canApprove)
        #expect(preview.blockedReason?.contains("Send the result back") == true)

        var snapshot = Fixture.snapshot()
        snapshot.summary.headSHA = moved
        try await h.db.applySyncBatch(SyncBatch(account: Fixture.github, snapshots: [snapshot], events: [], attentionUpserts: [], syncedAt: Fixture.start))
        h.workspace.state.update { $0.baseSHA = moved }
        let back = try await h.engine.rejectResult(task.id, note: "Rebase, please.")
        #expect(back.state == .waitingForAgent)
        #expect(back.checkout?.baseSHA == moved)
        #expect(h.workspace.state.get().removedWorktrees == [try #require(task.checkout?.worktreePath)])
        #expect(h.workspace.state.get().prepared.count == 2)
    }

    @Test("new commits: edits past the size a report is cut at keep the worktree (S3-L2)")
    func longDiffKeepsTheWorktree() async throws {
        let h = try await Harness.make()
        let start = "diff --git a/Sources/Retry.swift b/Sources/Retry.swift\n--- a/Sources/Retry.swift\n+++ b/Sources/Retry.swift\n"
        let long = start + String(repeating: "+let delay = 1\n", count: MergeCueEngine.maxDiffArtifactBytes / 14)
        let task = try await h.submittedTask(diff: long)
        h.workspace.setChanges(["Sources/Retry.swift"], diff: long + "+let unreported = true\n")
        let moved = "feedface00000000000000000000000000000000"
        h.world.setHead(Fixture.cr(), sha: moved, at: Fixture.start)
        var snapshot = Fixture.snapshot()
        snapshot.summary.headSHA = moved
        try await h.db.applySyncBatch(SyncBatch(account: Fixture.github, snapshots: [snapshot], events: [], attentionUpserts: [], syncedAt: Fixture.start))
        h.workspace.state.update { $0.baseSHA = moved }
        let back = try await h.engine.rejectResult(task.id, note: "Rebase, please.")
        #expect(back.state == .waitingForAgent)
        #expect(h.workspace.state.get().removedWorktrees.isEmpty)
        #expect(back.checkout?.worktreePath == task.checkout?.worktreePath)
    }

    @Test("an unmoved head keeps the agent's worktree on a send-back")
    func sendBackKeepsTheWorktree() async throws {
        let h = try await Harness.make()
        let task = try await h.submittedTask()
        try await h.engine.rejectResult(task.id, note: "Smaller, please.")
        #expect(h.workspace.state.get().removedWorktrees.isEmpty)
        #expect(h.workspace.state.get().prepared.count == 1)
    }

    @Test("a Notify me rule notifies once per pull request, and stays silent while alerts are paused")
    func notifyRuleNotifies() async throws {
        let h = try await Harness.make()
        try await h.engine.saveRule(Rule(id: "", name: "Tell me", isActive: true, origin: .user, eventTypes: [.reviewComment],
                                         action: .notify, maxFiresPerHour: 10, createdAt: Fixture.start))
        await h.engine.handleNewEvents([Fixture.event(), Fixture.event(version: "2")])
        let alert = try #require(h.notifier.delivered.first)
        #expect(h.notifier.delivered.count == 1)
        #expect(alert.body.hasSuffix("Rule: Tell me"))
        #expect(alert.attentionItemIDs == [h.threadItemID])
        #expect(alert.changeRequest == Fixture.cr())
        await h.engine.handleNewEvents([Fixture.event()])
        #expect(h.notifier.delivered.count == 1, "the same event never fires twice")
        try await h.engine.setNotificationsPaused(until: Fixture.start.addingTimeInterval(3600))
        await h.engine.handleNewEvents([Fixture.event(version: "3")])
        #expect(h.notifier.delivered.count == 1)
    }
}
