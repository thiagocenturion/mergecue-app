import AppKit
import MergeCueCore
@testable import MergeCueUI
import SwiftUI
import Testing

/// A split view's column that needs more room than its minimum used to spill over the other column (D146). Every
/// column's real content is laid out at that minimum here, in each text size.
@Suite("Split view columns fit their minimum width")
@MainActor
struct SplitFitTests {
    /// How much wider than `width` the content draws (up to 1 pt is rounding).
    private func overflow(_ view: some View, _ model: AppModel, width: CGFloat) -> CGFloat {
        let content = view.environment(\.avatarImages, model.avatarImages)
            .dynamicTypeSize(model.textSize.dynamicTypeSize)
            .defaultGlassButtons()
        return NSHostingController(rootView: content).sizeThatFits(in: CGSize(width: width, height: 700)).width - width
    }

    private func model(_ variant: PreviewVariant, _ size: TextSizePreference, prepare: (inout AppState) -> Void = { _ in }) async -> AppModel {
        var state = MergeCuePreview.makeState(variant: variant, now: testNow)
        prepare(&state)
        let model = AppModel(backend: MergeCuePreview.makeBackend(variant: variant, now: testNow), initialState: state, environment: .fixed(now: testNow))
        model.textSize = size
        return model
    }

    /// Another screen led here, so the chevron shows before the title (D135).
    private func arriveFromAnotherScreen(_ model: AppModel) {
        model.screen = .inbox
        model.showSettings(.accounts)
        #expect(model.canGoBack)
    }

    @Test(arguments: [PreviewVariant.standard, .marketing], TextSizePreference.allCases)
    func theInboxFits(variant: PreviewVariant, size: TextSizePreference) async {
        let model = await model(variant, size)
        let scale = Theme.textScale(for: size.dynamicTypeSize)
        // The smallest window with the full sidebar and with the icon sidebar.
        for screen in [MainWindowMetrics.compactSidebarThreshold(textScale: scale) - Theme.sidebarWidth - 2 * Sidebar.floatingInset,
                       MainWindowMetrics.minimumSize.width - Theme.compactSidebarWidth - 2 * Sidebar.floatingInset] {
            #expect(SplitLayout(total: screen, columns: InboxScreen.columns(total: screen, textScale: scale)).shows(0))
        }
        let detail = SplitMetrics.minimum(SplitMetrics.detail, textScale: scale)
        #expect(!model.state.attention.isEmpty)
        for tabs in [nil, false, true] as [Bool?] {
            model.detailTabsEnabled = tabs
            for item in model.state.attention {
                model.selectedAttentionID = item.id
                #expect(overflow(InboxDetail(model: model), model, width: detail) <= 1, "\(item.reason) \(item.number), tabs \(String(describing: tabs))")
            }
        }
        arriveFromAnotherScreen(model)
        for scope in InboxScope.allCases {
            model.inboxFilter.scope = scope
            #expect(overflow(InboxColumn(model: model), model, width: InboxScreen.minListWidth) <= 1, "\(scope)")
        }
    }

    @Test(arguments: [PreviewVariant.standard, .marketing], TextSizePreference.allCases)
    func theOtherSplitScreensFit(variant: PreviewVariant, size: TextSizePreference) async {
        let model = await model(variant, size)
        func minimum(_ base: CGFloat) -> CGFloat { SplitMetrics.minimum(base, textScale: Theme.textScale(for: size.dynamicTypeSize)) }
        model.screen = .changeRequests
        for tab in ChangeRequestTab.allCases {
            model.changeRequestTab = tab
            for snapshot in model.state.changeRequests {
                model.selectedChangeRequestID = snapshot.id
                #expect(overflow(ChangeRequestDetail(model: model), model, width: minimum(SplitMetrics.detail)) <= 1, "\(tab) \(snapshot.key.number)")
            }
        }
        arriveFromAnotherScreen(model)
        for key in [BoardKey.reviews, .pullRequests] {
            #expect(overflow(PullRequestBoard(model: model, key: key, presentation: .list), model, width: minimum(380)) <= 1, "\(key)")
            // The board beside two panels: its header, block headers and one column of cards (D149).
            #expect(overflow(PullRequestBoard(model: model, key: key), model, width: minimum(SplitMetrics.board)) <= 1, "\(key) board")
        }
        #expect(overflow(RuleList(model: model), model, width: minimum(300)) <= 1)
        #expect(overflow(RuleDetail(model: model), model, width: minimum(SplitMetrics.detail)) <= 1)
        #expect(overflow(SettingsList(model: model), model, width: minimum(230)) <= 1)
        for tab in SettingsTab.allCases {
            model.settingsTab = tab
            #expect(overflow(SettingsDetail(model: model), model, width: minimum(600)) <= 1, "\(tab)")
        }
    }

