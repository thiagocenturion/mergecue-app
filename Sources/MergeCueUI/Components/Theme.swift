import AppKit
import MergeCueCore
import SwiftUI

/// Design tokens of MergeCue (owner mockups in `Design/mockups/`): deep navy/graphite surfaces in dark mode, a
/// cool off-white variant in light mode, the icon's cyan → blue → violet gradient for primary actions and one colour
/// per status (Needs you, Waiting for agent, In progress, Ready). Every colour is appearance-aware; views never
/// hard-code hex values.
enum Theme {
    // MARK: Surfaces

    /// Window background (behind the columns).
    static let windowBackground = Palette.windowBackground.color
    /// Sidebar column.
    static let sidebarBackground = Palette.sidebarBackground.color
    /// The content column (between sidebar and detail).
    static let contentBackground = Palette.contentBackground.color
    /// Cards and panels.
    static let surface = Palette.surface.color
    /// Nested areas inside cards (code, command fields, quotes).
    static let surfaceSunken = Palette.surfaceSunken.color
    /// Raised controls on cards (secondary buttons, segmented tracks).
    static let surfaceRaised = Palette.surfaceRaised.color
    /// Hovered rows.
    static let surfaceHover = Palette.surfaceHover.color
    /// Selected card / navigation item.
    static let surfaceSelected = Palette.surfaceSelected.color
    static let cardFill = Palette.cardFill.color
    static let controlFill = Palette.controlFill.color
    static let glassTint = Palette.glassTint.color
    static let headerTint = Palette.headerTint.color
    static let glassFill = Palette.glassFill.color
    static let glassEdge = Palette.glassEdge.color
    static let glassShadow = Palette.glassShadow.color
    /// The popover body.
    static let popoverBackground = Palette.popoverBackground.color
    /// Terminal-style preview panel (dark in both appearances, like a real terminal).
    static let terminalBackground = Palette.terminalBackground.color

    /// 1 px card borders (~8 % white in dark mode; much stronger with Increase Contrast).
    static let border = Palette.border.color
    static let borderStrong = Palette.borderStrong.color
    static let divider = Palette.divider.color
    /// Boundary of buttons, fields and filter chips (≥ 3:1 against the surrounding surface).
    static let controlBorder = Palette.controlBorder.color
    /// Keyboard focus ring (full opacity, ≥ 3:1 on every surface).
    static let focusRing = Palette.focusRing.color

    // MARK: Text

    static let textPrimary = Palette.textPrimary.color
    static let textSecondary = Palette.textSecondary.color
    static let textTertiary = Palette.textTertiary.color

    // MARK: Status and brand

    /// Brand accent between the icon's cyan and violet (selection, links, focus). Use `accentText` for text.
    static let accent = Palette.accent.color
    static let cyan = Palette.cyan.color
    static let blue = Palette.blue.color
    static let violet = Palette.violet.color
    /// "Needs you" (red/pink).
    static let needs = Palette.needs.color
    /// "Waiting for agent" (amber).
    static let waiting = Palette.waiting.color
    /// "In progress" (violet → cyan).
    static let working = violet
    /// "Ready" / success (the icon's mint dot).
    static let mint = Palette.mint.color
    /// Warnings that are not errors (rate limited, unconfirmed mapping, stale).
    static let attention = waiting
    static let critical = Palette.critical.color

    /// Text in a status colour (links, chips, pills, tinted buttons): ≥ 4.5:1 on every surface and on the status tint.
    static let accentText = Palette.accentText.color
    static let cyanText = Palette.cyanText.color
    static let violetText = Palette.violetText.color
    static let needsText = Palette.needsText.color
    static let waitingText = Palette.waitingText.color
    static let attentionText = waitingText
    static let mintText = Palette.mintText.color
    static let criticalText = Palette.criticalText.color
    /// Glyphs drawn on a status fill (white in light mode, deep navy on the bright dark-mode fills).
    static let onStatusFill = Palette.onStatusFill.color

    /// Diff rows.
    static let diffAddedBackground = Palette.diffAddedBackground.color
    static let diffRemovedBackground = Palette.diffRemovedBackground.color
    static let diffAddedText = Palette.diffAddedText.color
    static let diffRemovedText = Palette.diffRemovedText.color

    /// Syntax-ish accents for code (keywords / types) — deliberately light-touch.
    static let codeKeyword = Palette.codeKeyword.color
    static let codeType = Palette.codeType.color

