import AppKit
import SwiftUI

// The layout checks every app shares. A view marks itself with gridArea or gridProbe; in a snapshot run
// (APP_SNAPSHOT) or with APP_GRID=1, each one's frame is kept, written next to each snapshot as
// <page>-<mode>-layout.json for tools/check-layout.swift, and drawn over the window by GridOverlay.
// The app keeps its own spacing scale (Space, Radius) in its UI/Grid.swift (or AppShellDesign).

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

/// Frames of every probe on screen, in window points with the origin at the top left, scoped by window number
/// so simultaneously open windows (e.g. main window and Settings) never pollute each other's layout files.
@MainActor
@Observable
public final class GridProbes {
    public static let shared = GridProbes()
    /// On in a snapshot run and with APP_GRID=1; otherwise the modifiers do nothing.
    public static let enabled = AppShell.isSnapshotRun() || GridOverlay.enabled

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

        public init(
            kind: Kind,
            name: String,
            area: String,
            edge: String?,
            inset: Double,
            x: Double,
            y: Double,
            width: Double,
            height: Double
        ) {
            self.kind = kind
            self.name = name
            self.area = area
            self.edge = edge
            self.inset = inset
            self.x = x
            self.y = y
            self.width = width
            self.height = height
        }
    }

    /// Window-scoped probes keyed by `NSWindow.windowNumber` (`0` when unscoped, e.g. unit tests).
    private var scopedProbes: [Int: [String: Probe]] = [:]
    /// Which view instance owns each key per window, so a view that leaves after its replacement arrived does not
    /// remove the replacement's frame.
    private var owners: [Int: [String: UUID]] = [:]
    /// The window each owner last wrote into, so moving across windows or disappearing cleans up cleanly.
    private var ownerWindow: [UUID: Int] = [:]

    /// All currently tracked probes (merged across windows for backward compatibility). When multiple windows are
    /// open simultaneously, prefer `probes(inWindow:)` or `probes(for:)`.
    public var probes: [String: Probe] {
        if scopedProbes.count == 1, let only = scopedProbes.values.first {
            return only
        }
        var merged: [String: Probe] = [:]
        for windowNumber in scopedProbes.keys.sorted() {
            if let bucket = scopedProbes[windowNumber] {
                for (key, value) in bucket {
                    merged[key] = value
                }
            }
        }
        return merged
    }

    /// Probes currently registered in a specific `NSWindow.windowNumber`.
    public func probes(inWindow windowNumber: Int) -> [String: Probe] {
        scopedProbes[windowNumber] ?? [:]
    }

    /// Probes currently registered in `window`.
    public func probes(for window: NSWindow) -> [String: Probe] {
        probes(inWindow: window.windowNumber)
    }

    /// Removes all probes recorded for a window (for example after closing a snapshot window).
    public func clear(windowNumber: Int) {
        if let windowOwners = owners.removeValue(forKey: windowNumber) {
            for owner in windowOwners.values {
                if ownerWindow[owner] == windowNumber {
                    ownerWindow[owner] = nil
                }
            }
        }
        scopedProbes.removeValue(forKey: windowNumber)
    }

    public init() {}

    /// One entry per kind, area and name: the same probe name in two areas (a "title" in the list and in the
    /// detail) keeps both frames.
    static func key(kind: Kind, name: String, area: String) -> String {
        "\(kind.rawValue):\(area):\(name)"
    }

    func update(_ probe: Probe, owner: UUID, windowNumber: Int = 0) {
        let key = Self.key(kind: probe.kind, name: probe.name, area: probe.area)
        if let previousWindow = ownerWindow[owner], previousWindow != windowNumber {
            removeEntry(key: key, owner: owner, windowNumber: previousWindow)
        }
        scopedProbes[windowNumber, default: [:]][key] = probe
        owners[windowNumber, default: [:]][key] = owner
        ownerWindow[owner] = windowNumber
    }

    func remove(kind: Kind, name: String, area: String, owner: UUID, windowNumber: Int? = nil) {
        let key = Self.key(kind: kind, name: name, area: area)
        let targetWindow = windowNumber ?? ownerWindow[owner] ?? 0
        removeEntry(key: key, owner: owner, windowNumber: targetWindow)
        if ownerWindow[owner] == targetWindow {
            ownerWindow[owner] = nil
        }
    }

    private func removeEntry(key: String, owner: UUID, windowNumber: Int) {
        guard owners[windowNumber]?[key] == owner else { return }
        scopedProbes[windowNumber]?[key] = nil
        owners[windowNumber]?[key] = nil
        if scopedProbes[windowNumber]?.isEmpty == true {
            scopedProbes.removeValue(forKey: windowNumber)
            owners.removeValue(forKey: windowNumber)
        }
    }

    /// The probes as `tools/check-layout.swift` reads them. When multiple windows are open, automatically selects
    /// the window matching `window` (preferring `NSApp.keyWindow`) so probes from another window never leak in.
    public func layoutData(window: CGSize) -> Data? {
        let selected: [Probe]
        if scopedProbes.count <= 1 {
            selected = scopedProbes.values.first.map { Array($0.values) } ?? []
        } else if let matched = matchingWindowNumber(for: window) {
            selected = Array((scopedProbes[matched] ?? [:]).values)
        } else {
            selected = Array(probes.values)
        }
        return Self.encodeLayout(window: window, probes: selected)
    }

    /// The probes for a specific `NSWindow.windowNumber`, as `tools/check-layout.swift` reads them.
    public func layoutData(window: CGSize, windowNumber: Int) -> Data? {
        Self.encodeLayout(window: window, probes: Array((scopedProbes[windowNumber] ?? [:]).values))
    }

    /// The probes for `window`, using its content layout size and window number.
    public func layoutData(for window: NSWindow) -> Data? {
        layoutData(window: window.contentLayoutRect.size, windowNumber: window.windowNumber)
    }

    /// Writes the probes next to a snapshot, for `tools/check-layout.swift`.
    public func write(to path: String, window: CGSize) {
        try? layoutData(window: window)?.write(to: URL(fileURLWithPath: path))
    }

    /// Writes the probes for a specific `windowNumber` next to a snapshot.
    public func write(to path: String, window: CGSize, windowNumber: Int) {
        try? layoutData(window: window, windowNumber: windowNumber)?.write(to: URL(fileURLWithPath: path))
    }

    /// Writes the probes for `window` next to a snapshot.
    public func write(to path: String, for window: NSWindow) {
        try? layoutData(for: window)?.write(to: URL(fileURLWithPath: path))
    }

    private func matchingWindowNumber(for size: CGSize) -> Int? {
        guard let app = NSApp else { return nil }
        func matchesSize(_ candidate: NSWindow) -> Bool {
            let contentSize = candidate.contentLayoutRect.size
            if abs(contentSize.width - size.width) <= 2 && abs(contentSize.height - size.height) <= 2 {
                return true
            }
            if let bounds = candidate.contentView?.bounds.size,
               abs(bounds.width - size.width) <= 2 && abs(bounds.height - size.height) <= 2 {
                return true
            }
            return false
        }
        if let key = app.keyWindow, scopedProbes[key.windowNumber] != nil, matchesSize(key) {
            return key.windowNumber
        }
        for candidate in app.windows where candidate.isVisible && scopedProbes[candidate.windowNumber] != nil {
            if matchesSize(candidate) {
                return candidate.windowNumber
            }
        }
        if let key = app.keyWindow, scopedProbes[key.windowNumber] != nil {
            return key.windowNumber
        }
        return nil
    }

    private static func encodeLayout(window: CGSize, probes: [Probe]) -> Data? {
        struct File: Codable { var window: [String: Double]; var probes: [Probe] }
        let file = File(window: ["width": window.width, "height": window.height],
                        probes: probes.sorted { ($0.area, $0.y, $0.x) < ($1.area, $1.y, $1.x) })
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try? encoder.encode(file)
    }
}

