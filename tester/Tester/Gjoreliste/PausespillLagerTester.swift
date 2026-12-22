import XCTest
@testable import GjorelisteKjerne

/// Testenes egne innstillinger (Hjelp/Innstillinger.swift), ikke Apples
private typealias Lager = GjorelisteKjerne.UserDefaults

/// Fremgangen i spillene skal aldri gå tapt: verken der den ligger i dag, eller når Spill og Gjøreliste begynner å dele den
/// (`PausespillLager.delt`, ikke slått på 22.12.2026).
final class PausespillLagerTester: XCTestCase {
    private var gammelt: Lager!
    private var delt: Lager!

    override func setUp() {
        gammelt = Lager(suiteName: "pausespill-gammelt")!
        delt = Lager(suiteName: "pausespill-delt")!
        for l in [gammelt!, delt!] { for k in l.dictionaryRepresentation().keys where k.hasPrefix("pausespill.") { l.removeObject(forKey: k) } }
    }

    private func skriv<T: Encodable>(_ navn: String, _ v: T, _ l: Lager) { l.set(try! JSONEncoder().encode(v), forKey: "pausespill." + navn) }
    private func les<T: Decodable>(_ navn: String, _ t: T.Type, _ l: Lager) -> T? { PausespillLager.tolk(l.data(forKey: "pausespill." + navn), t) }
    private func flytt(_ app: String = "no.sparhell.gjoreliste") { PausespillLager.flytt(fra: gammelt, til: delt, app: app) }

    func testGjorelisteLagrerSammeStedSomFor() {
        XCTAssertFalse(PausespillLager.delt)
        XCTAssertTrue(PausespillLager.lager === Lager.standard)
        XCTAssertEqual(PausespillType.allCases.map { PausespillLager.nokkel($0.lagernavn) },
                       ["pausespill.ordet", "pausespill.sudoku", "pausespill.brikker", "pausespill.2048", "pausespill.miner"])
    }

    func testSpillFortrengerIkkeGjorelisteUansettRekkefolge() {
        let iSpill = OrdetTilstand(ord: "stein", gjetninger: ["krone"], dag: "2026-12-22", dagens: true, vunnetPaRad: 9)
        // Gjøreliste har flyttet først
        skriv("ordet", ordet, delt); skriv("ordet", iSpill, gammelt)
        flytt("no.sparhell.spill")
        XCTAssertEqual(les("ordet", OrdetTilstand.self, delt)?.gjetninger, ordet.gjetninger)
        XCTAssertEqual(les("ordet", OrdetTilstand.self, delt)?.vunnetPaRad, 9)
        // Spill har flyttet først
        skriv("ordet", iSpill, delt); skriv("ordet", ordet, gammelt)
        flytt()
        XCTAssertEqual(les("ordet", OrdetTilstand.self, delt)?.gjetninger, ordet.gjetninger)
        XCTAssertEqual(les("ordet", OrdetTilstand.self, delt)?.vunnetPaRad, 9)
    }

    let ordet = OrdetTilstand(ord: "stein", gjetninger: ["krone", "stort"], dag: "2026-12-22", dagens: true, vunnetPaRad: 7, utkast: "ste")
    var sudoku: SudokuTilstand {
        var s = SudokuLager.lag(niva: 1)
        let i = s.start.firstIndex(of: 0)!
        s.tall[i] = s.losning[i]; s.notater[s.start.lastIndex(of: 0)!] = [3, 5]; s.tid = 412
        return s
    }
    var brikker: BrikkeTilstand {
        var b = BrikkeRegler.nytt(beste: 210)
        b.poeng = 64; b.runde = 4; b.lagdeOrd = ["sol", "is"]
        return b
    }
    var tall: TallTilstand {
        var t = TallRegler.nytt(beste: 9000)
        for d in [TallRetning.venstre, .opp, .hoyre, .ned, .venstre, .opp] { _ = TallRegler.trekk(&t, d) }
        return t
    }
    var miner: MineTilstand { var m = MineTilstand(vunnetIRad: 4); m.apne(40); m.flagg = [0]; return m }

    func testAltSomLigger_iGjorelisteFlyttesUendret() {
        let s = sudoku, b = brikker, t = tall, m = miner
        skriv("ordet", ordet, gammelt); skriv("sudoku", s, gammelt); skriv("brikker", b, gammelt); skriv("2048", t, gammelt); skriv("miner", m, gammelt)
        flytt()
        XCTAssertEqual(les("ordet", OrdetTilstand.self, delt), ordet)
        XCTAssertEqual(les("sudoku", SudokuTilstand.self, delt), s)
        XCTAssertEqual(les("brikker", BrikkeTilstand.self, delt), b)
        XCTAssertEqual(les("2048", TallTilstand.self, delt), t)
        XCTAssertEqual(les("miner", MineTilstand.self, delt), m)
        XCTAssertEqual(les("ordet", OrdetTilstand.self, gammelt), ordet, "originalen slettes aldri")
    }

