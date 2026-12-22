import SwiftUI

// MARK: - Buttons

/// Size of the MergeCue button styles. Heights are minimums: larger text (Settings › General › Text size) grows
/// the control instead of clipping its label.
enum ButtonSize {
    case small, compact, regular, tall, large

    var font: ThemeFont {
        switch self {
        case .small: .system(size: 12.5, weight: .semibold)
        case .compact: .system(size: 12.5, weight: .semibold)
        case .regular: .system(size: 13.5, weight: .semibold)
        case .tall: .system(size: 14.5, weight: .semibold)
        case .large: .system(size: 16, weight: .semibold)
        }
    }

    var height: CGFloat {
        switch self {
        case .small: 30
        case .compact: 34
        case .regular: 36
        case .tall: 46
        case .large: 50
        }
    }

    var horizontalPadding: CGFloat {
        switch self {
        case .small: 12
        case .compact: 11
        case .regular: 16
        case .tall: 16
        case .large: 22
        }
    }

    /// Vertical padding that only matters once scaled text is taller than `height`.
    var verticalPadding: CGFloat { 5 }
}

/// Primary action (CTA): a capsule of the text-safe brand gradient (#087EA3 → #1B6DF5 → #8452F5, ≥ 4.5:1 with
/// white) under interactive Liquid Glass (D41), white text, no stroke, no moving highlight.
struct GradientButtonStyle: ButtonStyle {
    var size: ButtonSize = .regular
    var fullWidth = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaledFont(size.font)
            .foregroundStyle(isEnabled ? Color.white : Theme.textSecondary)
            .padding(.horizontal, size.horizontalPadding + 6)
            .padding(.vertical, size.verticalPadding)
            .frame(minHeight: size.height)
            .frame(maxWidth: fullWidth ? .infinity : nil)
            .background(Capsule().fill(isEnabled ? AnyShapeStyle(Theme.actionGradient) : AnyShapeStyle(Color.clear)))
            .glassShape(Capsule(), tint: isEnabled ? Theme.blue : nil, fallback: isEnabled ? .clear : Theme.surfaceRaised)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(Motion.press, value: configuration.isPressed)
            .contentShape(Capsule())
    }
}

/// Secondary action: an interactive Liquid Glass capsule, no stroke.
struct SecondaryButtonStyle: ButtonStyle {
    var size: ButtonSize = .regular
    var fullWidth = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .modifier(SecondaryButtonLook(size: size, fullWidth: fullWidth, isEnabled: isEnabled, isPressed: configuration.isPressed))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(Motion.press, value: configuration.isPressed)
            .contentShape(Capsule())
    }
}

/// How `SecondaryButtonStyle` draws its label. A list card applies it to a stand-in label at rest, which is far
/// cheaper to build than a button, and swaps in the real button when the pointer reaches the card (D63).
struct SecondaryButtonLook: ViewModifier {
    var size: ButtonSize = .regular
    var fullWidth = false
    var isEnabled = true
    var isPressed = false

    func body(content: Content) -> some View {
        content
            .scaledFont(size.font)
            .foregroundStyle(isEnabled ? Theme.textPrimary : Theme.textSecondary)
            .padding(.horizontal, size.horizontalPadding + 4)
            .padding(.vertical, size.verticalPadding)
            .frame(minHeight: size.height)
            .frame(maxWidth: fullWidth ? .infinity : nil)
            .glassShape(Capsule(), fallback: isPressed ? Theme.surfaceHover : Theme.surfaceRaised)
    }
}

/// Gradient-text action ("✦ Fix now" in the popover): a glass capsule lightly tinted blue, no stroke.
struct OutlinedGradientButtonStyle: ButtonStyle {
    var size: ButtonSize = .small
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaledFont(size.font)
            .foregroundStyle(isEnabled ? AnyShapeStyle(Theme.actionTextGradient) : AnyShapeStyle(Theme.textSecondary))
            .padding(.horizontal, size.horizontalPadding + 4)
            .padding(.vertical, size.verticalPadding)
            .frame(minHeight: size.height)
            .glassShape(Capsule(), tint: Theme.blue.opacity(0.5), fallback: Theme.blue.opacity(configuration.isPressed ? 0.18 : 0.1))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(Motion.press, value: configuration.isPressed)
            .contentShape(Capsule())
    }
}

/// Status-tinted action ("Review patch" in mint): a glass capsule tinted with the status colour, its text variant
/// for the label, no stroke.
struct TintedOutlineButtonStyle: ButtonStyle {
    var color: Color
    var textColor: Color
    var size: ButtonSize = .small

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaledFont(size.font)
            .foregroundStyle(textColor)
            .padding(.horizontal, size.horizontalPadding + 4)
            .padding(.vertical, size.verticalPadding)
            .frame(minHeight: size.height)
            .glassShape(Capsule(), tint: color.opacity(0.6), fallback: color.opacity(configuration.isPressed ? 0.2 : 0.12))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(Motion.press, value: configuration.isPressed)
            .contentShape(Capsule())
    }
}

