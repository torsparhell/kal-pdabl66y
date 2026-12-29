import XCTest
@testable import HjemKjerne

// Regnereglene på veggen (Tor 28.12.2026): utsnittet av bilder, når bildet byttes, og hvor lenge fingeren holder åpent.
final class BildeutsnittTester: XCTestCase {
    /// Den synlige delen av bildet, som andeler
    private func synlig(_ bilde: CGSize, _ flis: CGSize, _ m: Bildemotiv = .ingen) -> CGRect {
        let r = Bildeutsnitt.ramme(bilde: bilde, flis: flis, motiv: m)
        XCTAssertGreaterThanOrEqual(r.width, flis.width - 0.01); XCTAssertGreaterThanOrEqual(r.height, flis.height - 0.01)
        XCTAssertLessThanOrEqual(r.minX, 0.01); XCTAssertLessThanOrEqual(r.minY, 0.01)
        XCTAssertGreaterThanOrEqual(r.maxX, flis.width - 0.01, "aldri en tom stripe"); XCTAssertGreaterThanOrEqual(r.maxY, flis.height - 0.01)
        XCTAssertEqual(r.width / r.height, bilde.width / bilde.height, accuracy: 0.001, "bildet strekkes ikke")
        return CGRect(x: -r.minX / r.width, y: -r.minY / r.height, width: flis.width / r.width, height: flis.height / r.height)
    }
    private let stående = CGSize(width: 3024, height: 4032), liggende = CGSize(width: 4032, height: 3024)
    private let former = [CGSize(width: 350, height: 350), CGSize(width: 350, height: 170), CGSize(width: 350, height: 540), CGSize(width: 710, height: 350), CGSize(width: 710, height: 720), CGSize(width: 1060, height: 720)]

    func testUtenMotivMidtstillesSomFor() {
        let s = synlig(stående, CGSize(width: 300, height: 300))
        XCTAssertEqual(s.midY, 0.5, accuracy: 0.001); XCTAssertEqual(s.height, 0.75, accuracy: 0.001)
    }
    func testHodetErMedIAlleFormer() {
        for hode in [CGRect(x: 0.4, y: 0.02, width: 0.2, height: 0.18), CGRect(x: 0.05, y: 0.75, width: 0.15, height: 0.15), CGRect(x: 0.8, y: 0.3, width: 0.18, height: 0.2)] {
            for bilde in [stående, liggende] {
                for f in former {
                    let s = synlig(bilde, f, Bildemotiv(ruter: [hode], ansikter: true))
                    guard s.height >= hode.height, s.width >= hode.width else { continue }
                    XCTAssertTrue(s.insetBy(dx: -0.001, dy: -0.001).contains(hode), "\(hode) i \(f) av \(bilde): \(s)")
                }
            }
        }
    }
    func testForStortAnsiktBeholderToppen() {
        let s = synlig(stående, CGSize(width: 350, height: 170), Bildemotiv(ruter: [CGRect(x: 0.1, y: 0.2, width: 0.8, height: 0.7)], ansikter: true))
        XCTAssertEqual(s.minY, 0.2, accuracy: 0.001)
    }
    func testFlereHoderFårFlestMed() {
        // To til venstre og ett helt til høyre: flisa rekker bare over de to
        let to = [CGRect(x: 0.05, y: 0.3, width: 0.15, height: 0.2), CGRect(x: 0.3, y: 0.3, width: 0.15, height: 0.2)]
        let s = synlig(liggende, CGSize(width: 350, height: 540), Bildemotiv(ruter: to + [CGRect(x: 0.84, y: 0.3, width: 0.15, height: 0.2)], ansikter: true))
        for r in to { XCTAssertTrue(s.insetBy(dx: -0.001, dy: -0.001).contains(r)) }
    }
    func testHårTasMedMenIkkeUtenforBildet() {
        let r = Bildeutsnitt.medHår(CGRect(x: 0.4, y: 0.05, width: 0.2, height: 0.2))
        XCTAssertEqual(r.minY, 0, accuracy: 0.0001); XCTAssertGreaterThan(r.maxY, 0.25); XCTAssertLessThan(r.minX, 0.4)
    }
    func testDenSomErSnuddBortTellesOgSmåHoderLangtBakGjørIkke() {
        let ansikt = CGRect(x: 0.2, y: 0.2, width: 0.1, height: 0.1), sammeKropp = CGRect(x: 0.12, y: 0.15, width: 0.26, height: 0.4)
        let snudd = CGRect(x: 0.6, y: 0.3, width: 0.26, height: 0.4), langtBak = CGRect(x: 0.9, y: 0.4, width: 0.02, height: 0.02)
        let h = Bildeutsnitt.hoder(ansikter: [ansikt, langtBak], overkropper: [sammeKropp, snudd])
        XCTAssertEqual(h.count, 2)
        XCTAssertEqual(h.last?.minY ?? 0, 0.3, accuracy: 0.001); XCTAssertLessThan(h.last?.height ?? 1, 0.2)
        XCTAssertTrue(Bildeutsnitt.hoder(ansikter: [], overkropper: []).isEmpty)
    }
    func testTommeMålKrasjerIkke() {
        XCTAssertEqual(Bildeutsnitt.ramme(bilde: .zero, flis: CGSize(width: 10, height: 10)).width, 10)
        XCTAssertEqual(Bildeutsnitt.ramme(bilde: stående, flis: .zero).width, 0)
    }
}

