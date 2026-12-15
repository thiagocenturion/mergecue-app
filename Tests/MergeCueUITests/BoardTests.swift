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
        #expect(layout.groups[0].color == .rose)
        layout.rows = [["group:1", "group:2"]]
        layout.setList("group:1", true)
        layout.deleteGroup("1")
        #expect(layout.groups.map(\.id) == ["2"])
        #expect(layout.groupID(of: "a") == nil)
        #expect(layout.rows == [["group:2"]])
        #expect(layout.listBlocks.isEmpty)
    }

    // MARK: Blocks (groups and sections in rows and columns)

    @Test func newBlocksTakeTheirDefaultPlaceAroundSavedRows() {
        let layout = BoardLayout(rows: [["auto:open"], ["group:a"]])
        // A new group goes before the first row holding one of the screen's sections; an unseen section at the end;
        // a saved block that isn't shown is skipped.
        #expect(layout.resolvedRows(blocks: ["group:a", "group:new", "auto:open", "auto:closed"])
            == [["group:new"], ["auto:open"], ["group:a"], ["auto:closed"]])
        #expect(BoardLayout().resolvedRows(blocks: ["group:a", "auto:open"]) == [["group:a"], ["auto:open"]])
    }

    @Test func blocksMoveAboveBelowAndBesideEachOther() {
        var layout = BoardLayout()
        let shown = [["group:a"], ["group:b"], ["auto:open"]]
        // The ungrouped section moves up between two groups.
        layout.moveBlock("auto:open", to: "group:b", edge: .above, shown: shown)
        #expect(layout.rows == [["group:a"], ["auto:open"], ["group:b"]])
        // A group moves beside another as a column, on either side.
        layout.moveBlock("group:b", to: "group:a", edge: .trailing, shown: layout.rows)
        #expect(layout.rows == [["group:a", "group:b"], ["auto:open"]])
        layout.moveBlock("auto:open", to: "group:a", edge: .leading, shown: layout.rows)
        #expect(layout.rows == [["auto:open", "group:a", "group:b"]])
        // Out of the row again, below it.
        layout.moveBlock("group:a", to: "group:b", edge: .below, shown: layout.rows)
        #expect(layout.rows == [["auto:open", "group:b"], ["group:a"]])
        // Onto itself: nothing changes.
        layout.moveBlock("group:a", to: "group:a", edge: .above, shown: layout.rows)
        #expect(layout.rows == [["auto:open", "group:b"], ["group:a"]])
    }

    @Test func hiddenBlocksKeepTheirPlaceThroughAMove() {
        var layout = BoardLayout(rows: [["auto:to_review"], ["auto:ai_reviewing"], ["auto:changes_requested"], ["group:g"]])
        // "AI reviewing" has nothing in it right now, so it isn't shown.
        layout.moveBlock("group:g", to: "auto:to_review", edge: .above,
                         shown: [["auto:to_review"], ["auto:changes_requested"], ["group:g"]])
        #expect(layout.rows == [["group:g"], ["auto:to_review"], ["auto:ai_reviewing"], ["auto:changes_requested"]])
    }

    @Test func blocksShiftByMenuForTheKeyboard() {
        var layout = BoardLayout()
        let shown = [["group:a", "group:b"], ["auto:open"]]
        #expect(!layout.canShift("group:a", .left, shown: shown))
        #expect(layout.canShift("group:a", .up, shown: shown))
        layout.shiftBlock("group:a", .right, shown: shown)
        #expect(layout.rows == [["group:b", "group:a"], ["auto:open"]])
        // Up out of a shared row: its own row just above.
        layout.shiftBlock("group:a", .up, shown: layout.rows)
        #expect(layout.rows == [["group:a"], ["group:b"], ["auto:open"]])
        // Down past the next row.
        layout.shiftBlock("group:a", .down, shown: layout.rows)
        #expect(layout.rows == [["group:b"], ["group:a"], ["auto:open"]])
        #expect(!layout.canShift("auto:open", .down, shown: layout.rows))
    }

    @Test func layoutsSavedBeforeBlocksStillLoad() throws {
        let saved = #"{"groups":[{"color":"blue","id":"g","isCollapsed":false,"members":["a"],"name":"G"}],"ranking":["b"]}"#
        let layout = try JSONDecoder().decode(BoardLayout.self, from: Data(saved.utf8))
        #expect(layout.groups.map(\.name) == ["G"])
        #expect(layout.ranking == ["b"])
        #expect(layout.rows.isEmpty)
        #expect(layout.listBlocks.isEmpty)
        let roundTrip = try JSONDecoder().decode(BoardLayout.self, from: JSONEncoder().encode(BoardLayout(rows: [["group:g"]], listBlocks: ["group:g"])))
        #expect(roundTrip.rows == [["group:g"]])
        #expect(roundTrip.listBlocks == ["group:g"])
    }

    @Test func pruningForgetsDeletedGroupBlocks() {
        var layout = BoardLayout(groups: [BoardGroup(id: "g", name: "G", color: .blue)], rows: [["group:g", "group:gone"], ["auto:open"]],
                                 listBlocks: ["group:gone", "auto:open"])
        layout.prune(keeping: [])
        #expect(layout.rows == [["group:g"], ["auto:open"]])
        #expect(layout.listBlocks == ["auto:open"])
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
        let open = try #require(board.section(id: BoardBlock.auto("open")))
        let tile = try #require(open.tiles.last)
        let group = model.addBoardGroup(.pullRequests, named: "Payments", with: tile)
        #expect(model.changeRequestBoard.sections.first?.group?.id == group)
        #expect(model.changeRequestBoard.sections.first?.tiles.map(\.id) == [tile.id])
        model.moveBoardTile(tile, to: .loose, before: open.tiles.first, in: .pullRequests)
        #expect(model.changeRequestBoard.sections.first?.tiles.isEmpty == true)
        #expect(model.changeRequestBoard.section(id: BoardBlock.auto("open"))?.tiles.first?.id == tile.id)
    }

    @Test func theAppBoardFollowsTheOwnersRows() async throws {
        let model = await makeModel()
        let group = model.addBoardGroup(.pullRequests, named: "Refunds")
        // The preview's merged !312 is in "Recently merged and closed" (D81).
        let closed = BoardBlock.auto("closed")
        #expect(model.changeRequestBoard.rows == [[BoardBlock.group(group)], [BoardBlock.auto("open")], [closed]])
        model.moveBoardBlock(BoardBlock.auto("open"), to: BoardBlock.group(group), edge: .leading, in: .pullRequests)
        let board = model.changeRequestBoard
        #expect(board.rows == [[BoardBlock.auto("open"), BoardBlock.group(group)], [closed]])
        #expect(board.sections.map(\.id) == [BoardBlock.auto("open"), BoardBlock.group(group), closed])
        // The keyboard follows the rows too.
        #expect(model.boardKeyboardOrder(.pullRequests).first == board.sections.first?.ids.first)
        model.setBoardBlockList(BoardBlock.group(group), true, in: .pullRequests)
        #expect(model.isBoardBlockList(BoardBlock.group(group), in: .pullRequests))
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
        model.changeRequestFilter.includeArchived = true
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