    func testAlleSpilleneErMed() {
        for s in PausespillType.allCases { gammelt.set(Data("[]".utf8), forKey: "pausespill." + s.lagernavn) }
        flytt()
        for s in PausespillType.allCases { XCTAssertNotNil(delt.data(forKey: "pausespill." + s.lagernavn), "\(s.navn) ble ikke flyttet") }
    }

    func testFlyttingenSkjerBareEnGang() {
        skriv("ordet", ordet, gammelt)
        flytt()
        var videre = ordet; videre.gjetninger.append("stein"); videre.utkast = nil; videre.vunnetPaRad = 8
        skriv("ordet", videre, delt)
        flytt()
        XCTAssertEqual(les("ordet", OrdetTilstand.self, delt), videre)
    }

    func testIngentingAaFlytteSetterIkkeMerket() {
        flytt()   // ingenting å flytte ennå
        skriv("ordet", ordet, gammelt)
        flytt()
        XCTAssertEqual(les("ordet", OrdetTilstand.self, delt), ordet)
    }

    func testBeggeHarFremgangDetGamleGaarForanOgRekorderBeholdes() {
        skriv("ordet", ordet, gammelt)
        skriv("ordet", OrdetTilstand(ord: "stein", gjetninger: ["krone"], dag: "2026-12-22", dagens: true, vunnetPaRad: 9), delt)
        skriv("2048", tall, gammelt)
        var ny = TallTilstand(beste: 12000); ny.poeng = 12000
        skriv("2048", ny, delt)
        flytt()
        let o = les("ordet", OrdetTilstand.self, delt)
        XCTAssertEqual(o?.gjetninger, ordet.gjetninger)
        XCTAssertEqual(o?.utkast, "ste")
        XCTAssertEqual(o?.vunnetPaRad, 9)
        XCTAssertEqual(les("2048", TallTilstand.self, delt)?.beste, 12000)
    }

    func testUrortGammeltFortrengerIkkeEtSpillIGang() {
        skriv("miner", MineTilstand(vunnetIRad: 6), gammelt)
        var iGang = MineTilstand(vunnetIRad: 1); iGang.apne(40)
        skriv("miner", iGang, delt)
        flytt()
        let m = les("miner", MineTilstand.self, delt)
        XCTAssertEqual(m?.apnet, iGang.apnet)
        XCTAssertEqual(m?.vunnetIRad, 6)
    }

    func testGammeltLagretSpillUtenUtkastKanLeses() {
        gammelt.set(Data(#"{"ord":"stein","gjetninger":["krone"],"dag":"2026-12-21","dagens":true,"vunnetPaRad":3}"#.utf8), forKey: "pausespill.ordet")
        flytt()
        XCTAssertEqual(les("ordet", OrdetTilstand.self, delt)?.vunnetPaRad, 3)
    }

    // MARK: To apper på samme lager

    func testDenAndreAppensTrekkSkrivesIkkeOver() {
        skriv("ordet", ordet, delt)
        var gjoreliste = PausespillSpor<OrdetTilstand>("ordet", lager: delt), spill = PausespillSpor<OrdetTilstand>("ordet", lager: delt)
        XCTAssertNil(gjoreliste.hent(vist: ordet)); XCTAssertNil(spill.hent(vist: ordet))
        var iSpill = ordet; iSpill.gjetninger.append("skole"); iSpill.utkast = nil
        XCTAssertNil(spill.lagre(iSpill))
        var gammelVisning = ordet; gammelVisning.utkast = "stei"
        XCTAssertEqual(gjoreliste.lagre(gammelVisning), iSpill)
        XCTAssertEqual(les("ordet", OrdetTilstand.self, delt), iSpill)
        var videre = iSpill; videre.utkast = "s"
        XCTAssertNil(gjoreliste.lagre(videre))
        XCTAssertEqual(spill.hent(vist: iSpill), videre)
        XCTAssertNil(spill.hent(vist: videre))
    }

    func testKlokkaISudokuFortrengerIkkeEtTrekk() {
        let s = sudoku
        skriv("sudoku", s, delt)
        var a = PausespillSpor<SudokuTilstand>("sudoku", lager: delt), b = PausespillSpor<SudokuTilstand>("sudoku", lager: delt)
        _ = a.hent(vist: s); _ = b.hent(vist: s)
        var klokke = s; klokke.tid += 15
        XCTAssertNil(a.lagre(klokke))
        var trekk = s; let i = s.tall.firstIndex(of: 0)!; trekk.tall[i] = s.losning[i]
        XCTAssertNil(b.lagre(trekk))
        XCTAssertEqual(les("sudoku", SudokuTilstand.self, delt)?.tall, trekk.tall)
        var klokke2 = klokke; klokke2.tid += 15
        XCTAssertEqual(a.lagre(klokke2)?.tall, trekk.tall, "klokka i den ene appen skrev over trekket i den andre")
    }
}
