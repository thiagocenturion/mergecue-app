import Foundation
import MergeCueCore

/// How long the owner's merged and closed pull requests stay in "Recently merged and closed" on the board (D81).
public nonisolated enum FinishedWindow: String, Codable, Sendable, Hashable, CaseIterable, Identifiable {
    case oneDay = "1d"
    case threeDays = "3d"
    case week = "7d"
    case month = "30d"

    public var id: String { rawValue }

    public var interval: TimeInterval {
        switch self {
        case .oneDay: 86_400
        case .threeDays: 3 * 86_400
        case .week: 7 * 86_400
        case .month: 30 * 86_400
        }
    }

    public var title: String {
        switch self {
        case .oneDay: "1 day"
        case .threeDays: "3 days"
        case .week: "7 days"
        case .month: "30 days"
        }
    }
}

/// The owner's choices about merged and closed pull requests (D81), stored on this Mac only and sent nowhere:
/// what they archived, what they keep on the board past the window, and the window itself.
///
/// Archiving is a local view choice. Merged and closed pull requests are never read from the provider again
/// (Sync keeps them as they were when they finished), archived or not, so none of this costs API requests.
public nonisolated struct FinishedPullRequests: Codable, Sendable, Hashable {
    public var window: FinishedWindow = .week
    /// Archived pull requests by change request id, with when they were archived.
    public var archived: [String: Date] = [:]
    /// Pull requests kept in "Recently merged and closed" past the window.
    public var kept: Set<String> = []

    public init(window: FinishedWindow = .week, archived: [String: Date] = [:], kept: Set<String> = []) {
        self.window = window
        self.archived = archived
        self.kept = kept
    }

    /// Whether a merged or closed pull request goes to "Archived" instead of "Recently merged and closed": the owner
    /// archived it, or it finished longer ago than the window and is neither kept nor in one of the owner's groups.
    /// Open pull requests are never hidden.
    public func isHidden(_ snapshot: ChangeRequestSnapshot, inGroup: Bool, now: Date) -> Bool {
        guard snapshot.summary.state != .open else { return false }
        if archived[snapshot.id] != nil { return true }
        if kept.contains(snapshot.id) || inGroup { return false }
        return now.timeIntervalSince(snapshot.summary.updatedAt) > window.interval
    }

    public mutating func archive(_ ids: [String], now: Date) {
        for id in ids {
            archived[id] = now
            kept.remove(id)
        }
    }

    /// Back to "Recently merged and closed"; one that finished before the window is kept there.
    public mutating func restore(_ snapshot: ChangeRequestSnapshot, now: Date) {
        archived[snapshot.id] = nil
        if now.timeIntervalSince(snapshot.summary.updatedAt) > window.interval { kept.insert(snapshot.id) }
    }

    /// Forgets choices about pull requests that are open again (reopened) or no longer stored.
    public func pruned(finishedIDs: Set<String>) -> FinishedPullRequests {
        var copy = self
        copy.archived = archived.filter { finishedIDs.contains($0.key) }
        copy.kept = kept.filter(finishedIDs.contains)
        return copy
    }

    private enum CodingKeys: String, CodingKey { case window, archived, kept }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        window = (try? container.decodeIfPresent(FinishedWindow.self, forKey: .window)) ?? .week
        archived = (try? container.decodeIfPresent([String: Date].self, forKey: .archived)) ?? [:]
        kept = (try? container.decodeIfPresent(Set<String>.self, forKey: .kept)) ?? []
    }
}

extension UIPreferenceKeys {
    /// JSON `FinishedPullRequests`: archived and kept pull requests and the board's window (D81).
    public static let finishedPullRequests = "MergeCueFinishedPullRequests"
}

extension AppModel {
    /// Board section ids of the finished pull requests (D81). "closed" is the id the earlier "Merged and closed"
    /// section had, so saved arrangements keep its place.
    static let recentFinishedSectionID = "closed"
    static let archivedSectionID = "archived"

    /// Whether `snapshot` is in the board's "Archived" section rather than shown.
    public func isFinishedHidden(_ snapshot: ChangeRequestSnapshot) -> Bool {
        let inGroup = boardLayout(.pullRequests).groupID(of: snapshot.id) != nil
        return finishedPullRequests.isHidden(snapshot, inGroup: inGroup, now: now)
    }

    public func archivePullRequests(_ ids: [String]) {
        guard !ids.isEmpty else { return }
        finishedPullRequests.archive(ids, now: environment.now())
        showBanner(.success, ids.count == 1 ? "Archived. Turn on Archived to see it again." : "Archived \(ids.count) pull requests")
    }

    public func restorePullRequest(_ key: ChangeRequestKey) {
        guard let snapshot = snapshot(key) else { return }
        finishedPullRequests.restore(snapshot, now: environment.now())
    }

    public func setPullRequestKept(_ key: ChangeRequestKey, _ isKept: Bool) {
        if isKept { finishedPullRequests.kept.insert(key.id) } else { finishedPullRequests.kept.remove(key.id) }
    }

    public func setFinishedWindow(_ window: FinishedWindow) {
        finishedPullRequests.window = window
    }

    /// Drops choices about pull requests that are open again or gone (after a load).
    func pruneFinishedPullRequests() {
        guard !state.changeRequests.isEmpty, !finishedPullRequests.archived.isEmpty || !finishedPullRequests.kept.isEmpty
        else { return }
        let finished = Set(state.changeRequests.filter { $0.summary.state != .open }.map(\.id))
        let pruned = finishedPullRequests.pruned(finishedIDs: finished)
        if pruned != finishedPullRequests { finishedPullRequests = pruned }
    }

    static func loadFinishedPullRequests(_ preferences: PreferenceStore) -> FinishedPullRequests {
        guard let stored = preferences.load(UIPreferenceKeys.finishedPullRequests)?.data(using: .utf8) else { return FinishedPullRequests() }
        return (try? JSONDecoder().decode(FinishedPullRequests.self, from: stored)) ?? FinishedPullRequests()
    }

    func saveFinishedPullRequests() {
        let value = finishedPullRequests
        let encoded = value == FinishedPullRequests() ? nil : (try? JSONEncoder().encode(value)).flatMap { String(data: $0, encoding: .utf8) }
        environment.preferences.save(UIPreferenceKeys.finishedPullRequests, encoded)
    }
}
