import Foundation

/// What a notification is about, as the owner switches it on or off in Settings ▸ Notifications ("Notify me about").
///
/// Categories only decide whether an **alert** is delivered. Attention items, events, rules and tasks are derived
/// exactly the same way whatever the preferences say.
public enum NotificationCategory: String, Codable, Sendable, CaseIterable {
    /// Blocking review comments, requested changes, code suggestions, replies in threads you take part in and merge
    /// conflicts.
    case reviewComments = "review_comments"
    /// Failed CI checks / pipelines.
    case ciFailures = "ci_failures"
    /// Review comments that ask you something.
    case reviewerQuestions = "reviewer_questions"
    /// Someone requested your review.
    case reviewRequests = "review_requests"
    /// Approvals and "ready to merge" on your own PRs/MRs.
    case approvals
    /// Your own PR/MR was merged or closed without merge (D81).
    case ownFinished = "own_finished"
    /// An agent submitted a result that is ready for your review.
    case agentResults = "agent_results"
    /// Your approval was reset by new commits, or new commits arrived after you commented or requested changes (D53).
    case reviewUpdates = "review_updates"
    /// A pull/merge request you reviewed was merged (off by default, D53).
    case reviewedMerged = "reviewed_merged"

    /// Whether the category is on until the owner switches it off. Opt-in categories are stored in
    /// `NotificationPreferences.enabled` instead.
    public var isOnByDefault: Bool {
        self != .reviewedMerged
    }

    /// The category of an attention reason.
    public init(reason: AttentionReason) {
        switch reason {
        case .reviewComment, .changesRequested, .codeSuggestion, .reply, .mergeConflict: self = .reviewComments
        case .reviewerQuestion: self = .reviewerQuestions
        case .ciFailed: self = .ciFailures
        case .reviewRequested: self = .reviewRequests
        case .readyToMerge: self = .approvals
        case .reapprovalNeeded, .updatedSinceReview: self = .reviewUpdates
        }
    }

    /// The category of an informational event (one that notifies without an attention item), if any.
    public init?(informationalEvent type: ChangeEventType) {
        switch type {
        case .approval, .readyToMerge: self = .approvals
        case .reviewComment, .changeRequested, .reply: self = .reviewComments
        case .ciFailed: self = .ciFailures
        case .reviewRequested: self = .reviewRequests
        case .approvalReset: self = .reviewUpdates
        case .merged: self = .reviewedMerged
        case .ciRecovered, .closedWithoutMerge, .headChanged, .threadResolved: return nil
        }
    }

    /// Settings label.
    public var displayName: String {
        switch self {
        case .reviewComments: "Blocking review comments, replies and requested changes"
        case .ciFailures: "Failed CI checks on my PRs/MRs"
        case .reviewerQuestions: "Reviewer questions"
        case .reviewRequests: "Review requests"
        case .approvals: "Approvals and ready to merge on my PRs/MRs"
        case .ownFinished: "My PRs/MRs get merged or closed"
        case .agentResults: "Agent results ready for review"
        case .reviewUpdates: "Re-approval needed and new commits on PRs/MRs I review"
        case .reviewedMerged: "PRs/MRs I reviewed get merged"
        }
    }
}

/// The owner's per-category notification switches (persisted by the engine, honoured by Sync's
/// `NotificationGrouper` and by the engine's agent-result notification). Categories are on by default and only the
/// switched-off ones are stored, so categories added later start enabled; opt-in categories
/// (`NotificationCategory.isOnByDefault == false`) are stored in `enabled` once switched on.
public struct NotificationPreferences: Codable, Sendable, Hashable {
    /// On-by-default categories the owner switched off.
    public var disabled: Set<NotificationCategory>
    /// Opt-in categories the owner switched on.
    public var enabled: Set<NotificationCategory>

    public init(disabled: Set<NotificationCategory> = [], enabled: Set<NotificationCategory> = []) {
        self.disabled = disabled
        self.enabled = enabled
    }

    /// The defaults: every on-by-default category on, opt-in categories off.
    public static let allEnabled = NotificationPreferences()

    public func isEnabled(_ category: NotificationCategory) -> Bool {
        category.isOnByDefault ? !disabled.contains(category) : enabled.contains(category)
    }

    /// Whether an attention item with `reason` may raise an alert.
    public func allows(_ reason: AttentionReason) -> Bool {
        isEnabled(NotificationCategory(reason: reason))
    }

    /// Whether an informational event (no attention item) may raise an alert. Events without a category are allowed.
    public func allows(informationalEvent type: ChangeEventType) -> Bool {
        NotificationCategory(informationalEvent: type).map(isEnabled) ?? true
    }

    public mutating func set(_ category: NotificationCategory, enabled isOn: Bool) {
        if category.isOnByDefault {
            if isOn { disabled.remove(category) } else { disabled.insert(category) }
        } else {
            if isOn { enabled.insert(category) } else { enabled.remove(category) }
        }
    }

    public func setting(_ category: NotificationCategory, enabled: Bool) -> NotificationPreferences {
        var copy = self
        copy.set(category, enabled: enabled)
        return copy
    }

    // Sorted array encoding (stable bytes, D17); unknown categories from a newer build are ignored.
    // `enabled` is written only when non-empty, so preferences without opt-ins keep their earlier bytes.
    private enum CodingKeys: String, CodingKey { case disabled, enabled }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let raw = try container.decodeIfPresent([String].self, forKey: .disabled) ?? []
        disabled = Set(raw.compactMap(NotificationCategory.init(rawValue:)))
        let rawEnabled = try container.decodeIfPresent([String].self, forKey: .enabled) ?? []
        enabled = Set(rawEnabled.compactMap(NotificationCategory.init(rawValue:)))
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(disabled.map(\.rawValue).sorted(), forKey: .disabled)
        if !enabled.isEmpty { try container.encode(enabled.map(\.rawValue).sorted(), forKey: .enabled) }
    }
}
