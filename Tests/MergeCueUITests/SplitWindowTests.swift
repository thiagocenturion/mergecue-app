import AppKit
import MergeCueCore
@testable import MergeCueUI
import SwiftUI
import Testing

/// The real window with its panels open, resized step by step and with its split lines dragged by mouse events (D149).
/// Every column of a split screen has a scroll view, so AppKit knows where each one really is.
@MainActor
@Suite("Split views in a real window", .serialized)
struct SplitWindowTests {
    enum Case: String, CaseIterable {
        case inbox, inboxReviews, reviewsList, pullRequestsList, reviewsGrid, pullRequestsGrid, rules, settings, taskResult, taskHandoff
        var hasReviewPanel: Bool { [.reviewsList, .pullRequestsList, .reviewsGrid, .pullRequestsGrid].contains(self) }
        var isGrid: Bool { self == .reviewsGrid || self == .pullRequestsGrid }
    }

    @MainActor final class Host {
        let model: AppModel
        let window: NSWindow
        let hosting: NSView
        let kind: Case
        let reviewPanel: Bool

        init(_ kind: Case, reviewPanel: Bool, size: TextSizePreference, width: CGFloat) throws {
            self.kind = kind
            self.reviewPanel = reviewPanel
            var state = MergeCuePreview.makeState(variant: .standard, now: testNow)
            MergeCuePreview.addReviewTask(&state, now: testNow)
            let model = AppModel(backend: MergeCuePreview.makeBackend(variant: .standard, now: testNow), initialState: state, environment: .fixed(now: testNow))
            self.model = model
            model.textSize = size
            model.detailTabsEnabled = false
            switch kind {
            case .inbox:
                model.screen = .inbox
                model.selectedAttentionID = model.state.attention.first?.id
            case .inboxReviews:
                model.screen = .inbox
                model.inboxFilter.scope = .reviewing
                model.selectedChangeRequestID = model.board(.reviews).sections.flatMap(\.ids).first
            case .reviewsList, .reviewsGrid, .pullRequestsList, .pullRequestsGrid:
                let key: BoardKey = kind == .reviewsList || kind == .reviewsGrid ? .reviews : .pullRequests
                model.screen = key == .reviews ? .reviews : .changeRequests
                model.setViewMode(kind.isGrid ? .grid : .list, for: key)
                let id = try #require(model.board(key).sections.flatMap(\.ids).first { model.snapshot(id: $0)?.summary.state == .open })
                model.selectedChangeRequestID = id
                if reviewPanel { model.reviewHandoff = ReviewHandoffRequest(changeRequestID: id, focus: .full) }
            case .rules: model.screen = .rules
            case .settings: model.screen = .settings
            case .taskResult, .taskHandoff:
                let state: TaskState = kind == .taskResult ? .readyForReview : .waitingForAgent
                let record = try #require(model.state.tasks.first { $0.state == state && $0.task.type != .review })
                model.showTask(record.id)
                model.showTaskPanel(.changeRequest, for: record)
            }
            hosting = NSHostingView(rootView: MainWindowView(model: model).environment(\.isLiveRendering, false)
                .transaction { $0.disablesAnimations = true })
            window = NSWindow(contentRect: NSRect(x: -30_000, y: -30_000, width: width, height: 800),
                              styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = hosting
            window.orderFrontRegardless()
            settle()
        }

        func settle(_ seconds: TimeInterval = 0.02) {
            for _ in 0..<2 {
                hosting.layoutSubtreeIfNeeded()
                RunLoop.main.run(until: Date().addingTimeInterval(seconds / 2))
            }
            hosting.layoutSubtreeIfNeeded()
        }

        func resize(_ width: CGFloat) {
            window.setContentSize(NSSize(width: width, height: 800))
            hosting.layoutSubtreeIfNeeded()
        }

        var scale: CGFloat { Theme.textScale(for: model.textSize.dynamicTypeSize) }
        /// Where the screen starts, right of the sidebar.
        var origin: CGFloat {
            let compact = model.sidebarCollapsed || hosting.bounds.width < MainWindowMetrics.compactSidebarThreshold(textScale: scale)
            return (compact ? Theme.compactSidebarWidth : Theme.sidebarWidth) + 2 * Sidebar.floatingInset
        }

        /// The layout the screen should have now.
        var expected: SplitLayout {
            let total = hosting.bounds.width - origin
            let columns: [SplitColumn] = switch kind {
            case .inbox, .inboxReviews: InboxScreen.columns(total: total, textScale: scale)
            case .reviewsList: SplitColumn.listAndDetail(key: "reviews", listWidth: 400, minListWidth: 380, inspector: reviewPanel, total: total, textScale: scale)
            case .pullRequestsList: SplitColumn.listAndDetail(key: "pullRequests", listWidth: 380, minListWidth: 380, inspector: reviewPanel, total: total, textScale: scale)
            case .rules: SplitColumn.listAndDetail(key: "rules", listWidth: 360, minListWidth: 300, inspector: false, total: total, textScale: scale)
            case .settings: SplitColumn.listAndDetail(key: "settings", listWidth: 250, minListWidth: 230, minDetailWidth: 600, inspector: false, total: total, textScale: scale)
            case .reviewsGrid: SplitColumn.board(key: "reviews.boardDetail", detail: true, inspector: reviewPanel, total: total, textScale: scale)
            case .pullRequestsGrid: SplitColumn.board(key: "pullRequests.boardDetail", detail: true, inspector: reviewPanel, total: total, textScale: scale)
            case .taskResult, .taskHandoff: SplitColumn.task(panel: true, total: total, textScale: scale)
            }
            return SplitLayout(total: total, columns: columns, saved: model.splitWidths)
        }

        /// Where column `index` is, in the window.
        func column(_ index: Int, of layout: SplitLayout) -> ClosedRange<CGFloat> {
            var x = origin
            for before in layout.firstShown..<index { x += layout.widths[before] + SplitLayout.line }
            return x...(x + layout.widths[index])
        }

        /// The screen's scroll views, outermost first, with their place in the window.
        var scrollViews: [(view: NSScrollView, frame: CGRect)] {
            func outermost(_ view: NSView) -> [NSScrollView] {
                if let scroll = view as? NSScrollView { return [scroll] }
                return view.subviews.flatMap(outermost)
            }
            return outermost(hosting).map { ($0, $0.convert($0.bounds, to: nil)) }.filter { $0.1.maxX > origin + 1 && $0.1.width > 1 }
        }

        /// The board's scroll view, which spans the screen under the panels.
        var board: NSScrollView? { kind.isGrid ? scrollViews.max { $0.frame.width < $1.frame.width }?.view : nil }

        /// What is wrong with the columns on screen; empty when every scroll view is inside its column, every column is
        /// there, and no column's content is wider than it.
        func problems() -> [String] {
            let layout = expected, board = board
            var found: [String] = [], filled: Set<Int> = []
            for (scroll, frame) in scrollViews {
                if frame.minX < origin - 17 || frame.maxX > hosting.bounds.width + 17 { found.append("\(frame) outside the screen") }
                if scroll === board { continue }
                // Room for shadows reaches 16 pt past a column, never past the line and into its neighbour's content.
                guard let index = layout.widths.indices.first(where: { index in
                    guard layout.shows(index) else { return false }
                    let column = column(index, of: layout)
                    return frame.minX >= column.lowerBound - 17 && frame.maxX <= column.upperBound + 17
                }) else {
                    found.append("\(Int(frame.minX))...\(Int(frame.maxX)) is in no column of \(layout.widths) from \(origin)")
                    continue
                }
                filled.insert(index)
                // The column's main scroll view (not a rail of chips or a diff): its content fits.
                let width = scroll.contentView.bounds.width - scroll.contentInsets.left - scroll.contentInsets.right
                if frame.height > 200, kind != .taskResult, let document = scroll.documentView, document.frame.width > width + 1 {
                    found.append("content \(document.frame.width) in column \(index) of \(width)")
                }
            }
            for index in layout.widths.indices where layout.shows(index) && !filled.contains(index) {
                // The board is checked on its own; Rules and Settings can have a side without a scroll view.
                if (index == 0 && kind.isGrid) || kind == .rules || kind == .settings { continue }
                found.append("column \(index) is missing")
            }
            if let board {
                let frame = board.convert(board.bounds, to: nil)
                if abs(frame.width - 32 - (hosting.bounds.width - origin)) > 1 { found.append("the board changed its width: \(frame.width)") }
            }
            return found
        }

        /// Presses at `x`, moves to each of `points` and lets go.
        func drag(from x: CGFloat, through points: [CGFloat], letGo: Bool = true) {
            send(.leftMouseDown, x)
            for point in points { send(.leftMouseDragged, point) }
            if letGo { send(.leftMouseUp, points.last ?? x) }
            settle()
        }

        func doubleClick(_ x: CGFloat) {
            for count in 1...2 {
                send(.leftMouseDown, x, clicks: count)
                send(.leftMouseUp, x, clicks: count)
            }
            // The reset is animated.
            let start = Date()
            repeat { settle(0.05) } while !problems().isEmpty && Date().timeIntervalSince(start) < 10
        }

        private func send(_ type: NSEvent.EventType, _ x: CGFloat, clicks: Int = 1) {
            guard let event = NSEvent.mouseEvent(with: type, location: NSPoint(x: x, y: 300), modifierFlags: [],
                                                 timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                                                 context: nil, eventNumber: 0, clickCount: clicks, pressure: 1) else { return }
            window.sendEvent(event)
            RunLoop.main.run(until: Date().addingTimeInterval(0.004))
            hosting.layoutSubtreeIfNeeded()
        }
    }

