import SwiftUI

/// Sample words shown inside `AccentPreview`. Apps can use `.standard` or supply words from their own domain.
public struct AccentPreviewSample: Sendable, Equatable {
    public struct SidebarItem: Sendable, Equatable {
        public let title: String
        public let symbol: String
        public let selected: Bool

        public init(title: String, symbol: String, selected: Bool = false) {
            self.title = title
            self.symbol = symbol
            self.selected = selected
        }
    }

    public struct RowItem: Sendable, Equatable {
        public let title: String
        public let done: Bool
        public let tag: String?
        public let doneSymbol: String
        public let pendingSymbol: String
        public let strikethroughWhenDone: Bool

        public init(
            title: String,
            done: Bool,
            tag: String? = nil,
            doneSymbol: String = "checkmark.circle.fill",
            pendingSymbol: String = "circle",
            strikethroughWhenDone: Bool = true
        ) {
            self.title = title
            self.done = done
            self.tag = tag
            self.doneSymbol = doneSymbol
            self.pendingSymbol = pendingSymbol
            self.strikethroughWhenDone = strikethroughWhenDone
        }
    }

    public var sidebarItems: [SidebarItem]
    public var heading: String
    public var badge: String
    public var rows: [RowItem]
    public var actionTitle: String
    public var actionSymbol: String
    public var toggleTitle: String

    public init(
        sidebarItems: [SidebarItem],
        heading: String,
        badge: String,
        rows: [RowItem],
        actionTitle: String,
        actionSymbol: String = "plus",
        toggleTitle: String
    ) {
        self.sidebarItems = sidebarItems
        self.heading = heading
        self.badge = badge
        self.rows = rows
        self.actionTitle = actionTitle
        self.actionSymbol = actionSymbol
        self.toggleTitle = toggleTitle
    }

    /// Default localized sample window shown in `AppearanceSettings`.
    public static var standard: AccentPreviewSample {
        AccentPreviewSample(
            sidebarItems: [
                .init(title: String(localized: "Inbox", bundle: .module), symbol: "tray", selected: true),
                .init(title: String(localized: "Today", bundle: .module), symbol: "star"),
                .init(title: String(localized: "Done", bundle: .module), symbol: "checkmark.circle"),
            ],
            heading: String(localized: "Inbox", bundle: .module),
            badge: String(localized: "1 left", bundle: .module),
            rows: [
                .init(title: String(localized: "Pick a color", bundle: .module), done: true),
                .init(
                    title: String(localized: "Ship the first build", bundle: .module),
                    done: false,
                    tag: String(localized: "Today", bundle: .module)
                ),
            ],
            actionTitle: String(localized: "Add Task", bundle: .module),
            actionSymbol: "plus",
            toggleTitle: String(localized: "Focus", bundle: .module)
        )
    }
}

/// Settings > Appearance: the accent color. Light and dark mode follow the Mac.
public struct AppearanceSettings: View {
    @Bindable private var store: ThemeStore
    private let sample: AccentPreviewSample

    public init(store: ThemeStore = .shared, sample: AccentPreviewSample = .standard) {
        self.store = store
        self.sample = sample
    }

    public var body: some View {
        Section {
            AccentPreview(store: store, sample: sample)
                .padding(.vertical, Space.xs)
            LabeledContent {
                VStack(alignment: .trailing, spacing: Space.xs) {
                    HStack(spacing: Space.sm) {
                        ForEach(AccentOption.all) { theme in
                            AccentSwatch(theme: theme, selected: store.themeID == theme.id) {
                                store.themeID = theme.id
                            }
                        }
                    }
                    Text(store.theme.name)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } label: {
                Text("Accent color", bundle: .module)
            }
        }
    }
}

/// A small sample window in the chosen accent: a sidebar, two rows, a tag, a button, and a switch.
/// It redraws live as people pick a color.
public struct AccentPreview: View {
    private let store: ThemeStore
    private let sample: AccentPreviewSample
    private let shape = RoundedRectangle(cornerRadius: Radius.banner, style: .continuous)

    public init(store: ThemeStore = .shared, sample: AccentPreviewSample = .standard) {
        self.store = store
        self.sample = sample
    }

    private var activeTheme: AccentOption { store.theme }

