import XCTest
import Felles
@testable import MoteKjerne

private func iso(_ s: String) -> String { ISO8601DateFormatter().string(from: tid(s)) }
private func mote(_ start: String, slutt: String? = nil, plan: [(String, String, String?)] = [], heldag: Bool = false, id: String = "m") -> Mote {
    Mote(id: id, tittel: "Test", organ: "Testlaget", start: iso(start), slutt: slutt.map(iso), status: "kommende", mine_notater: "", forberedt: false,
         tidsplan: plan.isEmpty ? nil : plan.map { Programpunkt(tid: iso($0.0), tekst: $0.1, type: $0.2 == "slutt" ? "slutt" : $0.2 == "pause" ? "pause" : nil, saker: $0.2.flatMap { ["slutt", "pause"].contains($0) ? nil : [$0] }) }, heldag: heldag)
}
private func sak(_ id: String, nr: String? = nil, mote: String = "m") -> Sak {
    Sak(id: id, mote_id: mote, nr: nr, rekkefolge: 1, tittel: id, type: "vedtak", tekst_md: "", status: "apen", endringer: [], mine_notater: "", lest: false)
}

final class MotetidTester: XCTestCase {
    func testPagaar() {
        let m = mote("2026-12-31 22:00", slutt: "2027-01-01 01:00")
        XCTAssertEqual(["2026-12-31 21:29", "2026-12-31 21:30", "2027-01-01 01:00", "2027-01-01 01:01"].map { m.pagar(naa: tid($0)) }, [false, true, true, false])
        XCTAssertTrue(mote("2026-12-22 10:00").pagar(naa: tid("2026-12-22 12:59")), "tre timer uten slutt")
        XCTAssertFalse(mote("2026-12-22 10:00").pagar(naa: tid("2026-12-22 13:01")))
        XCTAssertTrue(mote("2026-12-22 12:00", heldag: true).pagar(naa: tid("2026-12-22 22:00")))
    }
    func testToDagersMoteOverNyttaar() {
        let m = mote("2026-12-31 10:00", slutt: "2027-01-01 15:00", plan: [("2026-12-31 10:00", "Åpning", nil), ("2026-12-31 16:00", "Slutt for dagen", "slutt"), ("2027-01-01 09:00", "Budsjett", nil)])
        XCTAssertEqual(m.programDager(naa: tid("2026-12-31 12:00")).map(\.punkter.count), [2, 1])
        XCTAssertEqual(m.naaOgNeste(naa: tid("2026-12-31 12:00")).naa, "Nå: Åpning")
        XCTAssertEqual(m.naaOgNeste(naa: tid("2026-12-31 20:00")).naa, "Ferdig for i dag")
        XCTAssertEqual(m.naaOgNeste(naa: tid("2027-01-01 07:00")).naa, "Pause til neste møtedag")
        XCTAssertTrue(m.naaOgNeste(naa: tid("2027-01-01 07:00")).neste?.hasSuffix("kl. 09:00: Budsjett") == true)
        XCTAssertEqual(m.programDager(naa: tid("2027-01-01 15:31")).count, 0, "programmet vises ikke når møtet er over")
        let punkter = m.programDager(naa: tid("2027-01-01 10:00")).flatMap(\.punkter)
        XCTAssertEqual(punkter.map(\.naa), [false, false, true])
    }
    func testHeldagsmoteErKommendeTilDagenErOver() {
        let k = Calendar.current, idag = k.startOfDay(for: Date())
        var m = mote("2026-12-22 12:00", heldag: true)
        m.start = ISO8601DateFormatter().string(from: idag.addingTimeInterval(12 * 3600))
        XCTAssertTrue(m.erKommende)
        m.start = ISO8601DateFormatter().string(from: idag.addingTimeInterval(-12 * 3600))
        XCTAssertFalse(m.erKommende)
        XCTAssertEqual(mote("2026-12-31 12:00", heldag: true).tidLang, "Torsdag 31. desember 2026")
    }
    func testSakeneFlettesInnIProgrammet() {
        let m = mote("2026-12-31 10:00", plan: [("2026-12-31 10:00", "Åpning", nil), ("2026-12-31 11:00", "Budsjett", "1/27"), ("2026-12-31 12:00", "Lunsj", "pause"), ("2026-12-31 13:00", "Budsjett", "1/27")])
        let f = m.flettet(med: [sak("a", nr: "1/27"), sak("b")], naa: tid("2026-12-31 11:30"))
        XCTAssertEqual(f.dager.first?.linjer.map(\.art), [.pause, .sak, .pause, .fortsetter])
        XCTAssertEqual(f.resten.map(\.id), ["b"], "saker uten plass i programmet må ikke forsvinne")
        XCTAssertEqual(f.dager.first?.linjer.filter(\.naa).count, 1)
        XCTAssertEqual(m.flettet(med: [sak("a")], naa: tid("2027-02-01")).resten.count, 1)
        XCTAssertTrue(sak("x").erPunktnokkel("x")); XCTAssertFalse(sak("x").erPunktnokkel("1"))
    }
    func testOrganisasjon() {
        XCTAssertEqual(["LO Oslo", "Oslo SV", "NLF", "Forlovede", "Svarthavet"].map { Organkategori(organ: $0) }, [.lo, .sv, .nlf, .annet, .annet])
    }
    func testDatoerFraDatabasen() {
        XCTAssertEqual(tekst(Dato.les("2026-12-31T23:30:00+00:00")), "2027-01-01 00:30")
        XCTAssertEqual(tekst(Dato.les("2026-12-31T23:30:00.123456+00:00")), "2027-01-01 00:30")
        XCTAssertNil(Dato.les("")); XCTAssertNil(Dato.les("tull"))
    }
}

