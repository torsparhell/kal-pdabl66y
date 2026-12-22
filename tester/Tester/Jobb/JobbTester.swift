import XCTest
@testable import JobbKjerne

// Alle vakter, tognumre og navn er oppdiktede.
private func dv(_ id: String, _ start: String, _ slutt: String, fra: String = "ABC", til: String = "ABC", oppgaver: [String] = []) -> TPODagsverk {
    TPODagsverk(id: id, start: start.replacingOccurrences(of: " ", with: "T") + ":00", slutt: slutt.replacingOccurrences(of: " ", with: "T") + ":00", fra: fra, til: til, varighet: "", oppgaver: oppgaver)
}
private func dag(_ dato: String, _ d: [TPODagsverk] = [], fri: Bool = false, kode: String = "", type: String = "Dag med tjeneste") -> TPODag { TPODag(dato: dato, type: type, kode: kode, fri: fri, dagsverk: d) }
private func snap(_ d: [TPODag], ledige: [TPODagsverk] = []) -> TPOSnapshot { TPOSnapshot(hentet: "", bruker: "", base: "", mine: d, dagsliste: [:], ledige: ledige, varsler: 0) }
private func kal(_ e: (String, String, String)..., kalender: String = "Tor jobbkalender") -> PrivateCalendar {
    PrivateCalendar(updated: Date(), calendars: [.init(key: "j", name: kalender, colorHex: "#000000")], hideBirthdays: false, events: e.enumerated().map { i, x in
        .init(id: "\(i)", calendarKey: "j", title: x.0, start: tid(x.1), end: tid(x.2), allDay: x.1.count == 10, birthday: false) })
}
/// Datoer fram i tid: avvik vises bare fra i dag
private let d1 = "2037-12-31", d2 = "2038-01-01", d3 = "2038-01-02"

final class AvvikTester: XCTestCase {
    /// En hendelse langt fram, så kalenderen «er hentet» for alle dagene
    func avvik(_ s: TPOSnapshot, _ e: (String, String, String)...) -> [String] {
        var k = kal(); k.events = e.flatMap { kal($0).events } + kal(("Slutt", "2038-01-20 10:00", "2038-01-20 11:00")).events
        return TPOAvvik.finn(s, k, medSett: true)
    }
    func testLikeTiderErIkkeAvvik() {
        let s = snap([dag(d1, [dv("1", "2037-12-31 22:00", "2038-01-01 06:00")]), dag(d2)])
        XCTAssertEqual(avvik(s, ("Natt", "2037-12-31 22:15", "2038-01-01 06:20")), [], "under 20 minutter er likt, og 1. januar er fortsettelsen")
        XCTAssertEqual(avvik(s, ("Natt", "2037-12-31 22:30", "2038-01-01 06:00")).count, 1)
        XCTAssertEqual(avvik(s, ("Natt", "2037-12-31 22:00", "2038-01-01 06:30")).count, 1, "også når det bare er slutten som er ulik")
        XCTAssertTrue(avvik(s).first?.contains("ny tjeneste i TPO – dagsverk 1 22:00–06:00") == true)
    }
    func testDeltDagsverkSomEnLangHendelse() {
        XCTAssertEqual(avvik(snap([dag(d1, [dv("1", "2037-12-31 08:00", "2037-12-31 16:00")])]), ("Hotelltur", "2037-12-31 07:00", "2038-01-01 18:00")), [])
    }
    func testFrikjopErGrontNaarKalenderenErTom() {
        let s = snap([dag(d1)]), tom = kal(("Slutt", "2038-01-20 10:00", "2038-01-20 11:00"))
        XCTAssertEqual(TPOAvvik.frikjopOK(s, tom), [d1])
        XCTAssertEqual(avvik(s, ("Tidlig", "2037-12-31 07:00", "2037-12-31 15:00")).count, 1)
        XCTAssertEqual(avvik(snap([dag(d1, fri: true, kode: "T", type: "Fri")]), ("Tidlig", "2037-12-31 07:00", "2037-12-31 15:00")).first?.contains("TPO sier fri (T)"), true)
        XCTAssertEqual(avvik(snap([dag(d1, [dv("1", "2037-12-31 08:00", "2037-12-31 16:00")])]), ("Frikjøpt dag", d1, d2)).count, 2)
    }
    func testForslagGirNyeTiderOgNavn() {
        let s = snap([dag(d1, [dv("1", "2037-12-31 14:00", "2037-12-31 23:00", oppgaver: ["12345", "12345", "Pause"])])])
        var k = kal(("Tidlig", "2037-12-31 07:00", "2037-12-31 15:00")); k.events += kal(("Slutt", "2038-01-20 10:00", "2038-01-20 11:00")).events
        let f = TPOAvvik.forslag(s, k).values.first
        XCTAssertEqual([tekst(f?.nyStart), tekst(f?.nySlutt), f?.navn], ["2037-12-31 14:00", "2037-12-31 23:00", "Kveld"])
        XCTAssertEqual(f?.innhold, ["tog 12345"]); XCTAssertEqual(f?.slett, false)
    }
    func testNokkelenErLikDagenEtter() {
        XCTAssertEqual(TPOAvvik.nokkel(dato: d1, tekst: "I morgen: ny tjeneste"), TPOAvvik.nokkel(dato: d1, tekst: "I dag: ny tjeneste"))
    }
    func testVaktnavn() {
        func navn(_ a: String, _ b: String) -> String { TPOAvvik.vaktnavn(tid(a), tid(b)) }
        XCTAssertEqual([navn("2026-12-22 05:00", "2026-12-22 13:00"), navn("2026-12-22 11:00", "2026-12-22 19:00"), navn("2026-12-22 11:00", "2026-12-22 19:10"),
                        navn("2026-12-22 20:00", "2026-12-23 04:00"), navn("2026-12-22 04:30", "2026-12-22 12:00"), navn("2026-12-22 16:00", "2026-12-23 01:00")],
                       ["Tidlig", "Tidlig", "Kveld", "Natt", "Natt", "Kveld"])
    }
}

