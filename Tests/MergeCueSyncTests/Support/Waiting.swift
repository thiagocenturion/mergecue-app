import Foundation
import MergeCueCore
import Testing

/// Bounded, time-based waits for the sync suites.
///
/// Bare `Task.yield()` loops starve when the whole test suite runs in parallel on a loaded machine (the scheduled
/// task may not get a thread within N yields), and an unbounded wait turns a missed wake-up into a hung test run.
/// These helpers poll on real time with a generous deadline instead: fast when the machine is idle, patient when
/// it is busy, and they fail with a message instead of hanging.
enum Waiting {
    /// Long enough for a starved executor under `swift test --parallel`; only reached when something is broken.
    static let deadline: Duration = .seconds(30)

    /// Polls `condition` until it holds or `timeout` elapses. Returns whether it held.
    static func until(
        timeout: Duration = deadline,
        _ condition: () async -> Bool
    ) async -> Bool {
        if await condition() { return true }
        // Cheap first: most conditions hold after a few scheduler turns.
        for _ in 0..<50 {
            await Task.yield()
            if await condition() { return true }
        }
        let clock = ContinuousClock()
        let end = clock.now + timeout
        while clock.now < end {
            try? await Task.sleep(for: .milliseconds(1))
            if await condition() { return true }
        }
        return await condition()
    }

    /// Lets other tasks run for a short real-time window. Only for checks that something did NOT happen, where
    /// there is no event to wait for; it never makes a test fail on a slow machine (the check just gets weaker).
    static func settle(for duration: Duration = .milliseconds(50)) async {
        for _ in 0..<50 { await Task.yield() }
        try? await Task.sleep(for: duration)
    }
}

extension TestClock {
    /// Waits until at least `count` tasks sleep on this clock, bounded by real time: records an issue instead of
    /// hanging when the code under test never goes back to sleep.
    func waitForSleepers(
        _ count: Int,
        timeout: Duration = Waiting.deadline,
        sourceLocation: SourceLocation = #_sourceLocation
    ) async {
        let reached = await Waiting.until(timeout: timeout) { pendingSleeperCount >= count }
        if !reached {
            Issue.record(
                "expected \(count) sleeper(s) on the test clock, found \(pendingSleeperCount)",
                sourceLocation: sourceLocation
            )
        }
    }
}
