import AppKit
import SwiftUI

/// Blurs what lies behind it in the window and adds no colour of its own (D138, owner request).
///
/// SwiftUI's glass and materials all lighten or tint what they cover, so a header drawn with them shows as a coloured
/// block. This takes the system's own blur (`NSVisualEffectView`) and leaves out the colour layers over it. Where that
/// view is built differently (Reduce Transparency, a future macOS), nothing is removed and it stays the plain system
/// material: tinted, but readable.
struct BackdropBlur: NSViewRepresentable {
    var radius: CGFloat = 14

    func makeNSView(context: Context) -> BackdropBlurView { BackdropBlurView(radius: radius) }
    func updateNSView(_ view: BackdropBlurView, context: Context) { view.radius = radius }
}

final class BackdropBlurView: NSVisualEffectView {
    private static let blurName = "gaussianBlur"

    var radius: CGFloat {
        didSet { if radius != oldValue { needsDisplay = true } }
    }

    init(radius: CGFloat) {
        self.radius = radius
        super.init(frame: .zero)
        material = .hudWindow
        blendingMode = .withinWindow
        // The same in an inactive window.
        state = .active
        wantsLayer = true
        setAccessibilityHidden(true)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    // The system rebuilds its layers when the appearance changes, so the colours are taken out after each update.
    override func updateLayer() {
        super.updateLayer()
        keepOnlyBlur()
    }

    override func layout() {
        super.layout()
        keepOnlyBlur()
    }

    /// Whether only the blur is left; false while the system draws its plain material instead.
    private(set) var isColorless = false

    private func keepOnlyBlur() {
        guard let layer, Self.containsBlur(layer) else {
            isColorless = false
            return
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        strip(layer)
        CATransaction.commit()
        isColorless = true
    }

    private func strip(_ layer: CALayer) {
        for sublayer in layer.sublayers ?? [] {
            if Self.containsBlur(sublayer) { strip(sublayer) } else { sublayer.isHidden = true }
        }
        layer.backgroundColor = nil
        guard let filters = layer.filters, filters.contains(where: Self.isBlur) else { return }
        layer.filters = filters.filter(Self.isBlur)
        layer.setValue(radius, forKeyPath: "filters.\(Self.blurName).inputRadius")
    }

    private static func containsBlur(_ layer: CALayer) -> Bool {
        layer.filters?.contains(where: isBlur) == true || layer.sublayers?.contains(where: containsBlur) == true
    }

    private static func isBlur(_ filter: Any) -> Bool {
        guard let filter = filter as? NSObject, filter.responds(to: NSSelectorFromString("name")) else { return false }
        return filter.value(forKey: "name") as? String == blurName
    }
}
