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
