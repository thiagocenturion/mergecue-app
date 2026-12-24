import Foundation
import MergeCueCore

/// Settings › Notifications › Morning digest (D116): one local notification a day, at a chosen time, with what
/// needs you. Stored as a UI preference (`UIPreferenceKeys.morningDigest`).
public nonisolated struct MorningDigestSettings: Codable, Sendable, Hashable {
    public var isOn: Bool
    /// Minutes after local midnight (default 9:00).
    public var minute: Int

    public init(isOn: Bool = true, minute: Int = 9 * 60) {
        self.isOn = isOn
        self.minute = min(max(minute, 0), 24 * 60 - 1)
    }

    public static let standard = MorningDigestSettings()
}

/// What the digest says: "3 need you · 2 ready to review · 1 red build", and how long the oldest item has waited.
public nonisolated struct MorningDigestSummary: Sendable, Hashable {
    /// The one "needs you" number (B5): conversations plus tasks waiting for a decision.
    public var needsYou: Int
    /// Agent results waiting for your review.
    public var readyToReview: Int
    /// Pull requests approved and ready to merge.
    public var readyToMerge: Int
    /// Your own open pull requests whose checks fail.
    public var redBuilds: Int
    /// When the oldest "needs you" item started waiting.
    public var oldestWaitingSince: Date?

    public init(needsYou: Int, readyToReview: Int, readyToMerge: Int, redBuilds: Int, oldestWaitingSince: Date?) {
        self.needsYou = needsYou
        self.readyToReview = readyToReview
        self.readyToMerge = readyToMerge
        self.redBuilds = redBuilds
        self.oldestWaitingSince = oldestWaitingSince
    }

    /// Nothing worth a notification: the digest stays quiet (no "all caught up" alert).
    public var isEmpty: Bool { needsYou + readyToReview + readyToMerge + redBuilds == 0 }

    /// "3 need you · 2 ready to review · 1 ready to merge · 1 red build" (zero parts left out).
    public var line: String {
        var parts: [String] = []
        if needsYou > 0 { parts.append("\(needsYou) need\(needsYou == 1 ? "s" : "") you") }
        if readyToReview > 0 { parts.append("\(readyToReview) ready to review") }
        if readyToMerge > 0 { parts.append("\(readyToMerge) ready to merge") }
        if redBuilds > 0 { parts.append("\(redBuilds) red build\(redBuilds == 1 ? "" : "s")") }
        return parts.joined(separator: " · ")
    }

    /// "Oldest waiting 26 h" (nil when nothing needs you).
    public func agingLine(now: Date) -> String? {
        guard needsYou > 0, let since = oldestWaitingSince else { return nil }
        let hours = Int(max(0, now.timeIntervalSince(since)) / 3_600)
        switch hours {
        case 0: return "Oldest waiting less than an hour"
        case 1..<48: return "Oldest waiting \(hours) h"
        default: return "Oldest waiting \(hours / 24) days"
        }
    }
}

/// When the morning digest goes out and what it says. Pure: the model calls `decide` on its ticker.
public nonisolated enum MorningDigest {
    /// A Mac that is asleep or off for this long after the digest time skips today's digest (it is a morning
    /// summary, not an afternoon surprise).
    public static let window: TimeInterval = 4 * 3_600
    /// The digest waits for a sync this recent (relative to the digest time) so it doesn't report last night.
    public static let freshness: TimeInterval = 15 * 60
    /// ... but never longer than this after the digest time (an account that can't sync must not hold it back).
    public static let maxWaitForSync: TimeInterval = 30 * 60

    public enum Decision: Sendable, Hashable {
        /// Deliver now (or, with an empty summary, mark the day done without a notification).
        case send
        /// Not now; asked again on the next tick.
        case wait(WaitReason)
    }

    public enum WaitReason: Sendable, Hashable {
        case off, beforeTime, alreadySent, missedToday, noAccounts, dayOff, notificationsPaused, quietHours, waitingForSync
    }

    /// Whether the digest is due at `now`. `lastSentDay` is the `DayKey` of the last digest (sent or found empty).
    public static func decide(
        now: Date,
        settings: MorningDigestSettings,
        lastSentDay: String?,
        state: AppState,
        calendar: Calendar
    ) -> Decision {
        guard settings.isOn else { return .wait(.off) }
        let dueAt = dueTime(on: now, settings: settings, calendar: calendar)
        guard now >= dueAt else { return .wait(.beforeTime) }
        guard lastSentDay != DayKey.of(now, calendar: calendar) else { return .wait(.alreadySent) }
        guard now < dueAt.addingTimeInterval(window) else { return .wait(.missedToday) }
        guard !state.accounts.isEmpty else { return .wait(.noAccounts) }
        if isDayOff(now, state: state, calendar: calendar) { return .wait(.dayOff) }
        if state.notificationsPaused(at: now) { return .wait(.notificationsPaused) }
        if let quiet = state.quietHours, quiet.contains(now) { return .wait(.quietHours) }
        let lastSync = state.accounts.compactMap(\.status.lastSuccessAt).max() ?? .distantPast
        if lastSync < dueAt.addingTimeInterval(-freshness), now < dueAt.addingTimeInterval(maxWaitForSync) {
            return .wait(.waitingForSync)
        }
        return .send
    }

    /// Today's digest time in `calendar`'s time zone.
    public static func dueTime(on day: Date, settings: MorningDigestSettings, calendar: Calendar) -> Date {
        calendar.startOfDay(for: day).addingTimeInterval(TimeInterval(settings.minute * 60))
    }

    /// The weekend when "Pause on weekends" is on, or any day an account's automatic sync is paused for a weekend
    /// or a holiday (Settings › Accounts › Automatic sync).
    static func isDayOff(_ now: Date, state: AppState, calendar: Calendar) -> Bool {
        if state.trackingPreferences.autoSyncSchedule.pauseOnWeekends, calendar.isDateInWeekend(now) { return true }
        return state.accounts.contains { account in
            switch account.status.autoSyncPause?.reason {
            case .weekend?, .holiday?: true
            default: false
            }
        }
    }

    /// The counts from the popover's sections (the same numbers as the menu bar and the Inbox) and the change
    /// requests.
    public static func summary(state: AppState, sections: PopoverSections) -> MorningDigestSummary {
        var readyToReview = 0
        var readyToMerge = 0
        for item in sections.ready {
            switch item.source {
            case .task: readyToReview += 1
            case .attention: readyToMerge += 1
            }
        }
        let redBuilds = state.changeRequests.filter {
            $0.summary.state == .open && $0.summary.involvement.contains(.authored) && $0.aggregateCheckState == .failing
        }.count
        return MorningDigestSummary(
            needsYou: NeedsYouCount(sections).total,
            readyToReview: readyToReview,
            readyToMerge: readyToMerge,
            redBuilds: redBuilds,
            oldestWaitingSince: sections.needsYou.map(\.date).min()
        )
    }
}
