import MergeCueCore
import SwiftUI

/// Inbox: the unified GitHub / GitLab / Bitbucket list (greeting, search, filters, summary cards, day groups) and
/// the change request panel of the selected item.
struct InboxScreen: View {
    let model: AppModel
    /// The detail width while the split line is being dragged (saved when the drag ends).
    @State private var dragWidth: CGFloat?
    @Environment(\.textScale) private var textScale

    /// The narrowest the inbox column gets, at every text size.
    static let minListWidth: CGFloat = 500

    /// How wide the detail can be dragged in a screen `width` wide. A saved width outside it (a smaller window, larger
    /// text) moves the line to the nearest width where both sides fit (D146).
    static func detailRange(width: CGFloat, textScale: CGFloat = 1) -> ClosedRange<CGFloat> {
        let minDetail = SplitMetrics.minimum(TwoColumnScreen<EmptyView, EmptyView, EmptyView>.minDetailWidth, textScale: textScale)
        return minDetail...max(minDetail, width - SplitDivider.thickness - minListWidth)
    }

    var body: some View {
        GeometryReader { proxy in
            // The inbox column keeps 500 pt, the detail 360 pt; the owner's dragged width wins over the default (D49, D73).
            let range = InboxScreen.detailRange(width: proxy.size.width, textScale: textScale)
            let preferred = dragWidth ?? model.splitWidth("inbox") ?? min(620, max(440, proxy.size.width * 0.47))
            let detailWidth = min(max(preferred, range.lowerBound), range.upperBound)
            HStack(spacing: 0) {
                InboxColumn(model: model)
                    // Both columns are anchored on their left: content that needs more room than its column never covers
                    // the other one.
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                SplitDivider(
                    width: Binding(get: { detailWidth }, set: { dragWidth = $0 }), range: range, controlsLeadingPane: false,
                    onReset: { model.setSplitWidth("inbox", nil) },
                    onCommit: {
                        if let dragWidth { model.setSplitWidth("inbox", dragWidth) }
                        dragWidth = nil
                    }
                )
                Group {
                    if model.inboxFilter.scope == .reviewing { ChangeRequestDetail(model: model) } else { InboxDetail(model: model) }
                }
                    .frame(width: detailWidth, alignment: .leading)
                    .frame(maxHeight: .infinity)
            }
        }
    }
}

/// The middle column.
struct InboxColumn: View {
    @Bindable var model: AppModel
    @FocusState private var searchFocused: Bool
    @FocusState private var listFocused: Bool
    @State private var headerWidth: CGFloat = 600
    @Environment(\.textScale) private var textScale

