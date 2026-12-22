import SwiftUI

// CardView: a flat card (D137) with press feedback (scale 1.04, brightness +0.05, spring) through a transparent
// overlay button, and a small lift on hover.

/// A card: padded content on the standard surface with 32 pt corners. With an `action` the whole card is a button.
struct CardView<Content: View>: View {
    var action: (() -> Void)?
    private let padding: CGFloat
    private let content: () -> Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isInsideCard) private var isInsideCard
    @State private var isPressed = false
    @State private var isHovering = false

    init(padding: CGFloat = Theme.cardPadding, action: (() -> Void)? = nil, @ViewBuilder content: @escaping () -> Content) {
        self.padding = padding
        self.action = action
        self.content = content
    }

    var body: some View {
        if action != nil {
            // The tap target is a transparent button over the card, so the feedback applies to the whole card.
            cardContent
                .scaleEffect(isPressed && !reduceMotion ? 1.04 : isHovering && !reduceMotion ? 1.01 : 1)
                .brightness(isPressed ? 0.05 : 0)
                .animation(.spring(response: 0.4, dampingFraction: 0.6, blendDuration: 0.1), value: isPressed)
                .animation(Motion.hover, value: isHovering)
                .overlay {
                    Button {
                        action?()
                    } label: {
                        Color.clear.contentShape(SmoothRect())
                    }
                    .buttonStyle(PressReportingButtonStyle(isPressed: $isPressed))
                    .accessibilityHidden(true)
                }
                .onSettledHover { isHovering = $0 }
                // The overlay button is invisible to VoiceOver; expose the card as one button with its content.
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isButton)
        } else {
            cardContent
        }
    }

    private var cardContent: some View {
        // Inside another card only the content is drawn (D136).
        content().padding(isInsideCard ? 0 : padding).cardBackground()
    }
}

/// Mirrors the pressed state into a binding so the feedback can be applied to the card itself.
private struct PressReportingButtonStyle: ButtonStyle {
    @Binding var isPressed: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .onChange(of: configuration.isPressed) { _, newValue in isPressed = newValue }
    }
}
