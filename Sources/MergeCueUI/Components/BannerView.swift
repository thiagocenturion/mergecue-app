import SwiftUI

/// Transient message. Announced to VoiceOver when shown (AppModel.showBanner); critical ones stay until dismissed,
/// and the others' timer pauses while the pointer is over the banner or keyboard focus is inside it.
struct BannerView: View {
    let banner: Banner
    var onHold: (Bool) -> Void = { _ in }
    /// Runs the banner's button (`Banner.action`), such as Undo.
    var onAction: () -> Void = {}
    var onDismiss: () -> Void
    @State private var isHovering = false
    @FocusState private var dismissFocused: Bool
    @FocusState private var actionFocused: Bool

    var body: some View {
        let color = banner.tone == .neutral ? Theme.accent : Theme.color(banner.tone)
        HStack(alignment: .top, spacing: 9) {
            Image(systemName: symbol)
                .foregroundStyle(color)
                .accessibilityHidden(true)
            Text(banner.message)
                .scaledFont(.system(size: 12.5))
                .foregroundStyle(Theme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let action = banner.action {
                Button(action.title, action: onAction)
                    .buttonStyle(.borderless)
                    .scaledFont(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                    .focused($actionFocused)
            }
            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .scaledFont(.system(size: 10, weight: .bold))
                    .foregroundStyle(Theme.textSecondary)
                    .frame(minWidth: 18, minHeight: 18)
            }
            .buttonStyle(PlainRowButtonStyle())
            .focused($dismissFocused)
            .accessibilityLabel("Dismiss message")
        }
        .padding(.horizontal, Theme.cardPadding)
        .padding(.vertical, 10)
        .cardSurface(tint: color)
        .floatingBacking()
        .onHover { hovering in
            isHovering = hovering
            onHold(hovering || dismissFocused || actionFocused)
        }
        .onChange(of: dismissFocused) { _, focused in onHold(focused || actionFocused || isHovering) }
        .onChange(of: actionFocused) { _, focused in onHold(focused || dismissFocused || isHovering) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(toneLabel): \(banner.message)")
    }

    private var toneLabel: String {
        switch banner.tone {
        case .critical: "Error"
        case .attention: "Warning"
        case .success: "Done"
        case .neutral, .progress: "Message"
        }
    }

    private var symbol: String {
        switch banner.tone {
        case .critical: "exclamationmark.octagon.fill"
        case .attention: "exclamationmark.triangle.fill"
        case .success: "checkmark.circle.fill"
        case .neutral, .progress: "info.circle.fill"
        }
    }
}