    /// Lets the main actor's other work run: tests beside this one wait on short timers.
    private func breathe() async {
        try? await Task.sleep(for: .milliseconds(1))
    }

    @Test(arguments: Case.allCases)
    func resizingNeverMovesAColumnOverAnother(kind: Case) async throws {
        // The smallest (and default) text and the largest.
        for size in [TextSizePreference.standard, .larger] {
            for reviewPanel in kind.hasReviewPanel ? [false, true] : [false] {
                let host = try Host(kind, reviewPanel: reviewPanel, size: size, width: 1_900)
                defer { host.window.orderOut(nil) }
                let board = host.board
                // Down to the smallest window and back up, as while its edge is dragged.
                let widths = Array(stride(from: CGFloat(1_900), through: 1_080, by: -79)) + [1_080] + Array(stride(from: CGFloat(1_097), through: 1_900, by: 211))
                for width in widths {
                    await breathe()
                    host.resize(width)
                    let problems = host.problems()
                    #expect(problems.isEmpty, "\(kind) \(size) panel \(reviewPanel) at \(width): \(problems)")
                }
                #expect(host.board === board, "the board was not rebuilt")
            }
        }
    }

    /// Every split line dragged past both of its limits, let go, and double-clicked.
    @Test(arguments: Case.allCases)
    func everyLineDragsStopsAndIsSaved(kind: Case) async throws {
        let host = try Host(kind, reviewPanel: kind.hasReviewPanel, size: .standard, width: 1_700)
        defer { host.window.orderOut(nil) }
        let board = host.board
        let start = host.expected
        #expect(start.columns.count == (kind.hasReviewPanel ? 3 : 2) && start.firstShown == 0)
        for line in 1..<start.columns.count {
            let before = host.expected
            let leading = line == 1 && [.reviewsList, .pullRequestsList, .rules, .settings].contains(kind)
            let sized = leading ? line - 1 : line
            let range = before.range(line: line, controlsLeading: leading)
            let x = host.column(line, of: before).lowerBound - SplitLayout.line / 2
            let key = try #require(before.columns[sized].key)

            await breathe()
            // Far to the left, then 30 pt right of where it began: the line is under the pointer again (no dead zone).
            host.drag(from: x, through: [x - 200, x - 2_000, x - 1_000, x + 30])
            let moved = before.widths[sized] + (leading ? 30 : -30)
            #expect(host.model.splitWidth(key) == min(max(moved, range.lowerBound), range.upperBound), "\(kind) line \(line)")
            #expect(host.problems().isEmpty, "\(kind) line \(line): \(host.problems())")

            // Past either limit it stops where the neighbour is at its minimum; the other columns don't move.
            for (point, limit) in [(CGFloat(-3_000), leading ? range.lowerBound : range.upperBound), (3_000, leading ? range.upperBound : range.lowerBound)] {
                await breathe()
                let now = host.column(line, of: host.expected).lowerBound - SplitLayout.line / 2
                host.drag(from: now, through: [now + point / 10, now + point])
                #expect(host.expected.widths[sized] == limit, "\(kind) line \(line)")
                #expect(host.problems().isEmpty, "\(kind) line \(line): \(host.problems())")
                for index in before.widths.indices where index != line && index != line - 1 {
                    #expect(host.expected.widths[index] == before.widths[index], "\(kind): column \(index) moved with line \(line)")
                }
            }
            await breathe()
            host.doubleClick(host.column(line, of: host.expected).lowerBound - SplitLayout.line / 2)
            #expect(host.model.splitWidth(key) == nil, "\(kind) line \(line): a double-click restores it")
        }
        #expect(host.expected == start && host.model.splitWidths.isEmpty)
        #expect(host.board === board, "dragging panels never rebuilds the board")
    }

