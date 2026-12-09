import AppShellUpdates
import Foundation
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
