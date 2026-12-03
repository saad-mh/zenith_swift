import Foundation
import Observation
import Testing
import ZenithCore
@testable import Zenith

/// Port of AppPreferencesStoreTest, plus bad stored values.
@MainActor
final class AppPreferencesTests {
    private let suite = "preferences-\(UUID().uuidString)"
    private var defaults: UserDefaults { UserDefaults(suiteName: suite)! }

    deinit {
        UserDefaults.standard.removePersistentDomain(forName: suite)
    }

    @Test func defaultsOnAFreshInstall() {
        expectDefaults(AppPreferences(defaults: defaults))
    }

    @Test func choicesSurviveARestart() {
        let account = UUID()
        let category = UUID()
        let saved = AppPreferences(defaults: defaults)
        saved.appearanceMode = .light
        saved.palette = .monochrome
        saved.hapticsEnabled = false
        saved.numberFormat = .international
        saved.weekStart = .sunday
        saved.monthStartDay = 15
        saved.dailyReminderEnabled = true
        saved.dailyReminderMinutes = 7 * 60 + 30
        saved.settleUpNudgesEnabled = true
        saved.defaultAccountID = account
        saved.defaultSplitMode = .byItems
        saved.fillCategoryFromPayee = false
        saved.appLockEnabled = true
        saved.appLockGraceSeconds = 120
        saved.hideInAppSwitcher = false
        saved.profileName = " Asha "
        saved.upiID = " asha@upi "
        saved.countAddSheetOpen()
        saved.countAddSheetOpen()
        saved.defaultExpenseCategory = .fixed(category)
        saved.defaultIncomeCategory = .lastUsed
        saved.whatsappBold = true

        let prefs = AppPreferences(defaults: defaults)

        #expect(prefs.appearanceMode == .light)
        #expect(prefs.palette == .monochrome)
        #expect(!prefs.hapticsEnabled)
        #expect(prefs.numberFormat == .international)
        #expect(prefs.weekStart == .sunday)
        #expect(prefs.monthStartDay == 15)
        #expect(prefs.dailyReminderEnabled)
        #expect(prefs.dailyReminderMinutes == 450)
        #expect(prefs.settleUpNudgesEnabled)
        #expect(prefs.defaultAccountID == account)
        #expect(prefs.defaultSplitMode == .byItems)
        #expect(!prefs.fillCategoryFromPayee)
        #expect(prefs.appLockEnabled)
        #expect(prefs.appLockGraceSeconds == 120)
        #expect(!prefs.hideInAppSwitcher)
        #expect(prefs.profileName == "Asha")
        #expect(prefs.upiID == "asha@upi")
        #expect(prefs.addSheetOpens == 2)
        #expect(prefs.defaultExpenseCategory == .fixed(category))
        #expect(prefs.defaultIncomeCategory == .lastUsed)
        #expect(prefs.whatsappBold)

        prefs.forgetDefaultRows()
        #expect(prefs.defaultAccountID == nil)
        #expect(prefs.defaultExpenseCategory == nil)
        #expect(prefs.defaultIncomeCategory == .lastUsed)
        prefs.clear()
        expectDefaults(prefs)
        #expect(AppPreferences.Key.allCases.allSatisfy { defaults.object(forKey: $0.rawValue) == nil })
    }

    @Test func outOfRangeNumbersAreClampedOnWriteAndOnRead() {
        let prefs = AppPreferences(defaults: defaults)
        prefs.monthStartDay = 40
        #expect(prefs.monthStartDay == 28)
        prefs.monthStartDay = 0
        #expect(prefs.monthStartDay == 1)

        defaults.set(99, forKey: "month_start_day")
        defaults.set(-5, forKey: "daily_reminder_minutes")
        defaults.set(-1, forKey: "app_lock_grace_seconds")
        defaults.set(Int.max, forKey: "add_sheet_opens")
        prefs.countAddSheetOpen()

        #expect(prefs.monthStartDay == 28)
        #expect(prefs.dailyReminderMinutes == 0)
        #expect(prefs.appLockGraceSeconds == 0)
        #expect(prefs.addSheetOpens == 1_000_000)
    }

    @Test func unknownAndMistypedValuesReadAsDefaults() {
        for key in AppPreferences.Key.allCases {
            defaults.set(["nonsense"], forKey: key.rawValue)
        }
        expectDefaults(AppPreferences(defaults: defaults))

        defaults.set("PURPLE", forKey: "palette")
        defaults.set("not-an-id", forKey: "default_account_id")
        defaults.set("not-an-id", forKey: "default_expense_category")
        expectDefaults(AppPreferences(defaults: defaults))
    }

    @Test func theCurrentMonthFollowsTheStartDay() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Kolkata")!
        let today = calendar.date(from: DateComponents(year: 2026, month: 2, day: 10))!
        let prefs = AppPreferences(defaults: defaults)
        prefs.monthStartDay = 15

        let period = prefs.currentMonth(today: today, calendar: calendar)

        #expect(period == MonthPeriod.containing(today, startDay: 15, calendar: calendar))
        #expect(period.contains(today.millis))
    }

    @Test func aWriteNotifiesObservers() async {
        let prefs = AppPreferences(defaults: defaults)
        await confirmation { changed in
            withObservationTracking { _ = prefs.palette } onChange: { changed() }
            prefs.palette = .monochrome
        }
    }

    private func expectDefaults(_ prefs: AppPreferences) {
        #expect(prefs.appearanceMode == .system)
        #expect(prefs.palette == .colour)
        #expect(prefs.hapticsEnabled)
        #expect(prefs.numberFormat == .indian)
        #expect(prefs.weekStart == .monday)
        #expect(prefs.monthStartDay == 1)
        #expect(!prefs.dailyReminderEnabled)
        #expect(prefs.dailyReminderMinutes == 20 * 60)
        #expect(!prefs.settleUpNudgesEnabled)
        #expect(prefs.defaultAccountID == nil)
        #expect(prefs.defaultSplitMode == .equal)
        #expect(prefs.fillCategoryFromPayee)
        #expect(!prefs.appLockEnabled)
        #expect(prefs.appLockGraceSeconds == 30)
        #expect(prefs.hideInAppSwitcher)
        #expect(prefs.profileName == "")
        #expect(prefs.upiID == "")
        #expect(prefs.addSheetOpens == 0)
        #expect(prefs.defaultExpenseCategory == nil)
        #expect(prefs.defaultIncomeCategory == nil)
        #expect(!prefs.whatsappBold)
    }
}
