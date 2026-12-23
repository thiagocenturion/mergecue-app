import Foundation
import MergeCueCore
@testable import MergeCueEngine
import MergeCueIPC
import MergeCueStore
import Testing

/// Review with AI tasks (D101): findings come back through MCP `submit_review_findings` (or the owner's paste),
/// are checked against the provider's diff, stored as drafts, and posted only through the review gate.
@Suite("Review findings in the engine")
struct ReviewFindingsEngineTests {
    /// CR 42's diff as the provider returns it: Sources/Retry.swift lines 10-16 on the new side (12-13 added).
    static let diff = """
        diff --git a/Sources/Retry.swift b/Sources/Retry.swift
        --- a/Sources/Retry.swift
        +++ b/Sources/Retry.swift
        @@ -10,4 +10,6 @@ struct Retry {
             let attempts: Int
             let delay: Double
        +    let jitter: Double
        +    let cap: Double
             func next() -> Double {
                 delay * 2

        """

    static func makeHarness(writesEnabled: Bool = true) async throws -> Harness {
        let h = try await Harness.make(.init(writesEnabled: writesEnabled))
        h.world.state.update {
            $0.diffs[Fixture.cr().id] = DiffPayload(unifiedDiff: diff, files: [ChangedFile(path: "Sources/Retry.swift", status: .modified)],
                                                     truncated: false, baseSHA: "target000", headSHA: Fixture.base)
        }
        return h
    }

    /// A review task claimed by an agent.
    static func claimedReview(_ h: Harness) async throws -> (MCTask, ClaimTaskResult) {
        let task = try await h.engine.createReviewTask(for: Fixture.cr())
        let claim = try await h.ok(ClaimTaskParams(taskID: task.id, agentName: "Claude Code", expectedVersion: try await h.task(task.id).version))
        return (try await h.task(task.id), claim)
    }

    static func finding(_ line: Int, _ body: String = "Bound the jitter.", _ severity: FindingSeverity = .blocking, file: String = "Sources/Retry.swift") -> ReviewFindingInput {
        ReviewFindingInput(file: file, line: line, severity: severity, body: body)
    }

    /// A review task in `ready_for_review` with two findings (lines 12 and 14).
    static func submittedReview(_ h: Harness) async throws -> MCTask {
        let (task, claim) = try await claimedReview(h)
        _ = try await h.ok(SubmitReviewFindingsParams(
            taskID: task.id, leaseID: claim.leaseID, expectedVersion: claim.version, summary: "Two issues.",
            findings: [finding(12), finding(14, "Consider a cap.", .suggestion)]
        ))
        return try await h.task(task.id)
    }

    // MARK: Creating

    @Test func reviewTasksAreIdempotentReadOnlyAndNeverFromItems() async throws {
        let h = try await Self.makeHarness()
        defer { Task { await h.engine.stop() } }
        let task = try await h.engine.createReviewTask(for: Fixture.cr())
        #expect(task.type == .review && task.state == .waitingForAgent)
        #expect(task.origin.attentionItemID == nil && task.handoffCode != nil)
        #expect(task.checkout?.policy == .readOnly, "a review never gets a worktree to edit")
        #expect(try await h.engine.createReviewTask(for: Fixture.cr()).id == task.id)
        await #expect(throws: EngineError.self) { try await h.engine.createTask(fromAttention: h.threadItemID, type: .review) }
        let context = try await h.ok(GetTaskParams(taskID: task.id))
        #expect(context.instructions.contains { $0.contains("submit_review_findings") && $0.contains("Do not edit any file") })
    }

