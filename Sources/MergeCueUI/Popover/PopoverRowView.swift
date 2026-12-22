import MergeCueCore
import SwiftUI

/// One popover card: provider tile, "GitHub · acme/payments-api #42 · 6m", headline and ONE trailing action
/// (outlined gradient "✦ Fix now", neutral "Investigate with AI", a spinner while an agent really works, mint
/// "Review patch"). Clicking the card opens its detail in the main window.
struct PopoverRowView: View {
    let model: AppModel
    let item: PopoverItem
    /// Moves VoiceOver to this row when the keyboard selects it.
    var voiceOverFocus: AccessibilityFocusState<String?>.Binding?
    /// Inside a change request group: the header shows the provider, repository and number.
    var inGroup = false
    @State private var isHovering = false

    private var isSelected: Bool { model.popoverSelection == item.id }

    var body: some View {
        let content = PopoverRowContent.make(item, model: model)
        let person = model.person(for: item)
        let shape = SmoothRect()
        HStack(spacing: 12) {
            if inGroup {
                if item.isUnread {
                    Circle().fill(Theme.accent).frame(width: 8, height: 8).accessibilityHidden(true)
                }
                if let person {
                    PersonAvatar(person: person, size: 22)
                }
            } else {
                ProviderBadge(kind: item.providerKind, size: 42, style: .tile)
                    .avatarBadge(person, size: 20)
                    .overlay(alignment: .topLeading) {
                        if item.isUnread {
                            Circle()
                                .fill(Theme.accent)
                                .frame(width: 9, height: 9)
                                .overlay(Circle().strokeBorder(Theme.popoverBackground, lineWidth: 1.5))
                                .offset(x: -3, y: -3)
                                .accessibilityHidden(true)
                        }
                    }
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(inGroup
                    ? "\(item.reason) · \(UIFormat.compactAge(from: item.date, now: model.now))"
                    : "\(item.providerKind.shortName) · \(item.repoFullPath.split(separator: "/").last.map(String.init) ?? item.repoFullPath) \(item.providerKind.formattedNumber(item.number)) · \(UIFormat.compactAge(from: item.date, now: model.now))")
                    .scaledFont(.system(size: 12))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                HStack(spacing: 7) {
                    if let glyph = content.glyph {
                        StatusGlyph(symbol: glyph.symbol, color: glyph.color, size: 17)
                    }
                    // Read rows use the regular weight, so "unread" never depends on the dot alone.
                    Text(content.headline)
                        .scaledFont(.system(size: 14, weight: item.isUnread ? .medium : .regular))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }
            .layoutPriority(1)
            Spacer(minLength: 4)
            trailing
        }
        .padding(.horizontal, Theme.cardPadding)
        .padding(.vertical, 12)
        .selectableCard(isSelected: isSelected, isHovering: isHovering)
        // Keyboard selection in the popover stays visible as a focus ring (Full Keyboard Access users rely on it).
        .overlay(shape.strokeBorder(isSelected ? Theme.focusRing : .clear, lineWidth: 2))
        .contentShape(shape)
        .onSettledHover { inside in
            isHovering = inside
            if inside { model.popoverHover = item.id } else if model.popoverHover == item.id { model.popoverHover = nil }
        }
        .onTapGesture {
            model.popoverSelection = item.id
            model.open(item)
        }
        .help("\(item.refText): \(item.title)\n\(item.reason)")
        .accessibilityElement(children: .contain)
        .accessibilityLabel(item.accessibilityLabel(now: model.now))
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
        .accessibilityAction { model.open(item) }
        .accessibilityAction(named: "Open details") { model.open(item) }
        .voiceOverFocus(voiceOverFocus, id: item.id)
        .accessibilityAction(named: model.title(of: item.primaryAction)) {
            Task { await model.perform(item.primaryAction) }
        }
        .triageAccessibilityActions(model, target: triageTarget, surface: .popover)
    }

    private var triageTarget: TriageTarget {
        switch item.source {
        case .attention(let id): .attention(id)
        case .task(let id): .task(id)
        }
    }

    @ViewBuilder
    private var trailing: some View {
        let action = item.primaryAction
        if item.isRunning {
            WorkingSpinner(size: 28)
                .padding(.trailing, 8)
                .help("In progress: \(item.reason)")
        } else {
            let title = if case .copyCommand = action { model.title(of: action) } else { Presentation.compactTitle(action, section: item.section) }
            let button = Button {
                model.popoverSelection = item.id
                Task { await model.perform(action) }
            } label: {
                HStack(spacing: 6) {
                    if case .createTask(_, let type) = action, type != .investigateCI { SparkleIcon(size: 12) }
                    if case .reviewWithAI = action { SparkleIcon(size: 12) }
                    Text(title).lineLimit(1)
                    if case .approve(let key) = action, model.approvalRoute(key)?.opensBrowser == true { OutsideLinkGlyph() }
                }
                .fixedSize()
            }
            .help(helpText(for: action))
            .accessibilityLabel("\(model.title(of: action)), \(item.refText)")
            switch action {
            case .createTask(_, let type) where type != .investigateCI:
                button.buttonStyle(OutlinedGradientButtonStyle(size: .compact))
            case .reviewWithAI:
                button.buttonStyle(OutlinedGradientButtonStyle(size: .compact))
            case .openTask(_, let title) where item.section == .ready && title == "Review":
                button.buttonStyle(TintedOutlineButtonStyle(color: Theme.mint, textColor: Theme.mintText, size: .compact))
            default:
                button.buttonStyle(SecondaryButtonStyle(size: .compact))
            }
        }
    }

    private func helpText(for action: PrimaryAction) -> String {
        switch action {
        case .createTask(_, let type): "Create a “\(type.displayName)” task and hand it to your agent"
        case .copyCommand: "Copy the handoff for your agent"
        case .openAttention, .openTask: "Open details in the MergeCue window"
        case .retryTask: "Put the task back in the queue for an agent"
        case .approve(let key): ApproveButton.help(model.approvalRoute(key), kind: key.kind)
        case .reviewWithAI(let key): "Hand this \(key.kind.changeRequestNoun) to your coding agent for a review"
        }
    }
}

extension View {
    /// `accessibilityFocused(binding, equals: id)` when a binding is given.
    @ViewBuilder
    func voiceOverFocus(_ binding: AccessibilityFocusState<String?>.Binding?, id: String) -> some View {
        if let binding { accessibilityFocused(binding, equals: id) } else { self }
    }
}

/// What a popover card shows, derived from the row and the current state.
struct PopoverRowContent {
    struct Glyph {
        var symbol: String
        var color: Color
    }

