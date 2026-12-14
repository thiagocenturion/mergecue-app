import Foundation
import MergeCueCore
import Testing
@testable import MergeCueUI

/// The pull request board (D74): stacks found from branches, the owner's groups and order, persistence.
@MainActor
struct BoardTests {
    // MARK: Stacks

    private func snapshot(_ number: Int, source: String, target: String = "main", repo: String = "acme/api",
                          state: ChangeRequestState = .open, fork: Bool = false, created: Int = 0) -> ChangeRequestSnapshot {
        let account = AccountKey(kind: .github, host: "github.com", remoteUserID: "1")
        let repoKey = RepoKey(account: account, remoteRepoID: repo)
        let repository = Repository(key: repoKey, namespacePath: "acme", name: repo, fullPath: repo,
                                    webURL: URL(string: "https://github.com/\(repo)")!, cloneURLs: [], isPrivate: true)
        let summary = ChangeRequestSummary(
            key: ChangeRequestKey(repo: repoKey, remoteID: "\(repo)#\(number)", number: number), repository: repository,
            title: "PR \(number)", author: Person(remoteID: "1", username: "mona"), state: state,
            sourceBranch: source, targetBranch: target, createdAt: Date(timeIntervalSince1970: Double(created)),
            updatedAt: Date(timeIntervalSince1970: Double(created)), webURL: URL(string: "https://github.com/\(repo)/pull/\(number)")!
        )
        return ChangeRequestSnapshot(summary: summary, source: fork ? SourceRepositoryInfo(fullPath: "fork/\(repo)", isFork: true) : nil,
                                     fetchedAt: Date(timeIntervalSince1970: 0))
    }

    @Test func aChainOfBranchesIsOneStackFromTheTopDown() throws {
        let a = snapshot(1, source: "a")
        let b = snapshot(2, source: "b", target: "a")
        let c = snapshot(3, source: "c", target: "b")
        let lone = snapshot(4, source: "d")
        let stacks = StackDetector.detect([c, lone, a, b])
        let stack = try #require(stacks.first)
        #expect(stacks.count == 1)
        #expect(stack.ids == [c.id, b.id, a.id])
        #expect(stack.trunk == "main")
        #expect(stack.rootID == a.id)
        #expect(stack.height == 3)
        #expect(stack.nodes.map(\.parentID) == [b.id, a.id, nil])
    }

    @Test func branchesOnTheSameBaseAreListedAboveIt() throws {
        let base = snapshot(1, source: "base")
        let left = snapshot(2, source: "left", target: "base", created: 1)
        let right = snapshot(3, source: "right", target: "base", created: 2)
        let stack = try #require(StackDetector.detect([base, left, right]).first)
        #expect(stack.ids.last == base.id)
        #expect(Set(stack.ids.prefix(2)) == [left.id, right.id])
        #expect(stack.nodes.allSatisfy { $0.id == base.id || $0.parentID == base.id })
    }

    @Test func otherRepositoriesForksMergedAndAmbiguousBranchesDontStack() {
        // Same branch names in another repository.
        #expect(StackDetector.detect([snapshot(1, source: "a"), snapshot(2, source: "b", target: "a", repo: "acme/web")]).isEmpty)
        // A fork's branch says nothing about the base repository's.
        #expect(StackDetector.detect([snapshot(1, source: "a"), snapshot(2, source: "b", target: "a", fork: true)]).isEmpty)
        // A merged base.
        #expect(StackDetector.detect([snapshot(1, source: "a", state: .merged), snapshot(2, source: "b", target: "a")]).isEmpty)
        // Two open change requests propose the same branch.
        #expect(StackDetector.detect([snapshot(1, source: "a"), snapshot(5, source: "a"), snapshot(2, source: "b", target: "a")]).isEmpty)
    }

    @Test func branchesThatTargetEachOtherStillEndUpInOneStack() throws {
        let stack = try #require(StackDetector.detect([snapshot(1, source: "a", target: "b"), snapshot(2, source: "b", target: "a")]).first)
        #expect(stack.nodes.count == 2)
    }

    // MARK: Arrangement