    /// The smallest case of what broke every line on macOS 26: a focusable view anywhere in the window (D154).
    /// A sheet that takes the window's focus ends the drag; the button still held then moves nothing.
    @Test func aLineDragsBesideAFocusableListAndEndsWhenTheWindowLosesFocus() throws {
        final class Log { var widths: [CGFloat] = [], commits = 0, resets = 0 }
        let log = Log()
        let line = SplitDivider(width: 200, range: 100...400, controlsLeadingPane: true, onDrag: { log.widths.append($0) },
                                onReset: { log.resets += 1 }, onCommit: { log.commits += 1 })
        let window = NSWindow(contentRect: NSRect(x: -30_000, y: -30_000, width: 600, height: 300), styleMask: [.borderless],
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: HStack(spacing: 0) {
            Color.clear.frame(width: 200)
            line
            ScrollView { Text("List") }.focusable()
        })
        window.orderFrontRegardless()
        defer { window.orderOut(nil) }
        func wait() { RunLoop.main.run(until: Date().addingTimeInterval(0.03)) }
        func send(_ type: NSEvent.EventType, _ x: CGFloat, clicks: Int = 1) throws {
            window.sendEvent(try #require(NSEvent.mouseEvent(
                with: type, location: NSPoint(x: x, y: 150), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: clicks, pressure: 1)))
            wait()
        }
        wait()
        let x = 200 + SplitLayout.line / 2
        try send(.leftMouseDown, x)
        try send(.leftMouseDragged, x + 40)
        try send(.leftMouseDragged, x + 25)
        try send(.leftMouseUp, x + 25)
        #expect(log.widths == [240, 225] && log.commits == 1)

