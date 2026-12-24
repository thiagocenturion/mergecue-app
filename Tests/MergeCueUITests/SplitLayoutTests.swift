import CoreGraphics
import Foundation
@testable import MergeCueUI
import SwiftUI
import Testing

/// The one layout behind every split view (D149), tried with thousands of windows, saved widths, text sizes, panels
/// and drags. Seeded, so a failure repeats.
@Suite("Split layout")
struct SplitLayoutTests {
    enum Screen: CaseIterable {
        case inbox, reviews, pullRequests, rules, settings, board, task

        /// The real screens' columns, with one or both panels open.
        func columns(total: CGFloat, scale: CGFloat, panel: Bool, inspector: Bool) -> [SplitColumn] {
            switch self {
            case .inbox: InboxScreen.columns(total: total, textScale: scale)
            case .reviews: .listAndDetail(key: "reviews", list: 400, 380, inspector: inspector, total, scale)
            case .pullRequests: .listAndDetail(key: "pullRequests", list: 380, 380, inspector: inspector, total, scale)
            case .rules: .listAndDetail(key: "rules", list: 360, 300, inspector: false, total, scale)
            case .settings: .listAndDetail(key: "settings", list: 250, 230, detail: 600, inspector: false, total, scale)
            case .board: SplitColumn.board(key: "b", detail: panel, inspector: panel && inspector, total: total, textScale: scale)
            case .task: SplitColumn.task(panel: panel, total: total, textScale: scale)
            }
        }

        /// The column each line sizes, as the screens use it.
        func controlsLeading(_ line: Int) -> Bool {
            switch self {
            case .reviews, .pullRequests, .rules, .settings: line == 1
            case .inbox, .board, .task: false
            }
        }
    }

    static let scales: [CGFloat] = [0.85, 0.9, 0.95, 1, 1.15, 1.3, 1.45, 1.6]
    static let badWidths: [Double] = [0, -1, -400, 1, 359.5, 1e9, .greatestFiniteMagnitude, .infinity, -.infinity, .nan]

    private func check(_ layout: SplitLayout, total: CGFloat, screen: Screen, _ context: @autoclosure () -> String) {
        let shown = layout.widths.indices.filter(layout.shows)
        let lines = SplitLayout.line * CGFloat(shown.count - 1)
        var problems: [String] = []
        if layout.widths.contains(where: { !$0.isFinite || $0 < 0 }) { problems.append("bad width") }
        if layout.widths.reduce(0, +) + lines != total { problems.append("adds up to \(layout.widths.reduce(0, +) + lines)") }
        if shown.isEmpty { problems.append("nothing shown") }
        for index in layout.widths.indices {
            if !layout.shows(index) {
                if layout.widths[index] != 0 { problems.append("folded \(index) has a width") }
            } else if shown.count > 1, layout.widths[index] < layout.columns[index].minimum {
                problems.append("column \(index) under its minimum")
            }
        }
        // Columns fold only when the minimums don't fit, and no more of them than needed.
        if layout.firstShown > 0, SplitLayout.room(layout.columns[(layout.firstShown - 1)...]) <= total { problems.append("folded without need") }
        for line in 1..<max(2, layout.columns.count) where layout.showsLine(before: line) {
            let leading = screen.controlsLeading(line)
            let range = layout.range(line: line, controlsLeading: leading)
            if !range.contains(layout.widths[leading ? line - 1 : line]) { problems.append("line \(line) outside \(range)") }
        }
        #expect(problems.isEmpty, "\(problems) in \(layout.widths) of \(total): \(context())")
    }

    @Test func everyCombinationKeepsItsColumns() {
        var random = SeededRandom(seed: 149)
        for round in 0..<12_000 {
            let screen = Screen.allCases[round % Screen.allCases.count]
            let total = CGFloat(random.in(600...4_000)) + (random.chance(0.2) ? 0.5 : 0)
            let scale = Self.scales[random.in(0...Self.scales.count - 1)]
            let columns = screen.columns(total: total, scale: scale, panel: random.chance(0.8), inspector: random.chance(0.6))
            var saved: [String: Double] = [:]
            for key in columns.compactMap(\.key) where random.chance(0.7) {
                saved[key] = random.chance(0.25) ? Self.badWidths[random.in(0...Self.badWidths.count - 1)] : Double(random.in(1...3_000)) + 0.3
            }
            let layout = SplitLayout(total: total, columns: columns, saved: saved)
            check(layout, total: total, screen: screen, "round \(round) \(screen) scale \(scale) saved \(saved)")
        }
        for total in [0, -100, 1, 11, 12, 13, CGFloat.nan, .infinity] {
            for screen in Screen.allCases {
                let layout = SplitLayout(total: total, columns: screen.columns(total: 1_000, scale: 1, panel: true, inspector: true))
                #expect(layout.widths.allSatisfy { $0.isFinite && $0 >= 0 })
            }
        }
    }

