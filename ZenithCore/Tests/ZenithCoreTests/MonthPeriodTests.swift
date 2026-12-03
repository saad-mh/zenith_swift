import Foundation
import Testing
import ZenithCore

/// Port of the Android `MonthPeriodTest`, plus daylight saving and a month starting on the 28th.
struct MonthPeriodTests {
    private static func calendar(_ zone: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: zone)!
        return calendar
    }

    private let kolkata = calendar("Asia/Kolkata")

    private func date(_ year: Int, _ month: Int, _ day: Int, _ calendar: Calendar) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day))!
    }

    private func period(_ year: Int, _ month: Int, _ day: Int, startDay: Int) -> MonthPeriod {
        .containing(date(year, month, day, kolkata), startDay: startDay, calendar: kolkata)
    }

    @Test func calendarMonthWhenStartDayIsOne() {
        let p = period(2026, 2, 15, startDay: 1)
        #expect(p.startDate == date(2026, 2, 1, kolkata))
        #expect(p.endDate == date(2026, 3, 1, kolkata))
        #expect(p.days == 28)
    }

    @Test func dateBeforeStartDayBelongsToPreviousPeriod() {
        let p = period(2026, 2, 10, startDay: 15)
        #expect(p.startDate == date(2026, 1, 15, kolkata))
        #expect(p.endDate == date(2026, 2, 15, kolkata))
    }

    @Test func startDayItselfBelongsToTheNewPeriod() {
        let p = period(2026, 2, 15, startDay: 15)
        #expect(p.startDate == date(2026, 2, 15, kolkata))
        #expect(p.endDate == date(2026, 3, 15, kolkata))
    }

    @Test func startDayIsCappedAt28() {
        #expect(period(2026, 2, 27, startDay: 31).startDate == date(2026, 1, 28, kolkata))
    }

    @Test func startingOnThe28thCrossesFebruaryAndTheYear() {
        let february = period(2026, 2, 28, startDay: 28)
        #expect(february.endDate == date(2026, 3, 28, kolkata))
        #expect(february.days == 28)
        let january = period(2027, 1, 3, startDay: 28)
        #expect(january.startDate == date(2026, 12, 28, kolkata))
        #expect(january.endDate == date(2027, 1, 28, kolkata))
    }

    @Test func boundariesAreStartInclusiveEndExclusive() {
        let p = period(2026, 2, 10, startDay: 1)
        let start = date(2026, 2, 1, kolkata).millis
        let end = date(2026, 3, 1, kolkata).millis
        #expect(p.contains(start))
        #expect(!p.contains(start - 1))
        #expect(p.contains(end - 1))
        #expect(!p.contains(end))
    }

    @Test func previousAndNextStepOneMonth() {
        let february = period(2026, 2, 20, startDay: 15)
        #expect(february.previous(calendar: kolkata).startDate == date(2026, 1, 15, kolkata))
        #expect(february.next(calendar: kolkata).startDate == date(2026, 3, 15, kolkata))
        #expect(february.endMillis == february.next(calendar: kolkata).startMillis)
    }

    @Test func steppingKeepsTheCalendarDayWhenTheTimeZoneChanges() {
        let utc = Self.calendar("UTC")
        let previous = period(2026, 2, 10, startDay: 1).previous(calendar: utc)
        #expect(previous.startDate == date(2026, 1, 1, utc))
        #expect(previous.endDate == date(2026, 2, 1, utc))
    }

    @Test(arguments: [Int64(0), 100_000_000_000, 400_000_000_000, -300_000_000_000, 1_796_000_000_000])
    func millisSurviveARoundTripThroughDate(base: Int64) {
        #expect((base..<base + 5_000).allSatisfy { Date(millis: $0).millis == $0 })
    }

    @Test func daylightSavingChangesTheHoursButNotTheDays() {
        let newYork = Self.calendar("America/New_York")
        let march = MonthPeriod.containing(date(2026, 3, 20, newYork), calendar: newYork)
        let november = MonthPeriod.containing(date(2026, 11, 20, newYork), calendar: newYork)
        let hour: Int64 = 3_600_000
        #expect(march.days == 31)
        #expect(march.endMillis - march.startMillis == 31 * 24 * hour - hour)
        #expect(november.days == 30)
        #expect(november.endMillis - november.startMillis == 30 * 24 * hour + hour)
    }

    @Test func aStartDayWithNoMidnightBeginsAtItsFirstInstant() {
        // Havana springs forward at midnight: 8 March 2026 begins at 01:00.
        let havana = Self.calendar("America/Havana")
        let p = MonthPeriod.containing(date(2026, 3, 20, havana), startDay: 8, calendar: havana)
        #expect(havana.dateComponents([.day, .hour], from: p.startDate) == DateComponents(day: 8, hour: 1))
        #expect(p.next(calendar: havana).startDate == date(2026, 4, 8, havana))
    }
}
