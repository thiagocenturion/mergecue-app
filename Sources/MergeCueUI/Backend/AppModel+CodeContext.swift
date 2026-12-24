import Foundation
import MergeCueCore

/// A change request diff read on demand, parsed once.
struct LoadedDiff {
    /// Head the diff was read at; a new head makes it stale.
    var headSHA: String?
    var files: [DiffFile]
}

/// Code context of line comments (`CodeContext`): providers that send no diff hunk with a comment (Bitbucket,
/// GitLab) get it from the change request's diff, read once per head, kept in memory (bounded) and in the store's
/// detail cache (D66).
extension AppModel {
    /// Whether some line comment of `snapshot` needs the change request diff for its code context.
    func needsDiff(_ snapshot: ChangeRequestSnapshot) -> Bool {
        snapshot.threads.contains { thread in
            guard let anchor = thread.anchor else { return false }
            return (anchor.diffHunk ?? "").isEmpty && !anchor.isOutdated && anchor.line != nil
        }
    }

    /// The parsed diff of `snapshot` at its current head (nil until loaded, or when stale).
    func diffFiles(for snapshot: ChangeRequestSnapshot) -> [DiffFile]? {
        guard let loaded = changeRequestDiffs[snapshot.key.id], loaded.headSHA == snapshot.summary.headSHA else { return nil }
        return loaded.files
    }

    /// Whether the diff of `snapshot` is being read with nothing to show meanwhile (the code cards shimmer). A
    /// background refresh of a diff already shown does not count (D66).
    func isLoadingDiff(_ snapshot: ChangeRequestSnapshot) -> Bool {
        loadingDiffIDs.contains(snapshot.key.id) && diffFiles(for: snapshot) == nil
    }

    /// A stored diff of the current head younger than this is used as is; an older one is shown and refreshed in the
    /// background (the base branch may have moved).
    static let diffRevalidateAge: TimeInterval = 6 * 3_600
    /// Parsed diffs kept in memory; the store keeps the rest (D66).
    static let maxDiffsInMemory = 24

    /// Code context for line comments whose provider sends no hunk, cache-first (D66): a diff stored for the current
    /// head shows at once (refreshed in the background when old); with nothing stored the code cards shimmer while
    /// the provider is read. A diff stored for an older head is not shown: its line numbers no longer match.
    /// Failures stay quiet: the code card then says the code is unavailable instead of raising a banner for a
    /// background read.
    func loadDiffIfNeeded(_ snapshot: ChangeRequestSnapshot) async {
        let id = snapshot.key.id
        guard needsDiff(snapshot), diffFiles(for: snapshot) == nil, !loadingDiffIDs.contains(id) else { return }
        loadingDiffIDs.insert(id)
        defer { loadingDiffIDs.remove(id) }
        let head = snapshot.summary.headSHA
        if let stored = try? await backend.perform(.cachedDiff(snapshot.key)), let payload = stored.diff,
           let stamp = stored.cached, stamp.isCurrent {
            keepDiff(LoadedDiff(headSHA: head, files: await Self.parseDiff(payload.unifiedDiff)), for: id)
            // A merged or closed pull request no longer changes: its stored diff is never read again (D81).
            guard snapshot.summary.state == .open, now.timeIntervalSince(stamp.fetchedAt) > Self.diffRevalidateAge else { return }
        }
        // The provider read runs to completion even when the panel goes away (switching PRs cancels the view's
        // task), so what it fetched is stored for the next visit.
        let backend = backend
        let payload = await Task { try? await backend.perform(.loadDiff(snapshot.key)).diff }.value
        if let payload {
            keepDiff(LoadedDiff(headSHA: head, files: await Self.parseDiff(payload.unifiedDiff)), for: id)
        } else if diffFiles(for: snapshot) == nil {
            keepDiff(LoadedDiff(headSHA: head, files: []), for: id)
        }
    }

    /// Unified diff text → files, off the main thread.
    static func parseDiff(_ text: String) async -> [DiffFile] {
        await Task.detached(priority: .userInitiated) { DiffParser.parse(text) }.value
    }

    /// Keeps a parsed diff in memory, bounded by `maxDiffsInMemory`.
    private func keepDiff(_ diff: LoadedDiff, for id: String) {
        if changeRequestDiffs[id] == nil, changeRequestDiffs.count >= Self.maxDiffsInMemory,
           let evicted = changeRequestDiffs.keys.first(where: { $0 != id }) {
            changeRequestDiffs[evicted] = nil
        }
        changeRequestDiffs[id] = diff
    }

    /// Rows of code to show under the first comment of `thread` (empty when there is none to show).
    func codeLines(for thread: ReviewThread, snapshot: ChangeRequestSnapshot) -> [DiffLine] {
        guard let anchor = thread.anchor else { return [] }
        return CodeContext.lines(for: anchor, diffFiles: diffFiles(for: snapshot))
    }
}
