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

/// Teksten slik databasen svarer med den (JSON)
private func jsonTekst(_ t: String) -> String { String(data: try! JSONEncoder().encode(t), encoding: .utf8)! }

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
        XCTAssertEqual(flettinger("a").last?["p_ny"], "Hei"); XCTAssertEqual(a.last?.json["mitt_standpunkt"] as? String, "mot")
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
        FalsktNett.sett { k in k.sporsmal("id") == "eq.a" || k.json["p_id"] as? String == "a" ? (500, "") : (200, "[]") }
        for _ in 0..<4 { await s.sendVentende() }
        XCTAssertEqual(s.antallVentende, 1)
        XCTAssertFalse(flettinger("b").isEmpty)
    }
    func testTegnMensForrigeSendesGaarIkkeTapt() async {
        FalsktNett.sett { _ in Thread.sleep(forTimeInterval: 0.2); return (200, "[]") }
        notat("a", "Hei"); try? await Task.sleep(for: .milliseconds(60)); notat("a", "Hei du")
        await vent { self.s.antallVentende == 0 }
        XCTAssertEqual(flettinger("a").map { $0["p_ny"] }, ["Hei", "Hei du"])
        XCTAssertEqual(flettinger("a").map { $0["p_basis"] }, ["", "Hei"], "den andre bygger på det som ble sendt først")
    }

    // MARK: Fletting (Tor 26.12.2026: «Ny tekst skal begge legges til, sletting eller endring av tekst skal synke»,
    // funn 2026-12-26-kontroll-synk-2). Selve flettingen gjøres i databasen (supabase/tester/mote/flett_test.sql).

    /// Kallene til mote_flett_tekst for én rad
    func flettinger(_ id: String) -> [[String: String]] {
        FalsktNett.kall.filter { $0.sti.hasSuffix("/rpc/mote_flett_tekst") }.compactMap { $0.json as? [String: String] }.filter { $0["p_id"] == id }
    }
    func medNotat(_ id: String, _ t: String) { var l = s.saker["m"]!; l[l.firstIndex { $0.id == id }!].mine_notater = t; s.saker["m"] = l }

    func testNotatUtenNettSkriverIkkeOverMenSendesMedTekstenDetByggerPaa() async {
        medNotat("a", "Felles")
        notat("a", "Felles\nSkrevet på toget æøå"); await rolig(); notat("a", "Felles\nSkrevet på toget æøå\n- punkt"); await rolig()
        FalsktNett.sett { _ in (200, jsonTekst("Felles\nFra Mac\nSkrevet på toget æøå\n- punkt")) }
        await s.sendVentende()
        XCTAssertEqual(s.antallVentende, 0)
        XCTAssertEqual(flettinger("a").count, 1)
        XCTAssertEqual(flettinger("a").first?["p_basis"], "Felles", "basisen er teksten før han begynte, ikke forrige autolagring")
        XCTAssertEqual(flettinger("a").first?["p_ny"], "Felles\nSkrevet på toget æøå\n- punkt")
        XCTAssertEqual(flettinger("a").first?["p_tabell"], "mote_saker"); XCTAssertEqual(flettinger("a").first?["p_felt"], "mine_notater")
        XCTAssertFalse(FalsktNett.kall.contains { $0.metode == "PATCH" && $0.json["mine_notater"] != nil }, "notatet skrives aldri rett over")
        XCTAssertEqual(s.sak("a")?.mine_notater, "Felles\nFra Mac\nSkrevet på toget æøå\n- punkt", "det flettede svaret vises")
    }
    func testMotenotatetFlettesOgsaa() async {
        s.moter = [mote("2026-12-31 10:00")]
        s.oppdaterMote("m", ["mine_notater": "Mitt"]); await rolig()
        FalsktNett.sett { _ in (200, jsonTekst("Ditt\nMitt")) }
        await s.sendVentende()
        XCTAssertEqual(flettinger("m").first?["p_tabell"], "mote_moter"); XCTAssertEqual(flettinger("m").first?["p_basis"], "")
        XCTAssertEqual(s.mote("m")?.mine_notater, "Ditt\nMitt")
    }
    func testFlettetSvarByttesIkkeInnMensHanSkriverVidere() async {
        medNotat("a", "A")
        FalsktNett.sett { k in Thread.sleep(forTimeInterval: 0.2); return (200, jsonTekst((k.json["p_ny"] as? String ?? "") + "\nFra Mac")) }
        notat("a", "A\nMin"); try? await Task.sleep(for: .milliseconds(60)); notat("a", "A\nMin og mer")
        XCTAssertEqual(s.sak("a")?.mine_notater, "A\nMin og mer")
        await vent { self.flettinger("a").count == 1 }; try? await Task.sleep(for: .milliseconds(250))
        XCTAssertNotEqual(s.sak("a")?.mine_notater, "A\nMin\nFra Mac", "det han skrev imens, er ikke byttet ut")
        await vent { self.s.antallVentende == 0 }
        XCTAssertEqual(flettinger("a").map { $0["p_basis"] }, ["A", "A\nMin"])
        XCTAssertEqual(s.sak("a")?.mine_notater, "A\nMin og mer\nFra Mac")
    }
    func testFeltSomIkkeTokImotServerensTekstFletterMotDenForrige() async {
        // Han skriver i feltet («A» + noe), og «A\nFra Mac» kommer inn imens: feltet beholder det han skriver (FolgServer)
        let n = Store.fletteNokkel("mote_saker", "a", "mine_notater")
        medNotat("a", "A\nFra Mac"); Flettegrunnlag.husk(n, byggerPa: "A", serverNa: "A\nFra Mac")
        notat("a", "A\nMin"); await rolig()
        FalsktNett.sett { _ in (200, jsonTekst("A\nMin")) }; await s.sendVentende()
        XCTAssertEqual(flettinger("a").first?["p_basis"], "A", "ellers hadde lagringen slettet «Fra Mac»")
        // Neste gang er det glemt, og er appens tekst en annen enn den feltet lot være, brukes det ikke
        Flettegrunnlag.husk(n, byggerPa: "gammelt", serverNa: "noe annet")
        notat("a", "A\nMin\nMer"); await rolig(); await s.sendVentende()
        XCTAssertEqual(flettinger("a").last?["p_basis"], "A\nMin")
    }
    /// Tomt svar fra flettingen er ikke «lagret» (29.12.2026): uten bekreftet innlogging ser databasen tom ut
    func testTomtSvarFraFlettingenBeholderNotatet() async {
        notat("a", "Viktig"); await rolig()
        FalsktNett.sett { k in (200, k.sti.hasSuffix("/user") ? #"{"email":"test@test.no"}"# : k.sti.hasSuffix("/rpc/mote_flett_tekst") ? "null" : "[]") }
        await s.sendVentende()
        XCTAssertEqual(s.antallVentende, 1, "ingen rader synlige: uavklart, så notatet venter")
        // Andre rader er synlige, men ikke denne: saken er slettet, og endringen slippes
        FalsktNett.sett { k in
            if k.sti.hasSuffix("/user") { return (200, #"{"email":"test@test.no"}"#) }
            if k.sti.hasSuffix("/rpc/mote_flett_tekst") { return (200, "null") }
            return (200, k.url.query()?.contains("eq.a") == true ? "[]" : #"[{"id":"b"}]"#)
        }
        await s.sendVentende()
        XCTAssertEqual(s.antallVentende, 0)
    }
    func testTomMotelisteUtenKodeOverskriverIkkeMotene() async {
        s.moter = [mote("2026-12-31 10:00")]
        FalsktNett.sett { k in (200, k.sti.hasSuffix("/user") ? #"{"email":"test@test.no","factors":[{"id":"f","status":"verified","factor_type":"totp"}]}"# : "[]") }
        await s.lastMoter()
        XCTAssertEqual(s.moter.count, 1); XCTAssertFalse(API.shared.isLoggedIn); XCTAssertEqual(API.shared.venterPaKode?.faktor, "f")
        XCTAssertEqual(API.shared.email, "test@test.no", "kontoen huskes, så køen hører til den")
    }
    func testNyttForsokSenderSammeBasisOgTekst() async {
        medNotat("a", "A"); notat("a", "A\nMin"); await rolig()
        FalsktNett.sett { _ in (500, "") }; await s.sendVentende()
        FalsktNett.sett { _ in throw URLError(.networkConnectionLost) }; await s.sendVentende()
        XCTAssertEqual(Store().antallVentende, 1, "ligger trygt til nettet er tilbake")
        FalsktNett.sett { _ in (200, jsonTekst("A\nMin")) }; await s.sendVentende()
        XCTAssertEqual(flettinger("a").map { [$0["p_basis"], $0["p_ny"]] }, [["A", "A\nMin"]])
        XCTAssertEqual(s.antallVentende, 0); XCTAssertEqual(s.sak("a")?.mine_notater, "A\nMin")
    }
    func testDatabaseUtenFlettingLagrerSomFor() async {
        medNotat("a", "A"); notat("a", "A\nMin"); await rolig()
        FalsktNett.sett { k in k.sti.contains("/rpc/") ? (404, #"{"code":"PGRST202"}"#) : (200, "[]") }
        await s.sendVentende()
        XCTAssertEqual(s.antallVentende, 0); XCTAssertNil(s.feil)
        XCTAssertEqual(FalsktNett.kall.last { $0.metode == "PATCH" }?.json["mine_notater"] as? String, "A\nMin")
    }
    func testKoFraEldreVersjonUtenBasisSendesSomFor() async {
        struct Gammel: Codable { var tabell: String; var id: String; var felt: Data }
        let d = try! JSONEncoder().encode([Gammel(tabell: "mote_saker", id: "a", felt: Data(#"{"mine_notater":"Fra gammel versjon"}"#.utf8))])
        UserDefaults.standard.set(d, forKey: "mote-ventende-endringer")
        let ny = Store(); XCTAssertEqual(ny.antallVentende, 1)
        FalsktNett.sett { _ in (200, "[]") }; await ny.sendVentende()
        XCTAssertEqual(ny.antallVentende, 0)
        XCTAssertEqual(FalsktNett.kall.last { $0.metode == "PATCH" }?.json["mine_notater"] as? String, "Fra gammel versjon")
        XCTAssertTrue(flettinger("a").isEmpty)
    }
    func testMarkorenStaarISammeTekstNaarDetKommerNoeInn() {
        let g = "Første linje\nHer skriver jeg æøå"
        // noe lagt til foran: markøren flytter seg like langt
        XCTAssertEqual(Flettegrunnlag.markor(20, gammel: g, ny: "Fra Mac\n" + g), 28)
        // noe lagt til etter markøren: den står stille
        XCTAssertEqual(Flettegrunnlag.markor(20, gammel: g, ny: g + "\nFra Mac"), 20)
        // markøren helt til slutt, noe lagt til foran: fortsatt til slutt i linja han skriver på
        XCTAssertEqual(Flettegrunnlag.markor(g.utf16.count, gammel: g, ny: "Ny\n" + g), g.utf16.count + 3)
        // alt byttet ut: aldri utenfor teksten
        XCTAssertEqual(Flettegrunnlag.markor(30, gammel: g, ny: "kort"), 4)
        XCTAssertEqual(Flettegrunnlag.markor(3, gammel: g, ny: g), 3)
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
