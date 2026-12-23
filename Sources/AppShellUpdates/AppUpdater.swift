import AppShellKit
import Foundation
import Observation
import Sparkle

/// Updates of the app itself through Sparkle: appcast.xml on the latest GitHub release (`SUFeedURL`), a zip signed
/// with the project's EdDSA key (`SUPublicEDKey`).
///
/// Sparkle starts only when it can work: a real key and a feed in Info.plist, a real .app, not a test run, and
/// `isAllowed` (false in a Debug build). `APP_FEED_URL` replaces the feed, to try an update from a local server
/// before publishing it.
@MainActor @Observable
public final class AppUpdater: NSObject {
    /// Whether Sparkle may start. False in a Debug build (SwiftPM and Xcode build the kit in the app's configuration),
    /// true otherwise. Set it before `shared` is first used: true to try updates from a Debug build, false to keep
    /// Sparkle off in another build.
    public static var isAllowed = !isDebugBuild

    #if DEBUG
    nonisolated static let isDebugBuild = true
    #else
    nonisolated static let isDebugBuild = false
    #endif

    public static let shared = AppUpdater()

    /// How often a postponed relaunch checks `isBusy` when the host app hasn't called `notifyIdle()`.
    static var pollInterval: Duration = .seconds(2)

    /// Sparkle is running: the Updates settings and the menu item work.
    public let isAvailable: Bool
    /// False while Sparkle is already checking or installing.
    public private(set) var canCheckForUpdates = false
    /// When Sparkle last looked for an update, or nil before the first check. Follows Sparkle, so a check made while
    /// Settings is open shows there at once.
    public private(set) var lastCheck: Date?
    private var checksAutomatically = false

    /// True while the app is in the middle of something an update must not cut off (changing a phone, a running
    /// game). A relaunch to install then waits until it's false. Call `notifyIdle()` when the work finishes to
    /// install immediately instead of waiting for the next poll.
    @ObservationIgnored public var isBusy: @MainActor () -> Bool = { false }

    @ObservationIgnored private var controller: SPUStandardUpdaterController?
    @ObservationIgnored private var settings: (any NSObject & UpdaterSettings)?
    @ObservationIgnored private var observer: KeyObserver?
    @ObservationIgnored private var pendingRelaunch: (() -> Void)?
    @ObservationIgnored private var idlePollTask: Task<Void, Never>?

    var hasPendingRelaunch: Bool { pendingRelaunch != nil }

