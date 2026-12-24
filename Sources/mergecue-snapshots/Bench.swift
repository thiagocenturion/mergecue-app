// `mergecue-snapshots --bench`: list performance over the `large` preview variant (preview data, D63).
//
// Part 1 times the model derivations the list screens run when they render (median of several runs).
// Part 2 hosts the real `MainWindowView` in an offscreen window (rendered live, like the app), scrolls each list screen
// step by step and times the main-thread CPU work per step (SwiftUI update, layout, AppKit display, Core Animation
// commit). Steps over 16.7 ms would drop a frame at 60 Hz. Run it in release for numbers close to the app: `swift run -c release mergecue-snapshots --bench`.

import AppKit
import MergeCueCore
import MergeCueUI
import QuartzCore
import SwiftUI

/// Median main-thread CPU time of `body` in milliseconds.
func benchMedian(_ runs: Int = 9, _ body: () -> Void) -> Double {
    var samples: [Double] = []
    for _ in 0..<runs { samples.append(cpuMilliseconds(body)) }
    return samples.sorted()[samples.count / 2]
}

func benchLine(_ label: String, _ value: Double) {
    print("  " + label.padding(toLength: 48, withPad: " ", startingAt: 0) + String(format: "%8.2f ms", value))
}

/// Every scroll view under `view`, deepest first.
func scrollViews(in view: NSView) -> [NSScrollView] {
    view.subviews.flatMap(scrollViews(in:)) + ((view as? NSScrollView).map { [$0] } ?? [])
}

