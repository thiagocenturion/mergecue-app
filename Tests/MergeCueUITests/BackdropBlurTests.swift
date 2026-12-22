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

    /// Only the change itself, without asking the view to redraw: what a running app does when the Mac turns dark, the
    /// window is resized, hidden or moved to another view. The colours must not come back after any of them.
    @Test func staysColourlessAsTheWindowChanges() async throws {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 200, height: 100), styleMask: [.titled, .resizable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        window.appearance = NSAppearance(named: .darkAqua)
        let content = try #require(window.contentView)
        let blur = BackdropBlurView(radius: 14)
        blur.frame = content.bounds
        blur.autoresizingMask = [.width, .height]
        content.addSubview(blur)
        window.orderFrontRegardless()
        try await Task.sleep(for: .milliseconds(100))
        // Reduce Transparency draws the plain system material instead: nothing to check there.
        guard blur.isColorless else { return }

        let changes: [(String, () -> Void)] = [
            ("light", { window.appearance = NSAppearance(named: .aqua) }),
            ("dark", { window.appearance = NSAppearance(named: .darkAqua) }),
            ("high contrast", { window.appearance = NSAppearance(named: .accessibilityHighContrastDarkAqua) }),
            ("dark again", { window.appearance = NSAppearance(named: .darkAqua) }),
            ("resized", { window.setContentSize(NSSize(width: 420, height: 260)) }),
            ("hidden", { window.orderOut(nil) }),
            ("shown", { window.orderFrontRegardless() }),
            ("view hidden and shown", { blur.isHidden = true; blur.isHidden = false }),
            ("moved to another view", {
                let other = NSView(frame: content.bounds)
                content.addSubview(other)
                other.addSubview(blur)
            })
        ]
        for (name, change) in changes {
            change()
            try await Task.sleep(for: .milliseconds(60))
            let layer = try #require(blur.layer)
            #expect(blur.isColorless, "\(name)")
            #expect(visibleColours(in: layer) == 0, "\(name)")
        }
    }

    private func visibleColours(in layer: CALayer) -> Int {
        guard !layer.isHidden else { return 0 }
        return ((layer.backgroundColor?.alpha ?? 0) > 0 ? 1 : 0) + (layer.sublayers ?? []).reduce(0) { $0 + visibleColours(in: $1) }
    }
}
