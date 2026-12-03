# Decisions

Locked on 2026-12-03 ([#2](https://github.com/saad-mh/zenith_swift/issues/2)).

| Topic | Decision | Why |
|---|---|---|
| Deployment target | iOS 26.0, every target | The floating tab bar and glass controls are native from iOS 26. Lower targets need fallbacks and give up the look. |
| Persistence | SwiftData; GRDB if the [#11](https://github.com/saad-mh/zenith_swift/issues/11) spike fails | Native, drives SwiftUI, no dependency. Five tables, every balance derived in code. GRDB maps almost 1:1 to Room. It would be the one allowed runtime dependency, and has no CloudKit support, so taking it reopens the sync decision. |
| Domain | Local package `ZenithCore` with plain value types, not `@Model` classes | The Android domain is pure functions and its tests are the spec. Persistence maps to and from the value types. |
| Identity | `UUID` on every row | Integer ids from two devices would collide under sync. |
| Icons | SF Symbols; stored category keys `TAG`, `DINE`, `COMMUTE`, `BILL`, `MORE` kept | Exports and backups stay compatible with Android. |
| Font | Work Sans, bundled with its OFL notice, scaling with Dynamic Type | Same look as Android. |
| Navigation and state | `NavigationStack` with a typed route enum, `@Observable` view models, initialiser injection through the SwiftUI `Environment` | No DI framework. |
| Cross-platform data | JSON export (`format: "zenith"`, `version: 1`) and `ZNTHBAK1` backup in the same wire format as Android: each platform imports the other's files without loss | A requirement: users can move over. Tested in #14 and #15. |
| Dropped | Screen-transition settings, Hilt, Room, DataStore, the pill bar and the other custom controls in the README | Native replaces them. |
| Sync | CloudKit-friendly schema now; sync itself after 1.0 ([#32](https://github.com/saad-mh/zenith_swift/issues/32)) | Adding UUIDs and CloudKit rules after release would need a data migration. |
| Out of scope for 1.0 | Sync, widgets, App Intents, bank linking | Candidates for later. |

## Details that bind later issues

- Export and backup write integer ids, numbered per table from 1 at export time (Android treats 0 as unset); import
  maps them back to UUIDs. A category with `isDefault` gets the fixed UUID for its `txnType`.
- The split rule's `YOU = 0` becomes an explicit `.you` case.
- 1.0 ships with sync off and no iCloud entitlement.
- Every model follows the CloudKit rules: a default (or optional) on every property, optional relationships, no
  unique constraints, an inverse on every relationship, no ordered relationships, no `deny` delete rule (the repository
  enforces what it protected).
- Seeded default categories get fixed UUIDs. CloudKit does not merge records on those, so
  [#32](https://github.com/saad-mh/zenith_swift/issues/32) needs a pass that merges duplicates by that UUID.

## Theme ([#3](https://github.com/saad-mh/zenith_swift/issues/3))

- Colours are code (`Zenith/Zenith/Theme/ZenithColors.swift`), not an asset catalog: an asset colour switches on light
  and dark only, not on the Colour or Monochrome palette, and code lets a unit test check contrast.
- The app tint is `link`, not `primary`. Native controls draw the tint as text, and `primary` on white is below 4.5:1.
- A filled (prominent) button tints with `primaryStrong` and draws its label in `onStrong`. `link` is light in dark mode,
  so check any other filled control (a toggle in mono dark) in both dark palettes when a screen first uses it.
- The asset `AccentColor` holds the Colour palette's `link` for system-drawn UI such as alerts. It does not follow
  Monochrome.

## App shell ([#5](https://github.com/saad-mh/zenith_swift/issues/5))

- Add transaction is the tab bar's bottom accessory, so it is on every tab and on pushed screens.
- The Add sheet is presented by the shell. A screen asks for it through `Router.addRequest`.

## UI kit ([#6](https://github.com/saad-mh/zenith_swift/issues/6))

- Rows take plain values, not domain types: `TxnItem` (#8) and `BudgetLine` (#9) do not exist yet. The M2 screens map
  to them.
- Avatar and category tints use Java's `String.hashCode`, so a name keeps the colour it has on Android.

## Persistence ([#11](https://github.com/saad-mh/zenith_swift/issues/11))

- The spike passed on 2026-12-03, so persistence is SwiftData and GRDB is not used. Shown by `StoreSpikeTests`: UUID
  identity across reopening, wipe-and-load in one save (the old data survives a failed one), all-or-nothing multi-row
  saves, and a container that opens the schema with a CloudKit database.
- The failures tested are ones the store throws before saving. A `save()` that fails midway relies on SQLite's
  transaction and is not provoked by a test.
- Schema and rules: `docs/DATABASE_REFERENCE.md`.

## Repositories ([#12](https://github.com/saad-mh/zenith_swift/issues/12))

- The protocols and use cases are in `ZenithCore`; `ZenithStore` conforms to all of them.
- Observation is one `AsyncStream` from `ZenithStore.changes()` that fires on every write: a view model reloads on
  each. No per-query streams.
- Make the app's store with `ZenithStore.open`, which keeps its work off the main thread.
- The protocols refine `Actor` and their requirements are synchronous, so a use case runs on the store without
  suspending: its read, check and write cannot be interleaved with another's.

## Export ([#14](https://github.com/saad-mh/zenith_swift/issues/14))

- Rows are numbered in UUID order, and import hands out new UUIDs that sort like the file's numbers, so a re-export
  keeps the file's order. Built-in categories come first.
- A transaction without a category is written under the built-in default for its direction.
- The Android fixture in the package tests was written by hand from `DataTransferImpl`, not produced by the Android
  app. Check a real export before release.

## Backup ([#15](https://github.com/saad-mh/zenith_swift/issues/15))

- Decryption happens in memory and the whole tag is checked before the store is touched, so there is no plaintext
  scratch file.
- Restore and import give rows new ids, so the preferences that name a row (default account and categories) are
  dropped. Screens go through `DataManagement`.
- The backup test vector was made with Node's crypto using Android's layout and parameters. A file from the Android
  app, and restoring one of ours there, are still to be checked.
