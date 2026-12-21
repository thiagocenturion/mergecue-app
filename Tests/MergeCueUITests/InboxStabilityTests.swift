import Foundation
import MergeCueCore
@testable import MergeCueUI
import Testing

/// Opening or acknowledging an inbox card (D62): reading never moves a card or changes which item represents its
/// conversation, and acknowledging a conversation updates every item at once, before the backend answers.
@Suite("Inbox order and conversation edits (D62)")
@MainActor
struct InboxStabilityTests {
    @Test func readingEveryItemKeepsTheInboxOrderAndRepresentatives() async throws {
        let state = previewState()
        var read = state
        for index in read.attention.indices { read.attention[index].isUnread = false }
        #expect(state.attention.contains { $0.isUnread }, "the preview has unread items to read")
        #expect(Self.layout(state) == Self.layout(read))
    }

    @Test func readingOneItemKeepsItsPlace() async throws {
        let state = previewState()
        let before = Self.layout(state)
        let unread = state.attention.filter(\.isUnread).map(\.id)
        #expect(before.contains { $0.count > 1 }, "a PR with several cards")
        #expect(!unread.isEmpty)
        // Opening any one card, wherever it sits, leaves every group as it was.
        for id in unread {
            var read = state
            for index in read.attention.indices where read.attention[index].id == id { read.attention[index].isUnread = false }
            #expect(Self.layout(read) == before, "reading \(id) moved a card")
        }
    }

    @Test func acknowledgingSeveralItemsShowsAtOnceAndSurvivesInterimReloads() async throws {
        let gated = GatedBackend(inner: MergeCuePreview.makeBackend(variant: .standard, now: testNow))
        let model = AppModel(backend: gated, environment: EnvironmentRecorder().environment)
        await model.reload()
        let members = model.state.attention.filter { $0.isActionable(now: model.now) }.prefix(3).map(\.id)
        #expect(members.count > 1, "several actionable items")

        let acknowledging = Task { await model.sendAttentionBatch(members.map { .acknowledge(attentionID: $0) }) }
        try await waitUntil { await gated.gate.waiting > 0 }
        // No command has finished yet, but the whole conversation already reads as done.
        for id in members {
            let current = try #require(model.attentionItem(id))
            #expect(!current.isActionable(now: model.now) && !current.isUnread)
        }
        // A reload in the middle (sync, the engine's change events) keeps the edits.
        await model.reload()
        #expect(members.allSatisfy { model.attentionItem($0).map { !$0.isActionable(now: model.now) } == true })

        await gated.gate.open()
        await acknowledging.value
        #expect(model.pendingAttentionEdits.isEmpty)
        #expect(members.allSatisfy { model.attentionItem($0).map { !$0.isActionable(now: model.now) && !$0.isUnread } == true })
    }

    @Test func aFailedCommandRestoresTheRealState() async throws {
        let model = await makeModel()
        let item = try #require(model.state.attention.first { $0.isActionable(now: model.now) })
        await model.sendAttentionBatch([.acknowledge(attentionID: "att_missing"), .acknowledge(attentionID: item.id)])
        #expect(model.pendingAttentionEdits.isEmpty)
        #expect(model.lastCommandError != nil, "the failure is reported")
        #expect(model.attentionItem(item.id)?.disposition == .acknowledged, "the other command still applied")
    }

    /// Card ids per PR group, in display order.
    private static func layout(_ state: AppState) -> [[String]] {
        InboxQuery.run(state: state, filter: InboxFilter(), now: testNow, showRead: true)
            .prGroups(now: testNow).map { $0.items.map(\.id) }
    }

    private func waitUntil(_ condition: () async -> Bool) async throws {
        // Time-based with a generous deadline: a fixed number of short sleeps runs out under a loaded parallel run.
        let clock = ContinuousClock()
        let end = clock.now + .seconds(30)
        while clock.now < end {
            if await condition() { return }
            try await Task.sleep(for: .milliseconds(10))
        }
        if await condition() { return }
        Issue.record("condition never became true")
    }
}

/// Holds every command until the test opens the gate.
private final class GatedBackend: AppBackend {
    let inner: any AppBackend
    let gate = Gate()

    init(inner: any AppBackend) { self.inner = inner }

    var mode: BackendMode { inner.mode }
    func loadState() async -> AppState { await inner.loadState() }
    func changes() -> AsyncStream<Void> { inner.changes() }
    func refresh() async { await inner.refresh() }
    func perform(_ command: AppCommand) async throws -> AppCommandResult {
        await gate.wait()
        return try await inner.perform(command)
    }
}

private actor Gate {
    private var isOpen = false
    private var waiters: [CheckedContinuation<Void, Never>] = []
    var waiting: Int { waiters.count }

    func wait() async {
        guard !isOpen else { return }
        await withCheckedContinuation { waiters.append($0) }
    }

    func open() {
        isOpen = true
        waiters.forEach { $0.resume() }
        waiters = []
    }
}

/// A card whose task is finished reads as addressed (D64).
@Suite("Addressed inbox cards (D64)")
@MainActor
struct AddressedCardTests {
    @Test func markingTheTaskDoneLeavesTheCardAddressed() async throws {
        let model = await makeModel()
        let item = try #require(model.state.attention.first { model.activeConversationTask(for: $0) != nil && model.conversationIsActionable($0) },
                                "an open item with a task in progress")
        let task = try #require(model.activeConversationTask(for: item))
        #expect(model.finishedConversationTask(for: item) == nil)

        await model.send(.markTaskDone(task.id))

        let current = try #require(model.attentionItem(item.id))
        #expect(model.activeConversationTask(for: current) == nil)
        #expect(model.finishedConversationTask(for: current)?.id == task.id)
        #expect(!model.conversationIsActionable(current), "the whole conversation is handled")
    }

    @Test func progressStepsFollowTheTaskState() {
        #expect(TaskProgressChip.step(.waitingForAgent) == .created)
        #expect(TaskProgressChip.step(.working) == .working)
        #expect(TaskProgressChip.step(.failed) == .working)
        #expect(TaskProgressChip.step(.readyForReview) == .review)
        #expect(TaskProgressChip.step(.done) == .done)
    }
}
