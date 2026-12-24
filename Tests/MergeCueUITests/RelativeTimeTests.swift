import Foundation
@testable import MergeCueUI
import Testing

@Suite("Relative time labels")
struct RelativeTimeTests {
    @Test(arguments: [
        (0.5, "30 min ago"), (5, "5 h ago"),
        // Now is 17:00: 30 hours back is yesterday at 11:00, 42 hours back is the evening of the day before.
        (30, "yesterday"), (42, "2 days ago"), (72, "3 days ago"),
    ])
    func daysAreCalendarDays(hoursAgo: Double, expected: String) throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 22, hour: 17)))
        #expect(UIFormat.relative(from: now.addingTimeInterval(-hoursAgo * 3_600), now: now, calendar: calendar) == expected)
    }
}
