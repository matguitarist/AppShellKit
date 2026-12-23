import AppKit
import AppShellKit
import SwiftUI

// The menus every Mac app shares, so they read and work the same everywhere:
//   StandardCommands  About (optional) and Check for Updates… in the app menu, and the Help menu:
//                     <App> Help (⌘?), the app's own help items, What’s New in <App>, <App> on GitHub,
//                     Report a Problem…, Show Log
//   PageCommands      ⌘1, ⌘2… at the top of View, one per sidebar page, reopening the main window
//   AboutPanel        the standard About panel with a few lines of credits and links
//   .whatsNew(…)      on the main window: the first launch of a newer version shows a sheet with
//                     its release notes (bundled at build time, release-notes/<version>.md)
// Each app gives its name, its GitHub repository and the hooks it has; what it doesn't give doesn't appear.

/// Where a menu item takes the person.
public enum MenuDestination {
    /// A window scene, by its id. `prepare` runs first, to pick a Help topic for instance.
    case window(String, prepare: (@MainActor () -> Void)? = nil)
    /// A page of the main window: `select` picks it, then the main window comes forward,
    /// reopened if it was closed.
    case page(@MainActor () -> Void)
}

/// What Check for Updates… does: typically wraps `AppUpdater.shared` in apps that use `AppShellUpdates`,
/// without requiring `AppShellDesign` to link Sparkle.
public struct AppUpdates {
    /// False in test runs and builds without an update key: the item stays, disabled.
    /// Read by the menu item's view, so a value that changes (Sparkle busy) is followed.
    public let isAvailable: @MainActor () -> Bool
    public let check: @MainActor () -> Void

    public init(isAvailable: @autoclosure @escaping @MainActor () -> Bool, check: @escaping @MainActor () -> Void) {
        self.isAvailable = isAvailable
        self.check = check
    }
}

/// The app's GitHub links: the repository, its releases, and a new issue pre-filled with the app version,
/// build, and macOS version (no personal data).
public struct RepositoryLinks: Hashable, Sendable {
    /// `"owner/name"`, as in `https://github.com/owner/name`.
    public let repository: String

    public init(repository: String) {
        self.repository = repository
    }

    public var home: URL {
        let base = URL(string: "https://github.com")!
        return repository
            .split(separator: "/")
            .reduce(base) { $0.appending(component: String($1)) }
    }

    public var releases: URL { home.appending(path: "releases") }
    public var latestRelease: URL { home.appending(path: "releases/latest") }

    public func newIssue(app: String) -> URL {
        let info = Bundle.main.infoDictionary ?? [:]
        let version = info["CFBundleShortVersionString"] as? String ?? "?"
        let build = info["CFBundleVersion"] as? String ?? "?"
        let system = ProcessInfo.processInfo.operatingSystemVersionString
        guard var components = URLComponents(url: home.appending(path: "issues/new"), resolvingAgainstBaseURL: false) else {
            return home
        }
        components.queryItems = [URLQueryItem(name: "body", value: "\n\n---\n\(app) \(version) (\(build)), macOS \(system)")]
        return components.url ?? home
    }
}

/// The app menu's About and Check for Updates…, and the whole Help menu.
public struct StandardCommands<HelpItems: View>: Commands {
    /// The app's name as menus show it: `"RenChan"`, `"SM Launcher Plus"`.
    public let app: String
    public let links: RepositoryLinks
    public let updates: AppUpdates?
    public let about: (@MainActor () -> Void)?
    public let help: MenuDestination?
    public let log: MenuDestination?
    public let logShortcut: KeyboardShortcut?
    public let mainWindow: String?
    public let helpItems: HelpItems