    var body: some View {
        // Memoized per state, filter and clock tick (D63): selecting a card re-renders this column.
        let (result, groups) = model.inboxQueryResult
        VStack(alignment: .leading, spacing: 0) {
            if model.isLoaded, model.inboxFilter.scope == .reviewing {
                reviewLanes
            } else if !model.isLoaded {
                // First load: shimmering placeholders instead of an empty column.
                VStack(spacing: 12) {
                    ForEach(0..<4, id: \.self) { index in SkeletonCard(lines: index == 0 ? 3 : 2).appearStaggered(index) }
                    Spacer(minLength: 0)
                }
                .padding(.top, 16)
                .frame(maxHeight: .infinity)
            } else if result.groups.isEmpty {
                // Centered when the window has room; in a short window it scrolls, so its button ("Show Cleared
                // Items", "Connect an Account…") is never cut off by the window's bottom edge (B7).
                // Its own height (the placeholder inside would otherwise stretch and push the button to the edge),
                // centered in the space left.
                ViewThatFits(in: .vertical) {
                    emptyState(result)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxHeight: .infinity)
                    ScrollView {
                        emptyState(result)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 24)
                    }
                    .scrollEdgeFade()
                }
                .transition(.opacity.combined(with: .scale(scale: 0.97)))
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 0) {
                            // One collapsible group per pull/merge request (D46), expanded by default. The header and
                            // each card are separate lazy children, so a long group is built card by card as it
                            // scrolls in, not all at once (D63); the spacing lives in their paddings.
                            ForEach(Array(groups.enumerated()), id: \.element.id) { index, group in
                                InboxPRGroupView(model: model, group: group, listFocused: $listFocused)
                                    .padding(.top, index == 0 ? 0 : 12)
                                    .transition(Motion.listTransition)
                                    .appearStaggered(index)
                                if !model.isInboxGroupCollapsed(group.changeRequest) {
                                    ForEach(Array(group.items.enumerated()), id: \.element.id) { position, item in
                                        InboxGroupedCard(model: model, item: item, position: position, count: group.items.count,
                                                         listFocused: $listFocused)
                                            .transition(Motion.listTransition)
                                            .appearStaggered(index)
                                    }
                                }
                            }
                            readToggle(result)
                        }
                        .padding(.top, 16)
                        .padding(.bottom, 24)
                        .padding(.horizontal, 4)
                    }
                    .scrollIndicators(.automatic)
                    // Cards meet the window's bottom edge (and the filters above) in a fade, not a hard line (B7).
                    .scrollEdgeFade()
                    .shadowRoom()
                    .staggerWindow()
                    .auroraFollowsScroll()
                    .keyboardList(isFocused: $listFocused, hasSelection: model.selectedAttentionID != nil,
                                  onMove: { model.moveInboxSelection(by: $0) },
                                  onOpen: { model.openInboxSelection() },
                                  onPrimary: { Task { await model.performInboxPrimaryAction() } },
                                  onTriage: { model.handleTriageKey($0, on: model.inboxTriageTarget, surface: .window) })
                    .onChange(of: model.selectedAttentionID) { _, id in
                        guard listFocused, let id else { return }
                        proxy.scrollTo(id)
                    }
                    .accessibilityLabel("Inbox items")
                    .accessibilityHint("Use the up and down arrow keys to move, Return to open, Command-Return for the primary action")
                }
            }
        }
        .scrollHeader(overhang: 26) { topBar }
        .padding(.horizontal, 26)
        // ⌘K is in the View menu, so it works from every screen; the screen may only just have opened.
        .onChange(of: model.wantsInboxSearch, initial: true) { _, wanted in
            guard wanted else { return }
            model.wantsInboxSearch = false
            searchFocused = true
        }
        .background {
            // ⌘F too (N12): the search shortcut most Mac apps use.
            Button("") { searchFocused = true }
                .keyboardShortcut("f", modifiers: .command)
                .hidden()
                .accessibilityHidden(true)
        }
    }

    /// Everything above the list; the list scrolls under it.
    private var topBar: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            if model.showsFirstRunCoach {
                FirstRunCoachCard(model: model)
                    .padding(.top, 18)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
            HStack(spacing: 10) {
                FilterChips(options: [(InboxScope.all, "All"), (.mine, "Mine"), (.reviewing, "Reviews")], selection: $model.inboxFilter.scope)
                Spacer(minLength: 8)
                InboxFilterMenu(model: model)
            }
            .padding(.top, 22)
            // Who wrote the listed pull/merge requests (D67); hidden while there is only one author to pick.
            let authors = model.inboxAuthorOptions
            if authors.count > 1 || !model.inboxFilter.authors.isEmpty {
                AuthorFilterRow(options: authors, selection: $model.inboxFilter.authors)
                    .padding(.top, 14)
            }
            InboxSummaryCards(model: model)
                .padding(.top, 18)
            // New approvals on your pull/merge requests (D47); not under the Reviews filter (others' PRs, D56).
            if model.inboxFilter.scope != .reviewing {
                ApprovalHighlights(model: model)
                    .padding(.top, 14)
            }
        }
        .padding(.top, MainWindowMetrics.contentTopInset)
    }

    /// The Reviews filter's list (D56): To review / Changes requested / Approved, the rows of the Reviews screen.
    private var reviewLanes: some View {
        let queue = model.inboxReviewQueue
        return ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 8) {
                    ReviewTrackingPrompt(model: model)
                    if queue.isEmpty, !model.inboxFilter.authors.isEmpty {
                        VStack(spacing: 12) {
                            NothingSelected(title: "Nothing from these authors", symbol: "person.2.slash",
                                            message: "None of the pull requests you review are by the selected authors.")
                            Button("Show Every Author") { model.inboxFilter.authors = [] }
                                .buttonStyle(SecondaryButtonStyle())
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 40)
                    } else if queue.isEmpty {
                        NothingSelected(title: "Nothing to review", symbol: "checkmark.bubble",
                                        message: "Pull and merge requests that request your review, or that you commented on or approved, appear here.")
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 40)
                    } else {
                        ReviewLanes(model: model, queue: queue, listFocused: $listFocused)
                    }
                }
                .padding(.top, 16)
                .padding(.bottom, 24)
                .padding(.horizontal, 4)
            }
            .scrollIndicators(.automatic)
            .scrollEdgeFade()
            .shadowRoom()
            .staggerWindow()
            .auroraFollowsScroll()
            .keyboardList(isFocused: $listFocused, hasSelection: model.selectedChangeRequestID != nil,
                          onMove: { model.moveReviewSelection(by: $0, in: queue) },
                          onOpen: { if let id = model.selectedChangeRequestID { model.openChangeRequest(id) } },
                          onPrimary: { model.performChangeRequestPrimaryAction() },
                          onTriage: { model.handleTriageKey($0, on: model.boardTriageTarget, surface: .window) })
            .onChange(of: model.selectedChangeRequestID) { _, id in
                guard listFocused, let id else { return }
                proxy.scrollTo(id)
            }
            .accessibilityLabel("Pull and merge requests you review")
        }
    }

    /// Greeting and search side by side; stacked when the column is narrow or the text is large.
    private var header: some View {
        Group {
            if headerWidth >= 480 * textScale {
                HStack(alignment: .top, spacing: 16) {
                    ScreenBackButton(model: model).padding(.top, 4).padding(.trailing, -12)
                    greeting(lineLimit: 1)
                    Spacer(minLength: 12)
                    search.frame(width: 200).padding(.top, 2)
                }
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    ScreenBackButton(model: model)
                    greeting(lineLimit: 2)
                    search.frame(maxWidth: 360)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { headerWidth = $0 }
    }

    private func greeting(lineLimit: Int) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(Presentation.greeting(now: model.now, firstName: model.userFirstName))
                .scaledFont(Theme.largeTitle)
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(lineLimit)
                .minimumScaleFactor(0.8)
                .accessibilityAddTraits(.isHeader)
            Text(Presentation.attentionSubtitle(count: model.needsYouCount))
                .scaledFont(.system(size: 16))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var search: some View {
        SearchField(text: $model.inboxFilter.searchText, prompt: "Search", showsShortcut: true, focus: $searchFocused)
            .help("Search title, repository, #42 (⌘K)")
    }

    @ViewBuilder
    private func readToggle(_ result: InboxResult) -> some View {
        if result.hiddenReadCount > 0 {
            Button {
                model.showReadInInbox = true
            } label: {
                Label("Show \(result.hiddenReadCount) cleared item\(result.hiddenReadCount == 1 ? "" : "s")", systemImage: "chevron.down.circle")
                    .scaledFont(.system(size: 13))
                    .foregroundStyle(Theme.accentText)
            }
            .buttonStyle(PlainRowButtonStyle())
            .padding(.top, 6 + 12)
        } else if model.showReadInInbox && model.inboxFilter.collapseRead {
            Button {
                model.showReadInInbox = false
            } label: {
                Label("Collapse cleared items", systemImage: "chevron.up.circle")
                    .scaledFont(.system(size: 13))
                    .foregroundStyle(Theme.accentText)
            }
            .buttonStyle(PlainRowButtonStyle())
            .padding(.top, 6 + 12)
        }
    }

    @ViewBuilder
    private func emptyState(_ result: InboxResult) -> some View {
        if model.state.accounts.isEmpty {
            VStack(spacing: 12) {
                NothingSelected(title: "No accounts", symbol: "person.crop.circle.badge.plus",
                                message: "Connect GitHub, GitLab or Bitbucket Cloud to see what needs you across all of them.")
                Button("Connect an Account…") { model.showSettings(.accounts) }
                    .buttonStyle(GradientButtonStyle())
            }
        } else if model.inboxFilter.isNarrowed {
            VStack(spacing: 12) {
                NothingSelected(title: "No matching items", symbol: "line.3.horizontal.decrease.circle", message: "Nothing matches these filters.")
                Button("Clear Filters") { model.inboxFilter = InboxFilter(collapseRead: model.inboxFilter.collapseRead) }
                    .buttonStyle(SecondaryButtonStyle())
            }
        } else if result.hiddenReadCount > 0 {
            VStack(spacing: 12) {
                NothingSelected(title: "No new activity", symbol: "checkmark.circle",
                                message: "You're all caught up. \(result.hiddenReadCount) cleared item\(result.hiddenReadCount == 1 ? " is" : "s are") collapsed.")
                Button("Show Cleared Items") { model.showReadInInbox = true }
                    .buttonStyle(SecondaryButtonStyle())
            }
        } else {
            NothingSelected(title: "No new activity", symbol: "checkmark.circle", message: "You're all caught up.")
        }
    }
}

/// Items grouped by day: "Today", "Yesterday", "Earlier".
struct InboxDayGroup: Identifiable {
    var title: String
    var items: [AttentionItem]
    var id: String { title }

    static func make(_ items: [AttentionItem], now: Date, calendar: Calendar = .current) -> [InboxDayGroup] {
        let sorted = items.sorted { lhs, rhs in
            let lhsActive = lhs.isActionable(now: now)
            let rhsActive = rhs.isActionable(now: now)
            if lhsActive != rhsActive { return lhsActive }
            return lhs.updatedAt > rhs.updatedAt
        }
        var today: [AttentionItem] = [], yesterday: [AttentionItem] = [], earlier: [AttentionItem] = []
        for item in sorted {
            if calendar.isDate(item.updatedAt, inSameDayAs: now) { today.append(item) }
            else if calendar.isDateInYesterday(item.updatedAt) || calendar.isDate(item.updatedAt, inSameDayAs: now.addingTimeInterval(-86_400)) {
                yesterday.append(item)
            } else { earlier.append(item) }
        }
        return [("Today", today), ("Yesterday", yesterday), ("Earlier", earlier)]
            .filter { !$0.1.isEmpty }
            .map { InboxDayGroup(title: $0.0, items: $0.1) }
    }
}
