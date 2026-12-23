import Foundation
import MergeCueCore

/// Mine / Reviewing / All.
public nonisolated enum InboxScope: String, Sendable, Hashable, CaseIterable, Identifiable {
    case mine, reviewing, all

    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .mine: "Mine"
        case .reviewing: "Reviewing"
        case .all: "All"
        }
    }

    /// Whether a change request with `involvement` belongs to the scope.
    public func includes(_ involvement: Set<Involvement>?) -> Bool {
        switch self {
        case .all: true
        case .mine: involvement?.contains(.authored) ?? false
        case .reviewing: !(involvement ?? []).isDisjoint(with: [.reviewRequested, .participated])
        }
    }
}

/// Status filter of the inbox.
public nonisolated enum InboxStatusFilter: String, Sendable, Hashable, CaseIterable, Identifiable {
    case all, needsAction, unread, withTask, snoozed, done

    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .all: "All statuses"
        case .needsAction: "Needs action"
        case .unread: "Unread"
        case .withTask: "Has a task"
        case .snoozed: "Snoozed"
        case .done: "Done"
        }
    }
    public var symbol: String? {
        switch self {
        case .all: nil
        case .needsAction: "exclamationmark.circle"
        case .unread: "circle.fill"
        case .withTask: "sparkles"
        case .snoozed: "moon.zzz"
        case .done: "checkmark.circle"
        }
    }
}

/// Inbox filters. An account belongs to one provider, so there is no provider filter (D152). The repository filter uses the provider-qualified `RepoKey`, so `acme/payments-api` on GitHub
/// never matches the same path on GitLab or Bitbucket.
public nonisolated struct InboxFilter: Sendable, Hashable {
    public var scope: InboxScope = .all
    public var account: AccountKey?
    /// Only these repositories; empty shows every repository.
    public var repositories: Set<RepoKey> = []
    public var status: InboxStatusFilter = .all
    public var searchText: String = ""
    /// Only these pull/merge request authors (D67); empty shows every author.
    public var authors: Set<AuthorKey> = []
    /// Show only conversations that still need you (open, or snoozed past its time) and fold the rest
    /// (acknowledged, resolved by the provider, snoozed) behind a "Show cleared" row, read or not (D55).
    public var collapseRead: Bool = true

    public init(scope: InboxScope = .all, account: AccountKey? = nil, repositories: Set<RepoKey> = [],
                status: InboxStatusFilter = .all, searchText: String = "", authors: Set<AuthorKey> = [], collapseRead: Bool = true) {
        self.scope = scope
        self.account = account
        self.repositories = repositories
        self.status = status
        self.searchText = searchText
        self.authors = authors
        self.collapseRead = collapseRead
    }

    /// Whether any narrowing filter (other than collapse read) is set.
    public var isNarrowed: Bool {
        scope != .all || account != nil || !repositories.isEmpty || status != .all || !authors.isEmpty
            || !searchText.trimmingCharacters(in: .whitespaces).isEmpty
    }
}

/// Inbox items of one change request (provider-qualified: `#42` on two providers are two groups).
public nonisolated struct InboxGroup: Sendable, Hashable, Identifiable {
    public var changeRequest: ChangeRequestKey
    public var repoFullPath: String
    public var title: String
    /// One item per conversation (the item that represents it: unread first, then actionable, then newest).
    public var items: [AttentionItem]
    /// Every item of each conversation, keyed by the representing item's id (itself included).
    public var members: [String: [AttentionItem]] = [:]
    /// Cleared conversations (nothing actionable) hidden by `collapseRead`.
    public var hiddenReadCount: Int
    public var latest: Date

    public var id: String { changeRequest.id }
    public var providerKind: ProviderKind { changeRequest.kind }
    public var refText: String { "\(repoFullPath) \(providerKind.formattedNumber(changeRequest.number))" }
}