    /// - Parameters:
    ///   - app: The app's display name.
    ///   - repository: `"owner/name"` on GitHub.
    ///   - updates: Check for Updates…, after About.
    ///   - about: Replaces `About <App>` (an `AboutPanel` with credits, say).
    ///   - help: `<App> Help` (⌘?): the app's Help window.
    ///   - log: `Show Log`: the app's log page or window (`LogKit`), with `logShortcut` if it had one.
    ///   - mainWindow: The main `Window` scene's id, brought forward for a `.page` destination;
    ///     `nil` when the main scene is a `WindowGroup` (another window would open).
    ///   - helpItems: The app's own Help items, under `<App> Help`.
    public init(
        app: String,
        repository: String,
        updates: AppUpdates? = nil,
        about: (@MainActor () -> Void)? = nil,
        help: MenuDestination? = nil,
        log: MenuDestination? = nil,
        logShortcut: KeyboardShortcut? = nil,
        mainWindow: String? = "main",
        @ViewBuilder helpItems: () -> HelpItems
    ) {
        self.app = app
        self.links = RepositoryLinks(repository: repository)
        self.updates = updates
        self.about = about
        self.help = help
        self.log = log
        self.logShortcut = logShortcut
        self.mainWindow = mainWindow
        self.helpItems = helpItems()
    }

    public var body: some Commands {
        if let about {
            CommandGroup(replacing: .appInfo) {
                Button(String(localized: "About \(app)", bundle: .module)) { about() }
            }
        }
        if let updates {
            CommandGroup(after: .appInfo) {
                CheckForUpdatesItem(updates: updates)
            }
        }
        CommandGroup(replacing: .help) {
            StandardHelpItems(app: app, links: links, help: help, log: log, logShortcut: logShortcut,
                              mainWindow: mainWindow, helpItems: helpItems)
        }
    }
}

public extension StandardCommands where HelpItems == EmptyView {
    init(
        app: String,
        repository: String,
        updates: AppUpdates? = nil,
        about: (@MainActor () -> Void)? = nil,
        help: MenuDestination? = nil,
        log: MenuDestination? = nil,
        logShortcut: KeyboardShortcut? = nil,
        mainWindow: String? = "main"
    ) {
        self.init(app: app, repository: repository, updates: updates, about: about, help: help, log: log,
                  logShortcut: logShortcut, mainWindow: mainWindow) { EmptyView() }
    }
}

/// A view, so its enabled state follows the updater.
private struct CheckForUpdatesItem: View {
    let updates: AppUpdates

    var body: some View {
        Button(String(localized: "Check for Updates…", bundle: .module)) { updates.check() }
            .disabled(!updates.isAvailable())
    }
}

/// A view, so the items can open windows.
private struct StandardHelpItems<HelpItems: View>: View {
    let app: String
    let links: RepositoryLinks
    let help: MenuDestination?
    let log: MenuDestination?
    let logShortcut: KeyboardShortcut?
    let mainWindow: String?
    let helpItems: HelpItems
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        if let help {
            Button(String(localized: "\(app) Help", bundle: .module)) { go(help) }
                .keyboardShortcut("?", modifiers: .command)
        }
        helpItems
        if help != nil || HelpItems.self != EmptyView.self {
            Divider()
        }
        Button(String(localized: "What’s New in \(app)", bundle: .module)) { NSWorkspace.shared.open(links.latestRelease) }
        Button(String(localized: "\(app) on GitHub", bundle: .module)) { NSWorkspace.shared.open(links.home) }
        Button(String(localized: "Report a Problem…", bundle: .module)) { NSWorkspace.shared.open(links.newIssue(app: app)) }
        if let log {
            Divider()
            Button(String(localized: "Show Log", bundle: .module)) { go(log) }
                .keyboardShortcut(logShortcut)
        }
    }

    private func go(_ destination: MenuDestination) {
        switch destination {
        case .window(let id, let prepare):
            prepare?()
            openWindow(id: id)
        case .page(let select):
            select()
            if let mainWindow { openWindow(id: mainWindow) }
        }
    }
}

/// `⌘1`, `⌘2`… (`⌘0` for the tenth) at the top of the View menu, one per sidebar page.
/// Picking one selects the page and brings the main window forward, reopened if it was closed.
public struct PageCommands<Page: Hashable>: Commands {
    public let pages: [Page]
    public let title: (Page) -> String
    public let modifiers: EventModifiers
    public let isEnabled: @MainActor () -> Bool
    public let mainWindow: String?
    public let select: @MainActor (Page) -> Void

