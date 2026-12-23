@testable import AppShellUpdates
import Foundation
import Observation
import Testing

struct AppUpdaterTests {
    let app = URL(fileURLWithPath: "/Applications/Example.app")
    let ready: [String: Any] = ["SUPublicEDKey": "abc123=", "SUFeedURL": "https://example.com/appcast.xml"]

    @Test func readyWithAKeyAFeedAndAnApp() {
        #expect(AppUpdater.isReady(info: ready, bundleURL: app, env: [:]))
    }

    @Test func offWithoutARealKey() {
        var info = ready
        info["SUPublicEDKey"] = ""
        #expect(!AppUpdater.isReady(info: info, bundleURL: app, env: [:]))
        info["SUPublicEDKey"] = "__SPARKLE_KEY__"
        #expect(!AppUpdater.isReady(info: info, bundleURL: app, env: [:]))
        info["SUPublicEDKey"] = nil
        #expect(!AppUpdater.isReady(info: info, bundleURL: app, env: [:]))
    }

    @Test func offWithoutAFeedUnlessAValidTestFeedIsGiven() {
        var info = ready
        info["SUFeedURL"] = nil
        #expect(!AppUpdater.isReady(info: info, bundleURL: app, env: [:]))
        #expect(AppUpdater.isReady(info: info, bundleURL: app, env: ["APP_FEED_URL": "http://127.0.0.1:8000/appcast.xml"]))
        // Invalid APP_FEED_URL values must also fail isRealFeed validation.
        for bad in ["", "not-a-url", "__FEED__", "ftp://example.com/appcast.xml", "https://example.com/__REPO__/appcast.xml"] {
            #expect(!AppUpdater.isReady(info: info, bundleURL: app, env: ["APP_FEED_URL": bad]), "\(bad)")
            #expect(AppUpdater.testFeed(env: ["APP_FEED_URL": bad]) == nil, "\(bad)")
        }
    }

    @Test func offWithAPlaceholderFeed() {
        var info = ready
        for feed in ["__FEED__", "__SUFeedURL__", "https://github.com/__OWNER__/__REPO__/releases/latest/download/appcast.xml", "appcast.xml"] {
            info["SUFeedURL"] = feed
            #expect(!AppUpdater.isReady(info: info, bundleURL: app, env: [:]), "\(feed)")
        }
        #expect(AppUpdater.isReady(info: info, bundleURL: app, env: ["APP_FEED_URL": "http://127.0.0.1:8000/appcast.xml"]))
    }

    @Test func offOutsideAnApp() {
        #expect(!AppUpdater.isReady(info: ready, bundleURL: URL(fileURLWithPath: "/tmp/.build/debug"), env: [:]))
    }

    @Test func offInATestRun() {
        #expect(!AppUpdater.isReady(info: ready, bundleURL: app, env: ["APP_STORE": "/tmp/x.store"]))
    }

    @Test func updatesSectionNoteSupportsDefaultAndCustomSource() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let earlier = now.addingTimeInterval(-3600)

        let off = UpdatesSection.noteText(isAvailable: false, lastCheck: nil, sourceNote: nil, now: now, locale: Locale(identifier: "en_US"))
        #expect(off.contains("off in this build"))

        let defaultNoCheck = UpdatesSection.noteText(isAvailable: true, lastCheck: nil, sourceNote: nil, now: now, locale: Locale(identifier: "en_US"))
        #expect(defaultNoCheck.contains("GitHub"))

        let defaultWithCheck = UpdatesSection.noteText(isAvailable: true, lastCheck: earlier, sourceNote: nil, now: now, locale: Locale(identifier: "en_US"))
        #expect(defaultWithCheck.contains("GitHub"))
        #expect(defaultWithCheck.contains("Last checked"))

        let customNoCheck = UpdatesSection.noteText(isAvailable: true, lastCheck: nil, sourceNote: "Checks updates.example.com.", now: now, locale: Locale(identifier: "en_US"))
        #expect(customNoCheck == "Checks updates.example.com.")

        let customWithCheck = UpdatesSection.noteText(isAvailable: true, lastCheck: earlier, sourceNote: "Checks updates.example.com.", now: now, locale: Locale(identifier: "en_US"))
        #expect(customWithCheck.hasPrefix("Checks updates.example.com. "))
        #expect(customWithCheck.contains("Last checked"))
    }
}

