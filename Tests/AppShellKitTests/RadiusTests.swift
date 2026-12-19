import Testing
@testable import AppShellKit

@Suite struct RadiusTests {
    @Test func theScaleIsTheOneTheAppsUse() {
        #expect(Radius.control == 8)
        #expect(Radius.banner == 12)
        #expect(Radius.card == 16)
    }

    @Test func eachStepIsRounderThanTheOneBelow() {
        #expect(Radius.control < Radius.banner)
        #expect(Radius.banner < Radius.card)
    }

    @Test func everyRadiusSitsOnTheFourPointGrid() {
        for radius in [Radius.control, Radius.banner, Radius.card] {
            #expect(radius.truncatingRemainder(dividingBy: 4) == 0)
        }
    }
}