    /// - Parameters:
    ///   - pages: The sidebar pages in menu order.
    ///   - title: The page's name, already localized (the sidebar's).
    ///   - modifiers: `.command` by default; an app whose `⌘1`… mean something else gives its own.
    ///   - isEnabled: False while the pages can't show anything yet (no folder configured, say).
    ///   - mainWindow: The main `Window` scene's id, or `nil` for a `WindowGroup`.
    ///   - select: Selects the chosen page.
    public init(
        pages: [Page],
        title: @escaping (Page) -> String,
        modifiers: EventModifiers = .command,
        isEnabled: @autoclosure @escaping @MainActor () -> Bool = true,
        mainWindow: String? = "main",
        select: @escaping @MainActor (Page) -> Void
    ) {
        self.pages = pages
        self.title = title
        self.modifiers = modifiers
        self.isEnabled = isEnabled
        self.mainWindow = mainWindow
        self.select = select
    }

    public var body: some Commands {
        CommandGroup(before: .sidebar) {
            PageItems(pages: pages, title: title, modifiers: modifiers, isEnabled: isEnabled,
                      mainWindow: mainWindow, select: select)
            Divider()
        }
    }
}

private struct PageItems<Page: Hashable>: View {
    let pages: [Page]
    let title: (Page) -> String
    let modifiers: EventModifiers
    let isEnabled: @MainActor () -> Bool
    let mainWindow: String?
    let select: @MainActor (Page) -> Void
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        ForEach(Array(pages.enumerated()), id: \.offset) { index, page in
            Button(title(page)) {
                select(page)
                if let mainWindow { openWindow(id: mainWindow) }
            }
            .keyboardShortcut(index < 10 ? KeyboardShortcut(KeyEquivalent(Character(String((index + 1) % 10))), modifiers: modifiers) : nil)
            .disabled(!isEnabled())
        }
    }
}

/// The standard About panel (icon, name, version) with credits under it: short paragraphs,
/// then rows of links, small and centered. For apps that credit a game, a framework or a source.
@MainActor
public enum AboutPanel {
    public enum Credit: Sendable {
        /// A paragraph, already localized.
        case text(String)
        /// Links on one line, separated by `" · "`.
        case links([(title: String, url: URL)])
    }

    public static func show(_ credits: [Credit]) {
        var options: [NSApplication.AboutPanelOptionKey: Any] = [.credits: text(credits)]
        // Passed in: macOS can show a stale generic icon for a rebuilt app.
        if let icon = NSImage(named: "AppIcon") { options[.applicationIcon] = icon }
        NSApp.orderFrontStandardAboutPanel(options: options)
        NSApp.activate()
    }

    /// The credits as the panel shows them (a self-test can read their text and links).
    public static func text(_ credits: [Credit]) -> NSAttributedString {
        let font = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
        let text = NSMutableAttributedString()
        for (index, credit) in credits.enumerated() {
            if index > 0 { text.append(NSAttributedString(string: "\n\n", attributes: [.font: font])) }
            switch credit {
            case .text(let string):
                text.append(NSAttributedString(string: string, attributes: [.font: font, .foregroundColor: NSColor.secondaryLabelColor]))
            case .links(let links):
                for (position, link) in links.enumerated() {
                    if position > 0 {
                        text.append(NSAttributedString(string: " · ", attributes: [.font: font, .foregroundColor: NSColor.secondaryLabelColor]))
                    }
                    text.append(NSAttributedString(string: link.title, attributes: [.font: font, .link: link.url]))
                }
            }
        }
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        text.addAttribute(.paragraphStyle, value: style, range: NSRange(location: 0, length: text.length))
        return text
    }
}

// MARK: - What's New

/// The notes of the version that just opened, shown once in a sheet the first time a newer
/// version launches. The notes are bundled at build time (`release-notes/<version>.md` copied
/// into `Contents/Resources/release-notes` by `build.sh` or `project.yml`), never fetched: a build
/// without notes for its version shows nothing. A fresh install records its version silently.
/// Self-test and snapshot runs never show it and never touch the defaults.
public struct WhatsNew: Identifiable, Equatable, Sendable {
    public let version: String
    public let notes: String
    public var id: String { version }

    public init(version: String, notes: String) {
        self.version = version
        self.notes = notes
    }