final class LedigTester: XCTestCase {
    let s = snap([dag(d1, [dv("1", "2037-12-31 14:00", "2037-12-31 22:00")])])
    func vurder(_ fra: String, _ til: String, _ k: PrivateCalendar? = nil) -> LedigVurdering.Nivaa { LedigeKalender.vurder(dv("x", fra, til), snap: s, privat: k).nivaa }
    func testElleveTimersHvileOverNyttaar() {
        XCTAssertEqual(vurder("2038-01-01 08:59", "2038-01-01 16:00"), .advarsel)
        XCTAssertEqual(vurder("2038-01-01 09:00", "2038-01-01 16:00"), .passer)
        XCTAssertEqual(vurder("2037-12-31 21:00", "2038-01-01 04:00"), .krasj)
        XCTAssertEqual(vurder("2037-12-30 20:00", "2037-12-31 04:00"), .advarsel)
    }
    func testPrivateAvtaler() {
        XCTAssertEqual(vurder("2038-01-02 09:00", "2038-01-02 16:00", kal(("Lege", "2038-01-02 15:00", "2038-01-02 16:00"))), .krasj)
        XCTAssertEqual(vurder("2038-01-02 09:00", "2038-01-02 15:00", kal(("Lege", "2038-01-02 15:00", "2038-01-02 16:00"))), .passer)
        XCTAssertEqual(vurder("2038-01-02 09:00", "2038-01-02 15:00", kal(("Bursdag", "2038-01-02", "2038-01-03"))), .advarsel)
    }
    func testHvilenNaarKlokkaStilles() {
        // 28.3.2038: klokka stilles fram, så 21:00–08:00 er bare ti timer
        let s = snap([dag("2038-03-27", [dv("1", "2038-03-27 13:00", "2038-03-27 21:00")])])
        XCTAssertEqual(LedigeKalender.vurder(dv("x", "2038-03-28 08:00", "2038-03-28 15:00"), snap: s, privat: nil).nivaa, .advarsel)
    }
}

