# AppShellKit

> [Version française](README.fr.md)

The frame my Mac apps share. It gathers what each app copied (and `sync-mac-tools` kept in step by hand): the
Sparkle updater, the System / English / Français language choice, window behavior, layout probes, the Help
window, and the shared design system.

- **AppShellKit**: `AppLanguage` (the app's own language, read from and saved to its own defaults domain, safe
  relaunch), `LanguagePicker` (the Language section of Settings), `noInitialFocus()`, `fitsContent(max:)` and `scrollsWhenTall()`,
  window-scoped layout probes (`gridArea`, `gridProbe`, `GridProbes`, `GridOverlay`), `HelpWindowView` /
  `HelpArticle` / `HelpNavigation` / `HelpWindowCommands` (shared searchable Help window with deep-linking),
  `Locale.app`, `AppShell.isTestRun`, `AppShell.isSnapshotRun`. No Sparkle.
- **AppShellDesign**: `AccentOption` (`Theme`), `ThemeStore`, `Palette`, `.themed()`, `Space`, `Radius`,
  `.cardBackground()`, `.gridArea(_:)`, `IconTile`, `PageHeader`, `Tag`, `Card`, `bytesText`,
  `AppearanceSettings`, `AccentPreview`, `AccentSwatch`, `MenuDestination`, `AppUpdates`, `RepositoryLinks`,
  `StandardCommands`, `PageCommands`, `AboutPanel`, `WhatsNew`, `.whatsNew(...)`. Re-exports `AppShellKit`. No Sparkle.
- **AppShellUpdates**: `AppUpdater` (Sparkle, off without a key and a feed, in a test run, or in Debug; a relaunch
  waits while the app is busy and resumes immediately on `notifyIdle()`), `UpdatesSection` and `CheckForUpdatesButton`.
  Re-exports `AppShellKit`.

macOS 14 or later (`fitsContent`: macOS 15). English and French.

## Add it to an app

SwiftPM (`Package.swift`):

```swift
.package(url: "https://github.com/matguitarist/AppShellKit", from: "0.5.0"),
// in the app target:
.product(name: "AppShellDesign", package: "AppShellKit"),    // theme, grid, components, Appearance settings, menus
.product(name: "AppShellUpdates", package: "AppShellKit"),   // or "AppShellKit" for an app without Sparkle
```

XcodeGen (`project.yml`):

```yaml
packages:
  AppShellKit:
    url: https://github.com/matguitarist/AppShellKit
    from: 0.5.0
targets:
  App:
    dependencies:
      - package: AppShellKit
        product: AppShellDesign
      - package: AppShellKit
        product: AppShellUpdates
```

The app's own Sparkle dependency can go: `AppShellUpdates` brings it. A SwiftPM app still copies
`Sparkle.framework` into `Contents/Frameworks` in its `build.sh`, as before.

## Design system (`AppShellDesign`)

```swift
import AppShellDesign

// Optional: set a custom default accent or Multicolor brand at launch
ThemeStore.configure(defaultID: "system", brand: AccentOption(
    id: "brand", name: "Brand",
    shades: .init(light: 0x8EEBC4, base: 0x2BC48A, deep: 0x0F7A55),
    darkText: true
))

Window("MyApp", id: "main") {
    ContentView()
        .themed()
        .whatsNew(app: "MyApp", repository: "matguitarist/MyApp")
}
.commands {
    StandardCommands(
        app: "MyApp",
        repository: "matguitarist/MyApp",
        updates: AppUpdates(
            isAvailable: AppUpdater.shared.isAvailable && AppUpdater.shared.canCheckForUpdates,
            check: { AppUpdater.shared.checkForUpdates() }
        ),
        help: .window(HelpWindowView.windowID)
    )
}

// Settings > Appearance
Form { AppearanceSettings() }.formStyle(.grouped)
```

## Language

```swift
import AppShellKit

Form {
    Section("General") { LanguagePicker() }   // keeps and saves the choice itself
}

// Or the app's model keeps it:
var language = AppLanguage.current { didSet { if language != oldValue { language.apply() } } }
LanguagePicker(selection: $model.language)

Text(date, format: .dateTime.locale(.app))   // dates in the app's language, not the Mac's, with the region (fr-CA)
```

The choices are the app's own localizations (`Bundle.main.localizations`), each named in itself. A test run
(`APP_STORE` set) never saves the choice and never relaunches. `AppLanguage.relaunch()` requests termination first
and spawns the replacement only once `NSApplication.willTerminateNotification` confirms termination wasn't cancelled,
waiting for the old PID to exit. `AppLanguage.atLaunch`, what this run uses, is kept from the app's first read of
its language or its first `apply()`, so Restart Now appears even when the app saved a new choice before Settings opened.

## Updates

```swift
import AppShellUpdates

@main struct MyApp: App {
    init() {
        _ = AppUpdater.shared            // starts Sparkle's daily checks (not in a Debug build)
    }
    var body: some Scene {
        WindowGroup { ContentView() }
            .commands { CommandGroup(after: .appInfo) { CheckForUpdatesButton() } }
        Settings { Form { UpdatesSection() }.formStyle(.grouped) }
    }
}

AppUpdater.shared.isBusy = { model.isChangingPhone }   // an install waits until it's done
AppUpdater.shared.notifyIdle()                         // trigger a postponed install right away when done
```

Sparkle starts only with a real `SUPublicEDKey` (not a `__PLACEHOLDER__`), a real `SUFeedURL` (an http or https
URL with no `__FEED__` placeholder in it) or a valid `APP_FEED_URL`, a real `.app`, no `APP_STORE`, and
`AppUpdater.isAllowed`, which is false in a Debug build and true otherwise. `UpdatesSection(sourceNote:)` lets an
app customize the update source text while keeping the GitHub default.

## Windows

```swift
ContentView().noInitialFocus()          // no focus ring until a click or Tab (preserves direct clicks into text fields)
Form { … }.fitsContent(max: 560)        // a Settings page as tall as its content (ignores transient 0-height flashes)
VStack { … }.scrollsWhenTall()          // a centred page that scrolls in a short window, so it can't push the sidebar out
```

## Help window

```swift
WindowGroup { ContentView() }
    .commands { HelpWindowCommands(appName: "MyApp") }

Window("MyApp Help", id: HelpWindowView.windowID) {
    HelpWindowView(appName: "MyApp", articles: MyHelp.articles)
}

// Deep-link to a topic from anywhere:
HelpNavigation.shared.open("shortcuts", using: openWindow)
```

Each `HelpArticle` holds `HelpSectionContent` with pre-parsed inline Markdown paragraphs/bullets, unique stable
section IDs, `HelpShortcut` rows, a searchable sidebar, and English/French chrome.

## Layout probes

```swift
Text(title).gridProbe("title", area: "page")         // checked: on the grid, inside the area's inset
VStack { … }.gridArea("page", inset: Space.margin)  // or .gridArea("page") with AppShellDesign

WindowGroup { ContentView().overlay { if GridOverlay.enabled { GridOverlay(unit: 8) } } }   // APP_GRID=1
SnapshotRun.requested(layoutData: { GridProbes.shared.layoutData(window: $0) })             // window-scoped <page>-layout.json
```

Probes are scoped by `NSWindow.windowNumber` so simultaneously open windows (like Settings over the main window)
never pollute each other's layout JSON or overlays. Probes only record in a snapshot run (`APP_SNAPSHOT` non-empty)
or with `APP_GRID=1`; otherwise they cost nothing.

## Tests

`swift test` and `swift build -c release`.

## License

MIT
