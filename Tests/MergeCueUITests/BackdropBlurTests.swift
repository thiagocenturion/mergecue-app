import AppKit
@testable import MergeCueUI
import Testing

@MainActor
@Suite("Colourless header blur")
struct BackdropBlurTests {
    /// Light or dark, and after a switch, no visible layer adds a colour once the blur stands alone.
    @Test func addsNoColour() {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 200, height: 100), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let blur = BackdropBlurView(radius: 14)
        blur.frame = NSRect(x: 0, y: 0, width: 200, height: 100)
        window.contentView?.addSubview(blur)
        for name in [NSAppearance.Name.darkAqua, .aqua, .darkAqua] {
            window.appearance = NSAppearance(named: name)
            blur.needsDisplay = true
            blur.needsLayout = true
            window.displayIfNeeded()
            window.contentView?.layoutSubtreeIfNeeded()
            // Reduce Transparency draws the plain system material instead: nothing to check there.
            guard blur.isColorless, let layer = blur.layer else { continue }
            #expect(visibleColours(in: layer) == 0, "\(name.rawValue)")
        }
        #expect(blur.hitTest(NSPoint(x: 50, y: 50)) == nil)
    }

    private func visibleColours(in layer: CALayer) -> Int {
        guard !layer.isHidden else { return 0 }
        return ((layer.backgroundColor?.alpha ?? 0) > 0 ? 1 : 0) + (layer.sublayers ?? []).reduce(0) { $0 + visibleColours(in: $1) }
    }
}
