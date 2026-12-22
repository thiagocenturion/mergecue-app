import MergeCueCore
import SwiftUI

/// One inbox card: provider badge, "GitHub • acme/payments-api #42", age, status glyph + headline, subtitle,
/// comment count and one action (gradient on the selected card).
struct InboxItemCard: View {
    let model: AppModel
    let item: AttentionItem
    let isSelected: Bool
    /// The list has keyboard focus: the selected card draws the focus indicator.
    var showsKeyboardFocus = false
    /// Called when the card is clicked (the list takes keyboard focus).
    var onSelect: () -> Void = {}
    /// Inside a change request group: the group header already shows the provider, repository and number.
    var inGroup = false
    @State private var isHovering = false
    /// The ••• menu, the action button and the quick actions are stand-ins that look the same until the pointer
    /// first reaches the card (or it is selected); then the real controls are built, once (D63). A `Menu` and a
    /// styled `Button` each cost more to build than the card's text, and scrolling a long Inbox builds every card
    /// that comes into view.
    @State private var controlsLive = false
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver

    private var showsLiveControls: Bool {
        controlsLive || isSelected || CardControls.alwaysLive(voiceOver: voiceOver)
    }

    /// Unread or actionable items are set in a heavier weight (read, settled items used to be dimmed to 72 %).
    private var isActive: Bool { item.isActionable(now: model.now) || isUnread }
    /// The card stands for its whole conversation: unread while any of its items is.
    private var isUnread: Bool { model.conversationIndex.isUnread(item) }
    private var activeTask: TaskRecord? { model.conversationIndex.activeConversationTask(for: item) }
    /// A finished task handled this conversation and nothing in it needs you any more (D64): green check, task
    /// progress and "View task" instead of "Fix now".
    private func finishedTask(active: TaskRecord?) -> TaskRecord? {
        guard active == nil, let done = model.finishedConversationTask(for: item) else { return nil }
        return done
    }

