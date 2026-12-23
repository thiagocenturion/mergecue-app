import SwiftUI

/// Which ends of a scroll view have content scrolled out of sight.
struct ScrollHiddenEdges: Equatable {
    /// Content hidden above (vertical) or left (horizontal) of the visible area.
    var leading = false
    /// Content hidden below (vertical) or right (horizontal) of the visible area.
    var trailing = false

    /// Rounding slack, so a scroll view resting at an end never reports a hidden sliver.
    static let tolerance: CGFloat = 1

    init(leading: Bool = false, trailing: Bool = false) {
        self.leading = leading
        self.trailing = trailing
    }

    /// The hidden ends along `axis`, from the scroll offset, the visible size, the content size and the insets
    /// (content margins count as content: resting at a margin is resting at the end).
    init(offset: CGFloat, visible: CGFloat, content: CGFloat, insetBefore: CGFloat, insetAfter: CGFloat) {
        leading = offset > -insetBefore + Self.tolerance
        trailing = offset + visible < content + insetAfter - Self.tolerance
    }

    init(_ geometry: ScrollGeometry, axis: Axis) {
        switch axis {
        case .vertical:
            self.init(offset: geometry.contentOffset.y, visible: geometry.containerSize.height,
                      content: geometry.contentSize.height,
                      insetBefore: geometry.contentInsets.top, insetAfter: geometry.contentInsets.bottom)
        case .horizontal:
            self.init(offset: geometry.contentOffset.x, visible: geometry.containerSize.width,
                      content: geometry.contentSize.width,
                      insetBefore: geometry.contentInsets.leading, insetAfter: geometry.contentInsets.trailing)
        }
    }
}

/// Fades content out over `length` points at the ends of a scroll view where more content is scrolled out of sight,
/// so cards meet the edge in a soft fade instead of a hard cut line (ux-audit B7, V2). An end with nothing hidden
/// stays sharp. Apply directly to the `ScrollView`, before `shadowRoom()` / `shadowRail()`, so the mask covers the
/// room those make for shadows.
struct ScrollEdgeFade: ViewModifier {
    var axis: Axis
    var length: CGFloat
    /// The scroll view also scrolls sideways: what goes out on the left fades too.
    var sideways = false
    @State private var hidden = ScrollHiddenEdges()
    @State private var hidesLeft = false
    @Environment(\.blurredHeader) private var blurredHeader

    func body(content: Content) -> some View {
        content
            // A scroll view inside this one isn't under the header.
            .environment(\.blurredHeader, axis == .vertical ? nil : blurredHeader)
            .onScrollGeometryChange(for: ScrollHiddenEdges.self) { ScrollHiddenEdges($0, axis: axis) } action: { _, edges in
                hidden = edges
            }
            .onScrollGeometryChange(for: Bool.self) { sideways && ScrollHiddenEdges($0, axis: .horizontal).leading } action: { _, hides in
                hidesLeft = hides
            }
            .mask {
                Group {
                    if sideways { mask.mask { leftFade } } else { mask }
                }
                .padding(.top, -headerReach)
            }
    }

    private var leftFade: some View {
        HStack(spacing: 0) {
            LinearGradient(colors: [.black.opacity(hidesLeft ? 0 : 1), .black], startPoint: .leading, endPoint: .trailing)
                .frame(width: 28)
            Rectangle().fill(.black)
        }
        .animation(.easeOut(duration: 0.18), value: hidesLeft)
    }

    /// The content continues under a blurring header (`scrollHeader`), beyond the scroll view's own frame: the mask
    /// reaches up there too and fades the far end, behind the header.
    private var headerReach: CGFloat { axis == .vertical ? blurredHeader?.reach ?? 0 : 0 }

    @ViewBuilder private var mask: some View {
        let layout = axis == .vertical ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
        let (start, end): (UnitPoint, UnitPoint) = axis == .vertical ? (.top, .bottom) : (.leading, .trailing)
        let startLength = headerReach > 0 ? max(length, 24) : length
        layout {
            // Behind a header the content is gone before the blur itself fades out, so no sharp text shows above it.
            if headerReach > 0 { Color.clear.frame(height: 12) }
            LinearGradient(colors: [.black.opacity(hidden.leading ? 0 : 1), .black], startPoint: start, endPoint: end)
                .frame(width: axis == .horizontal ? length : nil, height: axis == .vertical ? startLength : nil)
            Rectangle().fill(.black)
            LinearGradient(colors: [.black, .black.opacity(hidden.trailing ? 0 : 1)], startPoint: start, endPoint: end)
                .frame(width: axis == .horizontal ? length : nil, height: axis == .vertical ? length : nil)
        }
        .animation(.easeOut(duration: 0.18), value: hidden)
    }
}

extension View {
    /// Soft edges where content is scrolled out of sight (see `ScrollEdgeFade`). Apply to the `ScrollView`.
    func scrollEdgeFade(_ axis: Axis = .vertical, length: CGFloat = 16, sideways: Bool = false) -> some View {
        modifier(ScrollEdgeFade(axis: axis, length: length, sideways: sideways))
    }
}