final class JobbdataTester: XCTestCase {
    func testHentingSomFeiletDelvisBeholderDetGamle() throws {
        TPOStore.clear()
        let rad = ##"[{"dv":"1","navn":"N","start":"","slutt":"","oppgaver":"","materiell":""}]"##
        func json(_ ledige: String, _ feilet: String) -> String {
            let liste = ledige == "[]" ? "[]" : rad
            return ##"{"hentet":"","bruker":"","base":"","mine":[],"dagsliste":{"2027-01-01":LISTE},"ledige":LEDIGE,"varsler":0,"feilet":FEILET}"##
                .replacingOccurrences(of: "LISTE", with: liste).replacingOccurrences(of: "LEDIGE", with: ledige).replacingOccurrences(of: "FEILET", with: feilet)
        }
        let en = #"[{"id":"9","start":"2027-01-01T08:00:00","slutt":"2027-01-01T16:00:00","fra":"","til":"","varighet":"","oppgaver":[]}]"#
        _ = try TPOStore.save(json: json(en, "[]"))
        let ny = try TPOStore.save(json: json("[]", #"["ledige","dagsliste:2027-01-01"]"#))
        XCTAssertEqual(ny.ledige.map(\.id), ["9"]); XCTAssertEqual(ny.dagsliste["2027-01-01"]?.count, 1)
        XCTAssertEqual(try TPOStore.save(json: json("[]", "[]")).ledige.count, 0, "tomt og vellykket er tomt")
        XCTAssertThrowsError(try TPOStore.save(json: "tull")); XCTAssertNotNil(TPOStore.load())
    }
    func testOktaPaaKlokka() {
        let a = JobbWidgetOppg(tittel: "A", sub: "", start: tid("2026-12-31 22:00"), slutt: tid("2026-12-31 23:30"), tog: "1"), b = JobbWidgetOppg(tittel: "B", sub: "", start: tid("2027-01-01 00:15"), slutt: tid("2027-01-01 05:00"), tog: "2")
        let o = JobbWidgetOkt(oppmote: tid("2026-12-31 21:30"), slutt: tid("2027-01-01 06:00"), sted: "", dv: "", oppg: [a, b])
        let n = o.naa(tid("2027-01-01 00:00")); XCTAssertNil(n.pagar); XCTAssertEqual(n.neste?.tittel, "B")
        XCTAssertEqual(o.naa(tid("2026-12-31 23:00")).pagar?.tittel, "A"); XCTAssertEqual(o.ferdige(tid("2027-01-01 00:00")), 1)
        XCTAssertNil(JobbWidgetData(okt: o).gjeldende(tid("2027-01-01 06:00")))
        XCTAssertEqual(JobbTekst.dag(tid("2027-01-01 05:00"), fra: tid("2026-12-31 22:00")), "i morgen")
    }
    func testDatotekster() {
        XCTAssertEqual(TPOFormat.korteDatoer([d2, d1, d3]), "31. des. og 1., 2. jan.")
        XCTAssertEqual(TPOTime.ymd(tid("2027-01-01 00:00")), "2027-01-01")
        XCTAssertEqual(TPODagDetalj.varighet("PT8H56M"), "8 t 56 min")
        XCTAssertEqual(tekst(JK.monday(tid("2027-01-03"))), "2026-12-28 00:00")
        XCTAssertEqual(Phonebook.parse("Test;Ola;12345678;Oslo\n;x;1\nBare tekst\nTest;Kari;ukjent"), ["Test;Ola;12345678;Oslo"])
    }
    func testAvvistSvarHusker() {
        JobbSvar.legg(.init(nokkel: "a", handling: "avvist", tid: Date())); JobbSvar.legg(.init(nokkel: "a", handling: "godtatt", tid: Date()))
        JobbSvar.legg(.init(nokkel: "gammel", handling: "avvist", tid: Date().addingTimeInterval(-15 * 86400)))
        XCTAssertEqual(JobbSvar.les().map(\.handling), ["godtatt"])
    }
}

/// Stengte faner lastes én gang: når noe trenger dem, eller når det blir deres tur
@MainActor
final class NettvinduerTester: XCTestCase {
    final class Vindu { var lastet = 0 }
    func testStengtFaneLastesNaarDenTrengs() {
        let n = Nettvinduer<String, Vindu> { $0.lastet += 1 }, a = Vindu(), b = Vindu()
        n["a"] = a; n["b"] = b
        n.erStengt("a"); n.erStengt("a"); n.erStengt("b"); n.erStengt("ukjent")
        XCTAssertTrue(n.alle["a"] === a)
        XCTAssertEqual([a.lastet, b.lastet], [0, 0], "å se på den vekker den ikke")
        XCTAssertTrue(n["b"] === b); _ = n["b"]
        XCTAssertEqual([a.lastet, b.lastet], [0, 1], "et oppslag laster den én gang")
        XCTAssertEqual(n.neste, "a")
        n.lastes("a"); n.vekk("a")
        XCTAssertEqual([a.lastet, n.neste == nil ? 1 : 0], [0, 1], "laster alt en side: ikke en gang til")
        XCTAssertNil(n["ukjent"])
    }
}
