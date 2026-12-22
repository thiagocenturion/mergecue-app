import AppKit
import SwiftUI

// Small marks that move for as long as they are shown (the "In progress" symbol, the working ring). SwiftUI redraws
// a repeating animation in the app on every display refresh, and each redraw waits for the window server: one 21 pt
// symbol above the Inbox held about half of the main thread and dropped frames of the list scrolling under it (D139).
// Here the mark is drawn once and Core Animation moves the picture in the window server, so the app does nothing.

/// Draws `still` once and loops it in the window server. Holds still with Reduce Motion and in offscreen snapshots.
struct LoopingMark<Still: View>: View {
    enum Motion: Equatable {
        /// One turn every `period` seconds, clockwise.
        case spin(period: Double)
        /// The eight spokes of `progress.indicator` light up one after the other and back.
        case spokes
    }

    var size: CGFloat
    var motion: Motion
    var isActive = true
    /// How far the picture draws outside `size` (half a stroke along the edge).
    var bleed: CGFloat = 0
    /// The mark bounces once when this changes.
    var bounce = 0
    @ViewBuilder var still: Still

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isLiveRendering) private var isLiveRendering
    @Environment(\.displayScale) private var displayScale
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        if isActive, isLiveRendering, !reduceMotion {
            let side = size + 2 * bleed
            LoopingMarkLayer(look: .init(side: side, motion: motion, scale: displayScale, isDark: colorScheme == .dark, contrast: contrast),
                             bounce: bounce,
                             picture: still.frame(width: size, height: size).padding(bleed)
                                 .environment(\.colorScheme, colorScheme).environment(\.dynamicTypeSize, typeSize))
                .frame(width: side, height: side)
                .padding(-bleed)
        } else {
            still.frame(width: size, height: size)
        }
    }

    /// What the picture depends on: it is drawn again only when this changes.
    struct Look: Equatable {
        var side: CGFloat
        var motion: Motion
        var scale: CGFloat
        var isDark: Bool
        var contrast: ColorSchemeContrast
    }

    private struct LoopingMarkLayer<Picture: View>: NSViewRepresentable {
        let look: Look
        let bounce: Int
        let picture: Picture

        func makeCoordinator() -> Coordinator { Coordinator() }
        func makeNSView(context: Context) -> LoopingMarkView { LoopingMarkView() }

        func updateNSView(_ view: LoopingMarkView, context: Context) {
            if let last = context.coordinator.bounce, last != bounce { view.bounce() }
            context.coordinator.bounce = bounce
            guard context.coordinator.look != look else { return }
            context.coordinator.look = look
            let renderer = ImageRenderer(content: picture)
            renderer.scale = look.scale
            guard let image = renderer.cgImage else { return }
            switch look.motion {
            case .spin(let period): view.show([image], scale: look.scale, loops: [.spin(period: period)])
            case .spokes: view.show(SpokeMotion.pictures(of: image), scale: look.scale, loops: SpokeMotion.animations())
            }
        }

        final class Coordinator {
            var look: Look?
            var bounce: Int?
        }
    }
}

