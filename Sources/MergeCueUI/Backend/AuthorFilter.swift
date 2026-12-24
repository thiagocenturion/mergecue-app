import Foundation
import MergeCueCore

/// The author of a pull/merge request, provider-qualified (D67): the same user id on GitHub and on a GitLab
/// instance, or on two GitLab instances, is two people.
public nonisolated struct AuthorKey: Sendable, Hashable, CustomStringConvertible {
    public var kind: ProviderKind
    public var host: String
    public var remoteID: String

    public init(kind: ProviderKind, host: String, remoteID: String) {
        self.kind = kind
        self.host = host.lowercased()
        self.remoteID = remoteID
    }

    /// The author of `snapshot`.
    public init(_ snapshot: ChangeRequestSnapshot) {
        self.init(kind: snapshot.key.account.kind, host: snapshot.key.account.host, remoteID: snapshot.summary.author.remoteID)
    }

    public var description: String { "\(kind.rawValue)@\(host)/\(remoteID)" }
}

/// One avatar of the author filter row: a person who authored at least one pull/merge request in the list. Your own
/// accounts on every provider are one option, "You".
public nonisolated struct AuthorOption: Sendable, Hashable, Identifiable {
    /// The provider identities this avatar stands for: one person, or every account of yours.
    public var keys: Set<AuthorKey>
    public var person: Person
    /// Pull/merge requests of this author in the list (before the author filter).
    public var count: Int
    /// The signed-in user (of any account).
    public var isYou: Bool

    public var id: String { isYou ? "you" : keys.map(\.description).sorted().joined(separator: ",") }

    /// Whether `selection` shows this author.
    public func isSelected(in selection: Set<AuthorKey>) -> Bool { !keys.isDisjoint(with: selection) }

    /// "Mona Lisa @mona · 3 pull requests", "You · 2 pull requests": the tooltip and spoken label.
    public var detail: String {
        let name = isYou ? "You" : person.displayLabel
        let handle = isYou || person.displayName == nil ? "" : " @\(person.username)"
        let noun = keys.allSatisfy { $0.kind == .gitlab } ? "merge request" : "pull request"
        return "\(name)\(handle) · \(count) \(noun)\(count == 1 ? "" : "s")"
    }
}

/// The authors of the lists' pull/merge requests (D67).
public nonisolated enum AuthorOptions {
    /// One option per author of `snapshots` (each counted once per change request), most pull requests first, then by
    /// name.
    public static func make(_ snapshots: [ChangeRequestSnapshot]) -> [AuthorOption] {
        var options: [String: AuthorOption] = [:]
        var seen = Set<String>()
        for snapshot in snapshots where seen.insert(snapshot.id).inserted {
            let key = AuthorKey(snapshot)
            let isYou = snapshot.summary.author.remoteID == snapshot.key.account.remoteUserID
            let slot = isYou ? "you" : key.description
            if options[slot] == nil {
                options[slot] = AuthorOption(keys: [], person: snapshot.summary.author, count: 0, isYou: isYou)
            }
            options[slot]?.keys.insert(key)
            options[slot]?.count += 1
        }
        return options.values.sorted { lhs, rhs in
            if lhs.count != rhs.count { return lhs.count > rhs.count }
            let left = lhs.person.displayLabel.localizedLowercase, right = rhs.person.displayLabel.localizedLowercase
            return left != right ? left < right : lhs.id < rhs.id
        }
    }

    /// The authors of the Inbox's pull/merge requests under every filter but the author one.
    public static func inbox(_ result: InboxResult, state: AppState) -> [AuthorOption] {
        let keys = Set(result.groups.map(\.changeRequest))
        return make(state.changeRequests.filter { keys.contains($0.key) })
    }

    /// The authors of a review queue built without the author filter.
    public static func reviews(_ queue: ReviewQueue) -> [AuthorOption] {
        make(queue.all.map(\.snapshot))
    }
}

extension AppModel {
    /// Authors offered above the Inbox list: those of the pull/merge requests the scope, account and search leave
    /// (D67). The status and repositories of the filter panel don't change them, so the row stays in place (D152).
    public var inboxAuthorOptions: [AuthorOption] {
        if inboxFilter.scope == .reviewing {
            var filter = inboxReviewFilter
            filter.authors = []
            filter.options = []
            return AuthorOptions.reviews(ReviewQueue.run(state: state, filter: filter, now: now, marks: reviewMarks))
        }
        var filter = inboxFilter
        filter.authors = []
        filter.status = .all
        filter.repositories = []
        let (result, _) = ListDerivations.inboxResult(state: state, filter: filter, now: now, showRead: showReadInInbox)
        return AuthorOptions.inbox(result, state: state)
    }

    /// Authors offered on the Reviews screen (D67). The filter panel's options don't change them, so the row stays in
    /// place while filters come and go (D152).
    public var reviewAuthorOptions: [AuthorOption] {
        var filter = reviewFilter
        filter.authors = []
        filter.options = []
        return AuthorOptions.reviews(ReviewQueue.run(state: state, filter: filter, now: now, marks: reviewMarks))
    }
}