public nonisolated struct InboxResult: Sendable, Hashable {
    public var groups: [InboxGroup]
    /// Cleared conversations hidden by `collapseRead` across all groups.
    public var hiddenReadCount: Int
    public var totalCount: Int

    public var visibleItems: [AttentionItem] { groups.flatMap(\.items) }

    /// Id of the card that shows item `id` (itself, or the item representing its conversation).
    public func containingCard(of id: String) -> String? {
        for group in groups {
            for (card, members) in group.members where members.contains(where: { $0.id == id }) { return card }
        }
        return nil
    }

    /// Every item of the conversation represented by `id` (just that item when it stands alone).
    public func members(of id: String) -> [AttentionItem] {
        for group in groups {
            if let members = group.members[id] { return members }
        }
        return []
    }
}

/// Pure inbox filtering and grouping.
public nonisolated enum InboxQuery {
    public static func run(state: AppState, filter: InboxFilter, now: Date, showRead: Bool = false) -> InboxResult {
        let snapshots = Dictionary(state.changeRequests.map { ($0.key, $0) }, uniquingKeysWith: { first, _ in first })
        let activeTaskIDs = Set(state.tasks.filter { !$0.task.isTerminal }.map(\.id))
        let matching = state.attention.filter { item in
            let snapshot = snapshots[item.changeRequest]
            if !filter.authors.isEmpty {
                // An item whose pull/merge request is not stored has no known author, so an author filter hides it.
                guard let snapshot, filter.authors.contains(AuthorKey(snapshot)) else { return false }
            }
            return matches(item, filter: filter, involvement: snapshot?.summary.involvement, activeTaskIDs: activeTaskIDs, now: now)
        }

        var order: [ChangeRequestKey] = []
        var buckets: [ChangeRequestKey: [AttentionItem]] = [:]
        for item in matching {
            if buckets[item.changeRequest] == nil { order.append(item.changeRequest) }
            buckets[item.changeRequest, default: []].append(item)
        }

        var hiddenTotal = 0
        var groups: [InboxGroup] = []
        let byPriority = itemOrder(now: now)
        for key in order {
            let items = (buckets[key] ?? []).sorted(by: byPriority)
            // One card per conversation: replies, threads on the same line and top-level comments read as one.
            let conversations = ConversationGrouping.group(items, snapshots: snapshots, order: byPriority)
            let collapse = filter.collapseRead && !showRead && filter.status != .done
            // Unread alone does not keep a card: an item the provider resolved while unread (you approved on the
            // website, CI recovered, the thread was resolved) no longer needs you and has nothing to acknowledge (D55).
            let visible = collapse
                ? conversations.filter { $0.contains { $0.isActionable(now: now) } }
                : conversations
            let hidden = conversations.count - visible.count
            hiddenTotal += hidden
            guard !visible.isEmpty, let first = items.first else { continue }
            let representatives = visible.compactMap(\.first)
            groups.append(InboxGroup(
                changeRequest: key,
                repoFullPath: first.repoFullPath,
                title: snapshots[key]?.summary.title ?? first.title,
                items: representatives,
                members: Dictionary(visible.compactMap { group in group.first.map { ($0.id, group) } },
                                    uniquingKeysWith: { first, _ in first }),
                hiddenReadCount: hidden,
                latest: items.map(\.updatedAt).max() ?? first.updatedAt
            ))
        }
        groups.sort { $0.latest != $1.latest ? $0.latest > $1.latest : $0.changeRequest.id < $1.changeRequest.id }
        return InboxResult(groups: groups, hiddenReadCount: hiddenTotal, totalCount: matching.count)
    }

    /// Actionable first, then most recent, then by id. Reading an item never moves it (D62): with "unread first",
    /// opening a card sank it below the rest and changed which item represents its conversation.
    static func itemOrder(now: Date) -> (AttentionItem, AttentionItem) -> Bool {
        { lhs, rhs in
            let lhsActionable = lhs.isActionable(now: now)
            if lhsActionable != rhs.isActionable(now: now) { return lhsActionable }
            if lhs.updatedAt != rhs.updatedAt { return lhs.updatedAt > rhs.updatedAt }
            return lhs.id < rhs.id
        }
    }

    public static func matches(_ item: AttentionItem, filter: InboxFilter, involvement: Set<Involvement>?, activeTaskIDs: Set<TaskID>, now: Date) -> Bool {
        guard filter.scope.includes(involvement) else { return false }
        if let account = filter.account, item.account != account { return false }
        if !filter.repositories.isEmpty, !filter.repositories.contains(item.changeRequest.repo) { return false }
        switch filter.status {
        case .all:
            if case .dismissed = item.disposition { return false }
        case .needsAction:
            // Ready to merge is the Ready section, not Needs you (D56).
            guard item.isActionable(now: now), item.reason != .readyToMerge else { return false }
            if let task = item.linkedTaskID, activeTaskIDs.contains(task) { return false }
        case .unread:
            guard item.isUnread else { return false }
        case .withTask:
            guard item.linkedTaskID != nil else { return false }
        case .snoozed:
            guard case .snoozed(let until) = item.disposition, until > now else { return false }
        case .done:
            switch item.disposition {
            case .acknowledged, .resolved, .dismissed: break
            case .open, .snoozed: return false
            }
        }
        return matchesSearch(item, text: filter.searchText)
    }

    static func matchesSearch(_ item: AttentionItem, text: String) -> Bool {
        let needle = text.trimmingCharacters(in: .whitespaces).lowercased()
        guard !needle.isEmpty else { return true }
        let haystack = [
            item.title, item.repoFullPath, item.summary, item.reason.displayName, item.providerKind.displayName,
            item.providerKind.formattedNumber(item.number), "\(item.repoFullPath)\(item.providerKind.formattedNumber(item.number))",
        ].joined(separator: "\n").lowercased()
        return needle.split(separator: " ").allSatisfy { haystack.contains($0) }
    }
}

