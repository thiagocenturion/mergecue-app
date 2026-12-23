import Foundation
import MergeCueCore
import Testing
@testable import MergeCueUI

/// A review with nothing left to post offers the next step (D148): Approve on someone else's change request, Run Again
/// when newer commits arrived, else Mark Done.
@MainActor
@Suite("Reviews with no findings")
struct CleanReviewTests {
    static let clean = #"{"summary": "Looks right.", "findings": []}"#
    static let one = #"{"findings": [{"file": "Sources/App.swift", "line": 12, "severity": "nit", "body": "Typo."}]}"#

    func review(_ model: AppModel, _ text: String) async throws -> TaskRecord {
        let key = try #require(model.state.changeRequests.first { $0.key.kind == .github && $0.key.number == 318 }).key
        await model.send(.startReviewTask(key))
        await model.send(.submitPastedFindings(try #require(model.reviewTask(for: key)).id, text: text))
        return try #require(model.reviewTask(for: key))
    }

    @Test func nothingFoundOffersApproveAndFinishesTheReview() async throws {
        let model = await makeModel()
        let record = try await review(model, Self.clean)
        let key = record.task.origin.changeRequest
        #expect(model.cleanReviewStep(record) == .approve)
        #expect(model.approvalRoute(key)?.opensBrowser == true, "writes are off")
        #expect(FindingsPanel.cleanNote(.approve, approval: model.approvalRoute(key))?.contains("opens GitHub") == true)

        await model.send(.setWritesEnabled(key.account, true))
        #expect(FindingsPanel.cleanNote(.approve, approval: model.approvalRoute(key)) == "Look over the changes before you approve.")
        model.approve(key)
        #expect(model.pendingApproval == key, "never without asking")
        #expect(model.reviewTask(for: key) != nil, "still open until the owner confirms")
        await model.confirmApproval()
        #expect(model.reviewTask(for: key) == nil)
        #expect(model.latestReviewTask(for: key)?.state == .done)
    }

    @Test func draftsComeFirstAndDiscardingThemAllLeadsToApprove() async throws {
        let model = await makeModel()
        let record = try await review(model, Self.one)
        let key = record.task.origin.changeRequest
        #expect(model.cleanReviewStep(record) == nil, "there is a draft to post")
        await model.send(.setWritesEnabled(key.account, true))
        model.approve(key)
        await model.confirmApproval()
        let open = try #require(model.reviewTask(for: key), "approving never drops drafts")
        await model.send(.setFindingDiscarded(open.id, findingID: open.task.findings[0].id, discarded: true))
        #expect(model.cleanReviewStep(try #require(model.reviewTask(for: key))) == .approve)
    }

    @Test func newerCommitsAskForAnotherRun() async throws {
        let model = await makeModel()
        var record = try await review(model, Self.clean)
        record.task.trigger.headSHA = "0000000aaaaaaa"
        #expect(model.cleanReviewStep(record) == .runAgain)
        #expect(FindingsPanel.cleanNote(.runAgain, approval: nil)?.contains("New commits") == true)
    }

    @Test func yourOwnChangeRequestIsJustFinished() async throws {
        let model = await makeModel()
        let mine = try #require(model.state.changeRequests.first { $0.summary.involvement.contains(.authored) && $0.summary.state == .open }).key
        await model.send(.startReviewTask(mine))
        await model.send(.submitPastedFindings(try #require(model.reviewTask(for: mine)).id, text: Self.clean))
        #expect(model.cleanReviewStep(try #require(model.reviewTask(for: mine))) == .finish)
    }
}
