# AppShellKit

> [English](README.md)

Le cadre que partagent mes apps Mac. Il rassemble ce que chaque app copiait (et que `sync-mac-tools` tenait au même
niveau à la main) : la mise à jour Sparkle, le choix de langue Système / English / Français, le comportement des
fenêtres, les sondes de mise en page, la fenêtre d’aide et le système de design partagé.

- **AppShellKit** : `AppLanguage` (la langue de l’app, lue et enregistrée dans son propre domaine, relance sûre),
  `LanguagePicker` (la section Langue des Réglages), `noInitialFocus()`, `fitsContent(max:)` et `scrollsWhenTall()`, les sondes de
  mise en page par fenêtre (`gridArea`, `gridProbe`, `GridProbes`, `GridOverlay`), `HelpWindowView` /
  `HelpArticle` / `HelpNavigation` / `HelpWindowCommands` (fenêtre d’aide partagée avec recherche et liens
  profonds), `Locale.app`, `AppShell.isTestRun`, `AppShell.isSnapshotRun`. Sans Sparkle.
- **AppShellDesign** : `AccentOption` (`Theme`), `ThemeStore`, `Palette`, `.themed()`, `Space`, `Radius`,
  `.cardBackground()`, `.gridArea(_:)`, `IconTile`, `PageHeader`, `Tag`, `Card`, `bytesText`,
  `AppearanceSettings`, `AccentPreview`, `AccentSwatch`, `MenuDestination`, `AppUpdates`, `RepositoryLinks`,
  `StandardCommands`, `PageCommands`, `AboutPanel`, `WhatsNew`, `.whatsNew(...)`. Réexporte `AppShellKit`. Sans Sparkle.
- **AppShellUpdates** : `AppUpdater` (Sparkle, éteint sans clé ni flux, dans une exécution de test ou en Debug ;
  relance différée tant que l’app est occupée et déclenchée aussitôt par `notifyIdle()`), `UpdatesSection` et
  `CheckForUpdatesButton`. Réexporte `AppShellKit`.

macOS 14 ou plus récent (`fitsContent` : macOS 15). Anglais et français.

## L’ajouter à une app

SwiftPM (`Package.swift`) :

```swift
.package(url: "https://github.com/matguitarist/AppShellKit", from: "0.5.0"),
// dans la cible de l’app :
.product(name: "AppShellDesign", package: "AppShellKit"),    // thème, grille, composants, Apparence, menus
.product(name: "AppShellUpdates", package: "AppShellKit"),   // ou "AppShellKit" pour une app sans Sparkle
```

XcodeGen (`project.yml`) :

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

La dépendance Sparkle de l’app peut partir : `AppShellUpdates` l’apporte. Une app SwiftPM copie toujours
`Sparkle.framework` dans `Contents/Frameworks` dans son `build.sh`, comme avant.

## Système de design (`AppShellDesign`)

```swift
import AppShellDesign

// Optionnel : définir une couleur d’accentuation par défaut ou une couleur de marque
ThemeStore.configure(defaultID: "system", brand: AccentOption(
    id: "brand", name: "Brand",
    shades: .init(light: 0x8EEBC4, base: 0x2BC48A, deep: 0x0F7A55),
    darkText: true
))

Window("MonApp", id: "main") {
    ContentView()
        .themed()
        .whatsNew(app: "MonApp", repository: "matguitarist/MonApp")
}
.commands {
    StandardCommands(
        app: "MonApp",
        repository: "matguitarist/MonApp",
        updates: AppUpdates(
            isAvailable: AppUpdater.shared.isAvailable && AppUpdater.shared.canCheckForUpdates,
            check: { AppUpdater.shared.checkForUpdates() }
        ),
        help: .window(HelpWindowView.windowID)
    )
}

// Réglages > Apparence
Form { AppearanceSettings() }.formStyle(.grouped)
```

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
`AppLanguage.relaunch()` demande d’abord la fermeture et ne lance la nouvelle copie qu’une fois
`NSApplication.willTerminateNotification` confirmée, afin qu’une feuille de document non enregistré annulée ne lance
jamais deux copies en même temps.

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
AppUpdater.shared.notifyIdle()                         // relance immédiatement une mise à jour en attente
```

Sparkle ne démarre qu’avec une vraie `SUPublicEDKey` (pas un `__PLACEHOLDER__`), un vrai `SUFeedURL` (une URL http
ou https sans `__FEED__`) ou un `APP_FEED_URL` valide, une vraie `.app`, sans `APP_STORE`, et avec
`AppUpdater.isAllowed`. `UpdatesSection(sourceNote:)` permet de personnaliser la source des mises à jour.

## Fenêtres

```swift
ContentView().noInitialFocus()          // pas d’anneau de focus avant un clic ou Tab (préserve un clic dans un champ texte)
Form { … }.fitsContent(max: 560)        // une page de Réglages aussi haute que son contenu (ignore les retours transitoires à 0)
VStack { … }.scrollsWhenTall()          // une page centrée qui défile si la fenêtre est trop basse, sans pousser la barre latérale
```

## Fenêtre d’aide

```swift
WindowGroup { ContentView() }
    .commands { HelpWindowCommands(appName: "MonApp") }

Window("Aide de MonApp", id: HelpWindowView.windowID) {
    HelpWindowView(appName: "MonApp", articles: MonAide.articles)
}

// Lien profond vers une rubrique :
HelpNavigation.shared.open("shortcuts", using: openWindow)
```

Chaque `HelpArticle` contient des `HelpSectionContent` avec Markdown en ligne pré-analysé, des identifiants stables
et uniques, des lignes `HelpShortcut`, une barre latérale filtrable et une interface en anglais et en français.

## Sondes de mise en page

```swift
Text(title).gridProbe("title", area: "page")         // vérifié : sur la grille, dans la marge de la zone
VStack { … }.gridArea("page", inset: Space.margin)  // ou .gridArea("page") avec AppShellDesign

WindowGroup { ContentView().overlay { if GridOverlay.enabled { GridOverlay(unit: 8) } } }   // APP_GRID=1
SnapshotRun.requested(layoutData: { GridProbes.shared.layoutData(window: $0) })             // <page>-layout.json par fenêtre
```

Les sondes sont isolées par `NSWindow.windowNumber` pour que deux fenêtres ouvertes en même temps (par exemple les
Réglages au-dessus de la fenêtre principale) ne mélangent jamais leurs fichiers de mise en page.

## Tests

`swift test` et `swift build -c release`.

## Licence

MIT
