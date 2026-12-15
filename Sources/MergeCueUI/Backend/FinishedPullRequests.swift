import Foundation
import MergeCueCore
import SwiftUI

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

/// The owner's choices about pull requests on the board (D81, D89), stored on this Mac only and sent to no provider:
/// what they archived, what they keep on the board past the window, and the window itself.
///
/// Archiving is a local view choice. Merged and closed pull requests are never read from the provider again
/// (Sync keeps them as they were when they finished), archived or not. Open ones the owner archived are not read
/// either while archived (`TrackingPreferences.archivedChangeRequests`), so none of this costs API requests.
public nonisolated struct FinishedPullRequests: Codable, Sendable, Hashable {
    public var window: FinishedWindow = .week
    /// Archived pull requests by change request id, with when they were archived.
    public var archived: [String: Date] = [:]
    /// Pull requests kept in "Recently merged and closed" past the window.
    public var kept: Set<String> = []
    /// Archived pull requests that were open when the owner archived them (D89). Sync does not read them.
    public var archivedOpen: Set<String> = []
    /// Ask before archiving an open pull request (D89); off after "Don't ask again" (D91), on again in Settings.
    public var asksBeforeArchivingOpen = true

    public init(window: FinishedWindow = .week, archived: [String: Date] = [:], kept: Set<String> = [],
                archivedOpen: Set<String> = [], asksBeforeArchivingOpen: Bool = true) {
        self.window = window
        self.archived = archived
        self.kept = kept
        self.archivedOpen = archivedOpen
        self.asksBeforeArchivingOpen = asksBeforeArchivingOpen
    }

    /// Whether a pull request goes to "Archived": the owner archived it (open, merged or closed), or it finished
    /// longer ago than the window and is neither kept nor in one of the owner's groups. A merged or closed one the
    /// owner archived that is open again (reopened) shows again.
    public func isHidden(_ snapshot: ChangeRequestSnapshot, inGroup: Bool, now: Date) -> Bool {
        let isOpen = snapshot.summary.state == .open
        if archived[snapshot.id] != nil { return !isOpen || archivedOpen.contains(snapshot.id) }
        guard !isOpen else { return false }
        if kept.contains(snapshot.id) || inGroup { return false }
        return now.timeIntervalSince(snapshot.summary.updatedAt) > window.interval
    }

    /// Archives `ids`; `open` are those still open (they stop syncing, D89).
    public mutating func archive(_ ids: [String], open: Set<String> = [], now: Date) {
        for id in ids {
            archived[id] = now
            kept.remove(id)
            if open.contains(id) { archivedOpen.insert(id) }
        }
    }

    /// Undoes `archive(ids)` (D92): back where they were, kept on the board again if they were (`kept`).
    public mutating func unarchive(_ ids: [String], kept wasKept: Set<String>) {
        for id in ids {
            archived[id] = nil
            archivedOpen.remove(id)
            if wasKept.contains(id) { kept.insert(id) }
        }
    }

    /// Back to the board; a merged or closed one that finished before the window is kept there.
    public mutating func restore(_ snapshot: ChangeRequestSnapshot, now: Date) {
        archived[snapshot.id] = nil
        archivedOpen.remove(snapshot.id)
        if snapshot.summary.state != .open, now.timeIntervalSince(snapshot.summary.updatedAt) > window.interval {
            kept.insert(snapshot.id)
        }
    }

    /// Forgets choices about pull requests no longer stored, and about merged or closed ones that are open again
    /// (reopened). `states` holds every stored pull request's state by id.
    public func pruned(states: [String: ChangeRequestState]) -> FinishedPullRequests {
        var copy = self
        copy.archived = archived.filter { id, _ in
            guard let state = states[id] else { return false }
            return state != .open || archivedOpen.contains(id)
        }
        copy.archivedOpen = archivedOpen.filter { copy.archived[$0] != nil }
        copy.kept = kept.filter { states[$0].map { $0 != .open } ?? false }
        return copy
    }

    /// The open pull requests Sync must not read (D89).
    public var syncPaused: Set<String> { archivedOpen }

    private enum CodingKeys: String, CodingKey { case window, archived, kept, archivedOpen, asksBeforeArchivingOpen }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        window = (try? container.decodeIfPresent(FinishedWindow.self, forKey: .window)) ?? .week
        archived = (try? container.decodeIfPresent([String: Date].self, forKey: .archived)) ?? [:]
        kept = (try? container.decodeIfPresent(Set<String>.self, forKey: .kept)) ?? []
        archivedOpen = (try? container.decodeIfPresent(Set<String>.self, forKey: .archivedOpen)) ?? []
        asksBeforeArchivingOpen = (try? container.decodeIfPresent(Bool.self, forKey: .asksBeforeArchivingOpen)) ?? true
    }
}

/// One archive that can be taken back (D92, D93): from its banner, or with ⌘Z (and done again with ⌘⇧Z).
final class ArchiveUndo {
    let ids: [String]
    /// Kept on the board before the archive.
    let kept: Set<String>
    /// Open when archived (they stop syncing again on redo).
    let open: Set<String>
    var isArchived = true

