import MergeCueCore
import SwiftUI

/// The title, search and filters of Reviews and Pull requests, shared by the list and the board (D74). On the
/// board (`wide`) the search and the filter menus share a row and the title row carries "New group".
struct ScreenFilterHeader<Filters: View, Extra: View, Actions: View>: View {
    let model: AppModel
    var title: String
    @Binding var searchText: String
    var mode: Binding<PullRequestViewMode>
    var wide: Bool
    @ViewBuilder var filters: Filters
    @ViewBuilder var extra: Extra
    @ViewBuilder var actions: Actions

    var body: some View {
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
                ViewModeToggle(mode: mode)
            }
            .padding(.top, 8)
            if wide {
                // One row while the board is wide; the list's two rows once the detail panel narrows it.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        SearchField(text: $searchText, prompt: "Search title, repo, author, branch, #42…")
                            .frame(minWidth: 260, maxWidth: 420)
                        filters
                        Spacer(minLength: 0)
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        SearchField(text: $searchText, prompt: "Search title, repo, author, #42…")
                        // They wrap in the narrowest board, beside two panels (D149).
                        FlowLayout(spacing: 8, centersRows: true) { filters }
                    }
                }
            } else {
                SearchField(text: $searchText, prompt: "Search title, repo, author, #42…")
                HStack(spacing: 8) {
                    filters
                    Spacer(minLength: 0)
                }
            }
            extra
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

/// Reviews: provider, account and author filters.
struct ReviewFilterBar<Actions: View>: View {
    @Bindable var model: AppModel
    var wide = false
    @ViewBuilder var actions: Actions

    var body: some View {
        ScreenFilterHeader(model: model, title: "Reviews", searchText: $model.reviewFilter.searchText, mode: modeBinding(model, .reviews), wide: wide) {
            FilterMenu(title: model.reviewFilter.provider?.displayName ?? "Provider", isActive: model.reviewFilter.provider != nil) {
                Button("Any Provider") { model.reviewFilter.provider = nil }
                Divider()
                ForEach(ProviderKind.allCases, id: \.self) { kind in
                    Button(kind.displayName) { model.reviewFilter.provider = kind }
                }
            }
            FilterMenu(title: model.reviewFilter.account.map { model.accountTitle($0) } ?? "Account",
                       isActive: model.reviewFilter.account != nil) {
                Button("Any Account") { model.reviewFilter.account = nil }
                Divider()
                ForEach(model.state.accounts) { account in
                    Button(model.accountTitle(account.id)) { model.reviewFilter.account = account.id }
                }
            }
        } extra: {
            // Who wrote the pull/merge requests you review (D67); hidden while there is only one author to pick.
            let authors = model.reviewAuthorOptions
            if authors.count > 1 || !model.reviewFilter.authors.isEmpty {
                AuthorFilterRow(options: authors, selection: $model.reviewFilter.authors, maxVisible: wide ? 12 : 7)
            }
        } actions: {
            actions
        }
    }
}

extension ReviewFilterBar where Actions == EmptyView {
    init(model: AppModel) {
        self.init(model: model, wide: false) { EmptyView() }
    }
}

/// Pull requests: provider and account filters, and archived ones on request (D81).
struct ChangeRequestFilterBar<Actions: View>: View {
    @Bindable var model: AppModel
    var wide = false
    @ViewBuilder var actions: Actions

    var body: some View {
        ScreenFilterHeader(model: model, title: "Pull requests", searchText: $model.changeRequestFilter.searchText,
                           mode: modeBinding(model, .pullRequests), wide: wide) {
            FilterMenu(title: model.changeRequestFilter.provider?.displayName ?? "Provider", isActive: model.changeRequestFilter.provider != nil) {
                Button("Any Provider") { model.changeRequestFilter.provider = nil }
                Divider()
                ForEach(ProviderKind.allCases, id: \.self) { kind in
                    Button(kind.displayName) { model.changeRequestFilter.provider = kind }
                }
            }
            FilterMenu(title: model.changeRequestFilter.account.map { model.accountTitle($0) } ?? "Account",
                       isActive: model.changeRequestFilter.account != nil) {
                Button("Any Account") { model.changeRequestFilter.account = nil }
                Divider()
                ForEach(model.state.accounts) { account in
                    Button(model.accountTitle(account.id)) { model.changeRequestFilter.account = account.id }
                }
            }
            if !wide { Spacer(minLength: 0) }
            Toggle("Archived", isOn: $model.changeRequestFilter.includeArchived)
                .toggleStyle(.checkbox)
                .scaledFont(.system(size: 12))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize()
                .help("Show archived PRs/MRs and ones merged or closed before \(model.finishedPullRequests.window.title) ago")
        } extra: {
            EmptyView()
        } actions: {
            actions
        }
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
