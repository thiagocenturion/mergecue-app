import AppKit
import MergeCueCore
import SwiftUI
import MergeCueUI

/// Reviews board probe (D85): opens the real window offscreen with the `large` preview plus heavy review pull requests
/// (100+ review cards, stacks of 3, 40 commits and 60 files each), then times opening Reviews, scrolling it twice,
/// selecting, marking approved, reloading and closing the panel: main-thread CPU per phase and slow frames (over
/// 16.7 ms). `MC_HEAVY_STACKS` / `MC_HEAVY_SINGLES` change the extra load (defaults 9 and 30; 0 and 0 = `large` only).
///
///   swift run -c release mergecue-snapshots --probe
@MainActor
func runPerfProbe() {
    let now = MergeCuePreview.referenceDate()
    let model = MergeCuePreview.makeModel(variant: .large, now: now, userFullName: "Preview")
    let environment = ProcessInfo.processInfo.environment
    let stacks = Int(environment["MC_HEAVY_STACKS"] ?? "") ?? 9
    let singles = Int(environment["MC_HEAVY_SINGLES"] ?? "") ?? 30
    if stacks > 0 || singles > 0 {
        model.apply(heavyReviewState(model.state, stacks: stacks, singles: singles))
    }
    model.screen = .inbox
    model.detailTabsEnabled = false
    model.collapsedReviewLanes = []
    let queue = model.reviewQueue
    print("review entries: toReview \(queue.toReview.count), changes \(queue.changesRequested.count), approved \(queue.approved.count), ai \(queue.aiReviewing.count)")
    let hosting = NSHostingView(rootView: MainWindowView(model: model))
    let window = SnapshotWindow(contentRect: NSRect(origin: NSPoint(x: -30_000, y: -30_000), size: NSSize(width: 1440, height: 900)),
                                styleMask: [.borderless], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.contentView = hosting
    window.orderFrontRegardless()
    func update() {
        hosting.layoutSubtreeIfNeeded()
        window.displayIfNeeded()
        CATransaction.flush()
    }
    func cpu() -> Double { Double(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)) / 1_000_000 }
    /// Runs the run loop (animations, tasks) for `seconds`, rendering each 1/60 s; returns main-thread CPU ms.
    func run(_ seconds: Double) -> (cpu: Double, frames: Int, slow: Int) {
        let start = cpu()
        let end = Date().addingTimeInterval(seconds)
        var frames = 0, slow = 0
        while Date() < end {
            let f0 = cpu()
            RunLoop.main.run(until: Date().addingTimeInterval(1.0 / 60))
            update()
            frames += 1
            if cpu() - f0 > 16.7 { slow += 1 }
        }
        return (cpu() - start, frames, slow)
    }
    func phase(_ label: String, _ action: () -> Void) {
        let c0 = cpu(); let w0 = Date()
        action()
        update()
        let first = cpu() - c0
        let firstWall = Date().timeIntervalSince(w0) * 1000
        let a = run(0.5), b = run(1.0), c = run(0.8)
        print(String(format: "%@ first %6.1f ms cpu (%6.1f wall) | 0-0.5s %6.1f cpu, %2d slow | 0.5-1.5s %6.1f, %2d slow | 1.5-2.3s %6.1f, %2d slow",
                     label.padding(toLength: 40, withPad: " ", startingAt: 0) as NSString, first, firstWall, a.cpu, a.slow, b.cpu, b.slow, c.cpu, c.slow))
    }
    update()
    _ = run(2.0)
    let stackTiles = model.reviewBoard.sections.flatMap(\.tiles).filter { $0.stack != nil }
    print("review board: \(model.reviewBoard.sections.flatMap(\.tiles).count) cards, \(stackTiles.count) stacks (\(stackTiles.map(\.members.count)))")
    phase("switch to Inbox") { model.screen = .inbox }
    phase("switch to Reviews (board appears)") { model.screen = .reviews }
    scrollProbe(hosting: hosting, window: window, label: "Reviews scroll pass 1 (cards build)")
    scrollProbe(hosting: hosting, window: window, label: "Reviews scroll pass 2 (all built)")
    if ProcessInfo.processInfo.environment["MC_SCROLL_LOOP"] != nil {
        print("LOOP START"); fflush(stdout)
        for _ in 0..<6 { scrollProbe(hosting: hosting, window: window, label: "loop") }
        print("LOOP END"); fflush(stdout)
        exit(0)
    }

    let toReview = queue.toReview.map(\.id)
    // `MC_SELECT_LOOP=1`: switch the selection back and forth for a profiler (`sample`), then exit.
    if environment["MC_SELECT_LOOP"] != nil {
        model.openChangeRequest(toReview[5])
        update()
        _ = run(0.5)
        print("LOOP START"); fflush(stdout)
        var total = 0.0
        for index in 0..<40 {
            total += cpuMilliseconds { model.openChangeRequest(toReview[index % 6]); update() }
            _ = run(0.05)
        }
        print(String(format: "select another pull request, first frame: %.1f ms on average", total / 40))
        print("LOOP END"); fflush(stdout)
        exit(0)
    }
    // `MC_MARK_LOOP=1`: mark a pull request approved and clear the mark, over and over, then exit.
    if environment["MC_MARK_LOOP"] != nil, let key = model.snapshot(id: toReview[1])?.key {
        print("LOOP START"); fflush(stdout)
        var total = 0.0
        for index in 0..<40 {
            total += cpuMilliseconds { model.setReviewMark(index % 2 == 0 ? .approved : nil, for: key); update() }
            _ = run(0.05)
        }
        print(String(format: "mark or clear, first frame: %.1f ms on average", total / 40))
        print("LOOP END"); fflush(stdout)
        exit(0)
    }
    // `MC_IDLE_LOOP=1`: open a pull request and idle for 8 s (what keeps the open panel busy), then exit.
    if environment["MC_IDLE_LOOP"] != nil {
        model.openChangeRequest(toReview[0])
        update()
        print("LOOP START"); fflush(stdout)
        let idle = run(8)
        print(String(format: "idle with the panel open: %.0f ms main-thread CPU per second, %d slow frames", idle.cpu / 8, idle.slow))
        print("LOOP END"); fflush(stdout)
        exit(0)
    }
    phase("select A (detail opens)") { model.openChangeRequest(toReview[0]) }
    phase("select B (detail switches)") { model.openChangeRequest(toReview[1]) }
    phase("select C") { model.openChangeRequest(toReview[2]) }
    phase("mark B approved (withAnimation)") {
        withAnimation(.smooth) { model.setReviewMark(.approved, for: model.snapshot(id: toReview[1])!.key) }
    }
    phase("mark C approved, no animation") { model.setReviewMark(.approved, for: model.snapshot(id: toReview[2])!.key) }
    phase("apply(same state) (any engine reload)") { model.apply(model.state) }
    phase("tick()") { model.tick() }
    phase("seenApprovals change (1 PR)") { model.seenApprovals["probe"] = ["x"] }
    phase("close detail") { model.selectedChangeRequestID = nil }
    phase("mark D approved, detail closed") {
        withAnimation(.smooth) { model.setReviewMark(.approved, for: model.snapshot(id: toReview[3])!.key) }
    }
    // Derivation costs alone.
    let n = 20
    var t = cpu(); for _ in 0..<n { _ = model.reviewBoard }; print(String(format: "reviewBoard derivation %.2f ms", (cpu() - t) / Double(n)))
    t = cpu(); for _ in 0..<n { _ = model.reviewQueue }; print(String(format: "reviewQueue derivation %.2f ms", (cpu() - t) / Double(n)))
    t = cpu(); for _ in 0..<n { _ = PopoverDerivation.derive(from: model.state, now: now) }; print(String(format: "PopoverDerivation %.2f ms", (cpu() - t) / Double(n)))
    window.orderOut(nil)
}

