import Foundation
import MergeCueCore
import Testing
@testable import MergeCueStore

/// The on-demand detail cache (D66): read-through, revision, eviction by size and age, cascade on untrack.
@Suite("Detail cache")
struct DetailCacheTests {
    let cr = StoreFixture.changeRequestKey()

    private func tracked(_ keys: [ChangeRequestKey]) async throws -> MergeCueDatabase {
        let database = try await StoreFixture.database()
        try await database.applySyncBatch(SyncBatch(
            account: StoreFixture.githubAccount, snapshots: keys.map { StoreFixture.snapshot($0) }, syncedAt: StoreFixture.date))
        return database
    }

    private func diff(_ size: Int, head: String = "abc123") -> DiffPayload {
        DiffPayload(unifiedDiff: String(repeating: "+", count: size), files: [ChangedFile(path: "x", status: .modified)],
                    truncated: false, headSHA: head)
    }

    @Test func storedValueReadsBackWithItsRevisionAndFetchTime() async throws {
        let database = try await tracked([cr])
        #expect(try await database.cachedDetail(.diff, key: cr.id, as: DiffPayload.self) == nil)

        let payload = diff(100)
        let stored = try await database.storeDetail(payload, kind: .diff, key: cr.id, changeRequest: cr, revision: "abc123",
                                                    fetchedAt: StoreFixture.date)
        #expect(stored)
        let record = try #require(try await database.cachedDetail(.diff, key: cr.id, as: DiffPayload.self))
        #expect(record.value == payload)
        #expect(record.revision == "abc123")
        #expect(record.fetchedAt == StoreFixture.date)
        #expect(record.byteSize > 100)
        // Kinds are separate namespaces.
        #expect(try await database.cachedDetail(.checkLog, key: cr.id, as: LogExcerpt.self) == nil)

        // A refresh replaces the row in place.
        let newer = diff(10, head: "def456")
        try await database.storeDetail(newer, kind: .diff, key: cr.id, changeRequest: cr, revision: "def456",
                                       fetchedAt: StoreFixture.at(60))
        let replaced = try #require(try await database.cachedDetail(.diff, key: cr.id, as: DiffPayload.self))
        #expect(replaced.value == newer)
        #expect(replaced.revision == "def456")
        #expect(try await database.detailCacheUsage().entries == 1)
    }

