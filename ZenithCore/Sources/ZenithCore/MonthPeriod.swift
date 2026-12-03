import Foundation

/// One budget or reporting month. `startMillis` is inclusive and `endMillis` exclusive.
///
/// `startDate` and `endDate` are the first instant of those days in the calendar the period was built with.
/// Pass a Gregorian calendar: the time zone decides where each day begins.
public struct MonthPeriod: Hashable, Sendable {
    public let startDate: Date
    public let endDate: Date
    /// Calendar days in the period, whatever daylight saving does to its length in hours.
    public let days: Int
    /// The start as a calendar day, so stepping months does not depend on re-reading `startDate` in a time zone.
    private let year, month, day: Int

    public var startMillis: Int64 { startDate.millis }
    public var endMillis: Int64 { endDate.millis }

    public func contains(_ epochMillis: Int64) -> Bool {
        epochMillis >= startMillis && epochMillis < endMillis
    }

    /// The period holding `date`, for months that start on `startDay` (clamped to 1...28).
    public static func containing(_ date: Date, startDay: Int = 1, calendar: Calendar) -> MonthPeriod {
        let day = MonthStartDay.clamp(startDay)
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return starting(year: parts.year!, month: parts.day! >= day ? parts.month! : parts.month! - 1, day: day, calendar)
    }

    public func previous(calendar: Calendar) -> MonthPeriod { shifted(by: -1, calendar) }

    public func next(calendar: Calendar) -> MonthPeriod { shifted(by: 1, calendar) }

    /// The same calendar days, bounded in `calendar`'s time zone: a period kept across a zone change would
    /// otherwise disagree with dates read in the new one.
    func rebased(to calendar: Calendar) -> MonthPeriod { shifted(by: 0, calendar) }

    private func shifted(by months: Int, _ calendar: Calendar) -> MonthPeriod {
        Self.starting(year: year, month: month + months, day: day, calendar)
    }

    private static func starting(year: Int, month: Int, day: Int, _ calendar: Calendar) -> MonthPeriod {
        // Built from noon, then rewound: midnight itself does not exist on some daylight saving days.
        // The calendar carries month 0 or 13 into the neighbouring year.
        func startOfDay(_ month: Int) -> Date {
            let noon = calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
            return calendar.startOfDay(for: noon)
        }
        let (start, end) = (startOfDay(month), startOfDay(month + 1))
        // Read back, so a month of 0 or 13 is stored as the real one.
        let first = calendar.dateComponents([.year, .month], from: start)
        return MonthPeriod(
            startDate: start, endDate: end, days: calendar.dateComponents([.day], from: start, to: end).day!,
            year: first.year!, month: first.month!, day: day
        )
    }
}

extension Date {
    /// Milliseconds since 1970, the unit every stored time uses.
    public var millis: Int64 {
        // `Date` counts from 2001 in a Double, so a whole millisecond can read a hair short; flooring would lose it.
        Int64((timeIntervalSince1970 * 1000 + 0.001).rounded(.down))
    }

    public init(millis: Int64) {
        self.init(timeIntervalSince1970: Double(millis) / 1000)
    }
}
