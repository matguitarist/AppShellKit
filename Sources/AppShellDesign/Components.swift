import AppKit
import SwiftUI

/// A symbol on a tinted rounded square, like the icons in System Settings.
public struct IconTile: View {
    public let symbol: String
    public var size: CGFloat

    public init(symbol: String, size: CGFloat = 32) {
        self.symbol = symbol
        self.size = size
    }

    public var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.5, weight: .semibold))
            .foregroundStyle(Palette.onAccent)
            .frame(width: size, height: size)
            .background(Palette.accent.gradient, in: RoundedRectangle(cornerRadius: size * 0.25, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// The first row of a page: icon, title, summary, and optional action buttons.
public struct PageHeader<Actions: View>: View {
    public let symbol: String
    public let title: String
    public let summary: String
    @ViewBuilder public var actions: Actions

    public init(symbol: String, title: String, summary: String, @ViewBuilder actions: () -> Actions) {
        self.symbol = symbol
        self.title = title
        self.summary = summary
        self.actions = actions()
    }

    public var body: some View {
        HStack(alignment: .top, spacing: Space.lg) {
            IconTile(symbol: symbol, size: 48)
            VStack(alignment: .leading, spacing: Space.xs) {
                Text(title).font(.title2.weight(.semibold))
                Text(summary)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if Actions.self != EmptyView.self {
                    HStack(spacing: Space.sm) { actions }
                        .padding(.top, Space.sm)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, Space.sm)
    }
}

public extension PageHeader where Actions == EmptyView {
    init(symbol: String, title: String, summary: String) {
        self.init(symbol: symbol, title: title, summary: summary) { EmptyView() }
    }
}

/// A small capsule label under a row or beside a title: a version, a source, a state.
public struct Tag: View {
    public let text: String
    public let symbol: String
    public var style: Color?

    public init(text: String, symbol: String, style: Color? = nil) {
        self.text = text
        self.symbol = symbol
        self.style = style
    }

    public init(_ text: String, symbol: String, style: Color? = nil) {
        self.init(text: text, symbol: symbol, style: style)
    }

    public var body: some View {
        Label(text, systemImage: symbol)
            .font(.caption)
            .labelStyle(.titleAndIcon)
            .foregroundStyle(style.map { AnyShapeStyle($0) } ?? AnyShapeStyle(.secondary))
            .padding(.horizontal, Space.sm)
            .padding(.vertical, 2)
            .background(.quaternary.opacity(0.6), in: Capsule())
    }
}

/// A rounded card on the 4 pt grid.
public struct Card<Content: View>: View {
    @ViewBuilder public var content: Content

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Space.sm) { content }
            .padding(Space.lg)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(.background.secondary, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(.separator, lineWidth: 1))
    }
}

public extension Int64 {
    /// Human-readable file size (e.g. `"1.2 MB"`).
    var bytesText: String {
        ByteCountFormatter.string(fromByteCount: self, countStyle: .file)
    }
}

public extension UInt64 {
    /// Human-readable file size (e.g. `"1.2 MB"`).
    var bytesText: String {
        ByteCountFormatter.string(fromByteCount: Int64(clamping: self), countStyle: .file)
    }
}