    init(ids: [String], kept: Set<String>, open: Set<String>) {
        self.ids = ids
        self.kept = kept
        self.open = open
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
    public func isPullRequestArchived(_ snapshot: ChangeRequestSnapshot) -> Bool {
        let inGroup = boardLayout(.pullRequests).groupID(of: snapshot.id) != nil
        return finishedPullRequests.isHidden(snapshot, inGroup: inGroup, now: now)
    }

    /// Archives at once, or first asks when one of them is still open (D89): it would stop syncing. "Don't ask
    /// again" turns the question off (D91).
    public func requestArchive(_ ids: [String]) {
        let open = ids.filter { id in state.changeRequests.contains { $0.id == id && $0.summary.state == .open } }
        if open.isEmpty || !finishedPullRequests.asksBeforeArchivingOpen { archivePullRequests(ids) } else { pendingArchive = ids }
    }

    /// The card's archive button (D83, D91): archives, or unarchives one that is archived.
    public func toggleArchived(_ snapshot: ChangeRequestSnapshot) {
        if isPullRequestArchived(snapshot) { restorePullRequest(snapshot.key) } else { requestArchive([snapshot.id]) }
    }

    public func archivePullRequests(_ ids: [String]) {
        guard !ids.isEmpty else { return }
        let wanted = Set(ids)
        let open = Set(state.changeRequests.lazy.filter { wanted.contains($0.id) && $0.summary.state == .open }.map(\.id))
        let record = ArchiveUndo(ids: ids, kept: finishedPullRequests.kept.intersection(ids), open: open)
        finishedPullRequests.archive(ids, open: open, now: environment.now())
        updateSyncPausedPullRequests()
        let id = UUID()
        rememberArchiveUndo(record, id: id)
        registerArchiveUndo(record)
        showBanner(.success, ids.count == 1 ? "Archived. Turn on Archived to see it again." : "Archived \(ids.count) pull requests",
                   action: .undoArchive(id))
    }

    /// ⌘Z and ⌘⇧Z (D93): archives or unarchives `record` and registers the opposite, so the Edit menu offers
    /// "Undo Archive" and then "Redo Archive".
    func setArchived(_ record: ArchiveUndo, _ archived: Bool) {
        withAnimation(Motion.smooth) {
            if archived {
                finishedPullRequests.archive(record.ids, open: record.open, now: environment.now())
            } else {
                finishedPullRequests.unarchive(record.ids, kept: record.kept)
            }
        }
        record.isArchived = archived
        updateSyncPausedPullRequests()
        registerArchiveUndo(record)
    }

    /// The banner's Undo (D92): takes the archive back unless ⌘Z already did, and withdraws its ⌘Z.
    func undoArchiveFromBanner(_ id: UUID) {
        guard let record = archiveUndos[id] else { return }
        undoManager.removeAllActions(withTarget: record)
        forgetArchiveUndo(id)
        guard record.isArchived else { return }
        finishedPullRequests.unarchive(record.ids, kept: record.kept)
        record.isArchived = false
        updateSyncPausedPullRequests()
    }

    private func registerArchiveUndo(_ record: ArchiveUndo) {
        // Inside an undo or redo the manager groups by itself; otherwise group explicitly, so it works with or
        // without event grouping.
        let grouped = !undoManager.isUndoing && !undoManager.isRedoing
        if grouped { undoManager.beginUndoGrouping() }
        undoManager.registerUndo(withTarget: record) { [weak self] record in
            MainActor.assumeIsolated { self?.setArchived(record, !record.isArchived) }
        }
        undoManager.setActionName("Archive")
        if grouped { undoManager.endUndoGrouping() }
    }

    private func rememberArchiveUndo(_ record: ArchiveUndo, id: UUID) {
        archiveUndos[id] = record
        archiveUndoOrder.append(id)
        while archiveUndoOrder.count > 30, let oldest = archiveUndoOrder.first {
            if let dropped = archiveUndos[oldest] { undoManager.removeAllActions(withTarget: dropped) }
            forgetArchiveUndo(oldest)
        }
    }

    private func forgetArchiveUndo(_ id: UUID) {
        archiveUndos[id] = nil
        archiveUndoOrder.removeAll { $0 == id }
    }

    public func restorePullRequest(_ key: ChangeRequestKey) {
        guard let snapshot = snapshot(key) else { return }
        finishedPullRequests.restore(snapshot, now: environment.now())
        updateSyncPausedPullRequests()
    }

    /// Tells Sync which open pull requests are archived, so it stops reading them (or reads them again once
    /// restored). Stored with the tracking preferences, so it holds from the next launch's first cycle.
    func updateSyncPausedPullRequests() {
        let paused = finishedPullRequests.syncPaused
        guard paused != state.trackingPreferences.archivedChangeRequests else { return }
        var updated = state.trackingPreferences
        updated.archivedChangeRequests = paused
        Task { await send(.setTrackingPreferences(updated)) }
    }

    public func setPullRequestKept(_ key: ChangeRequestKey, _ isKept: Bool) {
        if isKept { finishedPullRequests.kept.insert(key.id) } else { finishedPullRequests.kept.remove(key.id) }
    }

    public func setFinishedWindow(_ window: FinishedWindow) {
        finishedPullRequests.window = window
    }

    /// Drops choices about pull requests that are reopened or gone (after a load), and keeps Sync's list of
    /// archived open pull requests in step.
    func pruneFinishedPullRequests() {
        guard !state.changeRequests.isEmpty else { return }
        if !finishedPullRequests.archived.isEmpty || !finishedPullRequests.kept.isEmpty {
            let states = Dictionary(state.changeRequests.map { ($0.id, $0.summary.state) }, uniquingKeysWith: { first, _ in first })
            let pruned = finishedPullRequests.pruned(states: states)
            if pruned != finishedPullRequests { finishedPullRequests = pruned }
        }
        updateSyncPausedPullRequests()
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
