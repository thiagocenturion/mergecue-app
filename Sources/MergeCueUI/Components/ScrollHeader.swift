import SwiftUI

// A header the content scrolls under (D138, owner request): what scrolls behind it stays visible but blurred, and comes
// into focus in a gradual transition at its bottom edge, instead of fading out at a line. The system's own scroll edge
// (`safeAreaBar` + `.soft`) blurs too, but on macOS it ends in a hard line, so the blur is drawn here.

extension View {
    /// Pins `header` above the scroll views in this view. On macOS 26 their content runs under it, blurred; on macOS 15,
    /// with Reduce Transparency and in offscreen snapshots the header sits above them and `scrollEdgeFade()` softens the edge.
    /// `overhang` is how far the blur reaches past the header at the sides, for content wider than it (shadow room).
    /// `fills` is off where the content sizes itself (the popover grows with its list).
    func scrollHeader<Header: View>(overhang: CGFloat = 8, fills: Bool = true, @ViewBuilder _ header: () -> Header) -> some View {
        modifier(ScrollHeaderModifier(overhang: overhang, fills: fills, header: header()))
    }
}

/// What a blurring header tells the scroll view under it.
@MainActor
@Observable
final class BlurredHeader {
    /// How far the content runs up under the header, up to the top of the area it may use.
    var reach: CGFloat { height + safeTop }
    fileprivate var height: CGFloat = 0
    fileprivate var safeTop: CGFloat = 0
}

extension EnvironmentValues {
    /// The blurring header above this scroll view; nil without one. `scrollEdgeFade()` lets the content through
    /// and softens only its far end.
    @Entry var blurredHeader: BlurredHeader?
}

private struct ScrollHeaderModifier<Header: View>: ViewModifier {
    let overhang: CGFloat
    let fills: Bool
    let header: Header
    @Environment(\.isLiveRendering) private var isLiveRendering
    /// macOS blurs nothing then: the blur would be a plain grey block over the content.
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var state = BlurredHeader()

    func body(content: Content) -> some View {
        if #available(macOS 26.0, *), isLiveRendering, !reduceTransparency {
            content
                .frame(maxWidth: .infinity, maxHeight: fills ? .infinity : nil, alignment: .topLeading)
                .environment(\.blurredHeader, state)
                .scrollEdgeEffectHidden(true, for: .top)
                .safeAreaInset(edge: .top, alignment: .leading, spacing: 0) {
                    header
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background { HeaderBlur().padding(.horizontal, -overhang) }
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { state.height = $0 }
                }
                .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.top } action: { state.safeTop = $0 }
        } else {
            VStack(alignment: .leading, spacing: 0) {
                header
                content
            }
        }
    }
}

/// Blur without visible edges and without any colour: full blur behind the header, easing out over its last points and a little below it.
/// Always there: fading it in with the scroll showed sharp text behind the header for a moment (owner, 2026-12-22).
@available(macOS 26.0, *)
private struct HeaderBlur: View {
    /// The transition's height, and how much of it lies below the header.
    private static let transition: CGFloat = 42
    private static let below: CGFloat = 24
    private static let sides: CGFloat = 20
    /// A header below other bars (the detail tabs) starts softly too.
    static let top: CGFloat = 16

    var body: some View {
        // Not glass: every glass adds light of its own, and the header showed as a coloured block (owner, 2026-12-22).
        BackdropBlur()
            // Larger than the mask, so the blur's own edges stay outside it.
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
