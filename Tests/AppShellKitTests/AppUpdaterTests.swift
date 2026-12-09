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

    @Test func offWithoutAFeedUnlessATestFeedIsGiven() {
        var info = ready
        info["SUFeedURL"] = nil
        #expect(!AppUpdater.isReady(info: info, bundleURL: app, env: [:]))
        #expect(AppUpdater.isReady(info: info, bundleURL: app, env: ["APP_FEED_URL": "http://127.0.0.1:8000/appcast.xml"]))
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