/// Stands in for Sparkle's SPUUpdater: the same KVO-compliant properties.
@MainActor
final class FakeUpdater: NSObject, UpdaterSettings {
    @objc dynamic var canCheckForUpdates = true
    @objc dynamic var lastUpdateCheckDate: Date?
    @objc dynamic var automaticallyChecksForUpdates = false
}

@MainActor
struct UpdaterRefreshTests {
    /// True once reading `read` registered with Observation and the next change reached SwiftUI.
    func changes(_ read: @escaping () -> Void, after change: () -> Void) -> Bool {
        final class Flag: @unchecked Sendable { var fired = false }
        let flag = Flag()
        withObservationTracking(read) { flag.fired = true }
        change()
        return flag.fired
    }

    @Test func lastCheckedRefreshesWhileSettingsIsOpen() {
        let fake = FakeUpdater()
        let updater = AppUpdater(settings: fake)
        let when = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(changes({ _ = updater.lastCheck }, after: { fake.lastUpdateCheckDate = when }))
        #expect(updater.lastCheck == when)
    }

    @Test func theAutomaticToggleFollowsSparkle() {
        let fake = FakeUpdater()
        let updater = AppUpdater(settings: fake)
        #expect(!updater.automaticallyChecks)
        #expect(changes({ _ = updater.automaticallyChecks }, after: { fake.automaticallyChecksForUpdates = true }))
        #expect(updater.automaticallyChecks)
    }

    @Test func theToggleWritesSparklesSetting() {
        let fake = FakeUpdater()
        let updater = AppUpdater(settings: fake)
        updater.automaticallyChecks = true
        #expect(fake.automaticallyChecksForUpdates)
        #expect(updater.automaticallyChecks)
    }

    @Test func checkNowFollowsSparkle() {
        let fake = FakeUpdater()
        let updater = AppUpdater(settings: fake)
        #expect(updater.canCheckForUpdates)
        #expect(changes({ _ = updater.canCheckForUpdates }, after: { fake.canCheckForUpdates = false }))
        #expect(!updater.canCheckForUpdates)
    }

    @Test func notifyIdleTriggersPostponedRelaunchImmediatelyWithoutDuplicates() {
        @MainActor final class State { var busy = true }
        let state = State()
        let fake = FakeUpdater()
        let updater = AppUpdater(settings: fake)
        updater.isBusy = { state.busy }

        var firstFired = 0
        var secondFired = 0
        #expect(updater.postponeRelaunch { firstFired += 1 })
        // A second postponement replaces the first handler and cancels any prior polling loop.
        #expect(updater.postponeRelaunch { secondFired += 1 })
        #expect(updater.hasPendingRelaunch)

        // Still busy: notifyIdle must not run the relaunch yet.
        updater.notifyIdle()
        #expect(firstFired == 0)
        #expect(secondFired == 0)
        #expect(updater.hasPendingRelaunch)

        // Idle: notifyIdle immediately invokes the latest handler once.
        state.busy = false
        updater.notifyIdle()
        #expect(firstFired == 0)
        #expect(secondFired == 1)
        #expect(!updater.hasPendingRelaunch)

        // Repeated notifyIdle is a no-op.
        updater.notifyIdle()
        #expect(secondFired == 1)
    }

    @Test func idlePollingRunsPostponedRelaunchOnceIdle() async {
        @MainActor final class State { var busy = true }
        let state = State()
        let previousInterval = AppUpdater.pollInterval
        AppUpdater.pollInterval = .milliseconds(20)
        defer { AppUpdater.pollInterval = previousInterval }

        let fake = FakeUpdater()
        let updater = AppUpdater(settings: fake)
        updater.isBusy = { state.busy }

        var fired = 0
        #expect(updater.postponeRelaunch { fired += 1 })
        try? await Task.sleep(for: .milliseconds(40))
        #expect(fired == 0)

        state.busy = false
        try? await Task.sleep(for: .milliseconds(80))
        #expect(fired == 1)
        #expect(!updater.hasPendingRelaunch)
    }

    @Test func postponeRelaunchReturnsFalseWhenNotBusy() {
        let fake = FakeUpdater()
        let updater = AppUpdater(settings: fake)
        updater.isBusy = { false }
        var fired = false
        #expect(!updater.postponeRelaunch { fired = true })
        #expect(!fired)
        #expect(!updater.hasPendingRelaunch)
    }
}

@MainActor
struct DebugBuildTests {
    @Test func updatesAreOffInADebugBuildUntilTheAppAllowsThem() {
        #if DEBUG
        #expect(!AppUpdater.isAllowed)
        #else
        #expect(AppUpdater.isAllowed)
        #endif
    }
}
