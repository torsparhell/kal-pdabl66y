import XCTest
import Felles
@testable import BudsjettKjerne

private func kategori(_ id: String, fordelt: Double = 0, brukt: Double = 0) -> [String: Any] {
    ["id": id, "navn": id, "fordelt": fordelt, "aktivitet": -brukt, "tilgjengelig": fordelt - brukt]
}
private func oversiktJSON(maned: String = "2026-12-01", klar: Double = 1000, _ k: [[String: Any]]) -> Data {
    try! JSONSerialization.data(withJSONObject: ["maned": maned, "klar_til_fordeling": klar, "ukategorisert": 1, "ikke_godkjent": 2, "kontoer": [],
                                                 "grupper": [["id": "g", "navn": "G", "kategorier": k]]])
}
private func oversikt(maned: String = "2026-12-01", klar: Double = 1000, _ k: [String: Any]...) -> Oversikt {
    try! JSONDecoder().decode(Oversikt.self, from: oversiktJSON(maned: maned, klar: klar, k))
}
private func op(_ h: String, _ b: [String: Any], maned: String? = "2026-12-01", gamle: [String: String]? = nil) -> BudsjettOp {
    BudsjettOp(handling: h, body: try! JSONSerialization.data(withJSONObject: b), maned: maned, gamle: gamle)
}
private func trans(_ id: String, _ belop: Double, _ kat: String?, dato: String = "2026-12-05") -> Transaksjon {
    Transaksjon(id: id, konto_id: "k", dato: dato, belop: belop, kategori_id: kat, godkjent: false, kilde: "bank")
}

final class BelopTester: XCTestCase {
    func testMaaterAaSkriveBelop() {
        let par: [(String, Double?)] = [("1 200,50", 1200.5), ("1.500", 1500), ("-30.000", -30000), ("1.234,56", 1234.56), ("1,234.56", 1234.56), ("12.5", 12.5),
                                        ("1 200 kr", 1200), ("−5", -5), ("1.500.000", 1_500_000), ("0,1", 0.1), ("", nil), ("abc", nil), ("1\u{00a0}200", 1200)]
        for (s, v) in par { XCTAssertEqual(tolkBelop(s), v, s) }
        XCTAssertEqual(tolkBelop("+500", relativTil: 1000), 1500)
        XCTAssertEqual(tolkBelop("500", relativTil: 1000), 500)
    }
    func testRente() {
        XCTAssertEqual(["5.125", "5,125 %", "0", "101", "-1", "x"].map(tolkRente), [5.125, 5.125, 0, nil, nil, nil])
    }
    func testNullUtenMinus() {
        XCTAssertEqual(Fmt.belop(-0.001), Fmt.belop(0))
        XCTAssertEqual(Fmt.kolonne(-0.4), "0")
    }
}

/// Regnestykket når Tor fordeler uten nett. Summen av «Klar til fordeling» og fordelt skal aldri endre seg.
final class FordelingTester: XCTestCase {
    func sum(_ o: Oversikt) -> Double { o.klar_til_fordeling + o.grupper.flatMap { $0.kategorier ?? [] }.reduce(0) { $0 + $1.fordelt } }
    func k(_ o: Oversikt, _ id: String) -> BudsjettKategori { o.grupper[0].kategorier!.first { $0.id == id }! }

    func testFordel() {
        var o = oversikt(kategori("a", fordelt: 100, brukt: 30))
        BudsjettKo.anvend(op("fordel", ["kategori_id": "a", "belop": 250.0]), pa: &o)
        XCTAssertEqual([k(o, "a").fordelt, k(o, "a").tilgjengelig, o.klar_til_fordeling], [250, 220, 850])
        BudsjettKo.anvend(op("fordel", ["kategori_id": "finnes-ikke", "belop": 250.0]), pa: &o)
        XCTAssertEqual(o.klar_til_fordeling, 850)
    }

