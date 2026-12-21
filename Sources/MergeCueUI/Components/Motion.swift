import SwiftUI

/// Shared motion (D41): spring presets, the CTA sheen, shimmering placeholders, staggered appearance and pulses.
/// Everything here honours Reduce Motion (System Settings › Accessibility › Display): movement turns into a plain
/// fade or nothing.
enum Motion {
    /// Buttons and chips while pressed.
    static let press = Animation.spring(response: 0.22, dampingFraction: 0.7)
    /// Hover highlights.
    static let hover = Animation.easeOut(duration: 0.16)
    /// Selection changes (chips, segments, tabs).
    static let snappy = Animation.snappy(duration: 0.28, extraBounce: 0.08)
    /// List inserts and removals, screen changes.
    static let smooth = Animation.smooth(duration: 0.38)
    /// Cards entering the screen.
    static let appear = Animation.spring(response: 0.5, dampingFraction: 0.82)

    /// Card insert / remove in lists.
    static let listTransition = AnyTransition.asymmetric(
        insertion: .opacity.combined(with: .move(edge: .top)).combined(with: .scale(scale: 0.98, anchor: .top)),
        removal: .opacity.combined(with: .scale(scale: 0.96))
    )

    /// Cards entering and leaving a board (D74): a plain cross-fade while the other cards slide to their new places.
    /// `listTransition`'s lift and scale are geometry effects: on a board of Liquid Glass cards every glass surface
    /// is laid out again on every frame they run (measured: twice the main-thread time per frame, and cards flying in
    /// from above across the ones sliding into place). Opacity alone is drawn by Core Animation, and it reads the
    /// same with Reduce Motion on.
    static let boardTransition = AnyTransition.opacity

    /// Screen and detail changes.
    static let screenTransition = AnyTransition.opacity.combined(with: .offset(y: 10))
}

extension View {
    /// A soft highlight that sweeps across the view every few seconds (primary actions).
    func sheen<S: Shape>(active: Bool = true, shape: S) -> some View {
        modifier(SheenModifier(active: active, shape: shape))
    }

    /// A moving highlight over placeholder content while it loads.
    func shimmering(_ active: Bool = true) -> some View {
        modifier(ShimmerModifier(active: active))
    }

    /// Fades and lifts the view in on first appearance, `index` × 40 ms after the first one (capped). Inside a
    /// `staggerWindow()` only rows that appear within its first second do; rows a lazy list builds later (while
    /// scrolling) show at once.
    func appearStaggered(_ index: Int = 0) -> some View {
        modifier(StaggeredAppear(delay: Double(min(index, 8)) * 0.04))
    }

    /// Limits `appearStaggered` below to the list's entrance (D63). A `LazyVStack` builds rows as they scroll in,
    /// and each of them faded and lifted in after its stagger delay, so fast scrolling showed blank gaps filling in.
    /// Apply to the scroll view (or its content) of a lazy list.
    func staggerWindow(_ seconds: TimeInterval = 1) -> some View {
        modifier(StaggerWindow(seconds: seconds))
    }

    /// A short accent glow around a card the app just scrolled to (D51).
    func focusHighlight(_ active: Bool) -> some View {
        overlay {
            SmoothRect(radius: Theme.radius + Self.focusOutset)
                .strokeBorder(Theme.accent, lineWidth: 2.5)
                .shadow(color: Theme.accent.opacity(0.55), radius: 7)
                .opacity(active ? 1 : 0)
                .scaleEffect(active ? 1 : 1.015)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
                .padding(-Self.focusOutset)
        }
    }

    /// How far the focus ring sits outside the highlighted view, so it clears headers and card edges.
    nonisolated static var focusOutset: CGFloat { 6 }

    /// A `ScrollViewReader` target `room` points above this view, so `scrollTo(id, anchor: .top)` leaves space for
    /// the focus ring and its glow instead of pinning the view to the scroll view's clipped top edge.
    func scrollAnchor<ID: Hashable>(_ id: ID, room: CGFloat = 24) -> some View {
        background(alignment: .top) {
            // A `room`-tall target that ends where this view starts.
            Color.clear
                .frame(height: room)
                .id(id)
                .padding(.top, -room)
                .frame(maxHeight: .infinity, alignment: .top)
                .accessibilityHidden(true)
        }
    }

    /// A gentle repeating scale pulse (current step markers, live indicators).
    func pulsing(_ active: Bool = true) -> some View {
        modifier(PulseModifier(active: active))
    }
}