    /// The "Review with AI" panel in every state it has: start, handoff, findings, a clean review, one thread (D149).
    @Test(arguments: [PreviewVariant.standard, .marketing], TextSizePreference.allCases)
    func theReviewPanelFits(variant: PreviewVariant, size: TextSizePreference) async throws {
        let width = SplitMetrics.minimum(SplitMetrics.reviewPanel, textScale: Theme.textScale(for: size.dynamicTypeSize))
        for (ready, clean) in [(false, false), (true, false), (true, true)] {
            let model = await model(variant, size) { MergeCuePreview.addReviewTask(&$0, now: testNow, ready: ready, clean: clean) }
            // Only the standard preview has a pull request to review with findings.
            guard variant == .standard else { continue }
            let record = try #require(model.state.tasks.first { $0.task.type == .review })
            let reviewed = try #require(model.snapshot(record.task.origin.changeRequest))
            model.reviewHandoff = ReviewHandoffRequest(changeRequestID: reviewed.id, focus: .full)
            #expect(model.reviewTask(for: reviewed.key) != nil)
            #expect(overflow(ReviewAIPanel(model: model), model, width: width) <= 1, "ready \(ready), clean \(clean)")
            let task = SplitMetrics.minimum(480, textScale: Theme.textScale(for: size.dynamicTypeSize))
            if ready { #expect(overflow(ReviewFindingsScreen(model: model, record: record), model, width: task) <= 1, "task, clean \(clean)") }
        }
        let model = await model(variant, size)
        for snapshot in model.state.changeRequests where snapshot.summary.state == .open {
            model.reviewHandoff = ReviewHandoffRequest(changeRequestID: snapshot.id, focus: .full)
            #expect(overflow(ReviewAIPanel(model: model), model, width: width) <= 1, "start \(snapshot.key.number)")
            if let thread = snapshot.threads.first {
                model.reviewHandoff?.thread = ThreadAIRequest(thread: thread.key, goal: .address)
                #expect(overflow(ReviewAIPanel(model: model), model, width: width) <= 1, "thread \(snapshot.key.number)")
            }
        }
    }

    /// A task beside its panel, both at their narrowest: every state's screen, a result's three tabs, the panel (D149).
    @Test(arguments: [PreviewVariant.standard, .marketing], TextSizePreference.allCases)
    func tasksFit(variant: PreviewVariant, size: TextSizePreference) async {
        let scale = Theme.textScale(for: size.dynamicTypeSize)
        let model = await model(variant, size)
        let columns = SplitColumn.task(panel: true, total: 988, textScale: scale)
        let width = columns[0].minimum
        #expect(!model.state.tasks.isEmpty)
        for record in model.state.tasks {
            for collapsed in [false, true] {
                model.handoffCollapsed = collapsed
                // At its narrowest, and on both sides of the widths where the comment moves beside the panel.
                for width in [width, 700, 753, 755, 893, 895, 1_071] where width >= columns[0].minimum {
                    let screen = TaskHandoffScreen(model: model, record: record).environment(\.taskContentWidth, width)
                    #expect(overflow(screen, model, width: width) <= 1, "\(record.state), collapsed \(collapsed), \(width)")
                }
            }
            if record.state == .readyForReview {
                for tab in ReviewTab.allCases {
                    model.reviewTab = tab
                    let screen = TaskReviewScreen(model: model, record: record).environment(\.taskContentWidth, width)
                    #expect(overflow(screen, model, width: width) <= 1, "result, \(tab)")
                }
            }
            let panel = ChangeRequestPanel(model: model, changeRequest: record.task.origin.changeRequest, focus: nil, onClose: {}).padding(.trailing, 14)
            #expect(overflow(panel, model, width: columns[1].minimum) <= 1, "panel \(record.state)")
        }
    }

    @Test func aSavedWidthMovesToWhereBothSidesFit() {
        // Dragged to 900 pt in a big window, then the window shrinks: the line moves left, the list keeps its 500 pt.
        func inbox(_ scale: CGFloat) -> SplitLayout {
            SplitLayout(total: 988, columns: InboxScreen.columns(total: 988, textScale: scale), saved: ["inbox": 900])
        }
        #expect(inbox(1).widths == [500, 476])
        #expect(inbox(1).range(line: 1, controlsLeading: false) == 360...476)
        // Larger text needs more on both sides; Settings' pages need more than a pull request does.
        #expect(inbox(1.3).range(line: 1, controlsLeading: false).lowerBound == 414)
        func list(_ minList: CGFloat, _ minDetail: CGFloat, _ scale: CGFloat) -> ClosedRange<CGFloat> {
            SplitLayout(total: 988, columns: SplitColumn.listAndDetail(key: "k", listWidth: minList, minListWidth: minList, minDetailWidth: minDetail,
                                                                       inspector: false, total: 988, textScale: scale)).range(line: 1, controlsLeading: true)
        }
        #expect(list(230, 600, 1) == 230...376)
        #expect(list(380, 360, 1.3).lowerBound == 437)
    }
}
