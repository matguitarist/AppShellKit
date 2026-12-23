import AppKit
import Foundation
import Testing
@testable import AppShellKit

@MainActor
@Suite struct GridProbesTests {
    @Test func aLeavingViewKeepsItsReplacementsFrame() {
        let probes = GridProbes()
        let old = UUID(), new = UUID()
        let probe = GridProbes.Probe(kind: .probe, name: "title", area: "page", edge: "lead", inset: 0, x: 20, y: 40, width: 100, height: 20)
        probes.update(probe, owner: old)
        probes.update(probe, owner: new)
        probes.remove(kind: .probe, name: "title", area: "page", owner: old)
        #expect(probes.probes.count == 1)
        probes.remove(kind: .probe, name: "title", area: "page", owner: new)
        #expect(probes.probes.isEmpty)
    }

    @Test func sameNameInTwoAreasKeepsBothFrames() {
        let probes = GridProbes()
        let list = UUID(), detail = UUID()
        probes.update(.init(kind: .probe, name: "title", area: "list", edge: "lead", inset: 0, x: 20, y: 40, width: 100, height: 20), owner: list)
        probes.update(.init(kind: .probe, name: "title", area: "detail", edge: "lead", inset: 0, x: 320, y: 40, width: 100, height: 20), owner: detail)
        #expect(probes.probes.count == 2)
        probes.remove(kind: .probe, name: "title", area: "list", owner: list)
        #expect(probes.probes.values.map(\.area) == ["detail"])
    }

    @Test func layoutFileListsTheWindowAndEveryProbe() throws {
        let probes = GridProbes()
        probes.update(.init(kind: .area, name: "page", area: "page", edge: nil, inset: 20, x: 0, y: 0, width: 800, height: 600), owner: UUID())
        probes.update(.init(kind: .probe, name: "title", area: "page", edge: "lead", inset: 0, x: 20, y: 40, width: 100, height: 20), owner: UUID())
        let data = try #require(probes.layoutData(window: CGSize(width: 800, height: 600)))
        let json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect((json["window"] as? [String: Double])?["width"] == 800)
        #expect((json["probes"] as? [[String: Any]])?.count == 2)
    }

    @Test func probesAreScopedByWindowNumber() throws {
        let probes = GridProbes()
        let mainOwner = UUID(), settingsOwner = UUID()
        probes.update(.init(kind: .area, name: "main", area: "main", edge: nil, inset: 20, x: 0, y: 0, width: 900, height: 640),
                      owner: mainOwner, windowNumber: 101)
        probes.update(.init(kind: .area, name: "settings", area: "settings", edge: nil, inset: 20, x: 0, y: 0, width: 520, height: 400),
                      owner: settingsOwner, windowNumber: 202)

        #expect(probes.probes(inWindow: 101).values.map(\.name) == ["main"])
        #expect(probes.probes(inWindow: 202).values.map(\.name) == ["settings"])

        let settingsData = try #require(probes.layoutData(window: CGSize(width: 520, height: 400), windowNumber: 202))
        let json = try #require(JSONSerialization.jsonObject(with: settingsData) as? [String: Any])
        let listed = try #require(json["probes"] as? [[String: Any]])
        #expect(listed.count == 1)
        #expect(listed.first?["name"] as? String == "settings")

        probes.clear(windowNumber: 202)
        #expect(probes.probes(inWindow: 202).isEmpty)
        #expect(probes.probes(inWindow: 101).count == 1)
    }

    @Test func movingOwnerToNewWindowRemovesOldWindowEntry() {
        let probes = GridProbes()
        let owner = UUID()
        let probe = GridProbes.Probe(kind: .probe, name: "title", area: "page", edge: "lead", inset: 0, x: 20, y: 40, width: 100, height: 20)
        probes.update(probe, owner: owner, windowNumber: 0)
        #expect(probes.probes(inWindow: 0).count == 1)
        probes.update(probe, owner: owner, windowNumber: 42)
        #expect(probes.probes(inWindow: 0).isEmpty)
        #expect(probes.probes(inWindow: 42).count == 1)
        probes.remove(kind: .probe, name: "title", area: "page", owner: owner)
        #expect(probes.probes(inWindow: 42).isEmpty)
    }

    @Test func gridOverlayGuardsInvalidUnitAndCollapsedInsets() {
        let size = CGSize(width: 100, height: 100)
        #expect(GridOverlay.gridPath(in: size, unit: 0).isEmpty)
        #expect(GridOverlay.gridPath(in: size, unit: -8).isEmpty)
        #expect(GridOverlay.gridPath(in: size, unit: .nan).isEmpty)
        #expect(GridOverlay.gridPath(in: size, unit: .infinity).isEmpty)
        #expect(GridOverlay.gridPath(in: .zero, unit: 8).isEmpty)
        #expect(!GridOverlay.gridPath(in: size, unit: 8).isEmpty)

        let small = CGRect(x: 0, y: 0, width: 20, height: 20)
        #expect(GridOverlay.insetRect(for: small, inset: 10) == nil)
        #expect(GridOverlay.insetRect(for: small, inset: 20) == nil)
        #expect(GridOverlay.insetRect(for: .null, inset: 4) == nil)
        #expect(GridOverlay.insetRect(for: small, inset: 4) == CGRect(x: 4, y: 4, width: 12, height: 12))
    }
}
