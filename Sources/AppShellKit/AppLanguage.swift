import AppKit

/// The app's own language, independent of macOS's. Stored as the app's AppleLanguages default, which macOS reads
/// at launch. The choices come from the app's bundle, so adding a translation adds it here.
public struct AppLanguage: Hashable, Sendable {
    /// A localization code ("fr", "pt-BR"), or nil to follow macOS.
    public let code: String?

    public init(code: String?) {
        self.code = code
    }

    public static let system = AppLanguage(code: nil)
    static let key = "AppleLanguages"

    /// The app's translations, sorted by their own names.
    public static let available: [AppLanguage] = available(in: Bundle.main.localizations)

    /// The translations in a list of localizations, without Base and without repeats, sorted by their own names.
    public static func available(in localizations: [String]) -> [AppLanguage] {
        Set(localizations)
            .subtracting(["Base"])
            .map { AppLanguage(code: $0) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// "Français", "English": each language named in itself, capitalized with its own locale, so never translated.
    public var name: String {
        guard let code else { return "" }
        let locale = Locale(identifier: code)
        let localized = locale.localizedString(forIdentifier: code) ?? code
        guard let first = localized.first else { return localized }
        return String(first).uppercased(with: locale) + localized.dropFirst()
    }

    /// The app's own choice. Read from its own defaults domain: UserDefaults.standard also answers with the Mac's
    /// language list, which would hide "follow macOS".
    public static var current: AppLanguage {
        launch.capture()
        return stored
    }

    private static var stored: AppLanguage {
        chosen(stored: storedLanguages(bundleIdentifier: Bundle.main.bundleIdentifier), among: available)
    }

    /// Reads the app's own stored `AppleLanguages` list, falling back to `UserDefaults.standard` cleanly when the
    /// process has no bundle identifier (such as a CLI tool or test runner).
    static func storedLanguages(bundleIdentifier: String?, defaults: UserDefaults = .standard) -> [String]? {
        if let bundleID = bundleIdentifier, !bundleID.isEmpty {
            return defaults.persistentDomain(forName: bundleID)?[key] as? [String]
        }
        return defaults.stringArray(forKey: key)
    }

    /// The choice a stored AppleLanguages list makes among the app's translations. Passes the full preference list
    /// so fallbacks like `["es", "fr"]` resolve cleanly; "fr-CA" set elsewhere still selects "fr"; a language the
    /// app doesn't have selects the one the app falls back to, which is what it shows; nothing stored follows macOS.
    public static func chosen(stored: [String]?, among available: [AppLanguage]) -> AppLanguage {
        guard let stored, !stored.isEmpty else { return .system }
        let codes = available.compactMap(\.code)
        guard !codes.isEmpty,
              let match = Bundle.preferredLocalizations(from: codes, forPreferences: stored).first,
              codes.contains(match) else { return .system }
        return AppLanguage(code: match)
    }

    /// What this run of the app uses (the setting can change after launch). Kept from the first time the app reads
    /// its language (`current`, `atLaunch`, the picker) or saves one (`apply()`), so a choice saved during this
    /// run never becomes the launch language.
    public static var atLaunch: AppLanguage {
        launch.value
    }

    static let launch = LaunchLanguage { stored }

    /// The language macOS would pick for the app, by name ("Français").
    public static var systemName: String {
        systemName(
            globalLanguages: UserDefaults.standard.persistentDomain(forName: UserDefaults.globalDomain)?[key] as? [String],
            appLanguages: storedLanguages(bundleIdentifier: Bundle.main.bundleIdentifier),
            preferredLanguages: Locale.preferredLanguages,
            currentIdentifier: Locale.current.identifier,
            among: available
        )
    }

    static func systemName(
        globalLanguages: [String]?,
        appLanguages: [String]?,
        preferredLanguages: [String],
        currentIdentifier: String,
        among available: [AppLanguage]
    ) -> String {
        let prefs = systemPreferences(
            globalLanguages: globalLanguages,
            appLanguages: appLanguages,
            preferredLanguages: preferredLanguages,
            currentIdentifier: currentIdentifier
        )
        let codes = available.compactMap(\.code)
        let code = Bundle.preferredLocalizations(from: codes, forPreferences: prefs).first ?? "en"
        return AppLanguage(code: code).name
    }

    /// Resolves macOS's language preferences without being misled by the app's own `AppleLanguages` override.
    static func systemPreferences(
        globalLanguages: [String]?,
        appLanguages: [String]?,
        preferredLanguages: [String],
        currentIdentifier: String
    ) -> [String] {
        if let global = globalLanguages, !global.isEmpty {
            return global
        }
        if let appOverride = appLanguages, !appOverride.isEmpty {
            var remaining = preferredLanguages
            for code in appOverride {
                if let first = remaining.first,
                   first.caseInsensitiveCompare(code) == .orderedSame {
                    remaining.removeFirst()
                }
            }
            if !remaining.isEmpty {
                return remaining
            }
            let currentLang = Locale(identifier: currentIdentifier).language.languageCode?.identifier ?? currentIdentifier
            let overriddenCurrent = appOverride.contains {
                $0.caseInsensitiveCompare(currentIdentifier) == .orderedSame
                    || $0.caseInsensitiveCompare(currentLang) == .orderedSame
            }
            return overriddenCurrent ? ["en"] : [currentIdentifier]
        }
        return preferredLanguages.isEmpty ? [currentIdentifier] : preferredLanguages
    }

    /// Saves the choice for the next launch. Test and snapshot runs never change the real setting.
    public func apply(defaults: UserDefaults = .standard) {
        apply(defaults: defaults, launch: Self.launch, isTestRun: AppShell.isTestRun())
    }

    func apply(defaults: UserDefaults, launch: LaunchLanguage, isTestRun: Bool) {
        launch.capture()
        guard !isTestRun else { return }
        if let code {
            defaults.set([code], forKey: Self.key)
        } else {
            defaults.removeObject(forKey: Self.key)
        }
    }

    /// Requests termination first and launches a replacement copy only once termination is confirmed
    /// (`NSApplication.willTerminateNotification`), waiting for this PID to exit so cancelling an
    /// unsaved-document sheet never spawns two simultaneous instances. When the bundle is missing or
    /// spawning fails, `onFailure` gets the error (by default an alert). Never in test and snapshot runs.
    @MainActor
    public static func relaunch(onFailure: @escaping @MainActor @Sendable (any Error) -> Void = { error in
        NSAlert(error: error).runModal()
    }) {
        guard !AppShell.isTestRun() else { return }
        relaunchCoordinator.relaunch(
            bundleURL: Bundle.main.bundleURL,
            pid: ProcessInfo.processInfo.processIdentifier,
            onFailure: onFailure
        )
    }

    @MainActor
    private static let relaunchCoordinator = RelaunchCoordinator()

    /// Arguments for `/bin/sh` to wait until `pid` exits (up to 5 s) and then reopen `bundlePath`.
    nonisolated static func relaunchArguments(pid: Int32, bundlePath: String) -> [String] {
        [
            "-c",
            "pid=$1; app=$2; i=0; while kill -0 \"$pid\" 2>/dev/null && [ $i -lt 50 ]; do sleep 0.1; i=$((i + 1)); done; /usr/bin/open -n \"$app\"",
            "relaunch",
            String(pid),
            bundlePath,
        ]
    }

    /// Quits only when the new copy opened; otherwise reports why and keeps this copy running.
    @MainActor
    static func finishRelaunch(error: (any Error)?, terminate: () -> Void, onFailure: (any Error) -> Void) {
        if let error {
            onFailure(error)
        } else {
            terminate()
        }
    }
}

/// Coordinates a safe relaunch: verifies the bundle exists, arms a one-shot `willTerminateNotification`
/// observer before asking the app to quit, and disarms if termination is cancelled (e.g. unsaved document).
@MainActor
final class RelaunchCoordinator {
    private let notificationCenter: NotificationCenter
    private let fileExists: (String) -> Bool
    private let terminate: @MainActor () -> Void
    private let hasPendingTerminationUI: @MainActor () -> Bool
    private let spawn: (Int32, URL) throws -> Void

    private var terminateObserver: (any NSObjectProtocol)?
    private var sheetEndObserver: (any NSObjectProtocol)?
    private var disarmTask: Task<Void, Never>?

    init(
        notificationCenter: NotificationCenter = .default,
        fileExists: @escaping (String) -> Bool = { FileManager.default.fileExists(atPath: $0) },
        terminate: @escaping @MainActor () -> Void = { NSApp.terminate(nil) },
        hasPendingTerminationUI: @escaping @MainActor () -> Bool = {
            NSApp?.modalWindow != nil || (NSApp?.windows.contains { $0.attachedSheet != nil } ?? false)
        },
        spawn: @escaping (Int32, URL) throws -> Void = { pid, bundleURL in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/bin/sh")
            process.arguments = AppLanguage.relaunchArguments(pid: pid, bundlePath: bundleURL.path)
            process.standardInput = FileHandle.nullDevice
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            try process.run()
        }
    ) {
        self.notificationCenter = notificationCenter
        self.fileExists = fileExists
        self.terminate = terminate
        self.hasPendingTerminationUI = hasPendingTerminationUI
        self.spawn = spawn
    }

    var isArmed: Bool { terminateObserver != nil }

    func relaunch(bundleURL: URL, pid: Int32, onFailure: @escaping @MainActor @Sendable (any Error) -> Void) {
        guard fileExists(bundleURL.path) else {
            onFailure(CocoaError(.fileNoSuchFile, userInfo: [NSURLErrorKey: bundleURL]))
            return
        }
        disarm()
        terminateObserver = notificationCenter.addObserver(
            forName: NSApplication.willTerminateNotification,
            object: nil,
            queue: nil
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.disarm()
                do {
                    try self.spawn(pid, bundleURL)
                } catch {
                    onFailure(error)
                }
            }
        }
        sheetEndObserver = notificationCenter.addObserver(
            forName: NSWindow.didEndSheetNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.scheduleDisarmIfIdle()
            }
        }

        terminate()

        // If `terminate()` returned without exiting synchronously and no save/confirmation sheet is up,
        // termination was cancelled immediately; disarm so a later normal quit does not relaunch.
        if isArmed && !hasPendingTerminationUI() {
            disarm()
        }
    }