final class BildeVistTester: XCTestCase {
    private let nå = Date(timeIntervalSince1970: 1_800_000_000)

    func testBildetStårHeleTimenOgsåEtterOmstart() throws {
        let lagret = try JSONEncoder().encode(BildeVist(id: "a", byttet: nå))
        let lest = try JSONDecoder().decode(BildeVist.self, from: lagret)
        XCTAssertEqual(lest.igjen(sekunder: 3600, nå: nå.addingTimeInterval(1200)), 2400, accuracy: 0.01)
        XCTAssertEqual(lest.igjen(sekunder: 3600, nå: nå.addingTimeInterval(3600)), 0)
        XCTAssertEqual(lest.igjen(sekunder: 3600, nå: nå.addingTimeInterval(90_000)), 0, "borte i et døgn: ett bytte, ikke tjuefem")
    }
    func testKortereTidGjelderMedEnGang() {
        XCTAssertEqual(BildeVist(id: "a", byttet: nå).igjen(sekunder: 20, nå: nå.addingTimeInterval(60)), 0)
    }
    func testKlokkaStiltTilbake() {
        XCTAssertEqual(BildeVist(id: "a", byttet: nå).igjen(sekunder: 3600, nå: nå.addingTimeInterval(-7200)), 0)
    }
    func testNesteErAldriDetSomStår() {
        XCTAssertEqual(BildeVist.neste(["a", "b", "c"], etter: "b", tilfeldig: false), ["c", "a", "b"])
        XCTAssertEqual(BildeVist.neste(["a", "b"], etter: "borte", tilfeldig: false), ["a", "b"])
        XCTAssertEqual(BildeVist.neste(["a"], etter: "a", tilfeldig: true), ["a"])
        for _ in 0..<20 { XCTAssertNotEqual(BildeVist.neste(["a", "b", "c"], etter: "a", tilfeldig: true).first, "a") }
    }
}

final class FingerTidTester: XCTestCase {
    /// Tor 28.12.2026: på iPhone er låsen en bryter som står til han velger noe annet. iPaden på veggen er som før.
    func testLåsen() {
        XCTAssertEqual(LåsRegel.les(nil, telefon: true), LåsRegel(finger: false, husk: true))
        XCTAssertEqual(LåsRegel.les(nil, telefon: false), LåsRegel(finger: true, husk: false))
        XCTAssertEqual(LåsRegel.les(LåsRegel.Rad(finger: true, husk: nil), telefon: true), LåsRegel(finger: true, husk: true), "bare det som står i raden, endres")
    }

    func testReglerFraServeren() {
        XCTAssertEqual(HjemRegel.tall(nil, 12, 3...300), 12)
        XCTAssertEqual(HjemRegel.tall(1000.0, 12, 3...300), 300, "holdes innenfor grensene")
        XCTAssertEqual(HjemRegel.tall("tull", 12, 3...300), 12)
    }