// MARK: - PRs & MRs

/// Per-account state shown above that account's PR/MR list (never blocks other accounts).
public nonisolated enum AccountListState: Sendable, Hashable {
    case loading
    case empty
    case ok
    case offline(lastSuccess: Date?)
    case credentialsExpired
    case rateLimited(until: Date?)
    case unsupportedPermission(String)
    case error(String)
    /// The account synced but none of its change requests could be loaded (never shown as a healthy empty list).
    case changeRequestsFailed(count: Int)

    public init(status: AccountSyncStatus, hasItems: Bool) {
        let failed = status.changeRequestErrors.count
        switch status.state {
        case .idle, .syncing:
            if status.lastSuccessAt == nil { self = .loading }
            else { self = hasItems ? .ok : (failed > 0 ? .changeRequestsFailed(count: failed) : .empty) }
        case .ok, .paused:
            self = hasItems ? .ok : (failed > 0 ? .changeRequestsFailed(count: failed) : .empty)
        case .offline: self = .offline(lastSuccess: status.lastSuccessAt)
        case .authExpired: self = .credentialsExpired
        case .rateLimited(let until): self = .rateLimited(until: until)
        case .permissionDenied(let message): self = .unsupportedPermission(message)
        case .error(let message): self = .error(message)
        }
    }

    /// A problem banner is shown for these states (the last known data stays visible below it).
    public var isProblem: Bool {
        switch self {
        case .loading, .empty, .ok: false
        default: true
        }
    }
}

public nonisolated struct ChangeRequestFilter: Sendable, Hashable {
    public var scope: InboxScope = .all
    public var account: AccountKey?
    public var searchText: String = ""
    /// Pull requests: also show the "Archived" section (archived, and merged or closed before the window; D81).
    /// Merged and closed pull requests inside the window always show.
    public var includeArchived: Bool = false
    /// Only these authors (D67, the Reviews screen); empty shows every author.
    public var authors: Set<AuthorKey> = []
    /// What is picked in the filter panel (D152); empty shows everything.
    public var options: Set<ChangeRequestFilterOption> = []

    public init(scope: InboxScope = .all, account: AccountKey? = nil, searchText: String = "", includeArchived: Bool = false,
                authors: Set<AuthorKey> = [], options: Set<ChangeRequestFilterOption> = []) {
        self.scope = scope
        self.account = account
        self.searchText = searchText
        self.includeArchived = includeArchived
        self.authors = authors
        self.options = options
    }

    /// Whether the search or a filter hides something.
    public var isNarrowed: Bool {
        account != nil || !authors.isEmpty || !options.isEmpty || !searchText.trimmingCharacters(in: .whitespaces).isEmpty
    }
}

