import Foundation
import MergeCueCore
import MergeCueStore
import Testing
@testable import MergeCueSync

/// A change request that leaves the lists is read once to learn whether it merged or closed (D81). When that read
/// fails for a transient reason it must be kept and retried, never forgotten (D97).
@Suite("Departed change requests")
struct SyncDepartureTests {
    typealias F = SyncFixture

    @Test(arguments: [
        ProviderError.server(status: 502, message: "bad gateway"),
        ProviderError.decoding("unexpected merged payload"),
    ])
    func transientDepartureFailureKeepsTheChangeRequestAndRetries(_ failure: ProviderError) async throws {
        let h = try await SyncHarness()
        let remote = h.remote()
        let cr = F.crKey(number: 42)
        remote.put(F.snapshot(cr))
        let coordinator = await h.makeCoordinator(configuration: SyncHarness.fastRecentTier)
        await h.start(coordinator)
        let cursorBefore = try await h.database.cursor(account: F.github)[SyncCycle.listVersionPrefix + cr.id]
        #expect(cursorBefore != nil)

        // Merged on the provider, but every read of it fails for now.
        remote.setHydrateError(failure, for: cr)
        remote.update(cr) { $0 = $0.touched(60); $0.summary.state = .merged }
        await h.advance(30)
        await h.advance(30)
        await h.advance(60)
        let kept = try #require(try await h.database.snapshot(cr), "a departed CR whose read failed must stay stored")
        #expect(kept.summary.state == .open)
        #expect(try await h.database.cursor(account: F.github)[SyncCycle.listVersionPrefix + cr.id] == cursorBefore)
        #expect(try await !h.events(cr).contains { $0.type == .merged })
        #expect(h.notifier.delivered.isEmpty)
        let failedReads = remote.hydrateCalls(cr)
        #expect(failedReads >= 2, "the departure read is retried")

        // The provider answers again: the merge is stored and announced.
        remote.setHydrateError(nil, for: cr)
        await h.advance(120)
        await h.advance(120)
        await coordinator.stop()
        let merged = try #require(try await h.database.snapshot(cr))
        #expect(merged.summary.state == .merged)
        #expect(try await h.events(cr).contains { $0.type == .merged })
        #expect(h.notifier.delivered.contains { $0.title.hasPrefix("Merged · ") })
    }

    @Test func notFoundDepartureStillForgetsTheChangeRequest() async throws {
        let h = try await SyncHarness()
        let remote = h.remote()
        let cr = F.crKey(number: 7)
        remote.put(F.snapshot(cr))
        let coordinator = await h.makeCoordinator(configuration: SyncHarness.fastRecentTier)
        await h.start(coordinator)
        remote.delete(cr)
        await h.advance(30)
        await h.advance(30)
        await coordinator.stop()
        #expect(try await h.database.snapshot(cr) == nil)
    }
}