    @Test func stacksBecomeOneCardInTheMostUrgentSection() throws {
        let a = snapshot(1, source: "a")
        let b = snapshot(2, source: "b", target: "a")
        let lone = snapshot(3, source: "x")
        let sections = BoardArrangement.arrange(
            sections: [BoardAutoSection(id: "first", title: "First", ids: [b.id, lone.id]),
                       BoardAutoSection(id: "second", title: "Second", ids: [a.id])],
            snapshots: [a, b, lone], layout: BoardLayout()
        )
        #expect(sections.map(\.id) == ["auto:first"])
        #expect(sections[0].tiles.map(\.id) == [a.id, lone.id])
        #expect(sections[0].tiles[0].members == [b.id, a.id])
    }

    @Test func groupsComeFirstAndTakeTheirCardsInTheOwnersOrder() {
        let ids = (1...4).map { snapshot($0, source: "b\($0)") }
        var layout = BoardLayout()
        let group = layout.addGroup(named: "  Refunds  ", with: [ids[2].id], id: "g1")
        layout.move([ids[0].id], to: .group(group), before: [ids[2].id])
        let sections = BoardArrangement.arrange(sections: [BoardAutoSection(id: "all", title: "", ids: ids.map(\.id))],
                                                snapshots: ids, layout: layout)
        #expect(sections.map(\.id) == ["group:g1", "auto:all"])
        #expect(sections[0].group?.name == "Refunds")
        #expect(sections[0].ids == [ids[0].id, ids[2].id])
        #expect(sections[1].ids == [ids[1].id, ids[3].id])
    }

    @Test func emptyGroupsStayAsDropTargets() {
        var layout = BoardLayout()
        layout.addGroup(named: "", id: "g1")
        let sections = BoardArrangement.arrange(sections: [], snapshots: [], layout: layout)
        #expect(sections.count == 1)
        #expect(sections[0].group?.name == "New group")
        #expect(sections[0].tiles.isEmpty)
    }

    @Test func rankedCardsKeepTheOwnersOrderAndNewOnesTheirDefaultPlace() {
        // Ranked: c before a. "new" was never dragged and keeps its default place at the top.
        let order = BoardArrangement.applyRanking(["new", "a", "b", "c"]) { ["c": 0, "a": 1][$0] }
        #expect(order == ["new", "c", "b", "a"])
    }

    @Test func movingOutsideGroupsRanksTheShownOrderAndKeepsHiddenOnes() {
        var layout = BoardLayout(ranking: ["hidden"])
        layout.move(["c"], to: .loose, before: ["a"], looseOrder: ["a", "b", "c"])
        #expect(layout.ranking == ["c", "a", "b", "hidden"])
        layout.move(["a"], to: .loose, looseOrder: ["c", "a", "b"])
        #expect(layout.ranking == ["c", "b", "a", "hidden"])
    }

    @Test func aStackMovesAsOneCardAndLeavesItsGroup() {
        var layout = BoardLayout()
        let group = layout.addGroup(named: "Stack", with: ["top", "bottom"], id: "g1")
        layout.move(["top", "bottom"], to: .loose, looseOrder: ["x"])
        #expect(layout.groups.first { $0.id == group }?.members == [])
        #expect(layout.ranking == ["x", "top", "bottom"])
        // A card can't be dropped in front of itself.
        layout.move(["top", "bottom"], to: .loose, before: ["bottom"], looseOrder: ["x", "top", "bottom"])
        #expect(layout.ranking == ["x", "top", "bottom"])
    }

    @Test func groupsRenameRecolourReorderAndDelete() {
        var layout = BoardLayout()
        layout.addGroup(named: "One", with: ["a"], id: "1")
        layout.addGroup(named: "Two", id: "2")
        #expect(layout.groups.map(\.color) == [.blue, .violet])
        layout.renameGroup("1", to: String(repeating: "x", count: 100))
        #expect(layout.groups[0].name.count == BoardLayout.maxNameLength)
        layout.recolorGroup("1", .rose)
        layout.moveGroup("2", before: "1")
        #expect(layout.groups.map(\.id) == ["2", "1"])
        layout.shiftGroup("2", by: 1)
        #expect(layout.groups.map(\.id) == ["1", "2"])
        layout.deleteGroup("1")
        #expect(layout.groups.map(\.id) == ["2"])
        #expect(layout.groupID(of: "a") == nil)
    }

    @Test func pruningForgetsUnknownIds() {
        var layout = BoardLayout(groups: [BoardGroup(id: "g", name: "G", color: .blue, members: ["a", "gone"])], ranking: ["gone", "b"])
        layout.prune(keeping: ["a", "b"])
        #expect(layout.groups[0].members == ["a"])
        #expect(layout.ranking == ["b"])
    }

