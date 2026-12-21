import Foundation
import MergeCueCore
import Testing
@testable import MergeCueUI

/// Review with AI findings in the app (D101) and the owner's pasted answer (D102), over the preview backend.
@MainActor
@Suite("Review findings in the app")
struct ReviewFindingsUITests {
    static let block = """
        I read the whole change.
        ```json
        {"summary": "One real issue.",
         "findings": [{"file": "Sources/App.swift", "line": 12, "severity": "blocking", "body": "This drops the error."},
                      {"file": "Sources/App.swift", "line": 20, "severity": "nit", "body": "Typo in the name."}]}
        ```
        """

    func key(_ model: AppModel, _ kind: ProviderKind, _ number: Int) throws -> ChangeRequestKey {
        try #require(model.state.changeRequests.first { $0.key.kind == kind && $0.key.number == number }).key
    }

    /// A review task of GitHub #318 with the pasted findings, in `ready_for_review`.
    func reviewWithFindings(_ model: AppModel) async throws -> TaskRecord {
        let github = try key(model, .github, 318)
        await model.send(.startReviewTask(github))
        let record = try #require(model.reviewTask(for: github))
        await model.send(.submitPastedFindings(record.id, text: Self.block))
        return try #require(model.reviewTask(for: github))
    }

    // MARK: Prompts

    @Test func reviewPromptsCarryTheWayBackForFindings() async throws {
        let model = await makeModel()
        let github = try key(model, .github, 318)
        let snapshot = try #require(model.snapshot(github))
        let standalone = model.reviewPrompt(snapshot, focus: .full, mode: .standalone)
        #expect(standalone.contains(AgentPrompts.findingsBlockSection))
        #expect(standalone.hasSuffix(AgentPrompts.reviewInstruction(.full)), "the goal still ends the prompt")
        // The example in the prompt is exactly what Paste findings reads.
        #expect(try ReviewFindingsBlock.parse(AgentPrompts.findingsBlockSection).findings.count == 1)

        #expect(!model.reviewPrompt(snapshot, focus: .full, mode: .mcp).contains("submit_review_findings"), "no task yet")
        await model.send(.startReviewTask(github))
        let record = try #require(model.reviewTask(for: github))
        let mcp = model.reviewPrompt(snapshot, focus: .logic, mode: .mcp)
        #expect(mcp.hasPrefix("Review MergeCue task \(record.id.rawValue)"))
        #expect(mcp.contains(HandoffCode.promptFragment(record.task.handoffCode)))
        #expect(mcp.contains("submit_review_findings"))
        #expect(mcp.hasSuffix(AgentPrompts.reviewInstruction(.logic)))
        #expect(model.taskPrompt(record, mode: .mcp) == model.reviewPrompt(snapshot, focus: .full, mode: .mcp))
    }

    @Test func withoutMCPFixPromptsAskForAReplyLine() async throws {
        let model = await makeModel()
        let record = try #require(model.state.tasks.first { $0.task.type == .fixReview })
        let prompt = AgentPrompts.investigate(record, snapshot: model.snapshot(record.task.origin.changeRequest))
        #expect(prompt.contains(AgentPrompts.replyMarkerNote))
        #expect(prompt.hasSuffix(AgentPrompts.investigateInstruction))
    }

    // MARK: Review task

    @Test func reviewWithAIStartsOneTaskOnlyFromAClick() async throws {
        let model = await makeModel()
        let github = try key(model, .github, 318)
        model.startReview(github)
        let waitEnd = ContinuousClock.now + .seconds(30) // time-based: counted sleeps run out under load
        while model.reviewTask(for: github) == nil, ContinuousClock.now < waitEnd { try await Task.sleep(for: .milliseconds(10)) }
        let record = try #require(model.reviewTask(for: github))
        #expect(record.task.type == .review && record.state == .waitingForAgent)
        model.startReview(github)
        try await Task.sleep(for: .milliseconds(50))
        #expect(model.state.tasks.filter { $0.task.type == .review }.count == 1, "one review task per pull request")
        // The panel following another selection starts nothing.
        let other = try key(model, .bitbucketCloud, 12)
        model.selectedChangeRequestID = other.id
        #expect(model.reviewTask(for: other) == nil)
        #expect(model.offersPastedAnswer(record))
    }

