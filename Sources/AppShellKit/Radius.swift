import CoreGraphics

/// The corner radii every app shares, so a card has the same corners in each one.
/// Cards on a page use `card`, banners `banner`, small controls and swatches `control`.
/// Draw them with `style: .continuous`, as the apps already do.
///
/// An app that still has its own `enum Radius` in `UI/Grid.swift` keeps using it (its own type wins over the
/// kit's), so adopting the kit's scale is one deletion in the app, at its own pace.
public enum Radius {
    /// Small controls, pills and swatches.
    public static let control: CGFloat = 8
    /// Banners.
    public static let banner: CGFloat = 12
    /// Cards on a page.
    public static let card: CGFloat = 16
}
