import Foundation
import Testing
import ZenithCore

/// Port of the Android `BudgetRulesTest`, `BudgetSummaryTest` and `BudgetQuipsTest`.
struct BudgetRulesTests {
    private let food = UUID()
    private let other = UUID()

    @Test(arguments: [(8_499, BudgetStatus.onTrack), (8_500, .nearing), (10_000, .nearing), (10_001, .over)] as [(Int64, BudgetStatus)])
    func thresholds(spent: Int64, status: BudgetStatus) {
        #expect(BudgetRules.status(spent: spent, limit: 10_000) == status)
    }

    @Test(arguments: [(1, 31, 0), (2, 1, 1), (2, 14, 14), (3, 1, 28), (4, 9, 28)])
    func elapsedDaysDriveThePace(month: Int, date: Int, elapsed: Int) {
        #expect(BudgetRules.elapsedDays(february2026, today: day(2026, month, date), calendar: kolkata) == elapsed)
    }

    @Test(arguments: [
        (14_000, 2, 14, 933), (1_000, 2, 28, 1_000), (-500, 2, 14, 0), (500, 3, 2, nil), (2_800, 1, 5, 100),
    ] as [(Int64, Int, Int, Int64?)])
    func perDayAllowanceSpreadsLeftOverDaysStillToCome(left: Int64, month: Int, date: Int, allowance: Int64?) {
        let today = day(2026, month, date)
        #expect(BudgetRules.perDayAllowance(left: left, period: february2026, today: today, calendar: kolkata) == allowance)
    }

    @Test(arguments: [
        (0, 0), (4_500, 5_000), (123_456, 120_000), (9_999, 10_000), (100_000, 100_000), (195_000, 200_000),
    ] as [(Int64, Int64)])
    func suggestionsRound(amount: Int64, suggestion: Int64) {
        #expect(BudgetRules.roundSuggestion(amount) == suggestion)
    }

    @Test func pastMonthsAreReadOnly() {
        #expect(BudgetRules.isEditable(february2026, today: day(2026, 2, 27), calendar: kolkata))
        #expect(BudgetRules.isEditable(february2026, today: day(2026, 1, 5), calendar: kolkata))
        #expect(!BudgetRules.isEditable(february2026, today: day(2026, 3, 1), calendar: kolkata))
    }

    @Test func summaryCountsOnlyExpense() throws {
        func txn(_ type: TxnType, _ amount: Int64, _ category: UUID, _ date: Int) -> ZenithCore.Transaction {
            .init(amount: amount, type: type, transactedAt: noonMillis(2026, 2, date), createdAt: 0, categoryId: category)
        }
        let month = BudgetRules.summarize(
            february2026,
            budgets: [Budget(limitAmount: 1_000_000), Budget(categoryId: food, limitAmount: 200_000)],
            transactions: [
                txn(.expense, 900_000, other, 3), txn(.expense, 250_000, food, 4),
                txn(.income, 5_000_000, food, 5), txn(.dueFrom, 9_900_000, other, 6),
            ],
            today: day(2026, 2, 14), calendar: kolkata
        )
        let overall = try #require(month.overall)
        #expect(overall.status == .over)
        #expect(overall.spent == 1_150_000)
        #expect(month.categories.map(\.status) == [.over])
        #expect(month.categories.map(\.left) == [-50_000])
        #expect(month.pace == 0.5)
        #expect(month.perDayAllowance == 0)
    }

    private func halfway(_ overall: BudgetLine?, _ lines: [BudgetLine]) -> MonthBudgets {
        MonthBudgets(period: february2026, overall: overall, categories: lines, elapsedDays: 14)
    }

    @Test func summaryAddsCategoryBudgetsWithoutAnOverallOne() throws {
        let lines = [BudgetLine(categoryId: food, limit: 1000, spent: 200), BudgetLine(categoryId: other, limit: 1000, spent: 300)]
        let summary = try #require(BudgetSummary(halfway(nil, lines)))
        #expect(summary.left == 1500)
        #expect(summary.underPace == 500)
        #expect(summary.status == "On pace")
    }

    @Test func overallBudgetWins() throws {
        let month = halfway(BudgetLine(categoryId: nil, limit: 1000, spent: 900), [BudgetLine(categoryId: food, limit: 100, spent: 10)])
        let summary = try #require(BudgetSummary(month))
        #expect(summary.status == "Ahead of pace")
        #expect(summary.left == 100)
    }

    @Test func noBudgetsNoSummary() {
        #expect(BudgetSummary(halfway(nil, [])) == nil)
    }

    @Test(arguments: BudgetStatus.allCases)
    func everyQuipFillsInTheAmount(status: BudgetStatus) {
        #expect((-3...60).allSatisfy { !budgetQuip(status, key: $0, amount: "₹40").contains("{x}") })
    }

    @Test func quipKeysPickTheSameLinesAsAndroid() {
        #expect(budgetQuip(.onTrack, key: 0, amount: "₹40") == "Looking good, money boss")
        #expect(budgetQuip(.over, key: 15, amount: "₹40") == "Over by ₹40... impressive")
    }
}
