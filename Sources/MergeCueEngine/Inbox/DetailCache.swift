import Foundation
import MergeCueCore
import MergeCueStore

/// A stored on-demand detail (D66) with when it was fetched and whether it still matches the change request.
public struct CachedDetail<Value: Sendable & Hashable>: Sendable, Hashable {
    public var value: Value
    public var fetchedAt: Date
    /// Fetched for what is stored now: the diff for the current head, the log for the check run as it is now.
    /// A value that is not current is still shown while a refresh runs (stale-while-revalidate).
    public var isCurrent: Bool

    public init(value: Value, fetchedAt: Date, isCurrent: Bool) {
        self.value = value
        self.fetchedAt = fetchedAt
        self.isCurrent = isCurrent
    }
}

// Cache-first detail (D66): diffs and CI log excerpts are fetched from providers on demand. Every successful fetch is
// written to the store's `detail_cache` (bounded, redacted provider text, never credentials), so opening the detail
// again (also after a relaunch) shows it at once while the UI refreshes it in the background. The cache is capped by
// size on every write and pruned by age in housekeeping; entries go with their change request when it is untracked.

extension MergeCueEngine {
    /// The stored diff of `key`, without contacting the provider (nil when none is stored).
    public func cachedDiff(_ key: ChangeRequestKey) async -> CachedDetail<DiffPayload>? {
        guard let record = try? await database.cachedDetail(.diff, key: key.id, as: DiffPayload.self, touchingAt: now) else {
            return nil
        }
        let head = try? await database.snapshot(key)?.summary.headSHA
        let isCurrent = record.revision != nil && record.revision == head
        return CachedDetail(value: Self.redacted(record.value), fetchedAt: record.fetchedAt, isCurrent: isCurrent)
    }

    /// The stored CI log excerpt of `check`, without contacting the provider (nil when none is stored).
    public func cachedCheckLog(_ check: CheckKey) async -> CachedDetail<LogExcerpt>? {
        guard let record = try? await database.cachedDetail(.checkLog, key: check.id, as: LogExcerpt.self, touchingAt: now) else {
            return nil
        }
        let run = try? await database.snapshot(check.changeRequest)?.check(check)
        let isCurrent = run.map { Self.revision(of: $0) == record.revision } ?? false
        var excerpt = record.value
        excerpt.text = SecretRedactor.redact(excerpt.text)
        return CachedDetail(value: excerpt, fetchedAt: record.fetchedAt, isCurrent: isCurrent)
    }

    /// Writes a fetched diff through to the cache (failures only cost the cache).
    func cacheDiff(_ payload: DiffPayload, for key: ChangeRequestKey, head: String?) async {
        do {
            try await database.storeDetail(payload, kind: .diff, key: key.id, changeRequest: key,
                                           revision: payload.headSHA ?? head, fetchedAt: now, maxTotalBytes: env.detailCacheMaxBytes)
        } catch {
            log.error("detail cache: diff not stored: \(error.localizedDescription)")
        }
    }

    /// Writes a fetched CI log excerpt through to the cache (failures only cost the cache).
    func cacheCheckLog(_ excerpt: LogExcerpt, for run: CheckRun) async {
        do {
            try await database.storeDetail(excerpt, kind: .checkLog, key: run.key.id, changeRequest: run.key.changeRequest,
                                           revision: Self.revision(of: run), fetchedAt: now, maxTotalBytes: env.detailCacheMaxBytes)
        } catch {
            log.error("detail cache: log not stored: \(error.localizedDescription)")
        }
    }

    /// What a check's log depends on: a re-run, a new attempt or a new commit makes a stored excerpt stale.
    static func revision(of run: CheckRun) -> String {
        [run.status.rawValue, run.attempt.map(String.init) ?? "", run.commitSHA ?? "",
         run.completedAt.map { String($0.timeIntervalSinceReferenceDate) } ?? ""].joined(separator: "|")
    }

    /// Cached provider text is untrusted: redacted again on the way out, whatever it was stored as.
    static func redacted(_ payload: DiffPayload) -> DiffPayload {
        var payload = payload
        payload.unifiedDiff = SecretRedactor.redact(payload.unifiedDiff)
        return payload
    }
}
