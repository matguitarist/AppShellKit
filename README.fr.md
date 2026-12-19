# AppShellKit

> [English](README.md)

Le cadre que partagent mes apps Mac. Il rassemble ce que chaque app copiait (et que `sync-mac-tools` tenait au même
niveau à la main) : la mise à jour Sparkle, le choix de langue Système / English / Français, et le comportement des
fenêtres.

- **AppShellKit** : `AppLanguage` (la langue de l’app, lue et enregistrée dans son propre domaine, relance),
  `LanguagePicker` (la section Langue des Réglages), `noInitialFocus()` et `fitsContent(max:)`, les sondes de
  mise en page (`gridArea`, `gridProbe`, `GridProbes`, `GridOverlay`), les rayons d’angle (`Radius`), `Locale.app`,
  `AppShell.isTestRun`, `AppShell.isSnapshotRun`. Sans Sparkle.
- **AppShellUpdates** : `AppUpdater` (Sparkle, éteint sans clé ni flux, dans une exécution de test ou en Debug,
  relance différée tant que l’app est occupée), `UpdatesSection` et `CheckForUpdatesButton`. Réexporte AppShellKit.

macOS 14 ou plus récent (`fitsContent` : macOS 15). Anglais et français.

## L’ajouter à une app

SwiftPM (`Package.swift`) :

```swift
.package(url: "https://github.com/matguitarist/AppShellKit", from: "0.3.0"),
// dans la cible de l’app :
.product(name: "AppShellUpdates", package: "AppShellKit"),   // ou "AppShellKit" pour une app sans Sparkle
```

XcodeGen (`project.yml`) :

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

La dépendance Sparkle de l’app peut partir : AppShellUpdates l’apporte. Une app SwiftPM copie toujours
`Sparkle.framework` dans `Contents/Frameworks` dans son `build.sh`, comme avant.

## Langue

```swift
import AppShellKit

Form {
    Section("General") { LanguagePicker() }   // garde et enregistre le choix lui-même
}

// Ou le modèle de l’app le garde :
var language = AppLanguage.current { didSet { if language != oldValue { language.apply() } } }
LanguagePicker(selection: $model.language)

Text(date, format: .dateTime.locale(.app))   // dates dans la langue de l’app, pas celle du Mac, avec la région (fr-CA)
```

Les choix sont les localisations de l’app (`Bundle.main.localizations`), chacune nommée dans sa propre langue. Une
exécution de test (`APP_STORE` défini) n’enregistre jamais le choix et ne relance jamais l’app.
`AppLanguage.relaunch()` ne quitte qu’une fois la nouvelle copie ouverte ; si elle ne peut pas s’ouvrir, l’app
continue et dit pourquoi (passez `onFailure:` pour le signaler vous-même).
`AppLanguage.atLaunch`, la langue de cette exécution, est gardée dès la première lecture de la langue par l’app ou
son premier `apply()` : « Redémarrer maintenant » apparaît donc même si l’app a enregistré un nouveau choix avant
l’ouverture des Réglages.

## Mises à jour

```swift
import AppShellUpdates

@main struct MyApp: App {
    init() {
        _ = AppUpdater.shared            // lance les vérifications quotidiennes de Sparkle (pas en Debug)
    }
    var body: some Scene {
        WindowGroup { ContentView() }
            .commands { CommandGroup(after: .appInfo) { CheckForUpdatesButton() } }
        Settings { Form { UpdatesSection() }.formStyle(.grouped) }
    }
}

AppUpdater.shared.isBusy = { model.isChangingPhone }   // une installation attend que ce soit fini
```

Sparkle ne démarre qu’avec une vraie `SUPublicEDKey` (pas un `__PLACEHOLDER__`), un vrai `SUFeedURL` (une URL http
ou https sans `__FEED__`) ou `APP_FEED_URL`, une vraie .app, sans `APP_STORE`, et avec `AppUpdater.isAllowed`,
qui vaut false dans une compilation Debug (le kit se compile dans la configuration de l’app) et true sinon. Réglez-le
avant `AppUpdater.shared` pour essayer les mises à jour depuis une compilation Debug. `APP_FEED_URL` dirige un test
de mise à jour vers un serveur local. `UpdatesSection` suit Sparkle tant que les Réglages sont ouverts : une
vérification met à jour « Dernière vérification », et l’interrupteur suit la question que pose Sparkle.

## Fenêtres

```swift
ContentView().noInitialFocus()          // pas d’anneau de focus avant un clic ou Tab
Form { … }.fitsContent(max: 560)        // une page de Réglages aussi haute que son contenu
```

## Sondes de mise en page

```swift
Text(title).gridProbe("title", area: "page")         // vérifié : sur la grille, dans la marge de la zone
VStack { … }.gridArea("page", inset: Space.margin)  // l’échelle d’espacement de l’app reste dans son UI/Grid.swift

WindowGroup { ContentView().overlay { if GridOverlay.enabled { GridOverlay(unit: 8) } } }   // APP_GRID=1
SnapshotRun.requested(layout: { GridProbes.shared.write(to: $0.path, window: $1) })     // <page>-layout.json
```

Les sondes n’enregistrent que pendant une capture d’écrans (`APP_SNAPSHOT` qui nomme un dossier,
`AppShell.isSnapshotRun` ; vide, ce n’est pas une capture) ou avec `APP_GRID=1` ; sinon, elles ne coûtent rien.
`tools/check-layout.swift` lit les fichiers.

## Rayons d’angle

```swift
Text(note).padding(Space.md)
    .background(.quaternary, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
```

| `Radius` | pt | Pour |
| --- | --- | --- |
| `control` | 8 | petits contrôles, pastilles, échantillons |
| `banner` | 12 | bannières |
| `card` | 16 | cartes d’une page |

Toutes les apps utilisent cette seule échelle, pour qu’une carte ait les mêmes angles partout. Une app qui garde son
propre `enum Radius` dans `UI/Grid.swift` continue de l’utiliser (son type passe en premier) ; le supprimer fait
passer l’app à l’échelle du kit.

## Tests

`swift test`.

## Licence

MIT
