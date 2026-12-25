import XCTest
@testable import GjorelisteKjerne

/// Feil fra skjermbilderunden 25.12.2026 i spillene (felles/Pausespill).
final class PausespillTester: XCTestCase {
    /// Dagens ord kom igjen etter få dager (PEKER både 29.12 og 6.1)
    @MainActor func testDagensOrdGjentasIkke() {
        let n = Ordlister.svar.count
        let ord = (0..<n).map { OrdetView.dagensOrd($0) }
        XCTAssertEqual(Set(ord).count, n)
        XCTAssertGreaterThan(n, 366)
    }

    /// Navn, engelsk og stygge ord er aldri svaret, men kan gjettes
    func testNavnOgStyggeOrdErIkkeSvar() {
        let svar = Set(Ordlister.svar)
        for ord in ["satan", "happy", "lucas", "linda", "volvo", "eirik", "kevin", "obama", "putin", "costa", "penis", "green", "alice"] {
            XCTAssertFalse(svar.contains(ord), ord)
            XCTAssertTrue(Ordlister.gjett.contains(ord), ord)
        }
    }

    /// Angret du trekket som ga 2048, ble beskjeden stående
    func testAngre2048TarBortBeskjeden() {
        var t = TallTilstand(brikker: [TallBrikke(id: 0, v: 1024, r: 0, k: 0), TallBrikke(id: 1, v: 1024, r: 0, k: 1)], neste: 2)
        XCTAssertTrue(TallRegler.trekk(&t, .venstre))
        XCTAssertTrue(t.naddMaal)
        TallRegler.angre(&t)
        XCTAssertFalse(t.naddMaal)
        XCTAssertEqual(t.brikker.map(\.v), [1024, 1024])
    }

    /// «Ny rekord» sto også når rekorden bare var tangert
    func testTangertRekordErIkkeNyRekord() {
        var t = BrikkeRegler.nytt(beste: 143)
        t.poeng = 143
        XCTAssertFalse(BrikkeRegler.nyRekord(t))
        t.poeng = 144
        XCTAssertTrue(BrikkeRegler.nyRekord(t))
    }
}