    /// D148: a review is about the commits that were there when it started, so a claim and Run Again move that on.
    @Test func claimingAndRunningAgainStartFromTheNewestCommits() async throws {
        let h = try await Self.makeHarness()
        defer { Task { await h.engine.stop() } }
        func push(_ head: String) async throws {
            var snapshot = Fixture.snapshot()
            snapshot.summary.headSHA = head
            _ = try await h.db.applySyncBatch(SyncBatch(account: Fixture.github, snapshots: [snapshot], events: [], attentionUpserts: [], syncedAt: Fixture.start))
        }
        let created = try await h.engine.createReviewTask(for: Fixture.cr())
        #expect(created.trigger.headSHA == Fixture.base)
        try await push("bbbbbbbb1111")
        let claim = try await h.ok(ClaimTaskParams(taskID: created.id, agentName: "Claude Code", expectedVersion: try await h.task(created.id).version))
        #expect(try await h.task(created.id).trigger.headSHA == "bbbbbbbb1111")
        _ = try await h.ok(SubmitReviewFindingsParams(taskID: created.id, leaseID: claim.leaseID, expectedVersion: claim.version, summary: "Fine.", findings: []))
        #expect(try await h.task(created.id).state == .readyForReview)
        try await push("cccccccc2222")
        #expect(try await h.task(created.id).trigger.headSHA == "bbbbbbbb1111", "a push doesn't change what was reviewed")
        #expect(try await h.engine.rejectResult(created.id).trigger.headSHA == "cccccccc2222")
    }

    // MARK: MCP

    @Test func submittedFindingsAreCheckedStoredAndSanitized() async throws {
        let h = try await Self.makeHarness()
        defer { Task { await h.engine.stop() } }
        let (task, claim) = try await Self.claimedReview(h)
        let result = try await h.ok(SubmitReviewFindingsParams(
            taskID: task.id, leaseID: claim.leaseID, expectedVersion: claim.version, summary: "One issue.",
            findings: [Self.finding(12, "Bound the\u{200B} jitter; token \(Fixture.token).")]
        ))
        #expect(result.state == .readyForReview && result.accepted == 1)
        let stored = try await h.task(task.id)
        let finding = try #require(stored.findings.first)
        #expect(finding.status == .draft && finding.reportedBy == .agent)
        #expect(finding.path == "Sources/Retry.swift" && finding.line == 12 && finding.headSHA == Fixture.base)
        #expect(!finding.body.contains("\u{200B}"), "invisible characters are removed (S11)")
        #expect(!finding.body.contains(Fixture.token), "secrets are redacted")
        #expect(finding.diffHunk?.hasSuffix("+    let jitter: Double") == true)
        #expect(stored.resultSummary == "One issue." && stored.lease == nil)
        #expect(h.world.writes.isEmpty, "nothing is posted")
        #expect(try await h.activities(task.id).contains { $0.kind == .resultSubmitted && $0.data["findings"] == "1" })
    }

    @Test func aFindingOffTheDiffRejectsTheWholeCall() async throws {
        let h = try await Self.makeHarness()
        defer { Task { await h.engine.stop() } }
        let (task, claim) = try await Self.claimedReview(h)
        let outcome = await h.call(SubmitReviewFindingsParams(
            taskID: task.id, leaseID: claim.leaseID, expectedVersion: claim.version,
            findings: [Self.finding(12), Self.finding(40), Self.finding(1, file: "Sources/Other.swift")]
        ))
        guard case .failure(let error) = outcome else { Issue.record("expected a rejection"); return }
        #expect(error.code == .validationFailed)
        #expect(error.message.contains("findings[1].line 40") && error.message.contains("findings[2].file 'Sources/Other.swift'"))
        let after = try await h.task(task.id)
        #expect(after.state == .working && after.findings.isEmpty)
        #expect(try await h.activities(task.id).contains { $0.kind == .rejectedCall })
    }

    @Test func onlyReviewTasksTakeFindingsAndOnlyWithTheLease() async throws {
        let h = try await Self.makeHarness()
        defer { Task { await h.engine.stop() } }
        let (fix, fixClaim) = try await h.claimedTask()
        #expect(await h.errorCode(SubmitReviewFindingsParams(taskID: fix.id, leaseID: fixClaim.leaseID, expectedVersion: fixClaim.version, findings: [])) == .validationFailed)
        let (review, claim) = try await Self.claimedReview(h)
        #expect(await h.errorCode(SubmitReviewFindingsParams(taskID: review.id, leaseID: "forged", expectedVersion: claim.version, findings: [])) == .leaseInvalid)
        let bad = SubmitReviewFindingsParams(taskID: review.id, leaseID: claim.leaseID, expectedVersion: claim.version,
                                             findings: [ReviewFindingInput(file: "Sources/Retry.swift", line: 12, severity: .nit, body: "a\u{202E}b")])
        #expect(await h.errorCode(bad) == .invalidParams, "bidi overrides are refused")
        // An empty review is a valid answer.
        let empty = try await h.ok(SubmitReviewFindingsParams(taskID: review.id, leaseID: claim.leaseID, expectedVersion: claim.version,
                                                               summary: "Looks good.", findings: []))
        #expect(empty.state == .readyForReview && empty.accepted == 0)
    }

