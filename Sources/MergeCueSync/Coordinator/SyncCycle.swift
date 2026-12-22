import Foundation
import MergeCueCore
import MergeCueStore

/// One sync cycle of one account, in one of two modes:
/// - **full** (every `listInterval`, manual refresh, return/focus, wake, network recovery): lists → change detection
///   (new / changed list version / due per `ChangeRequestSchedule`) → bounded hydration → departed CRs;
/// - **details** (between lists): hydrates only the CRs whose progressive detail refresh is due.
///
/// Both then run `EventDeriver` → `AttentionDeriver` → `applySyncBatch` (atomic; cursor + events persisted **before**
/// anything is notified) → `NotificationGrouper` → notifier → event handler.
struct SyncCycle {
    enum Mode: Sendable, Hashable {
        case full
        case details
    }

    struct Outcome: Sendable {
        var isBaseline: Bool
        /// Events inserted by this cycle (deduped by the store), baseline included.
        var insertedEvents: [ChangeEvent]
        var notifications: [GroupedNotification]
        var hydratedCount: Int
        var removedCount: Int
        /// Hydrations that failed per change request (the account itself is fine).
        var failedCount: Int
        /// The per-CR schedule updated with this cycle's results.
        var schedule: ChangeRequestSchedule
    }

    /// Cursor key prefix for per-CR list versions.
    static let listVersionPrefix = "cr:"
    static let lastCycleKey = "meta:last_cycle_at"

    let account: Account
    /// Effective watched repositories (empty = all): listings are scoped to them and CRs of other repositories are
    /// dropped (DECISIONS D36).
    var watched: [RepoKey] = []
    let provider: any ReviewProvider
    let environment: SyncEnvironment

    init(account: Account, watched: [RepoKey] = [], provider: any ReviewProvider, environment: SyncEnvironment) {
        self.account = account
        self.watched = watched
        self.provider = provider
        self.environment = environment
    }

