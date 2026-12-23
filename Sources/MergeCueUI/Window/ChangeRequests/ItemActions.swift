import MergeCueCore
import SwiftUI

/// The ••• button of an inbox item (list card and detail header). Same actions as its right-click menu.
struct ItemActionsMenu: View {
    let model: AppModel
    let item: AttentionItem
    var size: CGFloat = 28

    var body: some View {
        Menu {
            ItemActionsMenuContent(model: model, item: item)
        } label: {
            Image(systemName: "ellipsis")
                .scaledFont(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.textSecondary)
                .frame(width: size, height: size)
                .buttonGlass(Circle())
                .contentShape(Circle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("More actions")
        .accessibilityLabel("More actions")
    }
}

/// Actions on an inbox item's conversation: start or view its task, mark read, acknowledge, snooze, show the PR/MR,
/// open or copy the provider link, copy the latest comment, dismiss. Used by the ••• menu and the context menu, and
/// applied to every item of the conversation (`AppModel+Conversations`).
struct ItemActionsMenuContent: View {
    let model: AppModel
    let item: AttentionItem
    /// Shown in the list's context menu, where the card is not open yet.
    var includesOpen = false

    var body: some View {
        let isUnread = model.conversationIsUnread(item)
        let isActionable = model.conversationItems(for: item).contains { $0.isActionable(now: model.now) }
        if includesOpen {
            Button("Open") { model.openInboxItem(item.id) }
        }
        let attachable = model.attachableTasks(for: item)
        if let task = model.activeConversationTask(for: item) {
            Button("View Task") { model.showTask(task.id) }
            if model.attachingTask(for: item) != nil {
                if !attachable.isEmpty {
                    Menu("Move to Task") { taskButtons(attachable) }
                }
                Button("Remove from Task") { Task { await model.removeConversationFromTask(item) } }
            }
        } else {
            if let done = model.finishedConversationTask(for: item) {
                Button("View Finished Task") { model.showTask(done.id) }
            }
            if case .createTask(let id, let type) = PopoverDerivation.primaryAction(for: item, aiEnabled: model.aiEnabled) {
                Button(type.actionTitle) { Task { await model.createTaskAndShow(attentionID: id, type: type) } }
                Menu("Start Task") {
                    ForEach(TaskType.itemTaskTypes, id: \.self) { other in
                        Button(other.actionTitle) { Task { await model.createTaskAndShow(attentionID: id, type: other) } }
                    }
                }
            }
            if !attachable.isEmpty {
                Menu("Add to Task") { taskButtons(attachable) }
            }
        }
        Divider()
        Button(isUnread ? "Mark as Read" : "Mark as Unread") {
            Task { await model.markConversation(item, read: isUnread) }
        }
        if isActionable {
            Button("Acknowledge") { Task { await model.acknowledgeConversation(item) } }
            Menu("Snooze") {
                Button("For 1 Hour") { snooze(model.now.addingTimeInterval(3_600)) }
                Button("Until Tomorrow Morning") { snooze(PauseOptions.tomorrowMorning(after: model.now)) }
                Button("For a Week") { snooze(model.now.addingTimeInterval(7 * 86_400)) }
            }
        }
        Divider()
        Button("Show \(item.providerKind.changeRequestAbbreviation) Details") {
            model.showChangeRequest(item.changeRequest, thread: item.thread, comment: model.focusCommentID(for: item))
        }
        if let url = model.providerURL(for: item) {
            Button { Task { await model.send(.openURL(url)) } } label: {
                Label("Open in \(item.providerKind.displayName)", systemImage: OutsideLinkGlyph.symbol)
            }
            Button("Copy Link") { model.copyToPasteboard(url.absoluteString, confirmation: "Link copied") }
        }
        if let comment = model.conversationThread(for: item)?.latestComment {
            Button("Copy Latest Comment") { model.copyToPasteboard(comment.body, confirmation: "Comment copied") }
        }
        Divider()
        Button("Dismiss") { Task { await model.dismissConversation(item) } }
    }

    private func snooze(_ until: Date) {
        Task { await model.snoozeConversation(item, until: until) }
    }

    /// One button per task on this change request ("Investigate CI failure · Working").
    private func taskButtons(_ tasks: [TaskRecord]) -> some View {
        ForEach(tasks) { task in
            Button(model.taskMenuTitle(task)) { Task { await model.addConversation(item, to: task.id) } }
        }
    }
}

/// The large gradient "Fix now" split button (or the linked task when one is already active).
struct FocusActionBar: View {
    @Bindable var model: AppModel
    let item: AttentionItem

    /// The task to open instead of "Fix now": the active one, or the finished one once nothing needs you (D64).
    private var task: TaskRecord? {
        if let active = model.activeTask(for: item) { return active }
        guard !model.conversationIsActionable(item) else { return nil }
        return model.finishedConversationTask(for: item)
    }

    var body: some View {
        if let task {
            Button {
                model.showTask(task.id)
            } label: {
                HStack(spacing: 10) {
                    Circle().fill(TaskStateStyle.color(task)).frame(width: 8, height: 8)
                        .accessibilityHidden(true)
                    Text("Open task · \(TaskStateStyle.label(task))")
                    Image(systemName: "arrow.right").scaledFont(.system(size: 13, weight: .semibold))
                }
            }
            .buttonStyle(SecondaryButtonStyle(size: .large, fullWidth: true))
        } else if case .createTask(let attentionID, let type) = PopoverDerivation.primaryAction(for: item, aiEnabled: model.aiEnabled) {
            AITaskSplitButton(model: model, attentionID: attentionID, defaultType: type)
        } else if Self.reviewReasons.contains(item.reason), model.showsReviewWithAI(item.changeRequest) {
            // Reviews (D59, D60): one primary action, Review with AI; Approve and Acknowledge beside it as secondary
            // buttons. A narrower panel shows Acknowledge as an icon, and the narrowest puts both under Review with
            // AI, as on the Reviews screen (D73): one row needs 503 pt, more than the detail's minimum (D146).
            ViewThatFits(in: .horizontal) {
                reviewRow(compactAcknowledge: false)
                reviewRow(compactAcknowledge: true)
                VStack(spacing: 10) {
                    AIReviewSplitButton(model: model, changeRequest: item.changeRequest)
                    HStack(spacing: 10) {
                        if model.showsApprove(item.changeRequest) {
                            ApproveButton(model: model, changeRequest: item.changeRequest, prominent: false, compact: true)
                        }
                        acknowledgeButton(size: .regular)
                    }
                }
            }
        } else if Self.reviewReasons.contains(item.reason), model.showsApprove(item.changeRequest) {
            // Reviews (D59): Approve first, Acknowledge beside it.
            HStack(spacing: 10) {
                ApproveButton(model: model, changeRequest: item.changeRequest)
                acknowledge
            }
        } else {
            acknowledge
        }
    }

    private func reviewRow(compactAcknowledge: Bool) -> some View {
        HStack(spacing: 10) {
            AIReviewSplitButton(model: model, changeRequest: item.changeRequest)
                .frame(minWidth: 220)
            if model.showsApprove(item.changeRequest) {
                ApproveButton(model: model, changeRequest: item.changeRequest, fullWidth: false, prominent: false)
                    .fixedSize()
            }
            if compactAcknowledge {
                Button {
                    Task { await model.acknowledgeConversation(item) }
                } label: {
                    Image(systemName: "checkmark")
                }
                .buttonStyle(IconButtonStyle(size: 50))
                .disabled(!item.isActionable(now: model.now))
                .help("Acknowledge")
                .accessibilityLabel("Acknowledge")
            } else {
                Button {
                    Task { await model.acknowledgeConversation(item) }
                } label: {
                    Label("Acknowledge", systemImage: "checkmark")
                }
                .buttonStyle(SecondaryButtonStyle(size: .large))
                .fixedSize()
                .disabled(!item.isActionable(now: model.now))
            }
        }
    }

    private var acknowledge: some View { acknowledgeButton(size: .large) }

    private func acknowledgeButton(size: ButtonSize) -> some View {
        Button {
            Task { await model.acknowledgeConversation(item) }
        } label: {
            Label("Acknowledge", systemImage: "checkmark").lineLimit(1)
        }
        .buttonStyle(SecondaryButtonStyle(size: size, fullWidth: true))
        .disabled(!item.isActionable(now: model.now))
    }

    /// Items about the owner's review of someone else's PR/MR, where Approve is the answer.
    static let reviewReasons: Set<AttentionReason> = [.reviewRequested, .reapprovalNeeded, .updatedSinceReview]
}