    var body: some View {
        let snapshot = model.snapshot(item.changeRequest)
        let text = Presentation.attentionText(item, snapshot: snapshot)
        let commentCount = model.conversationIndex.thread(for: item)?.comments.count ?? text.commentCount
        let actor = Presentation.actor(item, snapshot: snapshot)
        // Who said what in the conversation's newest comment (D65); it replaces the generic subtitle.
        let preview = model.commentPreview(for: item)
        let subtitle = preview == nil ? text.subtitle : Presentation.commentContext(item, snapshot: snapshot, inGroup: inGroup)
        let active = activeTask
        let finished = finishedTask(active: active)
        let isAddressed = finished != nil && !model.conversationIsActionable(item)
        let live = showsLiveControls
        HStack(alignment: .top, spacing: 16) {
            if !inGroup {
                ProviderBadge(kind: item.providerKind, size: 42, style: .circle)
                    .avatarBadge(actor, size: 20)
                    .padding(.top, 2)
            }
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    if isUnread {
                        Circle().fill(Theme.accent).frame(width: 7, height: 7)
                            .accessibilityHidden(true)
                    }
                    // With an excerpt, the commenter's avatar sits beside what they said instead.
                    if inGroup, preview == nil, let actor {
                        PersonAvatar(person: actor, size: 16)
                    }
                    Text(inGroup ? item.reason.displayName : "\(item.providerKind.shortName)  •  \(item.repoFullPath)  \(item.providerKind.formattedNumber(item.number))")
                        .scaledFont(.system(size: 13))
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer(minLength: 8)
                    Text(UIFormat.relative(from: item.updatedAt, now: model.now))
                        .scaledFont(.system(size: 12.5))
                        .foregroundStyle(Theme.textSecondary)
                        .help(UIFormat.dateTime(item.updatedAt))
                    InboxQuickActions(model: model, item: item, isLive: live)
                        .padding(.vertical, -4)
                    Group {
                        if live {
                            ItemActionsMenu(model: model, item: item, size: 24).controlSwap()
                        } else {
                            ItemActionsMenuLabel(size: 24).accessibilityHidden(true).controlSwap()
                        }
                    }
                    .padding(.vertical, -4)
                    .padding(.trailing, -6)
                }
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 9) {
                            StatusGlyph(symbol: isAddressed ? "checkmark.circle.fill" : text.symbol,
                                        color: isAddressed ? Theme.mint : Theme.reasonColor(item.reason), size: 20)
                            Text(text.headline)
                                .scaledFont(.system(size: 15.5, weight: isActive ? .semibold : .regular))
                                .foregroundStyle(Theme.textPrimary)
                                .lineLimit(1)
                        }
                        if let subtitle {
                            Text(subtitle)
                                .scaledFont(.system(size: 13))
                                .foregroundStyle(Theme.textSecondary)
                                .lineLimit(1)
                                .truncationMode(.tail)
                                .padding(.leading, 29)
                        }
                        if let preview {
                            CommentExcerptLine(preview: preview)
                                .padding(.leading, 29)
                        }
                    }
                    .layoutPriority(1)
                    Spacer(minLength: 8)
                    actionButton(task: active ?? (isAddressed ? finished : nil), live: live)
                }
                .padding(.top, 10)
                HStack(spacing: 10) {
                    Label("\(commentCount)", systemImage: "bubble.left")
                        .scaledFont(.system(size: 12))
                        .foregroundStyle(Theme.textSecondary)
                        .labelStyle(.titleAndIcon)
                        .accessibilityLabel("\(commentCount) comment\(commentCount == 1 ? "" : "s")")
                    if let task = active ?? finished {
                        TaskProgressChip(record: task, now: model.now)
                    }
                }
                .padding(.top, 10)
            }
        }
        .padding(Theme.cardPadding)
        .selectableCard(isSelected: isSelected, isHovering: isHovering)
        .overlay {
            if isAddressed && !isSelected {
                SmoothRect().strokeBorder(Theme.mint.opacity(0.45), lineWidth: 1)
                    .allowsHitTesting(false)
            }
        }
        .keyboardSelectionRing(isSelected && showsKeyboardFocus, cornerRadius: Theme.radius)
        .contentShape(SmoothRect())
        .onSettledHover { hovering in
            isHovering = hovering
            if hovering, !controlsLive { controlsLive = true }
        }
        .onTapGesture {
            select()
            onSelect()
        }
        .contextMenu {
            ItemActionsMenuContent(model: model, item: item, includesOpen: true)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(isUnread ? "Unread. " : "")\(isAddressed ? "Addressed. " : "")\(text.headline). \(subtitle.map { "\($0). " } ?? "")\(preview.map { "\(Presentation.shortName($0.author)) wrote: \($0.excerpt). " } ?? "")\(item.providerKind.displayName) \(item.repoFullPath) \(item.providerKind.formattedNumber(item.number)). \(UIFormat.spokenAge(from: item.updatedAt, now: model.now))")
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
        .accessibilityAction { select() }
        .accessibilityAction(named: "Show details") { select() }
        .accessibilityAction(named: primaryActionName) { Task { await performPrimary() } }
        .triageAccessibilityActions(model, target: .attention(item.id), surface: .window)
    }

    private func select() {
        model.openInboxItem(item.id)
    }

    private var primaryActionName: String {
        if activeTask != nil { return "View task" }
        return PopoverDerivation.primaryAction(for: item, aiEnabled: model.aiEnabled).title
    }

    private func performPrimary() async {
        model.selectedAttentionID = item.id
        await model.performInboxPrimaryAction()
    }

    @ViewBuilder
    private func actionButton(task: TaskRecord?, live: Bool) -> some View {
        if !live {
            // The resting look of the button below (never the selected card's gradient: a selected card is live).
            let title = task == nil ? Presentation.compactTitle(PopoverDerivation.primaryAction(for: item, aiEnabled: model.aiEnabled)) : "View task"
            HStack(spacing: 7) { Text(title) }
                .modifier(SecondaryButtonLook(size: .regular))
                .fixedSize()
                .accessibilityHidden(true)
                .controlSwap()
        } else if let task {
            Button("View task") { model.showTask(task.id) }
                .buttonStyle(SecondaryButtonStyle(size: .regular))
                .fixedSize()
                .controlSwap()
                .accessibilityLabel("View task \(task.id.rawValue), \(item.repoFullPath) \(item.providerKind.formattedNumber(item.number))")
        } else {
            let action = PopoverDerivation.primaryAction(for: item, aiEnabled: model.aiEnabled)
            let title = Presentation.compactTitle(action)
            let button = Button {
                if case .createTask(let id, let type) = action {
                    Task { await model.createTaskAndShow(attentionID: id, type: type) }
                } else if case .reviewWithAI(let key) = action {
                    model.startReview(key)
                } else if case .approve(let key) = action {
                    model.approve(key, fromPopover: false)
                } else {
                    select()
                }
            } label: {
                HStack(spacing: 7) {
                    if action.isAI, isSelected { SparkleIcon(size: 13) }
                    Text(title)
                }
            }
            .fixedSize()
            .accessibilityLabel("\(action.title), \(item.repoFullPath) \(item.providerKind.formattedNumber(item.number))")
            if isSelected, action.isAI {
                button.buttonStyle(GradientButtonStyle(size: .regular))
            } else {
                button.buttonStyle(SecondaryButtonStyle(size: .regular)).controlSwap()
            }
        }
    }
}