    func run(mode: Mode, schedule initial: ChangeRequestSchedule, hints: ScheduleHints) async throws -> Outcome {
        let database = environment.database
        let now = hints.now
        let settings = environment.current
        let configuration = settings.configuration
        let isBaseline = try await !database.hasCompletedInitialSync(account: account.id)
        var schedule = initial

        // 1. Lists (full) or the due CRs (details).
        let storedSnapshots = try await database.snapshots(account: account.id)
        let stored = Dictionary(storedSnapshots.map { ($0.key, $0) }, uniquingKeysWith: { first, _ in first })
        let storedCursor = try await database.cursor(account: account.id)
        schedule.seed(from: storedSnapshots)

        var toHydrate: [ChangeRequestSummary] = []
        var departed: [ChangeRequestSnapshot] = []
        var departedToHydrate: [ChangeRequestSummary] = []
        /// Departed open CRs whose departure read failed transiently and is not due again yet: kept as stored.
        var retryingDeparted: Set<ChangeRequestKey> = []
        var listVersions: [ChangeRequestKey: String] = [:]
        var cursor: [String: String]
        let watchedSet = Set(watched)
        func isWatched(_ key: ChangeRequestKey) -> Bool { watchedSet.isEmpty || watchedSet.contains(key.repo) }
        // Open CRs the user archived are never read from the provider while archived (D89).
        let archived = hints.archivedIDs
        func isArchived(_ key: ChangeRequestKey) -> Bool { archived.contains(key.id) }
        switch mode {
        case .full:
            let pages = try await fetchLists(now: now, configuration: configuration, stored: storedSnapshots)
            let listed = Self.mergeLists(pages, stored: storedSnapshots).filter { isWatched($0.key) }
            let listedKeys = Set(listed.map(\.key))
            cursor = [:]
            for summary in listed {
                let version = Self.listVersion(summary)
                listVersions[summary.key] = version
                let storedVersion = storedCursor[Self.listVersionPrefix + summary.key.id]
                // Keep the previous list version when hydration is skipped or fails, so a change is still detected.
                if let storedVersion { cursor[Self.listVersionPrefix + summary.key.id] = storedVersion }
                if isArchived(summary.key), stored[summary.key] != nil { continue }
                if schedule.shouldHydrate(
                    listed: summary, listVersion: version, storedListVersion: storedVersion,
                    hasSnapshot: stored[summary.key] != nil, hints: hints, configuration: configuration
                ) {
                    toHydrate.append(summary)
                }
            }
            departed = storedSnapshots.filter { !listedKeys.contains($0.key) }.sorted { $0.key.id < $1.key.id }
            // Departed CRs are hydrated once to detect merged/closed — unless that is already known (stored as
            // merged/closed) or the CR is gone (its last hydration said not found). A stored merged or closed CR is
            // never read again: it is kept as is or forgotten (D81).
            departedToHydrate = departed.filter { snapshot in
                guard snapshot.summary.state == .open else { return false }
                // No longer watched: forgotten without another request.
                guard isWatched(snapshot.key) else { return false }
                // Archived: forgotten without another request (D89).
                guard !isArchived(snapshot.key) else { return false }
                if case .notFound? = schedule.tracker(snapshot.key)?.lastError { return false }
                // An earlier departure read failed for a transient reason: retried with the per-CR backoff, kept
                // stored meanwhile (`retryingDeparted`).
                if hints.listInterval != nil, let tracker = schedule.tracker(snapshot.key), tracker.failures > 0,
                   !tracker.isTerminal, let due = schedule.dueDate(tracker, hints: hints, configuration: configuration),
                   due > now {
                    retryingDeparted.insert(snapshot.key)
                    return false
                }
                return true
            }.map(\.summary)
            // Departed CRs whose read failed transiently keep their tracker, so the retry backs off.
            let retrying = departed.filter {
                guard let tracker = schedule.tracker($0.key) else { return false }
                return tracker.failures > 0 && !tracker.isTerminal
            }.map(\.key)
            schedule.retain(listedKeys.union(retrying))
        case .details:
            cursor = storedCursor
            for key in schedule.dueKeys(hints: hints, configuration: configuration) {
                guard let summary = schedule.summary(key) ?? stored[key]?.summary else { continue }
                toHydrate.append(summary)
            }
        }
        if mode == .details, toHydrate.isEmpty {
            return Outcome(
                isBaseline: isBaseline, insertedEvents: [], notifications: [], hydratedCount: 0, removedCount: 0,
                failedCount: 0, schedule: schedule
            )
        }
        cursor[Self.lastCycleKey] = String(now.timeIntervalSinceReferenceDate)

        // 2. Hydrate with bounded concurrency.
        let account = account.id
        let environment = environment
        // A manual refresh asks adapters to re-read what they would otherwise reuse from the stored snapshot (D80).
        let previous = hints.isManualRefresh ? Self.markedForRefresh(stored) : stored
        let results = try await Self.hydrate(
            toHydrate + departedToHydrate, provider: provider, limit: configuration.hydrateConcurrency,
            previous: previous, onCall: { environment.recordProviderCall(account) }
        )

        // 3. Derive events and attention per CR.
        let me = self.account.id.remoteUserID
        var snapshots: [ChangeRequestSnapshot] = []
        var snapshotMap: [ChangeRequestKey: ChangeRequestSnapshot] = [:]
        var removed: [ChangeRequestKey] = []
        var events: [ChangeEvent] = []
        var upserts: [AttentionItem] = []
        var existingByKey: [String: AttentionItem] = [:]
        var failed = 0

        for summary in toHydrate {
            switch results[summary.key] {
            case .success(var snapshot)?:
                snapshot.summary.involvement.formUnion(summary.involvement)
                if let token = summary.versionToken { snapshot.summary.versionToken = token }
                snapshot.viewerReview = ViewerReview.nextMemory(
                    previous: stored[summary.key], current: snapshot, userID: me, now: now
                )
                let existing = try await database.attentionItems(changeRequest: summary.key)
                for item in existing { existingByKey[item.dedupeKey] = item }
                let derived = EventDeriver.derive(
                    previous: stored[summary.key], current: snapshot, currentUserID: me, isBaseline: isBaseline, now: now,
                    knownFailingCheckNames: Self.unresolvedFailingCheckNames(snapshot: snapshot, existing: existing)
                )
                upserts += AttentionDeriver.apply(events: derived, snapshot: snapshot, existing: existing, account: self.account, now: now)
                events += derived
                snapshots.append(snapshot)
                snapshotMap[snapshot.key] = snapshot
                schedule.recordSuccess(snapshot, previous: stored[summary.key], now: now)
                if let version = listVersions[summary.key] ?? schedule.tracker(summary.key)?.listVersion {
                    cursor[Self.listVersionPrefix + summary.key.id] = version
                }
            case .failure(let error)?:
                failed += 1
                schedule.recordFailure(summary, error: error, listVersion: listVersions[summary.key], now: now)
                MCLog.sync.notice("Hydration of a \(account.kind.rawValue) change request failed: \(error.code)")
            case nil:
                continue
            }
        }

        for previous in departed {
            // The departure read failed for a reason other than not found / forbidden (5xx after retries, decoding,
            // ...), or is backing off from such a failure: whether the CR merged, closed or is gone is unknown, so
            // its snapshot, items and list version stay as they are and the read is retried (D81, D97).
            let departureFailure: ProviderError? = if case .failure(let error)? = results[previous.key] { error } else { nil }
            if retryingDeparted.contains(previous.key) || departureFailure.map({ !ChangeRequestSchedule.isTerminal($0) }) == true {
                if let version = storedCursor[Self.listVersionPrefix + previous.key.id] {
                    cursor[Self.listVersionPrefix + previous.key.id] = version
                }
                if let departureFailure {
                    failed += 1
                    schedule.recordFailure(previous.summary, error: departureFailure, listVersion: nil, now: now)
                    MCLog.sync.notice("Reading a departed \(account.kind.rawValue) change request failed (\(departureFailure.code)); kept, retried later.")
                }
                continue
            }
            var lifecycle: [ChangeEvent] = []
            var latest = previous
            var hydrated = false
            if case .success(var snapshot)? = results[previous.key] {
                snapshot.summary.involvement.formUnion(previous.summary.involvement)
                snapshot.viewerReview = ViewerReview.nextMemory(previous: previous, current: snapshot, userID: me, now: now)
                let derived = EventDeriver.derive(
                    previous: previous, current: snapshot, currentUserID: me, isBaseline: isBaseline, now: now
                )
                events += derived
                lifecycle = derived.filter { $0.type == .merged || $0.type == .closedWithoutMerge }
                snapshotMap[snapshot.key] = snapshot
                latest = snapshot
                hydrated = true
            }
            cursor[Self.listVersionPrefix + previous.key.id] = nil
            let keep = Self.keepsFinished(latest, userID: me, isWatched: isWatched(latest.key), now: now,
                                          retention: configuration.finishedRetention)
            if keep && !hydrated { continue }  // Already stored as merged/closed: nothing to read, nothing to change.
            let existing = try await database.attentionItems(changeRequest: previous.key)
            for item in existing { existingByKey[item.dedupeKey] = item }
            // Left the user's lists (merged, closed, reviewed, unassigned, deleted): resolve its items. The user's own
            // merged or closed CRs stay stored for the board (D81); everything else is forgotten.
            upserts += AttentionDeriver.resolveAll(existing: existing, events: lifecycle)
            if keep {
                snapshots.append(latest)
            } else {
                removed.append(previous.key)
            }
        }

        // 4. Persist atomically before anything is announced.
        try Task.checkCancellation()
        let batch = SyncBatch(
            account: account,
            snapshots: snapshots,
            removedChangeRequests: removed,
            events: events,
            attentionUpserts: upserts,
            cursor: cursor,
            syncedAt: now
        )
        let inserted = try await database.applySyncBatch(batch)
        if !snapshots.isEmpty || !removed.isEmpty { environment.onChange(.changeRequests) }
        if !upserts.isEmpty { environment.onChange(.attention) }

        // 5. Notifications (one per CR), then the rule/event handler.
        var notifications: [GroupedNotification] = []
        let policy = environment.notificationPolicy
        if !isBaseline, !inserted.isEmpty, policy.allowsDelivery(at: now) {
            notifications = NotificationGrouper.group(
                newEvents: inserted,
                attentionUpserts: upserts,
                existing: existingByKey,
                snapshots: snapshotMap,
                account: self.account,
                informationalTypes: configuration.informationalNotificationTypes,
                preferences: policy.preferences,
                // Only words depend on it: a failed read names no repository, it never stops the cycle.
                repositories: (try? await database.followedRepositories()) ?? [],
                now: now
            )
        }
        let fresh = inserted.filter { !$0.isBaseline && !$0.isFromCurrentUser }
        if !fresh.isEmpty, notifications.isEmpty {
            let why = isBaseline ? "first sync of the account" : !policy.allowsDelivery(at: now)
                ? "notifications paused or quiet hours" : "no actionable item or the category is switched off"
            MCLog.sync.notice("\(fresh.count) new event(s) without a notification: \(why).")
        }
        // Notification Center keeps one alert per thing that still needs you (D57): first withdraw the alerts of
        // items this cycle resolved (approved again, review given, thread resolved, merged, ...).
        var touched: [ChangeRequestKey] = []
        for key in upserts.map(\.changeRequest) + removed where !touched.contains(key) { touched.append(key) }
        for key in touched {
            let actionable = try await database.attentionItems(changeRequest: key).filter { $0.isActionable(now: now) }
            await environment.notifier.withdraw(changeRequest: key, keepingActionable: Set(actionable.map(\.id)))
        }
        for var notification in notifications {
            // It replaces the change request's older alert, so it says how much else is still waiting there.
            let waiting = try await database.attentionItems(changeRequest: notification.changeRequest)
                .filter { $0.isActionable(now: now) && !notification.attentionItemIDs.contains($0.id) }.count
            if waiting > 0 { notification.body += "\n+\(waiting) more waiting in MergeCue" }
            await environment.notifier.deliver(notification)
        }
        let forHandler = inserted.filter { !$0.isBaseline }
        if !forHandler.isEmpty, let handler = environment.current.eventHandler {
            await handler(forHandler)
        }

        return Outcome(
            isBaseline: isBaseline,
            insertedEvents: inserted,
            notifications: notifications,
            hydratedCount: snapshots.count,
            removedCount: removed.count,
            failedCount: failed,
            schedule: schedule
        )
    }

