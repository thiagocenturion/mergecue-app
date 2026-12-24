// Does a split line's drag (SplitDivider, D149) reach SwiftUI on this macOS? Prints one line per way of dragging.
// The gestures are those of SplitDivider.swift. `--real` also moves the real mouse, so only on a Mac nobody is using.
import AppKit
import SwiftUI

@Observable final class Log { var moved: CGFloat = 0; var ended = 0; var taps = 0 }

struct Line: View {
    let log: Log
    @GestureState private var isDragging = false
    var body: some View {
        HStack(spacing: 0) {
            Color.blue.frame(width: 190)
            Rectangle().fill(.clear).frame(width: 20).contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .global)
                    .updating($isDragging) { _, state, _ in state = true }
                    .onChanged { log.moved = $0.translation.width }
                    .onEnded { _ in log.ended += 1 })
                .onTapGesture(count: 2) { log.taps += 1 }
            Color.green
        }
    }
}

final class KeyWindow: NSWindow { override var canBecomeKey: Bool { true } }

func pump(_ seconds: Double) { RunLoop.main.run(until: Date().addingTimeInterval(seconds)) }

func check(_ name: String, onScreen: Bool, key: Bool, real: Bool = false, step: Double = 0.004, numbered: Bool = false, titled: Bool = false) {
    let log = Log()
    let origin = onScreen ? NSPoint(x: 200, y: 200) : NSPoint(x: -30_000, y: -30_000)
    let window: NSWindow = key || titled ? KeyWindow(contentRect: NSRect(origin: origin, size: NSSize(width: 600, height: 400)), styleMask: [.titled], backing: .buffered, defer: false)
        : NSWindow(contentRect: NSRect(origin: origin, size: NSSize(width: 600, height: 400)), styleMask: [.borderless], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    let hosting = NSHostingView(rootView: Line(log: log))
    hosting.sizingOptions = []  // a titled window would shrink to the content's smallest height, away from the mouse
    window.contentView = hosting
    if key { NSApp.activate(); window.makeKeyAndOrderFront(nil) } else { window.orderFrontRegardless() }
    pump(0.5)
    let down = 200.0, points = [down - 20, down - 100, down - 60]
    var count = 0
    func send(_ type: NSEvent.EventType, _ cg: CGEventType, _ x: Double) {
        count += 1
        if real {
            let point = window.convertPoint(toScreen: NSPoint(x: x, y: 200))
            CGEvent(mouseEventSource: nil, mouseType: cg, mouseCursorPosition: CGPoint(x: point.x, y: (NSScreen.screens.first?.frame.height ?? 0) - point.y), mouseButton: .left)?.post(tap: .cghidEventTap)
            let until = Date().addingTimeInterval(0.1)
            while let event = NSApp.nextEvent(matching: .any, until: until, inMode: .default, dequeue: true) { NSApp.sendEvent(event) }
        } else if let event = NSEvent.mouseEvent(with: type, location: NSPoint(x: x, y: 200), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                                 windowNumber: window.windowNumber, context: nil, eventNumber: numbered ? count : 0, clickCount: 1, pressure: 1) {
            window.sendEvent(event)
            pump(step)
        }
    }
    // Twice: macOS may keep the first press on a window that isn't active for activating it.
    for attempt in 1...2 {
        let before = "key \(window.isKeyWindow), active \(NSApp.isActive)"
        log.moved = 0
        send(.leftMouseDown, .leftMouseDown, down)
        for point in points { send(.leftMouseDragged, .leftMouseDragged, point) }
        let during = log.moved
        send(.leftMouseUp, .leftMouseUp, points[2])
        pump(0.6)
        print("\(name), drag \(attempt): moved \(during) (expected -60), before: \(before)")
    }
    window.orderOut(nil)
}

let app = NSApplication.shared
app.setActivationPolicy(.regular)
app.finishLaunching()
print(ProcessInfo.processInfo.operatingSystemVersionString)
check("as the tests do it", onScreen: false, key: false)
check("same, 50 ms between events", onScreen: false, key: false, step: 0.05)
check("same, on screen", onScreen: true, key: false)
check("a titled window", onScreen: false, key: false, titled: true)
if CommandLine.arguments.contains("--real") {
    check("key window, made-up events", onScreen: true, key: true)
    check("key window, numbered events, 50 ms", onScreen: true, key: true, step: 0.05, numbered: true)
    check("the real mouse, key window", onScreen: true, key: true, real: true)
    check("the real mouse, not key", onScreen: true, key: false, real: true)
}