    /// The last version that opened, in the app's defaults.
    public static let lastSeenKey = "WhatsNewLastSeenVersion"

    /// True when `current` is newer than `lastSeen`. A fresh install (`lastSeen` nil) is not.
    public static func isNewer(_ current: String, than lastSeen: String?) -> Bool {
        guard let lastSeen else { return false }
        return compare(current, lastSeen) == .orderedDescending
    }

    /// Versions compared number by number: `2.10 > 2.9`, `2.4 == 2.4.0`.
    public static func compare(_ a: String, _ b: String) -> ComparisonResult {
        func numbers(_ version: String) -> [Int] {
            version.split(separator: ".").map { Int($0.prefix { $0.isNumber }) ?? 0 }
        }
        let left = numbers(a), right = numbers(b)
        for index in 0..<max(left.count, right.count) {
            let l = index < left.count ? left[index] : 0, r = index < right.count ? right[index] : 0
            if l != r { return l < r ? .orderedAscending : .orderedDescending }
        }
        return .orderedSame
    }

    /// The running app's version.
    public static var currentVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
    }

    /// The notes bundled for `version`, `nil` when the build has none (or only an empty file).
    public static func bundled(_ version: String, in bundle: Bundle = .main) -> WhatsNew? {
        guard let url = bundle.url(forResource: version, withExtension: "md", subdirectory: "release-notes"),
              let text = try? String(contentsOf: url, encoding: .utf8),
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return WhatsNew(version: version, notes: text)
    }

    /// A self-test, snapshot, or other run on a `/tmp` store.
    public static var isTestRun: Bool {
        AppShell.isTestRun() || AppShell.isSnapshotRun() || CommandLine.arguments.contains("--selftest")
    }

    /// At launch: records this version as seen, and returns its notes when it is newer than the
    /// last version seen. `nil` on a fresh install, in a test run, or without bundled notes.
    public static func pending(
        defaults: UserDefaults = .standard,
        currentVersion: String? = nil,
        bundle: Bundle = .main,
        isTestRun: Bool? = nil
    ) -> WhatsNew? {
        guard !(isTestRun ?? self.isTestRun) else { return nil }
        let current = currentVersion ?? self.currentVersion
        // Copies from before What's New recorded nothing; Sparkle's last check tells them from a
        // fresh install, which never checked yet.
        let lastSeen = defaults.string(forKey: lastSeenKey)
            ?? (defaults.object(forKey: "SULastCheckTime") != nil ? "0" : nil)
        // An older build opened after a newer one keeps the newer one as seen.
        if let lastSeen, compare(current, lastSeen) == .orderedAscending { return nil }
        defaults.set(current, forKey: lastSeenKey)
        return isNewer(current, than: lastSeen) ? bundled(current, in: bundle) : nil
    }

    /// For snapshots: this version's bundled notes, or a short sample when the build has none.
    public static var sample: WhatsNew {
        bundled(currentVersion) ?? WhatsNew(version: currentVersion, notes: """
            ## Sample notes

            - **What’s New** shows the notes of a new version the first time it opens.
            - Notes come with the app, so nothing is downloaded at launch.
            """)
    }
}

/// Release notes as the sheet shows them: headings, list items and paragraphs, each with its
/// inline Markdown (bold, italics, code, links).
public enum NotesBlock: Equatable, Sendable {
    case heading(String)
    case item(marker: String, text: String)
    case paragraph(String)

