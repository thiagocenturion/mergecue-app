import SwiftUI

// A card never sits inside another card (D136): two layers of glass read as a box in a box. Everything that draws a
// card tells its content so, and a card or box found inside one shows its content only: no surface, no border, no
// corners. A tinted one (a warning, a code suggestion) keeps a thin bar in its colour.

extension EnvironmentValues {
    /// Whether this view is drawn on a card's surface.
    @Entry var isInsideCard = false
}

/// A card's surface, or nothing but the content when it is already on one.
struct NestingAwareCard<Surface: ViewModifier>: ViewModifier {
    var tint: Color?
    var surface: Surface
    @Environment(\.isInsideCard) private var isInsideCard

    func body(content: Content) -> some View {
        if isInsideCard {
            content.overlay(alignment: .leading) {
                if let tint {
                    Capsule().fill(tint).frame(width: 3).padding(.vertical, 2).accessibilityHidden(true)
                }
            }
        } else {
            content.environment(\.isInsideCard, true).modifier(surface)
        }
    }
}

private struct WellModifier: ViewModifier {
    var horizontal: CGFloat
    var vertical: CGFloat
    var fill: Color
    var border: Color
    @Environment(\.isInsideCard) private var isInsideCard

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, isInsideCard ? 0 : horizontal)
            .padding(.vertical, isInsideCard ? 0 : vertical)
            .cardBackground(fill, border: border)
    }
}

/// Clips scrolling rows to the card's corners; straight inside another card, which has its own.
private struct CardClipModifier: ViewModifier {
    @Environment(\.isInsideCard) private var isInsideCard

    func body(content: Content) -> some View {
        content.clipShape(isInsideCard ? AnyShape(Rectangle()) : AnyShape(SmoothRect()))
    }
}

extension View {
    /// A box for a quote, a command or a text field, with its padding. Inside a card it is only the content, lined up
    /// with the card's other text.
    func well(_ fill: Color = Theme.surfaceSunken, horizontal: CGFloat = Theme.cardPadding, vertical: CGFloat = Theme.cardPadding,
              border: Color = Theme.border) -> some View {
        modifier(WellModifier(horizontal: horizontal, vertical: vertical, fill: fill, border: border))
    }

    func cardClip() -> some View { modifier(CardClipModifier()) }

    /// A sheet or popover opened from a card has its own surface.
    func outsideCards() -> some View { environment(\.isInsideCard, false) }
}
