import SwiftUI

/// One shortcut row inside a Help section (e.g. `⌘O` — `Install Mods…`).
public struct HelpShortcut: Hashable, Sendable, Identifiable {
    public let keys: String
    public let label: String
    public var id: String { "\(keys):\(label)" }

    public init(_ keys: String, _ label: String) {
        self.keys = keys
        self.label = label
    }
}

/// One titled or untitled section inside a Help article. Inline Markdown for paragraphs and bullets is parsed
/// once when constructed so searching or re-rendering never re-parses Markdown on every keystroke.
public struct HelpSectionContent: Hashable, Sendable, Identifiable {
    public let id: String
    public let heading: String?
    public let paragraphs: [String]
    public let bullets: [String]
    public let shortcuts: [HelpShortcut]
    /// Pre-parsed inline Markdown for `paragraphs`.
    public let parsedParagraphs: [AttributedString]
    /// Pre-parsed inline Markdown for `bullets`.
    public let parsedBullets: [AttributedString]
    let hasExplicitID: Bool

    public init(
        id: String? = nil,
        heading: String? = nil,
        paragraphs: [String] = [],
        bullets: [String] = [],
        shortcuts: [HelpShortcut] = []
    ) {
        self.hasExplicitID = id != nil
        self.id = id ?? Self.fallbackID(heading: heading, paragraphs: paragraphs, bullets: bullets, shortcuts: shortcuts)
        self.heading = heading
        self.paragraphs = paragraphs
        self.bullets = bullets
        self.shortcuts = shortcuts
        self.parsedParagraphs = paragraphs.map(Self.parseMarkdown)
        self.parsedBullets = bullets.map(Self.parseMarkdown)
    }

    fileprivate init(copying section: HelpSectionContent, id: String) {
        self.id = id
        self.heading = section.heading
        self.paragraphs = section.paragraphs
        self.bullets = section.bullets
        self.shortcuts = section.shortcuts
        self.parsedParagraphs = section.parsedParagraphs
        self.parsedBullets = section.parsedBullets
        self.hasExplicitID = section.hasExplicitID
    }

    private static func fallbackID(
        heading: String?,
        paragraphs: [String],
        bullets: [String],
        shortcuts: [HelpShortcut]
    ) -> String {
        heading ?? paragraphs.first ?? bullets.first ?? shortcuts.first?.id ?? "section"
    }

    /// Parses inline Markdown while preserving whitespace and falling back to plain text on malformed markup.
    public nonisolated static func parseMarkdown(_ text: String) -> AttributedString {
        HelpWindowView.markdownAttributed(text) ?? AttributedString(text)
    }

    public func matches(_ query: String) -> Bool {
        if let heading, heading.localizedStandardContains(query) { return true }
        if paragraphs.contains(where: { $0.localizedStandardContains(query) }) { return true }
        if bullets.contains(where: { $0.localizedStandardContains(query) }) { return true }
        if shortcuts.contains(where: { $0.keys.localizedStandardContains(query) || $0.label.localizedStandardContains(query) }) {
            return true
        }
        return false
    }
}

/// One topic in the shared Help window.
public struct HelpArticle: Identifiable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let symbol: String
    public let sections: [HelpSectionContent]

    public init(id: String, title: String, symbol: String, sections: [HelpSectionContent]) {
        self.id = id
        self.title = title
        self.symbol = symbol
        var seen: Set<String> = []
        self.sections = sections.enumerated().map { index, section in
            let candidate: String
            if section.hasExplicitID && !seen.contains(section.id) {
                candidate = section.id
            } else {
                var indexed = "\(id)#\(index)"
                while seen.contains(indexed) { indexed += "_\(index)" }
                candidate = indexed
            }
            seen.insert(candidate)
            return candidate == section.id ? section : HelpSectionContent(copying: section, id: candidate)
        }
    }

    /// True when the query is empty or matches the title or any section text.
    public func matches(_ query: String) -> Bool {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return true }
        if title.localizedStandardContains(trimmed) { return true }
        return sections.contains { $0.matches(trimmed) }
    }
}

/// Deep-link coordinator for opening `HelpWindowView` directly to a specific topic from any menu, button, or view.
///
///     HelpNavigation.shared.open("shortcuts", using: openWindow)
///     // Or with MenuDestination.window:
///     .window(HelpWindowView.windowID, prepare: { HelpNavigation.shared.select("shortcuts") })
@MainActor
@Observable
public final class HelpNavigation {
    public static let shared = HelpNavigation()

    /// Pending topic ID requested by a caller.
    public private(set) var requestedTopicID: String?
    /// Monotonically incremented on each request so re-selecting a topic clears search and jumps to it.
    public private(set) var requestToken: Int = 0

    public init() {}

    /// Queues `topicID` to be selected when the Help window opens or is already open.
    public func select(_ topicID: String) {
        requestedTopicID = topicID
        requestToken += 1
    }

    /// Selects `topicID` and opens the Help window (`HelpWindowView.windowID`).
    public func open(_ topicID: String, using openWindow: OpenWindowAction) {
        select(topicID)
        openWindow(id: HelpWindowView.windowID)
    }

    /// Consumes and clears the pending topic request.
    func consume() -> String? {
        defer { requestedTopicID = nil }
        return requestedTopicID
    }
}