    /// The listings of a full cycle: authored, review-requested (per tracking preferences) and involved. With
    /// watched repositories every query is restricted to them (scoped provider queries); otherwise adapters use
    /// their account-wide listings. The account's repository directory is never listed here.
    private func fetchLists(
        now: Date, configuration: SyncConfiguration, stored: [ChangeRequestSnapshot]
    ) async throws -> [(ChangeRequestScope, ChangeRequestPage)] {
        let repositories = try await watchedRepositories(stored: stored)
        if !watched.isEmpty, repositories.isEmpty {
            MCLog.sync.notice("None of the watched \(account.kind.rawValue) repositories could be resolved; nothing listed.")
            return [(.authored, ChangeRequestPage(items: []))]
        }
        let tracking = environment.current.tracking
        async let authoredPage = list(query(.authored, repositories: repositories))
        async let requestedPage: ChangeRequestPage? = tracking.includeReviewRequests
            ? try await list(query(.reviewRequested, repositories: repositories))
            : nil
        async let involvedPage = tracking.includeInvolved
            ? try await involvedListing(repositories: repositories, now: now, window: configuration.involvedWindow)
            : nil
        var pages: [(ChangeRequestScope, ChangeRequestPage)] = [(.authored, try await authoredPage)]
        if let requested = try await requestedPage { pages.append((.reviewRequested, requested)) }
        if let involved = try await involvedPage { pages.append((.involved, involved)) }
        return pages
    }

