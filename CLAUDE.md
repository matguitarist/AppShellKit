# AppShellKit

The frame my Mac apps share: the Sparkle updater, the app's language and its picker, window behavior, layout
probes, the Help window, and the shared design system (`AppShellDesign`: theme, 4 pt grid, components, Appearance
settings, and standard app/Help/View menus). A change here reaches every app at its next package update, so keep
the API stable and additive.

Shared rules for how every project is laid out and named:
@~/.claude/project-layout.md

## Layout

- `Sources/AppShellKit/` AppKit and SwiftUI, no Sparkle: `AppShell` (test run, snapshot run, version), `AppLanguage`,
  `LanguagePicker`, `WindowBehavior` (`noInitialFocus`, `fitsContent`, `scrollsWhenTall`), window-scoped `GridProbes` (`gridArea`,
  `gridProbe`, `GridOverlay`), `HelpWindowView` / `HelpArticle` / `HelpNavigation` / `HelpWindowCommands`.
  Strings in `Resources/Localizable.xcstrings`.
- `Sources/AppShellDesign/` Shared UI design system, no Sparkle (re-exports `AppShellKit`): `Theme.swift`
  (`AccentOption`/`Theme`, `ThemeStore`, `Palette`, `.themed()`), `Grid.swift` (`Space`, `Radius`,
  `.cardBackground()`, `.gridArea(_:)`), `Components.swift` (`IconTile`, `PageHeader`, `Tag`, `Card`, `bytesText`),
  `AppearanceSettings.swift` (`AppearanceSettings`, `AccentPreview`, `AccentSwatch`), `AppCommands.swift`
  (`MenuDestination`, `AppUpdates`, `RepositoryLinks`, `StandardCommands`, `PageCommands`, `AboutPanel`,
  `WhatsNew`, `ReleaseNotesSheet`, `.whatsNew(...)`). Strings in `Resources/Localizable.xcstrings`.
- `Sources/AppShellUpdates/` Sparkle: `AppUpdater` (follows Sparkle's KVO properties; off in Debug unless
  `isAllowed`; `notifyIdle()` for immediate postponed relaunch), `UpdatesSection`, `CheckForUpdatesButton`.
  Re-exports `AppShellKit`.
- `Tests/AppShellKitTests/` Swift Testing covering all three targets and French `.xcstrings` completeness.

## Rules

- A test run (`APP_STORE` set) never changes a real setting, never relaunches, never starts Sparkle.
- Every string the kit shows comes from its own catalog with `bundle: .module`, in English and French.
- Add a test for every change. `swift build && swift build -c release && swift test` pass with no warnings, then CI on macOS.
- Release: tag `x.y.z` and push the tag; apps use `from:`.

## Git

Commit after each working change, with a message that says what an app can now do.