/// Notater og standpunkt skal aldri gå tapt
@MainActor
final class MoteKoTester: XCTestCase {
    var s: Store!
    override func setUp() async throws {
        UserDefaults.standard.removeObject(forKey: "mote-ventende-endringer")
        FalsktNett.sett { _ in (200, #"{"access_token":"a","refresh_token":"r","expires_in":99999999,"user":{"email":"test@test.no"}}"#) }
        try await API.shared.signIn(email: "test@test.no", password: "x")
        FalsktNett.utenNett()
        s = Store(); s.saker = ["m": [sak("a"), sak("b")]]
    }
    func notat(_ id: String, _ t: String) { s.oppdaterSak(s.sak(id)!, ["mine_notater": t]) }
    func rolig() async { try? await Task.sleep(for: .milliseconds(150)) }

    func testUtenNettBlirDetEnEndringPerSakMedSisteTekst() async {
        notat("a", "H"); await rolig(); notat("a", "He"); notat("b", "x"); notat("a", "Hei"); s.settStandpunkt(s.sak("a")!, .mot)
        await rolig()
        XCTAssertEqual(s.antallVentende, 2)
        XCTAssertEqual(s.sak("a")?.mine_notater, "Hei")
        XCTAssertEqual(Store().antallVentende, 2, "overlever at appen lukkes")
        FalsktNett.sett { _ in (200, "[]") }
        await s.sendVentende()
        XCTAssertEqual(s.antallVentende, 0)
        let a = FalsktNett.kall.filter { $0.sporsmal("id") == "eq.a" }
        XCTAssertEqual(a.last?.json["mine_notater"] as? String, "Hei"); XCTAssertEqual(a.last?.json["mitt_standpunkt"] as? String, "mot")
    }
    func testUtloptInnloggingOgServerfeilBeholder() async {
        notat("a", "Hei"); await rolig()
        for kode in [408, 429, 500] {
            FalsktNett.sett { _ in (kode, "") }; await s.sendVentende()
            XCTAssertEqual(s.antallVentende, 1, "kode \(kode)")
        }
        FalsktNett.sett { _ in (400, "{}") }; await s.sendVentende()
        XCTAssertEqual(s.antallVentende, 0); XCTAssertNotNil(s.feil)
    }
    func testRadMedServerfeilHolderIkkeResten() async {
        notat("a", "Hei"); notat("b", "Du"); await rolig()
        FalsktNett.sett { k in k.sporsmal("id") == "eq.a" ? (500, "") : (200, "[]") }
        for _ in 0..<4 { await s.sendVentende() }
        XCTAssertEqual(s.antallVentende, 1)
        XCTAssertTrue(FalsktNett.kall.contains { $0.sporsmal("id") == "eq.b" })
    }
    func testTegnMensForrigeSendesGaarIkkeTapt() async {
        FalsktNett.sett { _ in Thread.sleep(forTimeInterval: 0.2); return (200, "[]") }
        notat("a", "Hei"); try? await Task.sleep(for: .milliseconds(60)); notat("a", "Hei du")
        await vent { self.s.antallVentende == 0 }
        XCTAssertEqual(FalsktNett.kall.compactMap { $0.json["mine_notater"] as? String }, ["Hei", "Hei du"])
    }
}

private typealias UserDefaults = MoteKjerne.UserDefaults
