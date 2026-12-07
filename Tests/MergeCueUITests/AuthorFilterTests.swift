import Foundation
import MergeCueCore
@testable import MergeCueUI
import Testing

/// The author filter row of the Inbox and Reviews (D67).
@Suite("Author filter (D67)")
@MainActor
struct AuthorFilterTests {
    let state = previewState()

    @Test func optionsListEachAuthorOnceWithTheirCount() throws {
        let options = AuthorOptions.make(state.changeRequests)
        #expect(options.count > 1, "the preview has several authors")
        #expect(Set(options.map(\.id)).count == options.count)
        for option in options {
            let authored = state.changeRequests.filter { option.keys.contains(AuthorKey($0)) }
            #expect(option.count == authored.count)
        }
        // Your accounts on every provider are one "You".
        #expect(options.filter(\.isYou).count == 1)
        let yours = state.changeRequests.filter { $0.summary.author.remoteID == $0.key.account.remoteUserID }
        #expect(options.first(where: \.isYou)?.count == yours.count)
        // Most pull requests first.
        #expect(options.map(\.count) == options.map(\.count).sorted(by: >))
    }

    @Test func theSameUserIDOnAnotherProviderIsAnotherAuthor() throws {
        let snapshot = try #require(state.changeRequests.first)
        let here = AuthorKey(snapshot)
        let elsewhere = AuthorKey(kind: snapshot.key.account.kind == .github ? .gitlab : .github,
                                  host: "example.test", remoteID: snapshot.summary.author.remoteID)
        #expect(here != elsewhere)
    }

    @Test func inboxShowsOnlyTheSelectedAuthors() throws {
        let all = InboxQuery.run(state: state, filter: InboxFilter(collapseRead: false), now: testNow, showRead: true)
        let options = AuthorOptions.inbox(all, state: state)
        let picked = try #require(options.first)
        let narrowed = InboxQuery.run(state: state, filter: InboxFilter(authors: picked.keys, collapseRead: false), now: testNow, showRead: true)
        let snapshots = Dictionary(state.changeRequests.map { ($0.key, $0) }, uniquingKeysWith: { first, _ in first })
        #expect(!narrowed.groups.isEmpty)
        #expect(narrowed.groups.count == picked.count)
        #expect(narrowed.groups.allSatisfy { snapshots[$0.changeRequest].map { picked.keys.contains(AuthorKey($0)) } == true })
        #expect(InboxFilter(authors: picked.keys).isNarrowed)

        // A second author adds theirs.
        let second = try #require(options.dropFirst().first)
        let both = InboxQuery.run(state: state, filter: InboxFilter(authors: picked.keys.union(second.keys), collapseRead: false), now: testNow, showRead: true)
        #expect(both.groups.count == picked.count + second.count)
    }

    @Test func reviewsShowOnlyTheSelectedAuthorsAndKeepOfferingTheRest() async throws {
        let model = await makeModel()
        let options = model.reviewAuthorOptions
        #expect(options.count > 1, "several authors to review")
        let picked = try #require(options.first)
        model.reviewFilter.authors = picked.keys
        #expect(model.reviewQueue.all.count == picked.count)
        #expect(model.reviewQueue.all.allSatisfy { picked.keys.contains(AuthorKey($0.snapshot)) })
        // The row still offers everyone, so more authors can be added.
        #expect(model.reviewAuthorOptions == options)
    }

    @Test func theInboxReviewsFilterUsesTheSameAuthors() async throws {
        let model = await makeModel()
        model.inboxFilter.scope = .reviewing
        let options = model.inboxAuthorOptions
        let picked = try #require(options.first)
        model.inboxFilter.authors = picked.keys
        #expect(model.inboxReviewQueue.all.allSatisfy { picked.keys.contains(AuthorKey($0.snapshot)) })
        #expect(model.inboxAuthorOptions == options)
    }

    @Test func selectedSummaryNamesTheFirstTwo() {
        func option(_ name: String) -> AuthorOption {
            AuthorOption(keys: [AuthorKey(kind: .github, host: "github.com", remoteID: name)],
                         person: Person(remoteID: name, username: name.lowercased(), displayName: "\(name) Example"), count: 1, isYou: false)
        }
        #expect(AuthorFilterRow.selectedSummary([option("Mona")]) == "Mona")
        #expect(AuthorFilterRow.selectedSummary([option("Mona"), option("Sam")]) == "Mona and Sam")
        #expect(AuthorFilterRow.selectedSummary([option("Mona"), option("Sam"), option("Ana"), option("Lee")]) == "Mona, Sam and 2 more")
    }
}
