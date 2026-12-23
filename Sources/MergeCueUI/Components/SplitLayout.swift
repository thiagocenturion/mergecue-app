import SwiftUI

// One set of rules for every split view (D149): the Inbox, the lists beside a detail, the boards and a task. Pure
// arithmetic, so a test can try thousands of windows, saved widths and drags.

/// A column of a split view, leading to trailing in its screen's list.
nonisolated struct SplitColumn: Equatable {
    /// Where the width the owner dragged is saved; nil for a column that only takes what the others leave.
    var key: String?
    /// The narrowest its content fits in, already grown for the text size (`SplitMetrics.minimum`).
    var minimum: CGFloat
    /// Its width until the owner drags it. For the flexible column: the width it holds on to while a less important
    /// column can still give way.
    var standard: CGFloat
    /// Takes the room the others leave. One column per screen.
    var isFlexible = false
}

/// A split line being dragged. `width` is where the pointer asks the controlled column to be; the layout decides how
/// much of it fits, so a window resized during the drag never leaves an old width behind.
nonisolated struct SplitDrag: Equatable {
    /// The line sits before this column.
    var line: Int
    var width: CGFloat
    /// The column left of the line is the one being sized (else the one right of it).
    var controlsLeading: Bool
}

/// The widths of a split view's columns: with the lines between them they add up to the screen, and each is at least
/// its minimum. When room is short the leading column gives way first (the list or the board), then the next, down to
/// their minimums. When not even the minimums fit, leading columns fold away. The saved widths are never changed by it.
nonisolated struct SplitLayout: Equatable {
    static let line: CGFloat = 12

    let columns: [SplitColumn]
    /// The column that is first on screen; those before it are folded away.
    let firstShown: Int
    /// 0 for a folded column.
    private(set) var widths: [CGFloat]

    init(total: CGFloat, columns: [SplitColumn], saved: [String: Double] = [:], drag: SplitDrag? = nil) {
        self.columns = columns
        let total = total.isFinite ? max(0, total) : 0
        let count = columns.count
        var first = 0
        while first < count - 1, Self.room(columns[first...]) > total { first += 1 }
        firstShown = first
        widths = columns.map { _ in 0 }
        guard count > 0 else { return }
        guard first < count - 1 else { widths[first] = total; return }

        for index in first..<count { widths[index] = Self.wanted(columns[index], saved: saved) }
        var spare = total - Self.line * CGFloat(count - 1 - first) - widths.reduce(0, +)
        if spare >= 0 {
            widths[max(first, columns.firstIndex(where: \.isFlexible) ?? first)] += spare
        } else {
            for index in first..<count where spare < 0 {
                let given = min(-spare, widths[index] - columns[index].minimum)
                widths[index] -= given
                spare += given
            }
        }
        if let drag { move(drag) }
    }

    func shows(_ column: Int) -> Bool { column >= firstShown }
    /// Whether the line before `column` is on screen.
    func showsLine(before column: Int) -> Bool { column > firstShown && column < columns.count }

    /// How wide the line before `line` can make the column it controls: until either neighbour is at its minimum.
    /// The columns further away never move.
    func range(line: Int, controlsLeading: Bool) -> ClosedRange<CGFloat> {
        guard showsLine(before: line) else { return 0...0 }
        let both = widths[line - 1] + widths[line]
        let (sized, other) = controlsLeading ? (line - 1, line) : (line, line - 1)
        return columns[sized].minimum...max(columns[sized].minimum, both - columns[other].minimum)
    }

    /// What to save after the line before `line` was dragged to this layout. Only what the next layout needs to come
    /// out the same: the column being sized, then its neighbour, and the others only if they would move.
    func saving(line: Int, controlsLeading: Bool, total: CGFloat, over saved: [String: Double]) -> [String: Double] {
        guard showsLine(before: line) else { return saved }
        let (sized, other) = controlsLeading ? (line - 1, line) : (line, line - 1)
        var result = saved
        func store(_ index: Int) {
            guard let key = columns[index].key else { return }
            result[key] = widths[index] == columns[index].standard.rounded() ? nil : Double(widths[index])
        }
        func isEnough() -> Bool {
            zip(SplitLayout(total: total, columns: columns, saved: result).widths, widths).allSatisfy { abs($0 - $1) < 0.5 }
        }
        store(sized)
        if columns[other].isFlexible, let key = columns[other].key {
            // How narrow it was made counts; from its standard width up it just takes the rest again.
            result[key] = widths[other] < columns[other].standard ? Double(widths[other]) : nil
        }
        if !isEnough() { store(other) }
        if !isEnough() { for index in firstShown..<columns.count { store(index) } }
        return result
    }

    /// What to save after a double-click on the line before `line`: the column it sizes is back at its standard width, and
    /// its neighbour takes or gives the difference, as in a drag.
    static func resetting(line: Int, controlsLeading: Bool, total: CGFloat, columns: [SplitColumn], saved: [String: Double]) -> [String: Double] {
        let sized = columns[controlsLeading ? line - 1 : line]
        let layout = SplitLayout(total: total, columns: columns, saved: saved,
                                 drag: SplitDrag(line: line, width: sized.standard, controlsLeading: controlsLeading))
        var result = layout.saving(line: line, controlsLeading: controlsLeading, total: total, over: saved)
        if let key = sized.key { result[key] = nil }
        return result
    }

    /// The narrowest screen `columns` fit in side by side.
    static func room(_ columns: ArraySlice<SplitColumn>) -> CGFloat {
        columns.reduce(line * CGFloat(max(0, columns.count - 1))) { $0 + $1.minimum }
    }

    private static func wanted(_ column: SplitColumn, saved: [String: Double]) -> CGFloat {
        let kept = column.key.flatMap { saved[$0] }.flatMap { $0.isFinite && $0 > 0 ? CGFloat($0) : nil }
        // No screen is wider than this; it keeps the sums exact.
        return max(column.minimum, min(kept ?? column.standard, 100_000).rounded())
    }

    private mutating func move(_ drag: SplitDrag) {
        guard showsLine(before: drag.line), drag.width.isFinite else { return }
        let range = range(line: drag.line, controlsLeading: drag.controlsLeading)
        let both = widths[drag.line - 1] + widths[drag.line]
        let width = min(max(drag.width.rounded(), range.lowerBound), range.upperBound)
        widths[drag.line - 1] = drag.controlsLeading ? width : both - width
        widths[drag.line] = both - widths[drag.line - 1]
    }
}

/// The narrowest a split view's column gets (D146). `base` is measured at the default text size; larger text needs about
/// half of its growth in width (the rest wraps).
nonisolated enum SplitMetrics {
    static func minimum(_ base: CGFloat, textScale: CGFloat) -> CGFloat {
        (base * (1 + max(0, textScale - 1) / 2)).rounded(.up)
    }

    /// The pull request detail, on every screen (D73): its header, tabs and action bar wrap or stack.
    static let detail: CGFloat = 360
    /// What the detail holds on to while the list beside it can still get narrower.
    static let comfortableDetail: CGFloat = 480
    /// The "Review with AI" panel. With the board and the detail at theirs, all three fit in the default window.
    static let reviewPanel: CGFloat = 360
    /// One column of cards and its margins.
    static let board: CGFloat = 360

    /// The "Review with AI" panel's column (D72): about a third of the screen until it is dragged.
    static func reviewPanelColumn(key: String, total: CGFloat, textScale: CGFloat) -> SplitColumn {
        SplitColumn(key: key, minimum: minimum(reviewPanel, textScale: textScale), standard: min(max(total * 0.32, 380), 500))
    }
}
