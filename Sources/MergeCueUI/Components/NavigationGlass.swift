import SwiftUI

// Where Liquid Glass goes (D137, chosen by the owner after Apple's guidance): what you use to move around or act. That is
// the sidebar, the header of every screen (search, filters, view switches, tabs), the popover's bars and every button,
// plus the cards of the Reviews and Pull requests grids, which float on the board. Every other card, row, message, panel
// and callout is flat and see-through, so it takes the glow's colours as it scrolls. Glass never sits on glass:
// the selected item of a side menu is flat, as in Apple's tab bars.

extension View {
    /// Liquid Glass for a navigation element. On macOS 15 and in offscreen snapshots a drawn look-alike replaces it, and
    /// inside a card a plain fill, unless `fallback` says otherwise. A selected element that brings its own fill passes `isFilled`, which leaves the glass out.
    func navigationGlass<S: InsettableShape>(_ shape: S, interactive: Bool = true, isFilled: Bool = false,
                                             fallback: Color? = nil, border: Color = .clear) -> some View {
        modifier(NavigationGlassModifier(shape: shape, interactive: interactive, isFilled: isFilled, fallback: fallback, border: border))
    }

    /// Liquid Glass for a button. On macOS 15 and in offscreen snapshots a drawn look-alike replaces it, and on
    /// top of other glass a plain fill, unless `fallback` says otherwise.
    func buttonGlass<S: InsettableShape>(_ shape: S, tint: Color? = nil, fallback: Color? = nil) -> some View {
        modifier(ButtonGlassModifier(shape: shape, tint: tint, fallback: fallback))
    }

    /// A row of a side menu (sidebar, Settings): a flat blue pill when selected, bare otherwise.
    func navigationSelection(isSelected: Bool, isHovering: Bool = false) -> some View {
        modifier(NavigationSelectionModifier(isSelected: isSelected, isHovering: isHovering))
    }

    /// Glass for the system-styled buttons under this view.
    func defaultGlassButtons() -> some View {
        modifier(DefaultGlassButtons())
    }
}

extension EnvironmentValues {
    /// Set by a glass surface for what it holds, so glass is never stacked on glass.
    @Entry var isOnGlass = false
}

private struct NavigationGlassModifier<S: InsettableShape>: ViewModifier {
    let shape: S
    let interactive: Bool
    let isFilled: Bool
    let fallback: Color?
    let border: Color
    @Environment(\.isInsideCard) private var isInsideCard
    @Environment(\.isOnGlass) private var isOnGlass
    @Environment(\.isLiveRendering) private var isLiveRendering

    func body(content: Content) -> some View {
        let content = content.environment(\.isInsideCard, true).environment(\.isOnGlass, true)
        if #available(macOS 26.0, *), isLiveRendering, !isInsideCard, !isOnGlass {
            // The tint keeps dark mode dark: untinted glass on macOS 27 turns light gray over the window's glow.
            let glass = Glass.regular.tint(Theme.glassTint)
            content.glassEffect(isFilled ? .identity : interactive ? glass.interactive() : glass, in: shape)
        } else {
            content
                .background { if !isFilled { GlassFallback(shape: shape, fill: fallback, isPlain: isInsideCard || isOnGlass) } }
                .overlay(shape.strokeBorder(border, lineWidth: 1).allowsHitTesting(false))
        }
    }
}

private struct ButtonGlassModifier<S: InsettableShape>: ViewModifier {
    let shape: S
    let tint: Color?
    let fallback: Color?
    @Environment(\.isOnGlass) private var isOnGlass
    @Environment(\.isLiveRendering) private var isLiveRendering

    func body(content: Content) -> some View {
        if #available(macOS 26.0, *), isLiveRendering, !isOnGlass {
            content.glassEffect(Glass.regular.tint(tint ?? Theme.glassTint).interactive(), in: shape)
        } else {
            content.background { GlassFallback(shape: shape, fill: fallback, isPlain: isOnGlass) }
        }
    }
}

/// What stands in for glass: `fill` when given, a plain see-through fill on other surfaces, else the glass drawn by hand
/// (a bright pill with a soft shadow in light mode, a dark one with lit edges in dark mode).
private struct GlassFallback<S: InsettableShape>: View {
    let shape: S
    let fill: Color?
    let isPlain: Bool

    var body: some View {
        if fill != nil || isPlain {
            shape.fill(fill ?? Theme.controlFill)
        } else {
            shape.fill(Theme.glassFill.shadow(.drop(color: Theme.glassShadow, radius: 3, y: 1)))
                .overlay(shape.strokeBorder(LinearGradient(colors: [Theme.glassEdge, Theme.glassEdge.opacity(0.35), Theme.glassEdge.opacity(0.6)],
                                                           startPoint: .top, endPoint: .bottom), lineWidth: 0.5))
        }
    }
}

private struct NavigationSelectionModifier: ViewModifier {
    let isSelected: Bool
    let isHovering: Bool

    func body(content: Content) -> some View {
        let shape = SmoothRect()
        content
            .background(shape.fill(isSelected ? Theme.surfaceSelected : isHovering ? Theme.controlFill : .clear))
            .overlay(shape.strokeBorder(isSelected ? Theme.accent.opacity(0.6) : .clear, lineWidth: 1))
            .animation(Motion.hover, value: isHovering)
            .animation(Motion.snappy, value: isSelected)
    }
}

private struct DefaultGlassButtons: ViewModifier {
    @Environment(\.isLiveRendering) private var isLiveRendering

    func body(content: Content) -> some View {
        if #available(macOS 26.0, *), isLiveRendering {
            content.buttonStyle(.glass(Glass.regular.tint(Theme.glassTint).interactive())).buttonBorderShape(.capsule)
        } else {
            content.buttonBorderShape(.capsule)
        }
    }
}
