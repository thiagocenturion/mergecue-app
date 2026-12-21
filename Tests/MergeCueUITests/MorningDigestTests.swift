import Foundation
import MergeCueCore
import Testing
@testable import MergeCueUI

/// D116: one calm notification a day with what needs you.
@MainActor
@Suite("Morning digest")
struct MorningDigestTests {
    let calendar = Calendar.current

    /// Preview data with nothing holding the digest back, and every account synced a minute ago.
    func readyState() -> AppState {
        var state = previewState()
        state.quietHours = nil
        state.notificationsPausedUntil = nil
        state.trackingPreferences.autoSyncSchedule = AutoSyncSchedule()
        for index in state.accounts.indices {
            state.accounts[index].status.autoSyncPause = nil
            state.accounts[index].status.lastSuccessAt = testNow.addingTimeInterval(-60)
        }
        return state
    }

    /// The digest due at `minutesBefore` minutes before `testNow` (13:45 local).
    func settings(dueMinutesBeforeNow minutesBefore: Int, isOn: Bool = true) -> MorningDigestSettings {
        let minute = calendar.component(.hour, from: testNow) * 60 + calendar.component(.minute, from: testNow) - minutesBefore
        return MorningDigestSettings(isOn: isOn, minute: minute)
    }

    func decide(_ state: AppState, _ settings: MorningDigestSettings, lastDay: String? = nil, now: Date = testNow) -> MorningDigest.Decision {
        MorningDigest.decide(now: now, settings: settings, lastSentDay: lastDay, state: state, calendar: calendar)
    }

    @Test func sendsOnceADayInsideTheWindow() {
        let state = readyState()
        let today = DayKey.of(testNow, calendar: calendar)
        #expect(decide(state, settings(dueMinutesBeforeNow: 5)) == .send)
        #expect(decide(state, settings(dueMinutesBeforeNow: 5), lastDay: today) == .wait(.alreadySent))
        #expect(decide(state, settings(dueMinutesBeforeNow: -5)) == .wait(.beforeTime))
        #expect(decide(state, settings(dueMinutesBeforeNow: 5, isOn: false)) == .wait(.off))
        // A Mac asleep all morning: no afternoon "morning" digest.
        #expect(decide(state, settings(dueMinutesBeforeNow: 5 * 60)) == .wait(.missedToday))
    }

    @Test func respectsDaysOffQuietHoursAndPauses() throws {
        var state = readyState()
        let due = settings(dueMinutesBeforeNow: 5)

        var weekendOn = state
        weekendOn.trackingPreferences.autoSyncSchedule.pauseOnWeekends = true
        #expect(decide(weekendOn, due) == (calendar.isDateInWeekend(testNow) ? .wait(.dayOff) : .send))

        var holiday = state
        holiday.accounts[0].status.autoSyncPause = AutoSyncPause(reason: .holiday("Founders Day"), until: nil)
        #expect(decide(holiday, due) == .wait(.dayOff))

        var manualSyncPause = state
        manualSyncPause.accounts[0].status.autoSyncPause = AutoSyncPause(reason: .manual, until: nil)
        #expect(decide(manualSyncPause, due) == .send, "a paused sync is not a day off")

        var paused = state
        paused.notificationsPausedUntil = testNow.addingTimeInterval(600)
        #expect(decide(paused, due) == .wait(.notificationsPaused))
        #expect(decide(paused, due, now: testNow.addingTimeInterval(601)) == .send, "sent once the pause ends")

        state.quietHours = QuietHours(startMinute: due.minute - 30, endMinute: due.minute + 15, timeZoneID: calendar.timeZone.identifier)
        #expect(decide(state, due) == .wait(.quietHours))
        #expect(decide(state, due, now: testNow.addingTimeInterval(11 * 60)) == .send, "after quiet hours, still the same morning")

        var noAccounts = readyState()
        noAccounts.accounts = []
        #expect(decide(noAccounts, due) == .wait(.noAccounts))
    }

