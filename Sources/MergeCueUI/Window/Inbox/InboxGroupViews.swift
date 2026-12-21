import MergeCueCore
import SwiftUI

/// One change request's cards in the Inbox under a collapsible header (D46).
struct InboxPRGroupView: View {
    let model: AppModel
    let group: InboxGroup
    var listFocused: FocusState<Bool>.Binding

    var body: some View {
        let conversations = model.conversationIndex
        let unread = group.items.filter { conversations.isUnread($0) }.count
        PRGroupView(
            providerKind: group.changeRequest.kind, repoFullPath: group.repoFullPath, number: group.changeRequest.number,
            title: model.snapshot(group.changeRequest)?.summary.title ?? group.title, count: group.items.count,
            unreadCount: unread, marks: marks, latest: group.items.map(\.updatedAt).max(), now: model.now,
            isCollapsed: model.isInboxGroupCollapsed(group.changeRequest),
            approval: model.approvalSummary(group.changeRequest),
            onOpenExternal: model.snapshot(group.changeRequest).map { snapshot in { Task { await model.send(.openURL(snapshot.summary.webURL)) } } },
            fixAll: fixAll,
            onFixAll: { Task { await model.fixAllFeedback(group.changeRequest) } },
            showsRows: false,
            toggle: { model.toggleInboxGroup(group.changeRequest) }
        ) {
            EmptyView()
        }
    }

    /// "Fix all feedback" on your own pull request with more than one piece of open feedback (D99).
    private var fixAll: FixAllSummary? { model.fixAllFeedbackOffer(group.changeRequest) }

    /// One mark per distinct reason, most urgent first.
    private var marks: [PRGroupMark] {
        var seen: Set<AttentionReason> = []
        return group.items.sorted { $0.priority > $1.priority }.compactMap { item in
            guard seen.insert(item.reason).inserted else { return nil }
            return PRGroupMark(symbol: Presentation.attentionText(item, snapshot: model.snapshot(item.changeRequest)).symbol,
                               color: Theme.reasonColor(item.reason))
        }
    }
}

/// One card of an expanded Inbox group, laid out as its own lazy child (D63): indented under the header with its
/// segment of the group's rail, which also spans the gap below it so the segments join.
struct InboxGroupedCard: View {
    let model: AppModel
    let item: AttentionItem
    let position: Int
    let count: Int
    var listFocused: FocusState<Bool>.Binding

    var body: some View {
        let isFirst = position == 0
        let isLast = position == count - 1
        InboxItemCard(model: model, item: item, isSelected: model.selectedAttentionID == item.id,
                      showsKeyboardFocus: listFocused.wrappedValue, onSelect: { listFocused.wrappedValue = true }, inGroup: true)
            .id(item.id)
            .padding(.bottom, isLast ? 0 : 10)
            .padding(.leading, 14)
            .overlay(alignment: .leading) {
                PRGroupRail(segment: position, segments: count)
                    .padding(.top, isFirst ? 4 : 0)
                    .padding(.bottom, isLast ? 4 : 0)
            }
            .padding(.top, isFirst ? 10 : 0)
    }
}

/// The most used actions as icons next to the ••• menu (D48): Acknowledge (while it needs you) and open the
/// comment, thread or PR/MR in the provider.
struct InboxQuickActions: View {
    let model: AppModel
    let item: AttentionItem
    /// False draws look-alike icons until the pointer reaches the card (D63).
    var isLive = true

    var body: some View {
        HStack(spacing: 2) {
            if model.conversationIndex.isActionable(item, now: model.now) {
                Group {
                    if isLive {
                        Button {
                            Task { await model.acknowledgeConversation(item) }
                        } label: {
                            Image(systemName: "checkmark.circle")
                        }
                        .buttonStyle(IconButtonStyle(size: 24, filled: false))
                        .help("Acknowledge")
                        .accessibilityLabel("Acknowledge")
                        .controlSwap()
                    } else {
                        standIn("checkmark.circle")
                    }
                }
                .transition(.opacity.combined(with: .scale(scale: 0.8)))
            }
            if let url = model.conversationIndex.providerURL(for: item) {
                if isLive {
                    Button {
                        Task { await model.send(.openURL(url)) }
                    } label: {
                        Image(systemName: "arrow.up.right.square")
                    }
                    .buttonStyle(IconButtonStyle(size: 24, filled: false))
                    .help(item.thread == nil ? "Open in \(item.providerKind.displayName)" : "Open the comment in \(item.providerKind.displayName)")
                    .accessibilityLabel("Open in \(item.providerKind.displayName)")
                    .controlSwap()
                } else {
                    standIn("arrow.up.right.square")
                }
            }
        }
    }

    private func standIn(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .modifier(IconButtonLook(size: 24, filled: false))
            .accessibilityHidden(true)
            .controlSwap()
    }
}
