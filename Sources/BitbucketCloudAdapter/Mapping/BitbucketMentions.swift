import Foundation
import MergeCueCore

/// Bitbucket writes mentions as `@{account_id}` in a comment's or description's raw text (D95). The adapter puts the
/// person's name in their place, from people the same responses already name (author, reviewers, participants,
/// commenters) and from Bitbucket's own HTML rendering of that text. No extra request.
enum BitbucketMentions {
    /// Display names by account id of the people a pull request names.
    static func names(pullRequest pr: BBPullRequest) -> [String: String] {
        var accounts: [BBAccount] = [pr.author].compactMap { $0 }
        accounts += pr.reviewers ?? []
        accounts += (pr.participants ?? []).compactMap(\.user)
        return names(accounts)
    }

    /// Display names by account id of the people who wrote `comments`.
    static func names(comments: [BBComment]) -> [String: String] {
        names(comments.compactMap(\.user))
    }

    /// The raw text with known mentions as `@Name` (the text's own HTML names the rest when it can).
    static func resolve(_ text: BBText?, names: [String: String]) -> String {
        guard let raw = text?.raw, raw.contains("@{") else { return text?.raw ?? "" }
        let all = names.merging(ProviderMarkup.mentionNames(inHTML: text?.html), uniquingKeysWith: { first, _ in first })
        return ProviderMarkup.resolvingMentions(raw, names: all)
    }

    private static func names(_ accounts: [BBAccount]) -> [String: String] {
        var names: [String: String] = [:]
        for account in accounts {
            guard let name = account.displayName ?? account.nickname, !name.isEmpty else { continue }
            if let id = account.accountID { names[id] = name }
            if let uuid = account.uuid { names[uuid] = name }
        }
        return names
    }
}
