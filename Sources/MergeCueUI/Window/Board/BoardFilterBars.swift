import MergeCueCore
import SwiftUI

/// The title, search and filters of Reviews and Pull requests, shared by the list and the board (D74, D152): the filter
/// icon sits beside the search field, the account menu follows with two or more accounts, and the filters in use are
/// chips below. On the board (`wide`) the title row carries "New group".
struct ScreenFilterHeader<Extra: View, Actions: View, PanelFooter: View>: View {
    @Bindable var model: AppModel
    let key: BoardKey
    var title: String
    var wide: Bool
    @ViewBuilder var extra: Extra
    @ViewBuilder var actions: Actions
    @ViewBuilder var panelFooter: PanelFooter

    var body: some View {
        let filter = $model[dynamicMember: model.filterPath(key)]
        let applied = model.appliedFilters(key)
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 10) {
                ScreenBackButton(model: model).padding(.trailing, -6)
                Text(title)
                    .scaledFont(.system(size: 24, weight: .bold))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    // A little smaller only when not even the icons beside it leave it enough room (D149).
                    .minimumScaleFactor(0.7)
                    .layoutPriority(1)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                actions
                ViewModeToggle(mode: modeBinding(model, key))
            }
            .padding(.top, 8)
            if model.offersAccountFilter(picked: filter.wrappedValue.account) {
                // One row where it fits; the account goes below in a list or a narrow board.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        search(filter.searchText, activeCount: applied.count)
                            // A fixed ideal width: the count on the filter button never moves the account to the other
                            // row, which would close the open panel.
                            .frame(minWidth: wide ? 300 : 280, idealWidth: wide ? 300 : 280, maxWidth: wide ? 460 : .infinity)
                        AccountFilterMenu(model: model, selection: filter.account)
                        if wide { Spacer(minLength: 0) }
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        search(filter.searchText, activeCount: applied.count)
                        AccountFilterMenu(model: model, selection: filter.account)
                    }
                }
            } else {
                search(filter.searchText, activeCount: applied.count)
                    .frame(maxWidth: wide ? 460 : .infinity)
            }
            if !applied.isEmpty {
                AppliedFilterChips(filters: applied) { model.clearAppliedFilters(key) }
                    .transition(.opacity)
            }
            extra
        }
    }

    private func search(_ text: Binding<String>, activeCount: Int) -> some View {
        HStack(spacing: 8) {
            SearchField(text: text, prompt: wide ? "Search title, repo, author, branch, #42…" : "Search title, repo, author, #42…")
            FilterButton(activeCount: activeCount, sections: { model.filterSections(key) },
                         onClear: { model.clearAppliedFilters(key) }) { panelFooter }
        }
        // The button takes the field's height.
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// Which account's pull/merge requests to show; offered with two or more accounts (D152).
struct AccountFilterMenu: View {
    let model: AppModel
    @Binding var selection: AccountKey?

    var body: some View {
        FilterMenu(title: selection.map { model.accountTitle($0) } ?? "Account", isActive: selection != nil) {
            Button("Any Account") { selection = nil }
            Divider()
            ForEach(model.state.accounts) { account in
                Button(model.accountTitle(account.id)) { selection = account.id }
            }
        }
    }
}

/// Grid or list, as two icons in a small segmented track.
struct ViewModeToggle: View {
    @Binding var mode: PullRequestViewMode
    /// A block header's smaller switch.
    var compact = false

    var body: some View {
        SegmentedTrack(options: PullRequestViewMode.allCases, selection: $mode, height: compact ? 20 : 26, equalWidths: false) { option, isSelected in
            Image(systemName: option.symbol)
                .scaledFont(.system(size: compact ? 10.5 : 12, weight: .semibold))
                .foregroundStyle(isSelected ? Theme.textPrimary : Theme.textSecondary)
                .frame(width: 14)
                .accessibilityLabel(option.title)
                .help("Show as a \(option.title.lowercased())")
        }
        .fixedSize()
        .accessibilityElement(children: .contain)
        .accessibilityLabel("View")
    }
}

/// Reviews: search, filters and authors.
struct ReviewFilterBar<Actions: View>: View {
    @Bindable var model: AppModel
    var wide = false
    @ViewBuilder var actions: Actions

    var body: some View {
        ScreenFilterHeader(model: model, key: .reviews, title: "Reviews", wide: wide) {
            // Who wrote the pull/merge requests you review (D67); hidden while there is only one author to pick.
            let authors = model.reviewAuthorOptions
            if authors.count > 1 || !model.reviewFilter.authors.isEmpty {
                AuthorFilterRow(options: authors, selection: $model.reviewFilter.authors, maxVisible: wide ? 12 : 7)
            }
        } actions: {
            actions
        } panelFooter: {
            EmptyView()
        }
    }
}

extension ReviewFilterBar where Actions == EmptyView {
    init(model: AppModel) {
        self.init(model: model, wide: false) { EmptyView() }
    }
}

/// Pull requests: search and filters, and archived ones on request (D81).
struct ChangeRequestFilterBar<Actions: View>: View {
    @Bindable var model: AppModel
    var wide = false
    @ViewBuilder var actions: Actions

    var body: some View {
        ScreenFilterHeader(model: model, key: .pullRequests, title: "Pull requests", wide: wide) {
            EmptyView()
        } actions: {
            actions
        } panelFooter: {
            ArchivedFilterToggle(model: model)
        }
    }
}

/// The last line of the Pull requests filter panel.
struct ArchivedFilterToggle: View {
    @Bindable var model: AppModel

    var body: some View {
        Toggle("Show archived", isOn: $model.changeRequestFilter.includeArchived)
            .toggleStyle(.checkbox)
            .scaledFont(.system(size: 12.5))
            .foregroundStyle(Theme.textPrimary)
            .help("Show archived PRs/MRs and ones merged or closed before \(model.finishedPullRequests.window.title) ago")
    }
}

extension ChangeRequestFilterBar where Actions == EmptyView {
    init(model: AppModel) {
        self.init(model: model, wide: false) { EmptyView() }
    }
}

/// The screen's grid/list choice; switching cross-fades the screen.
@MainActor
private func modeBinding(_ model: AppModel, _ key: BoardKey) -> Binding<PullRequestViewMode> {
    Binding(get: { model.viewMode(key) }, set: { mode in withAnimation(Motion.smooth) { model.setViewMode(mode, for: key) } })
}
