import AppKit
import SwiftUI

/// A draggable split line between two columns (D49): hover shows the left/right resize cursor and a highlighted
/// grabber; dragging resizes the controlled pane within `range`; double-click restores the default width.
struct SplitDivider: View {
    static let thickness: CGFloat = 12
    /// Width of the controlled pane.
    @Binding var width: CGFloat
    var range: ClosedRange<CGFloat>
    /// True when the controlled pane is left of the line (dragging right grows it), false when it is on the right.
    var controlsLeadingPane: Bool
    var onReset: () -> Void
    var onCommit: () -> Void

    @State private var isHovering = false
    @State private var dragStart: CGFloat?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let active = isHovering || dragStart != nil
        ZStack {
            Rectangle().fill(Color.clear)
            Capsule()
                .fill(active ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Theme.divider))
                .frame(width: active ? 3 : 1)
                .frame(maxHeight: active ? 72 : .infinity)
                .padding(.vertical, active ? 0 : 24)
                .shadow(color: Theme.accent.opacity(active ? 0.45 : 0), radius: 6)
                .animation(reduceMotion ? nil : Motion.hover, value: active)
        }
        .frame(width: Self.thickness)
        .contentShape(Rectangle())
        .onHover { hovering in
            // A drag passing over the line (a card or a group being moved, D74) is not the owner aiming at it, and
            // macOS reports no exit until the drag ends: the line would stay lit. Hovers with a button down are
            // ignored; its own resize starts from a hover that came first.
            if hovering, dragStart == nil, NSEvent.pressedMouseButtons != 0 { return }
            guard hovering != isHovering else { return }
            isHovering = hovering
            if hovering { NSCursor.resizeLeftRight.push() } else { NSCursor.pop() }
        }
        // A missed exit is corrected by the next pointer move that isn't over the line.
        .onContinuousHover { phase in
            if case .ended = phase, isHovering, dragStart == nil {
                isHovering = false
                NSCursor.pop()
            }
        }
        .onDisappear { if isHovering { NSCursor.pop() } }
        .gesture(
            DragGesture(minimumDistance: 1, coordinateSpace: .global)
                .onChanged { value in
                    let start = dragStart ?? width
                    if dragStart == nil { dragStart = start }
                    let delta = controlsLeadingPane ? value.translation.width : -value.translation.width
                    width = min(max(start + delta, range.lowerBound), range.upperBound)
                }
                .onEnded { _ in
                    dragStart = nil
                    onCommit()
                }
        )
        .onTapGesture(count: 2) { withAnimation(Motion.smooth) { onReset() } }
        .help("Drag to resize. Double-click to restore.")
        .accessibilityElement()
        .accessibilityLabel("Column divider")
        .accessibilityValue("\(Int(width)) points")
        .accessibilityAdjustableAction { direction in
            let step: CGFloat = controlsLeadingPane ? 20 : -20
            switch direction {
            case .increment: width = min(max(width + step, range.lowerBound), range.upperBound)
            case .decrement: width = min(max(width - step, range.lowerBound), range.upperBound)
            @unknown default: break
            }
            onCommit()
        }
    }
}

/// The narrowest a split view's column gets (D146). `base` is measured at the default text size; larger text needs about
/// half of its growth in width (the rest wraps).
nonisolated enum SplitMetrics {
    static func minimum(_ base: CGFloat, textScale: CGFloat) -> CGFloat {
        (base * (1 + max(0, textScale - 1) / 2)).rounded(.up)
    }
}

extension AppModel {
    /// The saved width of a split pane (`key` per screen), nil for the default.
    public func splitWidth(_ key: String) -> CGFloat? {
        splitWidths[key].map { CGFloat($0) }
    }

    public func setSplitWidth(_ key: String, _ width: CGFloat?) {
        splitWidths[key] = width.map(Double.init)
    }
}
