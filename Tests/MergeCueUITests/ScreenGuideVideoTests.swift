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

    @Test("Each use case shows its own video after switching, forward and back")
    func switching() async throws {
        let model = await makeModel(.standard)
        let guide = try #require(ScreenGuide.make(for: .inbox, mode: .mcp))
        let host = NSHostingView(rootView: ScreenGuideView(model: model, guide: guide))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 896, height: 572), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderFrontRegardless()
        defer { window.close() }
        // Where each row's title is, given the row that is open above it.
        for (index, y) in [(0, nil), (1, 248), (2, 282), (0, 133)] as [(Int, CGFloat?)] {
            if let y { click(window, x: 150, fromTop: y) }
            let id = guide.cases[index].id
            let expected = guide.cases[index].clip
            var shown = false
            for _ in 0..<60 where !shown {
                try await Task.sleep(for: .milliseconds(50))
                guard let view = video(in: host), let layer = layer(of: view) else { continue }
                shown = clip(of: view)?.hasPrefix("guide-\(expected)-") == true && layer.isReadyForDisplay
                    && layer.frame.width == 540 && view.player.currentTime().seconds > 0.1
            }
            #expect(shown, "\(id) shows no video")
        }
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
