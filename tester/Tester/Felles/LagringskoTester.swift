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

/// Tofaktor og passkey (29.12.2026): en halvferdig innlogging er aldri en innlogging, og alt lokalt beholdes
final class TofaktorTester: XCTestCase {
    let inn = LagretInnlogging(tjeneste: "test", konto: "tofaktor")
    override func tearDown() { inn.loggUt() }

    static func nokkel(_ innhold: String) -> String { "h." + Base64Url.kode(Data(innhold.utf8)) + ".s" }
    static let svak = nokkel(#"{"aal":"aal1","amr":[{"method":"password","timestamp":1}]}"#)
    static let sterk = nokkel(#"{"aal":"aal2","amr":[{"method":"password"},{"method":"totp"}]}"#)
    static let faktor = #"[{"id":"gammel","status":"unverified","factor_type":"totp","friendly_name":"Tors apper"},{"id":"f1","status":"verified","factor_type":"totp","friendly_name":"Tors apper"}]"#
    static func svar(_ token: String, faktorer: String = "[]", refresh: String = "r2") -> String {
        #"{"access_token":"\#(token)","refresh_token":"\#(refresh)","expires_in":3600,"user":{"email":"test@test.no","factors":\#(faktorer)}}"#
    }
    func okt(_ token: String, gaarUtOm s: Double = 3600) -> SupabaseOkt {
        SupabaseOkt(access_token: token, refresh_token: "r", expires_at: Date().timeIntervalSince1970 + s, email: "test@test.no")
    }

    func testBekreftetLesesAvNokkelen() {
        XCTAssertFalse(okt(Self.svak).bekreftet); XCTAssertFalse(okt("tull").bekreftet)
        XCTAssertTrue(okt(Self.sterk).bekreftet); XCTAssertTrue(okt(Self.sterk).medKode)
        let passkey = okt(Self.nokkel(#"{"aal":"aal1","amr":[{"method":"passkey","timestamp":1}]}"#))
        XCTAssertTrue(passkey.bekreftet); XCTAssertFalse(passkey.medKode)
    }
    func testBase64UrlBeggeVeier() {
        let d = Data([0xfb, 0xff, 0xfe, 0x01])
        XCTAssertEqual(Base64Url.kode(d), "-__-AQ"); XCTAssertEqual(Base64Url.les("-__-AQ"), d); XCTAssertEqual(Base64Url.les("-__-AQ=="), d)
    }
    func testInnloggingLagretFoerLesesFortsatt() throws {
        let gammel = #"{"access_token":"a","refresh_token":"r","expires_at":4000000000,"email":"test@test.no"}"#
        XCTAssertNil(try JSONDecoder().decode(SupabaseOkt.self, from: Data(gammel.utf8)).sperre)
    }
    #if os(macOS) || os(iOS)
    func testKodefeltetTarBareSeksSiffer() {
        XCTAssertEqual(KodeFelt.rens("123 456"), "123456"); XCTAssertEqual(KodeFelt.rens("12a4567890"), "124567"); XCTAssertEqual(KodeFelt.rens("١٢٣"), "")
    }
    #endif

    func testPassordMedTofaktorLagresIkkeFoerKodenErGodtatt() async throws {
        FalsktNett.sett { k in
            if k.sti.hasSuffix("/token") { return (200, Self.svar(Self.svak)) }
            if k.sti.hasSuffix("/user") { return (200, #"{"email":"test@test.no","factors":\#(Self.faktor)}"#) }
            if k.sti.hasSuffix("/challenge") { return (200, #"{"id":"u1","type":"totp"}"#) }
            return k.json["code"] as? String == "123456" ? (200, Self.svar(Self.sterk, refresh: "r3")) : (422, #"{"code":422,"error_code":"mfa_verification_failed","msg":"Invalid TOTP code entered"}"#)
        }
        let svar = try await inn.loggInn(epost: " Test@Test.no ", passord: "x")
        let halv = try XCTUnwrap(svar)
        XCTAssertEqual(halv.faktor, "f1"); XCTAssertNil(inn.les(), "halvferdig innlogging er ikke lagret"); XCTAssertNil(inn.innloggetSom)
        do { _ = try await Supabase.bekreft(halv, kode: "000000"); XCTFail("feil kode ble godtatt") }
        catch { XCTAssertEqual(SupabaseFeil.innloggingstekst(error), "Koden stemte ikke. Skriv den som står i Proton nå.") }
        let ferdig = try await Supabase.bekreft(halv, kode: "123456")
        XCTAssertTrue(ferdig.bekreftet); XCTAssertEqual(ferdig.refresh_token, "r3")
        let k = try XCTUnwrap(FalsktNett.kall.last); XCTAssertTrue(k.sti.hasSuffix("/factors/f1/verify")); XCTAssertEqual(k.json["challenge_id"] as? String, "u1")
    }
    func testKontoUtenTofaktorErInneMedEnGang() async throws {
        FalsktNett.sett { k in (200, k.sti.hasSuffix("/token") ? Self.svar(Self.svak) : #"{"email":"test@test.no"}"#) }
        let halv = try await inn.loggInn(epost: "test@test.no", passord: "x")
        XCTAssertNil(halv); XCTAssertEqual(inn.innloggetSom, "test@test.no")
    }
    func testLagretOktUtenKodeSporOmKodenOgHuskerKontoen() async {
        inn.lagre(okt(Self.svak, gaarUtOm: 10))
        FalsktNett.sett { _ in (200, Self.svar(Self.svak, faktorer: Self.faktor)) }
        let t = await inn.tilgang()
        XCTAssertNil(t); XCTAssertNil(inn.les()); XCTAssertEqual(inn.ventende?.faktor, "f1"); XCTAssertEqual(inn.ventende?.okt.refresh_token, "r2")
    }
    func testAvvistNokkelFornyesEnGang() async {
        inn.lagre(okt(Self.sterk))
        let ekteNei = await inn.etterAvslag(Self.sterk, kode: 403)
        XCTAssertNil(ekteNei, "403 på en bekreftet økt er et ekte nei"); XCTAssertNotNil(inn.les())
        let ny = Self.nokkel(#"{"aal":"aal2","n":2}"#)
        FalsktNett.sett { _ in (200, Self.svar(ny)) }
        let t = await inn.etterAvslag(Self.sterk)
        XCTAssertEqual(t, ny)
        let igjen = await inn.etterAvslag(Self.sterk)
        XCTAssertEqual(igjen, ny, "et annet kall bruker den som alt er fornyet"); XCTAssertEqual(FalsktNett.kall.count, 1)
        FalsktNett.utenNett()
        let uten = await inn.etterAvslag(ny)
        XCTAssertNil(uten); XCTAssertNotNil(inn.les(), "uten nett beholdes innloggingen")
    }
    func testUferdigOppsettRyddesMenAldriEtBekreftet() async throws {
        FalsktNett.sett { k in
            if k.metode == "GET" { return (200, #"{"factors":\#(Self.faktor)}"#) }
            return (200, #"{"id":"ny","type":"totp","totp":{"secret":"ABC","uri":"otpauth://totp/x"}}"#)
        }
        let o = try await Supabase.startOppsett(tilgang: "t")
        XCTAssertEqual(o.faktor, "ny"); XCTAssertEqual(FalsktNett.endringer, ["DELETE gammel", "POST factors"])
    }
    func testPasskeyUtfordringen() throws {
        let u = try PasskeyUtfordring(svar: Data(#"{"challenge_id":"c","expires_at":1,"options":{"challenge":"-__-AQ","rp":{"id":"x","name":"x"},"user":{"id":"YWJj","name":"test@test.no","displayName":"T"},"excludeCredentials":[{"type":"public-key","id":"AQ"}]}}"#.utf8))
        XCTAssertEqual(u.id, "c"); XCTAssertEqual(u.utfordring, Data([0xfb, 0xff, 0xfe, 0x01])); XCTAssertEqual(u.bruker, Data("abc".utf8)); XCTAssertEqual(u.finnes, [Data([1])])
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
