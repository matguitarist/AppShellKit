import AppShellKit
import SwiftUI

/// The spacing scale. Every padding, spacing, and size sits on a 4 pt grid.
///
///     APP_GRID=1 MyApp     // draw the grid, margins, and probes over the window
///
/// Snapshot mode also writes `<page>-<mode>-layout.json`, which `tools/check-layout.swift` checks.
public enum Space {
    public static let xs: CGFloat = 4
    public static let sm: CGFloat = 8
    public static let md: CGFloat = 12
    public static let lg: CGFloat = 16
    public static let xl: CGFloat = 20
    public static let xxl: CGFloat = 24
    public static let section: CGFloat = 32
    /// Window and page margins.
    public static let margin: CGFloat = 20
}

/// Corner radii. Cards on a page use `card`, banners `banner`, small controls and swatches `control`.
public enum Radius {
    public static let control: CGFloat = 8
    public static let banner: CGFloat = 12
    public static let card: CGFloat = 16
}

public extension View {
    /// The quiet fill behind a card or banner on a page.
    func cardBackground(_ radius: CGFloat = Radius.card, highlighted: Bool = false) -> some View {
        background(.quaternary.opacity(highlighted ? 0.6 : 0.25), in: .rect(cornerRadius: radius, style: .continuous))
    }

    /// Marks an area (a page, a card, a sheet) with the page margin as its inset (`AppShellKit` checks the rest).
    func gridArea(_ name: String) -> some View {
        gridArea(name, inset: Space.margin)
    }
}