struct GridProbeModifier: ViewModifier {
    let kind: GridProbes.Kind
    let name: String
    let area: String
    let edge: String?
    let inset: CGFloat
    @State private var owner = UUID()
    @State private var windowNumber: Int?
    @State private var lastFrame: CGRect?

    func body(content: Content) -> some View {
        if GridProbes.enabled {
            content
                .background(WindowNumberReader { number in
                    if windowNumber != number {
                        windowNumber = number
                        if let frame = lastFrame, let number {
                            record(frame, in: number)
                        }
                    }
                })
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
                    lastFrame = frame
                    record(frame, in: windowNumber ?? 0)
                }
                .onDisappear {
                    GridProbes.shared.remove(kind: kind, name: name, area: area, owner: owner)
                }
        } else {
            content
        }
    }

    private func record(_ frame: CGRect, in windowNumber: Int) {
        GridProbes.shared.update(
            .init(kind: kind, name: name, area: area, edge: edge, inset: inset,
                  x: frame.minX, y: frame.minY,
                  width: frame.width, height: frame.height),
            owner: owner,
            windowNumber: windowNumber
        )
    }
}

/// Reports the hosting `NSWindow.windowNumber` whenever the view attaches to or moves between windows.
private struct WindowNumberReader: NSViewRepresentable {
    let onWindowChange: @MainActor (Int?) -> Void

