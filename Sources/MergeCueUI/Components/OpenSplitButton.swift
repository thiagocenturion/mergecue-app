import SwiftUI

/// The handoff's primary "Open in <agent> | ⌄" capsule (D71): the main part opens the agent, the chevron picks
/// where (Terminal or the desktop app). The chevron stays usable while Open is disabled, so the owner can switch to
/// a target that works.
struct OpenSplitButton<Label: View, MenuContent: View>: View {
    var isEnabled: Bool
    var fullWidth: Bool
    /// False when another action is the bar's primary (B3: "Fix Registration"): a plain glass capsule, no gradient.
    var prominent: Bool = true
    var help: String
    var action: () -> Void
    @ViewBuilder var label: Label
    @ViewBuilder var menu: MenuContent

    private var foreground: Color { isEnabled ? (prominent ? .white : Theme.textPrimary) : Theme.textSecondary }
    private var filled: Bool { isEnabled && prominent }

    var body: some View {
        HStack(spacing: 0) {
            Button(action: action) {
                label
                    .scaledFont(ButtonSize.tall.font)
                    .foregroundStyle(foreground)
                    .lineLimit(1)
                    .padding(.leading, ButtonSize.tall.horizontalPadding + 6)
                    .padding(.trailing, 12)
                    .padding(.vertical, ButtonSize.tall.verticalPadding)
                    .frame(minHeight: ButtonSize.tall.height)
                    .frame(maxWidth: fullWidth ? .infinity : nil)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressScaleButtonStyle())
            .disabled(!isEnabled)
            .help(help)
            Rectangle().fill(foreground.opacity(0.3)).frame(width: 1, height: 22).accessibilityHidden(true)
            Menu {
                menu
            } label: {
                Image(systemName: "chevron.down")
                    .scaledFont(.system(size: 12.5, weight: .bold))
                    .foregroundStyle(foreground)
                    .frame(width: 42, height: ButtonSize.tall.height)
                    .contentShape(Rectangle())
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("Open in Terminal or in the desktop app")
            .accessibilityLabel("Where to open the agent")
        }
        .fixedSize(horizontal: !fullWidth, vertical: true)
        .background(Capsule().fill(filled ? AnyShapeStyle(Theme.actionGradient) : AnyShapeStyle(Color.clear)))
        .glassShape(Capsule(), tint: filled ? Theme.blue : nil, fallback: filled ? .clear : Theme.surfaceRaised)
        .contentShape(Capsule())
    }
}
