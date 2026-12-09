import Foundation
import MergeCueCore

/// What a `detail_cache` row holds (D66).
public enum DetailCacheKind: String, Sendable, Hashable, CaseIterable {
    /// The unified diff of a change request (`DiffPayload`), keyed by `ChangeRequestKey.id`.
    case diff
    /// The bounded CI log excerpt of a check (`LogExcerpt`), keyed by `CheckKey.id`.
    case checkLog = "check_log"
}

/// A cached on-demand value with what it was fetched for and when.
public struct CachedDetailRecord<Value: Sendable>: Sendable {
    public var value: Value
    /// What the value was fetched for (head SHA of a diff, run state of a check); nil when unknown.
    public var revision: String?
    public var fetchedAt: Date
    /// Stored size (what the cache's size cap counts).
    public var byteSize: Int

    public init(value: Value, revision: String?, fetchedAt: Date, byteSize: Int) {
        self.value = value
        self.revision = revision
        self.fetchedAt = fetchedAt
        self.byteSize = byteSize
    }
}

extension CachedDetailRecord: Equatable where Value: Equatable {}
extension CachedDetailRecord: Hashable where Value: Hashable {}

/// Entries and bytes held by the detail cache.
public struct DetailCacheUsage: Sendable, Hashable {
    public var entries: Int
    public var bytes: Int

    public init(entries: Int, bytes: Int) {
        self.entries = entries
        self.bytes = bytes
    }
}

extension MergeCueDatabase {
    // MARK: Detail cache (D66)

    /// A read refreshes `accessed_at` (the eviction order) at most this often, so browsing does not write on every
    /// read.
    static let detailCacheTouchInterval: TimeInterval = 60

    /// The cached value of `kind` under `key`, or nil. With `touchingAt`, the entry counts as used at that time
    /// (least recently used entries are evicted first). A row that no longer decodes is dropped and reads as a miss.
    public func cachedDetail<T: Decodable & Sendable>(
        _ kind: DetailCacheKind, key: String, as type: T.Type, touchingAt now: Date? = nil
    ) throws -> CachedDetailRecord<T>? {
        let row = try connection.queryFirst(
            "SELECT data, revision, fetched_at, byte_size, accessed_at FROM detail_cache WHERE kind = ? AND item_key = ?",
            [.text(kind.rawValue), .text(key)]
        ) { row -> (T?, String?, Date, Int, Date) in
            (try? decode(T.self, from: row, column: 0), row.optionalText(1), row.date(2), row.int(3), row.date(4))
        }
        guard let (value, revision, fetchedAt, byteSize, accessedAt) = row else { return nil }
        guard let value else {
            try removeCachedDetail(kind, key: key)
            return nil
        }
        if let now, now.timeIntervalSince(accessedAt) >= Self.detailCacheTouchInterval {
            try connection.run(
                "UPDATE detail_cache SET accessed_at = ? WHERE kind = ? AND item_key = ?",
                [.date(now), .text(kind.rawValue), .text(key)]
            )
        }
        return CachedDetailRecord(value: value, revision: revision, fetchedAt: fetchedAt, byteSize: byteSize)
    }

    /// Stores (or replaces) the value of `kind` under `key` for the tracked change request `changeRequest`, then,
    /// with `maxTotalBytes`, evicts least recently used entries until the cache fits.
    ///
    /// Returns false (and stores nothing) when the change request is not tracked: the row would be orphaned, and
    /// the cascade from `change_requests` is what drops entries of untracked change requests. Values are provider
    /// text the caller has already bounded and redacted; anything that still looks like a secret is refused with
    /// `StoreError.invalidValue`, like settings.
    @discardableResult
    public func storeDetail<T: Encodable>(
        _ value: T, kind: DetailCacheKind, key: String, changeRequest: ChangeRequestKey, revision: String?,
        fetchedAt: Date, maxTotalBytes: Int? = nil
    ) throws -> Bool {
        if value is Credential || value is Credential.Secret {
            throw StoreError.invalidValue("credentials are stored in the Keychain, never in the detail cache")
        }
        let encoded = try json(value)
        guard case .text(let text) = encoded else { throw StoreError.invalidValue("detail cache values are JSON text") }
        if SecretRedactor.containsSecret(text) {
            throw StoreError.invalidValue("cached \(kind.rawValue) looks like it contains a secret; refusing to store it")
        }
        return try connection.transaction {
            guard try exists("change_requests", id: changeRequest.id) else { return false }
            try connection.run(
                """
                INSERT INTO detail_cache (kind, item_key, cr_id, revision, byte_size, fetched_at, accessed_at, data)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?)
                ON CONFLICT(kind, item_key) DO UPDATE SET
                    cr_id = excluded.cr_id, revision = excluded.revision, byte_size = excluded.byte_size,
                    fetched_at = excluded.fetched_at, accessed_at = excluded.accessed_at, data = excluded.data
                """,
                [.text(kind.rawValue), .text(key), .text(changeRequest.id), .optionalText(revision),
                 .int(text.utf8.count), .date(fetchedAt), .date(fetchedAt), encoded]
            )
            if let maxTotalBytes { _ = try evictDetailCache(toFit: maxTotalBytes) }
            return true
        }
    }

    /// Drops one cached value (no-op when absent).
    public func removeCachedDetail(_ kind: DetailCacheKind, key: String) throws {
        try connection.run("DELETE FROM detail_cache WHERE kind = ? AND item_key = ?", [.text(kind.rawValue), .text(key)])
    }

    /// Housekeeping: drops entries not used since `accessedBefore`, entries whose change request is no longer
    /// tracked (the cascade normally did that already), then least recently used entries until the cache holds at
    /// most `maxTotalBytes`. Returns the number of entries removed.
    @discardableResult
    public func pruneDetailCache(maxTotalBytes: Int, accessedBefore: Date) throws -> Int {
        try connection.transaction {
            var removed = try connection.run("DELETE FROM detail_cache WHERE accessed_at < ?", [.date(accessedBefore)])
            removed += try connection.run("DELETE FROM detail_cache WHERE cr_id NOT IN (SELECT id FROM change_requests)")
            removed += try evictDetailCache(toFit: maxTotalBytes)
            return removed
        }
    }

    /// Entries and bytes held by the detail cache.
    public func detailCacheUsage() throws -> DetailCacheUsage {
        try connection.queryFirst("SELECT COUNT(*), COALESCE(SUM(byte_size), 0) FROM detail_cache") {
            DetailCacheUsage(entries: $0.int(0), bytes: $0.int(1))
        } ?? DetailCacheUsage(entries: 0, bytes: 0)
    }

    /// Keeps the most recently used entries whose sizes add up to at most `maxTotalBytes`; removes the rest.
    private func evictDetailCache(toFit maxTotalBytes: Int) throws -> Int {
        try connection.run(
            """
            DELETE FROM detail_cache WHERE rowid IN (
                SELECT rowid FROM (
                    SELECT rowid, SUM(byte_size) OVER (ORDER BY accessed_at DESC, fetched_at DESC, rowid DESC) AS running
                    FROM detail_cache
                ) WHERE running > ?
            )
            """,
            [.int(max(0, maxTotalBytes))]
        )
    }
}