    // MARK: The app's boards

    @Test func gridIsTheDefaultAndTheChoiceIsSavedPerScreen() async {
        let store = PreferenceStore.inMemory()
        var environment = EnvironmentRecorder().environment
        environment.preferences = store
        let model = AppModel(backend: MergeCuePreview.makeBackend(variant: .standard, now: testNow), environment: environment)
        #expect(model.viewMode(.reviews) == .grid)
        #expect(model.viewMode(.pullRequests) == .grid)
        model.setViewMode(.list, for: .reviews)
        model.updateBoard(.pullRequests) { $0.addGroup(named: "Refunds", id: "g") }
        let reopened = AppModel(backend: MergeCuePreview.makeBackend(variant: .standard, now: testNow), environment: environment)
        #expect(reopened.viewMode(.reviews) == .list)
        #expect(reopened.viewMode(.pullRequests) == .grid)
        #expect(reopened.boardLayout(.pullRequests).groups.map(\.name) == ["Refunds"])
        model.setViewMode(.grid, for: .reviews)
        #expect(store.load(UIPreferenceKeys.pullRequestViewModes) == nil)
    }

    @Test func previewBoardsShowTheStackedPullRequests() async throws {
        let model = await makeModel()
        let mine = model.changeRequestBoard
        let stack = try #require(mine.sections.flatMap(\.tiles).first { $0.stack != nil })
        #expect(stack.members.compactMap { mine.snapshots[$0]?.summary.key.number } == [66, 63, 42])
        let reviews = model.reviewBoard
        let reviewStack = try #require(reviews.sections.flatMap(\.tiles).first { $0.stack != nil })
        #expect(reviewStack.members.compactMap { reviews.snapshots[$0]?.summary.key.number } == [325, 322])
        // !325 is to review, !322 changes requested: the stack sits in the more urgent lane.
        #expect(reviews.section(ofTile: reviewStack.id)?.id == "auto:\(ReviewLane.toReview.rawValue)")
    }

    @Test func movingACardIntoAGroupAndBackOnTheAppBoard() async throws {
        let model = await makeModel()
        let board = model.changeRequestBoard
        let tile = try #require(board.sections.last?.tiles.last)
        let group = model.addBoardGroup(.pullRequests, named: "Payments", with: tile)
        #expect(model.changeRequestBoard.sections.first?.group?.id == group)
        #expect(model.changeRequestBoard.sections.first?.tiles.map(\.id) == [tile.id])
        model.moveBoardTile(tile, to: .loose, before: board.sections.last?.tiles.first, in: .pullRequests)
        #expect(model.changeRequestBoard.sections.first?.tiles.isEmpty == true)
        #expect(model.changeRequestBoard.sections.last?.tiles.first?.id == tile.id)
    }

    @Test func arrowKeysFollowTheBoardAndSkipCollapsedSections() async throws {
        let model = await makeModel()
        model.screen = .reviews
        let board = model.reviewBoard
        let first = try #require(board.sections.first)
        #expect(model.boardKeyboardOrder(.reviews).first == first.ids.first)
        model.toggleBoardSection(first, in: .reviews)
        #expect(!model.boardKeyboardOrder(.reviews).contains { first.ids.contains($0) })
        model.moveBoardSelection(.reviews, by: 1)
        #expect(model.selectedChangeRequestID == model.boardKeyboardOrder(.reviews).first)
    }
}

/// The board is derived on every change (D74): it stays cheap on the large preview and shows every change request
/// exactly once.
@MainActor
struct BoardPerformanceTests {
    @Test func largeBoardsPlaceEveryChangeRequestOnceAndQuickly() async throws {
        let model = await makeModel(.large)
        model.changeRequestFilter.includeClosed = true
        let clock = ContinuousClock()
        var boards: [BoardContent] = []
        let elapsed = clock.measure {
            for _ in 0..<10 { boards = [model.changeRequestBoard, model.reviewBoard] }
        }
        for board in boards {
            let ids = board.orderedIDs
            #expect(Set(ids).count == ids.count)
            #expect(Set(ids) == Set(board.snapshots.keys))
        }
        // Ten rounds of both boards; generous for debug builds and busy CI machines.
        #expect(elapsed < .seconds(2))
    }
}