    /// The icon's gradient (#38C8F5 → #3B82F6 → #8B5CF6) for decoration: borders, underlines, icons.
    static let gradientStops: [Color] = Palette.brandStops.map { Color(hex: $0) }
    static let brandGradient = LinearGradient(colors: gradientStops, startPoint: .leading, endPoint: .trailing)
    static let brandGradientDiagonal = LinearGradient(colors: gradientStops, startPoint: .topLeading, endPoint: .bottomTrailing)
    /// Fill behind white text (primary buttons): the brand hues deepened to ≥ 4.5:1 with white at every point.
    static let actionGradient = LinearGradient(colors: Palette.actionStops.map { Color(hex: $0) }, startPoint: .leading, endPoint: .trailing)
    /// Text or icon in the brand gradient on light surfaces ("✦ Fix now" outline button).
    static let actionTextGradient = LinearGradient(colors: [cyanText, accentText], startPoint: .leading, endPoint: .trailing)

    static func color(_ tone: Tone) -> Color {
        switch tone {
        case .neutral: textSecondary
        case .attention: waiting
        case .critical: critical
        case .progress: violet
        case .success: mint
        }
    }

    /// Text in a tone's colour (≥ 4.5:1 on surfaces and on `tint(tone)`).
    static func textColor(_ tone: Tone) -> Color {
        switch tone {
        case .neutral: textSecondary
        case .attention: waitingText
        case .critical: criticalText
        case .progress: violetText
        case .success: mintText
        }
    }

    /// Subtle background for chips, pills and callouts.
    static func tint(_ tone: Tone) -> Color {
        color(tone).opacity(tone == .neutral ? 0.12 : 0.14)
    }

    /// The colour of a popover / inbox section.
    static func color(_ section: PopoverSection) -> Color {
        switch section {
        case .needsYou: needs
        case .inProgress: cyan
        case .ready: mint
        }
    }

    /// Text in a section's colour.
    static func textColor(_ section: PopoverSection) -> Color {
        switch section {
        case .needsYou: needsText
        case .inProgress: cyanText
        case .ready: mintText
        }
    }

    /// Shape cue that goes with a section's colour (Differentiate Without Color, legends).
    static func symbol(_ section: PopoverSection) -> String {
        switch section {
        case .needsYou: "exclamationmark.circle.fill"
        case .inProgress: "progress.indicator"
        case .ready: "checkmark.circle.fill"
        }
    }

    static func adaptive(light: UInt32, dark: UInt32, lightAlpha: CGFloat = 1, darkAlpha: CGFloat = 1) -> Color {
        ColorToken(light: light, dark: dark, lightAlpha: lightAlpha, darkAlpha: darkAlpha).color
    }

    static func adaptiveNSColor(light: UInt32, dark: UInt32, lightAlpha: CGFloat = 1, darkAlpha: CGFloat = 1) -> NSColor {
        ColorToken(light: light, dark: dark, lightAlpha: lightAlpha, darkAlpha: darkAlpha).nsColor
    }

    static func isDark(_ appearance: NSAppearance) -> Bool {
        ThemeAppearance.isDark(appearance)
    }

    // MARK: Type (scaled with Settings › General › Text size through `scaledFont(_:)`)

    /// "Good afternoon, Thiago".
    static let largeTitle = ThemeFont(size: 30, weight: .bold)
    /// Task and review headlines ("Patch ready for review").
    static let screenTitle = ThemeFont(size: 28, weight: .bold)
    static let panelTitle = ThemeFont(size: 19, weight: .semibold)
    static let cardTitle = ThemeFont(size: 15, weight: .semibold)
    static let body = ThemeFont(size: 13.5)
    static let bodyMedium = ThemeFont(size: 13.5, weight: .medium)
    static let meta = ThemeFont(size: 12.5)
    static let caption = ThemeFont(size: 11.5)
    static let mono = ThemeFont(size: 12, design: .monospaced)
    static let monoSmall = ThemeFont(size: 11.5, design: .monospaced)

    // MARK: Metrics

    static let popoverWidth: CGFloat = 440
    static let popoverMaxHeight: CGFloat = 720
    /// The one corner radius of every rectangular container (D41). SwiftUI caps a corner at half the shorter side,
    /// so small elements with it become capsules.
    static let radius: CGFloat = 32
    /// Inner padding of cards and rows: enough room inside 32 pt corners (D49).
    static let cardPadding: CGFloat = 20
    static let cornerRadius: CGFloat = radius
    static let cardRadius: CGFloat = radius
    static let controlRadius: CGFloat = radius
    static let sidebarWidth: CGFloat = 232
    /// Icon-only sidebar used when the window is narrower than `MainWindowMetrics.compactSidebarThreshold`.
    static let compactSidebarWidth: CGFloat = 76
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: opacity)
    }
}

