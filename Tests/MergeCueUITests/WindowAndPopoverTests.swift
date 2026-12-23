import Foundation
import MergeCueCore
@testable import MergeCueUI
import SwiftUI
import Testing

@Suite("Detail tabs, sidebar and popover tabs (D48)")
@MainActor
struct WindowAndPopoverTests {
    @Test func tabsOpenOnSelectionAndCloseToTheirNeighbour() async throws {
        let model = await makeModel()
        let ids = model.state.attention.filter { $0.disposition == .open }.prefix(3).map(\.id)
        try #require(ids.count == 3)
        #expect(model.detailTabsEnabled == nil)
        model.selectedAttentionID = ids[0]
        #expect(model.inboxTabs.isEmpty, "No tabs until the owner turns them on")
        model.detailTabsEnabled = true
        #expect(model.inboxTabs == [ids[0]])
        model.selectedAttentionID = ids[1]
        model.selectedAttentionID = ids[2]
        model.selectedAttentionID = ids[1]
        #expect(model.inboxTabs == ids)
        model.closeInboxDetail(ids[1])
        #expect(model.inboxTabs == [ids[0], ids[2]])
        #expect(model.selectedAttentionID == ids[2])
        model.closeInboxDetail(ids[2])
        model.closeInboxDetail(ids[0])
        #expect(model.selectedAttentionID == nil)
        model.selectedAttentionID = ids[0]
        model.detailTabsEnabled = false
        #expect(model.inboxTabs.isEmpty)
        model.closeInboxDetail(ids[0])
        #expect(model.selectedAttentionID == nil)
    }

    @Test func commandWClosesTheOpenTabThenNothing() async throws {
        let model = await makeModel()
        model.detailTabsEnabled = true
        model.screen = .changeRequests
        let ids = model.state.changeRequests.prefix(3).map(\.key.id)
        try #require(ids.count == 3)
        for id in ids { model.selectedChangeRequestID = id }
        #expect(model.currentDetailTabs == ids)
        #expect(model.closeCurrentDetail())
        #expect(model.prTabs == Array(ids.prefix(2)))
        #expect(model.selectedChangeRequestID == ids[1])
        #expect(model.closeCurrentDetail())
        #expect(model.closeCurrentDetail())
        #expect(model.selectedChangeRequestID == nil)
        // Nothing left open: the window closes instead.
        #expect(!model.closeCurrentDetail())

        // The Inbox closes its own tabs, not the pull request ones.
        model.selectedChangeRequestID = ids[0]
        model.screen = .inbox
        let item = try #require(model.state.attention.first { $0.disposition == .open })
        model.selectedAttentionID = item.id
        #expect(model.closeCurrentDetail())
        #expect(model.inboxTabs.isEmpty)
        #expect(model.prTabs == [ids[0]])

        // Without tabs, ⌘W closes the open detail.
        model.detailTabsEnabled = false
        model.selectedAttentionID = item.id
        #expect(model.closeCurrentDetail())
        #expect(model.selectedAttentionID == nil)
    }