/// Round icon button (external link, •••, copy): a glass circle when `filled`, a bare icon otherwise.
struct IconButtonStyle: ButtonStyle {
    var size: CGFloat = 30
    var filled = true
    @State private var isHovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .modifier(IconButtonLook(size: size, filled: filled, isHighlighted: configuration.isPressed || isHovering,
                                     isPressed: configuration.isPressed))
            .scaleEffect(configuration.isPressed ? 0.92 : 1)
            .animation(Motion.press, value: configuration.isPressed)
            .contentShape(Circle())
            .onHover { hovering in withAnimation(Motion.hover) { isHovering = hovering } }
    }
}

/// How `IconButtonStyle` draws its label; also the look of a card's stand-in icon at rest (D63).
struct IconButtonLook: ViewModifier {
    var size: CGFloat = 30
    var filled = true
    /// Bare icons: the hover / press circle.
    var isHighlighted = false
    var isPressed = false
    @Environment(\.textScale) private var textScale

    func body(content: Content) -> some View {
        let side = size * max(1, textScale)
        let label = content
            .scaledFont(.system(size: size * 0.45, weight: .medium))
            .foregroundStyle(Theme.textSecondary)
            .frame(width: side, height: side)
        Group {
            if filled {
                label.glassShape(Circle(), fallback: isPressed ? Theme.surfaceHover : Theme.surfaceRaised)
            } else {
                label.background(Circle().fill(isHighlighted ? Theme.surfaceHover : .clear))
            }
        }
    }
}

/// Plain text/icon button that highlights on press (sidebar rows, footers).
struct PlainRowButtonStyle: ButtonStyle {
    /// Corner radius of the hit and focus shape (the system keyboard focus ring follows it).
    var cornerRadius: CGFloat = 8

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(SmoothRect(radius: cornerRadius))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

/// The four-point sparkle used on AI actions.
struct SparkleIcon: View {
    var size: CGFloat = 14

    var body: some View {
        Image(systemName: "sparkle")
            .scaledFont(.system(size: size, weight: .semibold))
            .accessibilityHidden(true)
    }
}

// MARK: - Pills, badges, dots

/// Capsule status pill: text in the status's text colour, tinted fill and border, optional dot or symbol
/// ("● Ready", "Waiting for agent"). With Differentiate Without Color the dot becomes `cueSymbol`.
struct StatusPill: View {
    var text: String
    var color: Color
    /// Label colour; pass the status's `…Text` token (defaults to `Theme.textPrimary`).
    var textColor: Color = Theme.textPrimary
    var symbol: String?
    var showsDot = false
    var size: CGFloat = 12.5
    /// Symbol shown instead of the dot when the user asked to differentiate without colour.
    var cueSymbol: String = "circle.fill"
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiateWithoutColor

    var body: some View {
        HStack(spacing: 6) {
            if showsDot {
                if differentiateWithoutColor {
                    Image(systemName: cueSymbol)
                        .scaledFont(.system(size: size * 0.8, weight: .semibold))
                        .foregroundStyle(color)
                } else {
                    Circle().fill(color).frame(width: size * 0.6, height: size * 0.6)
                }
            }
            if let symbol {
                Image(systemName: symbol)
                    .scaledFont(.system(size: size, weight: .semibold))
            }
            Text(text)
                .scaledFont(.system(size: size, weight: .semibold))
                .lineLimit(1)
        }
        .foregroundStyle(textColor)
        .padding(.horizontal, size * 0.85)
        .padding(.vertical, size * 0.38)
        .background(Capsule(style: .circular).fill(color.opacity(0.13)))
        .overlay(Capsule(style: .circular).strokeBorder(color.opacity(0.55), lineWidth: 1))
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
    }
}

/// Rounded count badge ("3" next to Inbox).
struct CountBadge: View {
    var count: Int
    var highlighted = false

    var body: some View {
        Text("\(count)")
            .scaledFont(.system(size: 11.5, weight: .semibold).monospacedDigit())
            .foregroundStyle(highlighted ? Theme.textPrimary : Theme.textSecondary)
            .padding(.horizontal, 7)
            .frame(minWidth: 22, minHeight: 20)
            .background(Capsule().fill(highlighted ? Theme.accent.opacity(0.28) : Theme.surfaceRaised))
            .contentTransition(.numericText())
            .animation(Motion.snappy, value: count)
    }
}

/// A coloured status glyph in a small filled circle ("!" for Needs you, "✓" for Ready). The glyph is white on the
/// light-mode fills and deep navy on the bright dark-mode fills (≥ 3:1 either way).
struct StatusGlyph: View {
    var symbol: String
    var color: Color
    var size: CGFloat = 18
    @Environment(\.textScale) private var textScale