extension NSColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255,
                  alpha: alpha)
    }
}

extension View {
    /// The standard container (D137): a flat fill with a thin border and 32 pt corners.
    func cardBackground(_ fill: Color = Theme.cardFill, border: Color = Theme.border) -> some View {
        modifier(NestingAwareCard(tint: nil, surface: CardSurface(tint: nil, fill: fill, border: border)))
    }

    /// A card, optionally tinted (status callouts): the surface with a little of the colour in its fill and border.
    func cardSurface(tint: Color? = nil) -> some View {
        modifier(NestingAwareCard(tint: tint, surface: CardSurface(tint: tint)))
    }

    /// A selectable row or card (inbox cards, lists, navigation): blue fill and border when selected, lifting slightly
    /// on hover. `glass` is for the cards of the Reviews and
    /// Pull requests grids, which float on the board and are dragged around it (D137).
    func selectableCard(isSelected: Bool, isHovering: Bool = false, glass: Bool = false) -> some View {
        modifier(SelectableCardModifier(isSelected: isSelected, isHovering: isHovering, glass: glass))
    }

    /// For what floats over other content (banners, corner notices): an opaque backing, since cards and controls are
    /// see-through and the text under them would show.
    func floatingBacking() -> some View {
        background(SmoothRect().fill(Theme.surface))
    }

    /// The flat fill of a control (capsule buttons, circles, tracks).
    func controlSurface<S: InsettableShape>(_ shape: S, fill: Color = Theme.controlFill) -> some View {
        background(shape.fill(fill))
    }

    /// Room for card shadows inside a vertical `ScrollView`, which clips to its bounds: the scroll view grows by
    /// `inset` on each side and its content is inset by the same amount, so the layout doesn't move but shadows
    /// at the left and right edges are no longer cut off. Apply to the `ScrollView`.
    func shadowRoom(_ inset: CGFloat = 16) -> some View {
        contentMargins(.horizontal, inset, for: .scrollContent)
            .padding(.horizontal, -inset)
    }

    /// The same for a horizontal `ScrollView` (a chip rail), which is only as tall as its content: room above and
    /// about twice as much below, where shadows fall, cancelled outside so the layout doesn't move.
    func shadowRail(top: CGFloat = 16, bottom: CGFloat = 32) -> some View {
        contentMargins(.top, top, for: .scrollContent)
            .contentMargins(.bottom, bottom, for: .scrollContent)
            .padding(.top, -top)
            .padding(.bottom, -bottom)
    }
}

/// A grouped container with a title, used by detail panes.
struct Card<Content: View>: View {
    var title: String?
    var systemImage: String?
    var trailing: AnyView?
    @ViewBuilder var content: Content

    init(_ title: String? = nil, systemImage: String? = nil, trailing: AnyView? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.systemImage = systemImage
        self.trailing = trailing
        self.content = content()
    }

    var body: some View {
        CardView {
            inner
        }
    }

    private var inner: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let title {
                HStack(spacing: 8) {
                    if let systemImage {
                        Image(systemName: systemImage)
                            .scaledFont(.system(size: 14, weight: .medium))
                            .foregroundStyle(Theme.textSecondary)
                            .accessibilityHidden(true)
                    }
                    Text(title)
                        .scaledFont(Theme.cardTitle)
                        .foregroundStyle(Theme.textPrimary)
                    Spacer(minLength: 8)
                    if let trailing { trailing }
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
            }
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Small capsule with a symbol and text, colored by tone.
struct Chip: View {
    var text: String
    var symbol: String?
    var tone: Tone = .neutral

    var body: some View {
        HStack(spacing: 4) {
            if let symbol {
                Image(systemName: symbol)
                    .imageScale(.small)
                    .accessibilityHidden(true)
            }
            Text(text)
                .lineLimit(1)
        }
        .scaledFont(.system(size: 11, weight: .medium))
        .foregroundStyle(Theme.textColor(tone))
        .padding(.horizontal, 7)
        .padding(.vertical, 2.5)
        .background(Capsule().fill(Theme.tint(tone)))
    }
}

/// The persistent badge shown whenever the data is not live ("Preview data", "Demo data").
struct ModeBadge: View {
    var mode: BackendMode
    var compact = false

    var body: some View {
        if let text = mode.badgeText {
            HStack(spacing: 4) {
                Image(systemName: mode == .preview ? "eye.trianglebadge.exclamationmark" : "shippingbox")
                    .imageScale(.small)
                    .accessibilityHidden(true)
                if !compact { Text(text) }
            }
            .scaledFont(.system(size: 10.5, weight: .semibold))
            .foregroundStyle(Theme.waitingText)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(Theme.waiting.opacity(0.12)))
            .overlay(Capsule(style: .circular).strokeBorder(Theme.waiting.opacity(0.6), lineWidth: 0.75))
            .help(mode.explanation)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(text)
            .accessibilityHint(mode.explanation)
        }
    }
}

/// The small app mark (the approved icon when available, otherwise a gradient glyph).
struct AppMark: View {
    var size: CGFloat = 18

