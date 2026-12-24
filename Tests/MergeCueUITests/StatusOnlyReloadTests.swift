import Foundation
import MergeCueCore
import MergeCueEngine
import Synchronization
import Testing
@testable import MergeCueUI

/// BP-M7 (c), D115: a burst of nothing but `.syncStatus` changes re-reads the statuses, not the whole snapshot.
@Suite("Status-only reload (BP-M7 c)", .serialized)
struct StatusOnlyReloadTests {
    /// Real-time polling with a generous deadline (never bare yields: they starve under a parallel run).
    func waitUntil(_ condition: () async -> Bool) async -> Bool {
        let clock = ContinuousClock()
        let end = clock.now + .seconds(30)
        while clock.now < end {
            if await condition() { return true }
            try? await Task.sleep(for: .milliseconds(2))
        }
        return await condition()
    }

    @Test func aStatusOnlyChangeReadsJustTheStatusesAndMatchesAFullLoad() async throws {
        let harness = try await DemoBackendHarness.start()
        defer { Task { await harness.stop() } }
        let backend = harness.backend
        let engine = backend.runtime.engine
        let previous = await backend.loadState()

        // Engine-side: pausing notifications emits only `.syncStatus` (nobody subscribed here, so note it by hand).
        let until = Date(timeIntervalSinceNow: 3_600).rounded()
        try await engine.setNotificationsPaused(until: until)
        // Background agent detection may announce a local change (a full reload) at any moment: retry until one
        // burst is status-only.
        var fast: AppState?
        for _ in 0..<100 where fast == nil {
            let before = await backend.reloadCounts
            await backend.noteEngineChange(.syncStatus)
            await backend.noteEngineChange(.syncStatus)
            let state = await backend.loadState()
            let after = await backend.reloadCounts
            if after.statusOnly == before.statusOnly + 1 {
                #expect(after.full == before.full, "no full snapshot")
                fast = state
            } else {
                try await Task.sleep(for: .milliseconds(20))
            }
        }
        let status = try #require(fast, "a status-only burst never took the status-only path")
        #expect(status.notificationsPausedUntil == until)
        #expect(status.changeRequests == previous.changeRequests, "the rest is reused")

        // The fields it re-reads match a full snapshot.
        await backend.markFullReload()
        let before = await backend.reloadCounts
        let full = await backend.loadState()
        #expect(await backend.reloadCounts.full == before.full + 1)
        #expect(status.accounts.map(\.id) == full.accounts.map(\.id))
        #expect(status.notificationsPausedUntil == full.notificationsPausedUntil)
        #expect(status.notificationPreferences == full.notificationPreferences)
        #expect(status.trackingPreferences == full.trackingPreferences)
        #expect(status.quietHours == full.quietHours)
    }

    @Test func anyOtherChangeCommandOrLocalChangeReloadsEverything() async throws {
        let harness = try await DemoBackendHarness.start()
        defer { Task { await harness.stop() } }
        let backend = harness.backend
        _ = await backend.loadState()

        // A mixed burst.
        await backend.noteEngineChange(.syncStatus)
        await backend.noteEngineChange(.attention)
        await backend.noteEngineChange(.syncStatus)
        #expect(await backend.pendingReload == .full)
        var before = await backend.reloadCounts
        _ = await backend.loadState()
        #expect(await backend.reloadCounts.full == before.full + 1)

        // A reload nobody announced (the model's own) reads everything.
        before = await backend.reloadCounts
        _ = await backend.loadState()
        #expect(await backend.reloadCounts.full == before.full + 1)

        // A command: the model reloads right after it, maybe before the engine's signal arrives.
        await backend.noteEngineChange(.syncStatus)
        _ = try await backend.perform(.pauseNotifications(until: nil))
        #expect(await backend.pendingReload == .full)
        _ = await backend.loadState()

        // A local change (agents).
        await backend.noteEngineChange(.syncStatus)
        await backend.notifyLocalChange()
        #expect(await backend.pendingReload == .full)
    }

    @Test func theChangeStreamRecordsTheKindBeforeSignalling() async throws {
        let harness = try await DemoBackendHarness.start()
        defer { Task { await harness.stop() } }
        let backend = harness.backend
        let engine = backend.runtime.engine
        let signals = Mutex(0)
        let stream = backend.changes()
        let consumer = Task { for await _ in stream { signals.withLock { $0 += 1 } } }
        defer { consumer.cancel() }
        // The forwarder subscribes to the engine asynchronously: send until it is listening.
        let listening = await waitUntil {
            await engine.forwardExternalChange(.attention)
            try? await Task.sleep(for: .milliseconds(5))
            return signals.withLock { $0 } > 0
        }
        #expect(listening)
        #expect(await backend.pendingReload == .full)
        _ = await backend.loadState()
        await engine.forwardExternalChange(.syncStatus)
        // `.statusOnly`, or `.full` if the demo's own first sync reported something else meanwhile.
        #expect(await waitUntil { await backend.pendingReload != .none })
    }

    /// Prints full vs status-only reload timings. Opt-in: `MERGECUE_BENCH=1 swift test --filter StatusOnlyReload`.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["MERGECUE_BENCH"] == "1"))
    func benchFullVersusStatusOnly() async throws {
        let harness = try await DemoBackendHarness.start()
        defer { Task { await harness.stop() } }
        let backend = harness.backend
        _ = await backend.loadState()
        let clock = ContinuousClock()
        var full: [Duration] = []
        var status: [Duration] = []
        for _ in 0..<20 {
            await backend.markFullReload()
            full.append(await clock.measure { _ = await backend.loadState() })
            await backend.noteEngineChange(.syncStatus)
            status.append(await clock.measure { _ = await backend.loadState() })
        }
        full.sort()
        status.sort()
        let state = await backend.loadState()
        print("BENCH loadState (demo: \(state.attention.count) attention, \(state.changeRequests.count) PRs, \(state.tasks.count) tasks): full median \(full[10]), status-only median \(status[10])")
    }
}

private extension Date {
    /// Whole seconds (the settings store round-trips dates through JSON).
    func rounded() -> Date { Date(timeIntervalSince1970: timeIntervalSince1970.rounded()) }
}
