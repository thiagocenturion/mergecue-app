import Foundation
import MergeCueCore

// Local review marks (D68): the owner says what they did on a pull/merge request they review ("AI is reviewing it",
// "I commented", "I approved it") so its card moves lane at once, before a sync shows it. Nothing is sent to the
// provider. The provider wins: a mark stops applying as soon as a sync shows something newer than it (the owner's
// review, a different verdict, a new review request, new commits) or the change request closes.

/// What the owner marked.
public nonisolated enum ReviewMarkKind: String, Codable, Sendable, Hashable, CaseIterable, Identifiable {
    case aiReviewing = "ai_reviewing"
    case commented
    case approved

    public var id: String { rawValue }

    /// The lane a marked entry shows in.
    public var lane: ReviewLane {
        switch self {
        case .aiReviewing: .aiReviewing
        case .commented: .changesRequested
        case .approved: .approved
        }
    }

    /// Menu item: "AI is reviewing it".
    public var menuTitle: String {
        switch self {
        case .aiReviewing: "AI is reviewing it"
        case .commented: "I commented or asked for changes"
        case .approved: "I approved it"
        }
    }

    public var symbol: String {
        switch self {
        case .aiReviewing: "sparkles"
        case .commented: "text.bubble"
        case .approved: "checkmark.seal"
        }
    }
}

/// One mark, with what the provider showed when it was set (to tell when a sync brings something newer).
public nonisolated struct ReviewMark: Codable, Sendable, Hashable {
    public var kind: ReviewMarkKind
    public var markedAt: Date
    /// Head commit when marked.
    public var headSHA: String?
    /// The owner's verdict as the provider showed it when marked.
    public var remoteVerdict: ReviewState?
    /// A review was requested from the owner when marked.
    public var wasRequested: Bool

    public init(kind: ReviewMarkKind, markedAt: Date, headSHA: String?, remoteVerdict: ReviewState?, wasRequested: Bool) {
        self.kind = kind
        self.markedAt = markedAt
        self.headSHA = headSHA
        self.remoteVerdict = remoteVerdict
        self.wasRequested = wasRequested
    }

    /// A mark of `kind` on `snapshot` as it is now.
    public init(kind: ReviewMarkKind, snapshot: ChangeRequestSnapshot, status: ViewerReviewStatus, now: Date) {
        self.init(kind: kind, markedAt: now, headSHA: snapshot.summary.headSHA, remoteVerdict: status.verdict,
                  wasRequested: status.isRequested)
    }

    /// Whether the mark still decides the lane. False once the change request is not open, the head moved, the
    /// owner's verdict changed, a review was requested again, or the owner submitted a review after marking.
    public func applies(to snapshot: ChangeRequestSnapshot, status: ViewerReviewStatus) -> Bool {
        guard snapshot.summary.state == .open else { return false }
        if let headSHA, let head = snapshot.summary.headSHA, head != headSHA { return false }
        if status.verdict != remoteVerdict { return false }
        if status.isRequested, !wasRequested { return false }
        let me = snapshot.key.account.remoteUserID
        return !snapshot.reviews.contains { $0.author.remoteID == me && ($0.submittedAt ?? .distantPast) > markedAt }
    }

    /// Chip text: "AI reviewing · 12 min", "You commented (marked)", "Approved by you (marked)".
    public func chipText(now: Date) -> String {
        switch kind {
        case .aiReviewing: "AI reviewing · \(Self.elapsed(since: markedAt, now: now))"
        case .commented: "You commented (marked)"
        case .approved: "Approved by you (marked)"
        }
    }

    /// "just now", "12 min", "2 h 5 min", "3 d".
    static func elapsed(since start: Date, now: Date) -> String {
        let minutes = max(0, Int(now.timeIntervalSince(start) / 60))
        if minutes < 1 { return "just now" }
        if minutes < 60 { return "\(minutes) min" }
        let hours = minutes / 60
        if hours < 24 { return minutes % 60 == 0 ? "\(hours) h" : "\(hours) h \(minutes % 60) min" }
        return "\(hours / 24) d"
    }
}

extension UIPreferenceKeys {
    /// JSON `{changeRequestID: ReviewMark}` of local review marks (D68).
    public static let reviewMarks = "MergeCueReviewMarks"
}

extension AppModel {
    /// The mark that still decides `key`'s lane, if any.
    public func reviewMark(for key: ChangeRequestKey) -> ReviewMark? {
        guard let mark = reviewMarks[key.id], let snapshot = snapshot(key),
              let status = ViewerReview.status(of: snapshot, userID: key.account.remoteUserID),
              mark.applies(to: snapshot, status: status) else { return nil }
        return mark
    }

    /// Whether `key` takes review marks: an open pull/merge request someone else authored that MergeCue tracks.
    public func showsReviewMarks(_ key: ChangeRequestKey) -> Bool {
        guard let snapshot = snapshot(key) else { return false }
        return ReviewQueue.entry(snapshot, replies: 0) != nil && snapshot.summary.state == .open
    }

    /// Marks `key` (nil clears its mark). Local only: the next sync that shows something newer replaces it.
    public func setReviewMark(_ kind: ReviewMarkKind?, for key: ChangeRequestKey) {
        guard let kind else {
            reviewMarks[key.id] = nil
            return
        }
        guard let snapshot = snapshot(key),
              let status = ViewerReview.status(of: snapshot, userID: key.account.remoteUserID) else { return }
        reviewMarks[key.id] = ReviewMark(kind: kind, snapshot: snapshot, status: status, now: environment.now())
    }

    /// "Review with AI" was copied or opened for `key`: its card moves to "AI reviewing".
    public func markReviewStarted(_ key: ChangeRequestKey) {
        guard showsReviewMarks(key) else { return }
        setReviewMark(.aiReviewing, for: key)
    }

    /// Drops marks the provider has overtaken and marks of change requests MergeCue no longer has (after a load).
    func pruneReviewMarks() {
        guard !reviewMarks.isEmpty, !state.changeRequests.isEmpty else { return }
        let kept = reviewMarks.filter { id, mark in
            guard let snapshot = state.changeRequests.first(where: { $0.id == id }),
                  let status = ViewerReview.status(of: snapshot, userID: snapshot.key.account.remoteUserID) else { return false }
            return mark.applies(to: snapshot, status: status)
        }
        if kept != reviewMarks { reviewMarks = kept }
    }

    static func loadReviewMarks(_ preferences: PreferenceStore) -> [String: ReviewMark] {
        guard let stored = preferences.load(UIPreferenceKeys.reviewMarks)?.data(using: .utf8) else { return [:] }
        return (try? JSONDecoder().decode([String: ReviewMark].self, from: stored)) ?? [:]
    }

    func saveReviewMarks() {
        let encoded = (try? JSONEncoder().encode(reviewMarks)).flatMap { String(data: $0, encoding: .utf8) }
        environment.preferences.save(UIPreferenceKeys.reviewMarks, reviewMarks.isEmpty ? nil : encoded)
    }
}
