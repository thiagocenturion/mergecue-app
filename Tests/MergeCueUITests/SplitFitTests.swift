import AppKit
@testable import MergeCueUI
import SwiftUI
import Testing

/// A split view's column that needs more room than its minimum used to spill over the other column (D146). Every
/// column's real content is laid out at that minimum here, in each text size.
@Suite("Split view columns fit their minimum width")
@MainActor
struct SplitFitTests {
    private typealias Screen = TwoColumnScreen<EmptyView, EmptyView, EmptyView>

    /// How much wider than `width` the content draws (up to 1 pt is rounding).
    private func overflow(_ view: some View, _ model: AppModel, width: CGFloat) -> CGFloat {
        let content = view.environment(\.avatarImages, model.avatarImages)
            .dynamicTypeSize(model.textSize.dynamicTypeSize)
            .defaultGlassButtons()
        return NSHostingController(rootView: content).sizeThatFits(in: CGSize(width: width, height: 700)).width - width
    }

    private func model(_ variant: PreviewVariant, _ size: TextSizePreference) async -> AppModel {
        let model = AppModel(backend: MergeCuePreview.makeBackend(variant: variant, now: testNow), environment: .fixed(now: testNow))
        await model.start()
        model.textSize = size
        return model
    }

    @Test(arguments: [PreviewVariant.standard, .marketing], TextSizePreference.allCases)
    func theInboxFits(variant: PreviewVariant, size: TextSizePreference) async {
        let model = await model(variant, size)
        let scale = Theme.textScale(for: size.dynamicTypeSize)
        // The smallest window with the full sidebar and with the icon sidebar.
        for screen in [MainWindowMetrics.compactSidebarThreshold(textScale: scale) - Theme.sidebarWidth - 2 * Sidebar.floatingInset,
                       MainWindowMetrics.minimumSize.width - Theme.compactSidebarWidth - 2 * Sidebar.floatingInset] {
            let detail = InboxScreen.detailRange(width: screen, textScale: scale).lowerBound
            #expect(detail + SplitDivider.thickness + InboxScreen.minListWidth <= screen)
        }
        let detail = InboxScreen.detailRange(width: 0, textScale: scale).lowerBound
        #expect(!model.state.attention.isEmpty)
        for tabs in [nil, false, true] as [Bool?] {
            model.detailTabsEnabled = tabs
            for item in model.state.attention {
                model.selectedAttentionID = item.id
                #expect(overflow(InboxDetail(model: model), model, width: detail) <= 1, "\(item.reason) \(item.number), tabs \(String(describing: tabs))")
            }
        }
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
                #expect(overflow(ChangeRequestDetail(model: model), model, width: minimum(Screen.minDetailWidth)) <= 1, "\(tab) \(snapshot.key.number)")
            }
        }
        for key in [BoardKey.reviews, .pullRequests] {
            #expect(overflow(PullRequestBoard(model: model, key: key, presentation: .list), model, width: minimum(380)) <= 1, "\(key)")
        }
        #expect(overflow(RuleList(model: model), model, width: minimum(300)) <= 1)
        #expect(overflow(RuleDetail(model: model), model, width: minimum(Screen.minDetailWidth)) <= 1)
        #expect(overflow(SettingsList(model: model), model, width: minimum(230)) <= 1)
        for tab in SettingsTab.allCases {
            model.settingsTab = tab
            #expect(overflow(SettingsDetail(model: model), model, width: minimum(600)) <= 1, "\(tab)")
        }
    }

    @Test func aSavedWidthMovesToWhereBothSidesFit() {
        // Dragged to 900 pt in a big window, then the window shrinks: the line moves left, the list keeps its 500 pt.
        let small = InboxScreen.detailRange(width: 988)
        #expect(small == 360...476)
        #expect(min(max(900, small.lowerBound), small.upperBound) + SplitDivider.thickness + InboxScreen.minListWidth == 988)
        // Larger text needs more on both sides; Settings' pages need more than a pull request does.
        #expect(InboxScreen.detailRange(width: 988, textScale: 1.3).lowerBound == 414)
        #expect(Screen.listRange(width: 988, minListWidth: 230, minDetailWidth: 600, inspector: false) == 230...376)
        #expect(Screen.listRange(width: 988, minListWidth: 380, inspector: false, textScale: 1.3).lowerBound == 437)
    }
}
