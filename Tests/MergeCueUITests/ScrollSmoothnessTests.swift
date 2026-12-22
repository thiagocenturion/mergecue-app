import AppKit
import SwiftUI
import Testing
@testable import MergeCueUI

/// What keeps lists smooth under the pointer and below a moving mark (D139). Frame pacing itself is measured with
/// `mergecue-snapshots --bench-live`, which needs a screen.
@MainActor
@Suite("Scroll smoothness")
struct ScrollSmoothnessTests {
    @Test("A list at rest passes hover on at once")
    func restingListHovers() {
        let gate = HoverGate()
        var seen: [Bool] = []
        gate.hover(true, of: HoverToken()) { seen.append($0) }
        #expect(seen == [true])
    }

    @Test("Cards that pass under the pointer never light up; the one it ends on does")
    func movingListHoldsHover() {
        let gate = HoverGate()
        let passing = HoverToken(), last = HoverToken()
        var passingSeen: [Bool] = [], lastSeen: [Bool] = []
        gate.moved()
        gate.hover(true, of: passing) { passingSeen.append($0) }
        gate.hover(false, of: passing) { passingSeen.append($0) }
        gate.hover(true, of: last) { lastSeen.append($0) }
        #expect(!passingSeen.contains(true))
        #expect(lastSeen.isEmpty)
        gate.settle()
        #expect(!passingSeen.contains(true))
        #expect(lastSeen == [true])
        #expect(!gate.isMoving)
    }

    @Test("A card that was lit goes dark as soon as the list carries it away")
    func leavingIsNotHeldBack() {
        let gate = HoverGate()
        let card = HoverToken()
        var seen: [Bool] = []
        gate.hover(true, of: card) { seen.append($0) }
        gate.moved()
        gate.hover(false, of: card) { seen.append($0) }
        #expect(seen == [true, false])
        gate.settle()
        #expect(seen == [true, false])
    }

    @Test("The list settles by itself", .timeLimit(.minutes(1)))
    func settlesAlone() async throws {
        let gate = HoverGate()
        gate.moved()
        await withCheckedContinuation { done in
            gate.hover(true, of: HoverToken()) { _ in done.resume() }
        }
        #expect(!gate.isMoving)
    }

    @Test("The spokes light one after the other, there and back, without a jump")
    func spokeWave() {
        let start = SpokeMotion.step
        for index in 1..<SpokeMotion.count {
            #expect(abs(SpokeMotion.opacity(index: index, at: start * Double(index)) - 1) < 0.001)
            let back = SpokeMotion.wave + start * Double(SpokeMotion.count - index)
            #expect(abs(SpokeMotion.opacity(index: index, at: back) - 1) < 0.001)
        }
        for index in 0..<SpokeMotion.count {
            var last = SpokeMotion.opacity(index: index, at: 0)
            for tick in 1...2500 {
                let value = SpokeMotion.opacity(index: index, at: Double(tick) / 1000)
                #expect((SpokeMotion.dimmed - 0.001...1.001).contains(value))
                #expect(abs(value - last) < 0.05)
                last = value
            }
        }
    }

    @Test("A looping mark hands its animation to Core Animation, also after its row was taken out and put back")
    func loopingMarkRunsInCoreAnimation() throws {
        let context = try #require(CGContext(data: nil, width: 16, height: 16, bitsPerComponent: 8, bytesPerRow: 0,
                                             space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        let image = try #require(context.makeImage())
        let pictures = SpokeMotion.pictures(of: image)
        #expect(pictures.count == SpokeMotion.count)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 40, height: 40), styleMask: [.borderless], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        let view = LoopingMarkView(frame: NSRect(x: 0, y: 0, width: 16, height: 16))
        view.show(pictures, scale: 1, loops: SpokeMotion.animations())
        for _ in 0..<2 {
            window.contentView?.addSubview(view)
            let marks = view.layer?.sublayers?.first?.sublayers ?? []
            #expect(marks.count == SpokeMotion.count)
            #expect(marks.allSatisfy { $0.animation(forKey: "loop")?.repeatCount == .infinity })
            view.removeFromSuperview()
        }
    }
}
