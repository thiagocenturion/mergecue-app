import Foundation
import MergeCueCore

/// Conversation lookups for the long lists (D63), built once per state instead of once per card and render.
///
/// `AppModel.conversationItems(for:)` scans every attention item, and an Inbox card asked it five times per render
/// (unread dot, task chip, quick actions, comment count, provider link), and each group header once per card. With a
/// few hundred items that was tens of milliseconds per render: on every scroll that built new cards, every selection
/// change and every clock tick. The index answers the same questions in constant time, with the same results.
nonisolated struct ConversationIndex: Sendable {
    /// Lookup key of a thread inside its change request (a thread is looked up in its item's change request only).
    private struct ThreadSlot: Hashable, Sendable {
        var changeRequest: String
        var thread: ThreadKey
    }

    private var snapshots: [String: ChangeRequestSnapshot] = [:]
    private var threads: [ThreadSlot: ReviewThread] = [:]
    /// Merged thread of each thread's conversation (`ConversationGrouping.merged`).
    private var mergedThreads: [ThreadSlot: ReviewThread] = [:]
    /// Non-dismissed items with a thread per conversation, in state order then newest first (`conversationItems`).
    private var members: [String: [AttentionItem]] = [:]
    private var tasksByID: [TaskID: TaskRecord] = [:]
    /// The first non-terminal task covering each attention id (`AppModel.activeTask(for:)`'s fallback).
    private var coveringTasks: [String: TaskRecord] = [:]
    /// The latest `done` task linked to or covering each attention id (D64).
    private var doneTasks: [String: TaskRecord] = [:]

    init(_ state: AppState) {
        for snapshot in state.changeRequests where snapshots[snapshot.id] == nil {
            snapshots[snapshot.id] = snapshot
            for thread in snapshot.threads {
                let slot = ThreadSlot(changeRequest: snapshot.id, thread: thread.key)
                if threads[slot] == nil { threads[slot] = thread }
            }
            for conversation in ConversationGrouping.conversations(snapshot) {
                guard let merged = ConversationGrouping.merged(conversation) else { continue }
                for thread in conversation {
                    let slot = ThreadSlot(changeRequest: snapshot.id, thread: thread.key)
                    if mergedThreads[slot] == nil { mergedThreads[slot] = merged }
                }
            }
        }
        for item in state.attention where item.thread != nil && item.disposition != .dismissed {
            members[bucket(of: item), default: []].append(item)
        }
        for key in members.keys {
            members[key]?.sort { $0.updatedAt > $1.updatedAt }
        }
        for record in state.tasks {
            if tasksByID[record.id] == nil { tasksByID[record.id] = record }
            if record.task.state == .done {
                for id in record.task.coveredAttentionIDs { keepLatestDone(record, for: id) }
            }
            guard !record.task.isTerminal else { continue }
            for id in record.task.coveredAttentionIDs where coveringTasks[id] == nil {
                coveringTasks[id] = record
            }
        }
        for item in state.attention {
            if let id = item.linkedTaskID, let linked = tasksByID[id], linked.task.state == .done { keepLatestDone(linked, for: item.id) }
        }
    }

    private mutating func keepLatestDone(_ record: TaskRecord, for attentionID: String) {
        if doneTasks[attentionID].map({ record.task.updatedAt > $0.task.updatedAt }) ?? true { doneTasks[attentionID] = record }
    }

    /// The conversation an item belongs to (its change request plus `ConversationGrouping.key`).
    private func bucket(of item: AttentionItem) -> String {
        let key: String
        if let threadKey = item.thread {
            let thread = threads[ThreadSlot(changeRequest: item.changeRequest.id, thread: threadKey)]
            key = thread.map(ConversationGrouping.key) ?? threadKey.id
        } else {
            key = "item|" + item.id
        }
        return item.changeRequest.id + "#" + key
    }

    /// `AppModel.conversationItems(for:)`: the item first, then the rest of its conversation newest first.
    func items(for item: AttentionItem) -> [AttentionItem] {
        guard item.thread != nil else { return [item] }
        return [item] + (members[bucket(of: item)] ?? []).filter { $0.id != item.id }
    }

    /// `AppModel.conversationIsUnread(_:)`.
    func isUnread(_ item: AttentionItem) -> Bool {
        guard !item.isUnread else { return true }
        guard item.thread != nil else { return false }
        return members[bucket(of: item)]?.contains { $0.id != item.id && $0.isUnread } ?? false
    }

    /// Whether any item of the conversation still needs the user.
    func isActionable(_ item: AttentionItem, now: Date) -> Bool {
        items(for: item).contains { $0.isActionable(now: now) }
    }

    /// `AppModel.activeTask(for:)`.
    func activeTask(for item: AttentionItem) -> TaskRecord? {
        if let id = item.linkedTaskID, let linked = tasksByID[id], !linked.task.isTerminal { return linked }
        return coveringTasks[item.id]
    }

    /// `AppModel.activeConversationTask(for:)`.
    func activeConversationTask(for item: AttentionItem) -> TaskRecord? {
        if let task = activeTask(for: item) { return task }
        return items(for: item).dropFirst().lazy.compactMap { activeTask(for: $0) }.first
    }

    /// `AppModel.finishedConversationTask(for:)`: the latest finished task of the conversation (D64).
    func finishedConversationTask(for item: AttentionItem) -> TaskRecord? {
        items(for: item).compactMap { doneTasks[$0.id] }.max { $0.task.updatedAt < $1.task.updatedAt }
    }

    /// `AppModel.conversationThread(for:)`: every comment of the item's conversation in time order.
    func thread(for item: AttentionItem) -> ReviewThread? {
        guard let key = item.thread else { return nil }
        return mergedThreads[ThreadSlot(changeRequest: item.changeRequest.id, thread: key)]
    }

    /// `AppModel.providerURL(for:)`: the conversation's latest comment, else its thread, else the change request.
    func providerURL(for item: AttentionItem) -> URL? {
        if let thread = thread(for: item), let url = thread.latestComment?.webURL ?? thread.webURL { return url }
        return snapshots[item.changeRequest.id]?.summary.webURL
    }
}

