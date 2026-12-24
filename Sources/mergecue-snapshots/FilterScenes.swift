import AppKit
import MergeCueCore
import MergeCueUI
import SwiftUI

/// The filter button, its panel and the chips of the filters in use (D152).
func filterScenes() -> [Scene] {
    let pickReviews: (AppModel) -> Void = { $0.reviewFilter.options = [.review(.requested), .review(.reapproval), .checks(.passing)] }
    let pickMine: (AppModel) -> Void = { $0.changeRequestFilter.options = [.checks(.failing), .checks(.passing), .condition(.unresolvedComments)] }
    let oneAccount: (inout AppState) -> Void = { state in
        guard let first = state.accounts.first?.id else { return }
        state.accounts = Array(state.accounts.prefix(1))
        state.changeRequests.removeAll { $0.key.account != first }
        state.attention.removeAll { $0.account != first }
    }
    func screen(_ screen: MainScreen, _ mode: PullRequestViewMode, _ more: @escaping (AppModel) -> Void) -> (AppModel) -> Void {
        { model in
            model.screen = screen
            for key in BoardKey.allCases { model.setViewMode(mode, for: key) }
            more(model)
        }
    }
    func panel(_ model: AppModel, _ key: BoardKey?) -> AnyView {
        AnyView(MergeCuePreview.filterPanel(model: model, key: key).frame(maxHeight: .infinity, alignment: .top)
            .background(Color(nsColor: .windowBackgroundColor)))
    }
    let panelSize = NSSize(width: 460, height: 640)
    return [
        Scene(name: "window-filters-reviews-grid", size: windowSize, configure: screen(.reviews, .grid, pickReviews), kind: window),
        Scene(name: "window-filters-reviews-list", size: windowSize, configure: screen(.reviews, .list, pickReviews), kind: window),
        Scene(name: "window-filters-prs-grid", size: windowSize, configure: screen(.changeRequests, .grid, pickMine), kind: window),
        Scene(name: "window-filters-prs-one-account", size: windowSize, configure: screen(.changeRequests, .grid) { _ in }, kind: window,
              prepare: oneAccount),
        Scene(name: "window-filters-prs-list-small", size: MainWindowMetrics.minimumSize, configure: screen(.changeRequests, .list, pickMine), kind: window),
        Scene(name: "window-filters-none-match", size: windowSize, configure: screen(.reviews, .grid) {
            $0.reviewFilter.options = [.review(.approved), .review(.reapproval), .size(.large)]
        }, kind: window),
        Scene(name: "window-filters-inbox", size: windowSize, configure: { model in
            model.screen = .inbox
            model.inboxFilter.status = .needsAction
            if let repo = model.state.changeRequests.first?.key.repo { model.inboxFilter.repositories = [repo] }
        }, kind: window),
        // The Inbox's review lanes under a filter: empty lanes are gone (D152).
        Scene(name: "window-filters-inbox-reviews", size: windowSize, configure: { model in
            model.screen = .inbox
            model.detailTabsEnabled = false
            model.inboxFilter.scope = .reviewing
            model.collapsedReviewLanes = []
            if let repo = model.allReviewQueue.toReview.first?.key.repo { model.inboxFilter.repositories = [repo] }
        }, kind: window),
        Scene(name: "panel-filters-reviews", size: panelSize, configure: pickReviews, kind: .view {
            panel($0, .reviews)
        }),
        Scene(name: "panel-filters-prs", size: panelSize, configure: pickMine, kind: .view {
            panel($0, .pullRequests)
        }),
        Scene(name: "panel-filters-inbox", size: panelSize, configure: { $0.inboxFilter.status = .needsAction }, kind: .view {
            panel($0, nil)
        }),
    ]
}
