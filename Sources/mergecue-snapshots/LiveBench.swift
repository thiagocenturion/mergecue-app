// `mergecue-snapshots --bench-live`: frame pacing while the lists scroll in a real, on-screen window (D139). The other
// benches host their window offscreen, where the window server draws nothing, so they can't see what glass, masks,
// blurs and hover cost. This one opens the main window (or the popover) with preview data, scrolls it at a constant
// speed from a display link, like a finger on the trackpad, and reports what reached the screen.
//
//   swift run -c release mergecue-snapshots --bench-live
//
// Reported per screen, down and back up: frames dropped against the display's own refresh (8.3 ms on ProMotion, not
// 16.7), the time the main thread was held per frame, and the CPU of this process and of the window server. Run it on a quiet machine
// with the window in view (a covered window gets no frames), and compare runs made one after the other.
//
//   MC_LIVE_SCREENS=inbox,reviews,changeRequests,tasks,popover,detail   (default: all)
//   MC_LIVE_SPEED=2400      points per second
//   MC_LIVE_SECONDS=4       per direction
//   MC_LIVE_PASSES=2        times down and up (the first way down also fills the caches for text and glass)
//   MC_LIVE_HOVER=0         leave the pointer out (default: it rests on the list, as it does when a person scrolls)
//   MC_LIVE_APPEARANCE=light|dark

import AppKit
import MergeCueCore
import MergeCueUI
import QuartzCore
import SwiftUI

/// Moves a scroll view by `speed` on every display refresh and records what each frame cost.
private final class ScrollDriver: NSObject {
    struct Frame {
        var interval: Double
        var cpu: Double
        /// Wall time the main thread was held, waiting included.
        var busy: Double
    }

    private(set) var frames: [Frame] = []
    /// Frames with the pointer over the list.
    private(set) var framesUnderPointer = 0
    private(set) var refresh = 1.0 / 60
    private let scroll: NSScrollView
    private let window: NSWindow
    private let speed: CGFloat
    private var link: CADisplayLink?
    private var last: (time: CFTimeInterval, cpu: Double)?
    /// The main thread's busy time since the last tick, from a run loop observer.
    private var observer: CFRunLoopObserver?
    private var awakeSince: CFTimeInterval?
    private var busy = 0.0
    private var offset: CGFloat = 0

    init(scroll: NSScrollView, window: NSWindow, speed: CGFloat) {
        self.scroll = scroll
        self.window = window
        self.speed = speed
        offset = scroll.contentView.bounds.origin.y
    }

    func start() {
        let link = scroll.displayLink(target: self, selector: #selector(tick(_:)))
        link.add(to: .main, forMode: .common)
        self.link = link
        let activities: CFRunLoopActivity = [.beforeWaiting, .afterWaiting]
        observer = CFRunLoopObserverCreateWithHandler(nil, activities.rawValue, true, .max) { [weak self] _, activity in
            MainActor.assumeIsolated {
                guard let self else { return }
                if activity == .afterWaiting {
                    self.awakeSince = CACurrentMediaTime()
                } else if let since = self.awakeSince {
                    self.busy += CACurrentMediaTime() - since
                    self.awakeSince = nil
                }
            }
        }
        CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
    }

    func stop() {
        link?.invalidate()
        link = nil
        if let observer { CFRunLoopObserverInvalidate(observer) }
        observer = nil
    }

    @objc private func tick(_ link: CADisplayLink) {
        let cpu = Double(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)) / 1_000_000
        refresh = link.duration
        var step = link.duration
        if let last {
            let interval = link.timestamp - last.time
            guard interval > 0 else { return }
            let now = CACurrentMediaTime()
            let held = busy + (awakeSince.map { now - $0 } ?? 0)
            busy = 0
            if awakeSince != nil { awakeSince = now }
            frames.append(Frame(interval: interval, cpu: cpu - last.cpu, busy: held * 1000))
            step = interval
        }
        last = (link.timestamp, cpu)
        // Distance follows time, so a dropped frame makes the next one jump, as it does under a finger.
        let insets = scroll.contentInsets
        let maximum = max(0, (scroll.documentView?.frame.height ?? 0) + insets.bottom - scroll.contentView.bounds.height)
        offset = min(max(offset + speed * step, -insets.top), maximum)
        scroll.contentView.scroll(to: NSPoint(x: scroll.contentView.bounds.origin.x, y: offset))
        scroll.reflectScrolledClipView(scroll.contentView)
        if window.convertToScreen(scroll.convert(scroll.bounds, to: nil)).contains(NSEvent.mouseLocation) { framesUnderPointer += 1 }
    }
}