/// Shared Help window (`Help → <App> Help`) with searchable sidebar and calm Markdown-capable detail view.
public struct HelpWindowView: View {
    public static let windowID = "help"

    let appName: String
    let articles: [HelpArticle]
    let initialTopicID: String?
    private let navigation: HelpNavigation
    @State private var selection: String?
    @State private var search = ""

    public init(
        appName: String,
        articles: [HelpArticle],
        initialTopicID: String? = nil,
        navigation: HelpNavigation = .shared
    ) {
        self.appName = appName
        self.articles = articles
        self.initialTopicID = initialTopicID
        self.navigation = navigation
        _selection = State(initialValue: initialTopicID ?? articles.first?.id)
    }

    private var filtered: [HelpArticle] {
        articles.filter { $0.matches(search) }
    }

    private var activeArticle: HelpArticle? {
        filtered.first { $0.id == selection } ?? filtered.first
    }

    /// Returns the selection ID that stays synchronized with the visible filtered list.
    nonisolated static func resolvedSelection(current: String?, filtered: [HelpArticle]) -> String? {
        if let current, filtered.contains(where: { $0.id == current }) {
            return current
        }
        return filtered.first?.id
    }

    public var body: some View {
        NavigationSplitView {
            List(filtered, selection: $selection) { article in
                Label(article.title, systemImage: article.symbol)
                    .tag(article.id)
            }
            .overlay {
                if filtered.isEmpty {
                    ContentUnavailableView.search(text: search)
                }
            }
            .navigationSplitViewColumnWidth(min: 220, ideal: 248, max: 300)
        } detail: {
            if let article = activeArticle {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        Label(article.title, systemImage: article.symbol)
                            .font(.largeTitle.bold())
                            .padding(.bottom, 4)

                        ForEach(Array(article.sections.enumerated()), id: \.offset) { _, section in
                            VStack(alignment: .leading, spacing: 12) {
                                if let heading = section.heading, !heading.isEmpty {
                                    Text(heading)
                                        .font(.title3.weight(.semibold))
                                        .padding(.top, 4)
                                }
                                ForEach(Array(section.parsedParagraphs.enumerated()), id: \.offset) { _, para in
                                    Text(para)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                if !section.parsedBullets.isEmpty {
                                    VStack(alignment: .leading, spacing: 8) {
                                        ForEach(Array(section.parsedBullets.enumerated()), id: \.offset) { _, item in
                                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                                Text("•").foregroundStyle(.secondary)
                                                Text(item)
                                                    .fixedSize(horizontal: false, vertical: true)
                                            }
                                        }
                                    }
                                    .padding(.leading, 4)
                                }
                                if !section.shortcuts.isEmpty {
                                    VStack(alignment: .leading, spacing: 8) {
                                        ForEach(Array(section.shortcuts.enumerated()), id: \.offset) { _, item in
                                            HStack(spacing: 12) {
                                                Text(item.keys)
                                                    .font(.system(.callout, design: .monospaced).weight(.medium))
                                                    .padding(.horizontal, 8)
                                                    .padding(.vertical, 4)
                                                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                                    .frame(minWidth: 64, alignment: .center)
                                                Text(item.label)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .frame(maxWidth: 680, alignment: .leading)
                    .padding(24)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
                }
                .id(article.id)
            } else {
                ContentUnavailableView(
                    String(localized: "Choose a Topic", bundle: .module),
                    systemImage: "questionmark.circle"
                )
            }
        }
        .searchable(
            text: $search,
            placement: .sidebar,
            prompt: Text(String(localized: "Search Help", bundle: .module))
        )
        .onChange(of: search) { _, _ in
            let next = Self.resolvedSelection(current: selection, filtered: filtered)
            if selection != next { selection = next }
        }
        .onAppear {
            applyPendingNavigation()
        }
        .onChange(of: navigation.requestToken) { _, _ in
            applyPendingNavigation()
        }
        .onChange(of: initialTopicID) { _, topic in
            if let topic { applyTopic(topic) }
        }
        .navigationTitle(String(localized: "\(appName) Help", bundle: .module))
        .frame(minWidth: 720, minHeight: 480)
        .noInitialFocus()
    }

    private func applyPendingNavigation() {
        guard let topic = navigation.consume() else { return }
        applyTopic(topic)
    }

    private func applyTopic(_ topicID: String) {
        guard articles.contains(where: { $0.id == topicID }) else { return }
        if !search.isEmpty { search = "" }
        selection = topicID
    }

    nonisolated static func markdownAttributed(_ text: String) -> AttributedString? {
        try? AttributedString(
            markdown: text,
            options: AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        )
    }
}

/// Replaces the default Help menu item with `<App> Help` (⌘?) opening `HelpWindowView.windowID`.
public struct HelpWindowCommands: Commands {
    @Environment(\.openWindow) private var openWindow
    let appName: String
    let topicID: String?

    public init(appName: String, topicID: String? = nil) {
        self.appName = appName
        self.topicID = topicID
    }

    public var body: some Commands {
        CommandGroup(replacing: .help) {
            Button(String(localized: "\(appName) Help", bundle: .module)) {
                if let topicID {
                    HelpNavigation.shared.open(topicID, using: openWindow)
                } else {
                    openWindow(id: HelpWindowView.windowID)
                }
            }
            .keyboardShortcut("?", modifiers: .command)
        }
    }
}