func runListBench() {
    let now = MergeCuePreview.referenceDate()
    let model = MergeCuePreview.makeModel(variant: .large, now: now, userFullName: "Preview")
    let state = model.state
    print("mergecue-snapshots --bench (preview data, variant large)")
    print("  \(state.changeRequests.count) change requests, \(state.attention.count) attention items, \(state.tasks.count) tasks")

    print("Model derivations (median):")
    benchLine("InboxQuery.run", benchMedian { _ = InboxQuery.run(state: state, filter: model.inboxFilter, now: now) })
    let result = InboxQuery.run(state: state, filter: model.inboxFilter, now: now)
    benchLine("InboxResult.prGroups", benchMedian { _ = result.prGroups(now: now) })
    let groups = result.prGroups(now: now)
    let cards = groups.flatMap(\.items)
    print("  \(groups.count) groups, \(cards.count) cards")
    benchLine("Per-card conversation reads, all cards", benchMedian(5) {
        for item in cards {
            _ = model.conversationIsUnread(item)
            _ = model.activeConversationTask(for: item)
            _ = model.conversationThread(for: item)
            _ = model.conversationItems(for: item)
            _ = model.providerURL(for: item)
        }
    })
    benchLine("Group unread counts, all groups", benchMedian(5) {
        for group in groups { _ = group.items.filter { model.conversationIsUnread($0) }.count }
    })
    benchLine("ChangeRequestQueryUI.run (Pull requests)", benchMedian { _ = ChangeRequestQueryUI.run(state: state, filter: model.changeRequestFilter, now: now) })
    benchLine("ReviewQueue.run (Reviews)", benchMedian { _ = ReviewQueue.run(state: state, filter: model.reviewFilter, now: now) })
    benchLine("PopoverDerivation.derive (tick)", benchMedian { _ = PopoverDerivation.derive(from: state, now: now) })

    print("Scrolling (main-thread CPU time per 48 pt step; 3 passes, steps over 16.7 ms would drop a 60 Hz frame):")
    let size = NSSize(width: 1280, height: 860)
    // MC_BENCH_SCREEN=reviews limits the run to one screen; MC_BENCH_PASSES sets the scroll passes (profiling).
    let only = ProcessInfo.processInfo.environment["MC_BENCH_SCREEN"]
    let passes = Int(ProcessInfo.processInfo.environment["MC_BENCH_PASSES"] ?? "") ?? 3
    for screen in [MainScreen.inbox, .changeRequests, .reviews, .tasks] where only.map({ $0 == screen.rawValue }) ?? true {
        let screenModel = MergeCuePreview.makeModel(variant: .large, now: now, userFullName: "Preview")
        screenModel.screen = screen
        screenModel.detailTabsEnabled = false
        screenModel.collapsedReviewLanes = []
        let hosting = NSHostingView(rootView: MainWindowView(model: screenModel))
        let window = SnapshotWindow(contentRect: NSRect(origin: NSPoint(x: -30_000, y: -30_000), size: size),
                                    styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = hosting
        window.orderFrontRegardless()
        func update() {
            hosting.layoutSubtreeIfNeeded()
            window.displayIfNeeded()
            CATransaction.flush()
            RunLoop.main.run(until: Date())
        }
        let firstLayout = cpuMilliseconds(update)
        settle(1.5)
        guard let scroll = scrollViews(in: hosting).max(by: {
            ($0.documentView?.frame.height ?? 0) < ($1.documentView?.frame.height ?? 0)
        }) else {
            print("  \(screen.title): no scroll view found")
            window.orderOut(nil)
            continue
        }
        var steps: [Double] = []
        for _ in 0..<passes {
            scroll.contentView.scroll(to: .zero)
            scroll.reflectScrolledClipView(scroll.contentView)
            update()
            settle(0.2)
            var offset: CGFloat = 0
            for _ in 0..<160 {
                let maxOffset = max(0, (scroll.documentView?.frame.height ?? 0) - scroll.contentView.bounds.height)
                guard offset < maxOffset else { break }
                offset = min(offset + 48, maxOffset)
                steps.append(cpuMilliseconds {
                    scroll.contentView.scroll(to: NSPoint(x: 0, y: offset))
                    scroll.reflectScrolledClipView(scroll.contentView)
                    update()
                })
            }
        }
        // Clock ticks and selection changes while scrolled down: how much of the screen re-renders.
        var ticks: [Double] = []
        var selects: [Double] = []
        // MC_BENCH_ROUNDS sets the tick and select rounds (profiling).
        let rounds = Int(ProcessInfo.processInfo.environment["MC_BENCH_ROUNDS"] ?? "") ?? 5
        for round in 0..<rounds {
            ticks.append(cpuMilliseconds {
                screenModel.tick()
                update()
            })
            settle(0.3)
            selects.append(cpuMilliseconds {
                switch screen {
                case .inbox:
                    // MC_BENCH_SELECT=visible clicks one of the first cards (on screen with MC_BENCH_PASSES=0) instead
                    // of a far one the list then scrolls to.
                    if ProcessInfo.processInfo.environment["MC_BENCH_SELECT"] == "visible" {
                        let shown = InboxQuery.run(state: screenModel.state, filter: screenModel.inboxFilter, now: screenModel.now,
                                                   showRead: screenModel.showReadInInbox).prGroups(now: screenModel.now).flatMap(\.items)
                        screenModel.selectedAttentionID = shown.dropFirst(round % 5).first?.id
                    } else {
                        screenModel.selectedAttentionID = screenModel.state.attention.dropFirst((30 + round * 37) % 700).first?.id
                    }
                case .changeRequests, .reviews:
                    screenModel.selectedChangeRequestID = screenModel.state.changeRequests.dropFirst((30 + round * 13) % 100).first?.id
                default: screenModel.selectedTaskID = nil
                }
                update()
            })
            settle(0.6)
        }
        window.orderOut(nil)

        let sorted = steps.sorted()
        let mean = steps.isEmpty ? 0 : steps.reduce(0, +) / Double(steps.count)
        let p95 = sorted.isEmpty ? 0 : sorted[min(sorted.count - 1, Int(Double(sorted.count) * 0.95))]
        let over = steps.filter { $0 > 16.7 }.count
        print(String(format: "  %@ first %6.1f | %3d steps: mean %5.2f, p95 %6.2f, max %6.2f, %3d over 16.7 | tick %5.1f | select %6.1f (ms, medians)",
                     screen.title.padding(toLength: 14, withPad: " ", startingAt: 0) as NSString, firstLayout, steps.count, mean, p95,
                     sorted.last ?? 0, over, ticks.sorted()[ticks.count / 2], selects.sorted()[selects.count / 2]))
    }
}

/// Main-thread CPU time of `body` in milliseconds (steadier than wall time on a busy machine).
func cpuMilliseconds(_ body: () -> Void) -> Double {
    let start = clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)
    body()
    return Double(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID) - start) / 1_000_000
}