    func testFlyttOgFordelFlereBevarerSummen() {
        var o = oversikt(kategori("a", fordelt: 100), kategori("b", fordelt: 50))
        let for_ = sum(o)
        BudsjettKo.anvend(op("flytt", ["fra_kategori_id": "a", "til_kategori_id": "b", "belop": 40.0]), pa: &o)
        XCTAssertEqual([k(o, "a").tilgjengelig, k(o, "b").tilgjengelig, o.klar_til_fordeling], [60, 90, 1000])
        BudsjettKo.anvend(op("flytt", ["fra_kategori_id": NSNull(), "til_kategori_id": "b", "belop": 10.0]), pa: &o)
        BudsjettKo.anvend(op("fordel_flere", ["belop": ["a": 0.0, "b": 500.0]]), pa: &o)
        XCTAssertEqual([k(o, "a").fordelt, k(o, "b").fordelt], [0, 500])
        XCTAssertEqual(sum(o), for_, accuracy: 0.001)
    }

    func testEndringIAnnenMaanedRorerIkkeDenneMaaneden() {
        var o = oversikt(maned: "2027-01-01", kategori("a", fordelt: 100))
        BudsjettKo.anvend(op("fordel", ["kategori_id": "a", "belop": 900.0], maned: "2026-12-01"), pa: &o)
        BudsjettKo.anvend(op("flytt", ["fra_kategori_id": "a", "belop": 50.0], maned: "2026-01-01"), pa: &o)
        XCTAssertEqual([k(o, "a").fordelt, o.klar_til_fordeling], [100, 1000])
    }

    func testNyKategoriFlytterForbruketBareIRiktigMaaned() throws {
        try krevLesbareFiler()
        Mellomlager.lagreAlle([trans("1", -200, "a"), trans("2", -50, "a", dato: "2026-11-30"), trans("3", -10, nil)])
        var o = oversikt(kategori("a", fordelt: 300, brukt: 200), kategori("b", fordelt: 100))
        let e = op("sett_kategori", ["ids": ["1", "2", "3"], "kategori_id": "b"], maned: nil, gamle: ["1": "a", "2": "a", "3": ""])
        BudsjettKo.anvendPaTransaksjoner(e)
        BudsjettKo.anvend(e, pa: &o)
        XCTAssertEqual([k(o, "a").tilgjengelig, k(o, "b").tilgjengelig], [300, -110])
        XCTAssertEqual(o.ukategorisert, 0)
        XCTAssertEqual(Mellomlager.alleTransaksjoner().map(\.kategori_id), ["b", "b", "b"])
        // Samme kø lagt oppå ferske tall én gang til gir samme svar (ny lasting uten nett)
        var igjen = oversikt(kategori("a", fordelt: 300, brukt: 200), kategori("b", fordelt: 100))
        BudsjettKo.anvend(e, pa: &igjen)
        XCTAssertEqual(k(igjen, "b").tilgjengelig, -110)
    }

    func testLagretVirkerOgsaaEtterUtlogging() throws {
        try krevLesbareFiler()
        Mellomlager.slettAlt()
        Mellomlager.lagreAlle([trans("1", -200, "a")])
        XCTAssertEqual(Mellomlager.alleTransaksjoner().count, 1)
    }

    func testStatus() {
        var t = trans("1", -5, nil)
        XCTAssertTrue(t.trengerKategori)
        t.deler = [Del(belop: -5)]; XCTAssertFalse(t.trengerKategori)
        t.deler = nil; t.overforing_konto_id = "x"; XCTAssertFalse(t.trengerKategori)
        XCTAssertEqual(k(oversikt(kategori("a", brukt: 1)), "a").status, .negativ)
        XCTAssertEqual(k(oversikt(kategori("a", fordelt: 1)), "a").status, .ok)
        XCTAssertEqual(k(oversikt(kategori("a")), "a").status, .null)
    }
}

final class MaanedTester: XCTestCase {
    func testMaanedsskifte() {
        XCTAssertEqual(Fmt.iso(tid("2026-12-31 23:59").forsteIManed), "2026-12-01")
        XCTAssertEqual(Fmt.iso(tid("2027-01-01 00:00").forsteIManed), "2027-01-01")
        XCTAssertEqual(Fmt.iso(tid("2026-12-31").forsteIManed.leggTilManeder(1)), "2027-01-01")
        XCTAssertEqual(Fmt.iso(tid("2027-03-15").forsteIManed.leggTilManeder(-1)), "2027-02-01")
        XCTAssertEqual(Fmt.manedNavn(tid("2027-01-01")), "Januar 2027")
    }

