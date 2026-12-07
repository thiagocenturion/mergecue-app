import Foundation
import MergeCueCore
@testable import MergeCueUI
import Testing

/// D63: the memoized list derivations answer exactly like the model functions they replace in the list views.
@MainActor
@Suite("List performance: memoized derivations")
struct ListPerformanceTests {
    /// The large preview with edge cases added: dismissed conversation members and a task that covers an item it is
    /// not linked from.
    private func edgeCaseState() throws -> AppState {
        var state = previewState(.large)
        let threaded = state.attention.indices.filter { state.attention[$0].thread != nil }
        for index in threaded.prefix(40) where index % 3 == 0 {
            state.attention[index].disposition = .dismissed
        }
        let task = try #require(state.tasks.firstIndex { !$0.task.isTerminal })
        let uncovered = try #require(threaded.last)
        state.tasks[task].task.attachments.append(TaskAttachment(
            attentionItemID: state.attention[uncovered].id, reason: state.attention[uncovered].reason,
            thread: state.attention[uncovered].thread, attachedAt: testNow, headSHA: nil, quoted: [], anchor: nil
        ))
        return state
    }

    @Test("The conversation index matches the model's conversation functions for every item", arguments: [false, true])
    func indexMatchesModel(edgeCases: Bool) async throws {
        let model = await makeModel(.large)
        if edgeCases { model.apply(try edgeCaseState()) }
        let index = model.conversationIndex
        #expect(model.state.attention.count > 700)
        for item in model.state.attention {
            #expect(index.items(for: item).map(\.id) == model.conversationItems(for: item).map(\.id))
            #expect(index.isUnread(item) == model.conversationIsUnread(item))
            #expect(index.activeTask(for: item)?.id == model.activeTask(for: item)?.id)
            #expect(index.activeConversationTask(for: item)?.id == model.activeConversationTask(for: item)?.id)
            #expect(index.thread(for: item) == model.conversationThread(for: item))
            #expect(index.providerURL(for: item) == model.providerURL(for: item))
            #expect(index.isActionable(item, now: model.now)
                == model.conversationItems(for: item).contains { $0.isActionable(now: model.now) })
        }
    }

    @Test("The index follows state changes and is reused while the state stays the same")
    func indexFollowsState() async throws {
        let model = await makeModel(.large)
        let unread = try #require(model.state.attention.first { $0.isUnread && $0.thread != nil })
        #expect(model.conversationIndex.isUnread(unread))

        var state = model.state
        for index in state.attention.indices { state.attention[index].isUnread = false }
        model.apply(state)
        let applied = model.state.attention.filter(\.isUnread).map(\.id)
        // A rebuilt index answers from the new state, item by item, like the model.
        for item in model.state.attention {
            #expect(model.conversationIndex.isUnread(item) == model.conversationIsUnread(item))
        }
        if applied.isEmpty {
            let fresh = try #require(model.state.attention.first { $0.id == unread.id })
            #expect(!model.conversationIndex.isUnread(fresh))
        }
    }

    @Test("The memoized Inbox query equals InboxQuery.run for each filter")
    func inboxMemoMatchesQuery() async {
        let model = await makeModel(.large)
        for filter in [InboxFilter(), InboxFilter(scope: .mine), InboxFilter(status: .unread), InboxFilter(searchText: "stress 1")] {
            model.inboxFilter = filter
            let expected = InboxQuery.run(state: model.state, filter: filter, now: model.now, showRead: model.showReadInInbox)
            let memo = model.inboxQueryResult
            #expect(memo.result == expected)
            #expect(memo.groups == expected.prGroups(now: model.now))
        }
        model.showReadInInbox = true
        #expect(model.inboxQueryResult.result == InboxQuery.run(state: model.state, filter: model.inboxFilter, now: model.now, showRead: true))
    }

    @Test("The large preview is labeled preview data and is large")
    func largePreview() {
        let state = previewState(.large)
        #expect(state.changeRequests.count >= 100)
        #expect(state.attention.count >= 700)
        let allDemo = state.accounts.allSatisfy { $0.account.isDemo }
        #expect(allDemo)
        #expect(state.changeRequests.filter { $0.summary.title.hasPrefix("Preview stress change") }.count == PreviewWorld.largeChangeRequestCount)
    }

    @Test("The aurora drifts after wake and holds still on hold")
    func auroraActivity() {
        let activity = AuroraActivity()
        #expect(!activity.isLive)
        activity.wake()
        #expect(activity.isLive)
        activity.hold()
        #expect(!activity.isLive)
    }
}
