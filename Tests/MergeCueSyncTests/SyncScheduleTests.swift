import Foundation
import MergeCueCore
import Testing
@testable import MergeCueSync

/// Pure scheduling arithmetic (DECISIONS D35, D36, strict interval) and the per-change-request schedule.
@Suite("Sync schedule")
struct SyncScheduleTests {
    typealias F = SyncFixture
    let now = F.at(100)
    let config = SyncConfiguration.deterministic

    // MARK: Defaults

    @Test func defaultsNeverGoFasterThanTheListInterval() {
        let d = SyncConfiguration.default
        #expect(d.listInterval == 900)
        #expect(d.terminalRetryOnReturnAfter == 900)
        #expect(d.idleAfter == 3_600)
        #expect(d.idleDetailCycles == 2)
        #expect(d.stuckCheckAfter == 7_200)
        #expect(d.changeRequestBackoffCycles == [1, 2, 4])
        #expect(d.rateLimitFallback == [300, 900, 3600])
        #expect(d.requestBudget(for: .github) == 1500)
        #expect(d.requestBudget(for: .gitlab) == 1000)
        #expect(d.requestBudget(for: .bitbucketCloud) == 500)
        #expect(d.backoffBase == 900)
        #expect(d.backoffCap == 3_600)
        #expect(d.hydrateConcurrency == 3)
    }

    // MARK: Detail tiers

    @Test func detailTiersByTimeSinceLastChange() {
        func interval(_ age: TimeInterval, hot: Bool = false, pending: Bool = false, slowdown: Double = 1) -> TimeInterval {
            SyncSchedule.detailInterval(sinceChange: age, isHot: hot, checksPending: pending, slowdown: slowdown, configuration: config)
        }
        #expect(interval(0) == 900, "recent: every cycle, never faster than the 15-minute interval")
        #expect(interval(3_599) == 900)
        #expect(interval(3_600) == 1_800, "idle: every second cycle")
        #expect(interval(86_400) == 1_800)
        #expect(interval(86_400, hot: true) == 900, "an active task: every cycle, not faster")
        #expect(interval(86_400, pending: true) == 900, "running checks: every cycle, not faster")
        #expect(interval(0, hot: true) == 900)
        #expect(interval(86_400, slowdown: 4) == 7_200, "budget pressure slows every tier")
        #expect(interval(0, slowdown: 0.5) == 900, "slowdown never speeds up")
    }

    @Test func detailTiersScaleWithTheAccountsRefreshInterval() {
        func interval(_ age: TimeInterval, every list: TimeInterval, pending: Bool = false) -> TimeInterval {
            SyncSchedule.detailInterval(sinceChange: age, isHot: false, checksPending: pending, listInterval: list, configuration: config)
        }
        // Every 5 min: recent and quiet 5 min, idle 10 min.
        #expect([interval(0, every: 300), interval(900, every: 300), interval(7_200, every: 300)] == [300, 300, 600])
        // Every hour: 1 h, idle 2 h; running checks every hour too.
        #expect([interval(0, every: 3_600), interval(900, every: 3_600), interval(7_200, every: 3_600)] == [3_600, 3_600, 7_200])
        #expect(interval(7_200, every: 3_600, pending: true) == 3_600)
        let manual = Account(
            id: F.github, instance: .githubCom, username: "me", authMethod: .personalAccessToken,
            connectedAt: F.at(0), refreshInterval: .manual
        )
        #expect(SyncSchedule.listInterval(for: manual, configuration: config) == nil)
        var hourly = manual
        hourly.refreshInterval = .oneHour
        #expect(SyncSchedule.listInterval(for: hourly, configuration: config) == 3_600)
        hourly.refreshInterval = nil
        #expect(SyncSchedule.listInterval(for: hourly, configuration: config) == config.listInterval)
    }

    @Test func changeRequestBackoffLadder() {
        let delays = (1...5).map { SyncSchedule.changeRequestBackoff(failures: $0, configuration: config) }
        #expect(delays == [900, 1_800, 3_600, 3_600, 3_600], "1, 2, then 4 cycles")
        #expect(SyncSchedule.changeRequestBackoff(failures: 1, listInterval: 3_600, configuration: config) == 3_600)
    }

    @Test func budgetSlowdown() {
        #expect(SyncSchedule.budgetSlowdown(used: 0, budget: 500, configuration: config) == 1)
        #expect(SyncSchedule.budgetSlowdown(used: 374, budget: 500, configuration: config) == 1)
        #expect(SyncSchedule.budgetSlowdown(used: 375, budget: 500, configuration: config) == 2)
        #expect(SyncSchedule.budgetSlowdown(used: 500, budget: 500, configuration: config) == 4)
        #expect(SyncSchedule.budgetSlowdown(used: 10_000, budget: nil, configuration: config) == 1)
    }

    // MARK: Account failures

