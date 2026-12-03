# Database reference

SwiftData, in the app target (`Zenith/Zenith/Data/`). Schema version 1.0.0. Android databases are not migrated: data
moves by export or backup.

Only `ZenithStore` (a model actor) touches the records. Everything else sees the `ZenithCore` values in `Models.swift`.

## Tables

Every table has `uuid`. Times are epoch millis (`Int64`), amounts paise (`Int64`). Enums are stored as the strings
Android writes to files.

| Record | Fields | Removed by |
|---|---|---|
| `TransactionRecord` | amount, typeRaw, transactedAt, createdAt, updatedAt, category?, payee?, account?, note?, receiptUri?, currency, archived, deletedAt? | hard delete |
| `PayeeRecord` | name, avatarUri?, phone?, upiId?, createdAt, archived | `archived` |
| `CategoryRecord` | name, emoji, colorHex, txnTypeRaw, sortOrder, isDefault, archived | `archived` |
| `AccountRecord` | name, typeRaw, colorHex, emoji, sortOrder, openingBalance, archived | `archived` |
| `BudgetRecord` | category? (nil is the overall budget), limitAmount, periodTypeRaw, startDate?, endDate?, currency, isActive | `isActive` |

`archived` is the value types' `isDeleted`; `PersistentModel` already uses that name.

## Rules

- A budget belongs to one month: `startDate` is the first millisecond of that month.
- Deleting a payee or account row clears the reference on its transactions.
- A category row is never deleted (the store has no call for it), only archived or merged into another.
- Built-in (`isDefault`) categories cannot be archived or merged away, and a merge stays within one `txnType`.
- Merging moves transactions and budgets. In a month where the target already has an active budget, the source's is
  deactivated.
- A save naming a category, payee or account that is not stored fails whole.
- Every write is one `save()`; on error the context is rolled back.
- A month's budgets read as the overall one, then in category order.
- Delete-all and import replace every row in one save.
- Default categories are seeded on first run and after delete-all, with the fixed ids in `DefaultCategories`.

## CloudKit rules

Sync is off in 1.0, but the schema must not need a migration to turn it on: a default or optional on every property,
optional relationships with an inverse, no unique constraints, no ordered relationships, no `deny` delete rule. A test
opens the schema with a CloudKit database, which is where Core Data checks this.

Because nothing is unique, the store keeps ids unique itself (upsert by `uuid`). Sync will need a pass that merges
duplicates ([#32](https://github.com/saad-mh/zenith_swift/issues/32)).

## Changing the schema

Never a destructive migration, and never delete the store to get past a failure to open. A released version is frozen:
copy the models into `SchemaV2`, move the typealiases, add a stage to `ZenithMigrationPlan`, and test the upgrade from
a store written by the previous version.
