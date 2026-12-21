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

/// One titled or untitled section inside a Help article.
public struct HelpSectionContent: Hashable, Sendable, Identifiable {
    public let id: String
    public let heading: String?
    public let paragraphs: [String]
    public let bullets: [String]
    public let shortcuts: [HelpShortcut]

    public init(
        heading: String? = nil,
        paragraphs: [String] = [],
        bullets: [String] = [],
        shortcuts: [HelpShortcut] = []
    ) {
        self.id = heading ?? paragraphs.first ?? bullets.first ?? shortcuts.first?.id ?? UUID().uuidString
        self.heading = heading
        self.paragraphs = paragraphs
        self.bullets = bullets
        self.shortcuts = shortcuts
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
        self.sections = sections
    }

    /// True when the query is empty or matches the title or any section text.
    public func matches(_ query: String) -> Bool {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return true }
        if title.localizedStandardContains(trimmed) { return true }
        return sections.contains { $0.matches(trimmed) }
    }
}

/// Shared Help window (`Help → <App> Help`) with searchable sidebar and calm Markdown-capable detail view.
public struct HelpWindowView: View {
    public static let windowID = "help"

    let appName: String
    let articles: [HelpArticle]
    @State private var selection: String?
    @State private var search = ""

    public init(appName: String, articles: [HelpArticle], initialTopicID: String? = nil) {
        self.appName = appName
        self.articles = articles
        _selection = State(initialValue: initialTopicID ?? articles.first?.id)
    }

    private var filtered: [HelpArticle] {
        articles.filter { $0.matches(search) }
    }

    private var activeArticle: HelpArticle? {
        filtered.first { $0.id == selection } ?? filtered.first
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
            .navigationSplitViewColumnWidth(min: 220, ideal: 250, max: 300)
        } detail: {
            if let article = activeArticle {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        Label(article.title, systemImage: article.symbol)
                            .font(.largeTitle.bold())
                            .padding(.bottom, 4)

                        ForEach(article.sections) { section in
                            VStack(alignment: .leading, spacing: 10) {
                                if let heading = section.heading, !heading.isEmpty {
                                    Text(heading)
                                        .font(.title3.weight(.semibold))
                                        .padding(.top, 4)
                                }
                                ForEach(section.paragraphs, id: \.self) { para in
                                    Self.markdownText(para)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                if !section.bullets.isEmpty {
                                    VStack(alignment: .leading, spacing: 6) {
                                        ForEach(section.bullets, id: \.self) { item in
                                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                                Text("•").foregroundStyle(.secondary)
                                                Self.markdownText(item)
                                                    .fixedSize(horizontal: false, vertical: true)
                                            }
                                        }
                                    }
                                    .padding(.leading, 4)
                                }
                                if !section.shortcuts.isEmpty {
                                    VStack(alignment: .leading, spacing: 6) {
                                        ForEach(section.shortcuts) { item in
                                            HStack(spacing: 12) {
                                                Text(item.keys)
                                                    .font(.system(.callout, design: .monospaced).weight(.medium))
                                                    .padding(.horizontal, 8)
                                                    .padding(.vertical, 3)
                                                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 6))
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
                    .padding(28)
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
        .navigationTitle(String(localized: "\(appName) Help", bundle: .module))
        .frame(minWidth: 720, minHeight: 480)
        .noInitialFocus()
    }

    nonisolated static func markdownAttributed(_ text: String) -> AttributedString? {
        try? AttributedString(
            markdown: text,
            options: AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        )
    }

    private static func markdownText(_ text: String) -> Text {
        if let attributed = markdownAttributed(text) {
            return Text(attributed)
        }
        return Text(verbatim: text)
    }
}

/// Replaces the default Help menu item with `<App> Help` (⌘?) opening `HelpWindowView.windowID`.
public struct HelpWindowCommands: Commands {
    @Environment(\.openWindow) private var openWindow
    let appName: String

    public init(appName: String) {
        self.appName = appName
    }

    public var body: some Commands {
        CommandGroup(replacing: .help) {
            Button(String(localized: "\(appName) Help", bundle: .module)) {
                openWindow(id: HelpWindowView.windowID)
            }
            .keyboardShortcut("?", modifiers: .command)
        }
    }
}
