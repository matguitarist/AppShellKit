import AppKit
import AppShellKit
import Observation
import SwiftUI

/// One accent color in three shades. Everything else is Apple's look.
/// People pick the accent in Settings > Appearance (`AppearanceSettings`).
/// Light and dark mode follow the Mac: there is no app-specific mode setting.
///
///     APP_ACCENT=mint MyApp   // run with another accent, to compare
public struct AccentOption: Identifiable, Hashable, Sendable {
    public struct Shades: Hashable, Sendable {
        public let light: UInt32
        public let base: UInt32
        public let deep: UInt32

        public init(light: UInt32, base: UInt32, deep: UInt32) {
            self.light = light
            self.base = base
            self.deep = deep
        }
    }

    public let id: String
    public let name: String
    /// `nil` follows the accent color in System Settings.
    public let shades: Shades?
    /// Text on the accent: white, or dark ink for bright accents like yellow.
    public var darkText: Bool

    public init(id: String, name: String, shades: Shades?, darkText: Bool = false) {
        self.id = id
        self.name = name
        self.shades = shades
        self.darkText = darkText
    }

    /// For `.tint`. `nil` keeps the system accent.
    public var tint: Color? { shades.map { Color(hex: $0.base) } }
    /// The flat accent color.
    public var accent: Color { tint ?? .accentColor }
    /// Accent-colored text and symbols on a plain or tinted background: the deep shade in light mode, the light
    /// shade in dark mode, so both read cleanly.
    public var accentText: Color { shades.map { Color(light: $0.deep, dark: $0.light) } ?? .accentColor }
    /// Text and symbols on an accent fill.
    public var onAccent: Color { darkText ? Color(hex: 0x16161C) : .white }

    public static var all: [AccentOption] {
        [
            AccentOption(id: "system", name: String(localized: "System", bundle: .module), shades: nil),
            AccentOption(id: "blue", name: String(localized: "Blue", bundle: .module), shades: .init(light: 0x7CC0FF, base: 0x0A84FF, deep: 0x0064D2)),
            AccentOption(id: "indigo", name: String(localized: "Indigo", bundle: .module), shades: .init(light: 0xA5ADFF, base: 0x5E6AD2, deep: 0x4650B8)),
            AccentOption(id: "violet", name: String(localized: "Violet", bundle: .module), shades: .init(light: 0xB9A6FF, base: 0x7B5CFF, deep: 0x6342E6)),
            AccentOption(id: "pink", name: String(localized: "Pink", bundle: .module), shades: .init(light: 0xFF9CCB, base: 0xE84A93, deep: 0xC0306F)),
            AccentOption(id: "red", name: String(localized: "Red", bundle: .module), shades: .init(light: 0xFF8A9A, base: 0xE11D48, deep: 0xBE123C)),
            AccentOption(id: "orange", name: String(localized: "Orange", bundle: .module), shades: .init(light: 0xFFB87A, base: 0xF97316, deep: 0xC2410C)),
            AccentOption(id: "yellow", name: String(localized: "Yellow", bundle: .module), shades: .init(light: 0xFFE17A, base: 0xF5B800, deep: 0x946800), darkText: true),
            AccentOption(id: "mint", name: String(localized: "Mint", bundle: .module), shades: .init(light: 0x8EEBC4, base: 0x2BC48A, deep: 0x0F7A55), darkText: true),
            AccentOption(id: "teal", name: String(localized: "Teal", bundle: .module), shades: .init(light: 0x8BE9F5, base: 0x06B6D4, deep: 0x0E7490), darkText: true),
            AccentOption(id: "graphite", name: String(localized: "Graphite", bundle: .module), shades: .init(light: 0xC7C7CC, base: 0x7C7C84, deep: 0x55555C)),
        ]
    }
}

/// Backward-compatible alias for `AccentOption`.
public typealias Theme = AccentOption

/// The chosen accent, saved in `UserDefaults`. Views that read `theme` redraw when it changes.
/// Call `ThemeStore.configure(defaultID:brand:)` at launch if the app ships with a custom default or brand color.
@MainActor
@Observable
public final class ThemeStore {
    public static let shared = ThemeStore()

    /// The `UserDefaults` key storing the chosen accent id.
    public static let defaultsKey = "appearance.accent"

    /// The accent the app ships with. Keep `"system"` so the app follows the accent people chose for their Mac.
    public private(set) var defaultID: String

    /// The app's brand color, or `nil`. Like Apple's own apps, the brand shows only while the Mac's accent is
    /// Multicolor (System Settings > Appearance). Any other Mac accent wins.
    public private(set) var brand: AccentOption?

    /// Currently active accent ID. Persisted unless running in a test run (`APP_STORE` set).
    public var themeID: String {
        didSet {
            guard !isTestRun, !suppressSave else { return }
            defaults.set(themeID, forKey: Self.defaultsKey)
        }
    }

