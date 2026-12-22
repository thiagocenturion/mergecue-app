import SwiftUI

/// When the background aurora drifts (D63), after Calculus's Home: for a few seconds after a screen appears, then it
/// holds still where it is. Scrolling a list away from its top holds it at once (the cards over a moving glow
/// re-render every frame, on the frames the scroll needs); scrolling back to the top or header wakes it for a few
/// seconds more. Reduce Motion keeps it still regardless (`AuroraGlow`).
///
/// Only `AuroraGlow` reads `isLive`, so a change re-renders the glow and nothing else.
@MainActor
@Observable
final class AuroraActivity {
    /// How long the glow drifts after a screen appears or the list returns to the top.
    static let liveDuration: Duration = .seconds(6)

    private(set) var isLive = false
    @ObservationIgnored private var holdTask: Task<Void, Never>?

    /// Drifts for `liveDuration`, then holds still.
    func wake() {
        if !isLive { isLive = true }
        holdTask?.cancel()
        holdTask = Task { [weak self] in
            try? await Task.sleep(for: Self.liveDuration)
            guard !Task.isCancelled else { return }
            self?.hold()
        }
    }

    /// Holds still now.
    func hold() {
        holdTask?.cancel()
        holdTask = nil
        if isLive { isLive = false }
    }
}

extension EnvironmentValues {
    /// The window's aurora activity; nil where no screen provides one (the glow then runs its own entrance).
    @Entry var auroraActivity: AuroraActivity?
}

extension View {
    /// Holds the window's aurora while this scroll view moves or sits away from its top, and wakes it when the list
    /// comes back to the top or header (D63). Hover waits too, until the list rests (D139). Apply to the `ScrollView`
    /// of a list screen.
    func auroraFollowsScroll() -> some View {
        modifier(AuroraFollowsScroll()).hoverWaitsForScroll()
    }
}

private struct AuroraFollowsScroll: ViewModifier {
    /// Within this distance of the top the header (greeting, filters) is still in view.
    static let topZone: CGFloat = 80

    @Environment(\.auroraActivity) private var activity
    @State private var isAtTop = true

    func body(content: Content) -> some View {
        content
            // A Bool, so the action runs when the list crosses the line, not on every scrolled point.
            .onScrollGeometryChange(for: Bool.self) { geometry in
                geometry.contentOffset.y + geometry.contentInsets.top <= Self.topZone
            } action: { _, atTop in
                isAtTop = atTop
                if atTop { activity?.wake() } else { activity?.hold() }
            }
            .onScrollPhaseChange { _, phase in
                if phase.isScrolling {
                    activity?.hold()
                } else if isAtTop {
                    activity?.wake()
                }
            }
    }
}
