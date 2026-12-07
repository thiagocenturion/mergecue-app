import AppKit
import SwiftUI

/// The label of the ••• actions menu (`ItemActionsMenu`): an ellipsis in a glass circle. A resting Inbox card draws
/// it on its own as a stand-in, since a `Menu` costs more to build than the rest of the card's text (D63).
struct ItemActionsMenuLabel: View {
    var size: CGFloat = 28

    var body: some View {
        Image(systemName: "ellipsis")
            .scaledFont(.system(size: 13, weight: .semibold))
            .foregroundStyle(Theme.textSecondary)
            .frame(width: size, height: size)
            .glassShape(Circle())
            .contentShape(Circle())
    }
}

extension View {
    /// Swaps between a card control's stand-in and the real control with no fade: both draw the same pixels, so a
    /// cross-fade would only dim them for a moment (D63).
    func controlSwap() -> some View {
        transition(.identity)
    }
}

/// Whether the Inbox cards should build their real buttons and menus up front instead of stand-ins (D63): with
/// VoiceOver or Full Keyboard Access on, controls are reached without the pointer, so they must always be real.
@MainActor
enum CardControls {
    static func alwaysLive(voiceOver: Bool) -> Bool {
        voiceOver || NSApplication.shared.isFullKeyboardAccessEnabled
    }
}
