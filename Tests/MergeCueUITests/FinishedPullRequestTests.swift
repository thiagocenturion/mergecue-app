import Foundation
import MergeCueCore
import Testing
@testable import MergeCueUI

/// Merged and closed pull requests on the Pull requests board (D81): "Recently merged and closed" for a window,
/// then "Archived"; archive, keep and restore are local choices.
@MainActor
struct FinishedPullRequestTests {
    private let day: TimeInterval = 86_400

    private func pr(_ number: Int, _ state: ChangeRequestState, daysAgo: Double, account: AccountKey) -> ChangeRequestSnapshot {
        let repoKey = RepoKey(account: account, remoteRepoID: "acme/finished")
        let repository = Repository(key: repoKey, namespacePath: "acme", name: "finished", fullPath: "acme/finished",
                                    webURL: URL(string: "https://example.test/acme/finished")!, cloneURLs: [], isPrivate: true)
        let updated = testNow.addingTimeInterval(-daysAgo * day)
        let summary = ChangeRequestSummary(
            key: ChangeRequestKey(repo: repoKey, remoteID: "finished#\(number)", number: number), repository: repository,
            title: "Finished \(number)", author: Person(remoteID: account.remoteUserID, username: "me"), state: state,
            sourceBranch: "feature/\(number)", targetBranch: "main", createdAt: updated.addingTimeInterval(-day), updatedAt: updated,
            webURL: URL(string: "https://example.test/acme/finished/\(number)")!, involvement: [.authored]
        )
        return ChangeRequestSnapshot(summary: summary, fetchedAt: updated)
    }

    /// The standard preview plus: #901 merged 2 days ago, #902 closed 10 days ago, #903 open.
    private func makeBoard() async throws -> (AppModel, recent: ChangeRequestSnapshot, old: ChangeRequestSnapshot) {
        let model = await makeModel()
        let account = try #require(model.state.accounts.first { $0.kind == .github }).id
        let recent = pr(901, .merged, daysAgo: 2, account: account)
        let old = pr(902, .closed, daysAgo: 10, account: account)
        var state = model.state
        state.changeRequests += [recent, old, pr(903, .open, daysAgo: 1, account: account)]
        model.apply(state)
        return (model, recent, old)
    }

    /// The board block holding `id`: "closed" (recent), "archived", "open", or a group's id.
    private func section(_ model: AppModel, holding id: String) -> String? {
        guard let section = model.changeRequestBoard.sections.first(where: { $0.ids.contains(id) }) else { return nil }
        switch section.kind {
        case .auto(let auto): return auto.id
        case .group(let group): return group.id
        }
    }

    @Test func recentShowsThenOlderOnesAreArchivedAndShownOnRequest() async throws {
        let (model, recent, old) = try await makeBoard()
        #expect(section(model, holding: recent.id) == "closed")
        #expect(section(model, holding: old.id) == nil, "finished more than 7 days ago: hidden")
        #expect(!model.changeRequestBoard.sections.contains { $0.autoID == "archived" })

        model.changeRequestFilter.includeArchived = true
        #expect(section(model, holding: old.id) == "archived")
        #expect(section(model, holding: recent.id) == "closed")
        let board = model.changeRequestBoard
        #expect(Set(board.orderedIDs) == Set(board.snapshots.keys))
    }

    @Test func archiveKeepAndRestore() async throws {
        let (model, recent, old) = try await makeBoard()
        model.archivePullRequests([recent.id])
        #expect(section(model, holding: recent.id) == nil)
        #expect(model.isPullRequestArchived(recent))

        // Restoring one that finished before the window keeps it on the board.
        model.restorePullRequest(old.key)
        #expect(model.finishedPullRequests.kept.contains(old.id))
        #expect(section(model, holding: old.id) == "closed")
        model.setPullRequestKept(old.key, false)
        #expect(section(model, holding: old.id) == nil)

        // A longer window brings it back by itself.
        model.setFinishedWindow(.month)
        #expect(section(model, holding: old.id) == "closed")
    }

    @Test func aGroupKeepsItsFinishedPullRequests() async throws {
        let (model, _, old) = try await makeBoard()
        let tile = BoardTile(id: old.id, members: [old.id], stack: nil)
        let group = model.addBoardGroup(.pullRequests, named: "Release", with: tile)
        #expect(!model.isPullRequestArchived(old))
        #expect(section(model, holding: old.id) == group)
        // Archiving still wins.
        model.archivePullRequests([old.id])
        #expect(model.isPullRequestArchived(old))
    }