    @Test func backoffIsExponentialCappedAndNeverSoonerThanTheInterval() {
        func delay(_ state: AccountSyncState, _ failures: Int, every list: TimeInterval? = 900) -> TimeInterval? {
            SyncSchedule.failureDelay(state: state, consecutiveFailures: failures, now: now, listInterval: list, configuration: config)
        }
        #expect((1...5).map { delay(.offline, $0) } == [900, 1_800, 3_600, 3_600, 3_600])
        #expect(delay(.error("x"), 100) == 3_600)
        #expect(delay(.permissionDenied("x"), 1) == 900)
        #expect(delay(.offline, 1, every: 300) == 900, "the base is 15 min even for a faster interval")
        #expect(delay(.offline, 4, every: 7_200) == 7_200, "never sooner than a longer interval")
        #expect(delay(.offline, 1, every: nil) == nil, "Manually only: no automatic retry")
        #expect(delay(.ok, 0) == nil)
    }

    @Test func rateLimitHonoursResetElseFallbackLadder() {
        func delay(_ state: AccountSyncState, _ failures: Int, every list: TimeInterval = 900) -> TimeInterval? {
            SyncSchedule.failureDelay(state: state, consecutiveFailures: failures, now: now, listInterval: list, configuration: config)
        }
        #expect(delay(.rateLimited(until: F.at(2_000)), 1) == 1_900)
        #expect(delay(.rateLimited(until: F.at(500)), 1) == 900, "a near reset still waits one interval")
        #expect(delay(.rateLimited(until: F.at(500)), 1, every: 300) == 400)
        #expect((1...4).map { delay(.rateLimited(until: nil), $0) } == [900, 900, 3_600, 3_600])
        #expect((1...4).map { delay(.rateLimited(until: nil), $0, every: 60) } == [300, 900, 3_600, 3_600])
        #expect(delay(.authExpired, 1) == nil)
        #expect(delay(.paused, 0) == nil)
    }

    @Test func jitterStaysInBounds() {
        var config = config
        config.jitterFraction = 0.1
        #expect(SyncSchedule.listDelay(configuration: config, jitterSample: 0) == 900, "jitter never checks early")
        let high = SyncSchedule.listDelay(configuration: config, jitterSample: 0.999)
        #expect(high < 990 && high > 989.8)
        // Rate limits are never retried early.
        let limited = SyncSchedule.failureDelay(
            state: .rateLimited(until: F.at(1_700)), consecutiveFailures: 1, now: now, listInterval: 900,
            configuration: config, jitterSample: 0
        )
        #expect(limited == 1_600)
    }

    // MARK: ChangeRequestSchedule

    @Test func newSnapshotsAreSeededFromTheirOwnActivity() {
        var schedule = ChangeRequestSchedule()
        let old = F.snapshot(F.crKey(number: 1), updatedAt: F.at(-86_400), fetchedAt: F.at(-60))
        let fresh = F.snapshot(F.crKey(number: 2), updatedAt: F.at(-120), fetchedAt: F.at(-60))
        schedule.seed(from: [old, fresh])
        let hints = ScheduleHints(now: now)
        #expect(schedule.dueDate(schedule.tracker(old.key)!, hints: hints, configuration: config) == F.at(-60 + 1_800))
        #expect(schedule.dueDate(schedule.tracker(fresh.key)!, hints: hints, configuration: config) == F.at(-60 + 900))
        #expect(schedule.dueKeys(hints: hints, configuration: config).isEmpty, "recent: due one interval after its last fetch")
        var hot = hints
        hot.hotKeys = [old.key, fresh.key]
        #expect(schedule.dueKeys(hints: hot, configuration: config).isEmpty, "an active task never makes a CR due early")
        #expect(schedule.dueDate(schedule.tracker(old.key)!, hints: hot, configuration: config) == F.at(-60 + 900))
    }

    @Test func changesMoveTheLastChangeAndFailuresBackOff() {
        var schedule = ChangeRequestSchedule()
        let key = F.crKey()
        let first = F.snapshot(key, updatedAt: F.at(-86_400))
        schedule.recordSuccess(first, previous: nil, now: now)
        #expect(schedule.tracker(key)?.lastChangedAt == F.at(-86_400), "first sight: its own activity time")
        schedule.recordSuccess(first, previous: first, now: F.at(200))
        #expect(schedule.tracker(key)?.lastChangedAt == F.at(-86_400), "unchanged")
        let thread = F.threadKey(key)
        let commented = { var s = first; s.threads = [F.thread(thread, comments: [F.comment("c1", at: 250)])]; return s }()
        schedule.recordSuccess(commented, previous: first, now: F.at(300))
        #expect(schedule.tracker(key)?.lastChangedAt == F.at(300), "new activity")

        schedule.recordFailure(first.summary, error: .server(status: 502, message: ""), listVersion: "v1", now: F.at(400))
        let hints = ScheduleHints(now: F.at(400))
        #expect(schedule.dueDate(schedule.tracker(key)!, hints: hints, configuration: config) == F.at(1_300))
        schedule.recordFailure(first.summary, error: .server(status: 502, message: ""), listVersion: "v1", now: F.at(1_300))
        #expect(schedule.dueDate(schedule.tracker(key)!, hints: hints, configuration: config) == F.at(3_100))
        #expect(schedule.errors(listInterval: 900, configuration: config).first?.nextRetryAt == F.at(3_100))
        #expect(schedule.errors(listInterval: 900, configuration: config).first?.isTerminal == false)
        #expect(schedule.errors(listInterval: nil, configuration: config).first?.nextRetryAt == nil, "Manually only")
    }

