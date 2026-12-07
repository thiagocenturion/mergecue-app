import Foundation
import MergeCueCore

/// Conversation-level reads and actions: an Inbox card stands for every attention item of one conversation
/// (`ConversationGrouping`), so marking it read, acknowledging, snoozing or dismissing it applies to all of them.
extension AppModel {
    /// Attention items in the same conversation as `item` (itself first), dismissed ones excluded.
    /// Answered by the per-state `conversationIndex` (D63).
    public func conversationItems(for item: AttentionItem) -> [AttentionItem] {
        conversationIndex.items(for: item)
    }

    /// The thread to show for `item`: every comment of its conversation in time order.
    public func conversationThread(for item: AttentionItem) -> ReviewThread? {
        conversationIndex.thread(for: item)
    }

    /// Marks every item of the conversation read (or unread: only the representing item, so the card turns unread).
    /// One step for the whole conversation (D62).
    public func markConversation(_ item: AttentionItem, read: Bool) async {
        let targets = read ? conversationItems(for: item).filter(\.isUnread) : [item]
        await sendAttentionBatch(targets.map { .markRead(attentionID: $0.id, read: read) })
    }

    /// Acknowledges every actionable item of the conversation and marks the rest read, so nothing of it is left
    /// unread behind the card (D55). The card leaves in one step (D62).
    public func acknowledgeConversation(_ item: AttentionItem) async {
        let members = conversationItems(for: item)
        let commands = members.filter { $0.isActionable(now: now) }.map { AppCommand.acknowledge(attentionID: $0.id) }
        await sendAttentionBatch(commands + readLeftovers(of: members))
    }

    public func snoozeConversation(_ item: AttentionItem, until: Date) async {
        let members = conversationItems(for: item)
        let commands = members.filter { $0.isActionable(now: now) }.map { AppCommand.snooze(attentionID: $0.id, until: until) }
        await sendAttentionBatch(commands + readLeftovers(of: members))
    }

    /// Marks read the members an acknowledge or snooze does not touch (resolved or snoozed while unread).
    private func readLeftovers(of members: [AttentionItem]) -> [AppCommand] {
        members.filter { $0.isUnread && !$0.isActionable(now: now) }.map { .markRead(attentionID: $0.id, read: true) }
    }

    public func dismissConversation(_ item: AttentionItem) async {
        await sendAttentionBatch(conversationItems(for: item).map { .dismissAttention(attentionID: $0.id) })
    }

    /// Whether any item of the conversation is unread.
    public func conversationIsUnread(_ item: AttentionItem) -> Bool {
        conversationIndex.isUnread(item)
    }
}

extension AppModel {
    /// The non-terminal task linked to any item of the conversation, if one exists.
    public func activeConversationTask(for item: AttentionItem) -> TaskRecord? {
        conversationIndex.activeConversationTask(for: item)
    }

    /// Provider link of the conversation's latest comment, else its thread, else the change request.
    public func providerURL(for item: AttentionItem) -> URL? {
        conversationIndex.providerURL(for: item)
    }
}
