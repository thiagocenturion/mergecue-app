import AppKit

// Shows MergeCue's header blur (Sources/MergeCueUI/Components/BackdropBlur.swift) over coloured stripes and prints what
// macOS built it from. The blur leaves Apple's colour layers out; where macOS builds the view differently it falls back to
// Apple's tinted material and the header turns grey. Run by scripts/blur-check.sh.

final class Stripes: NSView {
    override func draw(_ dirtyRect: NSRect) {
        let colors: [NSColor] = [.systemRed, .systemBlue, .white, .systemYellow, .black, .systemGreen]
        for x in 0..<Int(bounds.width / 25) {
            colors[x % colors.count].setFill()
            NSRect(x: x * 25, y: 0, width: 25, height: Int(bounds.height)).fill()
        }
    }
}

func dump(_ layer: CALayer, _ depth: Int = 0) {
    let filters = (layer.filters ?? []).map { (($0 as? NSObject)?.value(forKey: "name") as? String) ?? "\($0)" }
    var line = String(repeating: "  ", count: depth) + "\(type(of: layer)) name=\(layer.name ?? "-") hidden=\(layer.isHidden) opacity=\(layer.opacity) filters=\(filters)"
    if let color = layer.backgroundColor { line += " background=\(color.components ?? [])" }
    if let filter = layer.compositingFilter { line += " compositing=\(filter)" }
    print(line)
    for sublayer in layer.sublayers ?? [] { dump(sublayer, depth + 1) }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let onScreen = CommandLine.arguments.contains("--on-screen")
let window = NSWindow(contentRect: NSRect(x: onScreen ? 200 : -6000, y: 300, width: 600, height: 300), styleMask: [.titled], backing: .buffered, defer: false)
let stripes = Stripes(frame: NSRect(x: 0, y: 0, width: 600, height: 300))
let blur = BackdropBlurView(radius: 14)
blur.frame = NSRect(x: 0, y: 150, width: 600, height: 150)
stripes.wantsLayer = true
stripes.addSubview(blur)
window.contentView = stripes
window.orderFrontRegardless()
DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
    print("macOS \(ProcessInfo.processInfo.operatingSystemVersionString)")
    print("reduce transparency: \(NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency)")
    print("colourless: \(blur.isColorless)")
    if let layer = blur.layer { dump(layer) }
    fflush(stdout)
    DispatchQueue.main.asyncAfter(deadline: .now() + (onScreen ? 8 : 0)) { exit(blur.isColorless ? 0 : 1) }
}
app.run()
