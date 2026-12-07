// `mergecue-snapshots --bench-card`: main-thread CPU time to build and draw one Inbox card (D63), over the
// `large` preview variant. Each round hosts a fresh column of cards offscreen, so every card is built from scratch.

import AppKit
import MergeCueCore
import MergeCueUI
import QuartzCore
import SwiftUI

@MainActor
func runCardBench() {
    let now = Date(timeIntervalSince1970: 1_790_000_000)
    let model = MergeCuePreview.makeModel(variant: .large, now: now, userFullName: "Preview")
    let ids = BenchViews.inboxCardIDs(model: model)
    let perRound = 24
    let rounds = Int(ProcessInfo.processInfo.environment["MC_BENCH_ROUNDS"] ?? "") ?? 24
    let window = SnapshotWindow(contentRect: NSRect(x: -30_000, y: -30_000, width: 700, height: 4_000),
                                styleMask: [.borderless], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.orderFrontRegardless()
    var perCard: [Double] = []
    for round in 0..<rounds {
        let start = (round * perRound) % max(ids.count - perRound, 1)
        let slice = Array(ids[start..<min(start + perRound, ids.count)])
        let hosting = NSHostingView(rootView: BenchViews.inboxCards(model: model, ids: slice))
        let ms = cpuMilliseconds {
            window.contentView = hosting
            hosting.layoutSubtreeIfNeeded()
            window.displayIfNeeded()
            CATransaction.flush()
            RunLoop.main.run(until: Date())
        }
        if round > 0 { perCard.append(ms / Double(slice.count)) }
        settle(0.05)
    }
    window.orderOut(nil)
    let sorted = perCard.sorted()
    print(String(format: "Inbox card: %.2f ms median, %.2f ms p90 per card (%d rounds of %d, %d cards in the Inbox)",
                 sorted[sorted.count / 2], sorted[Int(Double(sorted.count) * 0.9)], perCard.count, perRound, ids.count))
}