    @Test func choicesAreForgottenWhenReopenedAndSurviveARelaunch() async throws {
        let (model, recent, old) = try await makeBoard()
        model.archivePullRequests([recent.id])
        model.setPullRequestKept(old.key, true)
        model.setFinishedWindow(.threeDays)

        var state = model.state
        let index = try #require(state.changeRequests.firstIndex { $0.id == recent.id })
        state.changeRequests[index].summary.state = .open
        model.apply(state)
        #expect(model.finishedPullRequests.archived[recent.id] == nil)
        #expect(model.finishedPullRequests.kept == [old.id])

        let data = try JSONEncoder().encode(model.finishedPullRequests)
        let decoded = try JSONDecoder().decode(FinishedPullRequests.self, from: data)
        #expect(decoded == model.finishedPullRequests)
        #expect(try JSONDecoder().decode(FinishedPullRequests.self, from: Data("{}".utf8)) == FinishedPullRequests())
    }

    @Test func anOpenPullRequestAsksFirstThenStopsSyncing() async throws {
        let (model, recent, _) = try await makeBoard()
        // One the preview backend itself holds (so it survives the backend sending its state back), not in a stack
        // (a stack keeps its members together while Archived is shown).
        let open = try #require(previewState().changeRequests.first { snapshot in
            snapshot.summary.state == .open && model.changeRequestBoard.sections.contains { section in
                section.autoID == "open" && section.tiles.contains { $0.stack == nil && $0.id == snapshot.id }
            }
        })
        #expect(section(model, holding: open.id) == "open")

        // Merged and closed ones archive at once; an open one waits for the confirmation (D89).
        model.requestArchive([recent.id])
        #expect(model.pendingArchive == nil)
        model.requestArchive([open.id])
        #expect(model.pendingArchive == [open.id])
        #expect(section(model, holding: open.id) == "open")

        model.pendingArchive = nil
        model.archivePullRequests([open.id])
        #expect(model.isPullRequestArchived(open))
        #expect(section(model, holding: open.id) == nil)
        #expect(model.finishedPullRequests.syncPaused == [open.id])
        try await waitUntil { model.state.trackingPreferences.archivedChangeRequests == [open.id] }

        // It stays archived across loads while open, and shows in Archived on request.
        model.apply(model.state)
        #expect(model.isPullRequestArchived(open))
        model.changeRequestFilter.includeArchived = true
        #expect(section(model, holding: open.id) == "archived")

        model.restorePullRequest(open.key)
        #expect(section(model, holding: open.id) == "open")
        #expect(!model.finishedPullRequests.kept.contains(open.id))
        try await waitUntil { model.state.trackingPreferences.archivedChangeRequests.isEmpty }
    }

    @Test func theArchiveButtonAlsoUnarchivesAndTheQuestionCanBeTurnedOff() async throws {
        let (model, recent, _) = try await makeBoard()
        let open = try #require(model.state.changeRequests.first { $0.key.number == 903 })
        model.changeRequestFilter.includeArchived = true

        // The same button archives and unarchives (D91), merged or open.
        model.toggleArchived(recent)
        #expect(model.isPullRequestArchived(recent))
        model.toggleArchived(recent)
        #expect(!model.isPullRequestArchived(recent))
        #expect(section(model, holding: recent.id) == "closed")

        // "Don't ask again": an open one archives at once, and unarchives with the same button.
        model.toggleArchived(open)
        #expect(model.pendingArchive == [open.id])
        model.pendingArchive = nil
        model.finishedPullRequests.asksBeforeArchivingOpen = false
        model.toggleArchived(open)
        #expect(model.pendingArchive == nil)
        #expect(model.isPullRequestArchived(open))
        #expect(model.finishedPullRequests.syncPaused.contains(open.id))
        model.toggleArchived(open)
        #expect(!model.isPullRequestArchived(open))
        #expect(model.finishedPullRequests.syncPaused.isEmpty)

        // The choice persists, and older saved choices keep asking.
        let data = try JSONEncoder().encode(model.finishedPullRequests)
        #expect(try !JSONDecoder().decode(FinishedPullRequests.self, from: data).asksBeforeArchivingOpen)
        #expect(try JSONDecoder().decode(FinishedPullRequests.self, from: Data(#"{"window":"7d"}"#.utf8)).asksBeforeArchivingOpen)
    }

    @Test func theArchiveBannerUndoesTheArchive() async throws {
        let (model, recent, old) = try await makeBoard()
        let open = try #require(model.state.changeRequests.first { $0.key.number == 903 })
        model.setPullRequestKept(old.key, true)
        model.archivePullRequests([recent.id, old.id, open.id])
        #expect(model.finishedPullRequests.syncPaused == [open.id])

        // The banner offers Undo (D92): all three are back where they were, the kept one kept again, and Sync may
        // read the open one again.
        let banner = try #require(model.banners.last)
        #expect(banner.action?.title == "Undo")
        model.performBannerAction(banner)
        #expect(!model.banners.contains { $0.id == banner.id })
        #expect(section(model, holding: recent.id) == "closed")
        #expect(section(model, holding: old.id) == "closed")
        #expect(section(model, holding: open.id) == "open")
        #expect(model.finishedPullRequests.kept == [old.id])
        #expect(model.finishedPullRequests.archived.isEmpty && model.finishedPullRequests.syncPaused.isEmpty)
    }

    @Test func commandZUndoesAndRedoesAnArchive() async throws {
        let (model, recent, old) = try await makeBoard()
        model.undoManager.groupsByEvent = false
        let open = try #require(model.state.changeRequests.first { $0.key.number == 903 })
        model.setPullRequestKept(old.key, true)
        model.archivePullRequests([recent.id, old.id, open.id])
        #expect(model.undoManager.canUndo)
        #expect(model.undoManager.undoActionName == "Archive")

        // ⌘Z (D93): back where they were, the kept one kept, the open one synced again.
        model.undoManager.undo()
        #expect(section(model, holding: recent.id) == "closed")
        #expect(section(model, holding: open.id) == "open")
        #expect(model.finishedPullRequests.kept == [old.id])
        #expect(model.finishedPullRequests.syncPaused.isEmpty)
        #expect(model.undoManager.canRedo)

        // ⌘⇧Z archives them again, and ⌘Z takes that back too.
        model.undoManager.redo()
        #expect(model.isPullRequestArchived(recent) && model.isPullRequestArchived(open))
        #expect(model.finishedPullRequests.syncPaused == [open.id])
        model.undoManager.undo()
        #expect(!model.isPullRequestArchived(open))

        // The banner's Undo of an archive ⌘Z already took back does nothing more.
        let first = try #require(model.banners.last)
        model.performBannerAction(first)
        #expect(!model.isPullRequestArchived(recent))

        // The banner's Undo withdraws that archive's ⌘Z.
        model.archivePullRequests([recent.id])
        let banner = try #require(model.banners.last)
        model.performBannerAction(banner)
        #expect(!model.isPullRequestArchived(recent))
        #expect(model.undoManager.undoActionName != "Archive" || !model.undoManager.canUndo)
    }

    @Test func commandZUndoesAndRedoesAnUnarchive() async throws {
        let (model, _, old) = try await makeBoard()
        model.undoManager.groupsByEvent = false
        let open = try #require(model.state.changeRequests.first { $0.key.number == 903 })
        model.archivePullRequests([open.id])
        model.changeRequestFilter.includeArchived = true

        // Unarchiving an open one (D94): ⌘Z archives it again (and it stops syncing again), ⌘⇧Z unarchives it.
        model.toggleArchived(open)
        #expect(!model.isPullRequestArchived(open))
        #expect(model.undoManager.undoActionName == "Unarchive")
        model.undoManager.undo()
        #expect(model.isPullRequestArchived(open))
        #expect(model.finishedPullRequests.syncPaused == [open.id])
        #expect(model.undoManager.redoActionName == "Unarchive")
        model.undoManager.redo()
        #expect(!model.isPullRequestArchived(open))
        #expect(model.finishedPullRequests.syncPaused.isEmpty)

        // One hidden because it finished long ago comes back kept; ⌘Z hides it again exactly as it was (not kept,
        // not archived by hand).
        let before = model.finishedPullRequests.entries([old.id])
        model.toggleArchived(old)
        #expect(model.finishedPullRequests.kept.contains(old.id))
        model.undoManager.undo()
        #expect(model.isPullRequestArchived(old))
        #expect(model.finishedPullRequests.entries([old.id]) == before)
    }

    @Test func archivedOpenChoicesSurviveAndAreDroppedWhenGone() {
        var choices = FinishedPullRequests()
        choices.archive(["a", "b"], open: ["a"], now: testNow)
        let kept = choices.pruned(states: ["a": .open, "b": .merged])
        #expect(kept == choices)
        // "b" reopened shows again; "a" gone is forgotten.
        let pruned = choices.pruned(states: ["b": .open])
        #expect(pruned.archived.isEmpty && pruned.archivedOpen.isEmpty)
    }

    private func waitUntil(_ condition: @MainActor () -> Bool) async throws {
        // Time-based with a generous deadline: a fixed number of short sleeps runs out under a loaded parallel run.
        let clock = ContinuousClock()
        let end = clock.now + .seconds(30)
        while !condition(), clock.now < end { try await Task.sleep(for: .milliseconds(5)) }
        #expect(condition())
    }

    @Test func navigatingToAnArchivedPullRequestShowsTheArchive() async throws {
        let (model, _, old) = try await makeBoard()
        model.showChangeRequest(old.key)
        #expect(model.changeRequestFilter.includeArchived)
        #expect(model.selectedChangeRequestID == old.id)
    }
}