    @Test func pastedFindingsBecomeDraftsAndBadBlocksAreRefused() async throws {
        let model = await makeModel()
        let github = try key(model, .github, 318)
        await model.send(.startReviewTask(github))
        let waiting = try #require(model.reviewTask(for: github))
        #expect(await model.send(.submitPastedFindings(waiting.id, text: "{\"findings\": [{\"file\": \"a\", \"line\": \"1\", \"severity\": \"nit\", \"body\": \"x\"}]}")) == nil)
        #expect(model.lastCommandError?.contains("whole number") == true)
        #expect(model.reviewTask(for: github)?.state == .waitingForAgent)

        let record = try await reviewWithFindings(model)
        #expect(record.state == .readyForReview)
        #expect(record.task.findings.map(\.severity) == [.blocking, .nit])
        #expect(record.task.resultSummary == "One real issue.")
        #expect(model.draftFindings(for: github)?.findings.count == 2)
        #expect(FindingsPanel.ordered(record.task.findings).first?.severity == .blocking)
        #expect(FindingsPanel.headline(drafts: 2, posted: 0, total: 2) == "2 draft comments")
    }

    // MARK: Posting

    @Test func writesOffCopiesAndOpensTheProviderDiff() async throws {
        let recorder = EnvironmentRecorder()
        let model = await makeModel(recorder: recorder)
        let record = try await reviewWithFindings(model)
        guard case .browser(let url, let reason) = model.findingsRoute(record) else {
            Issue.record("expected the browser while writes are off")
            return
        }
        #expect(url.absoluteString.hasSuffix("/files"))
        #expect(reason.contains("Writes are off"))
        let first = try #require(record.task.findings.first)
        await model.postFindings(record, ids: [first.id])
        #expect(recorder.copied.last == first.text)
        #expect(recorder.opened.last == url)
        #expect(model.pendingPreview == nil, "nothing to approve in the app")
        #expect(AppModel.copyText(record.task.findings).contains("Sources/App.swift:20\nTypo in the name."))
    }

    @Test func writesOnPreviewsApprovesAndFinishes() async throws {
        let model = await makeModel()
        let record = try await reviewWithFindings(model)
        await model.send(.setWritesEnabled(record.task.origin.account, true))
        #expect(model.findingsRoute(record) == .inApp)
        let nit = try #require(record.task.findings.last)
        await model.send(.editFinding(record.id, findingID: nit.id, body: "Rename it to `retryCount`."))
        #expect(model.reviewTask(for: record.task.origin.changeRequest)?.task.findings.last?.text == "Rename it to `retryCount`.")
        await model.send(.setFindingDiscarded(record.id, findingID: nit.id, discarded: true))
        let blocking = try #require(record.task.findings.first)
        await model.postFindings(record, ids: [blocking.id])
        let preview = try #require(model.pendingPreview)
        #expect(preview.action == .postReviewComment && preview.findingIDs == [blocking.id] && preview.canApprove)
        #expect(preview.body == blocking.text)
        await model.send(.approvePreview(preview))
        let done = try #require(model.state.tasks.first { $0.id == record.id })
        #expect(done.state == .done, "the only draft left was posted")
        #expect(done.task.findings.first?.status == .posted)
    }

    @Test func aBlockedPostFallsBackToTheBrowserWithTheTextCopied() async throws {
        let model = await makeModel()
        let record = try await reviewWithFindings(model)
        await model.send(.requestFindingsPreview(record.id, findingIDs: nil))
        let preview = try #require(model.pendingPreview)
        #expect(!preview.canApprove)
        let fallback = try #require(model.browserFallback(for: preview))
        #expect(fallback.title == "Post comment in GitHub")
        #expect(fallback.url.absoluteString.hasSuffix("/files"))
        #expect(fallback.textToCopy == preview.body)
    }

    // MARK: Pasted answer (D102)

    @Test func aPastedAnswerMovesTheTaskToReview() async throws {
        let model = await makeModel()
        let record = try #require(model.state.tasks.first { $0.state == .waitingForAgent && $0.task.type != .review })
        #expect(model.offersPastedAnswer(record))
        await model.send(.submitOwnerResult(record.id, reply: "Thanks, fixed.", patch: nil))
        let updated = try #require(model.state.tasks.first { $0.id == record.id })
        #expect(updated.state == .readyForReview)
        #expect(updated.task.proposedReply == "Thanks, fixed.")
        #expect(!model.offersPastedAnswer(updated))
        #expect(await model.send(.submitOwnerResult(record.id, reply: "Again", patch: nil)) == nil, "only once")
    }
}
