import AppKit
import SwiftUI

/// A draggable split line between two columns (D49): hover shows the left/right resize cursor and a highlighted
/// grabber; dragging resizes the controlled pane; double-click restores the default width. Screens use `SplitLine`.
struct SplitDivider: View {
    static let thickness: CGFloat = SplitLayout.line
    /// Width of the controlled pane as shown.
    var width: CGFloat
    var range: ClosedRange<CGFloat>
    /// True when the controlled pane is left of the line (dragging right grows it), false when it is on the right.
    var controlsLeadingPane: Bool
    /// The width the pointer asks for, which may be outside `range`: the layout limits it, so the line catches up with
    /// the pointer as soon as there is room.
    var onDrag: (CGFloat) -> Void
    var onReset: () -> Void
    var onCommit: () -> Void

    @State private var isHovering = false
    @State private var dragStart: CGFloat?
    /// Goes back to false when macOS takes the drag away without an end (a sheet opening, the app losing the mouse).
    @GestureState private var isDragging = false
    @State private var showsCursor = false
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
            isHovering = hovering
        }
        // A missed exit is corrected by the next pointer move that isn't over the line.
        .onContinuousHover { phase in
            if case .ended = phase, isHovering { isHovering = false }
        }
        // One cursor for hovering and dragging: past a limit the pointer leaves the line, and the drag goes on.
        .onChange(of: active) { _, active in setCursor(active) }
        .onDisappear {
            setCursor(false)
            // The panel closed (Esc, ⌘W) or folded away in the middle of a drag: keep what was on screen.
            endDrag()
        }
        .gesture(
            DragGesture(minimumDistance: 1, coordinateSpace: .global)
                .updating($isDragging) { _, state, _ in state = true }
                .onChanged { value in
                    let start = dragStart ?? width
                    if dragStart == nil { dragStart = start }
                    onDrag(start + (controlsLeadingPane ? value.translation.width : -value.translation.width))
                }
                .onEnded { _ in endDrag() }
        )
        .onChange(of: isDragging) { _, dragging in if !dragging { endDrag() } }
        .onTapGesture(count: 2) { withAnimation(Motion.smooth) { onReset() } }
        .help("Drag to resize. Double-click to restore.")
        .accessibilityElement()
        .accessibilityLabel("Column divider")
        .accessibilityValue("\(Int(width)) points")
        .accessibilityAdjustableAction { direction in
            let step: CGFloat = controlsLeadingPane ? 20 : -20
            switch direction {
            case .increment: onDrag(min(max(width + step, range.lowerBound), range.upperBound))
            case .decrement: onDrag(min(max(width - step, range.lowerBound), range.upperBound))
            @unknown default: break
            }
            onCommit()
        }
    }

    private func endDrag() {
        guard dragStart != nil else { return }
        dragStart = nil
        onCommit()
    }

    private func setCursor(_ shows: Bool) {
        guard shows != showsCursor else { return }
        showsCursor = shows
        if shows { NSCursor.resizeLeftRight.push() } else { NSCursor.pop() }
    }
}

/// The line before column `line` of a split view: drags it, saves it, restores it (D149).
struct SplitLine: View {
    let model: AppModel
    let layout: SplitLayout
    let total: CGFloat
    var line: Int
    var controlsLeading = false
    @Binding var drag: SplitDrag?

    var body: some View {
        let sized = controlsLeading ? line - 1 : line
        SplitDivider(
            width: layout.widths[sized], range: layout.range(line: line, controlsLeading: controlsLeading),
            controlsLeadingPane: controlsLeading,
            onDrag: { drag = SplitDrag(line: line, width: $0, controlsLeading: controlsLeading) },
            onReset: {
                model.splitWidths = SplitLayout.resetting(line: line, controlsLeading: controlsLeading, total: total,
                                                          columns: layout.columns, saved: model.splitWidths)
            },
            onCommit: {
                // From the drag, not from this view's layout: VoiceOver moves and saves in one step.
                guard let ended = drag else { return }
                let final = SplitLayout(total: total, columns: layout.columns, saved: model.splitWidths, drag: ended)
                drag = nil
                let saved = final.saving(line: line, controlsLeading: controlsLeading, total: total, over: model.splitWidths)
                if saved != model.splitWidths { model.splitWidths = saved }
            }
        )
        // Over its neighbours: their scroll views reach 16 pt past their column (`shadowRoom`), across the whole line, and
        // macOS 26 gives the click to the scroll view on top.
        .zIndex(1)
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
