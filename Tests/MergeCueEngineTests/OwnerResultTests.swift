import Foundation
import MergeCueCore
@testable import MergeCueEngine
import MergeCueIPC
import MergeCueStore
import Testing

/// The owner pastes the agent's answer (D102): a task handed over Without MCP reaches `ready_for_review` from the
/// owner, and the review gate (previews, approval, writes policy, browser fallback) works unchanged.
@Suite("Owner-submitted results")
struct OwnerResultTests {
    @Test(arguments: [false, true])
    func aPastedReplyReachesTheReviewGate(writesEnabled: Bool) async throws {
        let h = try await Harness.make(.init(writesEnabled: writesEnabled))
        defer { Task { await h.engine.stop() } }
        let task = try await h.engine.createTask(fromAttention: h.threadItemID)
        let updated = try await h.engine.submitOwnerResult(task.id, reply: "  Thanks\u{200B}, fixed. Token \(Fixture.token)  ")
        #expect(updated.state == .readyForReview)
        let reply = try #require(updated.proposedReply)
        #expect(reply.hasPrefix("Thanks") && !reply.contains(Fixture.token), "secrets are redacted when stored")
        let artifacts = try await h.db.artifacts(task: task.id)
        #expect(artifacts.contains { $0.kind == .proposedReply && $0.reportedBy == .user && $0.title.contains("pasted by you") })
        #expect(try await h.activities(task.id).contains { $0.actor == .user && $0.kind == .resultSubmitted })

        let preview = try await h.engine.previewAction(task.id, .postReply)
        #expect(!preview.body.contains("\u{200B}"), "invisible characters are removed before the owner sees it (S11)")
        #expect(preview.canApprove == writesEnabled)
        if !writesEnabled {
            #expect(preview.blockedReason?.contains("Remote writes are turned off") == true)
            await #expect(throws: EngineError.self) {
                try await h.engine.perform(previewID: preview.id, approval: PreviewApproval(fingerprint: preview.fingerprint))
            }
            #expect(h.world.writes.isEmpty)
            return
        }
        let outcome = try await h.engine.perform(previewID: preview.id, approval: PreviewApproval(fingerprint: preview.fingerprint))
        guard case .performed(let state, _) = outcome else { Issue.record("expected a post, got \(outcome)"); return }
        #expect(state == .done)
        #expect(h.world.writes.map(\.kind) == ["reply"])
        #expect(h.world.writes.first?.body == preview.body)
    }

    @Test func aTokenWithoutTheScopeBlocksTheReply() async throws {
        let h = try await Harness.make(.init(writesEnabled: true))
        defer { Task { await h.engine.stop() } }
        h.world.state.update { $0.capabilityOverrides[.github] = [.createReply: .requiresWriteAccess(scope: "repo")] }
        let task = try await h.engine.createTask(fromAttention: h.threadItemID)
        try await h.engine.submitOwnerResult(task.id, reply: "Done.")
        let preview = try await h.engine.previewAction(task.id, .postReply)
        #expect(!preview.canApprove && preview.blockedReason?.contains("repo") == true)
    }

    @Test func onlyWhileWaitingOrWorkingAndNeverEmpty() async throws {
        let h = try await Harness.make()
        defer { Task { await h.engine.stop() } }
        let task = try await h.engine.createTask(fromAttention: h.threadItemID)
        await #expect(throws: EngineError.self) { try await h.engine.submitOwnerResult(task.id, reply: "   ", patch: nil) }
        try await h.engine.startTaskManually(task.id)
        try await h.engine.submitOwnerResult(task.id, reply: "From my own session.")
        #expect(try await h.task(task.id).state == .readyForReview)
        await #expect(throws: EngineError.self) { try await h.engine.submitOwnerResult(task.id, reply: "Again.") }
        // Reviews take findings, not replies.
        let review = try await h.engine.createReviewTask(for: Fixture.cr())
        await #expect(throws: EngineError.self) { try await h.engine.submitOwnerResult(review.id, reply: "Looks good.") }
        // An agent can't use the owner's transition: submitting needs its lease.
        let question = try await h.engine.createTask(fromAttention: h.checkItemID)
        let outcome = await h.call(SubmitResultParams(taskID: question.id, leaseID: "none", expectedVersion: question.version, summary: "x"))
        if case .success = outcome { Issue.record("an agent without a lease must not submit") }
    }

    @Test func aPastedPatchIsPreviewedAgainstTheMappedCheckoutAndApplied() async throws {
        let h = try await Harness.make()
        defer { Task { await h.engine.stop() } }
        let task = try await h.engine.createTask(fromAttention: h.threadItemID)
        let patch = "diff --git a/Sources/Retry.swift b/Sources/Retry.swift\n--- a/Sources/Retry.swift\n+++ b/Sources/Retry.swift\n@@ -1 +1 @@\n-let a = 1\n+let a = 2\n"
        await #expect(throws: EngineError.self) { try await h.engine.submitOwnerResult(task.id, reply: nil, patch: "not a diff") }
        try await h.engine.submitOwnerResult(task.id, reply: nil, patch: patch)
        let preview = try await h.engine.previewAction(task.id, .applyPatch)
        #expect(preview.canApprove, "\(preview.blockedReason ?? "")")
        #expect(preview.target == Fixture.checkoutPath)
        #expect(preview.files == ["Sources/Retry.swift"])
        #expect(preview.warnings.contains { $0.contains("pasted by you") })
        let outcome = try await h.engine.perform(previewID: preview.id, approval: PreviewApproval(fingerprint: preview.fingerprint))
        guard case .performed(let state, _) = outcome else { Issue.record("expected an apply, got \(outcome)"); return }
        #expect(state == .done)
        #expect(h.workspace.appliedPatches == [Fixture.checkoutPath])
    }

    @Test func aPatchWithASecretIsShownButNotApplied() async throws {
        let h = try await Harness.make()
        defer { Task { await h.engine.stop() } }
        let task = try await h.engine.createTask(fromAttention: h.threadItemID)
        let patch = "diff --git a/.env b/.env\n--- a/.env\n+++ b/.env\n@@ -1 +1 @@\n-TOKEN=x\n+TOKEN=\(Fixture.token)\n"
        try await h.engine.submitOwnerResult(task.id, reply: "Rotated the token.", patch: patch)
        let stored = try await h.db.artifacts(task: task.id).last { $0.kind == .diff }
        #expect(stored?.content.contains(Fixture.token) == false, "never stored with the secret")
        let preview = try await h.engine.previewAction(task.id, .applyPatch)
        #expect(!preview.canApprove && preview.blockedReason?.contains("Apply it by hand") == true)
    }
}
