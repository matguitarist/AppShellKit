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

    /// "Français", "English": each language named in itself, so never translated.
    public var name: String {
        guard let code else { return "" }
        let name = Locale(identifier: code).localizedString(forIdentifier: code) ?? code
        return name.prefix(1).uppercased() + name.dropFirst()
    }

    /// The app's own choice. Read from its own defaults domain: UserDefaults.standard also answers with the Mac's
    /// language list, which would hide "follow macOS".
    public static var current: AppLanguage {
        launch.capture()
        return stored
    }

    private static var stored: AppLanguage {
        let domain = UserDefaults.standard.persistentDomain(forName: Bundle.main.bundleIdentifier ?? "")
        return chosen(stored: domain?[key] as? [String], among: available)
    }

    /// The choice a stored AppleLanguages list makes among the app's translations. "fr-CA" set elsewhere still
    /// selects "fr"; a language the app doesn't have selects the one the app falls back to, which is what it shows;
    /// nothing stored follows macOS.
    public static func chosen(stored: [String]?, among available: [AppLanguage]) -> AppLanguage {
        guard let stored = stored?.first else { return .system }
        let codes = available.compactMap(\.code)
        guard let match = Bundle.preferredLocalizations(from: codes, forPreferences: [stored]).first,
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
        let global = UserDefaults.standard.persistentDomain(forName: UserDefaults.globalDomain)?[key] as? [String]
            ?? Locale.preferredLanguages
        let code = Bundle.preferredLocalizations(from: available.compactMap(\.code), forPreferences: global).first ?? "en"
        return AppLanguage(code: code).name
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

    /// Opens a new copy of the app, which starts in the chosen language, and quits this one once the new copy
    /// opened. When it can't open, this copy keeps running and `onFailure` gets the error (by default an alert
    /// that says why). Never in test and snapshot runs.
    @MainActor
    public static func relaunch(onFailure: @escaping @MainActor @Sendable (any Error) -> Void = { error in
        NSAlert(error: error).runModal()
    }) {
        guard !AppShell.isTestRun() else { return }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration) { _, error in
            Task { @MainActor in
                finishRelaunch(error: error, terminate: { NSApp.terminate(nil) }, onFailure: onFailure)
            }
        }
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
    static func appIdentifier(localization: String, preferences: [String], region: String?) -> String {
        let localization = localization.replacingOccurrences(of: "_", with: "-")
        let match = preferences
            .map { $0.replacingOccurrences(of: "_", with: "-") }
            .first { $0.caseInsensitiveCompare(localization) == .orderedSame
                || $0.lowercased().hasPrefix(localization.lowercased() + "-") }
        let identifier = match ?? localization
        guard Locale(identifier: identifier).region == nil, let region, !region.isEmpty else { return identifier }
        return identifier + "-" + region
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
