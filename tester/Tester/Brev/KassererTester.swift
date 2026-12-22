import XCTest
@testable import BrevKjerne

/// Bare kasserer-kontoen leses for fakturaer (Tor 22.12.2026)
final class KassererTester: XCTestCase {
    func testBareKassererkontoen() {
        XCTAssertTrue(Fiken.erKassererkonto("Kasserer@oslo.lokmann.no"))
        for annen in ["navn@example.com", "leder@oslo.lokmann.no", "kasserer@example.com", "", nil] {
            XCTAssertFalse(Fiken.erKassererkonto(annen), annen ?? "ingen konto")
        }
    }
}
