# AppShellKit

The frame my Mac apps share: the Sparkle updater, the app's language and its picker, and window behavior. It
replaces the copies of `Updater.swift`, `AppLanguage.swift` and `WindowBehavior.swift` that `sync-mac-tools` kept
in step. A change here reaches every app at its next package update, so keep the API stable and additive.

Shared rules for how every project is laid out and named:
@~/.claude/project-layout.md

## Layout

- `Sources/AppShellKit/` AppKit and SwiftUI, no Sparkle: `AppShell` (test run, snapshot run, version), `AppLanguage`,
  `LanguagePicker`, `WindowBehavior` (`noInitialFocus`, `fitsContent`), `GridProbes` (`gridArea`, `gridProbe`,
  `GridOverlay`; the app keeps its `Space` scale), `Radius` (the corner radii every app shares: control 8,
  banner 12, card 16). Strings in `Resources/Localizable.xcstrings`.
- `Sources/AppShellUpdates/` Sparkle: `AppUpdater` (follows Sparkle's KVO properties; off in Debug unless
  `isAllowed`), `UpdatesSection`, `CheckForUpdatesButton`. Re-exports AppShellKit.
- `Tests/AppShellKitTests/` Swift Testing: language matching and saving, the launch language, `Locale.app`'s region,
  when Sparkle may start, the Updates section following a fake updater.

## Rules

- A test run (`APP_STORE` set) never changes a real setting, never relaunches, never starts Sparkle.
- Every string the kit shows comes from its own catalog with `bundle: .module`, in English and French.
- Add a test for every change. `swift build && swift test` pass with no warnings, then CI on macOS.
- Release: tag `x.y.z` and push the tag; apps use `from:`.

## Git

Commit after each working change, with a message that says what an app can now do.
