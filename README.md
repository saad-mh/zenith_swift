# Zenith (iOS)

An offline personal money tracker: spending, income, budgets and who owes whom. Everything stays on the
device. There is no account and no network access.

This is the SwiftUI port of [zenith_kotlin](https://github.com/saad-mh/zenith_kotlin). It keeps the same
behaviour and look, built on native iOS components instead of custom ones.

**Status:** foundation in progress. The work is tracked in [Issues](https://github.com/saad-mh/zenith_swift/issues),
grouped into five milestones below.

## Goals

- Same features as the Android 2.0 app: expenses, income, dues and settlements, splitting (equally, by items,
  by custom amounts), accounts, categories, monthly budgets, insights, people and statements, CSV/JSON export,
  encrypted backup and restore.
- Same rules. Amounts are `Int64` paise, balances and totals are derived from transactions and never stored,
  and the Android unit tests are the spec for the Swift ones.
- Same look: the Zenith palettes (Colour light/dark and Monochrome), Work Sans, never colour alone.
- Your data moves between platforms: the JSON export and the `ZNTHBAK1` encrypted backup are compatible with
  the Android app.

## Not in 1.0

iCloud sync, widgets, App Intents, bank linking. Sync comes after 1.0 ([#32](https://github.com/saad-mh/zenith_swift/issues/32)); the
schema is built for it from the start (UUID ids, defaults on every property, optional relationships), so it is a
switch rather than a rewrite. Until then, data never leaves the device.

## Stack

Why, and the rest of the locked choices: [docs/decisions.md](docs/decisions.md).

Swift 6, SwiftUI, SwiftData, Swift Charts, CryptoKit, Swift Testing. iOS 26 minimum, for the native floating
tab bar and glass controls. No third-party runtime dependencies
(GRDB only if the SwiftData spike fails).

## Layout

```
ZenithCore/   Swift package, pure Swift: money, split, budget, analytics, payee ledger, export, backup crypto.
              Plain value types, no SwiftUI or SwiftData, so `swift test` is fast.
Zenith/       App target: SwiftData persistence, @Observable view models, SwiftUI screens.
```

## What native SwiftUI replaces

| Android (custom) | iOS (native) |
|---|---|
| `NavPillBar` | `TabView` (floating tab bar on iOS 26) |
| `ZenithBottomSheet` | `.sheet` with presentation detents |
| `ZenithButtons` | `Button` with system button styles |
| `ZenithControls`, `ZenithTextField` | `Toggle`, `Picker`, `Stepper`, `TextField`, `DatePicker` |
| `ZenithCard`, `ListRow`, `DayHeader` | `List` / `Form` sections |
| `EmptyState` | `ContentUnavailableView` |
| `charts/` (Canvas) | Swift Charts, `Gauge` |
| Lucide icons | SF Symbols (stored icon keys unchanged) |
| Screen transition settings | System transitions |

Still custom, and small: amount text with muted cents, avatar, status tag, budget progress with a pace tick,
month selector ([#6](https://github.com/saad-mh/zenith_swift/issues/6)).

## Roadmap

| Milestone | What | Issues |
|---|---|---|
| [M0 Foundation](https://github.com/saad-mh/zenith_swift/milestone/1) | Project and CI, decisions, theme, type, app shell, small UI kit | #1 to #6 |
| [M1 Domain & data](https://github.com/saad-mh/zenith_swift/milestone/2) | Port the pure rules with their tests, persistence, repositories, preferences, export, backup | #7 to #15 |
| [M2 Screens](https://github.com/saad-mh/zenith_swift/milestone/3) | Overview, Insights, Budgets, Transactions, Add (and split), People, Categories, Accounts, Settings | #16 to #25 |
| [M3 Data safety & settings](https://github.com/saad-mh/zenith_swift/milestone/4) | Export/backup/restore/delete UI; stretch: app lock, reminders | #26 to #28 |
| [M4 Quality & release](https://github.com/saad-mh/zenith_swift/milestone/5) | Accessibility, test parity, TestFlight | #29 to #31 |
| [Later](https://github.com/saad-mh/zenith_swift/milestone/6) | iCloud sync through CloudKit | #32 |

M1 and the design-system half of M0 can run in parallel. Screens need the app shell, the UI kit and the data
they show. The domain package has no UI imports, so it can be built and tested before the app target exists.

## Build

Needs Xcode 27.2 or later. Build and test commands are in [CLAUDE.md](CLAUDE.md).
