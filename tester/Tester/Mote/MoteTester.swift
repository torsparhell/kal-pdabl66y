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

/// Markering i samme PDF på Mac og iPhone (kontroll 2026-12-22-slutt-apper-5). Dokumentlageret er etterlignet i minnet.
@MainActor
final class MarkeringTester: XCTestCase {
    final class Lager: @unchecked Sendable {
        let las = NSLock(); var filer: [String: (versjon: Int, data: String)] = [:]; var rader: [[String: Any]] = []; var nr = 0
        func legg(_ sti: String, _ data: String) { las.withLock { nr += 1; filer[sti] = (nr, data) } }
        func les(_ sti: String) -> String? { las.withLock { filer[sti]?.data } }
        func svar(_ k: NettKall) -> (Int, String) {
            let sti = k.sti.components(separatedBy: "/mote/").last ?? ""
            if k.sti.hasSuffix("/object/copy") {
                let til = k.json["destinationKey"] as? String ?? ""
                if les(til) != nil { return (409, "Duplicate") }
                legg(til, les(k.json["sourceKey"] as? String ?? "") ?? ""); return (200, "{}")
            }
            if k.sti.contains("/object/info/") { return las.withLock { filer[sti].map { (200, "{\"version\":\"v\($0.versjon)\",\"size\":\($0.data.utf8.count)}") } ?? (404, "{}") } }
            if k.sti.contains("/object/mote/") {
                if k.metode == "GET" { return les(sti).map { (200, $0) } ?? (404, "{}") }
                legg(sti, String(data: k.kropp, encoding: .utf8) ?? ""); return (200, "{}")
            }
            if k.metode == "POST", k.sti.hasSuffix("/mote_dokumenter") { las.withLock { rader.append(k.json) } }
            return (200, "[]")
        }
    }
    var s: Store!, l: Lager!, dok: Dokument!
    let sti = "2026/x/sak.pdf"
    override func setUp() async throws {
        FalsktNett.sett { _ in (200, #"{"access_token":"a","refresh_token":"r","expires_in":99999999,"user":{"email":"test@test.no"}}"#) }
        try await API.shared.signIn(email: "test@test.no", password: "x")
        let lager = Lager(); l = lager; lager.legg(sti, "original")
        FalsktNett.sett { lager.svar($0) }
        s = Store()
        dok = Dokument(id: UUID().uuidString, filnavn: "sak.pdf", mime: "application/pdf", sti: sti, rolle: "sakspapir", mottatt: "2026-12-22T10:00:00Z", status: "ferdig")
    }
    func apne() async throws -> URL { try await s.apne(dok)! }
    func innhold(_ f: URL) -> String { (try? String(contentsOf: f, encoding: .utf8)) ?? "" }
    func marker(_ f: URL, _ t: String) async throws { try t.write(to: f, atomically: true, encoding: .utf8); try await s.lagreMarkering(fil: f, dok: dok, for_: nil) }

    func testMarkeringFraDenAndreEnhetenVisesHer() async throws {
        var f = try await apne(); XCTAssertEqual(innhold(f), "original")
        l.legg(sti, "markert på iPhone")
        f = try await apne(); XCTAssertEqual(innhold(f), "markert på iPhone")
        try await marker(f, "markert på begge")
        XCTAssertEqual(l.les(sti), "markert på begge"); XCTAssertEqual(l.les(sti + ".original"), "markert på iPhone")
        XCTAssertTrue(l.rader.isEmpty)
    }
    func testMarkeringSkriverAldriOverDenAndreEnheten() async throws {
        let f = try await apne()
        l.legg(sti, "markert på iPhone")   // mens arket står åpent her
        try await marker(f, "markert på Mac")
        XCTAssertEqual(l.les(sti), "markert på iPhone")
        XCTAssertEqual(l.rader.count, 1); XCTAssertEqual(l.rader.first?["filnavn"] as? String, "sak (markert på Mac).pdf")
        let kopi = l.rader.first?["sti"] as? String ?? ""
        XCTAssertEqual(l.les(kopi), "markert på Mac")
        try await marker(f, "mer på Mac")   // neste lagring i samme ark
        XCTAssertEqual(l.les(kopi), "mer på Mac"); XCTAssertEqual(l.rader.count, 1)
        let igjen = try await apne(); XCTAssertEqual(innhold(igjen), "markert på iPhone")
    }
    func testUsendtMarkeringBeholdesOgSendesSenere() async throws {
        let f = try await apne(), lager = l!
        FalsktNett.utenNett()
        try "markert uten nett".write(to: f, atomically: true, encoding: .utf8)
        MarkeringLager.lagre(fil: f, dok: dok, store: s, for_: nil)
        await vent("feilen vises") { Feilbanner.shared.feil != nil }
        FalsktNett.sett { lager.svar($0) }
        let igjen = try await apne(); XCTAssertEqual(innhold(igjen), "markert uten nett")
        await vent("markeringen er sendt") { lager.les(self.sti) == "markert uten nett" && !Filmerke.les(f).usendt }
    }
}

final class ReferatTester: XCTestCase {
    func testFlereOpptakAvSammeSak() throws {
        let r = try JSONDecoder().decode(SakReferat.self, from: Data(#"{"opptak_id":"2","overskrift":"To","punkter":[{"t":1,"tekst":"b"}],"tegn":9,"tidligere":[{"opptak_id":"1","punkter":[{"t":2,"tekst":"a"}]}]}"#.utf8))
        var k = sak("a"); k.referat = r
        XCTAssertEqual(k.referater.map(\.opptak_id), ["2", "1"])
        k.referat = try JSONDecoder().decode(SakReferat.self, from: Data(#"{"opptak_id":"1","punkter":[{"t":2,"tekst":"a"}]}"#.utf8))
        XCTAssertEqual(k.referater.count, 1, "den gamle formen leses som før")
        XCTAssertEqual(try JSONDecoder().decode(SakReferat.self, from: JSONEncoder().encode(r)), r)
    }
}

private typealias UserDefaults = MoteKjerne.UserDefaults

/// 2026-12-25-skjerm-mote-nummerert-forslag: tallet foran et punkt havnet på linja over.
final class NummererteForslagTester: XCTestCase {
    func testPunktene() {
        XCTAssertEqual(OppdeltTekst.setninger("Styret vedtar: 1. Avtalen fornyes. 2. Kostnadene dekkes av fondet. 3. Evalueres etter ett år."),
                       ["Styret vedtar:", "1. Avtalen fornyes.", "2. Kostnadene dekkes av fondet.", "3. Evalueres etter ett år."])
        XCTAssertEqual(OppdeltTekst.setninger("2. Kostnadene dekkes."), ["2. Kostnadene dekkes."], "punkt på egen linje")
        XCTAssertEqual(OppdeltTekst.setninger("Styret vedtar: 1. Avtalen fornyes; 2. Kostnadene dekkes"),
                       ["Styret vedtar:", "1. Avtalen fornyes;", "2. Kostnadene dekkes"])
    }
    func testVanligeSetningerSomFor() {
        XCTAssertEqual(OppdeltTekst.setninger("Kontingenten økes til 2027. Det koster ca. 38 000 kr."),
                       ["Kontingenten økes til 2027.", "Det koster ca. 38 000 kr."])
        XCTAssertEqual(OppdeltTekst.setninger("Møtet starter kl. 18. Deretter er det middag."),
                       ["Møtet starter kl. 18.", "Deretter er det middag."])
    }
}

/// 2026-12-25-c-mote-lim-inn-klistret: tekst limt inn over flere linjer ble klistret sammen.
final class EnLinjeTester: XCTestCase {
    func testReturSetterIkkeInnNoe() {
        XCTAssertEqual(UtenLinjeskift.enLinje("Styremøte\n", foer: "Styremøte"), "Styremøte")
        XCTAssertEqual(UtenLinjeskift.enLinje("Styre\nmøte", foer: "Styremøte"), "Styremøte", "Retur midt i ordet")
    }
    func testLimtInnFaarMellomrom() {
        XCTAssertEqual(UtenLinjeskift.enLinje("Styremøte\nOslo\r\n2027", foer: ""), "Styremøte Oslo 2027")
    }
}