@MainActor
func scrollProbe(hosting: NSView, window: NSWindow, label: String) {
    func update() { hosting.layoutSubtreeIfNeeded(); window.displayIfNeeded(); CATransaction.flush(); RunLoop.main.run(until: Date()) }
    guard let scroll = scrollViews(in: hosting).max(by: { ($0.documentView?.frame.height ?? 0) < ($1.documentView?.frame.height ?? 0) }) else { return }
    scroll.contentView.scroll(to: .zero); scroll.reflectScrolledClipView(scroll.contentView); update()
    var steps: [Double] = []
    var offset: CGFloat = 0
    for _ in 0..<200 {
        let maxOffset = max(0, (scroll.documentView?.frame.height ?? 0) - scroll.contentView.bounds.height)
        guard offset < maxOffset else { break }
        offset = min(offset + 48, maxOffset)
        steps.append(cpuMilliseconds {
            scroll.contentView.scroll(to: NSPoint(x: 0, y: offset)); scroll.reflectScrolledClipView(scroll.contentView); update()
        })
    }
    let sorted = steps.sorted()
    print(String(format: "%@ %d steps, height %.0f: mean %.1f, p95 %.1f, max %.1f, total %.0f ms, %d over 16.7",
                 label, steps.count, scroll.documentView?.frame.height ?? 0, steps.reduce(0, +) / Double(max(1, steps.count)),
                 sorted.isEmpty ? 0 : sorted[Int(Double(sorted.count) * 0.95)], sorted.last ?? 0, steps.reduce(0, +), steps.filter { $0 > 16.7 }.count))
    // The five slowest steps and where they were.
    let worst = steps.enumerated().sorted { $0.element > $1.element }.prefix(5).map { String(format: "#%d@%.0fpt %.1f", $0.offset, CGFloat($0.offset + 1) * 48, $0.element) }
    print("  slowest: " + worst.joined(separator: ", "))
}

