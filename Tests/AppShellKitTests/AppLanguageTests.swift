import AppKit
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
        #expect(AppLanguage(code: "tr").name == "Türkçe")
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

    @Test func multiPreferenceFallbackListResolvesCleanly() {
        #expect(AppLanguage.chosen(stored: ["es", "fr"], among: languages) == AppLanguage(code: "fr"))
        #expect(AppLanguage.chosen(stored: ["de", "ja", "fr-CA"], among: languages) == AppLanguage(code: "fr"))
    }

    @Test func aLanguageTheAppLacksSelectsWhatTheAppShows() {
        // The app runs in its fallback, so the picker says so rather than "System".
        #expect(AppLanguage.chosen(stored: ["ja"], among: languages) == AppLanguage(code: "en"))
    }

    @Test func storedLanguagesHandlesNilBundleIdentifierCleanly() throws {
        let name = "AppShellKitTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        defaults.set(["fr"], forKey: AppLanguage.key)
        #expect(AppLanguage.storedLanguages(bundleIdentifier: nil, defaults: defaults) == ["fr"])
        #expect(AppLanguage.storedLanguages(bundleIdentifier: "", defaults: defaults) == ["fr"])
        #expect(AppLanguage.storedLanguages(bundleIdentifier: name, defaults: defaults) == ["fr"])
        #expect(AppLanguage.storedLanguages(bundleIdentifier: "com.example.nonexistent.\(UUID().uuidString)", defaults: defaults) == nil)
    }

    @Test func systemNameIgnoresAppOverrideWhenGlobalDomainIsEmpty() {
        #expect(AppLanguage.systemName(
            globalLanguages: ["en-CA", "fr-CA"],
            appLanguages: ["fr"],
            preferredLanguages: ["fr", "en-CA"],
            currentIdentifier: "fr_CA",
            among: languages
        ) == "English")

        // Without globalDomain, strip app override ("fr") from preferredLanguages so System still reports English.
        #expect(AppLanguage.systemName(
            globalLanguages: nil,
            appLanguages: ["fr"],
            preferredLanguages: ["fr", "en-CA"],
            currentIdentifier: "fr_CA",
            among: languages
        ) == "English")

        // When preferredLanguages contains only the app override, fall back to currentIdentifier if unoverridden.
        #expect(AppLanguage.systemName(
            globalLanguages: nil,
            appLanguages: ["fr"],
            preferredLanguages: ["fr"],
            currentIdentifier: "en_US",
            among: languages
        ) == "English")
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

    @Test func cancelledTerminationDoesNotSpawnReplacement() {
        let center = NotificationCenter()
        var spawned = false
        var terminated = false
        let coordinator = RelaunchCoordinator(
            notificationCenter: center,
            fileExists: { _ in true },
            terminate: { terminated = true }, // returns without posting willTerminate -> cancelled
            hasPendingTerminationUI: { false },
            spawn: { _, _ in spawned = true }
        )
        coordinator.relaunch(bundleURL: URL(fileURLWithPath: "/Applications/Test.app"), pid: 4242) { _ in }
        #expect(terminated)
        #expect(!spawned)
        #expect(!coordinator.isArmed)

        // A later normal quit must not trigger a relaunch.
        center.post(name: NSApplication.willTerminateNotification, object: nil)
        #expect(!spawned)
    }

    @Test func confirmedTerminationSpawnsReplacementOnce() {
        let center = NotificationCenter()
        var spawns: [(Int32, String)] = []
        let coordinator = RelaunchCoordinator(
            notificationCenter: center,
            fileExists: { _ in true },
            terminate: { center.post(name: NSApplication.willTerminateNotification, object: nil) },
            hasPendingTerminationUI: { false },
            spawn: { pid, url in spawns.append((pid, url.path)) }
        )
        coordinator.relaunch(bundleURL: URL(fileURLWithPath: "/Applications/My App.app"), pid: 999) { _ in }
        #expect(spawns.count == 1)
        #expect(spawns.first?.0 == 999)
        #expect(spawns.first?.1 == "/Applications/My App.app")
        #expect(!coordinator.isArmed)
    }

    @Test func missingBundleReportsFailureWithoutTerminating() {
        let center = NotificationCenter()
        var terminated = false
        var reported: Error?
        let coordinator = RelaunchCoordinator(
            notificationCenter: center,
            fileExists: { _ in false },
            terminate: { terminated = true },
            hasPendingTerminationUI: { false },
            spawn: { _, _ in }
        )
        coordinator.relaunch(bundleURL: URL(fileURLWithPath: "/Applications/Missing.app"), pid: 100) { reported = $0 }
        #expect(!terminated)
        #expect(reported != nil)
    }

    @Test func relaunchArgumentsPassPidAndPathAsPositionalArguments() {
        let args = AppLanguage.relaunchArguments(pid: 1234, bundlePath: "/Applications/My \"Quoted\" App.app")
        #expect(args.count == 5)
        #expect(args[0] == "-c")
        #expect(args[3] == "1234")
        #expect(args[4] == "/Applications/My \"Quoted\" App.app")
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

    @Test func preservesBCP47ExtensionsWhenAttachingRegion() {
        // Gregorian is canonicalized by Locale.Components without producing the broken "fr-u-ca-gregorian-CA".
        let gregorian = Locale.appIdentifier(localization: "fr", preferences: ["fr-u-ca-gregorian"], region: "CA")
        #expect(gregorian == "fr-CA")
        #expect(Locale(identifier: gregorian).region?.identifier == "CA")

        // Non-default BCP-47 extensions stay intact after the attached region.
        let buddhist = Locale.appIdentifier(localization: "fr", preferences: ["fr-u-ca-buddhist"], region: "CA")
        #expect(buddhist == "fr-CA-u-ca-buddhist")
        #expect(Locale(identifier: buddhist).region?.identifier == "CA")

        let hourCycle = Locale.appIdentifier(localization: "fr", preferences: ["fr-u-hc-h24"], region: "CA")
        #expect(hourCycle == "fr-CA-u-hc-h24")

        let alreadyRegional = Locale.appIdentifier(localization: "fr", preferences: ["fr-CA-u-ca-gregorian"], region: "US")
        #expect(alreadyRegional == "fr-CA-u-ca-gregorian")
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