    /// Er Tor i Finland eller lenger øst, ble første i måneden den siste i måneden før i norsk tid – og pengene fordelt i feil
    /// måned. Tidssonen settes før programmet starter, så tester/kjor.sh kjører denne klassen én gang til med TZ=Asia/Tokyo.
    func testMaanedenErNorskOgsaaIUtlandet() {
        XCTAssertEqual(Fmt.iso(tid("2026-12-15 12:00").forsteIManed), "2026-12-01", TimeZone.current.identifier)
        XCTAssertEqual(Fmt.iso(tid("2026-12-15 12:00").forsteIManed.leggTilManeder(1)), "2027-01-01")
    }

    func testManederTilErLikIUtlandet() {
        XCTAssertEqual(tid("2026-12-22").manederTil(tid("2027-07-10")), 7)   // over sommertid; kjøres også i Tokyo
        XCTAssertEqual(tid("2027-07-10").manederTil(tid("2027-12-01")), 5)
        XCTAssertEqual(tid("2026-12-31 23:59").manederTil(tid("2027-01-01")), 1)
    }
    func testTrendErSnittAvHoystTolvMaaneder() {
        let m = (1...14).map { Fmt.iso(tid("2025-12-01").leggTilManeder($0)) }
        let h = Historikk(maneder: m, utgifter: m.enumerated().map { .init(maned: $1, kategori_id: "a", kategori: "A", gruppe: nil, sum: Double($0)) }, inntekt: [],
                          nettoformue: [.init(maned: m[1], sum: 5), .init(maned: m[0], sum: 9)])
        let o = OverTid(OverTidInndata(data: h, visning: .utgifter, skjulteHvem: [], valgteKategorier: [], hverForSeg: false))
        XCTAssertEqual(o.trend.map(\.sum).last, (2...13).reduce(0.0) { $0 + Double($1) } / 12)
        XCTAssertEqual(o.trend.first?.sum, 0)
        XCTAssertEqual(OverTid(OverTidInndata(data: h, visning: .netto, skjulteHvem: [], valgteKategorier: [], hverForSeg: false)).snitt, 5, "nettoformue er den siste måneden")
    }
}

