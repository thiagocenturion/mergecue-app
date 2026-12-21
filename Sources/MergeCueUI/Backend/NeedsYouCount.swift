import Foundation

/// The one "needs you" number (B5): the sidebar's Inbox badge, the Inbox headline, its "Needs you" tile and the menu
/// bar all show `total`, so the window never shows two different counts. It is the popover's Needs you section:
/// conversations that need you plus tasks waiting for your decision (blocked or failed). The tile says how many of
/// them are tasks, because the Inbox list itself shows only conversations.
public nonisolated struct NeedsYouCount: Sendable, Hashable {
    /// Conversations (attention items) that need you.
    public var conversations: Int
    /// Tasks waiting for your decision (blocked, failed).
    public var tasks: Int

    public init(conversations: Int, tasks: Int) {
        self.conversations = conversations
        self.tasks = tasks
    }

    public init(_ sections: PopoverSections) {
        var conversations = 0
        var tasks = 0
        for item in sections.needsYou {
            switch item.source {
            case .attention: conversations += 1
            case .task: tasks += 1
            }
        }
        self.init(conversations: conversations, tasks: tasks)
    }

    public var total: Int { conversations + tasks }

    /// The tile's note when tasks are part of the number ("Includes 2 tasks"), nil otherwise.
    public var tileNote: String? {
        switch tasks {
        case 0: nil
        case 1: "Includes 1 task"
        default: "Includes \(tasks) tasks"
        }
    }
}
