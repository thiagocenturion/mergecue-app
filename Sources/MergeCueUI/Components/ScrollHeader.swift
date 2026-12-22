import SwiftUI

// A header the content scrolls under (D138, owner request): what scrolls behind it stays visible but blurred, and comes
// into focus in a gradual transition at its bottom edge, instead of fading out at a line. The system's own scroll edge
// (`safeAreaBar` + `.soft`) blurs too, but on macOS it ends in a hard line, so the blur is drawn here.

extension View {
    /// Pins `header` above the scroll views in this view. On macOS 26 their content runs under it, blurred; on macOS 15
    /// and in offscreen snapshots the header sits above them and `scrollEdgeFade()` softens the edge.
    /// `overhang` is how far the blur reaches past the header at the sides, for content wider than it (shadow room).
    /// `fills` is off where the content sizes itself (the popover grows with its list).
    func scrollHeader<Header: View>(overhang: CGFloat = 8, fills: Bool = true, @ViewBuilder _ header: () -> Header) -> some View {
        modifier(ScrollHeaderModifier(overhang: overhang, fills: fills, header: header()))
    }
}

extension EnvironmentValues {
    /// How far the content runs up under a blurring header, up to the top of the area it may use; nil without one.
    /// `scrollEdgeFade()` lets it through and softens only its far end.
    @Entry var blurredHeaderReach: CGFloat?
}

private struct ScrollHeaderModifier<Header: View>: ViewModifier {
    let overhang: CGFloat
    let fills: Bool
    let header: Header
    @Environment(\.isLiveRendering) private var isLiveRendering
    @State private var headerHeight: CGFloat = 0
    @State private var safeTop: CGFloat = 0

    func body(content: Content) -> some View {
        if #available(macOS 26.0, *), isLiveRendering {
            content
                .frame(maxWidth: .infinity, maxHeight: fills ? .infinity : nil, alignment: .topLeading)
                .environment(\.blurredHeaderReach, headerHeight + safeTop)
                .scrollEdgeEffectHidden(true, for: .top)
                .safeAreaInset(edge: .top, alignment: .leading, spacing: 0) {
                    header
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background { HeaderBlur().padding(.horizontal, -overhang) }
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { headerHeight = $0 }
                }
                .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.top } action: { safeTop = $0 }
        } else {
            VStack(alignment: .leading, spacing: 0) {
                header
                content
            }
        }
    }
}

/// Glass without visible edges: full blur behind the header, easing out over its last points and a little below it.
@available(macOS 26.0, *)
private struct HeaderBlur: View {
    /// The transition's height, and how much of it lies below the header.
    private static let transition: CGFloat = 42
    private static let below: CGFloat = 24
    private static let sides: CGFloat = 20
    /// A header below other bars (the detail tabs) starts softly too.
    static let top: CGFloat = 16

    var body: some View {
        Color.clear
            // Plain glass turns white in an active window and hides the glow behind the header; the tint keeps it.
            .glassEffect(.regular.tint(Theme.headerTint), in: Rectangle())
            // Larger than the mask, so the glass's own lit rim stays outside it.
            .padding(-40)
            .mask { mask }
            .padding(.bottom, -Self.below)
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private var mask: some View {
        VStack(spacing: 0) {
            LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: Self.top)
            Color.black
            LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black.opacity(0.92), location: 0.35),
                                   .init(color: .black.opacity(0.4), location: 0.7), .init(color: .clear, location: 1)],
                           startPoint: .top, endPoint: .bottom)
                .frame(height: Self.transition)
        }
        .mask {
            HStack(spacing: 0) {
                LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing).frame(width: Self.sides)
                Color.black
                LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing).frame(width: Self.sides)
            }
        }
    }
}