        try send(.leftMouseDown, x)
        try send(.leftMouseDragged, x - 30)
        NotificationCenter.default.post(name: NSWindow.didResignKeyNotification, object: window)
        wait()
        #expect(log.widths.last == 170 && log.commits == 2, "the drag ended with the window's focus")
        try send(.leftMouseDragged, x - 90)
        try send(.leftMouseUp, x - 90)
        #expect(log.widths.last == 170 && log.commits == 2)

        // A click changes nothing, a double-click restores.
        for clicks in 1...2 {
            try send(.leftMouseDown, x, clicks: clicks)
            try send(.leftMouseUp, x, clicks: clicks)
        }
        #expect(log.resets == 1 && log.commits == 2)
    }

    /// The window shrinks and the panel closes while a line is held: the width on screen is what gets saved, and nothing
    /// of the drag is left behind.
    @Test func aDragInterruptedByAResizeOrAClosingPanelEndsCleanly() async throws {
        let host = try Host(.reviewsGrid, reviewPanel: true, size: .standard, width: 1_900)
        defer { host.window.orderOut(nil) }
        let x = host.column(2, of: host.expected).lowerBound - SplitLayout.line / 2
        host.drag(from: x, through: [x - 100, x - 300], letGo: false)
        host.resize(1_500)
        host.resize(1_900)
        host.model.closeReviewPanel()
        host.settle()
        let saved = try #require(host.model.splitWidth("reviews.boardDetail.reviewPanel"))
        #expect(saved > 500, "the width it had when the panel closed")
        host.drag(from: 10, through: [])
        #expect(host.model.reviewHandoff == nil)
        host.model.reviewHandoff = ReviewHandoffRequest(changeRequestID: try #require(host.model.selectedChangeRequestID), focus: .full)
        host.settle()
        #expect(host.problems().isEmpty, "\(host.problems())")
        #expect(host.expected.widths[2] == saved)
    }
}