/// "mc_q8w2e5 · Waiting for agent" chip.
struct TaskStateChip: View {
    let record: TaskRecord

    var body: some View {
        let color = TaskStateStyle.color(record)
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text("\(TaskStateStyle.label(record)) · \(record.id.rawValue)")
                .lineLimit(1)
        }
        .scaledFont(.system(size: 11.5, weight: .medium))
        .foregroundStyle(TaskStateStyle.textColor(record))
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(Capsule().fill(color.opacity(0.12)))
        .accessibilityElement(children: .combine)
    }
}

/// Colour and label of a task state, honest about claims: "In progress" only with an agent claim or when you started it by hand.
enum TaskStateStyle {
    static func color(_ record: TaskRecord) -> Color {
        switch record.task.state {
        case .waitingForAgent: Theme.waiting
        case .working: record.hasRealClaim ? Theme.violet : record.isManuallyInProgress ? Theme.cyan : Theme.waiting
        case .readyForReview, .done: Theme.mint
        case .blocked, .stale: Theme.waiting
        case .failed: Theme.critical
        case .approvedAction: Theme.cyan
        case .cancelled, .dismissed: Theme.textTertiary
        }
    }

    /// Text in the state's colour (≥ 4.5:1 on surfaces and tints).
    static func textColor(_ record: TaskRecord) -> Color {
        switch record.task.state {
        case .waitingForAgent: Theme.waitingText
        case .working: record.hasRealClaim ? Theme.violetText : record.isManuallyInProgress ? Theme.cyanText : Theme.waitingText
        case .readyForReview, .done: Theme.mintText
        case .blocked, .stale: Theme.waitingText
        case .failed: Theme.criticalText
        case .approvedAction: Theme.cyanText
        case .cancelled, .dismissed: Theme.textSecondary
        }
    }

    /// Shape cue for the state (Differentiate Without Color).
    static func symbol(_ record: TaskRecord) -> String {
        switch record.task.state {
        case .waitingForAgent: "clock.fill"
        case .working: record.hasRealClaim ? "sparkles" : record.isManuallyInProgress ? "hammer.fill" : "clock.fill"
        case .readyForReview, .done: "checkmark.circle.fill"
        case .blocked, .stale: "exclamationmark.triangle.fill"
        case .failed: "xmark.octagon.fill"
        case .approvedAction: "checkmark.seal.fill"
        case .cancelled, .dismissed: "minus.circle.fill"
        }
    }

    static func label(_ record: TaskRecord) -> String {
        switch record.task.state {
        case .working: record.hasRealClaim || record.isManuallyInProgress ? "In progress" : "Waiting for agent"
        case .readyForReview: "Ready"
        default: record.task.state.displayName
        }
    }
}
