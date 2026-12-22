import XCTest
@testable import Felles

/// Køen for endringer uten nett (Gjøreliste, Hjem og Handle)
final class LagringskoTester: XCTestCase {
    func testToEndringerAvSammeRadBlirEnMedSisteVerdi() {
        var ko: [VentendeOp] = []
        Lagringsko.leggTil(.oppdater("tasks", "1", ["t": "a", "p": "x"]), i: &ko, sender: false)
        Lagringsko.leggTil(.oppdater("tasks", "2", ["t": "annen"]), i: &ko, sender: false)
        Lagringsko.leggTil(.oppdater("tasks", "1", ["t": "b", "w": NSNull()]), i: &ko, sender: false)
        XCTAssertEqual(ko.map(\.radId), ["1", "2"])
        XCTAssertEqual(ko[0].dict["t"] as? String, "b")
        XCTAssertEqual(ko[0].dict["p"] as? String, "x")
        XCTAssertTrue(ko[0].dict["w"] is NSNull)
    }

    func testEndringenSomSendesNaaRoresIkke() {
        var ko: [VentendeOp] = [.oppdater("tasks", "1", ["t": "a"])]
        Lagringsko.leggTil(.oppdater("tasks", "1", ["t": "b"]), i: &ko, sender: true)
        XCTAssertEqual(ko.map { $0.dict["t"] as? String }, ["a", "b"])
    }

    func testEndringLeggesAldriInnIEnInnsetting() {
        // Har innsettingen nådd databasen uten svar, svelges den neste gang som «finnes allerede» – og endringen med den
        var ko: [VentendeOp] = [.settInn("tasks", "1", ["t": "a"])]
        Lagringsko.leggTil(.oppdater("tasks", "1", ["t": "b"]), i: &ko, sender: false)
        XCTAssertEqual(ko.map(\.art), [.settInn, .oppdater])
    }

    func testLagetOgSlettetUtenNettSendesAldri() {
        var ko: [VentendeOp] = [.settInn("tasks", "1", ["t": "a"]), .oppdater("tasks", "1", ["t": "b"]), .settInn("tasks", "2", [:])]
        Lagringsko.leggTil(.slett("tasks", "1"), i: &ko, sender: false)
        XCTAssertEqual(ko.map(\.radId), ["2"])
    }

    func testSlettesOgsaaPaaServerenNaarInnsettingenErForsokt() {
        var ko: [VentendeOp] = [.settInn("tasks", "1", ["t": "a"])]
        ko[0].forsokt = true
        Lagringsko.leggTil(.slett("tasks", "1"), i: &ko, sender: false)
        XCTAssertEqual(ko.map(\.art), [.settInn, .slett])
        var sendes: [VentendeOp] = [.settInn("tasks", "1", ["t": "a"])]
        Lagringsko.leggTil(.slett("tasks", "1"), i: &sendes, sender: true)
        XCTAssertEqual(sendes.map(\.art), [.settInn, .slett])
    }

    /// Fila som ligger på Tors enheter i dag må kunne leses etter hver oppdatering
    func testFilformatetErUendret() throws {
        let fil = #"[{"id":"6F1E8E5C-1111-4222-8333-444455556666","art":"oppdater","tabell":"tasks","radId":"i1","felter":"eyJ0IjoiYSJ9","stempel":true},{"id":"6F1E8E5C-1111-4222-8333-444455556667","art":"slett","tabell":"wins","radId":"w"}]"#
        let ko = try JSONDecoder().decode([VentendeOp].self, from: Data(fil.utf8))
        XCTAssertEqual(ko.map(\.art), [.oppdater, .slett])
        XCTAssertEqual(ko[0].dict["t"] as? String, "a")
        let felt = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(ko[0])) as? [String: Any])
        XCTAssertEqual(Set(felt.keys), ["id", "art", "tabell", "radId", "felter", "stempel"])
    }

    func testReddKoTarMedAltSomKanLeses() throws {
        FalsktNett.utenNett()
        let god = try JSONSerialization.jsonObject(with: JSONEncoder().encode(VentendeOp.slett("tasks", "1")))
        let data = try JSONSerialization.data(withJSONObject: ["ko": [god, ["art": "ukjent"], "tull"], "tasks": 5])
        XCTAssertEqual(Lagringsko.reddKo(fra: data, nokkel: "ko", app: "Test")?.map(\.radId), ["1"])
        XCTAssertNil(Lagringsko.reddKo(fra: data, nokkel: "finnes-ikke", app: "Test"))
        XCTAssertNil(Lagringsko.reddKo(fra: Data("{".utf8), nokkel: "ko", app: "Test"))
    }

    func testMidlertidigeFeil() {
        XCTAssertEqual([408, 429, 500, 503].map(Lagringsko.midlertidig), [true, true, true, true])
        XCTAssertEqual([400, 401, 403, 404, 409].map(Lagringsko.midlertidig), [false, false, false, false, false])
    }
}