    // MARK: Owner paste

    @Test func pastedFindingsGoThroughTheSameCheck() async throws {
        let h = try await Self.makeHarness()
        defer { Task { await h.engine.stop() } }
        let task = try await h.engine.createReviewTask(for: Fixture.cr())
        await #expect(throws: EngineError.self) {
            try await h.engine.submitOwnerFindings(task.id, findings: [Self.finding(99)], summary: nil)
        }
        #expect(try await h.task(task.id).state == .waitingForAgent)
        let updated = try await h.engine.submitOwnerFindings(task.id, findings: [Self.finding(13, "Cap it.", .nit)], summary: "Pasted.")
        #expect(updated.state == .readyForReview)
        #expect(updated.findings.map(\.reportedBy) == [.user])
        #expect(try await h.activities(task.id).contains { $0.actor == .user && $0.kind == .resultSubmitted })
    }

    // MARK: Review gate

    @Test func writesOffOrATokenWithoutTheScopeBlockThePreview() async throws {
        let off = try await Self.makeHarness(writesEnabled: false)
        defer { Task { await off.engine.stop() } }
        let task = try await Self.submittedReview(off)
        let preview = try await off.engine.previewFindings(task.id, findingIDs: nil)
        #expect(!preview.canApprove && preview.blockedReason?.contains("Remote writes are turned off") == true)
        #expect(preview.findingIDs.count == 2)

        let scoped = try await Self.makeHarness()
        defer { Task { await scoped.engine.stop() } }
        scoped.world.state.update { $0.capabilityOverrides[.github] = [.createReviewComment: .requiresWriteAccess(scope: "repo")] }
        let other = try await Self.submittedReview(scoped)
        let blocked = try await scoped.engine.previewAction(other.id, .postReviewComment)
        #expect(!blocked.canApprove && blocked.blockedReason?.contains("repo") == true)
        await #expect(throws: EngineError.self) {
            try await scoped.engine.perform(previewID: blocked.id, approval: PreviewApproval(fingerprint: blocked.fingerprint))
        }
        #expect(scoped.world.writes.isEmpty)
    }

    @Test func postingOneThenTheLastFinishesTheReview() async throws {
        let h = try await Self.makeHarness()
        defer { Task { await h.engine.stop() } }
        let task = try await Self.submittedReview(h)
        let first = try #require(task.findings.first { $0.line == 12 })
        let preview = try await h.engine.previewFindings(task.id, findingIDs: [first.id])
        #expect(preview.canApprove && preview.action == .postReviewComment)
        #expect(preview.body == first.body && preview.target.contains("Sources/Retry.swift:12"))
        let outcome = try await h.engine.perform(previewID: preview.id, approval: PreviewApproval(fingerprint: preview.fingerprint))
        guard case .performed(let state, _) = outcome else { Issue.record("expected a post, got \(outcome)"); return }
        #expect(state == .readyForReview, "one draft is left")
        #expect(h.world.writes == [FakeWorld.Write(kind: "review_comment", target: "\(Fixture.cr().id)|Sources/Retry.swift:12@\(Fixture.base)", body: first.body)])
        let afterFirst = try await h.task(task.id)
        #expect(afterFirst.findings.first { $0.id == first.id }?.status == .posted)
        #expect(afterFirst.findings.first { $0.id == first.id }?.postedURL != nil)

        // The owner edits the last one, then posts it: the edit is what is posted, and the review is done.
        let last = try #require(afterFirst.findings.first { $0.isDraft })
        try await h.engine.editFinding(task.id, findingID: last.id, body: "Please cap the delay at 30 s.")
        let second = try await h.engine.previewAction(task.id, .postReviewComment)
        #expect(second.findingIDs == [last.id] && second.body == "Please cap the delay at 30 s.")
        let done = try await h.engine.perform(previewID: second.id, approval: PreviewApproval(fingerprint: second.fingerprint))
        guard case .performed(let final, _) = done else { Issue.record("expected a post, got \(done)"); return }
        #expect(final == .done)
        #expect(h.world.writes.last?.body == "Please cap the delay at 30 s.")
        let audit = try await h.db.auditEntries(limit: 50).filter { $0.action == RemoteActionKind.postReviewComment.rawValue }
        #expect(Set(audit.map(\.outcome)).isSuperset(of: [.attempted, .succeeded]))
    }

    @Test func discardingAndEditingInvalidateAPreview() async throws {
        let h = try await Self.makeHarness()
        defer { Task { await h.engine.stop() } }
        let task = try await Self.submittedReview(h)
        let preview = try await h.engine.previewFindings(task.id, findingIDs: nil)
        let dropped = try #require(task.findings.last)
        let updated = try await h.engine.setFindingDiscarded(task.id, findingID: dropped.id, discarded: true)
        #expect(updated.findings.first { $0.id == dropped.id }?.status == .discarded)
        await #expect(throws: EngineError.previewExpired) {
            try await h.engine.perform(previewID: preview.id, approval: PreviewApproval(fingerprint: preview.fingerprint))
        }
        #expect(h.world.writes.isEmpty)
        // The remaining draft posts alone and finishes the review: discarded findings are not "remaining".
        let fresh = try await h.engine.previewAction(task.id, .postReviewComment)
        #expect(fresh.findingIDs.count == 1)
        let outcome = try await h.engine.perform(previewID: fresh.id, approval: PreviewApproval(fingerprint: fresh.fingerprint))
        if case .performed(let state, _) = outcome { #expect(state == .done) } else { Issue.record("expected a post") }
        await #expect(throws: EngineError.self) {
            try await h.engine.setFindingDiscarded(task.id, findingID: dropped.id, discarded: false)
        }
    }

    @Test func aMovedHeadBlocksBeforeAnythingIsPosted() async throws {
        let h = try await Self.makeHarness()
        defer { Task { await h.engine.stop() } }
        let task = try await Self.submittedReview(h)
        let preview = try await h.engine.previewFindings(task.id, findingIDs: nil)
        #expect(preview.canApprove)
        // The provider moved on after the preview: re-checked right before posting.
        h.world.setHead(Fixture.cr(), sha: "head222", at: Fixture.start)
        let outcome = try await h.engine.perform(previewID: preview.id, approval: PreviewApproval(fingerprint: preview.fingerprint))
        guard case .blocked(let reason) = outcome else { Issue.record("expected a block, got \(outcome)"); return }
        #expect(reason.contains("head moved"))
        #expect(h.world.writes.isEmpty)
        #expect(try await h.task(task.id).state == .readyForReview)
    }

    @Test func aSyncedHeadNewerThanTheReviewBlocksThePreview() async throws {
        let h = try await Self.makeHarness()
        defer { Task { await h.engine.stop() } }
        let task = try await Self.submittedReview(h)
        let snapshot = Fixture.snapshot(Fixture.cr(), head: "head333")
        try await h.db.applySyncBatch(SyncBatch(account: Fixture.github, snapshots: [snapshot], events: [], attentionUpserts: [], syncedAt: Fixture.start))
        let preview = try await h.engine.previewFindings(task.id, findingIDs: nil)
        #expect(!preview.canApprove)
        #expect(preview.blockedReason?.contains("changed since the agent reviewed it") == true)
    }

    @Test func aFailureHalfwayKeepsWhatWasPosted() async throws {
        let h = try await Self.makeHarness()
        defer { Task { await h.engine.stop() } }
        let task = try await Self.submittedReview(h)
        let preview = try await h.engine.previewFindings(task.id, findingIDs: nil)
        // The fake fails every write: nothing is posted, the task returns to review with the error.
        h.world.state.update { $0.writeError = .server(status: 502, message: "Bad gateway") }
        let outcome = try await h.engine.perform(previewID: preview.id, approval: PreviewApproval(fingerprint: preview.fingerprint))
        guard case .failed = outcome else { Issue.record("expected a failure, got \(outcome)"); return }
        let after = try await h.task(task.id)
        #expect(after.state == .readyForReview && after.findings.allSatisfy(\.isDraft))
    }
}
