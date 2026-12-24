import Foundation

/// The icon of a notification nobody in particular is behind (CI, a merge): a green check, a yellow warning or a red
/// cross (D133).
public enum NotificationSymbol: String, Codable, Sendable, Hashable, CaseIterable {
    case success, warning, failure
}

/// A repository the owner has pull or merge requests in, as notifications need to know it.
public struct FollowedRepository: Sendable, Hashable {
    public var provider: ProviderKind
    public var fullPath: String

    public init(provider: ProviderKind, fullPath: String) {
        self.provider = provider
        self.fullPath = fullPath
    }
}

/// The words of a notification (D133): the title says what happened, the subtitle who did it (and in which repository
/// when the owner follows more than one), the body quotes it and names the change request by its title. Paths and
/// numbers stay out: clicking opens the item.
public enum NotificationText {
    // MARK: Title

    /// "Review requested", or "3 new comments" when `count` items share the reason.
    public static func title(for reason: AttentionReason, count: Int = 1) -> String {
        switch reason {
        case .reviewComment: count > 1 ? "\(count) new comments" : "New comment"
        case .reviewerQuestion: count > 1 ? "\(count) new questions" : "New question"
        case .codeSuggestion: count > 1 ? "\(count) code suggestions" : "Code suggestion"
        case .reply: count > 1 ? "\(count) new replies" : "New reply"
        case .ciFailed: count > 1 ? "\(count) CI checks failed" : "CI failed"
        case .changesRequested, .reviewRequested, .readyToMerge, .mergeConflict, .reapprovalNeeded, .updatedSinceReview:
            reason.displayName
        }
    }

    public static func title(for event: ChangeEventType) -> String {
        switch event {
        case .reviewComment: "New comment"
        case .reply: "New reply"
        case .approval: "Approved"
        case .approvalReset: "Re-approval needed"
        case .changeRequested, .ciFailed, .ciRecovered, .readyToMerge, .merged, .closedWithoutMerge, .reviewRequested,
             .headChanged, .threadResolved:
            event.displayName
        }
    }

    // MARK: Icon

    /// The status icon for news without a person; nil when the app's own icon says enough.
    public static func symbol(for reason: AttentionReason) -> NotificationSymbol? {
        switch reason {
        case .ciFailed: .failure
        case .mergeConflict, .reapprovalNeeded: .warning
        case .readyToMerge: .success
        case .reviewComment, .changesRequested, .reviewerQuestion, .codeSuggestion, .reply, .reviewRequested, .updatedSinceReview: nil
        }
    }

    public static func symbol(for event: ChangeEventType) -> NotificationSymbol? {
        switch event {
        case .ciFailed: .failure
        case .closedWithoutMerge, .approvalReset: .warning
        case .ciRecovered, .approval, .readyToMerge, .merged, .threadResolved: .success
        case .reviewComment, .changeRequested, .reply, .reviewRequested, .headChanged: nil
        }
    }

    // MARK: Subtitle

    /// "Tomás Herrera · checkout-api"; empty parts are left out, and so are invisible and text-direction characters,
    /// which could reorder what the notification appears to say (names and titles come from other people).
    public static func subtitle(_ parts: String?...) -> String {
        parts.compactMap { $0.map(visible) }.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// "Tomás", "Tomás and Mei", "Tomás, Mei and 2 more"; nil for nobody. The same person counts once.
    public static func names(_ people: [Person]) -> String? {
        var seen: Set<String> = []
        let labels = people.filter { seen.insert($0.remoteID).inserted }.map(\.displayLabel)
        switch labels.count {
        case 0: return nil
        case 1: return labels[0]
        case 2: return "\(labels[0]) and \(labels[1])"
        default: return "\(labels[0]), \(labels[1]) and \(labels.count - 2) more"
        }
    }

    /// The repository's name without its owner, or nil when the owner follows no other one (then it says nothing
    /// new). Repositories with the same name keep as much of their path as tells them apart, and the provider's name
    /// when even the path is the same ("payments-api on GitLab").
    public static func repositoryLabel(_ repository: FollowedRepository, among followed: Set<FollowedRepository>) -> String? {
        let path = repository.fullPath.lowercased()
        let others = followed.filter { $0.provider != repository.provider || $0.fullPath.lowercased() != path }
        guard !others.isEmpty else { return nil }
        let twin = others.contains { $0.fullPath.lowercased() == path }
        let otherPaths = others.map { $0.fullPath.lowercased() }.filter { $0 != path }
        let parts = repository.fullPath.split(separator: "/")
        var label = repository.fullPath
        for count in 1..<max(parts.count, 2) {
            let candidate = parts.suffix(count).joined(separator: "/")
            if !otherPaths.contains(where: { $0 == candidate.lowercased() || $0.hasSuffix("/" + candidate.lowercased()) }) {
                label = candidate
                break
            }
        }
        return twin ? "\(label) on \(repository.provider.displayName)" : label
    }

    // MARK: Body

    /// What the person wrote, in quotation marks; nil when the event carries no words. Event summaries read
    /// "<name> commented: <excerpt>", already redacted and shortened.
    public static func quote(_ event: ChangeEvent) -> String? {
        guard let name = event.actor?.displayLabel, event.summary.hasPrefix(name + " ") else { return nil }
        let rest = event.summary.dropFirst(name.count + 1)
        for verb in ["commented", "replied", "approved", "requested changes"] where rest.hasPrefix(verb + ": ") {
            let words = rest.dropFirst(verb.count + 2).trimmingCharacters(in: .whitespaces)
            return words.isEmpty ? nil : "“\(words)”"
        }
        return nil
    }

    /// The lines of a body, without empty or repeated ones and without invisible or text-direction characters.
    public static func body(_ lines: [String?]) -> String {
        var shown: [String] = []
        for line in lines.compactMap({ $0.map(visible) }) where !line.isEmpty && !shown.contains(line) { shown.append(line) }
        return shown.joined(separator: "\n")
    }

    private static func visible(_ text: String) -> String { InvisibleText.sanitized(text).text }
}
