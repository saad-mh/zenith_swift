import Foundation
import Testing
import ZenithCore

/// Port of the Android `SpendAnalyticsTest`.
struct SpendAnalyticsTests {
    private let food = UUID()
    private let travel = UUID()
    private let january = february2026.previous(calendar: kolkata)

    private func txn(
        _ type: TxnType, _ amount: Int64, _ year: Int, _ month: Int, _ date: Int,
        category: UUID? = nil, deleted: Bool = false
    ) -> ZenithCore.Transaction {
        let time = noonMillis(year, month, date)
        return .init(amount: amount, type: type, transactedAt: time, createdAt: time, categoryId: category ?? food, isDeleted: deleted)
    }

    @Test func summaryCountsOnlyIncomeAndExpense() {
        let summary = SpendAnalytics.summarize(
            [
                txn(.income, 5_000_000, 2026, 2, 2), txn(.expense, 120_000, 2026, 2, 3),
                txn(.dueTo, 900_000, 2026, 2, 4), txn(.dueFrom, 300_000, 2026, 2, 5),
                txn(.settlementFrom, 200_000, 2026, 2, 6), txn(.settlementTo, 100_000, 2026, 2, 7),
            ],
            period: february2026
        )
        #expect(summary.income == 5_000_000)
        #expect(summary.expense == 120_000)
        #expect(summary.net == 4_880_000)
    }

    @Test func boundariesAndDeletedRowsAreExcluded() {
        let items = [
            txn(.expense, 100, 2026, 1, 31), txn(.expense, 200, 2026, 2, 1), txn(.expense, 400, 2026, 2, 28),
            txn(.expense, 800, 2026, 3, 1), txn(.expense, 1_600, 2026, 2, 10, deleted: true),
        ]
        #expect(SpendAnalytics.summarize(items, period: february2026).expense == 600)
    }

    @Test func spendByCategoryIsLargestFirstAndExpenseOnly() {
        let items = [
            txn(.expense, 300, 2026, 2, 2), txn(.expense, 900, 2026, 2, 3, category: travel),
            txn(.expense, 100, 2026, 2, 4), txn(.income, 5_000, 2026, 2, 5, category: travel),
        ]
        #expect(SpendAnalytics.spendByCategory(items, period: february2026)
            == [CategoryTotal(categoryId: travel, amount: 900), CategoryTotal(categoryId: food, amount: 400)])
    }

    @Test func dayTotalsAreNewestFirst() {
        let items = [
            txn(.expense, 100, 2026, 2, 2), txn(.income, 700, 2026, 2, 2),
            txn(.expense, 50, 2026, 2, 9), txn(.dueTo, 999, 2026, 2, 9),
        ]
        #expect(SpendAnalytics.dayTotals(items, period: february2026, calendar: kolkata) == [
            DayTotal(date: day(2026, 2, 9), income: 0, expense: 50),
            DayTotal(date: day(2026, 2, 2), income: 700, expense: 100),
        ])
    }

    @Test func cumulativeSpendRunsPerDay() {
        let items = [txn(.expense, 100, 2026, 1, 3), txn(.expense, 50, 2026, 2, 1), txn(.expense, 25, 2026, 2, 3)]
        let spend = SpendAnalytics.cumulativeSpend(items, period: february2026, previous: january, calendar: kolkata)
        #expect(spend.thisMonth.count == 28)
        #expect(Array(spend.thisMonth.prefix(3)) == [50, 50, 75])
        #expect(spend.thisMonth.last == 75)
        #expect(spend.previousMonth.last == 100)
    }

    @Test func trendAveragesFiveEarlierMonthsAndProjects() {
        let history = [
            txn(.expense, 1_000, 2025, 9, 10), txn(.expense, 2_000, 2025, 10, 10), txn(.expense, 3_000, 2025, 11, 10),
            txn(.expense, 4_000, 2025, 12, 10), txn(.expense, 5_000, 2026, 1, 10), txn(.expense, 7_000, 2026, 2, 5),
        ]
        let trend = SpendAnalytics.trend(history, ending: february2026, today: day(2026, 2, 14), calendar: kolkata)
        #expect(trend.months.map(\.expense) == [1_000, 2_000, 3_000, 4_000, 5_000, 7_000])
        #expect(trend.fiveMonthAverage == 3_000)
        #expect(trend.projection == 14_000)
    }

    @Test func projectionIsNilBeforeThePeriodAndActualAfterIt() {
        let spent = [txn(.expense, 500, 2026, 2, 2)]
        #expect(SpendAnalytics.trend(spent, ending: february2026, today: day(2026, 1, 20), calendar: kolkata).projection == nil)
        #expect(SpendAnalytics.trend(spent, ending: february2026, today: day(2026, 4, 1), calendar: kolkata).projection == 500)
    }

    // The period was built in Kolkata; the device has since moved.
    @Test(arguments: ["Pacific/Auckland", "America/New_York"])
    func aPeriodKeptAcrossAZoneChangeIsReadInTheNewZone(zone: String) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: zone)!
        let items = [february2026.startMillis, february2026.endMillis - 1].map {
            ZenithCore.Transaction(amount: 1, type: .expense, transactedAt: $0, createdAt: $0)
        }
        let spend = SpendAnalytics.cumulativeSpend(
            items, period: february2026, previous: january, calendar: calendar
        )
        #expect(spend.thisMonth.count == 28)
        let trend = SpendAnalytics.trend(items, ending: february2026, today: day(2026, 2, 14), calendar: calendar)
        // Months neither overlap nor leave a gap, so each row counts once.
        #expect(trend.months.reduce(0) { $0 + $1.expense } <= 2)
        #expect(zip(trend.months, trend.months.dropFirst()).allSatisfy { $0.period.endMillis == $1.period.startMillis })
    }

    @Test func weeksStartOnTheChosenDayAndClipToThePeriod() {
        // 1 February 2026 is a Sunday.
        let items = [txn(.expense, 100, 2026, 2, 1), txn(.expense, 200, 2026, 2, 2), txn(.expense, 400, 2026, 2, 9)]
        func weeks(_ start: WeekStart) -> [WeekCategorySpend] {
            SpendAnalytics.weeklySpendByCategory(items, period: february2026, weekStart: start, calendar: kolkata)
        }
        func week(_ date: Int, _ amount: Int64) -> WeekCategorySpend {
            WeekCategorySpend(weekStart: day(2026, 2, date), categoryId: food, amount: amount)
        }
        #expect(weeks(.monday) == [week(1, 100), week(2, 200), week(9, 400)])
        #expect(weeks(.sunday) == [week(1, 300), week(8, 400)])
    }
}