    var body: some View {
        let side = size * textScale
        Image(systemName: symbol)
            .font(.system(size: side * 0.55, weight: .heavy))
            .foregroundStyle(Theme.onStatusFill)
            .frame(width: side, height: side)
            .background(Circle().fill(color))
            .accessibilityHidden(true)
    }
}

/// A thin circular progress ring (In progress). Spins in the app; static in snapshots and with Reduce Motion.
struct WorkingSpinner: View {
    var size: CGFloat = 26
    @State private var rotation: Double = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Circle().stroke(Theme.border, lineWidth: 2.5)
            Circle()
                .trim(from: 0, to: 0.7)
                .stroke(AngularGradient(colors: [Theme.violet.opacity(0.1), Theme.violet, Theme.cyan], center: .center),
                        style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                .rotationEffect(.degrees(reduceMotion ? 0 : rotation))
        }
        .frame(width: size, height: size)
        .onAppear { startSpinning() }
        .onChange(of: reduceMotion) { _, _ in startSpinning() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("In progress")
    }

    private func startSpinning() {
        guard !reduceMotion else {
            rotation = 0
            return
        }
        withAnimation(.linear(duration: 1.4).repeatForever(autoreverses: false)) { rotation = 360 }
    }
}

/// A section's coloured dot, or its symbol when the user asked to differentiate without colour.
struct SectionMarker: View {
    var section: PopoverSection
    var size: CGFloat = 10
    var glow = false
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiateWithoutColor

    var body: some View {
        Group {
            if differentiateWithoutColor {
                Image(systemName: Theme.symbol(section))
                    .scaledFont(.system(size: size * 1.2, weight: .semibold))
                    .foregroundStyle(Theme.color(section))
            } else {
                Circle()
                    .fill(Theme.color(section))
                    .frame(width: size, height: size)
                    .shadow(color: glow ? Theme.color(section).opacity(0.5) : .clear, radius: 4)
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Segmented controls and tabs

/// Capsule filter chips ("All", "Mine", "Reviewing"): Liquid Glass, the selected one tinted with the accent and
/// marked by a sliding highlight. No strokes or shadows (they drew hairlines at the capsule ends).
struct FilterChips<Value: Hashable>: View {
    var options: [(Value, String)]
    @Binding var selection: Value
    /// Smaller chips for the menu bar popover.
    var compact = false
    @Namespace private var highlight

    var body: some View {
        HStack(spacing: compact ? 6 : 10) {
            ForEach(Array(options.enumerated()), id: \.offset) { _, option in
                let isSelected = option.0 == selection
                Button {
                    withAnimation(Motion.snappy) { selection = option.0 }
                } label: {
                    Text(option.1)
                        .scaledFont(.system(size: compact ? 12 : 13, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected ? Color.white : Theme.textSecondary)
                        .padding(.horizontal, compact ? 13 : 20)
                        .padding(.vertical, compact ? 2 : 4)
                        .frame(minHeight: compact ? 26 : 32)
                        .background {
                            if isSelected {
                                Capsule()
                                    .fill(LinearGradient(colors: Palette.selectedChipStops.map { Color(hex: $0) }, startPoint: .top, endPoint: .bottom))
                                    .matchedGeometryEffect(id: "chip", in: highlight)
                            }
                        }
                        .glassShape(Capsule(), tint: isSelected ? Theme.accent : nil, fallback: isSelected ? .clear : Theme.surfaceRaised)
                        .contentShape(Capsule())
                }
                .buttonStyle(PressScaleButtonStyle())
                .accessibilityAddTraits(isSelected ? [.isSelected] : [])
            }
        }
    }
}

/// No chrome; shrinks a little while pressed.
struct PressScaleButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(Motion.press, value: configuration.isPressed)
    }
}

/// A segmented track with a highlighted selection (agent picker, Changes / Tests / Reply).
struct SegmentedTrack<Value: Hashable, Label: View>: View {
    var options: [Value]
    @Binding var selection: Value
    var height: CGFloat = 34
    var equalWidths = true
    @ViewBuilder var label: (Value, Bool) -> Label
    @Namespace private var highlight

    var body: some View {
        HStack(spacing: 4) {
            ForEach(options, id: \.self) { option in
                let isSelected = option == selection
                Button {
                    withAnimation(Motion.snappy) { selection = option }
                } label: {
                    label(option, isSelected)
                        .frame(maxWidth: equalWidths ? .infinity : nil)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 4)
                        .frame(minHeight: height)
                        .background {
                            if isSelected {
                                Capsule().fill(Theme.surfaceSelected)
                                    .matchedGeometryEffect(id: "segment", in: highlight)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(PressScaleButtonStyle())
                .accessibilityAddTraits(isSelected ? [.isSelected] : [])
            }
        }
        .padding(4)
        .glassShape(Capsule(), interactive: false, fallback: Theme.surfaceSunken)
    }
}

/// Underlined tabs (Conversation / Files / Checks / Timeline).
struct UnderlineTabs<Value: Hashable>: View {
    var options: [(Value, String, Int?)]
    @Binding var selection: Value

    var body: some View {
        VStack(spacing: 0) {
            // A narrow detail (D73) tightens the gaps before the row would push the panel wider than its column.
            ViewThatFits(in: .horizontal) {
                row(spacing: 22)
                row(spacing: 14)
                row(spacing: 8)
            }
            Rectangle().fill(Theme.divider).frame(height: 1)
        }
    }

    private func row(spacing: CGFloat) -> some View {
        HStack(spacing: spacing) {
            ForEach(Array(options.enumerated()), id: \.offset) { _, option in
                let isSelected = option.0 == selection
                Button {
                    selection = option.0
                } label: {
                    VStack(spacing: 9) {
                        HStack(spacing: 7) {
                            Text(option.1)
                                .scaledFont(.system(size: 14, weight: isSelected ? .semibold : .regular))
                                .foregroundStyle(isSelected ? Theme.textPrimary : Theme.textSecondary)
                            if let count = option.2 {
                                CountBadge(count: count)
                            }
                        }
                        .padding(.horizontal, 2)
                        Capsule()
                            .fill(isSelected ? AnyShapeStyle(Theme.brandGradient) : AnyShapeStyle(Color.clear))
                            .frame(height: 2.5)
                    }
                    .fixedSize()
                }
                .buttonStyle(PlainRowButtonStyle())
                .accessibilityLabel(option.2.map { "\(option.1), \($0)" } ?? option.1)
                .accessibilityAddTraits(isSelected ? [.isSelected] : [])
            }
            Spacer(minLength: 0)
        }
    }
}

// MARK: - Search

/// Rounded search field with a magnifying glass and a ⌘K hint.
struct SearchField: View {
    @Binding var text: String
    var prompt: String
    var showsShortcut = false
    var focus: FocusState<Bool>.Binding?

    @FocusState private var ownFocus: Bool

    private var isFieldFocused: Bool { focus?.wrappedValue ?? ownFocus }

    var body: some View {
        let shape = SmoothRect()
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .scaledFont(.system(size: 13, weight: .medium))
                .foregroundStyle(Theme.textSecondary)
                .accessibilityHidden(true)
            field
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Theme.textSecondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            } else if showsShortcut {
                HStack(spacing: 3) {
                    KeyCap("⌘")
                    KeyCap("K")
                }
                .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 6)
        .frame(minHeight: 36)
        .glassShape(Capsule(), interactive: false)
        .overlay {
            if isFieldFocused {
                shape.inset(by: -3).strokeBorder(Theme.focusRing, lineWidth: 2).allowsHitTesting(false)
            }
        }
    }

    @ViewBuilder
    private var field: some View {
        let base = TextField("Search", text: $text, prompt: Text(prompt).foregroundStyle(Theme.textSecondary))
            .textFieldStyle(.plain)
            .scaledFont(.system(size: 13.5))
            .foregroundStyle(Theme.textPrimary)
        if let focus {
            base.focused(focus)
        } else {
            base.focused($ownFocus)
        }
    }
}

struct KeyCap: View {
    var key: String
    init(_ key: String) { self.key = key }

    var body: some View {
        Text(key)
            .scaledFont(.system(size: 10.5, weight: .medium))
            .foregroundStyle(Theme.textSecondary)
            .frame(minWidth: 18, minHeight: 18)
            .glassShape(Capsule(), interactive: false, fallback: Theme.surfaceSunken)
    }
}

/// Thin horizontal divider in the theme colour.
struct ThemeDivider: View {
    var body: some View {
        Rectangle().fill(Theme.divider).frame(height: 1)
    }
}

/// A compact pull-down used by filter bars.
struct FilterMenu<Content: View>: View {
    var title: String
    var isActive: Bool
    @ViewBuilder var content: Content

    var body: some View {
        Menu {
            content
        } label: {
            HStack(spacing: 4) {
                Text(title).lineLimit(1)
                Image(systemName: "chevron.down").scaledFont(.system(size: 9, weight: .semibold))
            }
            .scaledFont(.system(size: 12, weight: .medium))
            .foregroundStyle(isActive ? Theme.accentText : Theme.textSecondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 3)
            .frame(minHeight: 26)
            .glassShape(Capsule(), tint: isActive ? Theme.accent : nil, fallback: isActive ? Theme.accent.opacity(0.12) : Theme.surfaceRaised)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel("\(title) filter")
    }
}
