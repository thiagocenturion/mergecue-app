import MergeCueCore
import SwiftUI

/// Provider, account, repository and status filters plus "Hide cleared", behind one control.
struct InboxFilterMenu: View {
    @Bindable var model: AppModel

    var body: some View {
        let filter = model.inboxFilter
        let active = filter.provider != nil || filter.account != nil || filter.repo != nil || filter.status != .all
        Menu {
            Picker("Provider", selection: $model.inboxFilter.provider) {
                Text("Any Provider").tag(ProviderKind?.none)
                ForEach(ProviderKind.allCases, id: \.self) { Text($0.displayName).tag(Optional($0)) }
            }
            Picker("Account", selection: $model.inboxFilter.account) {
                Text("Any Account").tag(AccountKey?.none)
                ForEach(model.state.accounts) { account in
                    Text(model.accountTitle(account.id)).tag(Optional(account.id))
                }
            }
            Picker("Repository", selection: $model.inboxFilter.repo) {
                Text("Any Repository").tag(RepoKey?.none)
                ForEach(model.knownRepositories, id: \.key) { repo in
                    Text("\(repo.fullPath) · \(repo.providerKind.displayName)").tag(Optional(repo.key))
                }
            }
            Picker("Status", selection: $model.inboxFilter.status) {
                ForEach(InboxStatusFilter.allCases) { Text($0.title).tag($0) }
            }
            Divider()
            Toggle("Hide Cleared Items", isOn: $model.inboxFilter.collapseRead)
            if active {
                Divider()
                Button("Clear Filters") {
                    model.inboxFilter = InboxFilter(scope: filter.scope, searchText: filter.searchText, authors: filter.authors,
                                                     collapseRead: filter.collapseRead)
                }
            }
        } label: {
            Image(systemName: active ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease")
                .scaledFont(.system(size: 13, weight: .medium))
                .foregroundStyle(active ? Theme.accent : Theme.textSecondary)
                .frame(width: 32, height: 32)
                .glassShape(Circle(), tint: active ? Theme.accent : nil)
                .contentShape(Circle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Filter by provider, account, repository or status")
        .accessibilityLabel(active ? "Filters, active" : "Filters")
    }
}

/// Needs you / In progress / Ready counters.
struct InboxSummaryCards: View {
    let model: AppModel
    @Environment(\.textScale) private var textScale
    @Environment(\.glassEffectsEnabled) private var glassEnabled

    var body: some View {
        // The icons always show (owner preference); narrow columns get smaller icons, then shrinking labels.
        ViewThatFits(in: .horizontal) {
            cards(iconSize: 44, flexibleText: false)
            cards(iconSize: 34, flexibleText: false)
            cards(iconSize: 30, flexibleText: true)
        }
    }

    @ViewBuilder
    private func cards(iconSize: CGFloat, flexibleText: Bool) -> some View {
        HStack(spacing: flexibleText ? 10 : 14) {
            if model.inboxFilter.scope == .reviewing {
                // Reviews filter (D56): the review lanes; a card opens its lane.
                let queue = model.inboxReviewQueue
                // Three cards fit a third of the column each; "AI reviewing" (D68) shows as its lane in the list.
                ForEach(ReviewQueue.lanes.filter { $0 != .aiReviewing }, id: \.self) { lane in
                    card(title: Self.cardTitle(lane), spokenTitle: lane.title, symbol: Self.symbol(lane), count: queue.entries(lane).count,
                         color: Self.color(lane), iconSize: iconSize, flexibleText: flexibleText, hint: "Shows this group") {
                        withAnimation(Motion.smooth) { _ = model.collapsedReviewLanes.remove(lane) }
                        model.selectedChangeRequestID = queue.entries(lane).first?.id ?? model.selectedChangeRequestID
                    }
                }
            } else {
                card(.needsYou, title: "Needs you", symbol: "exclamationmark", iconSize: iconSize, flexibleText: flexibleText) {
                    model.inboxFilter.status = .needsAction
                }
                card(.inProgress, title: "In progress", symbol: "progress.indicator", iconSize: iconSize, flexibleText: flexibleText) { model.showAll(.inProgress) }
                card(.ready, title: "Ready", symbol: "checkmark", iconSize: iconSize, flexibleText: flexibleText) { model.showAll(.ready) }
            }
        }
    }

    /// Short enough for a third of the Inbox column; the lane header below spells it out.
    static func cardTitle(_ lane: ReviewLane) -> String {
        switch lane {
        case .toReview: "To review"
        case .aiReviewing: "AI review"
        case .changesRequested: "Changes"
        case .approved, .closed: "Approved"
        }
    }

    static func symbol(_ lane: ReviewLane) -> String {
        switch lane {
        case .toReview: "eye"
        case .aiReviewing: "sparkles"
        case .changesRequested: "exclamationmark.bubble"
        case .approved, .closed: "checkmark.seal"
        }
    }

    static func color(_ lane: ReviewLane) -> Color {
        switch lane {
        case .toReview: Theme.color(.needsYou)
        case .aiReviewing: Theme.color(.inProgress)
        case .changesRequested: Theme.violet
        case .approved, .closed: Theme.color(.ready)
        }
    }

    /// Calculus's glass card with the tile's tighter padding (fallback where glass is off).
    private var tileStyle: any CardViewStyle {
        if #available(macOS 26.0, *), glassEnabled { return LiquidGlassCardViewStyle(padding: 14) }
        return FlatCardViewStyle(padding: 14)
    }

    private func card(_ section: PopoverSection, title: String, symbol: String, iconSize: CGFloat, flexibleText: Bool,
                      action: @escaping () -> Void) -> some View {
        // Needs you is the shared count (B5); its note says when tasks are part of it.
        let needsYou = model.needsYou
        return card(title: title, symbol: symbol, count: section == .needsYou ? needsYou.total : model.sections.count(section),
             note: section == .needsYou ? needsYou.tileNote : nil,
             color: section == .inProgress ? Theme.violet : Theme.color(section), isProgress: section == .inProgress,
             iconSize: iconSize, flexibleText: flexibleText,
             hint: section == .needsYou ? "Shows only items that need action" : "Shows these tasks", action: action)
    }

    private func card(title: String, spokenTitle: String? = nil, symbol: String, count: Int, note: String? = nil, color: Color, isProgress: Bool = false, iconSize: CGFloat,
                      flexibleText: Bool, hint: String, action: @escaping () -> Void) -> some View {
        CardView(style: tileStyle, action: action) {
            HStack(spacing: iconSize >= 44 ? 14 : 10) {
                Image(systemName: symbol)
                    .scaledFont(.system(size: iconSize * 0.39, weight: .bold))
                    .foregroundStyle(isProgress ? AnyShapeStyle(LinearGradient(colors: [Theme.violet, Theme.cyan], startPoint: .bottomLeading, endPoint: .topTrailing)) : AnyShapeStyle(color))
                    .symbolEffect(.variableColor.iterative.reversing, options: .repeating, isActive: isProgress && count > 0)
                    .symbolEffect(.bounce, value: count)
                    .frame(width: iconSize * textScale, height: iconSize * textScale)
                    .background(Circle().fill(color.opacity(0.16)))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .scaledFont(.system(size: 13))
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text("\(count)")
                            .scaledFont(.system(size: 22, weight: .semibold).monospacedDigit())
                            .foregroundStyle(Theme.textPrimary)
                            .contentTransition(.numericText(value: Double(count)))
                            .animation(Motion.snappy, value: count)
                        if let note {
                            Text(note)
                                .scaledFont(.system(size: 11))
                                .foregroundStyle(Theme.textTertiary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                    }
                }
                .fixedSize(horizontal: !flexibleText, vertical: true)
                Spacer(minLength: 0)
            }
            .frame(minHeight: 58)
            .frame(maxWidth: .infinity)
        }
        .accessibilityLabel("\(spokenTitle ?? title): \(count)\(note.map { ". \($0)" } ?? "")")
        .accessibilityHint(hint)
    }
}

extension Theme {
    /// Text colour for an attention reason (status pills).
    static func reasonTextColor(_ reason: AttentionReason) -> Color {
        switch reason {
        case .changesRequested, .ciFailed: needsText
        case .reviewerQuestion, .codeSuggestion: violetText
        case .reviewComment, .reply: accentText
        case .reviewRequested, .updatedSinceReview: cyanText
        case .readyToMerge: mintText
        case .mergeConflict, .reapprovalNeeded: waitingText
        }
    }

    /// Shape cue for an attention reason (Differentiate Without Color).
    static func reasonSymbol(_ reason: AttentionReason) -> String {
        switch reason {
        case .changesRequested, .ciFailed: "exclamationmark.circle.fill"
        case .reviewerQuestion, .codeSuggestion: "questionmark.circle.fill"
        case .reviewComment, .reply: "bubble.left.fill"
        case .reviewRequested: "eye.fill"
        case .readyToMerge: "checkmark.circle.fill"
        case .mergeConflict: "exclamationmark.triangle.fill"
        case .reapprovalNeeded: "arrow.counterclockwise.circle.fill"
        case .updatedSinceReview: "arrow.triangle.2.circlepath.circle.fill"
        }
    }

    /// Colour of an attention reason's status glyph.
    static func reasonColor(_ reason: AttentionReason) -> Color {
        switch reason {
        case .changesRequested, .ciFailed: needs
        case .reviewerQuestion, .codeSuggestion: violet
        case .reviewComment, .reply: accent
        case .reviewRequested, .updatedSinceReview: cyan
        case .readyToMerge: mint
        case .mergeConflict, .reapprovalNeeded: waiting
        }
    }
}