    @Test func closeAllTabsEmptiesOnlyTheCurrentScreen() async throws {
        let model = await makeModel()
        model.detailTabsEnabled = true
        model.screen = .reviews
        let ids = model.state.changeRequests.prefix(3).map(\.key.id)
        for id in ids { model.selectedChangeRequestID = id }
        let item = try #require(model.state.attention.first { $0.disposition == .open })
        model.selectedAttentionID = item.id
        model.startReview(try #require(model.snapshot(id: ids[2])).key)
        #expect(model.reviewHandoff != nil)
        model.screen = .reviews
        model.closeAllDetailTabs()
        #expect(model.prTabs.isEmpty)
        #expect(model.selectedChangeRequestID == nil)
        #expect(model.reviewHandoff == nil, "The Review with AI panel closes with the last pull request")
        #expect(model.inboxTabs == [item.id])
        #expect(model.detailTabsEnabled == true, "Closing every tab keeps tabs on")
    }

    @Test func splitLineMovesUntilTheDetailIsAtItsMinimum() {
        func listRange(_ total: CGFloat) -> ClosedRange<CGFloat> {
            SplitLayout(total: total, columns: SplitColumn.listAndDetail(key: "pullRequests", listWidth: 380, minListWidth: 380, inspector: false,
                                                                         total: total, textScale: 1)).range(line: 1, controlsLeading: true)
        }
        // Default window minus the sidebar: the list can grow until the detail is 360 pt (it stopped at 440 before), the
        // 12 pt line counted (D146).
        #expect(listRange(1_128) == 380...756)
        // A wide window: no fixed 720 pt cap on the list any more.
        #expect(listRange(2_000).upperBound == 1_628)
        // The Inbox detail narrows to 360 pt too; its list keeps 500.
        #expect(SplitLayout(total: 1_128, columns: InboxScreen.columns(total: 1_128, textScale: 1)).range(line: 1, controlsLeading: false) == 360...616)
    }

    @Test func sidebarCollapseAndTabChoiceArePersisted() async {
        let preferences = PreferenceStore.inMemory()
        var environment = AppEnvironment.fixed(now: testNow)
        environment.preferences = preferences
        let model = AppModel(backend: MergeCuePreview.makeBackend(variant: .standard, now: testNow), environment: environment)
        model.sidebarCollapsed = true
        model.detailTabsEnabled = false
        let relaunched = AppModel(backend: MergeCuePreview.makeBackend(variant: .standard, now: testNow), environment: environment)
        #expect(relaunched.sidebarCollapsed)
        #expect(relaunched.detailTabsEnabled == false)
    }

    @Test func pullRequestTabHasNoInboxRowsAndApprovalsHaveCounts() async throws {
        let model = await makeModel()
        #expect(!model.popoverRows.isEmpty)
        model.popoverTab = .pullRequests
        #expect(model.popoverRows.isEmpty)
        let approved = try #require(model.state.changeRequests.first { !ApprovalDerivation.approvers($0).people.isEmpty })
        let summary = try #require(model.approvalSummary(approved.key))
        #expect(summary.short == (approved.approvals.requiredCount.map { "\(summary.count)/\($0)" } ?? "\(summary.count)"))
    }

    @Test func ownerProfileUsesTheFirstAvatarAndInitials() async {
        let model = await makeModel()
        let profile = model.ownerProfile
        #expect(!profile.initials.isEmpty)
        #expect(profile.avatarURL == model.state.accounts.first { $0.account.avatarURL != nil }?.account.avatarURL)
    }
}

@Suite("Resizable columns (D49)")
@MainActor
struct SplitWidthTests {
    @Test func draggedWidthsArePerScreenPersistedAndResettable() {
        var environment = AppEnvironment.fixed(now: testNow)
        environment.preferences = .inMemory()
        let model = AppModel(backend: MergeCuePreview.makeBackend(variant: .standard, now: testNow), environment: environment)
        #expect(model.splitWidth("inbox") == nil)
        model.setSplitWidth("inbox", 520)
        model.setSplitWidth("pullRequests", 300)
        let relaunched = AppModel(backend: MergeCuePreview.makeBackend(variant: .standard, now: testNow), environment: environment)
        #expect(relaunched.splitWidth("inbox") == 520)
        #expect(relaunched.splitWidth("pullRequests") == 300)
        relaunched.setSplitWidth("inbox", nil)
        #expect(relaunched.splitWidth("inbox") == nil)
    }
}

@Suite("Turning tabs back on (D50)")
@MainActor
struct TabsReenableTests {
    @Test func tabsCanBeTurnedBackOnAndReopenTheCurrentItem() async throws {
        let model = await makeModel()
        let id = try #require(model.state.attention.first { $0.disposition == .open }?.id)
        model.detailTabsEnabled = true
        model.selectedAttentionID = id
        model.detailTabsEnabled = false
        #expect(model.inboxTabs.isEmpty)
        model.detailTabsEnabled = true
        #expect(model.inboxTabs == [id])
    }
}