/// Runs the app's own event loop for `seconds` (a plain run loop delivers no window events).
private func pump(_ seconds: TimeInterval) {
    let end = Date().addingTimeInterval(seconds)
    while Date() < end {
        autoreleasepool {
            if let event = NSApp.nextEvent(matching: .any, until: min(end, Date().addingTimeInterval(0.02)), inMode: .default, dequeue: true) {
                NSApp.sendEvent(event)
            }
        }
    }
}

/// CPU seconds this process has used on every thread.
private func processCPU() -> Double { Double(clock_gettime_nsec_np(CLOCK_PROCESS_CPUTIME_ID)) / 1_000_000_000 }

/// Output lines of a command-line tool.
private func lines(_ tool: String, _ arguments: [String]) -> [String] {
    let process = Process()
    process.executableURL = URL(filePath: tool)
    process.arguments = arguments
    let pipe = Pipe()
    process.standardOutput = pipe
    process.standardError = FileHandle.nullDevice
    guard (try? process.run()) != nil else { return [] }
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    return String(decoding: data, as: UTF8.self).split(separator: "\n").map(String.init)
}

/// CPU seconds the window server has used (it draws the glass, the masks and the blurs).
private func windowServerCPU() -> Double {
    for line in lines("/bin/ps", ["-axo", "time=,comm="]) where line.hasSuffix("/WindowServer") {
        let time = line.split(separator: " ").first ?? ""
        return time.split(separator: ":").reduce(0.0) { $0 * 60 + (Double($1) ?? 0) }
    }
    return 0
}

