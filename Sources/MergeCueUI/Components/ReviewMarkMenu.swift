import MergeCueCore
import SwiftUI

/// The check mark on a pull/merge request you review (D68): say what you did ("AI is reviewing it", "I commented",
/// "I approved it") and its card moves lane now. Local only: the next sync that shows your review takes over.
struct ReviewMarkMenu: View {
    enum Style { case icon, button }

    let model: AppModel
    let key: ChangeRequestKey
    var style: Style = .icon

    var body: some View {
        let current = model.reviewMark(for: key)?.kind
        Menu {
            ReviewMarkItems(model: model, key: key)
        } label: {
            switch style {
            case .icon:
                Image(systemName: current == nil ? "checkmark.circle" : "checkmark.circle.fill")
                    .modifier(IconButtonLook(size: 24, filled: false))
            case .button:
                Label(current.map(Self.buttonTitle) ?? "Mark as…", systemImage: current?.symbol ?? "checkmark.circle")
            }
        }
        .modifier(MenuLook(style: style))
        .fixedSize()
        .help("Mark what you did. The card moves now, and the next sync from \(key.kind.displayName) takes over.")
        .accessibilityLabel(current.map { "Marked: \(Self.buttonTitle($0))" } ?? "Mark review")
    }

    static func buttonTitle(_ kind: ReviewMarkKind) -> String {
        switch kind {
        case .aiReviewing: "AI reviewing"
        case .commented: "Commented"
        case .approved: "Approved"
        }
    }
}

/// Icon: a bare menu like the Inbox's quick actions. Button: a secondary pill beside Approve.
private struct MenuLook: ViewModifier {
    let style: ReviewMarkMenu.Style

    func body(content: Content) -> some View {
        switch style {
        case .icon: content.menuStyle(.borderlessButton).menuIndicator(.hidden)
        case .button: content.menuStyle(.button).buttonStyle(SecondaryButtonStyle()).menuIndicator(.hidden)
        }
    }
}

/// The mark choices, shared by the check mark menu and the card's context menu.
struct ReviewMarkItems: View {
    let model: AppModel
    let key: ChangeRequestKey

    var body: some View {
        let current = model.reviewMark(for: key)?.kind
        // No AI: "AI is reviewing it" is offered only to clear an earlier mark.
        ForEach(ReviewMarkKind.allCases.filter { model.aiEnabled || $0 != .aiReviewing || current == $0 }) { kind in
            Toggle(isOn: Binding(
                get: { current == kind },
                set: { isOn in model.setReviewMark(isOn ? kind : nil, for: key) }
            )) {
                Label(kind.menuTitle, systemImage: kind.symbol)
            }
        }
        if current != nil {
            Divider()
            Button("Clear Mark") {
                model.setReviewMark(nil, for: key)
            }
        }
    }
}
