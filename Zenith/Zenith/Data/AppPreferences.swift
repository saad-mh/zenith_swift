import Foundation
import Observation
import ZenithCore

/// The user's settings, kept in UserDefaults under the Android key names. A value that is missing, unknown or of
/// another type reads as the default (Foundation still reads 0 and 1 as a Bool), and a number out of range is clamped.
@Observable
final class AppPreferences {
    enum Key: String, CaseIterable {
        case appearanceMode = "appearance_mode"
        case palette
        case hapticsEnabled = "haptics_enabled"
        case numberFormat = "number_format"
        case weekStart = "week_start"
        case monthStartDay = "month_start_day"
        case dailyReminderEnabled = "daily_reminder_enabled"
        case dailyReminderMinutes = "daily_reminder_minutes"
        case settleUpNudges = "settle_up_nudges"
        case defaultAccountID = "default_account_id"
        case defaultSplitMode = "default_split_mode"
        case fillCategoryFromPayee = "fill_category_from_payee"
        case appLockEnabled = "app_lock_enabled"
        case appLockGraceSeconds = "app_lock_grace_seconds"
        case hideInAppSwitcher = "hide_in_recents"
        case profileName = "profile_name"
        case upiID = "upi_id"
        case addSheetOpens = "add_sheet_opens"
        case defaultExpenseCategory = "default_expense_category"
        case defaultIncomeCategory = "default_income_category"
        case whatsappBold = "whatsapp_bold"
    }

    @ObservationIgnored private let defaults: UserDefaults
    // UserDefaults is not observable: every read touches this and every write moves it.
    private var revision = 0

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var appearanceMode: AppearanceMode {
        get { choice(.appearanceMode) ?? .system }
        set { set(newValue.rawValue, .appearanceMode) }
    }

    var palette: ZenithPalette {
        get { choice(.palette) ?? .colour }
        set { set(newValue.rawValue, .palette) }
    }

    var hapticsEnabled: Bool {
        get { value(.hapticsEnabled) ?? true }
        set { set(newValue, .hapticsEnabled) }
    }

    var numberFormat: NumberFormat {
        get { choice(.numberFormat) ?? .indian }
        set { set(newValue.rawValue, .numberFormat) }
    }

    var weekStart: WeekStart {
        get { choice(.weekStart) ?? .monday }
        set { set(newValue.rawValue, .weekStart) }
    }

    var monthStartDay: Int {
        get { MonthStartDay.clamp(value(.monthStartDay) ?? 1) }
        set { set(MonthStartDay.clamp(newValue), .monthStartDay) }
    }

    var dailyReminderEnabled: Bool {
        get { value(.dailyReminderEnabled) ?? false }
        set { set(newValue, .dailyReminderEnabled) }
    }

    /// Minutes after midnight; 20:00 unless set.
    var dailyReminderMinutes: Int {
        get { Self.minuteOfDay(value(.dailyReminderMinutes) ?? 20 * 60) }
        set { set(Self.minuteOfDay(newValue), .dailyReminderMinutes) }
    }

    var settleUpNudgesEnabled: Bool {
        get { value(.settleUpNudges) ?? false }
        set { set(newValue, .settleUpNudges) }
    }

    var defaultAccountID: UUID? {
        get { value(.defaultAccountID).flatMap(UUID.init(uuidString:)) }
        set { set(newValue?.uuidString, .defaultAccountID) }
    }

    var defaultSplitMode: SplitMode {
        get { choice(.defaultSplitMode) ?? .equal }
        set { set(newValue.rawValue, .defaultSplitMode) }
    }

    var fillCategoryFromPayee: Bool {
        get { value(.fillCategoryFromPayee) ?? true }
        set { set(newValue, .fillCategoryFromPayee) }
    }

    var appLockEnabled: Bool {
        get { value(.appLockEnabled) ?? false }
        set { set(newValue, .appLockEnabled) }
    }

    var appLockGraceSeconds: Int {
        get { max(value(.appLockGraceSeconds) ?? 30, 0) }
        set { set(max(newValue, 0), .appLockGraceSeconds) }
    }

    var hideInAppSwitcher: Bool {
        get { value(.hideInAppSwitcher) ?? true }
        set { set(newValue, .hideInAppSwitcher) }
    }

    /// Name and UPI id are trimmed on write: a form edits a copy and saves it, rather than binding to these.
    var profileName: String {
        get { value(.profileName) ?? "" }
        set { set(newValue.trimmingCharacters(in: .whitespacesAndNewlines), .profileName) }
    }

    var upiID: String {
        get { value(.upiID) ?? "" }
        set { set(newValue.trimmingCharacters(in: .whitespacesAndNewlines), .upiID) }
    }

    /// How often the add sheet has been opened for a new entry; paces the draft reminder.
    var addSheetOpens: Int { min(max(value(.addSheetOpens) ?? 0, 0), 1_000_000) }

    func countAddSheetOpen() {
        set(addSheetOpens + 1, .addSheetOpens)
    }

    /// Nil is the built-in default.
    var defaultExpenseCategory: CategoryPreference? {
        get { categoryPreference(.defaultExpenseCategory) }
        set { set(Self.stored(newValue), .defaultExpenseCategory) }
    }

    var defaultIncomeCategory: CategoryPreference? {
        get { categoryPreference(.defaultIncomeCategory) }
        set { set(Self.stored(newValue), .defaultIncomeCategory) }
    }

    /// Bold the balance and headings of a shared statement the WhatsApp way.
    var whatsappBold: Bool {
        get { value(.whatsappBold) ?? false }
        set { set(newValue, .whatsappBold) }
    }

    /// The reporting month that contains `today`.
    func currentMonth(today: Date, calendar: Calendar) -> MonthPeriod {
        MonthPeriod.containing(today, startDay: monthStartDay, calendar: calendar)
    }

    /// Drops the choices that name a stored row, after a restore has given the rows new ids.
    func forgetDefaultRows() {
        defaultAccountID = nil
        defaultExpenseCategory = defaultExpenseCategory == .lastUsed ? .lastUsed : nil
        defaultIncomeCategory = defaultIncomeCategory == .lastUsed ? .lastUsed : nil
    }

    /// Back to the defaults, for delete-all.
    func clear() {
        for key in Key.allCases { defaults.removeObject(forKey: key.rawValue) }
        revision += 1
    }

    private func value<T>(_ key: Key) -> T? {
        _ = revision
        return defaults.object(forKey: key.rawValue) as? T
    }

    private func choice<T: RawRepresentable<String>>(_ key: Key) -> T? {
        guard let text: String = value(key) else { return nil }
        return T(rawValue: text)
    }

    private func set(_ value: Any?, _ key: Key) {
        defaults.set(value, forKey: key.rawValue)
        revision += 1
    }

    private func categoryPreference(_ key: Key) -> CategoryPreference? {
        guard let text: String = value(key) else { return nil }
        return text == "lastUsed" ? .lastUsed : UUID(uuidString: text).map(CategoryPreference.fixed)
    }

    private static func stored(_ preference: CategoryPreference?) -> String? {
        switch preference {
        case .lastUsed: "lastUsed"
        case .fixed(let id): id.uuidString
        case nil: nil
        }
    }

    private static func minuteOfDay(_ minutes: Int) -> Int {
        min(max(minutes, 0), 24 * 60 - 1)
    }
}