/// The spokes of `progress.indicator` as SF Symbols' iterative, reversing variable colour lights them, measured from
/// the system's own effect: a wave runs once around, from the top spoke back to it, rests, and runs the other way.
/// Each spoke lights quickly and fades slowly behind the wave.
nonisolated enum SpokeMotion {
    static let count = 8
    /// A spoke that isn't lit.
    static let dimmed: Double = 0.3
    /// Seconds from one spoke to the next, and for a spoke to light.
    static let step: Double = 0.096
    /// Seconds for a spoke to fade.
    static let fade: Double = 0.6
    /// Seconds from the start of one wave to the start of the next.
    static let wave: Double = 1.25
    /// Both waves: there and back.
    static let period = 2 * wave

    /// How visible spoke `index` (clockwise from the top) is at `time`.
    static func opacity(index: Int, at time: Double) -> Double {
        let now = time.truncatingRemainder(dividingBy: period)
        // The wave before this one still fades as the next one starts.
        let light = (-1...1).map { turn -> Double in
            let since = now - Double(turn) * wave
            let place = turn == 0 ? index : (count - index) % count
            return Self.light(place: place, since: since)
        }.max() ?? 0
        return dimmed + (1 - dimmed) * light
    }

    /// The light of the spoke at `place` in a wave that started `since` seconds ago, 0 to 1. The top spoke is both
    /// ends: it fades as the wave leaves and stays lit once it is back, until the next one leaves.
    private static func light(place: Int, since: Double) -> Double {
        guard since >= 0 else { return 0 }
        if place == 0, since > step * Double(count - 1) {
            return since < wave ? min(1, since / step - Double(count - 1)) : 0
        }
        let lit = since - step * Double(place)
        if lit < 0 { return max(0, 1 + lit / step) }
        return lit < fade ? 0.5 + 0.5 * cos(.pi * lit / fade) : 0
    }

    static func animations() -> [CAAnimation] {
        let frames = 100
        return (0..<count).map { index in
            let animation = CAKeyframeAnimation(keyPath: "opacity")
            animation.values = (0...frames).map { opacity(index: index, at: period * Double($0) / Double(frames)) }
            animation.duration = period
            return animation
        }
    }

    /// `image` cut into one picture per spoke, clockwise from the top.
    static func pictures(of image: CGImage) -> [CGImage] {
        let bounds = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        return (0..<count).compactMap { index in
            guard let context = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
                                          space: image.colorSpace.flatMap { $0.model == .rgb ? $0 : nil } ?? CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
            let width = 2 * Double.pi / Double(count)
            let middle = Double.pi / 2 - Double(index) * width
            context.move(to: center)
            context.addArc(center: center, radius: bounds.width, startAngle: middle - width / 2, endAngle: middle + width / 2, clockwise: false)
            context.closePath()
            context.clip()
            context.draw(image, in: bounds)
            return context.makeImage()
        }
    }
}

extension CAAnimation {
    /// A steady clockwise turn.
    static func spin(period: Double) -> CAAnimation {
        let spin = CABasicAnimation(keyPath: "transform.rotation.z")
        spin.fromValue = 0
        spin.toValue = -2 * Double.pi
        spin.duration = period
        return spin
    }
}

/// One layer per picture, each looping its animation. Nothing here runs after the layers are committed.
final class LoopingMarkView: NSView {
    private var pictures: [CGImage] = []
    private var loops: [CAAnimation] = []
    private var pictureScale: CGFloat = 2
    /// Holds the pictures; scaled around its middle for the bounce.
    private let stage = CALayer()

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.addSublayer(stage)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func show(_ pictures: [CGImage], scale: CGFloat, loops: [CAAnimation]) {
        self.pictures = pictures
        self.loops = loops
        pictureScale = scale
        rebuild()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        // Core Animation drops running animations when a layer leaves its window.
        rebuild()
    }

    override func layout() {
        super.layout()
        place(stage)
        for sublayer in stage.sublayers ?? [] { place(sublayer) }
    }

    func bounce() {
        let bounce = CAKeyframeAnimation(keyPath: "transform.scale")
        bounce.values = [1, 1.16, 0.97, 1]
        bounce.keyTimes = [0, 0.35, 0.7, 1]
        bounce.duration = 0.5
        bounce.timingFunctions = Array(repeating: CAMediaTimingFunction(name: .easeInEaseOut), count: 3)
        stage.add(bounce, forKey: "bounce")
    }

    private func place(_ sublayer: CALayer) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        sublayer.bounds = CGRect(origin: .zero, size: bounds.size)
        sublayer.position = CGPoint(x: bounds.midX, y: bounds.midY)
        CATransaction.commit()
    }

    private func rebuild() {
        stage.sublayers?.forEach { $0.removeFromSuperlayer() }
        guard window != nil else { return }
        for (picture, animation) in zip(pictures, loops) {
            let sublayer = CALayer()
            sublayer.contents = picture
            sublayer.contentsScale = pictureScale
            place(sublayer)
            stage.addSublayer(sublayer)
            animation.repeatCount = .infinity
            animation.isRemovedOnCompletion = false
            sublayer.add(animation, forKey: "loop")
        }
    }
}