    /// Someone at work: dragging lines past their limits, resizing the window (also in the middle of a drag), opening
    /// and closing panels, changing the text size.
    @Test func longSessionsNeverBreakTheLayout() {
        var random = SeededRandom(seed: 74)
        var drags = 0, folds = 0
        for session in 0..<400 {
            let screen = Screen.allCases[session % Screen.allCases.count]
            var total = CGFloat(random.in(988...2_600)), scale: CGFloat = 1, panel = true, inspector = random.chance(0.5)
            var saved: [String: Double] = [:]
            func layout(_ drag: SplitDrag? = nil) -> SplitLayout {
                SplitLayout(total: total, columns: screen.columns(total: total, scale: scale, panel: panel, inspector: inspector), saved: saved, drag: drag)
            }
            for step in 0..<40 {
                func context() -> String { "session \(session) step \(step) \(screen) total \(total) scale \(scale) saved \(saved)" }
                switch random.in(0...9) {
                case 0: scale = Self.scales[random.in(0...Self.scales.count - 1)]
                case 1: panel.toggle()
                case 2: inspector.toggle()
                case 3, 4:
                    // Down and back up: the same layout, and nothing saved changes.
                    let before = layout(), size = total
                    for smaller in stride(from: total, through: max(600, total - 700), by: -37) {
                        total = smaller
                        let small = layout()
                        if small.firstShown > 0 { folds += 1 }
                        check(small, total: total, screen: screen, context())
                    }
                    total = size
                    #expect(layout() == before, "\(context())")
                    if step.isMultiple(of: 2) { total = CGFloat(random.in(600...4_000)) }
                default:
                    let before = layout()
                    let lines = before.columns.indices.filter { before.showsLine(before: $0) }
                    guard !lines.isEmpty else { continue }
                    let line = lines[random.in(0...lines.count - 1)], leading = screen.controlsLeading(line)
                    let start = before.widths[leading ? line - 1 : line]
                    var asked = start
                    var during = before
                    for _ in 0..<random.in(1...6) {
                        asked = start + CGFloat(random.in(-1_500...1_500)) + (random.chance(0.3) ? 0.25 : 0)
                        let drag = SplitDrag(line: line, width: asked, controlsLeading: leading)
                        during = layout(drag)
                        check(during, total: total, screen: screen, context())
                        // The line is under the pointer, or at the limit. No dead zone.
                        let range = before.range(line: line, controlsLeading: leading)
                        #expect(during.widths[leading ? line - 1 : line] == min(max(asked.rounded(), range.lowerBound), range.upperBound), "\(context())")
                        for index in before.widths.indices where index != line && index != line - 1 {
                            #expect(during.widths[index] == before.widths[index], "column \(index) moved with line \(line): \(context())")
                        }
                    }
                    let resized = total
                    if random.chance(0.2) {
                        // The window changes size while the line is held.
                        total = CGFloat(random.in(600...4_000))
                        check(layout(SplitDrag(line: line, width: asked, controlsLeading: leading)), total: total, screen: screen, context())
                        total = resized
                    }
                    saved = during.saving(line: line, controlsLeading: leading, total: total, over: saved)
                    // Letting go changes nothing on screen.
                    #expect(zip(layout().widths, during.widths).allSatisfy { abs($0 - $1) < 0.5 }, "\(layout().widths) after \(during.widths): \(context())")
                    drags += 1
                    if random.chance(0.15) {
                        saved = SplitLayout.resetting(line: line, controlsLeading: leading, total: total, columns: before.columns, saved: saved)
                        let sized = before.columns[leading ? line - 1 : line].key
                        #expect(sized.map { saved[$0] == nil } ?? true, "\(context())")
                    }
                }
                check(layout(), total: total, screen: screen, context())
            }
        }
        #expect(drags > 5_000 && folds > 1_000, "\(drags) drags, \(folds) folded sizes")
    }

    /// In a real window (at least 1080 pt) only the third column ever makes the first one fold, and only when the
    /// three don't fit.
    @Test func onlyAThirdColumnFoldsTheFirst() {
        for scale in [1, 1.15, 1.3] as [CGFloat] {
            for total in stride(from: CGFloat(988), through: 3_000, by: 1) {
                for screen in Screen.allCases {
                    let two = SplitLayout(total: total, columns: screen.columns(total: total, scale: scale, panel: true, inspector: false))
                    #expect(two.firstShown == 0, "\(screen) \(total) \(scale)")
                    let three = SplitLayout(total: total, columns: screen.columns(total: total, scale: scale, panel: true, inspector: true))
                    #expect(three.firstShown <= 1, "\(screen) \(total) \(scale)")
                }
            }
        }
        // The default window (1360 pt, full sidebar) shows the board, the pull request and the Review with AI panel.
        let screen = MainWindowMetricsForTests.defaultContent
        #expect(SplitLayout(total: screen, columns: Screen.board.columns(total: screen, scale: 1, panel: true, inspector: true)).widths == [360, 360, 368])
    }

