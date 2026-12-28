import XCTest
@testable import HjemKjerne

// Sletting av flere rader samlet i Hjem (Mac) og Angre som henter alle tilbake der de sto (kontroll 26.12.2026, slett3-2).
// Alle rader er oppdiktede.
private struct Rad: Identifiable, Equatable { var id: String; var tekst: String }
private func rader(_ navn: String...) -> [Rad] { navn.map { Rad(id: $0, tekst: "Rad " + $0) } }

final class AngrefristerTester: XCTestCase {
    func testFjernetAngretOgFjernetIgjenGirNyFrist() {
        var a = Angrefrister<String>()
        let første = a.legg("b", "beskjed")
        XCTAssertEqual(a.angre("b"), "beskjed")
        let andre = a.legg("b", "beskjed")
        XCTAssertNil(a.utløp(første), "den gamle klokka skal ikke fullføre den nye fjerningen")
        XCTAssertTrue(a.finnes("b"), "den kan fortsatt angres")
        XCTAssertEqual(a.utløp(andre), "beskjed")
        XCTAssertNil(a.angre("b"), "nå er det for sent")
    }
    func testTreTrykkPaaSammeStegAngresHverForSeg() {
        var a = Angrefrister<Int>()
        let nr = (1...3).map { a.legg("steg", $0) }
        XCTAssertEqual(a.angre("steg"), 3, "det siste først")
        XCTAssertEqual(a.utløp(nr[0]), 1)
        XCTAssertEqual(a.angre("steg"), 2, "det i midten står igjen")
        XCTAssertNil(a.angre("steg"))
    }
    func testAngreTarBareSinEgenId() {
        var a = Angrefrister<String>()
        _ = a.legg("a", "A"); _ = a.legg("b", "B")
        XCTAssertEqual(a.angre("a"), "A")
        XCTAssertEqual(a.alle, ["B"])
    }
    func testTømtVedUtloggingKommerIkkeIgjen() {
        var a = Angrefrister<String>()
        let nr = a.legg("a", "A")
        XCTAssertEqual(a.tøm(), ["A"])
        XCTAssertNil(a.utløp(nr)); XCTAssertFalse(a.finnes("a"))
    }
}

final class AngrebunkeTester: XCTestCase {
    func testAngreHenterAlleTilbakeISammeRekkefolge() {
        let liste = rader("a", "b", "c", "d", "e")
        let ut = Angrebunke.taUt(["d", "b", "a"], fra: liste)
        XCTAssertEqual(ut.igjen.map(\.id), ["c", "e"], "de valgte er borte, resten står")
        XCTAssertEqual(ut.slettet.map(\.rad.id), ["a", "b", "d"], "alle tre står i angre-vinduet, ikke bare den siste")
        XCTAssertEqual(Angrebunke.settTilbake(ut.slettet, i: ut.igjen), liste, "ett trykk på Angre gir lista som den var")
    }
    func testEnRadKommerTilbakeDerDenSto() {
        let liste = rader("a", "b", "c")
        let ut = Angrebunke.taUt(["b"], fra: liste)
        XCTAssertEqual(Angrebunke.settTilbake(ut.slettet, i: ut.igjen), liste)
    }
    func testNyRadImensFlytterIkkeDeGamle() {
        let ut = Angrebunke.taUt(["a", "c"], fra: rader("a", "b", "c"))
        let imens = ut.igjen + rader("ny")   // lagt til fra en annen enhet mens boblen sto
        let etter = Angrebunke.settTilbake(ut.slettet, i: imens).map(\.id)
        XCTAssertEqual(etter.filter { $0 != "ny" }, ["a", "b", "c"], "de gamle står i samme rekkefølge")
        XCTAssertTrue(etter.contains("ny"), "den nye er ikke borte")
    }
    func testRadSomAltErTilbakeLeggesIkkeInnToGanger() {
        let ut = Angrebunke.taUt(["a", "b"], fra: rader("a", "b", "c"))
        XCTAssertEqual(Angrebunke.settTilbake(ut.slettet, i: rader("a", "c")).map(\.id), ["a", "b", "c"])
    }
    func testUkjentRadSlettesIkke() {
        let ut = Angrebunke.taUt(["finnes-ikke"], fra: rader("a"))
        XCTAssertEqual(ut.igjen.count, 1); XCTAssertTrue(ut.slettet.isEmpty)
    }
    func testBoblenSierAntallet() {
        XCTAssertEqual(Angrebunke.tekst(antall: 3, siste: "Melk"), "3 slettet")
        XCTAssertEqual(Angrebunke.tekst(antall: 1, siste: "Melk"), "«Melk» er slettet", "én rad som før")
    }
}