    /// True while the Mac's accent is Multicolor.
    public private(set) var macIsMulticolor: Bool

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let environment: [String: String]
    @ObservationIgnored private let isTestRun: Bool
    @ObservationIgnored private var suppressSave = false
    @ObservationIgnored nonisolated(unsafe) private var observer: (any NSObjectProtocol)?

    public var theme: AccentOption {
        let all = AccentOption.all
        let chosen = all.first { $0.id == themeID } ?? all[0]
        if chosen.id == "system", macIsMulticolor, let brand {
            return AccentOption(id: "system", name: chosen.name, shades: brand.shades, darkText: brand.darkText)
        }
        return chosen
    }

    public init(
        defaultID: String = "system",
        brand: AccentOption? = nil,
        defaults: UserDefaults = .standard,
        environment: [String: String] = ProcessInfo.processInfo.environment,
        isTestRun: Bool? = nil,
        macIsMulticolor: Bool? = nil
    ) {
        self.defaultID = defaultID
        self.brand = brand
        self.defaults = defaults
        self.environment = environment
        self.isTestRun = isTestRun ?? AppShell.isTestRun(env: environment)
        self.macIsMulticolor = macIsMulticolor ?? Self.readMulticolor()
        let envAccent = environment["APP_ACCENT"].flatMap { $0.isEmpty ? nil : $0 }
        self.themeID = envAccent ?? defaults.string(forKey: Self.defaultsKey) ?? defaultID
        observer = NotificationCenter.default.addObserver(
            forName: NSColor.systemColorsDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.macIsMulticolor = Self.readMulticolor() }
        }
    }

    deinit {
        if let observer {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    /// Configures the default accent and optional Multicolor brand color for this store.
    /// If the user has not chosen an accent and `APP_ACCENT` is not set, updates `themeID` to `defaultID`
    /// without persisting it as a user override.
    public func configure(defaultID: String = "system", brand: AccentOption? = nil) {
        self.defaultID = defaultID
        self.brand = brand
        let hasEnvAccent = !(environment["APP_ACCENT"] ?? "").isEmpty
        let hasStoredAccent = defaults.string(forKey: Self.defaultsKey) != nil
        if !hasEnvAccent && !hasStoredAccent {
            suppressSave = true
            themeID = defaultID
            suppressSave = false
        }
    }

    /// Configures `ThemeStore.shared` with the app's default accent and optional Multicolor brand color.
    public static func configure(defaultID: String = "system", brand: AccentOption? = nil) {
        shared.configure(defaultID: defaultID, brand: brand)
    }

    /// Updates `macIsMulticolor` for tests without depending on the host Mac's System Settings.
    func setMacIsMulticolor(_ value: Bool) {
        macIsMulticolor = value
    }

    /// The Mac stores no accent number while the accent is Multicolor.
    private static func readMulticolor() -> Bool {
        UserDefaults.standard.object(forKey: "AppleAccentColor") == nil
    }
}

/// Accent tokens for views. Never hard-code an accent hex in a view.
@MainActor
public enum Palette {
    public static var accent: Color { ThemeStore.shared.theme.accent }
    public static var accentText: Color { ThemeStore.shared.theme.accentText }
    public static var onAccent: Color { ThemeStore.shared.theme.onAccent }
}

public extension View {
    /// Applies the chosen accent to everything below. Put it on every scene's root.
    func themed(store: ThemeStore = .shared) -> some View {
        modifier(Themed(store: store))
    }
}

private struct Themed: ViewModifier {
    var store: ThemeStore

    func body(content: Content) -> some View {
        content.tint(store.theme.tint)
    }
}

public extension Color {
    init(hex: UInt32) {
        self.init(nsColor: NSColor(hex: hex))
    }

    /// A color with a light and a dark value: `Color(light: 0x0064D2, dark: 0x7CC0FF)`.
    /// Add the two high-contrast values for Increase Contrast; they default to the normal ones.
    init(light: UInt32, dark: UInt32, highContrastLight: UInt32? = nil, highContrastDark: UInt32? = nil) {
        self.init(nsColor: NSColor(name: nil) { appearance in
            switch appearance.bestMatch(from: [.aqua, .darkAqua, .accessibilityHighContrastAqua,
                                               .accessibilityHighContrastDarkAqua]) {
            case .darkAqua: NSColor(hex: dark)
            case .accessibilityHighContrastAqua: NSColor(hex: highContrastLight ?? light)
            case .accessibilityHighContrastDarkAqua: NSColor(hex: highContrastDark ?? dark)
            default: NSColor(hex: light)
            }
        })
    }
}

public extension NSColor {
    convenience init(hex: UInt32) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255,
                  alpha: 1)
    }
}
