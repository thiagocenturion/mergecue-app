import Foundation
import MergeCueCore

extension AppModel {
    /// The latest finished (`done`) task of the card's conversation (D64): the card shows it as addressed with the
    /// task's progress instead of offering "Fix now" again.
    public func finishedConversationTask(for item: AttentionItem) -> TaskRecord? {
        conversationIndex.finishedConversationTask(for: item)
    }

    /// Whether any item of the card's conversation still needs you.
    public func conversationIsActionable(_ item: AttentionItem) -> Bool {
        conversationIndex.isActionable(item, now: now)
    }

    /// After "Mark done" (D64): the rest of each conversation the task covers is acknowledged in one step, so its
    /// card reads as addressed instead of asking for a fix again. The engine only acknowledges the items the task
    /// itself covers.
    func acknowledgeConversations(coveredBy id: TaskID) async {
        guard let record = task(id) else { return }
        var seen = Set<String>()
        var commands: [AppCommand] = []
        for attentionID in record.task.coveredAttentionIDs {
            guard let item = attentionItem(attentionID) else { continue }
            for member in conversationItems(for: item) where member.isActionable(now: now) && seen.insert(member.id).inserted {
                commands.append(.acknowledge(attentionID: member.id))
            }
        }
        await sendAttentionBatch(commands)
    }
}