    private override init() {
        isAvailable = Self.isAllowed && Self.isReady(info: Bundle.main.infoDictionary ?? [:], bundleURL: Bundle.main.bundleURL)
        super.init()
        guard isAvailable else { return }
        let controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: self, userDriverDelegate: nil)
        self.controller = controller
        watch(controller.updater)
    }

    /// An updater driven by `settings` alone, for tests: no Sparkle, no window.
    init(settings: some NSObject & UpdaterSettings) {
        isAvailable = true
        super.init()
        watch(settings)
    }

    /// Follows Sparkle's KVO-compliant properties, so the Updates section and the menu item refresh as they change.
    private func watch(_ settings: some NSObject & UpdaterSettings) {
        self.settings = settings
        observer = KeyObserver(settings, keys: [
            #keyPath(UpdaterSettings.canCheckForUpdates),
            #keyPath(UpdaterSettings.lastUpdateCheckDate),
            #keyPath(UpdaterSettings.automaticallyChecksForUpdates),
        ]) { [weak self] in
            if Thread.isMainThread {
                MainActor.assumeIsolated { self?.refresh() }
            } else {
                Task { @MainActor in self?.refresh() }
            }
        }
        refresh()
    }

    /// Whether Sparkle can work for this app: a real public key (not empty, not a "__KEY__" placeholder), a feed
    /// (Info.plist's http or https URL with no "__FEED__" placeholder in it, or a valid `APP_FEED_URL`), a real
    /// `.app`, and not a test run.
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

    private func refresh() {
        guard let settings else { return }
        if canCheckForUpdates != settings.canCheckForUpdates { canCheckForUpdates = settings.canCheckForUpdates }
        if lastCheck != settings.lastUpdateCheckDate { lastCheck = settings.lastUpdateCheckDate }
        if checksAutomatically != settings.automaticallyChecksForUpdates {
            checksAutomatically = settings.automaticallyChecksForUpdates
        }
    }

    /// Shows Sparkle's window and looks for a new version now.
    public func checkForUpdates() {
        controller?.checkForUpdates(nil)
    }

    /// Call when a busy operation finishes so any postponed update relaunch runs immediately instead of waiting
    /// for the next poll interval.
    public func notifyIdle() {
        guard let pending = pendingRelaunch, !isBusy() else { return }
        idlePollTask?.cancel()
        idlePollTask = nil
        pendingRelaunch = nil
        pending()
    }

    /// Sparkle's own setting, kept in the app's defaults. Follows Sparkle when it changes elsewhere.
    public var automaticallyChecks: Bool {
        get { checksAutomatically }
        set {
            guard let settings else { return }
            settings.automaticallyChecksForUpdates = newValue
            refresh()
        }
    }

    /// Returns `APP_FEED_URL` only when it is a valid http/https feed URL without template placeholders.
    nonisolated static func testFeed(env: [String: String] = ProcessInfo.processInfo.environment) -> String? {
        guard let feed = env["APP_FEED_URL"], isRealFeed(feed) else { return nil }
        return feed
    }

    @discardableResult
    func postponeRelaunch(_ handler: @escaping () -> Void) -> Bool {
        guard isBusy() else { return false }
        pendingRelaunch = handler
        scheduleIdlePoll()
        return true
    }

    private func scheduleIdlePoll() {
        idlePollTask?.cancel()
        idlePollTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: Self.pollInterval)
                guard !Task.isCancelled, let self else { return }
                guard let pending = self.pendingRelaunch else {
                    self.idlePollTask = nil
                    return
                }
                if !self.isBusy() {
                    self.idlePollTask = nil
                    self.pendingRelaunch = nil
                    pending()
                    return
                }
            }
        }
    }
}

/// What AppUpdater reads from Sparkle's SPUUpdater, each property KVO-compliant.
@MainActor @objc protocol UpdaterSettings {
    var canCheckForUpdates: Bool { get }
    var lastUpdateCheckDate: Date? { get }
    var automaticallyChecksForUpdates: Bool { get set }
}

extension SPUUpdater: UpdaterSettings {}

/// Calls `changed` whenever one of `keys` changes on `object`, until it goes away.
final class KeyObserver: NSObject, @unchecked Sendable {
    private let object: NSObject
    private let keys: [String]
    private let changed: @Sendable () -> Void

    init(_ object: NSObject, keys: [String], changed: @escaping @Sendable () -> Void) {
        self.object = object
        self.keys = keys
        self.changed = changed
        super.init()
        for key in keys { object.addObserver(self, forKeyPath: key, options: [], context: nil) }
    }

    deinit {
        for key in keys { object.removeObserver(self, forKeyPath: key) }
    }

    override func observeValue(forKeyPath keyPath: String?, of object: Any?, change: [NSKeyValueChangeKey: Any]?,
                               context: UnsafeMutableRawPointer?) {
        changed()
    }
}

extension AppUpdater: SPUUpdaterDelegate {
    public nonisolated func feedURLString(for updater: SPUUpdater) -> String? {
        Self.testFeed()
    }

    public nonisolated func updater(_ updater: SPUUpdater, shouldPostponeRelaunchForUpdate item: SUAppcastItem,
                                    untilInvokingBlock installHandler: @escaping () -> Void) -> Bool {
        nonisolated(unsafe) let handler = installHandler
        if Thread.isMainThread {
            return MainActor.assumeIsolated {
                postponeRelaunch(handler)
            }
        } else {
            return DispatchQueue.main.sync {
                MainActor.assumeIsolated {
                    postponeRelaunch(handler)
                }
            }
        }
    }
}
