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
}
