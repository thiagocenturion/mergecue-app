import SwiftUI

// How a task's screen fits beside its split view (D135, D149).

/// A task's title with its status beside it, or under it where a split view leaves too little room for both (D149).
struct TaskTitleRow<Status: View>: View {
    var title: String
    var spacing: CGFloat = 16
    @ViewBuilder var status: Status

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: spacing) {
                text.lineLimit(1)
                status
            }
            VStack(alignment: .leading, spacing: 8) {
                text.lineLimit(2).minimumScaleFactor(0.8)
                status
            }
        }
    }

    private var text: some View {
        Text(title)
            .scaledFont(Theme.screenTitle)
            .foregroundStyle(Theme.textPrimary)
            .accessibilityAddTraits(.isHeader)
    }
}

/// The comment and the task's panel side by side; one below the other when a split view leaves too little room for
/// both (D149), the panel first because it holds the next step. One layout, so nothing typed in the panel is lost when
/// the window is resized past that point.
struct TaskHandoffColumns: Layout {
    static let spacing: CGFloat = 18
    /// The narrowest the comment column gets.
    static let minComment: CGFloat = 300
    var panelWidth: CGFloat

    static func isStacked(width: CGFloat, panelWidth: CGFloat) -> Bool {
        width < minComment + spacing + panelWidth
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions(by: CGSize(width: Self.minComment + Self.spacing + panelWidth, height: 0)).width
        let frames = frames(width: width, subviews: subviews)
        return CGSize(width: max(width, frames.map(\.maxX).max() ?? 0), height: frames.map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, frame) in zip(subviews, frames(width: bounds.width, subviews: subviews)) {
            subview.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(width: frame.width, height: nil))
        }
    }

    /// The comment column's frame, then the panel's.
    private func frames(width: CGFloat, subviews: Subviews) -> [CGRect] {
        guard subviews.count == 2 else { return [] }
        let isStacked = Self.isStacked(width: width, panelWidth: panelWidth)
        let panel = isStacked ? width : panelWidth
        let comment = isStacked ? width : width - Self.spacing - panelWidth
        let panelSize = subviews[1].sizeThatFits(ProposedViewSize(width: panel, height: nil))
        let commentSize = subviews[0].sizeThatFits(ProposedViewSize(width: comment, height: nil))
        return [CGRect(origin: CGPoint(x: 0, y: isStacked ? panelSize.height + Self.spacing : 0), size: commentSize),
                CGRect(origin: CGPoint(x: isStacked ? 0 : width - panelWidth, y: 0), size: panelSize)]
    }
}
