import Foundation
import MergeCueCore
import Testing
@testable import MergeCueUI

/// Local review marks (D68): the owner's mark moves a card now; the provider takes over once it shows more.
@MainActor
@Suite("Review marks (D68)")
struct ReviewMarkTests {
    /// GitHub #318 in the preview data: a review is requested from the owner and they have not answered.
    func requested(_ state: AppState) throws -> (index: Int, snapshot: ChangeRequestSnapshot, status: ViewerReviewStatus) {
        let index = try #require(state.changeRequests.firstIndex { $0.key.kind == .github && $0.key.number == 318 })
        let snapshot = state.changeRequests[index]
        let status = try #require(ViewerReview.status(of: snapshot, userID: snapshot.key.account.remoteUserID))
        #expect(status.isRequested && status.lane == .toReview)
        return (index, snapshot, status)
    }

    func run(_ state: AppState, _ marks: [String: ReviewMark]) -> ReviewQueue {
        ReviewQueue.run(state: state, filter: ChangeRequestFilter(), now: testNow, marks: marks)
    }

    @Test func aiReviewingMovesTheCardAndLeavesNeedsYou() throws {
        let state = previewState()
        let pr = try requested(state)
        let plain = run(state, [:])
        let marks = [pr.snapshot.id: ReviewMark(kind: .aiReviewing, snapshot: pr.snapshot, status: pr.status, now: testNow)]
        let queue = run(state, marks)
        #expect(queue.aiReviewing.map(\.id) == [pr.snapshot.id])
        #expect(!queue.toReview.contains { $0.id == pr.snapshot.id })
        #expect(queue.needsYouCount == plain.needsYouCount - 1, "an AI review in progress doesn't need you")
        let entry = try #require(queue.aiReviewing.first)
        #expect(ReviewText.chip(entry, now: testNow.addingTimeInterval(12 * 60)).text == "AI reviewing · 12 min")
        #expect(ReviewText.summaryLine(queue).contains("1 AI reviewing"))
        #expect(!ReviewText.summaryLine(plain).contains("AI"), "the AI part shows only while something is marked")
    }

    @Test func commentedAndApprovedMarksUseTheirLanes() throws {
        let state = previewState()
        let pr = try requested(state)
        let commented = run(state, [pr.snapshot.id: ReviewMark(kind: .commented, snapshot: pr.snapshot, status: pr.status, now: testNow)])
        let commentedEntry = try #require(commented.changesRequested.first { $0.id == pr.snapshot.id })
        #expect(!commentedEntry.hasUpdates)
        #expect(ReviewText.chip(commentedEntry).text == "You commented (marked)")
        let approved = run(state, [pr.snapshot.id: ReviewMark(kind: .approved, snapshot: pr.snapshot, status: pr.status, now: testNow)])
        let approvedEntry = try #require(approved.approved.first { $0.id == pr.snapshot.id })
        #expect(ReviewText.chip(approvedEntry).text == "Approved by you (marked)")
        #expect(ReviewText.note(approvedEntry) == nil)
    }

