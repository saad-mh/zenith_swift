import Foundation
import SwiftData
import Testing
import ZenithCore
@testable import Zenith

/// The #11 spike: what SwiftData has to do for the #2 persistence choice to stand.
@MainActor
struct StoreSpikeTests {
    private func onDisk() -> URL {
        URL.temporaryDirectory.appending(path: "spike-\(UUID().uuidString).store")
    }

    @Test func uuidIdentitySurvivesReopening() async throws {
        let url = onDisk()
        let food = ZenithCore.Category(name: "Food")
        let txn = ZenithCore.Transaction(amount: 100, type: .expense, transactedAt: 1, createdAt: 1, categoryId: food.id)
        do {
            let store = ZenithStore(modelContainer: try ZenithContainer.make(url: url))
            try await store.save(food)
            try await store.save([txn])
        }
        let reopened = ZenithStore(modelContainer: try ZenithContainer.make(url: url))
        #expect(try await reopened.transactions() == [txn])
    }

    @Test func wipeAndLoadReplacesEverything() async throws {
        let store = try await seededStore()
        let food = ZenithCore.Category(id: DefaultCategories.all[2].id, name: "Groceries")
        let payee = Payee(name: "Asha")
        let account = Account(name: "Cash")
        let new = Snapshot(
            transactions: [
                ZenithCore.Transaction(
                    amount: 5, type: .dueTo, transactedAt: 2, createdAt: 2, categoryId: food.id, payeeId: payee.id,
                    accountId: account.id
                )
            ],
            payees: [payee], categories: [food], accounts: [account],
            budgets: [Budget(categoryId: food.id, limitAmount: 10, startDate: 0)]
        )

        try await store.replaceAll(with: new)

        // The same id deleted and inserted in one save, with relationships.
        #expect(try await store.snapshot() == new)
    }

    @Test func aFailedWipeAndLoadKeepsTheOldData() async throws {
        let url = onDisk()
        let kept = ZenithCore.Transaction(amount: 100, type: .expense, transactedAt: 1, createdAt: 1)
        do {
            let store = ZenithStore(modelContainer: try ZenithContainer.make(url: url))
            try await store.seedIfNeeded()
            try await store.save([kept])
            let bad = ZenithCore.Transaction(amount: 1, type: .expense, transactedAt: 1, createdAt: 1, payeeId: UUID())

            await #expect(throws: StoreError.missingReference(bad.payeeId!)) {
                try await store.replaceAll(with: Snapshot(transactions: [bad]))
            }
            #expect(try await store.transactions() == [kept])
            #expect(try await store.categories() == DefaultCategories.all)
        }
        let reopened = ZenithStore(modelContainer: try ZenithContainer.make(url: url))
        #expect(try await reopened.transactions() == [kept])
        #expect(try await reopened.categories() == DefaultCategories.all)
    }

    @Test func aMultiRowSaveIsAllOrNothing() async throws {
        let store = try await seededStore()
        let good = ZenithCore.Transaction(amount: 1, type: .expense, transactedAt: 1, createdAt: 1)
        let bad = ZenithCore.Transaction(amount: 2, type: .expense, transactedAt: 1, createdAt: 1, accountId: UUID())

        await #expect(throws: StoreError.self) { try await store.save([good, bad]) }
        #expect(try await store.transactions().isEmpty)

        // The rollback leaves the context usable.
        try await store.save([good])
        #expect(try await store.transactions() == [good])
    }

    @Test func aFailedSaveUndoesEditsToStoredRows() async throws {
        let url = onDisk()
        let food = DefaultCategories.all[2].id
        let original = ZenithCore.Transaction(amount: 1, type: .expense, transactedAt: 1, createdAt: 1, categoryId: food)
        do {
            let store = ZenithStore(modelContainer: try ZenithContainer.make(url: url))
            try await store.seedIfNeeded()
            try await store.save([original])
            var edited = original
            edited.amount = 99
            edited.categoryId = DefaultCategories.all[3].id
            let bad = ZenithCore.Transaction(amount: 2, type: .expense, transactedAt: 1, createdAt: 1, accountId: UUID())

            await #expect(throws: StoreError.self) { try await store.save([edited, bad]) }
            #expect(try await store.transactions() == [original])
            // A later write must not carry the rejected edit with it.
            try await store.save(Payee(name: "Asha"))
        }
        let reopened = ZenithStore(modelContainer: try ZenithContainer.make(url: url))
        #expect(try await reopened.transactions() == [original])
    }

    @Test func theSchemaObeysCloudKitRules() throws {
        // Opening with a CloudKit database is where Core Data checks the model.
        _ = try ZenithContainer.make(url: onDisk(), cloudKit: .private("iCloud.com.saadm.zenith.spike"))
    }

    /// Proves the check above can fail.
    @Test func cloudKitRejectsAModelThatBreaksTheRules() {
        let schema = Schema([Unsyncable.self])
        let configuration = ModelConfiguration(
            schema: schema, url: onDisk(), cloudKitDatabase: .private("iCloud.com.saadm.zenith.spike")
        )
        #expect(throws: (any Error).self) { try ModelContainer(for: schema, configurations: configuration) }
    }
}

@Model nonisolated final class Unsyncable {
    @Attribute(.unique) var uuid: UUID
    init(uuid: UUID) { self.uuid = uuid }
}

@MainActor
func seededStore() async throws -> ZenithStore {
    let store = ZenithStore(modelContainer: try ZenithContainer.make(inMemory: true))
    try await store.seedIfNeeded()
    return store
}