/// Review PRs like live ones: `stacks` stacks of 3 and `singles` single PRs cloned from review-requested ones, each
/// with 40 commits, 60 changed files and the source's threads.
@MainActor
func heavyReviewState(_ state: AppState, stacks: Int, singles: Int) -> AppState {
    var state = state
    let bases = ReviewQueue.run(state: state, filter: ChangeRequestFilter(), now: MergeCuePreview.referenceDate()).toReview.map(\.snapshot)
    guard !bases.isEmpty else { return state }
    var number = 9_000
    func clone(_ base: ChangeRequestSnapshot, source: String, target: String) -> ChangeRequestSnapshot {
        number += 1
        var copy = base
        let key = ChangeRequestKey(repo: base.key.repo, remoteID: "heavy-\(number)", number: number)
        copy.summary.key = key
        copy.summary.title = "Heavy review \(number): " + base.summary.title
        copy.summary.sourceBranch = source
        copy.summary.targetBranch = target
        copy.summary.updatedAt = base.summary.updatedAt.addingTimeInterval(Double(-number))
        copy.commits = (0..<40).map { CommitInfo(sha: String(format: "%040x", number * 100 + $0), title: "Commit \($0) of \(number): adjust things",
                                                 author: "dev", authoredAt: base.summary.updatedAt.addingTimeInterval(Double(-$0 * 3600))) }
        copy.changedFiles = (0..<60).map { ChangedFile(path: "Sources/Module\($0 % 7)/File\($0).swift", status: .modified, additions: $0 * 3, deletions: $0) }
        return copy
    }
    for index in 0..<stacks {
        let base = bases[index % bases.count]
        let a = clone(base, source: "stack\(index)/a", target: "main")
        let b = clone(base, source: "stack\(index)/b", target: "stack\(index)/a")
        let c = clone(base, source: "stack\(index)/c", target: "stack\(index)/b")
        state.changeRequests += [a, b, c]
    }
    for index in 0..<singles {
        let base = bases[index % bases.count]
        state.changeRequests.append(clone(base, source: "single\(index)", target: "main"))
    }
    return state
}

/// `mergecue-snapshots --bench-board-card` (D86): main-thread CPU to build and draw one Reviews board card from scratch,
/// over the probe's heavy review set (stacks and singles with 40 commits and 60 files). `MC_BENCH_GLASS=off` measures
/// without Liquid Glass; `MC_BENCH_LOOP=1` keeps building for a profiler.
@MainActor
func runBoardCardBench() {
    let now = MergeCuePreview.referenceDate()
    let model = MergeCuePreview.makeModel(variant: .large, now: now, userFullName: "Preview")
    model.apply(heavyReviewState(model.state, stacks: 9, singles: 30))
    let ids = BenchViews.reviewTileIDs(model: model)
    let stacks = Set(model.reviewBoard.sections.flatMap(\.tiles).filter { $0.stack != nil }.map(\.id))
    let perRound = 12
    let loop = ProcessInfo.processInfo.environment["MC_BENCH_LOOP"] != nil
    let rounds = loop ? 400 : 30
    let window = SnapshotWindow(contentRect: NSRect(x: -30_000, y: -30_000, width: 400, height: 6_000),
                                styleMask: [.borderless], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.orderFrontRegardless()
    if loop { print("LOOP START"); fflush(stdout) }
    var single: [Double] = [], stacked: [Double] = []
    for round in 0..<rounds {
        let start = (round * perRound) % max(ids.count - perRound, 1)
        let slice = Array(ids[start..<min(start + perRound, ids.count)])
        let hosting = NSHostingView(rootView: BenchViews.reviewCards(model: model, tileIDs: slice))
        let ms = cpuMilliseconds {
            window.contentView = hosting
            hosting.layoutSubtreeIfNeeded()
            window.displayIfNeeded()
            CATransaction.flush()
            RunLoop.main.run(until: Date())
        }
        // Weighted: a stack card counts as its rows.
        let weight = slice.reduce(0.0) { $0 + (stacks.contains($1) ? 3 : 1) }
        let stackShare = slice.filter(stacks.contains).count
        if round > 0 { (stackShare > 0 ? { stacked.append(ms / weight) } : { single.append(ms / weight) })() }
        settle(0.02)
    }
    if loop { print("LOOP END"); fflush(stdout) }
    window.orderOut(nil)
    func median(_ values: [Double]) -> Double { values.isEmpty ? 0 : values.sorted()[values.count / 2] }
    print(String(format: "Reviews board card: %.2f ms per card (rounds without stacks), %.2f ms per stack row (rounds with stacks); %d cards",
                 median(single), median(stacked), ids.count))
}