    func makeNSView(context: Context) -> ProbeView {
        ProbeView(onWindowChange: onWindowChange)
    }

    func updateNSView(_ nsView: ProbeView, context: Context) {
        nsView.onWindowChange = onWindowChange
        nsView.report()
    }

    final class ProbeView: NSView {
        var onWindowChange: @MainActor (Int?) -> Void
        private var lastReported: Int?

        init(onWindowChange: @escaping @MainActor (Int?) -> Void) {
            self.onWindowChange = onWindowChange
            super.init(frame: .zero)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            report()
        }

        func report() {
            let current = window?.windowNumber
            guard current != lastReported else { return }
            lastReported = current
            onWindowChange(current)
        }
    }
}

/// Draws the grid, each area's inset, and each probe over the window, with APP_GRID=1:
///     .overlay { if GridOverlay.enabled { GridOverlay() } }
public struct GridOverlay: View {
    public static let enabled = ProcessInfo.processInfo.environment["APP_GRID"] == "1"
    /// The grid's step: the app's spacing unit, or a multiple of it.
    let unit: CGFloat
    @State private var windowNumber: Int?

    public init(unit: CGFloat = 8) {
        self.unit = unit
    }

    public var body: some View {
        let activeProbes = windowNumber.map { Array(GridProbes.shared.probes(inWindow: $0).values) }
            ?? Array(GridProbes.shared.probes.values)
        GeometryReader { proxy in
            let origin = proxy.frame(in: .global).origin
            Canvas { context, size in
                let grid = Self.gridPath(in: size, unit: unit)
                if !grid.isEmpty {
                    context.fill(grid, with: .color(.cyan.opacity(0.12)))
                }

                for probe in activeProbes {
                    let rect = CGRect(x: probe.x - origin.x, y: probe.y - origin.y, width: probe.width, height: probe.height)
                    guard !rect.isNull, !rect.isEmpty, rect.width > 0, rect.height > 0 else { continue }
                    if probe.kind == .area {
                        context.stroke(Path(rect), with: .color(.blue.opacity(0.6)), lineWidth: 1)
                        if let inner = Self.insetRect(for: rect, inset: probe.inset) {
                            context.stroke(Path(inner), with: .color(.blue.opacity(0.35)), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                        }
                    } else {
                        context.stroke(Path(rect), with: .color(.pink.opacity(0.8)), lineWidth: 1)
                        context.draw(Text(verbatim: probe.name).font(.system(size: 9, weight: .medium)).foregroundStyle(.pink),
                                     at: CGPoint(x: rect.minX + 2, y: rect.minY - 6), anchor: .leading)
                    }
                }
            }
        }
        .background(WindowNumberReader { number in
            if windowNumber != number { windowNumber = number }
        })
        .allowsHitTesting(false)
    }

    /// Builds the grid line path safely, returning an empty path when `unit <= 0` or `size` is invalid.
    nonisolated static func gridPath(in size: CGSize, unit: CGFloat) -> Path {
        guard unit > 0, unit.isFinite, size.width > 0, size.height > 0,
              size.width.isFinite, size.height.isFinite else {
            return Path()
        }
        var grid = Path()
        for x in stride(from: 0, through: size.width, by: unit) {
            grid.addRect(CGRect(x: x, y: 0, width: 0.5, height: size.height))
        }
        for y in stride(from: 0, through: size.height, by: unit) {
            grid.addRect(CGRect(x: 0, y: y, width: size.width, height: 0.5))
        }
        return grid
    }

    /// Computes a valid inset rectangle, returning `nil` if the inset collapses the rect to null or empty.
    nonisolated static func insetRect(for rect: CGRect, inset: CGFloat) -> CGRect? {
        guard !rect.isNull, !rect.isEmpty, inset.isFinite else { return nil }
        let inner = rect.insetBy(dx: inset, dy: inset)
        guard !inner.isNull, !inner.isEmpty, inner.width > 0, inner.height > 0 else { return nil }
        return inner
    }
}