    var headline: String
    var glyph: Glyph?

    @MainActor
    static func make(_ item: PopoverItem, model: AppModel) -> PopoverRowContent {
        switch item.source {
        case .attention(let id):
            guard let attention = model.attentionItem(id) else { return PopoverRowContent(headline: item.reason) }
            let text = Presentation.attentionText(attention, snapshot: model.snapshot(attention.changeRequest))
            let glyph: Glyph? = switch attention.reason {
            case .ciFailed, .mergeConflict: Glyph(symbol: "exclamationmark", color: Theme.needs)
            case .readyToMerge: Glyph(symbol: "checkmark", color: Theme.mint)
            default: nil
            }
            return PopoverRowContent(headline: text.headline, glyph: glyph)
        case .task(let id):
            guard let record = model.task(id) else { return PopoverRowContent(headline: item.reason) }
            let headline = Presentation.taskHeadline(record, snapshot: model.snapshot(record.task.origin.changeRequest), now: model.now)
            let glyph: Glyph? = switch record.task.state {
            case .readyForReview:
                Presentation.testSummary(record)?.outcome == .failed ? Glyph(symbol: "exclamationmark", color: Theme.critical)
                    : Glyph(symbol: "checkmark", color: Theme.mint)
            case .stale, .blocked: Glyph(symbol: "exclamationmark", color: Theme.waiting)
            case .failed: Glyph(symbol: "xmark", color: Theme.critical)
            default: nil
            }
            return PopoverRowContent(headline: headline, glyph: glyph)
        }
    }
}