func runLiveBench() {
    let environment = ProcessInfo.processInfo.environment
    let screens = (environment["MC_LIVE_SCREENS"] ?? "inbox,reviews,changeRequests,tasks,popover,detail").split(separator: ",").map(String.init)
    let speed = CGFloat(Double(environment["MC_LIVE_SPEED"] ?? "") ?? 2400)
    let seconds = Double(environment["MC_LIVE_SECONDS"] ?? "") ?? 4
    let passes = Int(environment["MC_LIVE_PASSES"] ?? "") ?? 2
    let hovers = environment["MC_LIVE_HOVER"] != "0"
    let appearance = NSAppearance(named: environment["MC_LIVE_APPEARANCE"] == "light" ? .aqua : .darkAqua)
    NSApplication.shared.setActivationPolicy(.accessory)
    NSApplication.shared.finishLaunching()
    let load = lines("/usr/sbin/sysctl", ["-n", "vm.loadavg"]).first ?? ""
    print("mergecue-snapshots --bench-live (preview data, variant large, \(Int(speed)) pt/s, pointer \(hovers ? "on the list" : "away"), load \(load))")
    for name in screens {
        let model = MergeCuePreview.makeModel(variant: .large, now: MergeCuePreview.referenceDate(), userFullName: "Preview")
        model.detailTabsEnabled = false
        model.collapsedReviewLanes = []
        var size = NSSize(width: 1440, height: 880)
        var root = AnyView(MainWindowView(model: model))
        var heavyID: String?
        switch name {
        case "popover":
            root = AnyView(PopoverView(model: model))
            size = NSSize(width: 440, height: 720)
        case "detail":
            let (state, ids) = addingHeavyChangeRequests(to: model.state, count: 1, threads: 24, replies: 4)
            model.apply(state)
            model.screen = .changeRequests
            heavyID = ids.first
        default:
            model.screen = MainScreen(rawValue: name) ?? .inbox
        }
        let hosting = NSHostingView(rootView: root)
        hosting.sizingOptions = []
        // Reports itself key, so glass and controls draw as in the app without taking the keyboard from anyone.
        let window = SnapshotWindow(contentRect: NSRect(origin: .zero, size: size),
                                    styleMask: name == "popover" ? [.borderless] : [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                                    backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        if name != "popover" {
            MainWindowMetrics.configure(window, badge: model.mode.badgeText)
            window.setFrameAutosaveName("")
        }
        window.appearance = appearance
        window.contentView = hosting
        window.setContentSize(size)
        window.center()
        window.level = .floating
        window.acceptsMouseMovedEvents = true
        window.orderFrontRegardless()
        pump(2)
        if let heavyID {
            model.openChangeRequest(heavyID)
            pump(1.5)
        }
        let vertical = scrollViews(in: hosting).filter { ($0.documentView?.frame.height ?? 0) > $0.contentView.bounds.height + 1 }
        func left(_ view: NSView) -> CGFloat { view.convert(view.bounds, to: nil).minX }
        let tallest = vertical.max { ($0.documentView?.frame.height ?? 0) < ($1.documentView?.frame.height ?? 0) }
        guard let scroll = name == "detail" ? vertical.max(by: { left($0) < left($1) }) : tallest else {
            print("  \(name): no scroll view found")
            window.orderOut(nil)
            continue
        }
        // The window goes to the pointer, not the pointer to the window: nobody's mouse is moved.
        let area = window.convertToScreen(scroll.convert(scroll.bounds, to: nil))
        let mouse = NSEvent.mouseLocation
        let spot = NSPoint(x: area.minX + area.width * 0.6, y: area.midY)
        var origin = window.frame.origin
        if hovers {
            origin.x += mouse.x - spot.x
            origin.y += mouse.y - spot.y
        } else if let screen = window.screen?.visibleFrame {
            // Whichever side leaves the pointer off the list.
            origin.x = mouse.x > screen.midX ? mouse.x - (area.maxX - window.frame.minX) - 260 : mouse.x + 20
        }
        window.setFrameOrigin(origin)
        pump(0.3)
        for pass in 0..<(2 * passes) {
            let direction = pass % 2 == 0 ? 1.0 : -1.0
            let driver = ScrollDriver(scroll: scroll, window: window, speed: speed * direction)
            let server = windowServerCPU(), own = processCPU(), start = CACurrentMediaTime()
            driver.start()
            pump(seconds)
            driver.stop()
            let elapsed = CACurrentMediaTime() - start
            let ownShare = (processCPU() - own) / elapsed * 100, serverShare = (windowServerCPU() - server) / elapsed * 100
            report("\(name) \(direction > 0 ? "down" : "up")\(pass < 2 ? "" : " \(pass / 2 + 1)")", driver: driver, own: ownShare, server: serverShare)
            pump(0.4)
        }
        window.orderOut(nil)
        window.contentView = nil
    }
}

private func report(_ label: String, driver: ScrollDriver, own: Double, server: Double) {
    let frames = driver.frames
    guard !frames.isEmpty else { return print("  \(label): no frames (is the window covered or the display asleep?)") }
    let refresh = driver.refresh
    let dropped = frames.reduce(0) { $0 + max(0, Int(($1.interval / refresh).rounded()) - 1) }
    let budget = refresh * 1000
    func summary(_ values: [Double]) -> String {
        let sorted = values.sorted()
        return String(format: "median %5.2f, p95 %5.2f, max %5.1f, %3d over %.1f", sorted[sorted.count / 2], sorted[Int(Double(sorted.count) * 0.95)],
                      sorted.last ?? 0, sorted.filter { $0 > budget }.count, budget)
    }
    print(String(format: "  %@ %4d frames, %3d dropped (%4.1f%%), longest gap %5.1f ms | main thread held, ms: %@ | of it CPU: %@ | CPU: app %3.0f%%, window server %3.0f%%",
                 label.padding(toLength: 20, withPad: " ", startingAt: 0) as NSString, frames.count, dropped,
                 Double(dropped) / Double(frames.count + dropped) * 100, (frames.map(\.interval).max() ?? 0) * 1000,
                 summary(frames.map(\.busy)) as NSString, summary(frames.map(\.cpu)) as NSString, own, server)
          + (driver.framesUnderPointer * 2 > frames.count ? " | pointer on the list" : " | pointer away"))
    fflush(stdout)
}
