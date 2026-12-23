import Foundation
import MergeCueCore

/// One pull/merge request on the Reviews screen (D53): the snapshot, the user's review state and the lane it is in.
public nonisolated struct ReviewEntry: Sendable, Hashable, Identifiable {
    public var snapshot: ChangeRequestSnapshot
    public var status: ViewerReviewStatus
    /// The lane shown (`status.lane`).
    public var lane: ReviewLane
    /// Open threads where someone answered the user (actionable Inbox thread items).
    public var newReplies: Int
    /// The owner's local mark when it still decides the lane (D68).
    public var mark: ReviewMark?
    public var id: String { snapshot.id }
    /// The author pushed or replied since the user asked for changes or commented (D56): the entry stays in
    /// "Changes requested", sorted first and flagged. A marked entry has no updates since the mark: a push or a new
    /// review request ends the mark.
    public var hasUpdates: Bool {
        mark == nil && lane == .changesRequested && (status.headMovedSinceVerdict || newReplies > 0)
    }
    public var key: ChangeRequestKey { snapshot.key }
}

/// The Reviews screen's lanes after filtering.
public nonisolated struct ReviewQueue: Sendable, Hashable {
    public var toReview: [ReviewEntry] = []
    /// Marked "AI is reviewing it" by the owner (D68).
    public var aiReviewing: [ReviewEntry] = []
    public var changesRequested: [ReviewEntry] = []
    public var approved: [ReviewEntry] = []

    /// The lanes in display order.
    public static let lanes: [ReviewLane] = [.toReview, .aiReviewing, .changesRequested, .approved]

    public var all: [ReviewEntry] { toReview + aiReviewing + changesRequested + approved }
    public var isEmpty: Bool { toReview.isEmpty && aiReviewing.isEmpty && changesRequested.isEmpty && approved.isEmpty }
    /// Entries that need the user: everything to review plus author updates on their requested changes.
    public var needsYouCount: Int { toReview.count + changesRequested.filter(\.hasUpdates).count }

    public func entries(_ lane: ReviewLane) -> [ReviewEntry] {
        switch lane {
        case .toReview: toReview
        case .aiReviewing: aiReviewing
        case .changesRequested: changesRequested
        case .approved: approved
        case .closed: []
        }
    }

    /// Open change requests of others the user reviews, sorted into lanes. "To review" puts lost approvals first;
    /// "Changes requested" puts author updates first; then the latest activity first. "AI reviewing" lists the
    /// longest-running review first. `marks` are the owner's local review marks (D68): one that still applies moves
    /// its entry to the marked lane.
    public static func run(state: AppState, filter: ChangeRequestFilter, now: Date, marks: [String: ReviewMark] = [:]) -> ReviewQueue {
        let actionable = state.attention.filter { $0.isActionable(now: now) && $0.thread != nil }
        var replies: [String: Int] = [:]
        for item in actionable { replies[item.changeRequest.id, default: 0] += 1 }

        let busy = filter.options.isEmpty ? [] : ChangeRequestFilterSubject.activeTaskKeys(state)

        var queue = ReviewQueue()
        for snapshot in state.changeRequests where matches(snapshot, filter: filter) {
            guard var entry = entry(snapshot, replies: replies[snapshot.id] ?? 0) else { continue }
            if let mark = marks[snapshot.id], mark.applies(to: snapshot, status: entry.status) {
                entry.mark = mark
                entry.lane = mark.kind.lane
            }
            let subject = ChangeRequestFilterSubject(snapshot: snapshot, entry: entry, hasActiveTask: busy.contains(snapshot.key))
            guard filter.options.allow(subject, now: now) else { continue }
            switch entry.lane {
            case .toReview: queue.toReview.append(entry)
            case .aiReviewing: queue.aiReviewing.append(entry)
            case .changesRequested: queue.changesRequested.append(entry)
            case .approved: queue.approved.append(entry)
            case .closed: continue
            }
        }
        queue.toReview.sort { lhs, rhs in
            if lhs.status.needsReapproval != rhs.status.needsReapproval { return lhs.status.needsReapproval }
            return (lhs.snapshot.summary.updatedAt, lhs.id) > (rhs.snapshot.summary.updatedAt, rhs.id)
        }
        let latestFirst: (ReviewEntry, ReviewEntry) -> Bool = {
            ($0.snapshot.summary.updatedAt, $0.id) > ($1.snapshot.summary.updatedAt, $1.id)
        }
        queue.changesRequested.sort { lhs, rhs in
            if lhs.hasUpdates != rhs.hasUpdates { return lhs.hasUpdates }
            return latestFirst(lhs, rhs)
        }
        queue.approved.sort(by: latestFirst)
        queue.aiReviewing.sort { ($0.mark?.markedAt ?? .distantPast, $0.id) < ($1.mark?.markedAt ?? .distantPast, $1.id) }
        return queue
    }

    /// The entry of one change request, or nil when it is not one the user reviews.
    public static func entry(_ snapshot: ChangeRequestSnapshot, replies: Int) -> ReviewEntry? {
        guard let status = ViewerReview.status(of: snapshot, userID: snapshot.key.account.remoteUserID) else { return nil }
        return ReviewEntry(snapshot: snapshot, status: status, lane: status.lane, newReplies: replies)
    }

    static func matches(_ snapshot: ChangeRequestSnapshot, filter: ChangeRequestFilter) -> Bool {
        let summary = snapshot.summary
        guard summary.state == .open else { return false }
        if let account = filter.account, snapshot.key.account != account { return false }
        if !filter.authors.isEmpty, !filter.authors.contains(AuthorKey(snapshot)) { return false }
        let query = filter.searchText.trimmingCharacters(in: .whitespaces).lowercased()
        guard !query.isEmpty else { return true }
        let number = query.hasPrefix("#") || query.hasPrefix("!") ? String(query.dropFirst()) : query
        return summary.title.lowercased().contains(query)
            || summary.repository.fullPath.lowercased().contains(query)
            || summary.sourceBranch.lowercased().contains(query)
            || summary.author.username.lowercased().contains(query)
            || (summary.author.displayName ?? "").lowercased().contains(query)
            || String(summary.key.number) == number
    }
}

