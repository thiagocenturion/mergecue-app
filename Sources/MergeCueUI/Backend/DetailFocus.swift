import Foundation
import MergeCueCore

/// Where the detail panel should scroll when it opens (D51): a review thread (the conversation it belongs to) or the
/// reviewers card (approvals). With `commentID` (D65) it scrolls to that comment inside the conversation instead and
/// highlights only it. The panel scrolls there, highlights it for about a second and clears the request.
public nonisolated struct DetailFocusRequest: Sendable, Hashable {
    public enum Target: Sendable, Hashable {
        case thread(ThreadKey)
        case reviewers
    }

    public var changeRequestID: String
    public var target: Target
    /// A comment of the target thread's conversation to land on (the one an Inbox card or notification is about).
    /// When the panel does not show it, the whole conversation is the target.
    public var commentID: String? = nil
    /// New for every request, so asking again for the same target scrolls again.
    public var token = UUID()
}

extension AppModel {
    /// Opens a change request on the Pull requests screen, scrolled to `thread` (and its `comment`, when given) or to
    /// its approvals.
    public func showChangeRequest(_ key: ChangeRequestKey, thread: ThreadKey?, comment: String? = nil) {
        detailFocusRequest = thread.map { DetailFocusRequest(changeRequestID: key.id, target: .thread($0), commentID: comment) }
        showChangeRequest(key)
    }

    /// Opens a change request scrolled to its reviewers and approvals (approval cards and notifications).
    public func showApprovals(_ key: ChangeRequestKey) {
        markApprovalsSeen(key)
        detailFocusRequest = DetailFocusRequest(changeRequestID: key.id, target: .reviewers)
        showChangeRequest(key)
    }

    /// Asks the Inbox detail to scroll to and highlight the comment the item is about (D65), else its conversation.
    /// `ownThread`: the comment comes from the item's own thread (a notification about an item folded into a
    /// conversation card), not from the newest comment of the whole conversation (what the card shows).
    func focusInboxItem(_ item: AttentionItem, ownThread: Bool = false) {
        guard let thread = item.thread else { return }
        detailFocusRequest = DetailFocusRequest(changeRequestID: item.changeRequest.id, target: .thread(thread),
                                                commentID: focusCommentID(for: item, ownThread: ownThread))
    }

    /// The comment opening `item` lands on: the newest one of its conversation (the card's excerpt), or of its own
    /// thread. nil for items without a thread.
    func focusCommentID(for item: AttentionItem, ownThread: Bool = false) -> String? {
        guard let key = item.thread else { return nil }
        if ownThread { return snapshot(item.changeRequest)?.thread(key)?.latestComment?.id }
        return conversationThread(for: item)?.latestComment?.id
    }
}
