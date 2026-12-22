// `mergecue-snapshots --bench-detail`: how long switching the selected PR/MR (or inbox item) takes before its detail
// is on screen and settled (D66). Preview data, variant `large`, plus a few "heavy" change requests with many long
// Markdown comments (closer to a busy real PR than the uniform stress data).
//
// For each screen the real `MainWindowView` is hosted offscreen (rendered live, like the app). Each switch reports the
// main-thread CPU from setting the selection to the first frame committed: what blocks the click. (Wall time until
// idle is not measurable here: the aurora background keeps the main thread busy for seconds after any change.)
// Run in release for numbers close to the app: `swift run -c release mergecue-snapshots --bench-detail`.

import AppKit
import MergeCueCore
import MergeCueUI
import QuartzCore
import SwiftUI

/// Heavy synthetic comments (preview data): headings, lists, code, links and HTML like real review bodies.
private func heavyBody(_ index: Int) -> String {
    """
    Preview data: **comment \(index)**. I think the `ledger.reconcile()` path still misses the retry case, see \
    [the design note](https://example.com/notes/\(index)) and <b>the old behaviour</b> before the refactor.

    - first, the batch size is read twice;
    - second, `flush()` runs before the lock is taken;
    - third, errors from <code>commit</code> are swallowed.

    ```swift
    func reconcile(_ batch: [Entry]) throws {
        for entry in batch where entry.isPending {
            try store.apply(entry)
        }
    }
    ```

    > Quoted from the earlier review: keep the old name for one release.

    Would you mind adding a test for the empty batch? <br> Thanks!
    """
}

/// The state plus `count` heavy change requests (copies of large ones with `threads` threads of `replies` comments).
private func addingHeavyChangeRequests(to state: AppState, count: Int, threads: Int, replies: Int) -> (AppState, [String]) {
    var state = state
    let sources = state.changeRequests.filter { $0.summary.title.hasPrefix("Preview stress change") }.prefix(count)
    var ids: [String] = []
    for source in sources {
        var snapshot = source
        let key = snapshot.key
        var built: [ReviewThread] = []
        for t in 0..<threads {
            guard var thread = source.threads.first(where: { $0.anchor != nil }) else { break }
            thread.key = ThreadKey(changeRequest: key, remoteID: "heavy-\(t)", kind: thread.key.kind)
            let template = thread.comments[0]
            thread.comments = (0..<replies).map { r in
                var comment = template
                comment.id = "heavy-\(key.number)-\(t)-\(r)"
                comment.body = heavyBody(t * replies + r)
                comment.createdAt = template.createdAt.addingTimeInterval(Double(r * 60 - t * 900))
                comment.inReplyToID = r == 0 ? nil : "heavy-\(key.number)-\(t)-0"
                return comment
            }
            if var anchor = thread.anchor {
                anchor.path = "Sources/Heavy/File\(t).swift"
                anchor.line = 10 + t
                thread.anchor = anchor
            }
            thread.lastActivityAt = thread.comments.map(\.createdAt).max() ?? thread.lastActivityAt
            built.append(thread)
        }
        snapshot.threads = built
        snapshot.description = (0..<4).map(heavyBody).joined(separator: "\n\n")
        state.changeRequests = state.changeRequests.map { $0.id == snapshot.id ? snapshot : $0 }
        ids.append(snapshot.id)
    }
    return (state, ids)
}

func runDetailBench() {
    let now = MergeCuePreview.referenceDate()
    let size = NSSize(width: 1280, height: 860)
    let rounds = Int(ProcessInfo.processInfo.environment["MC_BENCH_ROUNDS"] ?? "") ?? 6
    print("mergecue-snapshots --bench-detail (preview data, variant large + heavy PRs)")
    print("Switching the selection (main-thread CPU from the click to the first frame; median and max, ms):")
    for screen in [MainScreen.changeRequests, .reviews, .inbox] {
        let model = MergeCuePreview.makeModel(variant: .large, now: now, userFullName: "Preview")
        let (heavyState, heavyIDs) = addingHeavyChangeRequests(to: model.state, count: 6, threads: 24, replies: 4)
        model.apply(heavyState)
        model.screen = screen
        model.detailTabsEnabled = false
        model.collapsedReviewLanes = []
        let hosting = NSHostingView(rootView: MainWindowView(model: model))
        let window = SnapshotWindow(contentRect: NSRect(origin: NSPoint(x: -30_000, y: -30_000), size: size),
                                    styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = hosting
        window.orderFrontRegardless()
        func update() {
            hosting.layoutSubtreeIfNeeded()
            window.displayIfNeeded()
            CATransaction.flush()
        }
        update()
        settle(1.5)

        func measure(_ ids: [String], select: (String) -> Void) -> (median: Double, max: Double) {
            var firsts: [Double] = []
            for id in ids {
                firsts.append(cpuMilliseconds {
                    select(id)
                    update()
                })
                settle(0.4)
            }
            let sorted = firsts.sorted()
            return (sorted[sorted.count / 2], sorted.last ?? 0)
        }

        let line: (String, (median: Double, max: Double)) -> Void = { label, result in
            print(String(format: "  %@ median %7.1f | max %7.1f", label.padding(toLength: 34, withPad: " ", startingAt: 0) as NSString,
                         result.median, result.max))
        }
        switch screen {
        case .inbox:
            let ids = model.state.attention.filter { $0.thread != nil }.map(\.id)
            let picks = (0..<rounds).compactMap { ids.dropFirst(20 + $0 * 41).first }
            line("Inbox, items", measure(picks) { model.selectedAttentionID = $0 })
            let heavyItems = heavyIDs.compactMap { id in model.state.attention.first { $0.changeRequest.id == id }?.id }
            if !heavyItems.isEmpty { line("Inbox, items of heavy PRs", measure(heavyItems) { model.selectedAttentionID = $0 }) }
        default:
            let ids = model.state.changeRequests.map(\.id).filter { !heavyIDs.contains($0) }
            let picks = (0..<rounds).compactMap { ids.dropFirst(30 + $0 * 11).first }
            line("\(screen.title), typical PRs", measure(picks) { model.openChangeRequest($0) })
            line("\(screen.title), heavy PRs", measure(Array(heavyIDs.prefix(rounds))) { model.openChangeRequest($0) })
            // Back to one seen before: what a cache can make free.
            line("\(screen.title), revisit heavy PRs", measure(Array(heavyIDs.prefix(rounds))) { model.openChangeRequest($0) })
        }
        window.orderOut(nil)
    }
}
