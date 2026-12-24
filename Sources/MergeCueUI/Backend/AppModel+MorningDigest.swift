import Foundation
import MergeCueCore
import MergeCueRuntime
import UserNotifications

/// The morning digest (D116): one calm notification a day with what needs you; clicking it opens the Inbox.
extension AppModel {
    /// Asked on every tick (30 s): delivers today's digest once it is due (see `MorningDigest.decide`). The day is
    /// marked before delivering, so a slow delivery never sends it twice; an empty summary marks it without a
    /// notification.
    func checkMorningDigest() {
        guard isLoaded else { return }
        let calendar = environment.calendar
        let lastDay = environment.preferences.load(UIPreferenceKeys.morningDigestLastDay)
        guard MorningDigest.decide(now: now, settings: morningDigest, lastSentDay: lastDay, state: state, calendar: calendar) == .send
        else { return }
        environment.preferences.save(UIPreferenceKeys.morningDigestLastDay, DayKey.of(now, calendar: calendar))
        deliverMorningDigest(MorningDigest.summary(state: state, sections: sections))
    }

    /// Settings › Notifications › Morning digest › "Send Now": today's digest right away, whatever the time.
    public func sendMorningDigestNow() {
        let summary = MorningDigest.summary(state: state, sections: sections)
        guard !summary.isEmpty else {
            showBanner(.neutral, "Nothing needs you right now, so the digest would stay quiet.")
            return
        }
        guard environment.deliverMorningDigest != nil else {
            showBanner(.neutral, "Digest: \(summary.line)")
            return
        }
        deliverMorningDigest(summary)
    }

    /// The notification for `summary` ("Demo · …" with demo data).
    func morningDigestNotification(_ summary: MorningDigestSummary) -> MorningDigestNotification {
        let title = "Your morning in MergeCue"
        return MorningDigestNotification(
            title: mode == .demo ? "Demo · \(title)" : title,
            subtitle: summary.agingLine(now: now),
            body: summary.line,
            day: DayKey.of(now, calendar: environment.calendar)
        )
    }

    private func deliverMorningDigest(_ summary: MorningDigestSummary) {
        guard !summary.isEmpty, let deliver = environment.deliverMorningDigest else { return }
        let notification = morningDigestNotification(summary)
        Task { await deliver(notification) }
    }

    static func loadMorningDigest(_ preferences: PreferenceStore) -> MorningDigestSettings {
        guard let stored = preferences.load(UIPreferenceKeys.morningDigest)?.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(MorningDigestSettings.self, from: stored) else { return .standard }
        return decoded
    }

    func saveMorningDigest() {
        guard morningDigest != .standard,
              let data = try? JSONEncoder().encode(morningDigest), let json = String(data: data, encoding: .utf8) else {
            environment.preferences.save(UIPreferenceKeys.morningDigest, nil)
            return
        }
        environment.preferences.save(UIPreferenceKeys.morningDigest, json)
    }
}

/// One morning digest, as posted to Notification Center.
public nonisolated struct MorningDigestNotification: Sendable, Hashable {
    /// `userInfo` key marking a digest: the app opens the Inbox when it is clicked.
    public static let userInfoKey = "mergecue.morning_digest"

    public var title: String
    public var subtitle: String?
    public var body: String
    /// `yyyy-MM-dd`: one digest per day replaces any earlier one of the same day.
    public var day: String

    public init(title: String, subtitle: String?, body: String, day: String) {
        self.title = title
        self.subtitle = subtitle
        self.body = body
        self.day = day
    }

    /// Posts it without sound (calm). Logs instead outside an app bundle (tests, snapshots, `swift run`).
    public static func deliver(_ notification: MorningDigestNotification) async {
        let log = MCLog(category: "ui")
        guard UserNotificationDeliverer.isAvailable else {
            log.notice("morning digest (not in an app bundle, not delivered): \(notification.body)")
            return
        }
        let content = UNMutableNotificationContent()
        content.title = notification.title
        if let subtitle = notification.subtitle { content.subtitle = subtitle }
        content.body = notification.body
        content.threadIdentifier = "mergecue.morning_digest"
        content.userInfo = [userInfoKey: true]
        content.interruptionLevel = .active
        let request = UNNotificationRequest(identifier: "digest_\(notification.day)", content: content, trigger: nil)
        do {
            try await UNUserNotificationCenter.current().add(request)
        } catch {
            log.error("Could not deliver the morning digest: \(error.localizedDescription)")
        }
    }
}