/// Køen og sendingen i Budsjett
@MainActor
final class BudsjettKoTester: XCTestCase {
    var s: Store!
    override func setUp() async throws {
        BudsjettKo.slett(); Mellomlager.slettAlt()
        FalsktNett.sett { _ in (200, #"{"access_token":"a","refresh_token":"r","expires_in":99999999}"#) }
        try await API.shared.signIn(email: "test@test.no", password: "x")
        UserDefaults.standard.set(Date(), forKey: "forhandshentet")
        FalsktNett.utenNett()
        s = Store(); s.maned = tid("2026-12-01")
        s.oversikt = oversikt(kategori("a", fordelt: 100), kategori("b"))
    }
    /// Uten kallene som bare leser
    var endringer: [String] { FalsktNett.kall.map(\.url.lastPathComponent).filter { !Mellomlager.lese.contains($0) } }

    func testUtenNettRegnesDetMedEnGangOgSendesSenere() async throws {
        try krevLesbareFiler()
        await s.fordel("a", 300)
        XCTAssertEqual(s.ko.map(\.handling), ["fordel"])
        XCTAssertEqual(s.oversikt?.klar_til_fordeling, 800)
        XCTAssertEqual(BudsjettKo.les().count, 1, "køen ligger på disk")
        FalsktNett.sett { k in (200, k.url.lastPathComponent == "oversikt" ? String(data: oversiktJSON([kategori("a", fordelt: 300)]), encoding: .utf8)! : #"{"kategorier":[],"grupper":[]}"#) }
        await s.sendKo()
        XCTAssertTrue(s.ko.isEmpty); XCTAssertTrue(BudsjettKo.les().isEmpty)
        let k = FalsktNett.kall.first { $0.url.lastPathComponent == "fordel" }
        XCTAssertEqual(k?.json["belop"] as? Double, 300)
        XCTAssertEqual(k?.json["maned"] as? String, "2026-12-01")
    }

    func testFlyttingSomKanHaGaattGjennomSendesIkkeToGanger() async {
        FalsktNett.sett { _ in throw URLError(.timedOut) }
        await s.flytt(fra: "a", til: "b", 50)
        XCTAssertTrue(s.ko.isEmpty)
        XCTAssertEqual(endringer, ["flytt"])
        XCTAssertNotNil(s.feil, "Tor må få vite at det er uvisst")
        // Aldri sendt i det hele tatt: da skal den i køen
        FalsktNett.utenNett()
        await s.flytt(fra: "a", til: "b", 50)
        XCTAssertEqual(s.ko.map(\.handling), ["flytt"])
    }

    func testFordelingKanTryggtGjentas() async {
        FalsktNett.sett { _ in throw URLError(.timedOut) }
        await s.fordel("a", 300)
        XCTAssertEqual(s.ko.map(\.handling), ["fordel"])
        XCTAssertTrue(Store.kanIkkeGjentas("flytt", [:]))
        XCTAssertTrue(Store.kanIkkeGjentas("transaksjon_lagre", [:]))
        XCTAssertFalse(Store.kanIkkeGjentas("transaksjon_lagre", ["ny_id": "x"]))
    }

    func testNyTransaksjonHarSammeIdVedNyttForsok() async {
        FalsktNett.sett { _ in throw URLError(.timedOut) }
        _ = await s.lagre(["belop": -5.0, "konto_id": "k"])
        XCTAssertEqual(s.ko.count, 1)
        FalsktNett.sett { _ in (200, "{}") }
        let id = s.ko.first?.dict["ny_id"] as? String
        await s.sendKo()
        XCTAssertNotNil(id)
        XCTAssertEqual(FalsktNett.kall.first?.json["ny_id"] as? String, id)
    }

    /// Skjemaet sto åpent mens betalingen ble ført: den gamle datoen skal ikke legges tilbake (kontroll 2026-12-22-slutt-apper-1)
    func testPlanlagtSomErFortMensSkjemaetStoAapentForesIkkeIgjen() async {
        let l = PlanlagteLager()
        let apnet = Planlagt(id: "p", konto_id: "k", belop: -9000, motpart: "Test", neste: "2026-12-22")
        var naa = apnet; naa.neste = "2027-01-22"
        l.alle = [naa]
        FalsktNett.sett { _ in (200, "{}") }
        var endret = apnet; endret.notat = "nytt"
        await l.lagre(endret, apnet: apnet, s)
        let k = FalsktNett.kall.first { $0.url.lastPathComponent == "planlagt_lagre" }
        XCTAssertEqual(k?.json["neste"] as? String, "2026-12-22")
        XCTAssertEqual(k?.json["neste_sett"] as? String, "2026-12-22", "serveren beholder datoen sin når de to er like")
        XCTAssertEqual(l.alle.first?.neste, "2027-01-22"); XCTAssertEqual(l.alle.first?.notat, "nytt")
        endret.neste = "2027-02-01"
        await l.lagre(endret, apnet: apnet, s)
        XCTAssertEqual(l.alle.first?.neste, "2027-02-01", "en dato Tor har valgt selv, gjelder")
    }

    /// ⌘Q på Mac: det som er skrevet i et skjema, ligger i køen på disk (kontroll 2026-12-22-slutt-apper-3)
    func testAvslutningLeggerMaaletIKoen() throws {
        try krevLesbareFiler()
        Store.avslutter = true; defer { Store.avslutter = false }
        s.sendNy("langtidsmal_lagre", ["navn": "Ferie"])
        XCTAssertEqual(BudsjettKo.les().map(\.handling), ["langtidsmal_lagre"])
    }

    func testServerfeilBeholderAvvistTasUt() async {
        await s.fordel("a", 300); await s.fordel("b", 10)
        FalsktNett.sett { _ in (503, "") }
        await s.sendKo()
        XCTAssertEqual(s.ko.count, 2); XCTAssertEqual(s.ko[0].forsok, 1)
        FalsktNett.sett { k in (k.json["kategori_id"] as? String == "a" ? 400 : 200, #"{"feil":"Ukjent kategori"}"#) }
        await s.sendKo()
        XCTAssertTrue(s.ko.isEmpty)
        XCTAssertTrue(s.feil?.contains("Ukjent kategori") == true)
    }

    func testAapnerIDenNyeMaanedenEtterMaanedsskiftet() {
        let u = UserDefaults.standard, naa = Date().forsteIManed
        u.set(naa.leggTilManeder(-1), forKey: "budsjettManed"); u.set(true, forKey: "budsjettManedVarNaa")
        XCTAssertEqual(Store().maned, naa)
        u.set(naa.leggTilManeder(-3), forKey: "budsjettManed"); u.set(false, forKey: "budsjettManedVarNaa")
        XCTAssertEqual(Store().maned, naa.leggTilManeder(-3), "en eldre måned han bladde til, huskes")
    }

    /// 900 kall i timen til serveren ble til noen få (feiljakt 2026-12-25-kode-budsjett-stempel-kvote)
    func testSporServerenBareNaarNoeErEndret() {
        func spor(_ tilkoblet: Bool, _ endret: Bool, _ spurt: Double, _ skrevet: Double = 999) -> Bool {
            Store.skalSporre(tilkoblet: tilkoblet, endret: endret, sidenSpurt: spurt, sidenSkrevet: skrevet)
        }
        XCTAssertFalse(spor(true, false, 60)); XCTAssertTrue(spor(true, true, 2)); XCTAssertTrue(spor(true, false, 600))
        XCTAssertFalse(spor(true, true, 60, 2), "egen lagring: vent litt")
        XCTAssertFalse(spor(false, true, 10)); XCTAssertTrue(spor(false, false, 30), "uten forbindelse: hvert 30. sekund")
        let t = { (o: String) in BudsjettLive.tolk(#"{"topic":"realtime:budsjett",\#(o)}"#) }
        XCTAssertEqual(t(#""event":"phx_reply","ref":"1","payload":{"status":"ok"}"#), .koblet)
        XCTAssertEqual(t(#""event":"phx_reply","ref":"1","payload":{"status":"error"}"#), .brudd)
        XCTAssertEqual(t(#""event":"broadcast","payload":{"event":"endret"}"#), .endret)
        XCTAssertEqual(BudsjettLive.tolk(#"{"topic":"phoenix","event":"phx_reply","payload":{"status":"ok"}}"#), .annet)
    }

    func testVarslerForBanksamtykke() async throws {
        let ut = ISO8601DateFormatter().string(from: Date().addingTimeInterval(10 * 86400))
        let k = try JSONDecoder().decode([Kobling].self, from: Data(#"[{"id":"1","aspsp":"Test","status":"aktiv","gyldig_til":"\#(ut)"},{"id":"2","aspsp":"Test","status":"utlopt","gyldig_til":"\#(ut)"}]"#.utf8))
        await Mellomlager.planleggSamtykkevarsler(k)
        XCTAssertEqual(UNUserNotificationCenter.current().planlagt.map(\.identifier).sorted(), ["samtykke-1-0", "samtykke-1-3"])
    }
}

private typealias UserDefaults = BudsjettKjerne.UserDefaults

/// Appen lagrer med «complete unless open». Er byggemaskinen låst, kan filene skrives, men ikke leses igjen
/// (NSCocoaErrorDomain 257), og testene av lageret og køen sier da ingenting om koden. De hoppes over (23.12.2026).
func krevLesbareFiler() throws {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("laast-proeve-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: url) }
    try Data("x".utf8).write(to: url, options: [.atomic, .completeFileProtectionUnlessOpen])
    do { _ = try Data(contentsOf: url) }
    catch { throw XCTSkip("Maskinen er låst: beskyttede filer kan ikke leses") }
}
