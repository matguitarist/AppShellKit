# Fix log

## 2026-12-09 Sparkle ran in Debug builds the README said kept it off

Symptom: a Debug build of an app that didn't set `AppUpdater.isAllowed = false` looked for updates and could offer
to replace itself with the released version, though the README says updates are off in Debug.
Cause: `AppUpdater.isAllowed` defaulted to true; only apps that copied the README's `#if DEBUG` line were off.
Fix: `isAllowed` defaults to `!isDebugBuild` (the kit is built in the app's configuration); an app can still set it.
Rule: A promise in the docs is kept by the code's default, not by a line every caller must remember to copy.

## 2026-12-09 Settings > Updates kept an old "Last checked" and toggle while open

Symptom: with Settings open, Check Now or a scheduled check left "Last checked …" at the old time, and the
"Check for updates automatically" toggle kept its old state when Sparkle's own prompt turned checks on or off.
Cause: `AppUpdater.lastCheck` and `automaticallyChecks` read Sparkle on each call, so Observation saw no change, and
`UpdatesSection` copied the toggle into its own `@State` once.
Fix: `AppUpdater` observes `lastUpdateCheckDate` and `automaticallyChecksForUpdates` with KVO (`KeyObserver`), as it
already did `canCheckForUpdates`, and keeps them in observed properties; the toggle binds to
`updater.automaticallyChecks`.
Rule: A SwiftUI view of another framework's state reads it through observed stored properties fed by that framework's
notifications (KVO, a publisher), never through a computed getter or a `@State` copy.

## 2026-12-09 No Restart Now after the app saved a language before showing the picker

Symptom: an app whose model saved a new language (`language.apply()`) before Settings first opened showed no
"The new language applies after a restart." line and no Restart Now, though the window was still in the old language.
Cause: `AppLanguage.atLaunch` was a `static let`, read the first time something asked for it, so it took whatever
was saved by then, not what the app started with.
Fix: `LaunchLanguage` keeps the language from the first read of `current` or `atLaunch`, and `apply()` reads
it before saving.
Rule: A value that means "as it was at launch" must be read before anything can change it, never on first use.

## 2026-12-09 Dates in Canadian French came out as France's

Symptom: with "Français (Canada)" in the language list, `Text(date, format: .dateTime.locale(.app))` showed France's
numeric dates (`09/12/2026`) instead of Canada's (`2026-12-09`).
Cause: `Locale.app` built its locale from `Bundle.main.preferredLocalizations.first`, which is the app's
localization ("fr"), not the language the person asked for ("fr-CA").
Fix: `Locale.appIdentifier(localization:preferences:region:)` takes the first preferred language that is the
localization, keeping its region, or adds the Mac's region to a bare language.
Rule: A localization says which strings to load, not how to format; build a formatting locale from the person's
language and region.

## 2026-12-09 Layout probes recorded with an empty APP_SNAPSHOT

Symptom: a run with `APP_SNAPSHOT=` (empty) turned the layout probes on, though AppTestKit saw no snapshot run.
Cause: `GridProbes.enabled` tested `APP_SNAPSHOT != nil` while AppTestKit's `SnapshotRequest` wants a non-empty value.
Fix: `AppShell.isSnapshotRun` (non-empty, as AppTestKit), used by `GridProbes.enabled`.
Rule: Read each environment switch in one function per kit, with the same empty-means-unset rule as AppTestKit.

## 2026-12-09 Changing the language quit the app without reopening it

Symptom: after picking a language and Relaunch, the app closed and no new copy appeared when macOS refused to
open it (app moved, translocated, or quarantined).
Cause: `AppLanguage.relaunch` ignored the error passed to `openApplication`'s completion and always terminated.
Fix: `AppLanguage.finishRelaunch` terminates only without an error; otherwise `relaunch(onFailure:)` reports it,
by default with `NSAlert(error:)`.
Rule: Never quit, delete or replace the old thing in a completion handler until its error says the new one exists.

## 2026-12-09 Sparkle started with the template's placeholder feed

Symptom: an app built from the template with `SUFeedURL` still `__FEED__` started Sparkle, which then failed every
check with a feed error.
Cause: `AppUpdater.isReady` checked the key for a `__` placeholder but only checked the feed for being non-empty.
Fix: `AppUpdater.isRealFeed` wants an http or https URL with a host and no `__` in it.
Rule: Every value a template fills in gets the same placeholder check, not only the first one someone tripped on.

## 2026-12-09 A probe vanished when another area used the same name

Symptom: a "title" probe in the list and one in the detail left a single entry in <page>-layout.json, so
check-layout checked one of them and the overlay drew one.
Cause: GridProbes keyed its frames by kind and name only, so the second area's probe overwrote the first.
Fix: `GridProbes.key(kind:name:area:)` adds the area; `remove` takes the area too.
Rule: A registry key must hold every field that makes an entry distinct in its file format, not only the field
people usually make unique.

## 2026-12-23 Window-scoped probes, safer relaunch, and hardened AppShellKit primitives

Symptom: simultaneous windows (main + Settings during snapshots) shared one `GridProbes` map; `GridOverlay` could
crash on `unit <= 0` or null inset rects; `noInitialFocus()` could clear a direct click into a text field and
missed `deinit` cleanup; `FitsContent` could collapse to `0` on transient empty states; `AppLanguage.relaunch()`
spawned a second copy before termination was confirmed; `Locale.appIdentifier` broke BCP-47 extensions; `AppUpdater`
accepted malformed `APP_FEED_URL` and could spawn duplicate idle polling tasks.
Cause: missing window scoping, unguarded geometry/lifecycle/locale edge cases, and eager relaunch/polling loops.
Fix: scoped `GridProbes` by `NSWindow.windowNumber` with guarded `GridOverlay` geometry; guarded `noInitialFocus`
against text-input clicks and added `deinit` cleanup plus `FitsContent` zero-height guard; switched `relaunch()` to
`willTerminateNotification` with a PID-waiting detached helper and cancellation disarm; used `Locale.Components`
for `Locale.appIdentifier` and stripped app overrides in `systemName`; pre-parsed Help Markdown with unique stable
IDs and `HelpNavigation` deep-linking; validated `APP_FEED_URL` via `isRealFeed`, deduplicated `AppUpdater` idle
polling with `notifyIdle()`, and added `AppShellDesign` for shared theme/grid/components/Appearance/commands.
Rule: Scope global UI registries by window, confirm termination before spawning replacements, use `Locale.Components`
for BCP-47 edits, and validate environment overrides with the same rules as Info.plist values.