    private func list(_ query: ChangeRequestQuery) async throws -> ChangeRequestPage {
        environment.recordProviderCall(account.id)
        return try await provider.listChangeRequests(query)
    }

    private func query(_ scope: ChangeRequestScope, repositories: [Repository]) -> ChangeRequestQuery {
        ChangeRequestQuery(
            scope: scope, namespaces: account.selectedNamespaces, repositories: repositories,
            restrictToRepositories: !repositories.isEmpty
        )
    }

    /// The watched repositories as `Repository` values (store directory, stored snapshots, then the checkout
    /// mappings' paths), in watched order. Empty when nothing is watched (= all repositories).
    func watchedRepositories(stored: [ChangeRequestSnapshot]) async throws -> [Repository] {
        guard !watched.isEmpty else { return [] }
        let database = environment.database
        var known: [RepoKey: Repository] = [:]
        for repository in try await database.repositories(account: account.id) where watched.contains(repository.key) {
            known[repository.key] = repository
        }
        for snapshot in stored where known[snapshot.summary.repository.key] == nil && watched.contains(snapshot.summary.repository.key) {
            known[snapshot.summary.repository.key] = snapshot.summary.repository
        }
        if known.count < watched.count {
            for mapping in try await database.mappings(repo: nil) where known[mapping.repo] == nil && watched.contains(mapping.repo) {
                known[mapping.repo] = Self.repository(mapping.repo, fullPath: mapping.repoFullPath, instance: account.instance)
            }
        }
        return watched.compactMap { known[$0] }
    }