    private let nå = Date(timeIntervalSince1970: 1_800_000_000)
    func testStandard() {
        XCTAssertEqual(FingerTid.til(minutter: FingerTid.standard(telefon: true), standard: 15, fra: nå), nå.addingTimeInterval(900))
        XCTAssertEqual(FingerTid.til(minutter: FingerTid.standard(telefon: false), standard: 2, fra: nå), nå.addingTimeInterval(120))
        XCTAssertEqual(FingerTid.til(minutter: -5, standard: 2, fra: nå), nå.addingTimeInterval(120), "ugyldig tall gir standarden")
    }
    func testTilJegLåserSelv() {
        XCTAssertEqual(FingerTid.til(minutter: FingerTid.tilJegLåser, standard: 2, fra: nå), .distantFuture)
    }
}

final class SmartReglerTester: XCTestCase {
    private let kal: Calendar = { var k = Calendar(identifier: .gregorian); k.timeZone = TimeZone(identifier: "Europe/Oslo")!; return k }()
    private func tid(_ dag: Int, _ t: Int, _ m: Int = 0) -> Date { kal.date(from: DateComponents(year: 2027, month: 3, day: dag, hour: t, minute: m))! }
    private func velg(_ nå: Date, vakter: [(Date, Date)] = [], spiller: Bool = false, antall: [String: Int] = [:], _ o: SmartOppsett = .standard, lov: (String) -> Bool = { _ in true }) -> String? {
        o.velg(SmartTilstand(nå: nå, vakter: vakter.map { ($0.0, $0.1) }, spiller: spiller, antall: antall, kalender: kal), lov: lov)
    }

    func testJobbFra48TimerFørTilVaktaStarter() {
        let v = [(tid(10, 4, 10), tid(10, 11, 9))]
        XCTAssertEqual(velg(tid(8, 4, 9), vakter: v), "bilder", "ett minutt for tidlig")
        XCTAssertEqual(velg(tid(8, 4, 10), vakter: v), "jobb")
        XCTAssertEqual(velg(tid(10, 4, 9), vakter: v), "jobb")
        XCTAssertEqual(velg(tid(10, 4, 10), vakter: v), "bilder", "vakta har startet")
        XCTAssertEqual(velg(tid(10, 4, 10), vakter: v, spiller: true), "spotify")
    }
    func testNesteVaktVisesFørstNårDenneErFerdig() {
        let v = [(tid(10, 4), tid(10, 11)), (tid(11, 14), tid(11, 22))]
        XCTAssertEqual(velg(tid(10, 8), vakter: v, antall: ["handle": 2]), "handle")
        XCTAssertEqual(velg(tid(10, 11), vakter: v), "jobb")
    }
    func testØversteSomPasserVinner() {
        XCTAssertEqual(velg(tid(1, 12), spiller: true, antall: ["handle": 1]), "spotify")
        var o = SmartOppsett.standard; o.regler.swapAt(1, 2)
        XCTAssertEqual(velg(tid(1, 12), spiller: true, antall: ["handle": 1], o), "handle")
    }
    func testKlokkeslettOverMidnatt() {
        let o = SmartOppsett(regler: [SmartRegel(id: "a", flis: "klokke", naar: .tid, fra: "22:00", til: "06:00")], ellers: "vaer")
        XCTAssertEqual(velg(tid(1, 23), o), "klokke"); XCTAssertEqual(velg(tid(1, 5, 59), o), "klokke")
        XCTAssertEqual(velg(tid(1, 6), o), "vaer"); XCTAssertEqual(velg(tid(1, 21, 59), o), "vaer")
    }
    func testDetProfilenIkkeHarHoppesOver() {
        XCTAssertEqual(velg(tid(9, 12), vakter: [(tid(10, 4), tid(10, 11))], lov: { $0 != "jobb" }), "bilder")
        XCTAssertNil(velg(tid(9, 12), lov: { _ in false }))
    }
    func testUgyldigTidPasserAldri() {
        let o = SmartOppsett(regler: [SmartRegel(id: "a", flis: "klokke", naar: .tid, fra: "25:00", til: "06:00")], ellers: "vaer")
        XCTAssertEqual(velg(tid(1, 3), o), "vaer")
    }
    func testReglerForFlisene() {
        XCTAssertEqual(SmartRegel.ny("jobb").timer, 48); XCTAssertEqual(SmartRegel.ny("klokke").naar, .tid)
        XCTAssertNotNil(SmartRegel.ny("klokke").fra)
    }
}