public nonisolated struct AccountChangeRequests: Sendable, Hashable, Identifiable {
    public var account: AccountState
    public var listState: AccountListState
    public var items: [ChangeRequestSnapshot]
    /// Change requests whose details could not be loaded (per-CR sync errors, filtered like the items).
    public var failures: [ChangeRequestSyncError] = []
    public var id: String { account.id.id }

    /// Failures of change requests that have no row of their own (never loaded, or filtered out as items).
    public var failuresWithoutRow: [ChangeRequestSyncError] {
        let shown = Set(items.map(\.key))
        return failures.filter { !shown.contains($0.changeRequest) }
    }

    /// The sync error of a listed change request, if its last refresh failed.
    public func failure(for key: ChangeRequestKey) -> ChangeRequestSyncError? {
        failures.first { $0.changeRequest == key }
    }
}

public nonisolated enum ChangeRequestQueryUI {
    public static func run(state: AppState, filter: ChangeRequestFilter, now: Date) -> [AccountChangeRequests] {
        let busy = filter.options.isEmpty ? [] : ChangeRequestFilterSubject.activeTaskKeys(state)
        return state.accounts.compactMap { account in
            if let only = filter.account, account.id != only { return nil }
            let all = state.changeRequests.filter {
                $0.key.account == account.id && filter.scope.includes($0.summary.involvement)
            }
            // Every state: the board splits open, recently finished and archived ones (D81).
            let items = all.filter { snapshot in
                matchesSearch(snapshot, text: filter.searchText) && filter.options.allow(
                    ChangeRequestFilterSubject(snapshot: snapshot, hasActiveTask: busy.contains(snapshot.key)), now: now
                )
            }
            .sorted { $0.summary.updatedAt > $1.summary.updatedAt }
            let shown = Set(items.map(\.key))
            let failures = account.status.changeRequestErrors.filter { error in
                // Nobody knows whether one that failed to load meets the picked options, so only the listed ones count.
                guard filter.options.isEmpty || shown.contains(error.changeRequest) else { return false }
                let needle = filter.searchText.trimmingCharacters(in: .whitespaces).lowercased()
                guard !needle.isEmpty else { return true }
                let haystack = "\(error.title)\n\(error.repoFullPath)\n\(account.kind.formattedNumber(error.changeRequest.number))".lowercased()
                return needle.split(separator: " ").allSatisfy { haystack.contains($0) }
            }
            return AccountChangeRequests(
                account: account, listState: AccountListState(status: account.status, hasItems: !all.isEmpty), items: items,
                failures: failures
            )
        }
    }

    static func matchesSearch(_ snapshot: ChangeRequestSnapshot, text: String) -> Bool {
        let needle = text.trimmingCharacters(in: .whitespaces).lowercased()
        guard !needle.isEmpty else { return true }
        let summary = snapshot.summary
        let haystack = [summary.title, summary.repository.fullPath, summary.author.username, summary.displayNumber, summary.sourceBranch]
            .joined(separator: "\n").lowercased()
        return needle.split(separator: " ").allSatisfy { haystack.contains($0) }
    }
}

// MARK: - Tasks

public nonisolated enum TaskGroup: String, Sendable, Hashable, CaseIterable, Identifiable {
    case ready, needsAttention, active, finished

    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .ready: "Ready for review"
        case .needsAttention: "Needs your decision"
        case .active: "In progress"
        case .finished: "Finished"
        }
    }

    public static func group(for state: TaskState) -> TaskGroup {
        switch state {
        case .readyForReview: .ready
        case .blocked, .failed, .stale: .needsAttention
        case .waitingForAgent, .working, .approvedAction: .active
        case .done, .cancelled, .dismissed: .finished
        }
    }
}
