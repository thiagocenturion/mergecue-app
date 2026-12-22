import AppKit
import AVFoundation
import SwiftUI
import Testing
@testable import MergeCueUI

/// Choosing another use case plays its video, in a real window (D132).
@MainActor
@Suite(.serialized) struct ScreenGuideVideoTests {
    private func video(in view: NSView) -> LoopingVideoView? {
        if let video = view as? LoopingVideoView { return video }
        return view.subviews.lazy.compactMap { self.video(in: $0) }.first
    }

    private func layer(of view: LoopingVideoView) -> AVPlayerLayer? {
        view.layer?.sublayers?.lazy.compactMap { $0 as? AVPlayerLayer }.first
    }

    private func clip(of view: LoopingVideoView) -> String? {
        (view.player.currentItem?.asset as? AVURLAsset)?.url.deletingPathExtension().lastPathComponent
    }

    private func click(_ window: NSWindow, x: CGFloat, fromTop y: CGFloat) {
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            guard let event = NSEvent.mouseEvent(with: type, location: NSPoint(x: x, y: 572 - y), modifierFlags: [],
                                                 timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                                                 context: nil, eventNumber: 0, clickCount: 1, pressure: 1) else { continue }
            window.sendEvent(event)
        }
    }

    /// The guide in a window, with Reduce Motion set here: GitHub's macOS runners have it on, most Macs don't.
    private func open(_ guide: ScreenGuide, reduceMotion: Bool) async -> (NSWindow, NSView) {
        let model = await makeModel(.standard)
        let host = NSHostingView(rootView: ScreenGuideView(model: model, guide: guide).environment(\.guideReduceMotion, reduceMotion))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 896, height: 572), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderFrontRegardless()
        return (window, host)
    }

    /// Time-based with a generous deadline: a fixed number of short sleeps runs out on a loaded machine.
    private func waitUntil(_ condition: () -> Bool) async throws -> Bool {
        let clock = ContinuousClock()
        let end = clock.now + .seconds(20)
        while clock.now < end {
            if condition() { return true }
            try await Task.sleep(for: .milliseconds(50))
        }
        return condition()
    }

    private func plays(_ clipName: String, in host: NSView) -> Bool {
        guard let view = video(in: host), let layer = layer(of: view) else { return false }
        return clip(of: view)?.hasPrefix("guide-\(clipName)-") == true && layer.isReadyForDisplay
            && layer.frame.width == 540 && view.player.currentTime().seconds > 0.1
    }

    /// What a failure needs to say: a missing view, another clip and a video that never starts look the same otherwise.
    private func status(_ host: NSView) -> String {
        guard let view = video(in: host) else { return "no video view" }
        let item = view.player.currentItem
        return "clip \(clip(of: view) ?? "none"), ready \(layer(of: view)?.isReadyForDisplay == true), "
            + "width \(layer(of: view)?.frame.width ?? 0), time \(view.player.currentTime().seconds), rate \(view.player.rate), "
            + "item status \(item?.status.rawValue ?? -1), error \(String(describing: item?.error))"
    }

    @Test("Each use case shows its own video after switching, forward and back")
    func switching() async throws {
        let guide = try #require(ScreenGuide.make(for: .inbox, mode: .mcp))
        let (window, host) = await open(guide, reduceMotion: false)
        defer { window.close() }
        // Where each row's title is, given the row that is open above it.
        for (index, y) in [(0, nil), (1, 248), (2, 282), (0, 133)] as [(Int, CGFloat?)] {
            if let y { click(window, x: 150, fromTop: y) }
            let shown = try await waitUntil { plays(guide.cases[index].clip, in: host) }
            #expect(shown, "\(guide.cases[index].id) shows no video: \(status(host))")
        }
    }

    @Test("With Reduce Motion, a use case shows its still until Play is clicked")
    func reduceMotion() async throws {
        let guide = try #require(ScreenGuide.make(for: .inbox, mode: .mcp))
        let (window, host) = await open(guide, reduceMotion: true)
        defer { window.close() }
        try await Task.sleep(for: .milliseconds(300))
        #expect(video(in: host) == nil)
        // The Play button, at the video's bottom right.
        click(window, x: 845, fromTop: 528)
        let shown = try await waitUntil { plays(guide.cases[0].clip, in: host) }
        #expect(shown, "Play shows no video: \(status(host))")
    }

    @Test("An open guide doesn't stop MergeCue from quitting")
    func quitting() async throws {
        let model = await makeModel(.standard)
        let controller = MainWindowController(model: model)
        let window = try #require(controller.window)
        window.orderFrontRegardless()
        defer { window.close() }
        model.screenGuide = ScreenGuide.make(for: .inbox, mode: .mcp)
        for _ in 0..<60 where window.attachedSheet == nil { try await Task.sleep(for: .milliseconds(50)) }
        let sheet = try #require(window.attachedSheet)
        #expect(!sheet.preventsApplicationTerminationWhenModal)
        model.closeScreenGuide()
        for _ in 0..<60 where window.attachedSheet != nil { try await Task.sleep(for: .milliseconds(50)) }
        #expect(window.attachedSheet == nil)
    }
}