final class FlettingTester: XCTestCase {
    private func lik(_ a: [String: Any], _ b: [String: Any], _ t: String = "", file: StaticString = #filePath, line: UInt = #line) { XCTAssertEqual(a as NSDictionary, b as NSDictionary, t, file: file, line: line) }

    func testTrykkFraToSkjermerBeholdes() {
        let g: [String: Any] = ["logg": [["id": "a", "n": 1]]]
        let her: [String: Any] = ["logg": [["id": "a", "n": 1], ["id": "b", "n": 1]]], der: [String: Any] = ["logg": [["id": "a", "n": 1], ["id": "c", "n": 1]]]
        XCTAssertEqual(Set((Fletting.flett(g, her, der)["logg"] as? [[String: Any]] ?? []).compactMap { $0["id"] as? String }), ["a", "b", "c"])
    }
    private func flis(_ id: String, _ x: Int, _ y: Int, _ b: Int = 1, _ h: Int = 1) -> [String: Any] { ["id": id, "type": id, "x": x, "y": y, "b": b, "h": h] }
    private func plass(_ l: [[String: Any]], _ id: String) -> [Int]? { l.first { $0["id"] as? String == id }.map { f in ["x", "y", "b", "h"].map { (f[$0] as? NSNumber)?.intValue ?? -1 } } }

    func testToNyeFliserSamtidigBeholdesOgLiggerIkkeOppaaHverandre() {
        let g = [flis("a", 0, 0)], ut = Fletting.flettVegg(g, g + [flis("b", 1, 0)], g + [flis("c", 1, 0, 2, 2)])
        XCTAssertEqual(Set(ut.compactMap { $0["id"] as? String }), ["a", "b", "c"])
        XCTAssertEqual(plass(ut, "b"), [1, 0, 1, 1])
        XCTAssertEqual(plass(ut, "c"), [0, 1, 2, 2])
    }
    func testPlassenFolgerFlisaSomEtt() {
        let ut = Fletting.flettVegg([flis("a", 0, 0)], [flis("a", 2, 0)], [flis("a", 0, 3)])
        XCTAssertEqual(plass(ut, "a"), [2, 0, 1, 1])
    }
    func testTattBortHerOgFlyttetEnAnnenDer() {
        let ut = Fletting.flettVegg([flis("a", 0, 0), flis("b", 1, 0)], [flis("b", 1, 0)], [flis("a", 0, 0), flis("b", 2, 2)])
        XCTAssertEqual(ut.compactMap { $0["id"] as? String }, ["b"])
        XCTAssertEqual(plass(ut, "b"), [2, 2, 1, 1])
    }

    func testAvkryssingerSlåsSammenFeltForFelt() {
        lik(Fletting.flett(["kryss": ["x": 1]], ["kryss": ["x": 1, "y": 2]], ["kryss": ["x": 1, "z": 3]]), ["kryss": ["x": 1, "y": 2, "z": 3]])
    }
    func testSlettetHerBlirBorte() {
        lik(Fletting.flett(["a": 1, "b": 2], ["a": 1], ["a": 1, "b": 2]), ["a": 1])
        lik(Fletting.flett(["rader": [["id": "1", "t": "x"]]], ["rader": [[String: Any]]()], ["rader": [["id": "1", "t": "x"]]]), ["rader": [[String: Any]]()])
    }
    func testDetSomErEndretHerVinnerIDetSammeFeltet() {
        lik(Fletting.flett(["navn": "a", "farge": "r"], ["navn": "b", "farge": "r"], ["navn": "c", "farge": "g"]), ["navn": "b", "farge": "g"])
    }
    func testLageretDypt() {
        let g: [String: Any] = ["dager": ["1": ["rett": "a"]]], h: [String: Any] = ["dager": ["1": ["rett": "a"], "2": ["rett": "b"]]], t: [String: Any] = ["dager": ["1": ["rett": "c"]]]
        lik(Fletting.flett(g, h, t), ["dager": ["1": ["rett": "c"], "2": ["rett": "b"]]])
    }
    func testVanligeListerErstattes() { lik(Fletting.flett(["v": [1, 2]], ["v": [1, 2, 3]], ["v": [1, 2]]), ["v": [1, 2, 3]]) }
}

/// De samme eksemplene som prøver React Native-utgaven (hjem-rn/egne/prove), så widgeten og veggen alltid sier det samme
final class EgenFlisTester: XCTestCase {
    func testLikVeggen() throws {
        let fil = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appending(path: "../../../hjem-rn/egne/prove/eksempler.json").standardized
        let o = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: fil)) as? JSONRad)
        var kal = Calendar(identifier: .gregorian); kal.timeZone = try XCTUnwrap(TimeZone(identifier: o["tidssone"] as? String ?? ""))
        let nå = Date(timeIntervalSince1970: (try XCTUnwrap(EgenFlis.tall(o["naa"]))) / 1000), data = o["data"] as? [String: JSONRad] ?? [:]
        let eks = o["eksempler"] as? [JSONRad] ?? []
        XCTAssertGreaterThan(eks.count, 5)
        for e in eks {
            let b = try XCTUnwrap(e["beskrivelse"] as? JSONRad), navn = b["navn"] as? String ?? ""
            let teller = (b["tellere"] as? [JSONRad])?.first?["id"] as? String
            let logg = (o["logg"] as? [JSONRad] ?? []).map { g in var x = g; x["t"] = teller ?? "vask"; return x }
            let f = try XCTUnwrap(EgenFlis(beskrivelse: b, valg: ["logg": logg], data: data, nå: nå, kal: kal), navn)
            let u = e["utseende"] as? JSONRad ?? [:]
            XCTAssertEqual(f.utseende.farge, u["farge"] as? String, navn); XCTAssertEqual(f.utseende.symbol, u["symbol"] as? String, navn); XCTAssertEqual(f.utseende.tekst, u["tekst"] as? String, navn)
            for v in e["verdier"] as? [JSONRad] ?? [] {
                let s = f.regn(try XCTUnwrap(v["verdi"] as? JSONRad)), fasit = try XCTUnwrap(v["svar"] as? JSONRad)
                XCTAssertEqual(s.tilstand.rawValue, fasit["tilstand"] as? String, navn)
                XCTAssertEqual(s.tall, EgenFlis.tall(fasit["v"]), "\(navn): \(v)")
                XCTAssertEqual(s.tekst, fasit["v"] as? String, navn)
                if s.tilstand == .klar { XCTAssertEqual(s.slag.rawValue, fasit["slag"] as? String, navn) }
            }
            // Alle klossene lar seg tegne i alle størrelsene, og høyst det som får plass
            for st in [EgenFlis.Størrelse.liten, .middels, .stor] { let d = f.deler(st); XCTAssertLessThanOrEqual(d.vis.count, 7); XCTAssertLessThanOrEqual(d.knapper.count, 2) }
        }
    }
    func testUkjentUtgaveAvvises() { XCTAssertNil(EgenFlis(beskrivelse: ["v": 2, "navn": "x", "liten": [["kloss": "symbol", "symbol": "sol"]]])); XCTAssertNil(EgenFlis(beskrivelse: ["v": 1, "navn": "x"])) }
    func testTallMedNorskSkrivemåte() { XCTAssertEqual(EgenFlis.tallTekst(1234567), "1\u{00A0}234\u{00A0}567"); XCTAssertEqual(EgenFlis.tallTekst(-2.25), "−2,2"); XCTAssertEqual(EgenFlis.tallTekst(0), "0") }
}
