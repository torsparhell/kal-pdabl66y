import XCTest
@testable import Felles

/// «Ring meg» skal ikke vente på et tregt nett (feiljakt 25.12.2026)
@MainActor
final class FristTester: XCTestCase {
    func testTregJobbHolderIkkeIgjen() async {
        var ferdig = false
        let start = Date()
        let iTide = await Frist.vent(sekunder: 0.1) {
            try? await Task.sleep(for: .seconds(1))
            ferdig = true
        }
        XCTAssertFalse(iTide); XCTAssertFalse(ferdig)
        XCTAssertLessThan(Date().timeIntervalSince(start), 0.9)
        try? await Task.sleep(for: .seconds(1.5))
        XCTAssertTrue(ferdig, "jobben går videre i bakgrunnen")
    }
    func testRaskJobbSvarerMedEnGang() async {
        let start = Date()
        let iTide = await Frist.vent(sekunder: 5) {}
        XCTAssertTrue(iTide)
        XCTAssertLessThan(Date().timeIntervalSince(start), 2)
    }
}
