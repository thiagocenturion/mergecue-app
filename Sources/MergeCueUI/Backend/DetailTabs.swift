import Foundation
import MergeCueCore

/// Detail tabs for the Inbox and Pull requests screens (D48): opening an item adds a tab (with tabs on); closing the
/// last one shows the empty state. With tabs off, the panel has a close button instead. ⌘W closes the open tab and
/// the tab bar's last button closes them all (D73); tabs are turned on or off in Settings.
extension AppModel {
    /// Most open tabs per screen; the oldest closes first.
    static let maxDetailTabs = 8

    func openDetailTab(_ id: String, in tabs: inout [String]) {
        guard detailTabsEnabled == true, !tabs.contains(id) else { return }
        tabs.append(id)
        if tabs.count > Self.maxDetailTabs { tabs.removeFirst(tabs.count - Self.maxDetailTabs) }
    }

    /// Inbox: closes a tab (or, without tabs, the detail) and selects its neighbour.
    public func closeInboxDetail(_ id: String) {
        let next = Self.neighbour(of: id, in: inboxTabs)
        inboxTabs.removeAll { $0 == id }
        if selectedAttentionID == id { selectedAttentionID = next }
    }

    /// Pull requests: closes a tab (or, without tabs, the detail) and selects its neighbour. The "Review with AI"
    /// panel closes with the last one.
    public func closeChangeRequestDetail(_ id: String) {
        let next = Self.neighbour(of: id, in: prTabs)
        prTabs.removeAll { $0 == id }
        if selectedChangeRequestID == id { selectedChangeRequestID = next }
        if selectedChangeRequestID == nil { reviewHandoff = nil }
    }

    /// The Inbox shows its items' detail, except in the Reviews scope, which shows pull requests.
    private var showsInboxItemDetail: Bool { screen == .inbox && inboxFilter.scope != .reviewing }
    /// Reviews, Pull requests and the Inbox's Reviews scope show the pull request detail (and its tabs).
    private var showsChangeRequestDetail: Bool {
        screen == .reviews || screen == .changeRequests || (screen == .inbox && inboxFilter.scope == .reviewing)
    }

    /// ⌘W in the main window (D73): closes the open tab, or without tabs the open detail. Returns false when the
    /// screen has nothing open, so the window closes instead.
    @discardableResult
    public func closeCurrentDetail() -> Bool {
        if openTaskPanel != nil {
            closeTaskPanel()
            return true
        }
        if showsInboxItemDetail, let id = selectedAttentionID {
            closeInboxDetail(id)
            return true
        }
        if showsChangeRequestDetail, let id = selectedChangeRequestID {
            closeChangeRequestDetail(id)
            return true
        }
        return false
    }

    /// The open tabs of the current screen's detail.
    public var currentDetailTabs: [String] {
        if showsInboxItemDetail { return inboxTabs }
        return showsChangeRequestDetail ? prTabs : []
    }

    /// Closes every tab of the current screen's detail (the tab bar's close-all button, ⌥⌘W; D73).
    public func closeAllDetailTabs() {
        if showsInboxItemDetail {
            inboxTabs = []
            selectedAttentionID = nil
        } else if showsChangeRequestDetail {
            prTabs = []
            selectedChangeRequestID = nil
            reviewHandoff = nil
        }
    }

    /// The tab after `id`, else the one before, else nil.
    static func neighbour(of id: String, in tabs: [String]) -> String? {
        guard let index = tabs.firstIndex(of: id) else { return nil }
        if index + 1 < tabs.count { return tabs[index + 1] }
        return index > 0 ? tabs[index - 1] : nil
    }
}
