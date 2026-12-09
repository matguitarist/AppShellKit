import AppShellKit
import Foundation
import Observation
import Sparkle

/// Updates of the app itself through Sparkle: appcast.xml on the latest GitHub release (`SUFeedURL`), a zip signed
/// with the project's EdDSA key (`SUPublicEDKey`).
///
/// Sparkle starts only when it can work: a real key and a feed in Info.plist, a real .app, not a test run, and
/// `isAllowed` (set it to false before first use in Debug builds). `APP_FEED_URL` replaces the feed, to try an update
/// from a local server before publishing it.
@MainActor @Observable
public final class AppUpdater: NSObject {
    /// Set to false before `shared` is first used to keep Sparkle off, as in a Debug build.
    public static var isAllowed = true

    public static let shared = AppUpdater()

    /// Sparkle is running: the Updates settings and the menu item work.
    public let isAvailable: Bool
    /// False while Sparkle is already checking or installing.
    public private(set) var canCheckForUpdates = false

    /// True while the app is in the middle of something an update must not cut off (changing a phone, a running
    /// game). A relaunch to install then waits until it's false.
    @ObservationIgnored public var isBusy: @MainActor () -> Bool = { false }

    @ObservationIgnored private var controller: SPUStandardUpdaterController?
    @ObservationIgnored private var observation: NSKeyValueObservation?
    @ObservationIgnored private var pendingRelaunch: (() -> Void)?

    private override init() {
        isAvailable = Self.isAllowed && Self.isReady(info: Bundle.main.infoDictionary ?? [:], bundleURL: Bundle.main.bundleURL)
        super.init()
        guard isAvailable else { return }
        let controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: self, userDriverDelegate: nil)
        self.controller = controller
        observation = controller.updater.observe(\.canCheckForUpdates, options: [.initial, .new]) { [weak self] _, _ in
            Task { @MainActor in self?.refreshCanCheck() }
        }
    }

    /// Whether Sparkle can work for this app: a real public key (not empty, not a "__KEY__" placeholder), a feed
    /// (Info.plist's http or https URL with no "__FEED__" placeholder in it, or `APP_FEED_URL`), a real .app, and not
    /// a test run.
    public nonisolated static func isReady(info: [String: Any], bundleURL: URL,
                                           env: [String: String] = ProcessInfo.processInfo.environment) -> Bool {
        let key = info["SUPublicEDKey"] as? String ?? ""
        let feed = info["SUFeedURL"] as? String ?? ""
        return !AppShell.isTestRun(env: env)
            && !key.isEmpty && !key.hasPrefix("__")
            && (isRealFeed(feed) || testFeed(env: env) != nil)
            && bundleURL.pathExtension == "app"
    }

    /// An http or https URL with a host and no "__PLACEHOLDER__" left from the app template.
    nonisolated static func isRealFeed(_ feed: String) -> Bool {
        guard !feed.contains("__"), let url = URL(string: feed), let scheme = url.scheme?.lowercased(),
              scheme == "https" || scheme == "http", !(url.host ?? "").isEmpty else { return false }
        return true
    }

    private func refreshCanCheck() {
        canCheckForUpdates = controller?.updater.canCheckForUpdates ?? false
    }

    /// Shows Sparkle's window and looks for a new version now.
    public func checkForUpdates() {
        controller?.checkForUpdates(nil)
    }

    /// When Sparkle last looked for an update, or nil before the first check.
    public var lastCheck: Date? {
        controller?.updater.lastUpdateCheckDate
    }

    /// Sparkle's own setting, kept in the app's defaults.
    public var automaticallyChecks: Bool {
        get { controller?.updater.automaticallyChecksForUpdates ?? false }
        set { controller?.updater.automaticallyChecksForUpdates = newValue }
    }

    nonisolated static func testFeed(env: [String: String] = ProcessInfo.processInfo.environment) -> String? {
        let feed = env["APP_FEED_URL"]
        return feed?.isEmpty == false ? feed : nil
    }

    private func relaunchWhenIdle() {
        guard let pending = pendingRelaunch else { return }
        if isBusy() {
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(2))
                self.relaunchWhenIdle()
            }
        } else {
            pendingRelaunch = nil
            pending()
        }
    }
}

extension AppUpdater: SPUUpdaterDelegate {
    public nonisolated func feedURLString(for updater: SPUUpdater) -> String? {
        Self.testFeed()
    }

    public nonisolated func updater(_ updater: SPUUpdater, shouldPostponeRelaunchForUpdate item: SUAppcastItem,
                                    untilInvokingBlock installHandler: @escaping () -> Void) -> Bool {
        // Sparkle calls this on the main thread and hands the block over to be called later, on the main thread too.
        nonisolated(unsafe) let handler = installHandler
        return MainActor.assumeIsolated {
            guard isBusy() else { return false }
            pendingRelaunch = handler
            relaunchWhenIdle()
            return true
        }
    }
}
