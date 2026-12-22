import Foundation
import MergeCueCore
import MergeCueStore
import Testing
@testable import MergeCueSync

/// Account reloads and syncer restarts that overlap a cycle in flight.
@Suite("Sync restarts", .timeLimit(.minutes(1)))
struct SyncRestartTests {
    typealias F = SyncFixture

    /// Overlapping reloads after a credential change must replace the syncer once, not leave orphans polling.
    @Test func overlappingReloadsReplaceTheSyncerOnce() async throws {
        let h = try await SyncHarness()
        h.remote().put(F.snapshot(F.crKey()))
        let coordinator = await h.makeCoordinator(configuration: SyncHarness.fastRecentTier)
        await h.start(coordinator)
        #expect(h.factory.providersMade(for: F.github) == 1)

        try h.credentials.save(.bearer("rotated-token"), for: F.github)
        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<6 { group.addTask { await coordinator.accountsDidChange() } }
        }
        #expect(h.factory.providersMade(for: F.github) == 2, "one replacement syncer, no orphans")
        await h.clock.waitForSleepers(1)
        await coordinator.stop()
    }

    /// A cycle cancelled by a stop must not overwrite the state of the cycle the restart began.
    @Test func cancelledCycleDoesNotClobberTheRestartedCycle() async throws {
        let h = try await SyncHarness()
        let remote = h.remote()
        remote.put(F.snapshot(F.crKey()))
        let coordinator = await h.makeCoordinator(configuration: SyncHarness.fastRecentTier)
        await h.start(coordinator)

        // Every list call of the first cycle must be parked before the restart: one arriving later would never be
        // released, and the test would wait forever for the refresh (seen once under load).
        let firstCycleLists = remote.listCalls
        #expect(firstCycleLists >= 1)
        remote.listGate.arm()
        let refresh = Task { await coordinator.refresh(account: F.github) }
        await remote.listGate.waitForParked(firstCycleLists)
        try #require(remote.listGate.parkedCount == firstCycleLists)

        // Disabled and enabled again while the first cycle waits on its listings.
        await coordinator.setAccountEnabled(F.github, enabled: false)
        await coordinator.setAccountEnabled(F.github, enabled: true)
        await remote.listGate.waitForParked(firstCycleLists + 1)

        // The first (cancelled) cycle unwinds while the second is still listing.
        remote.listGate.release(firstCycleLists)
        await refresh.value
        let state = await coordinator.statuses().first { $0.account == F.github }?.state
        #expect(state == .syncing, "the restarted cycle is still running")

        remote.listGate.releaseAll()
        await h.clock.waitForSleepers(1)
        let after = await coordinator.statuses().first { $0.account == F.github }?.state
        #expect(after == .ok)
        await coordinator.stop()
    }
}
