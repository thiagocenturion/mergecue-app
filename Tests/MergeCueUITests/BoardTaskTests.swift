import Foundation
import MergeCueCore
import Testing
@testable import MergeCueUI

/// Tasks and failing checks on the board (D78).
@MainActor
struct BoardTaskTests {
    @Test func openTasksSkipFinishedOnesAndPutTheLatestFirst() async throws {
        let model = await makeModel()
        let key = try #require(model.state.tasks.first { !$0.task.isTerminal }?.task.origin.changeRequest)
        let open = model.openTasks(for: key)
        #expect(!open.isEmpty)
        #expect(open.allSatisfy { !$0.task.isTerminal })
        #expect(open.map(\.task.updatedAt) == open.map(\.task.updatedAt).sorted(by: >))
    }

    @Test func failingChecksAreAButtonOnlyOnYourOwnOpenPullRequests() async throws {
        let model = await makeModel()
        let failing = model.state.changeRequests.filter { $0.summary.state == .open && $0.aggregateCheckState == .failing }
        let mine = failing.filter { model.isOwnChangeRequest($0.key) }
        #expect(!mine.isEmpty)
        for snapshot in failing {
            #expect((model.failingChecksAction(snapshot.key) != nil) == model.isOwnChangeRequest(snapshot.key))
        }
        let passing = try #require(model.state.changeRequests.first { $0.aggregateCheckState == .passing && model.isOwnChangeRequest($0.key) })
        #expect(model.failingChecksAction(passing.key) == nil)
    }

    @Test func theButtonOpensTheCITaskAlreadyOnIt() async throws {
        let model = await makeModel()
        let record = try #require(model.state.tasks.first {
            $0.task.type == .investigateCI && !$0.task.isTerminal && model.snapshot($0.task.origin.changeRequest)?.aggregateCheckState == .failing
                && model.isOwnChangeRequest($0.task.origin.changeRequest)
        })
        let key = record.task.origin.changeRequest
        #expect(model.failingChecksAction(key) == .openTask(record.id))
        await model.fixFailingChecks(key)
        #expect(model.screen == .tasks)
        #expect(model.selectedTaskID == record.id)
    }

    @Test func withoutATaskTheButtonCreatesOneLikeTheInbox() async throws {
        let model = await makeModel()
        // A failing pull request of yours whose CI-failed item has no task yet (GitLab !42 in the preview).
        let snapshot = try #require(model.state.changeRequests.first {
            if case .createTask? = model.failingChecksAction($0.key) { true } else { false }
        })
        guard case .createTask(let attentionID)? = model.failingChecksAction(snapshot.key) else { return }
        let before = model.state.tasks.count
        await model.fixFailingChecks(snapshot.key)
        #expect(model.state.tasks.count == before + 1)
        let created = try #require(model.state.tasks.first { $0.task.origin.attentionItemID == attentionID })
        #expect(created.task.type == .investigateCI)
        #expect(model.screen == .tasks)
        #expect(model.selectedTaskID == created.id)
        // From now on the button opens that task.
        #expect(model.failingChecksAction(snapshot.key) == .openTask(created.id))
    }
}
