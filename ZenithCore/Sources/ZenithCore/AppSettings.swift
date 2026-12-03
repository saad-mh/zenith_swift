/// How amounts are grouped: 1,07,070 (Indian) or 107,070 (international).
public enum NumberFormat: String, CaseIterable, Sendable {
    case indian, international
}

public enum WeekStart: String, CaseIterable, Sendable {
    case monday, sunday
}

/// How a new shared expense is divided between people.
public enum SplitMode: String, CaseIterable, Sendable {
    case equal, byItems, custom
}

/// Month start days allowed. Capped at 28 so every month has that day.
public enum MonthStartDay {
    public static let range = 1...28

    public static func clamp(_ day: Int) -> Int {
        min(max(day, range.lowerBound), range.upperBound)
    }
}