private struct SheenModifier<S: Shape>: ViewModifier {
    let active: Bool
    let shape: S
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.overlay {
            if active, !reduceMotion {
                TimelineView(SheenSchedule()) { context in
                    let phase = context.date.timeIntervalSinceReferenceDate
                        .truncatingRemainder(dividingBy: SheenSchedule.cycle) / SheenSchedule.sweep
                    GeometryReader { proxy in
                        let width = proxy.size.width
                        LinearGradient(colors: [.clear, .white.opacity(0.28), .clear], startPoint: .leading, endPoint: .trailing)
                            .frame(width: max(60, width * 0.35))
                            .rotationEffect(.degrees(18))
                            .offset(x: -width * 0.5 + CGFloat(phase) * width * 1.9)
                            .opacity(phase <= 1 ? 1 : 0)
                    }
                    .clipShape(shape)
                    .allowsHitTesting(false)
                    .blendMode(.plusLighter)
                }
            }
        }
    }
}

/// Frames of the periodic sheen: 30 per second during the 1.2 s sweep of each 4.5 s cycle, then one frame at the
/// next cycle's start. The view stays idle (no redraws, no wake-ups) for the rest of the cycle instead of ticking
/// 30 times a second for as long as an approval card is shown.
nonisolated struct SheenSchedule: TimelineSchedule {
    static let cycle: TimeInterval = 4.5
    static let sweep: TimeInterval = 1.2
    static let frame: TimeInterval = 1 / 30

    func entries(from startDate: Date, mode: TimelineScheduleMode) -> Entries {
        Entries(upcoming: startDate)
    }

    nonisolated struct Entries: Sequence, IteratorProtocol {
        var upcoming: Date

        mutating func next() -> Date? {
            let date = upcoming
            let time = date.timeIntervalSinceReferenceDate
            let intoCycle = time.truncatingRemainder(dividingBy: SheenSchedule.cycle)
            // One more frame just past the sweep's end hides the band; after that, wait for the next cycle.
            upcoming = intoCycle <= SheenSchedule.sweep
                ? date.addingTimeInterval(SheenSchedule.frame)
                : Date(timeIntervalSinceReferenceDate: time - intoCycle + SheenSchedule.cycle)
            return date
        }
    }
}

private struct ShimmerModifier: ViewModifier {
    let active: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var phase: CGFloat = -1

    func body(content: Content) -> some View {
        if active {
            content
                .overlay {
                    GeometryReader { proxy in
                        LinearGradient(colors: [.clear, Theme.textPrimary.opacity(reduceMotion ? 0 : 0.12), .clear],
                                       startPoint: .leading, endPoint: .trailing)
                            .frame(width: proxy.size.width * 0.6)
                            .offset(x: phase * proxy.size.width * 1.6)
                    }
                    .mask(content)
                    .allowsHitTesting(false)
                }
                .opacity(reduceMotion ? 0.7 : 1)
                .onAppear {
                    guard !reduceMotion else { return }
                    withAnimation(.linear(duration: 1.3).repeatForever(autoreverses: false)) { phase = 1 }
                }
        } else {
            content
        }
    }
}

private struct StaggeredAppear: ViewModifier {
    let delay: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.staggerDeadline) private var deadline
    @State private var shown = false

    func body(content: Content) -> some View {
        // Past the list's entrance a new row is drawn in place from its first frame.
        let visible = shown || Date.now >= deadline
        content
            .opacity(visible ? 1 : 0)
            .offset(y: visible || reduceMotion ? 0 : 12)
            .onAppear {
                guard !shown, Date.now < deadline else { return }
                withAnimation(reduceMotion ? .easeOut(duration: 0.15) : Motion.appear.delay(delay)) { shown = true }
            }
    }
}

extension EnvironmentValues {
    /// Until when `appearStaggered` rows animate in (`staggerWindow`); always outside one.
    @Entry var staggerDeadline: Date = .distantFuture
}

private struct StaggerWindow: ViewModifier {
    let seconds: TimeInterval
    /// Set when the list is first built (a new screen or filter builds a new one).
    @State private var opened = Date.now

    func body(content: Content) -> some View {
        content.environment(\.staggerDeadline, opened.addingTimeInterval(seconds))
    }
}

private struct PulseModifier: ViewModifier {
    let active: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var on = false

    func body(content: Content) -> some View {
        content
            .scaleEffect(active && on && !reduceMotion ? 1.12 : 1)
            .onAppear {
                guard active, !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { on = true }
            }
    }
}

/// Placeholder rows that shimmer while the first load runs (instead of an empty screen).
struct SkeletonCard: View {
    var lines = 3

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Circle().fill(Theme.surfaceRaised).frame(width: 40, height: 40)
            VStack(alignment: .leading, spacing: 10) {
                Capsule().fill(Theme.surfaceRaised).frame(width: 180, height: 10)
                Capsule().fill(Theme.surfaceRaised).frame(height: 14)
                ForEach(0..<max(0, lines - 2), id: \.self) { _ in
                    Capsule().fill(Theme.surfaceRaised).frame(width: 220, height: 10)
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardBackground()
        .shimmering()
        .accessibilityHidden(true)
    }
}
