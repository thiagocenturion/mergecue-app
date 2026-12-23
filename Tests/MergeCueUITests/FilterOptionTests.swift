import Foundation
import MergeCueCore
@testable import MergeCueUI
import Testing

/// The filter button of Reviews, Pull requests and the Inbox (D152).
@Suite("Filter options (D152)")
@MainActor
struct FilterOptionTests {
    let state = previewState()

    private func reviews(_ options: Set<ChangeRequestFilterOption>, marks: [String: ReviewMark] = [:]) -> [ReviewEntry] {
        ReviewQueue.run(state: state, filter: ChangeRequestFilter(options: options), now: testNow, marks: marks).all
    }

    private func subject(_ kind: ProviderKind, _ number: Int, _ change: (inout ChangeRequestSnapshot) -> Void = { _ in }) throws -> ChangeRequestFilterSubject {
        var snapshot = try #require(state.changeRequests.first { $0.key.kind == kind && $0.key.number == number })
        change(&snapshot)
        return ChangeRequestFilterSubject(snapshot: snapshot, entry: ReviewQueue.entry(snapshot, replies: 0))
    }

    // MARK: What each option means

    @Test func yourReviewOptionsMatchTheCardsChips() {
        #expect(reviews([.review(.reapproval)]).map(\.key.number) == [12])
        #expect(reviews([.review(.requested)]).allSatisfy { ReviewText.chip($0).text == "Review requested" })
        #expect(reviews([.review(.requested)]).contains { $0.key.number == 318 })
        #expect(reviews([.review(.askedForChanges)]).allSatisfy { $0.status.verdict == .changesRequested })
        #expect(reviews([.review(.askedForChanges)]).map(\.key.number) == [64])
        #expect(reviews([.review(.commented)]).map(\.key.number) == [322], "you commented, then the author pushed")
        #expect(Set(reviews([.review(.approved)]).map(\.key.number)) == [133, 310])
        // New commits on a request for changes, and on an approval that still counts.
        #expect(Set(reviews([.review(.updated)]).map(\.key.number)) == [322, 133])
    }

