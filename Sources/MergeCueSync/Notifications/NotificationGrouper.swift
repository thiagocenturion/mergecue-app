import Foundation
import MergeCueCore

/// When notifications may be delivered at all.
public struct NotificationPolicy: Sendable, Hashable {
    public var pausedUntil: Date?
    public var quietHours: QuietHours?
    /// Per-category switches, applied per attention reason / informational event by `NotificationGrouper`.
    public var preferences: NotificationPreferences

    public init(pausedUntil: Date? = nil, quietHours: QuietHours? = nil, preferences: NotificationPreferences = .allEnabled) {
        self.pausedUntil = pausedUntil
        self.quietHours = quietHours
        self.preferences = preferences
    }

    /// False while paused or inside quiet hours.
    public func allowsDelivery(at now: Date) -> Bool {
        if let pausedUntil, now < pausedUntil { return false }
        if let quietHours, quietHours.contains(now) { return false }
        return true
    }
}

/// Groups one cycle's committed changes into **one** semantic notification per change request.
///
/// A change request is notified when at least one *newly inserted*, non-baseline event not authored by the user
/// fed an attention item that ends up actionable (not resolved, not dismissed, not in an active snooze), or when
/// such an event has an informational type (default: approval) on the user's own change request, or the user's own
/// change request was merged or closed (`ownFinished`, D81), or it is the merge of a change request the user
/// reviewed (`reviewedMerged`, opt-in; D53). Everything else
/// (own replies, green re-runs, CI recoveries, baseline) stays silent. Items and informational events whose
/// `NotificationCategory` the owner switched off (`preferences`) never notify — the items themselves are unchanged.
///
/// The words follow `NotificationText` (D133): the most important thing leads, the rest is one "Also" line.
/// `repositories` is every repository the owner follows; with only one, its name is left out.
public enum NotificationGrouper {
    public static func group(
        newEvents: [ChangeEvent],
        attentionUpserts: [AttentionItem],
        existing: [String: AttentionItem],
        snapshots: [ChangeRequestKey: ChangeRequestSnapshot],
        account: Account,
        informationalTypes: Set<ChangeEventType> = [.approval],
        preferences: NotificationPreferences = .allEnabled,
        repositories: Set<FollowedRepository> = [],
        now: Date
    ) -> [GroupedNotification] {
        let candidates = newEvents.filter { !$0.isBaseline && !$0.isFromCurrentUser && $0.account == account.id }
        guard !candidates.isEmpty else { return [] }
        let candidateIDs = Set(candidates.map(\.id))

        var order: [ChangeRequestKey] = []
        for event in candidates where !order.contains(event.changeRequest) { order.append(event.changeRequest) }

        return order.compactMap { key -> GroupedNotification? in
            let items = attentionUpserts.filter { item in
                item.changeRequest == key
                    && item.eventIDs.contains(where: candidateIDs.contains)
                    && isNotifiable(item, stored: existing[item.dedupeKey], now: now)
                    && preferences.allows(item.reason)
            }
            .sorted { ($0.priority, $0.updatedAt) > ($1.priority, $1.updatedAt) }
            let snapshot = snapshots[key]
            let isMine = snapshot.map { AttentionDeriver.isAuthoredByUser($0, userID: account.id.remoteUserID) } ?? false
            // Events of items the owner switched off must not resurface as "informational".
            let switchedOff = attentionUpserts.filter { $0.changeRequest == key && !preferences.allows($0.reason) }
            let itemEventIDs = Set((items + switchedOff).flatMap(\.eventIDs))
            let reviewed = !isMine && snapshot?.viewerReview?.verdict != nil
            let informational = candidates.filter {
                guard $0.changeRequest == key, !itemEventIDs.contains($0.id) else { return false }
                if isMine, $0.type == .merged || $0.type == .closedWithoutMerge { return preferences.isEnabled(.ownFinished) }
                if isMine { return informationalTypes.contains($0.type) && preferences.allows(informationalEvent: $0.type) }
                return reviewed && $0.type == .merged && preferences.isEnabled(.reviewedMerged)
            }
            guard !items.isEmpty || !informational.isEmpty else { return nil }
            let groupEvents = candidates.filter { $0.changeRequest == key }
            return makeNotification(
                key: key, items: items, informational: informational, events: groupEvents, snapshot: snapshot,
                repositories: repositories
            )
        }
    }

    /// Whether an upserted item (merged over `stored`) is something to interrupt the user for.
    static func isNotifiable(_ incoming: AttentionItem, stored: AttentionItem?, now: Date) -> Bool {
        guard incoming.disposition != .resolved else { return false }
        switch stored?.disposition {
        case .dismissed: return false
        case .snoozed(let until): return now >= until
        case nil, .open, .acknowledged, .resolved: return true
        }
    }