    /// A repository built from its key and full path (when only a checkout mapping knows it).
    static func repository(_ key: RepoKey, fullPath: String, instance: ProviderInstance) -> Repository {
        let trimmed = fullPath.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
        let slash = trimmed.lastIndex(of: "/")
        return Repository(
            key: key,
            namespacePath: slash.map { String(trimmed[..<$0]) } ?? "",
            name: slash.map { String(trimmed[trimmed.index(after: $0)...]) } ?? trimmed,
            fullPath: trimmed,
            webURL: instance.webURL.appending(path: trimmed)
        )
    }

    /// The involved listing (CRs of others the user reviewed or commented on), when the provider declares it and
    /// the window is on. A failure specific to this additive listing (not found, forbidden, unsupported, decoding,
    /// invalid request — e.g. a provider rejecting a query filter)
    /// keeps the stored involved CRs (`notModified`) instead of failing the whole cycle; account-level failures
    /// (auth, rate limit, offline) propagate like the other listings.
    private func involvedListing(repositories: [Repository], now: Date, window: TimeInterval?) async throws -> ChangeRequestPage? {
        guard let window, provider.capabilities.support(for: .listInvolved).isUsable else { return nil }
        var request = query(.involved, repositories: repositories)
        request.updatedSince = now.addingTimeInterval(-window)
        do {
            return try await list(request)
        } catch {
            switch ProviderError.classify(error) {
            case .notFound?, .forbidden?, .unsupported?, .decoding?, .invalidRequest?, .conflict?: return .unchanged
            default: throw error
            }
        }
    }

    // MARK: Pure helpers

    /// Whether a change request that left the lists stays stored (D81): the user's own, merged or closed, in a
    /// watched repository, updated within `retention`. Such a CR is never hydrated again (`ChangeRequestSchedule`
    /// treats it as finished), so keeping it costs no provider requests.
    static func keepsFinished(
        _ snapshot: ChangeRequestSnapshot, userID: String, isWatched: Bool, now: Date, retention: TimeInterval
    ) -> Bool {
        guard snapshot.summary.state != .open, isWatched, AttentionDeriver.isAuthoredByUser(snapshot, userID: userID)
        else { return false }
        return now.timeIntervalSince(snapshot.summary.updatedAt) <= retention
    }

    /// Union of both listings (involvement merged). A `notModified` page keeps the stored CRs of that scope.
    static func mergeLists(
        _ pages: [(ChangeRequestScope, ChangeRequestPage)], stored: [ChangeRequestSnapshot]
    ) -> [ChangeRequestSummary] {
        var order: [ChangeRequestKey] = []
        var merged: [ChangeRequestKey: ChangeRequestSummary] = [:]
        func add(_ summary: ChangeRequestSummary, scope: ChangeRequestScope) {
            var summary = summary
            summary.involvement.insert(scope.involvement)
            if var known = merged[summary.key] {
                known.involvement.formUnion(summary.involvement)
                merged[summary.key] = known
            } else {
                order.append(summary.key)
                merged[summary.key] = summary
            }
        }
        for (scope, page) in pages {
            if page.notModified {
                // Only open ones: a kept merged or closed CR (D81) is not on any listing.
                for snapshot in stored where snapshot.summary.state == .open && snapshot.summary.involvement.contains(scope.involvement) {
                    add(snapshot.summary, scope: scope)
                }
            } else {
                for summary in page.items where summary.state == .open {
                    add(summary, scope: scope)
                }
            }
        }
        return order.compactMap { merged[$0] }
    }

