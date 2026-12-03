# Zenith contributor notes

Offline money tracker, the SwiftUI port of `zenith_kotlin`. Decisions are in `docs/decisions.md`.

## Layout

- `ZenithCore/`: Swift package, pure Swift. No SwiftUI, no SwiftData.
- `Zenith/`: Xcode project. App target `Zenith`, `ZenithTests` (Swift Testing), `ZenithUITests` (XCTest).

## Build and test

Needs Xcode 27.2 or later (the project uses the `project.xcproj` format).

```sh
cd ZenithCore && swift test

xcodebuild test -project Zenith/Zenith.xcodeproj -scheme Zenith \
  -destination 'platform=iOS Simulator,name=iPhone 17'
```

CI (`.github/workflows/ci.yml`) runs both on every PR and every push to `main`.

## Conventions

- Swift 6 language mode. Minimum iOS 26.0 for every target.
- New tests use Swift Testing; UI tests stay on XCTest.
- No third-party runtime dependencies (sole exception: the GRDB fallback in `docs/decisions.md`).
- The app is fully offline: no networking code, no network or iCloud entitlement, no analytics SDK.
- The Android unit tests in `zenith_kotlin` are the spec for the Swift ones.