    /// D80: a manual refresh re-reads open CRs not read in the last few minutes, even when their listing is unchanged
    /// (a submitted Bitbucket review moves no listing indicator), and marks the snapshots it hands the adapter.
    @Test func aManualRefreshReReadsOpenCRsNotReadRecently() {
        var schedule = ChangeRequestSchedule()
        let key = F.crKey()
        let snapshot = F.snapshot(key, updatedAt: F.at(-86_400))
        schedule.recordSuccess(snapshot, previous: nil, now: F.at(0))
        func should(at seconds: TimeInterval, manual: Bool) -> Bool {
            var hints = ScheduleHints(now: F.at(seconds))
            hints.isManualRefresh = manual
            return schedule.shouldHydrate(listed: snapshot.summary, listVersion: "v1", storedListVersion: "v1", hasSnapshot: true,
                                          hints: hints, configuration: config)
        }
        #expect(!should(at: 60, manual: true), "read a minute ago: a repeated Refresh stays cheap")
        #expect(should(at: ChangeRequestSchedule.manualRefreshMinAge + 1, manual: true))
        #expect(!should(at: ChangeRequestSchedule.manualRefreshMinAge + 1, manual: false), "automatic cycles keep their slots")

        let marked = SyncCycle.markedForRefresh([key: snapshot])
        #expect(marked[key]?.nativeRefs[ChangeRequestSnapshot.refreshRequestedRef] == "1")
        #expect(snapshot.nativeRefs[ChangeRequestSnapshot.refreshRequestedRef] == nil, "the stored snapshot is untouched")
    }

    @Test func terminalFailuresStopUntilTheListVersionChangesOrAReset() {
        var schedule = ChangeRequestSchedule()
        let summary = F.summary(F.crKey())
        let hints = ScheduleHints(now: now)
        let hydrate1 = schedule.shouldHydrate(listed: summary, listVersion: "v1", storedListVersion: nil, hasSnapshot: false, hints: hints, configuration: config)
        #expect(hydrate1)
        schedule.recordFailure(summary, error: .notFound("gone"), listVersion: "v1", now: now)
        let later = ScheduleHints(now: F.at(100_000))
        let hydrate2 = schedule.shouldHydrate(listed: summary, listVersion: "v1", storedListVersion: nil, hasSnapshot: false, hints: later, configuration: config)
        #expect(!hydrate2)
        #expect(schedule.earliestDue(hints: later, configuration: config) == nil)
        #expect(schedule.errors(listInterval: 900, configuration: config).map(\.code) == ["not_found"])
        #expect(schedule.errors(listInterval: 900, configuration: config).first?.isTerminal == true)
        let hydrate3 = schedule.shouldHydrate(listed: summary, listVersion: "v2", storedListVersion: nil, hasSnapshot: false, hints: later, configuration: config)
        #expect(hydrate3)

        schedule.recordFailure(summary, error: .forbidden(missingScope: nil, message: "SAML"), listVersion: "v2", now: F.at(100_000))
        // Return/focus only resets terminal failures older than a threshold (here 5 min).
        schedule.resetFailures(now: F.at(100_100), terminalOlderThan: 300)
        #expect(schedule.tracker(summary.key)?.isTerminal == true)
        schedule.resetFailures(now: F.at(100_400), terminalOlderThan: 300)
        #expect(schedule.tracker(summary.key)?.isTerminal == false)
        let hydrate4 = schedule.shouldHydrate(listed: summary, listVersion: "v2", storedListVersion: nil, hasSnapshot: false, hints: later, configuration: config)
        #expect(hydrate4)
        #expect(schedule.errors(listInterval: 900, configuration: config).isEmpty)
    }

    @Test func requestLedgerIsARollingHour() {
        let ledger = ProviderRequestLedger()
        let a = F.github, b = F.gitlab
        for second in 0..<100 { ledger.record(a, at: F.at(TimeInterval(second))) }
        ledger.record(b, at: F.at(0))
        #expect(ledger.count(a, now: F.at(100)) == 100)
        #expect(ledger.count(b, now: F.at(100)) == 1)
        #expect(ledger.count(a, now: F.at(3_650)) == 49)
        #expect(ledger.count(a, now: F.at(3_700)) == 0)
        ledger.reset(b)
        #expect(ledger.count(b, now: F.at(100)) == 0)
    }
}
