import AppKit
import Darwin
import MergeCueCore
import MergeCueRuntime
import MergeCueUI
import SwiftUI

// MARK: - Rendering

/// Offscreen window that reports itself key, so controls render in their active appearance.
final class SnapshotWindow: NSWindow {
    override var isKeyWindow: Bool { true }
    override var isMainWindow: Bool { true }
    override var canBecomeKey: Bool { true }
}

func settle(_ seconds: TimeInterval = 0.5) {
    RunLoop.main.run(until: Date().addingTimeInterval(seconds))
}

func writePNG(of view: NSView, to url: URL) -> Bool {
    view.layoutSubtreeIfNeeded()
    let bounds = view.bounds
    guard let rep = view.bitmapImageRepForCachingDisplay(in: bounds) else { return false }
    view.cacheDisplay(in: bounds, to: rep)
    guard let data = rep.representation(using: .png, properties: [:]) else { return false }
    do {
        try data.write(to: url)
        return true
    } catch {
        FileHandle.standardError.write(Data("mergecue-snapshots: cannot write \(url.path): \(error)\n".utf8))
        return false
    }
}

/// Hosts a single view (sized to fit unless `size` is given) and writes its PNG.
func renderView(_ view: AnyView, size: NSSize?, appearance: NSAppearance.Name, to url: URL) -> Bool {
    let hosting = NSHostingView(rootView: view.environment(\.controlActiveState, .key).environment(\.glassEffectsEnabled, false))
    let window = SnapshotWindow(contentRect: NSRect(origin: NSPoint(x: -30_000, y: -30_000), size: size ?? NSSize(width: 404, height: 600)),
                                styleMask: [.borderless], backing: .buffered, defer: false)
    window.appearance = NSAppearance(named: appearance)
    window.isReleasedWhenClosed = false
    window.contentView = hosting
    window.orderFrontRegardless()
    settle(0.25)
    if size == nil {
        hosting.layoutSubtreeIfNeeded()
        window.setContentSize(hosting.fittingSize)
    }
    settle()
    defer { window.orderOut(nil) }
    return writePNG(of: hosting, to: url)
}

/// Renders `view` into a bitmap through a borderless offscreen window.
func bitmap(of view: AnyView, size: NSSize, appearance: NSAppearance.Name) -> NSBitmapImageRep? {
    let hosting = NSHostingView(rootView: view.environment(\.controlActiveState, .key).environment(\.glassEffectsEnabled, false))
    let window = SnapshotWindow(contentRect: NSRect(origin: NSPoint(x: -30_000, y: -30_000), size: size),
                                styleMask: [.borderless], backing: .buffered, defer: false)
    window.appearance = NSAppearance(named: appearance)
    window.isReleasedWhenClosed = false
    window.contentView = hosting
    window.orderFrontRegardless()
    settle(1.0)
    defer { window.orderOut(nil) }
    hosting.layoutSubtreeIfNeeded()
    guard let rep = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) else { return nil }
    hosting.cacheDisplay(in: hosting.bounds, to: rep)
    return rep
}

/// The main window. The window content is rendered through a borderless host (a titled window's frame view does not
/// capture root scroll views reliably), then the real title bar controls of an identically configured titled
/// window are composited on top, so the traffic lights sit exactly where the app shows them.
func renderWindow(model: AppModel, size: NSSize, appearance: NSAppearance.Name, to url: URL) -> Bool {
    let titled = SnapshotWindow(contentRect: NSRect(origin: .zero, size: size),
                                styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                                backing: .buffered, defer: false)
    MainWindowMetrics.configure(titled, badge: model.mode.badgeText)
    MainWindowMetrics.installTitlebarButtons(in: titled)
    titled.setFrameAutosaveName("")
    titled.appearance = NSAppearance(named: appearance)
    titled.isOpaque = false
    titled.backgroundColor = .clear
    titled.contentView = NSView()
    titled.setContentSize(size)
    titled.setFrameOrigin(NSPoint(x: -30_000, y: -30_000))
    titled.orderFrontRegardless()
    settle(0.3)
    defer { titled.orderOut(nil) }
    guard let frameView = titled.contentView?.superview,
          let chrome = frameView.bitmapImageRepForCachingDisplay(in: frameView.bounds),
          let content = bitmap(of: AnyView(MainWindowView(model: model)), size: size, appearance: appearance) else { return false }
    frameView.cacheDisplay(in: frameView.bounds, to: chrome)
    guard let output = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: content.pixelsWide, pixelsHigh: content.pixelsHigh,
                                        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return false }
    output.size = size
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: output)
    content.draw(in: NSRect(origin: .zero, size: size))
    // Title bar controls only (the rest of the titled window is empty).
    for buttons in [NSRect(x: 0, y: size.height - 32, width: 120, height: 32),
                    NSRect(x: size.width - 44, y: size.height - 32, width: 44, height: 32)] {
        chrome.draw(in: buttons, from: buttons, operation: .sourceOver, fraction: 1, respectFlipped: false, hints: nil)
    }
    NSGraphicsContext.restoreGraphicsState()
    guard let data = output.representation(using: .png, properties: [:]) else { return false }
    do {
        try data.write(to: url)
        return true
    } catch {
        return false
    }
}

/// Draws the status item's icon + count like the menu bar does, in the given appearance.
final class MenuBarStrip: NSView {
    var showsDot = false
    var count: Int?

    override func draw(_ dirtyRect: NSRect) {
        let dark = MenuBarIcon.isDark(effectiveAppearance)
        (dark ? NSColor(white: 0.16, alpha: 1) : NSColor(white: 0.93, alpha: 1)).setFill()
        bounds.fill()
        let image = MenuBarIcon.image(showsDot: showsDot)
        let origin = NSPoint(x: 10, y: (bounds.height - 18) / 2)
        image.draw(in: NSRect(origin: origin, size: MenuBarIcon.pointSize))
        if let count {
            let text = NSAttributedString(string: "\(count)", attributes: [
                .font: NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize - 1, weight: .medium),
                .foregroundColor: NSColor.labelColor,
            ])
            text.draw(at: NSPoint(x: origin.x + 21, y: (bounds.height - text.size().height) / 2))
        }
    }
}

/// Both variants (plain / dot) at 1× and 2×, in one strip per appearance.
func renderMenuBar(appearance: NSAppearance.Name, to url: URL) -> Bool {
    let container = NSView(frame: NSRect(x: 0, y: 0, width: 260, height: 24))
    container.appearance = NSAppearance(named: appearance)
    let plain = MenuBarStrip(frame: NSRect(x: 0, y: 0, width: 110, height: 24))
    let dot = MenuBarStrip(frame: NSRect(x: 120, y: 0, width: 140, height: 24))
    dot.showsDot = true
    dot.count = 3
    container.addSubview(plain)
    container.addSubview(dot)
    let window = SnapshotWindow(contentRect: NSRect(x: -30_000, y: -30_000, width: 260, height: 24), styleMask: [.borderless], backing: .buffered, defer: false)
    window.appearance = NSAppearance(named: appearance)
    window.contentView = container
    window.orderFrontRegardless()
    settle(0.2)
    defer { window.orderOut(nil) }
    return writePNG(of: container, to: url)
}
