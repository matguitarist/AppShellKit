import Foundation
@testable import AppShellKit
import Testing

struct AppLanguageTests {
    let languages = AppLanguage.available(in: ["en", "fr", "Base", "fr"])

    @Test func dropsBaseAndRepeats() {
        #expect(languages.map(\.code) == ["en", "fr"])
    }

    @Test func namesEachLanguageInItself() {
        #expect(AppLanguage(code: "fr").name == "Français")
        #expect(AppLanguage(code: "en").name == "English")
        #expect(AppLanguage.system.name == "")
    }

    @Test func nothingStoredFollowsTheSystem() {
        #expect(AppLanguage.chosen(stored: nil, among: languages) == .system)
        #expect(AppLanguage.chosen(stored: [], among: languages) == .system)
    }

    @Test func aRegionalCodeSelectsItsLanguage() {
        #expect(AppLanguage.chosen(stored: ["fr-CA"], among: languages) == AppLanguage(code: "fr"))
        #expect(AppLanguage.chosen(stored: ["en"], among: languages) == AppLanguage(code: "en"))
    }

    @Test func aLanguageTheAppLacksSelectsWhatTheAppShows() {
        // The app runs in its fallback, so the picker says so rather than "System".
        #expect(AppLanguage.chosen(stored: ["ja"], among: languages) == AppLanguage(code: "en"))
    }

    @Test func applyWritesAndClearsTheSetting() throws {
        let name = "AppShellKitTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        AppLanguage(code: "fr").apply(defaults: defaults)
        if AppShell.isTestRun() {
            #expect(defaults.object(forKey: "AppleLanguages") == nil)
        } else {
            #expect(defaults.stringArray(forKey: "AppleLanguages") == ["fr"])
            AppLanguage.system.apply(defaults: defaults)
            #expect(defaults.persistentDomain(forName: name)?["AppleLanguages"] == nil)
        }
    }
}

struct LaunchLanguageTests {
    @Test func savingAChoiceLeavesTheLaunchLanguageAsItWas() throws {
        // The picker compares the choice with atLaunch to offer Restart Now: a choice saved before atLaunch was
        // first read must not become "what this run uses".
        let name = "AppShellKitTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let languages = AppLanguage.available(in: ["en", "fr"])
        let launch = LaunchLanguage { AppLanguage.chosen(stored: defaults.stringArray(forKey: AppLanguage.key), among: languages) }
        defaults.set(["fr"], forKey: AppLanguage.key)   // what the app was started with
        AppLanguage(code: "en").apply(defaults: defaults, launch: launch, isTestRun: false)
        #expect(defaults.stringArray(forKey: AppLanguage.key) == ["en"])
        #expect(launch.value == AppLanguage(code: "fr"))
    }

    @Test func theLaunchLanguageIsReadOnce() {
        var stored = AppLanguage(code: "fr")
        let launch = LaunchLanguage { stored }
        launch.capture()
        stored = AppLanguage(code: "en")
        #expect(launch.value == AppLanguage(code: "fr"))
    }
}

@MainActor
struct RelaunchTests {
    struct OpenFailed: Error {}

    @Test func aFailedReopenKeepsTheAppRunningAndSaysWhy() {
        var terminated = false
        var reported: Error?
        AppLanguage.finishRelaunch(error: OpenFailed(), terminate: { terminated = true }, onFailure: { reported = $0 })
        #expect(!terminated)
        #expect(reported is OpenFailed)
    }

    @Test func aSuccessfulReopenQuitsThisCopy() {
        var terminated = false
        var reported: Error?
        AppLanguage.finishRelaunch(error: nil, terminate: { terminated = true }, onFailure: { reported = $0 })
        #expect(terminated)
        #expect(reported == nil)
    }
}

struct AppLocaleTests {
    @Test func aRegionalPreferenceKeepsItsRegion() {
        #expect(Locale.appIdentifier(localization: "fr", preferences: ["fr-CA", "en-CA"], region: "CA") == "fr-CA")
        #expect(Locale.appIdentifier(localization: "fr", preferences: ["en-US", "fr_CA"], region: "US") == "fr-CA")
        #expect(Locale.appIdentifier(localization: "pt-BR", preferences: ["pt-BR"], region: "BR") == "pt-BR")
        #expect(Locale.appIdentifier(localization: "zh-Hant", preferences: ["zh-Hant-TW"], region: "TW") == "zh-Hant-TW")
    }

    @Test func aBareLanguageTakesTheMacsRegion() {
        // French picked in the app on a Mac set to Canada: Canadian French dates, as macOS would format them.
        #expect(Locale.appIdentifier(localization: "fr", preferences: ["fr"], region: "CA") == "fr-CA")
        #expect(Locale.appIdentifier(localization: "fr", preferences: ["en-CA"], region: "CA") == "fr-CA")
        #expect(Locale.appIdentifier(localization: "fr", preferences: ["fr"], region: nil) == "fr")
    }

    @Test func aRegionalLocalizationKeepsItsOwnRegion() {
        #expect(Locale.appIdentifier(localization: "pt-BR", preferences: ["en-US"], region: "US") == "pt-BR")
    }

    @Test func noPreferenceMatchesNotAnotherLanguage() {
        // "fr" must not match "fra" or "fr" inside another tag.
        #expect(Locale.appIdentifier(localization: "fr", preferences: ["frr-DE"], region: "DE") == "fr-DE")
    }
}

struct AppShellTests {
    @Test func aTestRunIsAnyAppStore() {
        #expect(AppShell.isTestRun(env: ["APP_STORE": "/tmp/x.store"]))
        #expect(!AppShell.isTestRun(env: ["APP_STORE": ""]))
        #expect(!AppShell.isTestRun(env: [:]))
    }

    @Test func aSnapshotRunNeedsANonEmptyAppSnapshot() {
        #expect(AppShell.isSnapshotRun(env: ["APP_SNAPSHOT": "/tmp/shots"]))
        #expect(!AppShell.isSnapshotRun(env: ["APP_SNAPSHOT": ""]))
        #expect(!AppShell.isSnapshotRun(env: [:]))
    }
}