/// Copy for a review entry: the status chip and its tone.
public nonisolated enum ReviewText {
    /// "Re-approval needed", "2 new commits", "Review requested", "Asked for changes", "Approved by you", …
    public static func chip(_ entry: ReviewEntry, now: Date = Date()) -> (text: String, symbol: String, tone: Tone) {
        if let mark = entry.mark {
            switch mark.kind {
            case .aiReviewing: return (mark.chipText(now: now), mark.kind.symbol, .progress)
            case .commented: return (mark.chipText(now: now), mark.kind.symbol, .neutral)
            case .approved: return (mark.chipText(now: now), mark.kind.symbol, .success)
            }
        }
        let status = entry.status
        if status.needsReapproval { return ("Re-approval needed", "arrow.counterclockwise", .attention) }
        if status.isRequested { return ("Review requested", "eye", .progress) }
        if entry.hasUpdates, status.headMovedSinceVerdict { return (updates(status), "arrow.triangle.2.circlepath", .progress) }
        if entry.hasUpdates, entry.newReplies > 0 {
            return (entry.newReplies == 1 ? "1 new reply" : "\(entry.newReplies) new replies", "arrowshape.turn.up.left", .progress)
        }
        switch status.verdict {
        case .approved?: return ("Approved by you", "checkmark.seal", .success)
        case .changesRequested?: return ("Asked for changes", "exclamationmark.bubble", .attention)
        default: return ("You commented", "bubble.left", .neutral)
        }
    }

    /// Secondary note: what changed since the verdict on approved PRs ("1 new commit since your approval").
    public static func note(_ entry: ReviewEntry) -> String? {
        guard entry.mark == nil, entry.lane == .approved, entry.status.headMovedSinceVerdict else { return nil }
        return updates(entry.status) + " since your approval"
    }

    static func updates(_ status: ViewerReviewStatus) -> String {
        if status.rebasedSinceVerdict { return "Rebased" }
        guard let count = status.commitsSinceVerdict, count > 0 else { return "New commits" }
        return count == 1 ? "1 new commit" : "\(count) new commits"
    }

    /// One line for the popover summary: "3 to review · 1 AI reviewing · 2 changes requested · 4 approved" (the AI
    /// part only while something is marked).
    public static func summaryLine(_ queue: ReviewQueue) -> String {
        let ai = queue.aiReviewing.isEmpty ? "" : " · \(queue.aiReviewing.count) AI reviewing"
        return "\(queue.toReview.count) to review\(ai) · \(queue.changesRequested.count) changes requested · \(queue.approved.count) approved"
    }
}

extension AppModel {
    /// The Reviews screen's lanes with the current filters (D53).
    public var reviewQueue: ReviewQueue {
        ReviewQueue.run(state: state, filter: reviewFilter, now: now, marks: reviewMarks)
    }

    /// The review lanes under the Inbox's account, repository and search filters (the Inbox's Reviews filter, D56).
    public var inboxReviewQueue: ReviewQueue {
        ReviewQueue.run(state: state, filter: inboxReviewFilter, now: now, marks: reviewMarks)
    }

    /// Every review lane, unfiltered (the popover).
    public var allReviewQueue: ReviewQueue {
        ReviewQueue.run(state: state, filter: ChangeRequestFilter(), now: now, marks: reviewMarks)
    }

    /// The number beside Reviews in the side menu and the popover: everything waiting, whatever the screen filters.
    var reviewsNeedingYouCount: Int { allReviewQueue.needsYouCount }

    /// The Inbox's filters as the review queue's (account, search, authors and repositories).
    var inboxReviewFilter: ChangeRequestFilter {
        ChangeRequestFilter(account: inboxFilter.account, searchText: inboxFilter.searchText, authors: inboxFilter.authors,
                            options: Set(inboxFilter.repositories.map { .repository($0) }))
    }
}
