import Foundation
import MergeCueCore
import MergeCueStore
import Testing
@testable import MergeCueEngine

/// Cache-first detail in the engine (D66): provider reads write through to the store, cached reads never contact
/// the provider, staleness follows the change request, housekeeping evicts.
@Suite("Detail cache (engine)")
struct DetailCacheEngineTests {
    static let day: TimeInterval = 86_400

    @Test("a fetched diff is stored, read back without the provider, and goes stale when the head moves")
    func diffReadThrough() async throws {
        let h = try await Harness.make()
        let cr = Fixture.cr()
        #expect(await h.engine.cachedDiff(cr) == nil)

        let fetched = try await h.engine.loadDiff(cr)
        let cached = try #require(await h.engine.cachedDiff(cr))
        #expect(cached.value == fetched)
        #expect(cached.isCurrent)
        #expect(cached.fetchedAt == Fixture.start)
        #expect(!cached.value.unifiedDiff.contains(Fixture.token), "cached provider text stays redacted")

        // The provider is gone: the stored diff still reads.
        h.world.state.update { $0.diffs = [:] }
        #expect(await h.engine.cachedDiff(cr) != nil)

        // Sync stores a new head: the cached diff is still there but no longer current.
        try await h.db.applySyncBatch(SyncBatch(account: Fixture.github, snapshots: [Fixture.snapshot(cr, head: "head222")],
                                                syncedAt: Fixture.start))
        let stale = try #require(await h.engine.cachedDiff(cr))
        #expect(!stale.isCurrent)
    }

    @Test("a fetched CI log is stored and read back without a second provider read")
    func logReadThrough() async throws {
        let h = try await Harness.make()
        let check = Fixture.check()
        _ = try await h.engine.loadCheckLog(check)
        #expect(h.world.state.get().logFetches == 1)

        let cached = try #require(await h.engine.cachedCheckLog(check))
        #expect(cached.isCurrent)
        #expect(cached.value.text.contains("error: test failed"))
        #expect(!cached.value.text.contains(Fixture.token))
        #expect(h.world.state.get().logFetches == 1, "reading the cache never contacts the provider")

        // A re-run (new attempt) makes the stored excerpt stale.
        var snapshot = Fixture.snapshot()
        snapshot.checks[0].attempt = 2
        snapshot.checks[0].status = .inProgress
        try await h.db.applySyncBatch(SyncBatch(account: Fixture.github, snapshots: [snapshot], syncedAt: Fixture.start))
        #expect(await h.engine.cachedCheckLog(check)?.isCurrent == false)
    }

    @Test("untracking a change request drops its cached details")
    func untrackDropsCache() async throws {
        let h = try await Harness.make()
        let cr = Fixture.cr()
        _ = try await h.engine.loadDiff(cr)
        _ = try await h.engine.loadCheckLog(Fixture.check())
        try await h.db.applySyncBatch(SyncBatch(account: Fixture.github, removedChangeRequests: [cr], syncedAt: Fixture.start))
        #expect(await h.engine.cachedDiff(cr) == nil)
        #expect(await h.engine.cachedCheckLog(Fixture.check()) == nil)
        #expect(try await h.db.detailCacheUsage().entries == 0)
    }

    @Test("housekeeping evicts details not opened for 14 days and reports it")
    func maintenanceEvictsByAge() async throws {
        let h = try await Harness.make()
        _ = try await h.engine.loadDiff(Fixture.cr())
        _ = try await h.engine.loadCheckLog(Fixture.check())

        // Opened again on day 10: only the diff counts as recently used.
        h.clock.advance(by: 10 * Self.day)
        _ = await h.engine.cachedDiff(Fixture.cr())

        h.clock.advance(by: 5 * Self.day)
        let report = try await h.engine.runMaintenance()
        #expect(report.evictedCacheEntries == 1)
        #expect(await h.engine.cachedDiff(Fixture.cr()) != nil)
        #expect(await h.engine.cachedCheckLog(Fixture.check()) == nil)
    }

    @Test("reports stored before the detail cache still decode")
    func oldReportsDecode() throws {
        let json = #"{"at": 0, "removedRows": 3, "cutoff": 0, "databaseBytes": 10}"#
        let report = try JSONDecoder().decode(MaintenanceReport.self, from: Data(json.utf8))
        #expect(report.removedRows == 3)
        #expect(report.evictedCacheEntries == 0)
    }
}
