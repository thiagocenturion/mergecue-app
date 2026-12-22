import SwiftUI

// The pointer rests on a list while it scrolls, so every card that passed under it used to light up, grow a little
// and build its real buttons and menu: with the pointer on the Inbox a frame held the main thread 2.6 times as long,
// and half of them were dropped (D139). A list that is moving now holds hover back: the card the pointer ends up on
// gets it as soon as the list rests.

/// Whether one scroll view is moving, and the hover changes that wait until it rests. Nothing observes it, so
/// scrolling re-renders no view.
@MainActor
final class HoverGate {
    /// How long the list has to hold still before the card under the pointer lights up.
    static let rest: Duration = .milliseconds(90)

    private(set) var isMoving = false
    private var lastMove = ContinuousClock.now
    private var waiting: [HoverToken: () -> Void] = [:]
    private var settleTask: Task<Void, Never>?

    /// The list scrolled (by hand, by its momentum or by the app).
    func moved() {
        lastMove = .now
        guard !isMoving else { return }
        isMoving = true
        settleTask = Task { [weak self] in
            while let self, !Task.isCancelled {
                let left = Self.rest - (ContinuousClock.now - lastMove)
                guard left > .zero else { return settle() }
                try? await Task.sleep(for: left)
            }
        }
    }

    /// Runs what waited. Called when the list rests.
    func settle() {
        settleTask?.cancel()
        settleTask = nil
        isMoving = false
        let due = waiting.values
        waiting = [:]
        due.forEach { $0() }
    }

    /// Hands a hover change to `action` now, or once the list rests. Leaving is never held back, but isn't animated
    /// while the list moves: an animated card is drawn again on every frame.
    func hover(_ hovering: Bool, of view: HoverToken, action: @escaping (Bool) -> Void) {
        guard isMoving else { return action(hovering) }
        if hovering {
            waiting[view] = { action(true) }
        } else {
            waiting[view] = nil
            var still = Transaction()
            still.disablesAnimations = true
            withTransaction(still) { action(false) }
        }
    }
}

/// Identifies one hoverable view. The gate keeps it alive while its hover waits, so no other view can take its place.
final class HoverToken: Hashable, Sendable {
    nonisolated static func == (lhs: HoverToken, rhs: HoverToken) -> Bool { lhs === rhs }
    nonisolated func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }
}

extension EnvironmentValues {
    /// The gate of the list around this view; nil outside one (hover then acts at once).
    @Entry var hoverGate: HoverGate?
}

extension View {
    /// Holds back `onSettledHover` in this scroll view while it moves. Apply to the `ScrollView`.
    func hoverWaitsForScroll() -> some View {
        modifier(HoverWaitsForScroll())
    }

    /// `onHover` for what scrolls past the pointer (cards, rows and their buttons): waits until the list rests.
    func onSettledHover(perform action: @escaping (Bool) -> Void) -> some View {
        modifier(SettledHover(action: action))
    }
}

private struct HoverWaitsForScroll: ViewModifier {
    @State private var gate = HoverGate()

    func body(content: Content) -> some View {
        content
            .environment(\.hoverGate, gate)
            .onScrollGeometryChange(for: CGPoint.self) { $0.contentOffset } action: { _, _ in gate.moved() }
    }
}

private struct SettledHover: ViewModifier {
    let action: (Bool) -> Void
    @Environment(\.hoverGate) private var gate
    @State private var token = HoverToken()

    func body(content: Content) -> some View {
        content.onHover { hovering in
            if let gate { gate.hover(hovering, of: token, action: action) } else { action(hovering) }
        }
    }
}
