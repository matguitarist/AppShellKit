# AppShellKit

> [English](README.md)

Le cadre que partagent mes apps Mac. Il rassemble ce que chaque app copiait (et que `sync-mac-tools` tenait au même
niveau à la main) : la mise à jour Sparkle, le choix de langue Système / English / Français, et le comportement des
fenêtres.

- **AppShellKit** : `AppLanguage` (la langue de l’app, lue et enregistrée dans son propre domaine, relance),
  `LanguagePicker` (la section Langue des Réglages), `noInitialFocus()` et `fitsContent(max:)`, les sondes de
  mise en page (`gridArea`, `gridProbe`, `GridProbes`, `GridOverlay`), `Locale.app`,
  `AppShell.isTestRun`, `AppShell.isSnapshotRun`. Sans Sparkle.
- **AppShellUpdates** : `AppUpdater` (Sparkle, éteint sans clé ni flux, dans une exécution de test ou en Debug,
  relance différée tant que l’app est occupée), `UpdatesSection` et `CheckForUpdatesButton`. Réexporte AppShellKit.

macOS 14 ou plus récent (`fitsContent` : macOS 15). Anglais et français.

## Licence

MIT