    /// Change detector of a listed CR, stored in the account cursor.
    static func listVersion(_ summary: ChangeRequestSummary) -> String {
        let scopes = summary.involvement
            .filter { $0 == .authored || $0 == .reviewRequested || $0 == .participated }
            .map(\.rawValue)
            .sorted()
            .joined(separator: ",")
        return [
            summary.versionToken ?? "-",
            String(summary.updatedAt.timeIntervalSinceReferenceDate),
            summary.headSHA ?? "-",
            summary.state.rawValue,
            summary.isDraft ? "draft" : "ready",
            scopes,
        ].joined(separator: "|")
    }

    /// Check names that have an unresolved CI attention item (their last terminal status was a failure).
    static func unresolvedFailingCheckNames(snapshot: ChangeRequestSnapshot, existing: [AttentionItem]) -> Set<String> {
        let unresolved = Set(existing.filter { $0.reason == .ciFailed && $0.disposition != .resolved }.map(\.dedupeKey))
        guard !unresolved.isEmpty else { return [] }
        return Set(snapshot.checks.map(\.name).filter {
            unresolved.contains(AttentionItem.dedupeKey(changeRequest: snapshot.key, checkName: $0))
        })
    }

    /// Hydrates with at most `limit` concurrent calls. Per-change-request failures (`isPerChangeRequestFailure`) are
    /// returned as failures; account-level failures (auth, rate limit, offline, timeout) cancel the rest and are thrown.
    static func hydrate(
        _ summaries: [ChangeRequestSummary], provider: any ReviewProvider, limit: Int,
        previous: [ChangeRequestKey: ChangeRequestSnapshot] = [:],
        onCall: @escaping @Sendable () -> Void = {}
    ) async throws -> [ChangeRequestKey: Result<ChangeRequestSnapshot, ProviderError>] {
        guard !summaries.isEmpty else { return [:] }
        return try await withThrowingTaskGroup(
            of: (ChangeRequestKey, Result<ChangeRequestSnapshot, ProviderError>).self
        ) { group in
            var results: [ChangeRequestKey: Result<ChangeRequestSnapshot, ProviderError>] = [:]
            var pending = summaries[...]
            let width = max(1, limit)
            for _ in 0..<width {
                guard let next = pending.popFirst() else { break }
                group.addTask { try await hydrateOne(next, previous: previous[next.key], provider: provider, onCall: onCall) }
            }
            while let (key, result) = try await group.next() {
                if case .failure(let error) = result, !isPerChangeRequestFailure(error) {
                    group.cancelAll()
                    throw error
                }
                results[key] = result
                if let next = pending.popFirst() {
                    group.addTask { try await hydrateOne(next, previous: previous[next.key], provider: provider, onCall: onCall) }
                }
            }
            return results
        }
    }

    /// `stored` with `ChangeRequestSnapshot.refreshRequestedRef` set on each snapshot (a manual refresh, D80). Only
    /// handed to adapters, never stored.
    static func markedForRefresh(_ stored: [ChangeRequestKey: ChangeRequestSnapshot]) -> [ChangeRequestKey: ChangeRequestSnapshot] {
        stored.mapValues { snapshot in
            var marked = snapshot
            marked.nativeRefs[ChangeRequestSnapshot.refreshRequestedRef] = "1"
            return marked
        }
    }

    /// One incremental hydration: the stored snapshot lets the adapter skip parts that did not change.
    private static func hydrateOne(
        _ summary: ChangeRequestSummary, previous: ChangeRequestSnapshot?, provider: any ReviewProvider,
        onCall: @Sendable () -> Void
    ) async throws -> (ChangeRequestKey, Result<ChangeRequestSnapshot, ProviderError>) {
        onCall()
        do {
            return (summary.key, .success(try await provider.hydrate(summary, previous: previous)))
        } catch {
            guard let classified = ProviderError.classify(error) else { throw CancellationError() }
            return (summary.key, .failure(classified))
        }
    }

    /// Failures that concern one change request only: `not found` / `forbidden` (terminal for that CR) and
    /// provider/server, decoding, invalid-request, conflict and unsupported errors (backed off per CR). Auth, rate
    /// limits, offline and timeouts are account-level.
    static func isPerChangeRequestFailure(_ error: ProviderError) -> Bool {
        switch error {
        case .notFound, .forbidden, .server, .decoding, .invalidRequest, .conflict, .unsupported: true
        case .unauthorized, .rateLimited, .offline, .timeout: false
        }
    }
}