    public var body: some View {
        HStack(spacing: 0) {
            sidebar
            Divider()
            content
        }
        .frame(height: 152)
        .background(.background, in: shape)
        .clipShape(shape)
        .overlay(shape.strokeBorder(.separator, lineWidth: 1))
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Preview of the accent color", bundle: .module))
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            HStack(spacing: Space.xs) {
                ForEach(0..<3, id: \.self) { _ in
                    Circle().fill(.quaternary).frame(width: 8, height: 8)
                }
            }
            .padding(.leading, Space.xs)
            .padding(.bottom, Space.sm)
            ForEach(Array(sample.sidebarItems.enumerated()), id: \.offset) { _, item in
                sidebarRow(item.title, symbol: item.symbol, selected: item.selected)
            }
            Spacer(minLength: 0)
        }
        .padding(Space.sm)
        .frame(width: 128)
        .background(.background.secondary)
    }

    private func sidebarRow(_ title: String, symbol: String, selected: Bool) -> some View {
        Label(title, systemImage: symbol)
            .font(.callout)
            .foregroundStyle(selected ? activeTheme.onAccent : .primary)
            .padding(.horizontal, Space.sm)
            .frame(maxWidth: .infinity, minHeight: 24, alignment: .leading)
            .background(selected ? activeTheme.accent : .clear,
                        in: RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: Space.sm) {
            HStack(alignment: .firstTextBaseline) {
                Text(sample.heading).font(.headline)
                Spacer()
                Text(sample.badge).font(.caption).foregroundStyle(activeTheme.accentText)
            }
            ForEach(Array(sample.rows.enumerated()), id: \.offset) { _, row in
                sampleRow(row)
            }
            Spacer(minLength: 0)
            // Drawn, not real controls: the preview is a picture, and real controls turn gray when the window
            // is not in front.
            HStack {
                Label(sample.actionTitle, systemImage: sample.actionSymbol)
                    .font(.callout.weight(.medium))
                    .foregroundStyle(activeTheme.onAccent)
                    .padding(.horizontal, Space.md)
                    .frame(height: 24)
                    .background(activeTheme.accent, in: Capsule())
                Spacer()
                Text(sample.toggleTitle).font(.caption).foregroundStyle(.secondary)
                Capsule()
                    .fill(activeTheme.accent)
                    .frame(width: 28, height: 16)
                    .overlay(alignment: .trailing) {
                        Circle().fill(.white).padding(2).shadow(color: .black.opacity(0.2), radius: 1, y: 1)
                    }
            }
        }
        .padding(Space.md)
    }

    private func sampleRow(_ row: AccentPreviewSample.RowItem) -> some View {
        HStack(spacing: Space.sm) {
            Image(systemName: row.done ? row.doneSymbol : row.pendingSymbol)
                .foregroundStyle(row.done ? AnyShapeStyle(activeTheme.accent) : AnyShapeStyle(.tertiary))
            Text(row.title)
                .strikethrough(row.done && row.strikethroughWhenDone)
                .foregroundStyle(row.done && row.strikethroughWhenDone ? .secondary : .primary)
            Spacer()
            if let tag = row.tag {
                Text(tag)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(activeTheme.accentText)
                    .padding(.horizontal, Space.sm)
                    .padding(.vertical, 2)
                    .background(activeTheme.accent.opacity(0.15), in: Capsule())
            }
        }
        .font(.callout)
    }
}

/// One color dot, like the accent row in System Settings.
public struct AccentSwatch: View {
    public let theme: AccentOption
    public let selected: Bool
    public let choose: () -> Void

    public init(theme: AccentOption, selected: Bool, choose: @escaping () -> Void) {
        self.theme = theme
        self.selected = selected
        self.choose = choose
    }

    public var body: some View {
        Button(action: choose) {
            Circle()
                .fill(fill)
                .frame(width: 16, height: 16)
                .overlay {
                    if selected {
                        Circle().fill(theme.onAccent).frame(width: 6, height: 6) // grid: ok
                    }
                }
                .overlay(Circle().strokeBorder(.primary.opacity(0.15), lineWidth: 1))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(theme.name)
        .accessibilityLabel(theme.name)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var fill: AnyShapeStyle {
        if let tint = theme.tint {
            AnyShapeStyle(tint)
        } else {
            AnyShapeStyle(AngularGradient(colors: [.red, .orange, .yellow, .green, .blue, .purple, .pink, .red],
                                          center: .center))
        }
    }
}
