# AppShellKit

> [Version française](README.fr.md)

The frame my Mac apps share. It gathers what each app copied (and `sync-mac-tools` kept in step by hand): the
Sparkle updater, the System / English / Français language choice, and window behavior.

- **AppShellKit**: `AppLanguage` (the app's own language, read from and saved to its own defaults domain, relaunch),
  `LanguagePicker` (the Language section of Settings), `noInitialFocus()` and `fitsContent(max:)`, the layout
  probes (`gridArea`, `gridProbe`, `GridProbes`, `GridOverlay`), the corner radii (`Radius`), `Locale.app`,
  `AppShell.isTestRun`, `AppShell.isSnapshotRun`. No Sparkle.
- **AppShellUpdates**: `AppUpdater` (Sparkle, off without a key and a feed, in a test run, or in Debug; a relaunch
  waits while the app is busy), `UpdatesSection` and `CheckForUpdatesButton`. Re-exports AppShellKit.

macOS 14 or later (`fitsContent`: macOS 15). English and French.

## Add it to an app

SwiftPM (`Package.swift`):

```swift
.package(url: "https://github.com/matguitarist/AppShellKit", from: "0.3.0"),
// in the app target:
.product(name: "AppShellUpdates", package: "AppShellKit"),   // or "AppShellKit" for an app without Sparkle
```

XcodeGen (`project.yml`):

```yaml
packages:
  AppShellKit:
    url: https://github.com/matguitarist/AppShellKit
    from: 0.3.0
targets:
  App:
    dependencies:
      - package: AppShellKit
        product: AppShellUpdates
```

The app's own Sparkle dependency can go: AppShellUpdates brings it. A SwiftPM app still copies
`Sparkle.framework` into `Contents/Frameworks` in its `build.sh`, as before.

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
(`APP_STORE` set) never saves the choice and never relaunches. `AppLanguage.relaunch()` quits only once the new
copy opened; when it can't open, the app keeps running and shows why (pass `onFailure:` to report it yourself).
`AppLanguage.atLaunch`, what this run uses, is kept from the app's first read of its language or its first
`apply()`, so Restart Now appears even when the app saved a new choice before Settings opened.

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
```

Sparkle starts only with a real `SUPublicEDKey` (not a `__PLACEHOLDER__`), a real `SUFeedURL` (an http or https
URL with no `__FEED__` placeholder in it) or `APP_FEED_URL`, a real .app, no `APP_STORE`, and `AppUpdater.isAllowed`,
which is false in a Debug build (the kit builds in the app's configuration) and true otherwise; set it before
`AppUpdater.shared` to try updates from a Debug build. `APP_FEED_URL` points an update test at a local server.
`UpdatesSection` follows Sparkle while Settings is open: a check updates "Last checked", and its toggle follows
Sparkle's own prompt.

## Windows

```swift
ContentView().noInitialFocus()          // no focus ring until a click or Tab
Form { … }.fitsContent(max: 560)        // a Settings page as tall as its content
```

## Layout probes

```swift
Text(title).gridProbe("title", area: "page")         // checked: on the grid, inside the area's inset
VStack { … }.gridArea("page", inset: Space.margin)  // the app's own spacing scale stays in its UI/Grid.swift

WindowGroup { ContentView().overlay { if GridOverlay.enabled { GridOverlay(unit: 8) } } }   // APP_GRID=1
SnapshotRun.requested(layout: { GridProbes.shared.write(to: $0.path, window: $1) })     // <page>-layout.json
```

Probes only record in a snapshot run (`APP_SNAPSHOT` set to a folder, `AppShell.isSnapshotRun`; empty is no run) or
with `APP_GRID=1`; otherwise they cost nothing.
`tools/check-layout.swift` reads the files.

## Corner radii

```swift
Text(note).padding(Space.md)
    .background(.quaternary, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
```

| `Radius` | pt | For |
| --- | --- | --- |
| `control` | 8 | small controls, pills, swatches |
| `banner` | 12 | banners |
| `card` | 16 | cards on a page |

Every app uses this one scale, so a card has the same corners in each. An app that still has its own `enum Radius`
in `UI/Grid.swift` keeps using it (its own type wins); deleting it moves the app to the kit's scale.

## Tests

`swift test`.

## License

MIT