    public static func parse(_ markdown: String) -> [NotesBlock] {
        var blocks: [NotesBlock] = []
        var paragraph: [String] = []
        var previousBlank = true
        func flush() {
            if !paragraph.isEmpty { blocks.append(.paragraph(paragraph.joined(separator: " "))) }
            paragraph = []
        }
        for raw in markdown.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            defer { previousBlank = line.isEmpty }
            if line.isEmpty {
                flush()
            } else if line.hasPrefix("#") {
                flush()
                blocks.append(.heading(String(line.drop { $0 == "#" }).trimmingCharacters(in: .whitespaces)))
            } else if line.hasPrefix("- ") || line.hasPrefix("* ") || line.hasPrefix("+ ") {
                flush()
                blocks.append(.item(marker: "•", text: String(line.dropFirst(2))))
            } else if let dot = line.firstIndex(of: "."), dot > line.startIndex, line[..<dot].allSatisfy(\.isNumber),
                      line[line.index(after: dot)...].hasPrefix(" ") {
                flush()
                blocks.append(.item(marker: String(line[...dot]), text: String(line[line.index(dot, offsetBy: 2)...])))
            } else if paragraph.isEmpty, !previousBlank, case .item(let marker, let text)? = blocks.last {
                // A list item that wraps onto the next line.
                blocks[blocks.count - 1] = .item(marker: marker, text: text + " " + line)
            } else {
                paragraph.append(line)
            }
        }
        flush()
        return blocks
    }

    public static func inline(_ text: String) -> AttributedString {
        (try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(text)
    }
}

/// The sheet on screen, if any: set by `pending()` at launch, or by a snapshot.
@MainActor @Observable
public final class WhatsNewState {
    public static let shared = WhatsNewState()
    public var shown: WhatsNew?

    public init(shown: WhatsNew? = nil) {
        self.shown = shown
    }
}

public extension View {
    /// On the main window's content: shows What's New once, the first time a newer version opens.
    func whatsNew(app: String, repository: String) -> some View {
        modifier(WhatsNewPresenter(app: app, links: RepositoryLinks(repository: repository)))
    }
}

private struct WhatsNewPresenter: ViewModifier {
    let app: String
    let links: RepositoryLinks
    @State private var state = WhatsNewState.shared

    func body(content: Content) -> some View {
        content
            .task {
                // pending() records the version, so a reopened window doesn't show it again.
                if state.shown == nil, let pending = WhatsNew.pending() { state.shown = pending }
            }
            .sheet(item: $state.shown) { whatsNew in
                ReleaseNotesSheet(app: app, whatsNew: whatsNew, links: links)
            }
    }
}

/// `"What’s New in <App> <version>"`, the notes, a link to every release, and Continue.
public struct ReleaseNotesSheet: View {
    public let app: String
    public let whatsNew: WhatsNew
    public let links: RepositoryLinks
    @Environment(\.dismiss) private var dismiss

    public init(app: String, whatsNew: WhatsNew, links: RepositoryLinks) {
        self.app = app
        self.whatsNew = whatsNew
        self.links = links
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Space.lg) {
            Text("What’s New in \(app) \(whatsNew.version)", bundle: .module)
                .font(.title3.weight(.semibold))
                .gridProbe("whats-new-title", area: "whats-new")
            notesScroll
            HStack {
                Link(String(localized: "All Releases", bundle: .module), destination: links.releases)
                    .gridProbe("whats-new-releases", area: "whats-new")
                Spacer()
                Button(String(localized: "Continue", bundle: .module)) { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(Space.xl)
        .frame(width: 480)
        .gridArea("whats-new")
        .noInitialFocus()
    }

    @ViewBuilder
    private var notesScroll: some View {
        let scroll = ScrollView {
            VStack(alignment: .leading, spacing: Space.sm) {
                ForEach(Array(NotesBlock.parse(whatsNew.notes).enumerated()), id: \.offset) { index, block in
                    blockView(block, first: index == 0)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .gridProbe("whats-new-notes", area: "whats-new")
        }
        if #available(macOS 15, *) {
            scroll.fitsContent(max: 420)
        } else {
            scroll.frame(maxHeight: 420)
        }
    }

    @ViewBuilder
    private func blockView(_ block: NotesBlock, first: Bool) -> some View {
        switch block {
        case .heading(let text):
            Text(NotesBlock.inline(text))
                .font(.headline)
                .padding(.top, first ? 0 : Space.sm)
        case .item(let marker, let text):
            HStack(alignment: .firstTextBaseline, spacing: Space.sm) {
                Text(marker).foregroundStyle(.secondary)
                Text(NotesBlock.inline(text)).fixedSize(horizontal: false, vertical: true)
            }
        case .paragraph(let text):
            Text(NotesBlock.inline(text)).fixedSize(horizontal: false, vertical: true)
        }
    }
}