/// Innloggingen i Supabase
final class InnloggingTester: XCTestCase {
    let inn = LagretInnlogging(tjeneste: "test", konto: "test")
    func lagre(gaarUtOm s: Double) { inn.lagre(SupabaseOkt(access_token: "gammel", refresh_token: "r", expires_at: Date().timeIntervalSince1970 + s, email: "test@test.no")) }
    override func tearDown() { inn.loggUt() }

    func testGyldigInnloggingFornyesIkke() async {
        lagre(gaarUtOm: 3600); FalsktNett.utenNett()
        let t = await inn.tilgang()
        XCTAssertEqual(t, "gammel"); XCTAssertEqual(FalsktNett.kall.count, 0)
    }

    func testServerfeilUnderFornyingLoggerIkkeUt() async {
        for kode in [429, 500, 502] {
            lagre(gaarUtOm: 10); FalsktNett.sett { _ in (kode, "") }
            let t = await inn.tilgang()
            XCTAssertEqual(t, "gammel"); XCTAssertNotNil(inn.les(), "kode \(kode)")
        }
        lagre(gaarUtOm: 10); FalsktNett.utenNett()
        _ = await inn.tilgang()
        XCTAssertNotNil(inn.les())
    }

    func testUtloptInnloggingLoggerUt() async {
        lagre(gaarUtOm: 10); FalsktNett.sett { _ in (400, "{}") }
        let t = await inn.tilgang()
        XCTAssertNil(t); XCTAssertNil(inn.les())
    }

    func testSamtidigeKallFornyerEnGang() async {
        lagre(gaarUtOm: 10)
        FalsktNett.sett { _ in Thread.sleep(forTimeInterval: 0.2); return (200, #"{"access_token":"ny","refresh_token":"r2","expires_in":3600}"#) }
        let inn = self.inn
        let svar = await withTaskGroup(of: String?.self) { g in
            for _ in 0..<5 { g.addTask { await inn.tilgang() } }
            return await g.reduce(into: [String?]()) { $0.append($1) }
        }
        XCTAssertEqual(svar, Array(repeating: "ny", count: 5))
        XCTAssertEqual(FalsktNett.kall.count, 1)
        XCTAssertEqual(inn.les()?.refresh_token, "r2")
    }
}

@MainActor
final class AutolagringTester: XCTestCase {
    func testBareSisteLagringKjores() async {
        let u = UtsattLagring(sekunder: 0.05); var lagret: [String] = []
        u.snart("a") { lagret.append("1") }; u.snart("a") { lagret.append("2") }; u.snart("b") { lagret.append("b") }
        await vent { lagret.count == 2 }
        XCTAssertEqual(lagret.sorted(), ["2", "b"])
    }
    func testAltSomVenterLagresNaarAppenLeggesBort() async {
        let u = UtsattLagring(sekunder: 60); var lagret: [String] = []
        u.snart("a") { lagret.append("a") }; u.snart("b") { lagret.append("b") }; u.snart("c") { lagret.append("c") }
        u.avbryt("c"); u.na("a")
        XCTAssertEqual(lagret, ["a"])
        u.altNa(); u.altNa()
        XCTAssertEqual(lagret, ["a", "b"])
    }
}
// balanse-ok: parentesene som mangler makker, står i tekst og mønstre med vilje