    @Test func theProviderTakesOver() throws {
        let base = previewState()
        let pr = try requested(base)
        let mark = ReviewMark(kind: .aiReviewing, snapshot: pr.snapshot, status: pr.status, now: testNow)
        let marks = [pr.snapshot.id: mark]
        func lane(_ state: AppState) -> ReviewLane? { run(state, marks).all.first { $0.id == pr.snapshot.id }?.lane }

        var pushed = base
        pushed.changeRequests[pr.index].summary.headSHA = "a-new-head"
        #expect(lane(pushed) == .toReview, "new commits end the mark")

        var reviewed = base
        let me = Person(remoteID: pr.snapshot.key.account.remoteUserID, username: "me")
        reviewed.changeRequests[pr.index].reviews.append(
            Review(remoteID: "after-mark", author: me, state: .commented, submittedAt: testNow.addingTimeInterval(60)))
        #expect(lane(reviewed) != .aiReviewing, "your review after the mark takes over")

        var older = base
        older.changeRequests[pr.index].reviews.append(
            Review(remoteID: "before-mark", author: me, state: .pending, submittedAt: testNow.addingTimeInterval(-60)))
        #expect(lane(older) == .aiReviewing, "activity from before the mark doesn't end it")

        var merged = base
        merged.changeRequests[pr.index].summary.state = .merged
        #expect(!mark.applies(to: merged.changeRequests[pr.index], status: pr.status))

        var verdict = pr.status
        verdict.verdict = .approved
        #expect(!mark.applies(to: pr.snapshot, status: verdict), "a different verdict ends the mark")

        let waiting = ReviewMark(kind: .commented, markedAt: testNow, headSHA: pr.snapshot.summary.headSHA,
                                 remoteVerdict: pr.status.verdict, wasRequested: false)
        #expect(!waiting.applies(to: pr.snapshot, status: pr.status), "a new review request ends the mark")
    }

    @Test func marksPersistAndPrune() async throws {
        var environment = AppEnvironment.fixed(now: testNow)
        environment.preferences = PreferenceStore.inMemory()
        let model = AppModel(backend: MergeCuePreview.makeBackend(variant: .standard, now: testNow), environment: environment)
        await model.reload()
        let pr = try requested(model.state)
        let own = try #require(model.state.changeRequests.first { $0.summary.involvement.contains(.authored) && $0.summary.state == .open })

        model.markReviewStarted(own.key)
        #expect(model.reviewMarks.isEmpty, "your own pull requests take no review marks")
        #expect(!model.showsReviewMarks(own.key))

        model.markReviewStarted(pr.snapshot.key)
        #expect(model.reviewMark(for: pr.snapshot.key)?.kind == .aiReviewing)
        #expect(model.inboxReviewQueue.aiReviewing.map(\.id) == [pr.snapshot.id])
        #expect(environment.preferences.load(UIPreferenceKeys.reviewMarks) != nil)

        let relaunched = AppModel(backend: MergeCuePreview.makeBackend(variant: .standard, now: testNow), environment: environment)
        await relaunched.reload()
        #expect(relaunched.reviewMark(for: pr.snapshot.key)?.kind == .aiReviewing)

        relaunched.setReviewMark(.approved, for: pr.snapshot.key)
        #expect(relaunched.allReviewQueue.approved.contains { $0.id == pr.snapshot.id })
        relaunched.setReviewMark(nil, for: pr.snapshot.key)
        #expect(relaunched.reviewMarks.isEmpty)
        #expect(environment.preferences.load(UIPreferenceKeys.reviewMarks) == nil)

        relaunched.reviewMarks["github:gone/repo#1"] = ReviewMark(kind: .approved, markedAt: testNow, headSHA: nil,
                                                                  remoteVerdict: nil, wasRequested: false)
        relaunched.pruneReviewMarks()
        #expect(relaunched.reviewMarks.isEmpty, "marks of change requests MergeCue no longer has are dropped")
    }

    @Test func copyHasNoEmDashes() {
        let texts = ReviewMarkKind.allCases.flatMap { kind in
            [kind.menuTitle, ReviewMark(kind: kind, markedAt: testNow, headSHA: nil, remoteVerdict: nil, wasRequested: false).chipText(now: testNow)]
        } + [ReviewLane.aiReviewing.title, ReviewLaneHeader.hint(.aiReviewing), ReviewList.emptyText(.aiReviewing)]
        for text in texts { #expect(!text.contains("\u{2014}"), "\(text)") }
        #expect(ReviewMark.elapsed(since: testNow, now: testNow) == "just now")
        #expect(ReviewMark.elapsed(since: testNow, now: testNow.addingTimeInterval(125 * 60)) == "2 h 5 min")
        #expect(ReviewMark.elapsed(since: testNow, now: testNow.addingTimeInterval(3 * 86_400)) == "3 d")
    }
}
