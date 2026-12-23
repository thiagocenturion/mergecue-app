import Foundation
import MergeCueCore

// What the filter button of Reviews and Pull requests offers (D152). Options of one group widen the list (CI failed or
// running), different groups narrow it (CI failed and approved by you).

/// The user's own review of someone's pull/merge request. The titles are the ones the cards show.
public nonisolated enum ReviewFilterOption: String, Sendable, Hashable, CaseIterable {
    case requested, reapproval, updated, askedForChanges, approved, commented
}

/// Where the pull/merge request stands, whoever reviewed it.
public nonisolated enum StatusFilterOption: String, Sendable, Hashable, CaseIterable {
    case readyToMerge, approved, waitingForApproval, changesRequested, draft, merged, closed
}

/// Conditions that hold at the same time: picking two shows what meets both.
public nonisolated enum ConditionFilterOption: String, Sendable, Hashable, CaseIterable {
    case unresolvedComments, mergeConflicts, activeTask, quiet

    /// Days without activity before a pull request counts as quiet.
    public static let quietDays = 7
}

/// Changed lines, added and removed.
public nonisolated enum SizeFilterOption: String, Sendable, Hashable, CaseIterable {
    case small, medium, large

    public init(changedLines: Int) {
        self = changedLines <= 100 ? .small : changedLines <= 500 ? .medium : .large
    }
}

public nonisolated enum ChangeRequestFilterGroup: Int, Sendable, Hashable, CaseIterable, Comparable {
    case review, status, checks, condition, size, repository

    public var title: String {
        switch self {
        case .review: "Your review"
        case .status: "Status"
        case .checks: "CI"
        case .condition: "Only with"
        case .size: "Changed lines"
        case .repository: "Repository"
        }
    }

    /// Every picked option must hold, instead of any of them.
    var needsAll: Bool { self == .condition }

    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
}

/// One option of the filter panel.
public nonisolated enum ChangeRequestFilterOption: Sendable, Hashable {
    case review(ReviewFilterOption)
    case status(StatusFilterOption)
    case checks(AggregateCheckState)
    case condition(ConditionFilterOption)
    case size(SizeFilterOption)
    case repository(RepoKey)

    public var group: ChangeRequestFilterGroup {
        switch self {
        case .review: .review
        case .status: .status
        case .checks: .checks
        case .condition: .condition
        case .size: .size
        case .repository: .repository
        }
    }

    /// The fixed options of `group` in the order shown; repositories come from the data.
    public static func fixed(_ group: ChangeRequestFilterGroup) -> [ChangeRequestFilterOption] {
        switch group {
        case .review: ReviewFilterOption.allCases.map { .review($0) }
        case .status: StatusFilterOption.allCases.map { .status($0) }
        case .checks: [AggregateCheckState.failing, .pending, .passing, .none].map { .checks($0) }
        case .condition: ConditionFilterOption.allCases.map { .condition($0) }
        case .size: SizeFilterOption.allCases.map { .size($0) }
        case .repository: []
        }
    }

    /// Label of the option and of its chip; it reads on its own, without the group's title.
    public var title: String {
        switch self {
        case .review(let option):
            switch option {
            case .requested: "Review requested"
            case .reapproval: "Re-approval needed"
            case .updated: "New since your review"
            case .askedForChanges: "You asked for changes"
            case .approved: "Approved by you"
            case .commented: "You commented"
            }
        case .status(let option):
            switch option {
            case .readyToMerge: "Ready to merge"
            case .approved: "Approved"
            case .waitingForApproval: "Waiting for approval"
            case .changesRequested: "Changes requested"
            case .draft: "Draft"
            case .merged: "Merged"
            case .closed: "Closed"
            }
        case .checks(let state):
            switch state {
            case .failing: "CI failed"
            case .pending: "CI running"
            case .passing: "CI passed"
            case .none: "No CI"
            }
        case .condition(let option):
            switch option {
            case .unresolvedComments: "Unresolved comments"
            case .mergeConflicts: "Merge conflicts"
            case .activeTask: "Agent task"
            case .quiet: "Quiet for a week"
            }
        case .size(let option):
            switch option {
            case .small: "Up to 100 lines"
            case .medium: "101 to 500 lines"
            case .large: "Over 500 lines"
            }
        case .repository(let repo): repo.kind.displayName
        }
    }

    public var symbol: String? {
        switch self {
        case .review(let option):
            switch option {
            case .requested: "eye"
            case .reapproval: "arrow.counterclockwise"
            case .updated: "arrow.triangle.2.circlepath"
            case .askedForChanges: "exclamationmark.bubble"
            case .approved: "checkmark.seal"
            case .commented: "bubble.left"
            }
        case .status(let option):
            switch option {
            case .readyToMerge: "arrow.triangle.merge"
            case .approved: "checkmark.circle"
            case .waitingForApproval: "hourglass"
            case .changesRequested: "exclamationmark.bubble"
            case .draft: "pencil"
            case .merged: "checkmark"
            case .closed: "xmark"
            }
        case .checks(let state):
            switch state {
            case .failing: "xmark.octagon"
            case .pending: "clock"
            case .passing: "checkmark.circle"
            case .none: "minus.circle"
            }
        case .condition(let option):
            switch option {
            case .unresolvedComments: "text.bubble"
            case .mergeConflicts: "exclamationmark.triangle"
            case .activeTask: "sparkles"
            case .quiet: "moon.zzz"
            }
        case .size: nil
        case .repository: nil
        }
    }

    /// Position among the options of its group; repositories sort by name where they are listed.
    var order: Int { Self.fixed(group).firstIndex(of: self) ?? 0 }
}