    private static func makeNotification(
        key: ChangeRequestKey,
        items: [AttentionItem],
        informational: [ChangeEvent],
        events: [ChangeEvent],
        snapshot: ChangeRequestSnapshot?,
        repositories: Set<FollowedRepository>
    ) -> GroupedNotification {
        let sample = events[0]
        let lead = items.isEmpty ? newsLead(informational) : itemLead(items, events: events, snapshot: snapshot)
        let repository = NotificationText.repositoryLabel(
            FollowedRepository(provider: key.repo.account.kind, fullPath: sample.repoFullPath), among: repositories
        )
        let also = lead.others.isEmpty ? nil : "Also: " + lead.others.joined(separator: ", ")

        var webURL = snapshot?.summary.webURL
        if items.count == 1, let threadKey = items[0].thread, let thread = snapshot?.thread(threadKey) {
            webURL = thread.latestComment?.webURL ?? thread.webURL ?? webURL
        } else if items.count == 1, let checkKey = items[0].check, let url = snapshot?.check(checkKey)?.detailsURL {
            webURL = url
        }
        let fingerprint = ([key.id] + events.map(\.id).sorted()).joined(separator: "\n")
        return GroupedNotification(
            id: "ntf_" + ContentDigest.sha256Hex(fingerprint).prefix(24),
            threadIdentifier: key.id,
            title: lead.title,
            subtitle: NotificationText.subtitle(lead.who, repository),
            body: NotificationText.body([lead.detail, snapshot?.summary.title ?? sample.title, also]),
            changeRequest: key,
            attentionItemIDs: items.map(\.id),
            topics: Array(Set(informational.map { "event:" + $0.type.rawValue })).sorted(),
            isUrgent: items.contains { $0.priority >= .high },
            webURL: webURL,
            person: lead.person,
            symbol: lead.person == nil ? lead.symbol : nil
        )
    }

    /// What a notification is about: its most important thing, and the titles of everything else in it.
    private struct Lead {
        var title: String
        /// The people behind it, or the failed checks.
        var who: String?
        var detail: String?
        var person: Person?
        var symbol: NotificationSymbol?
        var others: [String]
    }

    /// `items` are sorted by importance; the ones that share the first one's reason lead together.
    private static func itemLead(_ items: [AttentionItem], events: [ChangeEvent], snapshot: ChangeRequestSnapshot?) -> Lead {
        let reason = items[0].reason
        let leading = items.filter { $0.reason == reason }
        let leadEvents = leading.compactMap { latestEvent(of: $0, in: events) }
        var people = leadEvents.compactMap(\.actor)
        if people.isEmpty, [.reviewRequested, .reapprovalNeeded, .updatedSinceReview].contains(reason), let author = snapshot?.summary.author {
            people = [author]
        }
        var who = NotificationText.names(people)
        var detail = leadEvents.lazy.compactMap(NotificationText.quote).first
        if reason == .ciFailed {
            let checks = leading.compactMap { $0.check.flatMap { snapshot?.check($0) } }
            who = checks.isEmpty ? nil : checks.prefix(2).map(\.name).joined(separator: ", ") + (checks.count > 2 ? " and \(checks.count - 2) more" : "")
            detail = checks.lazy.compactMap(\.summary).first { !$0.isEmpty }.map { EventDeriver.excerpt($0, maxBytes: 120) }
        } else if detail == nil, reason == .changesRequested, let reviewer = people.first {
            // A review without a text of its own: its first comment says what to change.
            detail = events.first { $0.type == .reviewComment && $0.actor?.remoteID == reviewer.remoteID }.flatMap(NotificationText.quote)
        }
        var others: [String] = []
        for other in items.map(\.reason) where other != reason {
            let title = NotificationText.title(for: other, count: items.count { $0.reason == other })
            if !others.contains(title) { others.append(title) }
        }
        return Lead(title: NotificationText.title(for: reason, count: leading.count), who: who, detail: detail,
                    person: people.first, symbol: NotificationText.symbol(for: reason), others: others)
    }

    /// News on a change request with nothing to do: an approval, a merge.
    private static func newsLead(_ informational: [ChangeEvent]) -> Lead {
        // How it ended matters more than an approval on the way there.
        let first = informational.first { $0.type != .approval } ?? informational[0]
        let same = informational.filter { $0.type == first.type }
        let people = same.compactMap(\.actor)
        var others: [String] = []
        for event in informational where event.type != first.type {
            let title = NotificationText.title(for: event.type)
            if !others.contains(title) { others.append(title) }
        }
        return Lead(title: NotificationText.title(for: first.type), who: NotificationText.names(people),
                    detail: same.lazy.compactMap(NotificationText.quote).first, person: people.first,
                    symbol: NotificationText.symbol(for: first.type), others: others)
    }

    private static func latestEvent(of item: AttentionItem, in events: [ChangeEvent]) -> ChangeEvent? {
        events.filter { item.eventIDs.contains($0.id) }.max { $0.occurredAt < $1.occurredAt }
    }
}