    @Test func aLocalMarkCountsAsTheReviewItStandsFor() throws {
        let requested = try #require(reviews([.review(.requested)]).first)
        func marked(_ kind: ReviewMarkKind) -> [String: ReviewMark] {
            [requested.id: ReviewMark(kind: kind, snapshot: requested.snapshot, status: requested.status, now: testNow)]
        }
        #expect(reviews([.review(.approved)], marks: marked(.approved)).contains { $0.id == requested.id })
        #expect(!reviews([.review(.requested)], marks: marked(.approved)).contains { $0.id == requested.id })
        #expect(reviews([.review(.commented)], marks: marked(.commented)).contains { $0.id == requested.id })
        #expect(reviews([.review(.requested)], marks: marked(.aiReviewing)).contains { $0.id == requested.id },
                "an AI review running leaves the request open")
    }

    @Test func ciOptionsFollowTheChecks() {
        for check in AggregateCheckState.allCases {
            let shown = reviews([.checks(check)])
            #expect(shown.allSatisfy { $0.snapshot.aggregateCheckState == check })
            #expect(shown.count == reviews([]).filter { $0.snapshot.aggregateCheckState == check }.count)
        }
    }

    @Test func everyOpenPullRequestHasAStatusAndOnlyFinishedOnesAreMergedOrClosed() throws {
        for snapshot in state.changeRequests {
            let subject = ChangeRequestFilterSubject(snapshot: snapshot)
            let matching = StatusFilterOption.allCases.filter { ChangeRequestFilterOption.status($0).matches(subject, now: testNow) }
            #expect(!matching.isEmpty, "\(snapshot.id) has a status")
            #expect(matching.contains(.merged) == (snapshot.summary.state == .merged))
            #expect(matching.contains(.closed) == (snapshot.summary.state == .closed))
            if snapshot.summary.state != .open { #expect(matching.count == 1) }
        }
        let person = try #require(state.changeRequests.first).summary.author
        let approved = try subject(.github, 318) {
            $0.summary.isDraft = false
            $0.reviewers = []
            $0.approvals = ApprovalStatus(approvedBy: [person], requiredCount: 1, isSatisfied: true)
        }
        #expect(ChangeRequestFilterOption.status(.approved).matches(approved, now: testNow))
        #expect(!ChangeRequestFilterOption.status(.waitingForApproval).matches(approved, now: testNow))
        // One of two approvals is not approved yet.
        let half = try subject(.github, 318) {
            $0.summary.isDraft = false
            $0.reviewers = []
            $0.approvals = ApprovalStatus(approvedBy: [person], requiredCount: 2, isSatisfied: false)
        }
        #expect(!ChangeRequestFilterOption.status(.approved).matches(half, now: testNow))
        #expect(ChangeRequestFilterOption.status(.waitingForApproval).matches(half, now: testNow))
    }

    @Test func conflictsQuietAndSize() throws {
        let conflicts = ChangeRequestFilterOption.condition(.mergeConflicts)
        #expect(try conflicts.matches(subject(.github, 318) { $0.readiness = .blocked(reasons: ["Merge conflicts", "Checks failing"]) }, now: testNow))
        #expect(try !conflicts.matches(subject(.github, 318) { $0.readiness = .blocked(reasons: ["Checks failing"]) }, now: testNow))

        let quiet = ChangeRequestFilterOption.condition(.quiet)
        #expect(try quiet.matches(subject(.github, 318) { $0.summary.updatedAt = testNow.addingTimeInterval(-8 * 86_400) }, now: testNow))
        #expect(try !quiet.matches(subject(.github, 318) { $0.summary.updatedAt = testNow.addingTimeInterval(-6 * 86_400) }, now: testNow))

        for (lines, size) in [(100, SizeFilterOption.small), (101, .medium), (500, .medium), (501, .large)] {
            let changed = try subject(.github, 318) {
                $0.changedFiles = [ChangedFile(path: "a.swift", status: .modified, additions: lines - 1, deletions: 1)]
            }
            #expect(SizeFilterOption.allCases.filter { ChangeRequestFilterOption.size($0).matches(changed, now: testNow) } == [size])
        }
        let unknown = try subject(.github, 318) { $0.changedFiles = [ChangedFile(path: "a.swift", status: .modified)] }
        #expect(!SizeFilterOption.allCases.contains { ChangeRequestFilterOption.size($0).matches(unknown, now: testNow) })
    }

    // MARK: Together

    @Test func oneGroupWidensAndTwoGroupsNarrow() {
        let failed = Set(reviews([.checks(.failing)]).map(\.id)), passed = Set(reviews([.checks(.passing)]).map(\.id))
        #expect(Set(reviews([.checks(.failing), .checks(.passing)]).map(\.id)) == failed.union(passed))
        let approved = Set(reviews([.review(.approved)]).map(\.id))
        #expect(Set(reviews([.review(.approved), .checks(.passing)]).map(\.id)) == approved.intersection(passed))
        // "Only with" options hold at the same time.
        let unresolved = Set(reviews([.condition(.unresolvedComments)]).map(\.id)), quiet = Set(reviews([.condition(.quiet)]).map(\.id))
        #expect(Set(reviews([.condition(.unresolvedComments), .condition(.quiet)]).map(\.id)) == unresolved.intersection(quiet))
    }

    @Test(arguments: BoardKey.allCases) func aCountIsWhatPickingTheOptionShows(_ key: BoardKey) async {
        let model = await makeModel()
        let picks: [Set<ChangeRequestFilterOption>] = [[], [.checks(.passing)], [.condition(.unresolvedComments)]]
        for picked in picks {
            model[keyPath: model.filterPath(key)].options = picked
            for section in model.filterSections(key) {
                for choice in section.choices where !choice.isOn {
                    // Alone in its group, unless the group's options add up.
                    let group = section.title
                    model[keyPath: model.filterPath(key)].options = group == ChangeRequestFilterGroup.condition.title
                        ? picked : picked.filter { $0.group.title != group }
                    choice.toggle()
                    #expect(model.board(key).snapshots.count == choice.count, "\(key) \(choice.title)")
                    model[keyPath: model.filterPath(key)].options = picked
                }
            }
        }
    }

    @Test func chipsShowThePicksAndRemoveThem() async throws {
        let model = await makeModel()
        #expect(model.appliedFilters(.reviews).isEmpty)
        model.toggleFilter(.checks(.failing), in: .reviews)
        model.toggleFilter(.review(.requested), in: .reviews)
        #expect(model.appliedFilters(.reviews).map(\.title) == ["Review requested", "CI failed"], "in the panel's order")
        #expect(model.appliedFilters(.pullRequests).isEmpty, "each screen has its own filters")
        try #require(model.appliedFilters(.reviews).first).remove()
        #expect(model.reviewFilter.options == [.checks(.failing)])
        model.reviewFilter.searchText = "payments"
        model.clearAppliedFilters(.reviews)
        #expect(model.reviewFilter.options.isEmpty && model.reviewFilter.searchText == "payments")
        model.changeRequestFilter.includeArchived = true
        #expect(model.appliedFilters(.pullRequests).map(\.title) == ["Archived shown"])
        model.clearAppliedFilters(.pullRequests)
        #expect(!model.changeRequestFilter.includeArchived)
    }

    // MARK: Which filters are offered

    @Test func reviewsOfferNoFinishedStatusAndPullRequestsNoReview() async {
        let model = await makeModel()
        let review = model.filterSections(.reviews), mine = model.filterSections(.pullRequests)
        #expect(review.first?.title == "Your review")
        #expect(!review.flatMap(\.choices).contains { ["Merged", "Closed"].contains($0.title) })
        #expect(!mine.contains { $0.title == "Your review" })
        #expect(mine.flatMap(\.choices).contains { $0.title == "Merged" })
        for title in (review + mine + model.inboxFilterSections()).flatMap({ [$0.title] + $0.choices.map(\.title) }) {
            #expect(!title.contains("\u{2014}"))
            #expect(!["GitHub", "GitLab", "Bitbucket Cloud"].contains(title), "no provider filter")
        }
    }

    @Test func theAccountFilterNeedsTwoAccounts() throws {
        func model(_ state: AppState) -> AppModel {
            AppModel(backend: MergeCuePreview.makeBackend(variant: .standard, now: testNow), initialState: state, environment: EnvironmentRecorder().environment)
        }
        let several = model(state)
        #expect(several.offersAccountFilter(picked: nil))
        #expect(several.inboxFilterSections().contains { $0.title == "Account" })
        let first = try #require(state.accounts.first)
        var alone = state
        alone.accounts = [first]
        let one = model(alone)
        #expect(!one.offersAccountFilter(picked: nil))
        #expect(!one.inboxFilterSections().contains { $0.title == "Account" })
        #expect(one.offersAccountFilter(picked: first.id), "one already picked can still be cleared")
    }

    @Test func aRepositoryNamesItsProviderOnlyWhenTwoShareThePath() async {
        let model = await makeModel()
        let titles = model.knownRepositories.map { model.repositoryTitle($0.key) }
        #expect(Set(titles).count == titles.count)
        #expect(titles.contains("acme/payments-api · GitHub"))
        #expect(titles.contains { !$0.contains("·") })
    }

    // MARK: Lists

    @Test func anEmptyLaneSaysNothingWhileAFilterIsOn() async {
        let model = await makeModel()
        model.reviewFilter.options = [.review(.approved)]
        let sections = model.reviewBoard.sections
        #expect(!sections.isEmpty && sections.allSatisfy { !$0.tiles.isEmpty })
    }

    @Test func theInboxReviewLanesSayNothingWhileAFilterIsOn() async {
        let model = await makeModel()
        model.inboxFilter.scope = .reviewing
        let all = model.inboxReviewQueue
        #expect(ReviewLanes.lanes(ReviewQueue(), isNarrowed: false) == ReviewQueue.lanes.filter { $0 != .aiReviewing })
        #expect(ReviewLanes.lanes(ReviewQueue(), isNarrowed: true).isEmpty)
        #expect(Set(ReviewLanes.lanes(all, isNarrowed: true)) == Set(all.all.map(\.lane)))
    }

    @Test func theArchivedSectionDoesNotClaimToBeEmptyWhileAFilterIsOn() async throws {
        let model = await makeModel()
        model.changeRequestFilter.includeArchived = true
        func emptyText() throws -> String? {
            let section = try #require(model.changeRequestBoard.sections.first { $0.autoID == AppModel.archivedSectionID })
            guard case .auto(let auto) = section.kind else { return nil }
            return auto.emptyText
        }
        #expect(try emptyText() == "Nothing archived.")
        model.changeRequestFilter.options = [.checks(.failing)]
        #expect(try emptyText() == "Nothing archived matches the search and filters.")
    }

    @Test func theAuthorsStayInPlaceWhateverIsFiltered() async throws {
        let model = await makeModel()
        let authors = model.reviewAuthorOptions
        #expect(authors.count > 1)
        model.reviewFilter.options = [.review(.approved), .review(.reapproval), .size(.large), .checks(.failing)]
        #expect(model.reviewQueue.isEmpty)
        #expect(model.reviewAuthorOptions == authors)
        #expect(model.reviewsNeedingYouCount == ReviewQueue.run(state: model.state, filter: ChangeRequestFilter(), now: testNow).needsYouCount,
                "the side menu keeps counting everything")
        let inbox = model.inboxAuthorOptions
        #expect(inbox.count > 1)
        model.inboxFilter.status = .snoozed
        model.toggleInboxRepository(try #require(model.knownRepositories.first).key)
        #expect(model.inboxAuthorOptions == inbox)
    }

    @Test func reviewsSearchFindsTheBranch() throws {
        let entry = try #require(reviews([]).first)
        let found = ReviewQueue.run(state: state, filter: ChangeRequestFilter(searchText: entry.snapshot.summary.sourceBranch), now: testNow)
        #expect(found.all.contains { $0.id == entry.id })
    }

    @Test func theInboxFiltersByRepositoryUnderEveryScope() async throws {
        let model = await makeModel()
        let entry = try #require(model.reviewQueue.all.first)
        model.inboxFilter.scope = .reviewing
        model.toggleInboxRepository(entry.key.repo)
        #expect(!model.inboxReviewQueue.isEmpty)
        #expect(model.inboxReviewQueue.all.allSatisfy { $0.key.repo == entry.key.repo })
        #expect(model.inboxAppliedFilters().map(\.title) == [model.repositoryTitle(entry.key.repo)])
        model.inboxFilter.status = .unread
        #expect(model.inboxAppliedFilters().count == 1, "item statuses don't apply to review lanes")
        model.clearInboxAppliedFilters()
        #expect(model.inboxAppliedFilters().isEmpty && model.inboxFilter.scope == .reviewing)
    }
}