/// What an option is checked against: the pull/merge request, the user's review of it (Reviews only) and whether an
/// agent task is open on it.
public nonisolated struct ChangeRequestFilterSubject: Sendable {
    public var snapshot: ChangeRequestSnapshot
    public var entry: ReviewEntry?
    public var hasActiveTask: Bool

    public init(snapshot: ChangeRequestSnapshot, entry: ReviewEntry? = nil, hasActiveTask: Bool = false) {
        self.snapshot = snapshot
        self.entry = entry
        self.hasActiveTask = hasActiveTask
    }

    /// The change requests with a task that is not finished.
    static func activeTaskKeys(_ state: AppState) -> Set<ChangeRequestKey> {
        Set(state.tasks.lazy.filter { !$0.task.isTerminal }.compactMap(\.task.origin.changeRequest))
    }
}

nonisolated extension ChangeRequestFilterOption {
    public func matches(_ subject: ChangeRequestFilterSubject, now: Date) -> Bool {
        let snapshot = subject.snapshot
        switch self {
        case .review(let option): return subject.entry.map { Self.matches($0, option) } ?? false
        case .status(let option): return Self.matches(snapshot, option)
        case .checks(let state): return snapshot.aggregateCheckState == state
        case .condition(let option):
            switch option {
            case .unresolvedComments: return snapshot.unresolvedThreadCount > 0
            case .mergeConflicts:
                // GitHub and GitLab report conflicts among the reasons that block the merge; Bitbucket does not.
                guard snapshot.summary.state == .open, case .blocked(let reasons) = snapshot.readiness else { return false }
                return reasons.contains { $0.localizedCaseInsensitiveContains("merge conflict") }
            case .activeTask: return subject.hasActiveTask
            case .quiet:
                return snapshot.summary.state == .open
                    && now.timeIntervalSince(snapshot.summary.updatedAt) >= Double(ConditionFilterOption.quietDays) * 86_400
            }
        case .size(let option):
            // Unknown until the provider reports line counts: such a pull request is in no size.
            guard snapshot.changedFiles.contains(where: { $0.additions != nil || $0.deletions != nil }) else { return false }
            let lines = snapshot.changedFiles.reduce(0) { $0 + ($1.additions ?? 0) + ($1.deletions ?? 0) }
            return SizeFilterOption(changedLines: lines) == option
        case .repository(let repo): return snapshot.key.repo == repo
        }
    }

    private static func matches(_ entry: ReviewEntry, _ option: ReviewFilterOption) -> Bool {
        // "I approved it" and "I commented" stand for the review until the next push (D68); "AI is reviewing it" does not.
        let mark = entry.mark?.kind
        let isOpenReview = mark == nil || mark == .aiReviewing
        switch option {
        case .requested: return isOpenReview && entry.status.isRequested && !entry.status.needsReapproval
        case .reapproval: return isOpenReview && entry.status.needsReapproval
        case .updated:
            return entry.hasUpdates || (entry.mark == nil && entry.lane == .approved && entry.status.headMovedSinceVerdict)
        case .askedForChanges: return isOpenReview && entry.status.verdict == .changesRequested
        case .approved: return entry.lane == .approved
        case .commented: return mark == .commented || (isOpenReview && entry.status.verdict == .commented && !entry.status.needsReapproval)
        }
    }

    private static func matches(_ snapshot: ChangeRequestSnapshot, _ option: StatusFilterOption) -> Bool {
        let state = snapshot.summary.state
        if option == .merged { return state == .merged }
        if option == .closed { return state == .closed }
        guard state == .open else { return false }
        let isDraft = snapshot.summary.isDraft
        let wantsChanges = snapshot.reviewers.contains { $0.state == .changesRequested }
        let isApproved = !wantsChanges && !snapshot.approvals.approvedBy.isEmpty && snapshot.approvals.isSatisfied != false
        return switch option {
        case .readyToMerge: !isDraft && snapshot.readiness == .readyToMerge
        case .approved: isApproved
        case .waitingForApproval: !isDraft && !wantsChanges && !isApproved
        case .changesRequested: wantsChanges
        case .draft: isDraft
        case .merged, .closed: false
        }
    }
}

nonisolated extension Set<ChangeRequestFilterOption> {
    /// Whether `subject` passes every group with a picked option. `ignoring` leaves one group out, to count what its
    /// other options would show.
    func allow(_ subject: ChangeRequestFilterSubject, now: Date, ignoring: ChangeRequestFilterGroup? = nil) -> Bool {
        guard !isEmpty else { return true }
        for (group, options) in Dictionary(grouping: self, by: \.group) where group != ignoring {
            let passes = group.needsAll
                ? options.allSatisfy { $0.matches(subject, now: now) }
                : options.contains { $0.matches(subject, now: now) }
            if !passes { return false }
        }
        return true
    }

    /// How many of `subjects` each option would show with the other groups' picks kept.
    func counts(of options: [ChangeRequestFilterOption], in subjects: [ChangeRequestFilterSubject],
                now: Date) -> [ChangeRequestFilterOption: Int] {
        var result: [ChangeRequestFilterOption: Int] = [:]
        for (group, members) in Dictionary(grouping: options, by: \.group) {
            let candidates = subjects.filter { allow($0, now: now, ignoring: group.needsAll ? nil : group) }
            for option in members { result[option] = candidates.lazy.filter { option.matches($0, now: now) }.count }
        }
        return result
    }
}
