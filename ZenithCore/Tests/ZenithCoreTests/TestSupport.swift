import Foundation
import ZenithCore

/// A fixed calendar, so tests give the same answer on every machine.
let kolkata: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Asia/Kolkata")!
    return calendar
}()

func day(_ year: Int, _ month: Int, _ day: Int) -> Date {
    kolkata.date(from: DateComponents(year: year, month: month, day: day))!
}

func noonMillis(_ year: Int, _ month: Int, _ date: Int) -> Int64 {
    day(year, month, date).millis + 12 * 3_600_000
}

let february2026 = MonthPeriod.containing(day(2026, 2, 15), calendar: kolkata)
