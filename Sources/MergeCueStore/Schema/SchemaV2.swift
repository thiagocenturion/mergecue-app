import Foundation

/// Schema v2 (D66): `detail_cache`, the on-demand detail of a change request that providers only send when asked
/// (the unified diff, CI log excerpts), kept so a detail opened before shows at once while a refresh runs.
///
/// One row per (kind, key). `revision` says what the value was fetched for (head SHA of a diff, run state of a check)
/// so readers can tell a current value from a stale one. Rows cascade from `change_requests`: an untracked change
/// request takes its cache with it. `byte_size` is what the size cap counts; `accessed_at` orders eviction (least
/// recently used first). Values are bounded, redacted provider text (untrusted); never credentials.
enum SchemaV2 {
    static let tables = ["detail_cache"]

    static let migration = Migration(version: 2, name: "detail_cache", sql: """
        CREATE TABLE detail_cache (
            kind TEXT NOT NULL,
            item_key TEXT NOT NULL,
            cr_id TEXT NOT NULL REFERENCES change_requests(id) ON DELETE CASCADE,
            revision TEXT,
            byte_size INTEGER NOT NULL CHECK (byte_size >= 0),
            fetched_at REAL NOT NULL,
            accessed_at REAL NOT NULL,
            data TEXT NOT NULL,
            PRIMARY KEY (kind, item_key)
        ) STRICT;
        CREATE INDEX detail_cache_by_cr ON detail_cache(cr_id);
        CREATE INDEX detail_cache_by_access ON detail_cache(accessed_at);
        """)
}
