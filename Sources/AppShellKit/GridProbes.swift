import SwiftUI

// The layout checks every app shares. A view marks itself with gridArea or gridProbe; in a snapshot run
// (APP_SNAPSHOT) or with APP_GRID=1, each one's frame is kept, written next to each snapshot as
// <page>-<mode>-layout.json for tools/check-layout.swift, and drawn over the window by GridOverlay.
// The app keeps its own spacing scale (Space, Radius) in its UI/Grid.swift.

public extension View {
    /// Marks an area (a page, a card, a sheet). Probes inside it must sit on the grid and at least `inset` from its
    /// edges. Apps add `gridArea(_:)` with their own page margin.
    func gridArea(_ name: String, inset: CGFloat) -> some View {
        modifier(GridProbeModifier(kind: .area, name: name, area: name, edge: nil, inset: inset))
    }

    /// Marks a view inside `area`. Views with the same `edge` must share one leading edge. Pass `edge: nil` for
    /// views that sit side by side.
    func gridProbe(_ name: String, area: String, edge: String? = "lead") -> some View {
        modifier(GridProbeModifier(kind: .probe, name: name, area: area, edge: edge, inset: 0))
    }
}

/// Frames of every probe on screen, in window points with the origin at the top left.
@MainActor
@Observable
public final class GridProbes {
    public static let shared = GridProbes()
    /// On in a snapshot run and with APP_GRID=1; otherwise the modifiers do nothing.
    public static let enabled = ProcessInfo.processInfo.environment["APP_SNAPSHOT"] != nil || GridOverlay.enabled

    public enum Kind: String, Codable, Sendable { case area, probe }

    public struct Probe: Codable, Sendable, Equatable {
        public var kind: Kind
        public var name: String
        public var area: String
        public var edge: String?
        public var inset: Double
        public var x: Double
        public var y: Double
        public var width: Double
        public var height: Double
    }

    public private(set) var probes: [String: Probe] = [:]
    /// Which view instance owns each key, so a view that leaves after its replacement arrived does not remove the
    /// replacement's frame.
    private var owners: [String: UUID] = [:]

    public init() {}

    /// One entry per kind, area and name: the same probe name in two areas (a "title" in the list and in the
    /// detail) keeps both frames.
    static func key(kind: Kind, name: String, area: String) -> String {
        "\(kind.rawValue):\(area):\(name)"
    }

    func update(_ probe: Probe, owner: UUID) {
        let key = Self.key(kind: probe.kind, name: probe.name, area: probe.area)
        probes[key] = probe
        owners[key] = owner
    }

    func remove(kind: Kind, name: String, area: String, owner: UUID) {
        let key = Self.key(kind: kind, name: name, area: area)
        guard owners[key] == owner else { return }
        probes[key] = nil
        owners[key] = nil
    }

    /// The probes as tools/check-layout.swift reads them.
    public func layoutData(window: CGSize) -> Data? {
        struct File: Codable { var window: [String: Double]; var probes: [Probe] }
        let file = File(window: ["width": window.width, "height": window.height],
                        probes: probes.values.sorted { ($0.area, $0.y, $0.x) < ($1.area, $1.y, $1.x) })
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try? encoder.encode(file)
    }

    /// Writes the probes next to a snapshot, for tools/check-layout.swift.
    public func write(to path: String, window: CGSize) {
        try? layoutData(window: window)?.write(to: URL(fileURLWithPath: path))
    }
}

struct GridProbeModifier: ViewModifier {
    let kind: GridProbes.Kind
    let name: String
    let area: String
    let edge: String?
    let inset: CGFloat
    @State private var owner = UUID()

    func body(content: Content) -> some View {
        if GridProbes.enabled {
            content
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
                    GridProbes.shared.update(.init(kind: kind, name: name, area: area, edge: edge, inset: inset,
                                                   x: frame.minX, y: frame.minY,
                                                   width: frame.width, height: frame.height), owner: owner)
                }
                .onDisappear { GridProbes.shared.remove(kind: kind, name: name, area: area, owner: owner) }
        } else {
            content
        }
    }
}

/// Draws the grid, each area's inset, and each probe over the window, with APP_GRID=1:
///     .overlay { if GridOverlay.enabled { GridOverlay() } }
public struct GridOverlay: View {
    public static let enabled = ProcessInfo.processInfo.environment["APP_GRID"] == "1"
    /// The grid's step: the app's spacing unit, or a multiple of it.
    let unit: CGFloat

    public init(unit: CGFloat = 8) {
        self.unit = unit
    }

    public var body: some View {
        let probes = Array(GridProbes.shared.probes.values)
        GeometryReader { proxy in
            let origin = proxy.frame(in: .global).origin
            Canvas { context, size in
                var grid = Path()
                for x in stride(from: 0, through: size.width, by: unit) {
                    grid.addRect(CGRect(x: x, y: 0, width: 0.5, height: size.height))
                }
                for y in stride(from: 0, through: size.height, by: unit) {
                    grid.addRect(CGRect(x: 0, y: y, width: size.width, height: 0.5))
                }
                context.fill(grid, with: .color(.cyan.opacity(0.12)))

                for probe in probes {
                    let rect = CGRect(x: probe.x - origin.x, y: probe.y - origin.y, width: probe.width, height: probe.height)
                    if probe.kind == .area {
                        context.stroke(Path(rect), with: .color(.blue.opacity(0.6)), lineWidth: 1)
                        let inner = rect.insetBy(dx: probe.inset, dy: probe.inset)
                        context.stroke(Path(inner), with: .color(.blue.opacity(0.35)), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    } else {
                        context.stroke(Path(rect), with: .color(.pink.opacity(0.8)), lineWidth: 1)
                        context.draw(Text(verbatim: probe.name).font(.system(size: 9, weight: .medium)).foregroundStyle(.pink),
                                     at: CGPoint(x: rect.minX + 2, y: rect.minY - 6), anchor: .leading)
                    }
                }
            }
        }
        .allowsHitTesting(false)
    }
}