    @Test func untrackedChangeRequestsAreNotCachedAndTakeTheirEntriesAlong() async throws {
        let other = StoreFixture.changeRequestKey(remoteID: "790", number: 43)
        let database = try await tracked([cr, other])
        let untracked = StoreFixture.changeRequestKey(remoteID: "999", number: 99)
        #expect(try await database.storeDetail(diff(10), kind: .diff, key: untracked.id, changeRequest: untracked,
                                               revision: nil, fetchedAt: StoreFixture.date) == false)
        try await database.storeDetail(diff(10), kind: .diff, key: cr.id, changeRequest: cr, revision: nil, fetchedAt: StoreFixture.date)
        try await database.storeDetail(LogExcerpt(text: "error", truncated: false), kind: .checkLog, key: "check-1",
                                       changeRequest: cr, revision: "failure", fetchedAt: StoreFixture.date)
        try await database.storeDetail(diff(10), kind: .diff, key: other.id, changeRequest: other, revision: nil, fetchedAt: StoreFixture.date)
        #expect(try await database.detailCacheUsage().entries == 3)

        // Sync stops tracking the change request: its diff and logs go with it, the other one stays.
        try await database.applySyncBatch(SyncBatch(account: StoreFixture.githubAccount, removedChangeRequests: [cr],
                                                    syncedAt: StoreFixture.at(60)))
        #expect(try await database.cachedDetail(.diff, key: cr.id, as: DiffPayload.self) == nil)
        #expect(try await database.cachedDetail(.checkLog, key: "check-1", as: LogExcerpt.self) == nil)
        #expect(try await database.cachedDetail(.diff, key: other.id, as: DiffPayload.self) != nil)
        #expect(try await database.detailCacheUsage().entries == 1)
    }

    @Test func sizeCapEvictsTheLeastRecentlyUsedEntries() async throws {
        let keys = (0..<4).map { StoreFixture.changeRequestKey(remoteID: "r\($0)", number: $0) }
        let database = try await tracked(keys)
        for (index, key) in keys.enumerated() {
            try await database.storeDetail(diff(1_000), kind: .diff, key: key.id, changeRequest: key, revision: nil,
                                           fetchedAt: StoreFixture.at(Double(index) * 100))
        }
        let entrySize = try #require(try await database.cachedDetail(.diff, key: keys[0].id, as: DiffPayload.self)).byteSize
        // Reading the oldest one makes it the most recently used.
        _ = try await database.cachedDetail(.diff, key: keys[0].id, as: DiffPayload.self, touchingAt: StoreFixture.at(1_000))

        // Room for two: the two least recently used (1 and 2) go.
        let removed = try await database.pruneDetailCache(maxTotalBytes: entrySize * 2 + 10, accessedBefore: .distantPast)
        #expect(removed == 2)
        #expect(try await database.cachedDetail(.diff, key: keys[0].id, as: DiffPayload.self) != nil)
        #expect(try await database.cachedDetail(.diff, key: keys[1].id, as: DiffPayload.self) == nil)
        #expect(try await database.cachedDetail(.diff, key: keys[2].id, as: DiffPayload.self) == nil)
        #expect(try await database.cachedDetail(.diff, key: keys[3].id, as: DiffPayload.self) != nil)
        #expect(try await database.detailCacheUsage().bytes <= entrySize * 2 + 10)
    }

    @Test func writesEnforceTheSizeCapAtOnce() async throws {
        let keys = (0..<3).map { StoreFixture.changeRequestKey(remoteID: "w\($0)", number: $0) }
        let database = try await tracked(keys)
        for (index, key) in keys.enumerated() {
            try await database.storeDetail(diff(1_000), kind: .diff, key: key.id, changeRequest: key, revision: nil,
                                           fetchedAt: StoreFixture.at(Double(index) * 100), maxTotalBytes: 2_500)
        }
        // Each entry is a bit over 1 000 bytes: only the two newest fit.
        #expect(try await database.detailCacheUsage().entries == 2)
        #expect(try await database.cachedDetail(.diff, key: keys[0].id, as: DiffPayload.self) == nil)
        #expect(try await database.cachedDetail(.diff, key: keys[2].id, as: DiffPayload.self) != nil)
    }

    @Test func ageBasedPruningDropsEntriesNotOpenedSince() async throws {
        let fresh = StoreFixture.changeRequestKey(remoteID: "fresh", number: 1)
        let old = StoreFixture.changeRequestKey(remoteID: "old", number: 2)
        let database = try await tracked([fresh, old])
        try await database.storeDetail(diff(10), kind: .diff, key: old.id, changeRequest: old, revision: nil, fetchedAt: StoreFixture.at(0))
        try await database.storeDetail(diff(10), kind: .diff, key: fresh.id, changeRequest: fresh, revision: nil, fetchedAt: StoreFixture.at(0))
        // Opened later: counts as used then, so it survives the cutoff.
        _ = try await database.cachedDetail(.diff, key: fresh.id, as: DiffPayload.self, touchingAt: StoreFixture.at(20 * 86_400))

        let removed = try await database.pruneDetailCache(maxTotalBytes: .max, accessedBefore: StoreFixture.at(14 * 86_400))
        #expect(removed == 1)
        #expect(try await database.cachedDetail(.diff, key: old.id, as: DiffPayload.self) == nil)
        #expect(try await database.cachedDetail(.diff, key: fresh.id, as: DiffPayload.self) != nil)
    }

    @Test func secretsAreRefusedAndUndecodableRowsReadAsMisses() async throws {
        let database = try await tracked([cr])
        let leaked = LogExcerpt(text: "token ghp_abcdefghijklmnopqrstuvwxyz0123456789", truncated: false)
        await #expect(throws: StoreError.self) {
            try await database.storeDetail(leaked, kind: .checkLog, key: "c", changeRequest: cr, revision: nil, fetchedAt: StoreFixture.date)
        }
        #expect(try await database.detailCacheUsage().entries == 0)

        try await database.storeDetail(diff(10), kind: .diff, key: cr.id, changeRequest: cr, revision: nil, fetchedAt: StoreFixture.date)
        try await database.executeForTesting("UPDATE detail_cache SET data = '{\"nope\": 1}'")
        #expect(try await database.cachedDetail(.diff, key: cr.id, as: DiffPayload.self) == nil)
        #expect(try await database.detailCacheUsage().entries == 0, "the broken row is dropped")
    }

    @Test func aV1DatabaseIsUpgradedWithAnEmptyCache() async throws {
        let path = try StoreFixture.temporaryDatabasePath("v1-to-v2")
        do {
            let v1 = try MergeCueDatabase(location: .file(path), migrations: [SchemaV1.migration])
            try await v1.upsertAccount(StoreFixture.account())
            #expect(try await v1.schemaVersion() == 1)
        }
        let upgraded = try MergeCueDatabase(path: path)
        #expect(try await upgraded.schemaVersion() == 2)
        #expect(try await upgraded.detailCacheUsage() == DetailCacheUsage(entries: 0, bytes: 0))
        #expect(try await upgraded.accounts().count == 1)
        #expect(try await upgraded.integrityCheck())
    }
}