    private func scheduleDisarmIfIdle() {
        disarmTask?.cancel()
        disarmTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled, let self, self.isArmed, !self.hasPendingTerminationUI() else { return }
            self.disarm()
        }
    }

    func disarm() {
        disarmTask?.cancel()
        disarmTask = nil
        if let terminateObserver {
            notificationCenter.removeObserver(terminateObserver)
            self.terminateObserver = nil
        }
        if let sheetEndObserver {
            notificationCenter.removeObserver(sheetEndObserver)
            self.sheetEndObserver = nil
        }
    }
}

public extension Locale {
    /// The locale the app's text is in, for formatting that must match it (dates in a French window on an English Mac).
    /// It keeps the region: "fr-CA" in the language list, or French picked in the app on a Mac set to Canada, formats
    /// as Canadian French, not as France's.
    static var app: Locale {
        Locale(identifier: appIdentifier(localization: Bundle.main.preferredLocalizations.first ?? "en",
                                         preferences: Locale.preferredLanguages,
                                         region: Locale.current.region?.identifier))
    }

    /// The first preferred language that is the app's localization, with its region ("fr-CA" for "fr"); without one,
    /// the localization with the Mac's region; the localization alone when there is no region either.
    /// Uses `Locale.Components` so BCP-47 extensions (such as `fr-u-ca-gregorian`) stay well-formed.
    static func appIdentifier(localization: String, preferences: [String], region: String?) -> String {
        let localization = localization.replacingOccurrences(of: "_", with: "-")
        let match = preferences
            .map { $0.replacingOccurrences(of: "_", with: "-") }
            .first { $0.caseInsensitiveCompare(localization) == .orderedSame
                || $0.lowercased().hasPrefix(localization.lowercased() + "-") }
        let identifier = match ?? localization
        guard let region, !region.isEmpty else { return identifier }
        var components = Locale.Components(identifier: identifier)
        guard components.languageComponents.region == nil else { return identifier }
        components.languageComponents.region = Locale.Region(region)
        return Locale(components: components).identifier(.bcp47)
    }
}

/// A language read once, then kept.
final class LaunchLanguage: @unchecked Sendable {
    private let lock = NSLock()
    private let read: () -> AppLanguage
    private var stored: AppLanguage?

    init(read: @escaping () -> AppLanguage) {
        self.read = read
    }

    var value: AppLanguage {
        lock.withLock {
            if let stored { return stored }
            let value = read()
            stored = value
            return value
        }
    }

    func capture() {
        _ = value
    }
}
