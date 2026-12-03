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

    private func shifted(by months: Int, _ calendar: Calendar) -> MonthPeriod {
        let parts = calendar.dateComponents([.year, .month, .day], from: startDate)
        return Self.starting(year: parts.year!, month: parts.month! + months, day: parts.day!, calendar)
    }

    private static func starting(year: Int, month: Int, day: Int, _ calendar: Calendar) -> MonthPeriod {
        // Built from noon, then rewound: midnight itself does not exist on some daylight saving days.
        // The calendar carries month 0 or 13 into the neighbouring year.
        func startOfDay(_ month: Int) -> Date {
            let noon = calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
            return calendar.startOfDay(for: noon)
        }
        let (start, end) = (startOfDay(month), startOfDay(month + 1))
        return MonthPeriod(startDate: start, endDate: end, days: calendar.dateComponents([.day], from: start, to: end).day!)
    }
}

extension Date {
    /// Milliseconds since 1970, the unit every stored time uses.
    public var millis: Int64 { Int64((timeIntervalSince1970 * 1000).rounded(.down)) }

    public init(millis: Int64) {
        self.init(timeIntervalSince1970: Double(millis) / 1000)
    }
}