    @Test func theLeastImportantColumnGivesWayFirst() {
        func widths(_ total: CGFloat, _ saved: [String: Double]) -> [CGFloat] {
            SplitLayout(total: total, columns: Screen.reviews.columns(total: total, scale: 1, panel: true, inspector: true), saved: saved).widths
        }
        let saved: [String: Double] = ["reviews": 700, "reviews.reviewPanel": 450]
        #expect(widths(1_800, saved) == [700, 626, 450])
        #expect(widths(1_500, saved) == [546, 480, 450], "the list first")
        #expect(widths(1_300, saved) == [380, 446, 450], "then the detail")
        #expect(widths(1_180, saved) == [380, 360, 416], "then the panel")
        #expect(widths(1_123, saved) == [0, 661, 450], "then the list folds away")
        #expect(widths(1_800, saved) == [700, 626, 450], "and everything comes back")
    }

    @Test func aDragSavesOnlyWhatItMoved() {
        // The panel is dragged while the window is too small for the saved list: the list's width is still there later.
        let columns = Screen.reviews.columns(total: 1_300, scale: 1, panel: true, inspector: true)
        let saved: [String: Double] = ["reviews": 700]
        let dragged = SplitLayout(total: 1_300, columns: columns, saved: saved, drag: SplitDrag(line: 2, width: 400, controlsLeading: false))
        let after = dragged.saving(line: 2, controlsLeading: false, total: 1_300, over: saved)
        #expect(after["reviews"] == 700 && after["reviews.reviewPanel"] == 400)
        // A detail made narrow on purpose stays so; made wide again, it is just the flexible column.
        let two = Screen.reviews.columns(total: 1_300, scale: 1, panel: true, inspector: false)
        func drag(_ width: CGFloat, over saved: [String: Double]) -> [String: Double] {
            SplitLayout(total: 1_300, columns: two, saved: saved, drag: SplitDrag(line: 1, width: width, controlsLeading: true))
                .saving(line: 1, controlsLeading: true, total: 1_300, over: saved)
        }
        let narrow = drag(900, over: [:])
        #expect(narrow == ["reviews": 900, "reviews.detail": 388])
        #expect(drag(500, over: narrow) == ["reviews": 500])
    }

    @Test func aDoubleClickGivesTheWidthBackToTheNeighbour() {
        let columns = Screen.board.columns(total: 1_700, scale: 1, panel: true, inspector: true)
        let before = SplitLayout(total: 1_700, columns: columns)
        let dragged = SplitLayout(total: 1_700, columns: columns, drag: SplitDrag(line: 2, width: 650, controlsLeading: false))
        let saved = dragged.saving(line: 2, controlsLeading: false, total: 1_700, over: [:])
        #expect(saved == ["b": 390, "b.reviewPanel": 650])
        let reset = SplitLayout.resetting(line: 2, controlsLeading: false, total: 1_700, columns: columns, saved: saved)
        #expect(reset.isEmpty && SplitLayout(total: 1_700, columns: columns, saved: reset) == before)
        // In a window too small for the standard width, that width is still what comes back in a larger one.
        let small = SplitLayout.resetting(line: 1, controlsLeading: false, total: 1_000, columns: Screen.inbox.columns(total: 1_000, scale: 1, panel: true, inspector: false),
                                          saved: ["inbox": 400])
        #expect(small.isEmpty)
    }
}

private enum MainWindowMetricsForTests {
    /// What the default window leaves beside the full sidebar.
    static let defaultContent: CGFloat = 1_360 - 232 - 2 * 8
}

private extension [SplitColumn] {
    static func listAndDetail(key: String, list: CGFloat, _ minList: CGFloat, detail: CGFloat = SplitMetrics.detail,
                              inspector: Bool, _ total: CGFloat, _ scale: CGFloat) -> [SplitColumn] {
        SplitColumn.listAndDetail(key: key, listWidth: list, minListWidth: minList, minDetailWidth: detail, inspector: inspector, total: total, textScale: scale)
    }
}

/// SplitMix64: the same numbers on every run.
private struct SeededRandom {
    private var state: UInt64
    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    mutating func `in`(_ range: ClosedRange<Int>) -> Int { range.lowerBound + Int(next() % UInt64(range.count)) }
    mutating func chance(_ probability: Double) -> Bool { Double(next() % 10_000) / 10_000 < probability }
}
