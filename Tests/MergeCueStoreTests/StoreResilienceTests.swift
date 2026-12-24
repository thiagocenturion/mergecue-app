import Foundation
import MergeCueCore
import Testing
@testable import MergeCueStore

@Suite("Store resilience")
struct StoreResilienceTests {
    let account = StoreFixture.githubAccount

    /// SQLite blocks (I/O, busy timeout, VACUUM): the actor runs on its own serial queue, not the cooperative pool.
    @Test func databaseRunsOnItsOwnSerialQueue() async throws {
        let database = try await StoreFixture.database()
        #expect(await database.currentQueueLabelForTesting() == "dev.mergecue.store")
    }

    /// A row that no longer decodes (downgrade, incompatible model change) is skipped; the rest still loads.
    @Test func undecodableRowsAreSkippedInListQueries() async throws {
        let database = try await StoreFixture.database()
        let good = StoreFixture.changeRequestKey(remoteID: "1", number: 1)
        let bad = StoreFixture.changeRequestKey(remoteID: "2", number: 2)
        try await database.applySyncBatch(SyncBatch(
            account: account,
            snapshots: [StoreFixture.snapshot(good), StoreFixture.snapshot(bad)],
            attentionUpserts: [
                StoreFixture.attentionItem(good, eventIDs: ["evt_1"]),
                StoreFixture.attentionItem(bad, eventIDs: ["evt_2"]),
            ],
            syncedAt: StoreFixture.at(0)
        ))
        try await database.insertTask(StoreFixture.task("mc_good01", changeRequest: good))
        try await database.insertTask(StoreFixture.task("mc_bad001", changeRequest: bad))

        // A newer build's enum case, as an older build would read it.
        try await database.executeForTesting(
            "UPDATE change_requests SET data = json_set(data, '$.summary.state', 'superseded') WHERE id = '\(bad.id)'"
        )
        try await database.executeForTesting(
            "UPDATE attention_items SET data = json_set(data, '$.reason', 'futureReason') WHERE cr_id = '\(bad.id)'"
        )
        try await database.executeForTesting("UPDATE tasks SET data = '{\"nope\": 1}' WHERE id = 'mc_bad001'")

        #expect(try await database.snapshots(account: account).map(\.key) == [good])
        #expect(try await database.snapshots(account: nil).map(\.key) == [good])
        #expect(try await database.attentionItems(includeInactive: true).map(\.changeRequest) == [good])
        #expect(try await database.tasks(states: nil).map(\.id.rawValue) == ["mc_good01"])
        // A direct read of the damaged row still reports it.
        await #expect(throws: StoreError.self) { try await database.snapshot(bad) }
    }
}