/// Remembers one derived value for the arrays it was built from. Arrays are compared by storage identity: the model
/// keeps its `state` when a reload brings nothing new, so an unchanged state is recognised in constant time, and
/// any new state (even an equal one) rebuilds. The arrays are retained, so their storage can't be reused meanwhile.
@MainActor
final class StateMemo<Value> {
    private var attention: [AttentionItem] = []
    private var changeRequests: [ChangeRequestSnapshot] = []
    private var tasks: [TaskRecord] = []
    private var value: Value?

    func value(for state: AppState, build: (AppState) -> Value) -> Value {
        if let value, Self.same(attention, state.attention), Self.same(changeRequests, state.changeRequests), Self.same(tasks, state.tasks) {
            return value
        }
        let built = build(state)
        attention = state.attention
        changeRequests = state.changeRequests
        tasks = state.tasks
        value = built
        return built
    }

    private static func same<T>(_ lhs: [T], _ rhs: [T]) -> Bool {
        lhs.count == rhs.count && lhs.withUnsafeBufferPointer { left in
            rhs.withUnsafeBufferPointer { right in left.baseAddress == right.baseAddress }
        }
    }
}

/// The memoized derivations of the list screens (D63).
@MainActor
enum ListDerivations {
    static let conversations = StateMemo<ConversationIndex>()
    private static let inbox = StateMemo<InboxMemo>()

    /// The Inbox query and its change request groups for one filter and clock (the last few asked for).
    @MainActor
    final class InboxMemo {
        struct Input: Hashable {
            var filter: InboxFilter
            var now: Date
            var showRead: Bool
        }

        private var results: [(input: Input, result: InboxResult, groups: [InboxGroup])] = []

        func result(_ input: Input, state: AppState) -> (InboxResult, [InboxGroup]) {
            if let hit = results.first(where: { $0.input == input }) { return (hit.result, hit.groups) }
            let result = InboxQuery.run(state: state, filter: input.filter, now: input.now, showRead: input.showRead)
            let groups = result.prGroups(now: input.now)
            results.insert((input, result, groups), at: 0)
            if results.count > 4 { results.removeLast() }
            return (result, groups)
        }
    }

    static func inboxResult(state: AppState, filter: InboxFilter, now: Date, showRead: Bool) -> (result: InboxResult, groups: [InboxGroup]) {
        inbox.value(for: state) { _ in InboxMemo() }
            .result(InboxMemo.Input(filter: filter, now: now, showRead: showRead), state: state)
    }
}

extension AppModel {
    /// Conversation lookups for the current state, built once per state change (D63).
    var conversationIndex: ConversationIndex {
        ListDerivations.conversations.value(for: state, build: ConversationIndex.init)
    }

    /// `InboxQuery.run` and its change request groups for the current filters, computed once per state, filter and
    /// clock tick instead of on every render of the Inbox (D63).
    var inboxQueryResult: (result: InboxResult, groups: [InboxGroup]) {
        ListDerivations.inboxResult(state: state, filter: inboxFilter, now: now, showRead: showReadInInbox)
    }
}
