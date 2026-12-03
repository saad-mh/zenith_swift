import Foundation
import SwiftUI
import Testing
import ZenithCore
@testable import Zenith

/// Port of CategoryIconsTest, plus the screen's rows, name check and writes.
@MainActor
struct CategoryIconsTests {
    @Test func everySeededValueHasAnIcon() {
        for key in ["TAG", "DINE", "COMMUTE", "BILL", "MORE", "💰", "🎁"] {
            #expect(CategoryIconOption.named(key) != nil, "\(key)")
        }
    }

    @Test func keysAreUnique() {
        #expect(Set(CategoryIconOption.all.map(\.key)).count == CategoryIconOption.all.count)
    }

    @Test func unknownAndMissingKeysFallBack() {
        #expect(CategoryIconOption.named("FROM_THE_FUTURE") == nil)
        #expect(CategoryIconOption.fallbackGlyph(key: "FROM_THE_FUTURE", name: "coffee") == "C")
        #expect(CategoryIconOption.fallbackGlyph(key: "", name: "coffee") == "C")
        #expect(CategoryIconOption.fallbackGlyph(key: nil, name: "coffee") == "C")
        #expect(CategoryIconOption.fallbackGlyph(key: "🏷️", name: "coffee") == "🏷️")
        #expect(CategoryIconOption.fallbackGlyph(key: nil, name: " ") == "?")
    }
}

@MainActor
struct CategoriesTests {
    private let today = Calendar.zenith.date(from: DateComponents(year: 2026, month: 10, day: 20, hour: 12))!

    @Test func rowsTotalTheMonthLargestFirst() {
        let period = MonthPeriod.containing(today, calendar: .zenith)
        let food = ZenithCore.Category(name: "Food", sortOrder: 1)
        let fun = ZenithCore.Category(name: "Fun", sortOrder: 2)
        let old = ZenithCore.Category(name: "Old", isDeleted: true)
        func spent(_ amount: Int64, _ category: UUID, _ time: Int64) -> ZenithCore.Transaction {
            ZenithCore.Transaction(amount: amount, type: .expense, transactedAt: time, createdAt: 1, categoryId: category)
        }
        let rows = categoryRows(
            [food, fun, old],
            transactions: [spent(5, fun.id, today.millis), spent(9, food.id, period.startMillis - 1)],
            period: period, type: .expense
        )
        #expect(rows.map(\.category.name) == ["Fun", "Food"] && rows.map(\.total) == [5, 0])
    }

    @Test func namesMustBeThereAndUnused() {
        let food = ZenithCore.Category(name: "Food")
        #expect(nameProblem("  ", existing: [food], selfId: nil) == "Enter a name")
        #expect(nameProblem(" food ", existing: [food], selfId: nil) == "That name is already used")
        #expect(nameProblem("FOOD", existing: [food], selfId: food.id) == nil)
    }

    @Test func savesNewAndEditedCategories() async throws {
        let store = try await seededStore()
        var draft = CategoryDraft()
        draft.name = " Snacks "
        try await store.saveCategory(draft, type: .expense, replacing: nil)
        let snacks = try #require(try await store.categories().first { $0.name == "Snacks" })
        #expect(snacks.txnType == .expense && snacks.colorHex == "#777FCF" && !snacks.isDefault)
        await #expect(throws: CategoryError.name("That name is already used")) {
            try await store.saveCategory(draft, type: .expense, replacing: nil)
        }
        // The same name is free for the other kind.
        try await store.saveCategory(draft, type: .income, replacing: nil)
        var edited = CategoryDraft(snacks)
        edited.icon = "COFFEE"
        try await store.saveCategory(edited, type: .income, replacing: snacks.id)
        let after = try #require(try await store.categories().first { $0.id == snacks.id })
        #expect(after.emoji == "COFFEE" && after.txnType == .expense && after.sortOrder == snacks.sortOrder)
        try await store.archiveCategory(snacks.id)
        await #expect(throws: CategoryError.gone) {
            try await store.saveCategory(edited, type: .expense, replacing: snacks.id)
        }
    }
}