    var body: some View {
        Group {
            if let image = AppIconImage.image {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
            } else {
                RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                    .fill(Color(hex: 0x111827))
                    .overlay(Image(systemName: "forward.end.fill").scaledFont(.system(size: size * 0.5)).foregroundStyle(Theme.brandGradient))
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// The approved app icon: the bundle's icon inside the app, otherwise the copy shipped with MergeCueUI.
enum AppIconImage {
    static let image: NSImage? = {
        if Bundle.main.bundleIdentifier != nil, Bundle.main.bundleURL.pathExtension == "app",
           let icon = NSImage(named: NSImage.applicationIconName), icon.isValid {
            return icon
        }
        return Bundle.module.image(forResource: "AppMark")
    }()
}

extension EnvironmentValues {
    /// Off in offscreen snapshots, which can't capture what the window server draws (the moving glow, materials).
    @Entry public var isLiveRendering = true
    /// Off in offscreen renders: animated scrolls only advance while the window is on an awake display, so a
    /// focus scroll (D51) jumps instead.
    @Entry var animatesFocusScroll = true
}

struct CardSurface: ViewModifier {
    let tint: Color?
    var fill: Color = Theme.cardFill
    var border: Color = Theme.border

    func body(content: Content) -> some View {
        let shape = SmoothRect()
        content
            .background(shape.fill(tint.map { $0.opacity(0.08) } ?? .clear))
            .background(shape.fill(fill))
            .overlay(shape.strokeBorder(tint.map { $0.opacity(0.3) } ?? border, lineWidth: 1))
    }
}

private struct SelectableCardModifier: ViewModifier {
    let isSelected: Bool
    let isHovering: Bool
    let glass: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let shape = SmoothRect()
        surface(content)
            .overlay(shape.strokeBorder(isSelected ? Theme.accent.opacity(0.6) : !glass ? Theme.border : .clear, lineWidth: 1))
            .scaleEffect(isHovering && !reduceMotion ? 1.006 : 1)
            .animation(Motion.hover, value: isHovering)
            .animation(Motion.snappy, value: isSelected)
    }

    @ViewBuilder private func surface(_ content: Content) -> some View {
        let shape = SmoothRect()
        if glass {
            content
                .background(shape.fill(isSelected ? Theme.surfaceSelected : .clear))
                .navigationGlass(shape, isFilled: isSelected, fallback: isHovering ? Theme.surfaceHover : Theme.cardFill, border: Theme.border)
        } else {
            content
                // Hovering lightens an idle card instead of filling it, so the glow keeps showing through.
                .background(shape.fill(isHovering && !isSelected ? Theme.controlFill.opacity(0.6) : .clear))
                .background(shape.fill(isSelected ? Theme.surfaceSelected : Theme.cardFill))
        }
    }
}

/// The container shape (D41/D42): continuous rounded corners while they fit, and an exact capsule / circle once the
/// corner smoothing (about 1.53 × the radius per side) would reach the middle of the shorter side. A `.continuous` RoundedRectangle whose radius reaches half the height
/// leaves straight slivers at its ends, which a stroke drew as 1 pt hairlines.
nonisolated struct SmoothRect: InsettableShape {
    /// `Theme.radius`.
    var radius: CGFloat = 32
    var insetAmount: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let box = rect.insetBy(dx: insetAmount, dy: insetAmount)
        let half = min(box.width, box.height) / 2
        let corner = max(0, radius - insetAmount)
        // A continuous corner's smoothing runs about 1.53 × the radius along each side; once the two corners of a
        // side would meet, draw an exact capsule instead of letting the curves overlap into slivers.
        if corner * 1.53 >= half {
            return Capsule(style: .circular).path(in: box)
        }
        return RoundedRectangle(cornerRadius: corner, style: .continuous).path(in: box)
    }

    func inset(by amount: CGFloat) -> SmoothRect {
        var copy = self
        copy.insetAmount += amount
        return copy
    }
}