    @Test func waitsForTheMorningSyncButNotForever() {
        var state = readyState()
        let due = settings(dueMinutesBeforeNow: 5)
        for index in state.accounts.indices {
            state.accounts[index].status.lastSuccessAt = testNow.addingTimeInterval(-10 * 3_600) // last night
        }
        #expect(decide(state, due) == .wait(.waitingForSync))
        #expect(decide(state, settings(dueMinutesBeforeNow: 31)) == .send, "an account that can't sync doesn't hold it back")
    }

    @Test func summarySaysWhatNeedsYou() {
        let state = readyState()
        let sections = PopoverDerivation.derive(from: state, now: testNow)
        let summary = MorningDigest.summary(state: state, sections: sections)
        #expect(summary.needsYou == NeedsYouCount(sections).total)
        #expect(summary.readyToReview + summary.readyToMerge == sections.ready.count)
        let red = state.changeRequests.filter {
            $0.summary.state == .open && $0.summary.involvement.contains(.authored) && $0.aggregateCheckState == .failing
        }.count
        #expect(summary.redBuilds == red)

        let line = MorningDigestSummary(needsYou: 3, readyToReview: 2, readyToMerge: 0, redBuilds: 1, oldestWaitingSince: nil).line
        #expect(line == "3 need you · 2 ready to review · 1 red build")
        #expect(MorningDigestSummary(needsYou: 1, readyToReview: 0, readyToMerge: 2, redBuilds: 2, oldestWaitingSince: nil).line
            == "1 needs you · 2 ready to merge · 2 red builds")
        let aging = MorningDigestSummary(needsYou: 1, readyToReview: 0, readyToMerge: 0, redBuilds: 0,
                                         oldestWaitingSince: testNow.addingTimeInterval(-26 * 3_600))
        #expect(aging.agingLine(now: testNow) == "Oldest waiting 26 h")
        #expect(MorningDigestSummary(needsYou: 0, readyToReview: 0, readyToMerge: 0, redBuilds: 0, oldestWaitingSince: nil).isEmpty)
        #expect(!line.contains("\u{2014}"))
    }

    @Test func theModelDeliversOnceOnItsTickAndPersistsTheSettings() async throws {
        let preferences = PreferenceStore.inMemory()
        let inbox = DigestInbox()
        var environment = EnvironmentRecorder().environment
        environment.preferences = preferences
        environment.deliverMorningDigest = { notification in await inbox.append(notification) }
        let model = AppModel(backend: MergeCuePreview.makeBackend(variant: .standard, now: testNow), environment: environment)
        await model.reload()
        #expect(model.morningDigest == .standard)

        model.morningDigest = settings(dueMinutesBeforeNow: 5)
        #expect(AppModel.loadMorningDigest(preferences) == model.morningDigest, "persisted")
        model.apply(readyState())
        model.tick()
        let waitEnd = ContinuousClock.now + .seconds(30)
        while inbox.items.isEmpty, ContinuousClock.now < waitEnd { try await Task.sleep(for: .milliseconds(5)) }
        let notification = try #require(inbox.items.first)
        #expect(notification.title == "Your morning in MergeCue")
        #expect(notification.body == MorningDigest.summary(state: model.state, sections: model.sections).line)
        #expect(preferences.load(UIPreferenceKeys.morningDigestLastDay) == DayKey.of(testNow, calendar: calendar))

        model.tick()
        try await Task.sleep(for: .milliseconds(20))
        #expect(inbox.items.count == 1, "once a day")

        model.sendMorningDigestNow()
        let again = ContinuousClock.now + .seconds(30)
        while inbox.items.count < 2, ContinuousClock.now < again { try await Task.sleep(for: .milliseconds(5)) }
        #expect(inbox.items.count == 2, "Send Now ignores the time")
    }
}

@MainActor
final class DigestInbox {
    var items: [MorningDigestNotification] = []
    func append(_ notification: MorningDigestNotification) { items.append(notification) }
}
