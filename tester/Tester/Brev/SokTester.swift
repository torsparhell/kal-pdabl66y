import XCTest
import SwiftMail
@testable import BrevKjerne

// Søket i Brev (22.12.2026). Alle navn, adresser og tekster er oppdiktede. // balanse-ok
private let gmail = UUID(), sparhell = UUID(), jobb = UUID()
private let kontoer = Søketreff.Kontoer(skjulte: [sparhell], adresser: [gmail: "meg@gmail.test", sparhell: "meg@privat.test", jobb: "kasse@lag.test"])

private func epost(_ uid: UInt32, _ emne: String = "Hei", fra: String = "Kari Nordmann <kari@test.no>", til: String = "meg@privat.test",
                   mid: String? = nil, konto: UUID = gmail, mappe: String = "INBOX", dato: Double = 1_000_000, vedlegg: String? = nil,
                   sett: Bool = false) -> MailItem {
    let deler = vedlegg.map { [MessagePart(sectionString: "2", contentType: "application/pdf", disposition: "attachment", filename: $0)] } ?? []
    let info = MessageInfo(sequenceNumber: SequenceNumber(1), uid: UID(uid), subject: emne, from: fra, to: [til],
                           date: Date(timeIntervalSince1970: dato), messageId: mid.flatMap { MessageID($0) }, flags: sett ? [.seen] : [], parts: deler)
    var i = MailItem(accountID: konto, info: info)!
    i.folder = mappe
    return i
}
private let alt = "[Gmail]/All Mail"

final class SøketreffTester: XCTestCase {
    private func slå(_ vist: [MailItem] = [], _ nye: [MailItem]) -> [MailItem] { Søketreff.slåSammen(vist: vist, nye: nye, kontoer: kontoer) }

    func testSammeEpostTreStederErEnRadOgInnboksenVinner() {
        let a = epost(1, mid: "<x@test.no>", mappe: alt), b = epost(2, mid: "<X@test.no>"), c = epost(3, mid: "<x@test.no>", mappe: "Sent")
        XCTAssertEqual(slå([], [a, b, c]).map(\.id), [b.id])
        XCTAssertEqual(slå([], [c, a, b]).map(\.id), [b.id], "rekkefølgen svarene kommer i, betyr ingenting")
    }
    func testVideresendtFraSparhellVisesIGmail() {
        let s = epost(1, mid: "<v@test.no>", konto: sparhell), g = epost(9, mid: "<v@test.no>", konto: gmail, mappe: alt)
        XCTAssertEqual(slå([], [s, g]).map(\.accountID), [gmail])
        XCTAssertEqual(slå([], [s]).map(\.accountID), [sparhell], "finnes den bare der, vises den der")
    }
    func testKontoenEpostenErSendtTilGirRiktigSvaradresse() {
        let a = epost(1, til: "kasse@lag.test", mid: "<k@test.no>", konto: gmail), b = epost(2, til: "kasse@lag.test", mid: "<k@test.no>", konto: jobb)
        XCTAssertEqual(slå([], [a, b]).map(\.accountID), [jobb])
    }
    func testUtenMessageID() {
        let uten = epost(1, "Sv: Møte"), med = epost(2, "Sv: Møte", mid: "<lagt-til@mx.test>", mappe: alt)
        XCTAssertEqual(slå([], [uten, med]).count, 1, "serveren la på Message-ID i den ene kopien")
        XCTAssertEqual(slå([], [med, uten]).count, 1)
        // To ekte e-poster med hver sin ID, samme sekund og emne, er to
        XCTAssertEqual(slå([], [epost(1, mid: "<a@t.no>"), epost(2, mid: "<b@t.no>")]).count, 2)
        XCTAssertEqual(slå([], [epost(1, "Faktura"), epost(2, "Purring")]).count, 2)
        XCTAssertEqual(slå([], [epost(1, dato: 100), epost(2, dato: 101)]).count, 2)
    }
    func testTreffeneHopperIkke() {
        let a = epost(1, mid: "<a@t.no>", mappe: alt, dato: 300), b = epost(2, mid: "<b@t.no>", dato: 100)
        let vist = [a, b]
        // Den bedre kopien av a kommer senere: raden som vises, blir stående
        let etter = slå(vist, [epost(5, mid: "<a@t.no>", dato: 300), epost(6, mid: "<c@t.no>", dato: 200)])
        XCTAssertEqual(etter.map(\.uid), [1, 6, 2])
        XCTAssertEqual(slå(vist, [epost(7, mid: "<b@t.no>", mappe: alt, dato: 100)]).map(\.id), vist.map(\.id))
        // Samme dato: det som sto der først, står fortsatt først
        XCTAssertEqual(slå([b], [epost(8, mid: "<d@t.no>", dato: 100)]).map(\.uid), [2, 8])
    }
}

final class SøkespråkTester: XCTestCase {
    func testNorskeTegn() {
        XCTAssertEqual(Søketekst.normaliser("MØTE På ÅS"), "møte på ås")
        XCTAssertEqual(Søketekst.normaliser("a\u{030A}rsmøte"), "årsmøte", "filnavn fra Mac har å som to tegn")
        XCTAssertEqual(Søketekst.normaliser("Café"), "cafe")
        XCTAssertEqual(Søketekst.brødtekst("se https://\(String(repeating: "x", count: 200)) nå"), "se nå")
    }
    func testGmailspråk() {
        XCTAssertEqual(MailSearchQuery("årsmøte \"to ord\" fra:Kari emne:\"Ny tid\"").gmail, "årsmøte \"to ord\" from:\"Kari\" subject:\"Ny tid\"")
        XCTAssertEqual(GmailSok.tolkSøk(["* SEARCH 7 3 12", "* 5 EXISTS", "* SEARCH"]), [3, 7, 12])
        XCTAssertEqual(GmailSok.sitert("[Gmail]/All Mail"), "\"[Gmail]/All Mail\"")
        XCTAssertEqual(GmailSok.sitert("Møter"), "\"M&APg-ter\"")
        XCTAssertEqual(GmailSok.sitert("M&APg-ter"), "\"M&APg-ter\"", "alt kodet fra serveren")
    }
    func testSammenligningMedServeren() {
        let p = Indeksbygger.sammenlign(server: [(1, true, false), (2, false, false), (4, false, false)],
                                        indeks: [1: (false, false), 2: (false, false), 3: (true, false)])
        XCTAssertEqual(p.nye, [4]); XCTAssertEqual(p.borte, [3]); XCTAssertEqual(p.endret.map(\.uid), [1])
    }
}

final class EpostindeksTester: XCTestCase {
    private var mappe: URL!
    private var indeks: Epostindeks!
    private let alle = Epostindeks.Filter(kontoer: [gmail, sparhell, jobb])

    override func setUp() {
        mappe = FileManager.default.temporaryDirectory.appendingPathComponent("indeks-\(UUID().uuidString)")
        indeks = Epostindeks(mappe: mappe)
    }
    override func tearDown() { indeks = nil; try? FileManager.default.removeItem(at: mappe) }

    private func legg(_ i: MailItem, _ tekst: String? = nil, rolle: String = "inbox") async {
        await indeks.leggTil([.init(item: i, rolle: rolle)])
        if let tekst { await indeks.settTekst([(i, tekst)]) }
    }
    private func søk(_ t: String, _ f: Epostindeks.Filter? = nil) async -> [UInt32] {
        await indeks.søk(MailSearchQuery(t), i: f ?? alle, høyst: 250).map(\.uid)
    }

    func testFinnerIAlleFeltOgMensHanSkriver() async {
        await legg(epost(1, "Strømfaktura for mai", mid: "<1@t.no>", dato: 10, vedlegg: "Regning a\u{030A}rsoppgjør.pdf"), "Betales innen fristen. Hilsen Bjørn Ødegård")
        await legg(epost(2, "Annet", mid: "<2@t.no>", dato: 20), "Vi ses på Ås")
        for t in ["strøm", "faktura", "KARI", "kari@te", "årsopp", "bjø", "øde", "betales fri", "\"innen fristen\"", "fra:kari emne:mai", "til:meg@privat"] {
            let r = await søk(t); XCTAssertTrue(r.contains(1), t)
        }
        var r = await søk("ås"); XCTAssertEqual(r, [2])
        r = await søk("as"); XCTAssertEqual(r, [], "as er ikke ås")
        r = await søk("betales annet"); XCTAssertEqual(r, [], "alle ordene må finnes")
        r = await søk("emne:fristen"); XCTAssertEqual(r, [])
        r = await søk("- \" * ("); XCTAssertEqual(r, [], "rare tegn gir ingen feil")
        r = await søk("e"); XCTAssertEqual(r, [2, 1], "nyeste først")
    }
    func testKopierDelerTekstOgFølgerMappene() async {
        let inn = epost(1, mid: "<a@t.no>"), ark = epost(50, mid: "<a@t.no>", mappe: alt)
        await legg(inn, "hemmelig ord")
        await legg(ark, rolle: "archive")
        var r = await søk("hemmelig"); XCTAssertEqual(Set(r), [1, 50])
        var antall = await indeks.antall(); XCTAssertEqual(antall.alle, 1)
        await indeks.fjern(konto: gmail, mappe: "INBOX", uider: [1])   // arkivert
        r = await søk("hemmelig"); XCTAssertEqual(r, [50])
        r = await søk("hemmelig", .init(kontoer: [gmail], roller: ["inbox"])); XCTAssertEqual(r, [])
        await indeks.fjern(konto: gmail, mappe: alt, uider: [50])      // slettet
        r = await søk("hemmelig"); XCTAssertEqual(r, [])
        antall = await indeks.antall(); XCTAssertEqual(antall.alle, 0)
    }
    func testLestOgFestet() async {
        await legg(epost(1, mid: "<a@t.no>"))
        await indeks.settFlagg(konto: gmail, mappe: "INBOX", [(1, true, true)])
        let t = await indeks.søk(MailSearchQuery("hei"), i: alle, høyst: 10)
        XCTAssertEqual(t.map(\.isSeen), [true]); XCTAssertEqual(t.map(\.isFlagged), [true])
        let r = await søk("hei", .init(kontoer: [gmail], bareUlest: true)); XCTAssertEqual(r, [])
    }
    func testEgetNavnPåAdressen() async {
        await legg(epost(1, mid: "<a@t.no>"))
        let r = await indeks.søk(MailSearchQuery("tante"), i: alle, egneNavn: ["tante": ["kari@test.no"]], høyst: 10)
        XCTAssertEqual(r.map(\.uid), [1])
    }
    func testKontoenFjernes() async {
        await legg(epost(1, mid: "<a@t.no>"), "felles"); await legg(epost(2, mid: "<b@t.no>", konto: jobb), "felles")
        await indeks.behold(kontoer: [gmail])
        let r = await søk("felles"); XCTAssertEqual(r, [1])
        let fil = try! Data(contentsOf: mappe.appendingPathComponent("epost.sqlite"))
        XCTAssertNil(fil.range(of: Data(jobb.uuidString.utf8)), "ingenting igjen i fila")
    }
    func testNyeUIDerFraServeren() async {
        _ = await indeks.klargjør(konto: gmail, mappe: "INBOX", gyldighet: 1)
        await legg(epost(1, mid: "<a@t.no>"))
        _ = await indeks.klargjør(konto: gmail, mappe: "INBOX", gyldighet: 1)
        var r = await søk("hei"); XCTAssertEqual(r, [1])
        _ = await indeks.klargjør(konto: gmail, mappe: "INBOX", gyldighet: 2)
        r = await søk("hei"); XCTAssertEqual(r, [])
    }
    func testManglerTekstOgPrøverIkkeOmIgjen() async {
        await legg(epost(1, mid: "<a@t.no>", dato: 10)); await legg(epost(2, mid: "<b@t.no>", dato: 20)); await legg(epost(3, mid: "<c@t.no>", dato: 30), "har")
        var m = await indeks.manglerTekst(konto: gmail, høyst: 10).map(\.uid); XCTAssertEqual(m, [2, 1])
        await indeks.settTekst([(epost(2, mid: "<b@t.no>", dato: 20), nil)])
        m = await indeks.manglerTekst(konto: gmail, høyst: 10).map(\.uid); XCTAssertEqual(m, [1])
    }
    func testAvbrudd() async {
        await legg(epost(1, mid: "<a@t.no>"))
        let a = Epostindeks.Avbrudd(); a.sett()
        let r = await indeks.søk(MailSearchQuery("hei"), i: alle, høyst: 10, avbrudd: a); XCTAssertTrue(r.isEmpty)
        let etter = await søk("hei"); XCTAssertEqual(etter, [1], "et avbrutt søk ødelegger ikke det neste")
    }
    func testØdelagtFilByggesPåNytt() async {
        try! FileManager.default.createDirectory(at: mappe, withIntermediateDirectories: true)
        try! Data(repeating: 7, count: 9000).write(to: mappe.appendingPathComponent("epost.sqlite"))
        await legg(epost(1, mid: "<a@t.no>"))
        let r = await søk("hei"); XCTAssertEqual(r, [1])
    }
    func testDenGamleIndeksenFlyttesOver() async throws {
        struct P: Encodable { var item: MailItem; var role: String }
        struct F: Encodable { var built = Date(); var entries: [P] }
        struct T: Encodable { var d = 1.0; var t: String }
        try FileManager.default.createDirectory(at: mappe, withIntermediateDirectories: true)
        try JSONEncoder().encode(F(entries: [P(item: epost(1, mid: "<A@t.no>"), role: "inbox")])).write(to: mappe.appendingPathComponent("brev-sokeindeks.json"))
        try JSONEncoder().encode(["m:<A@t.no>": T(t: "gammel tekst")]).write(to: mappe.appendingPathComponent("brev-tekstindeks.json"))
        await indeks.flyttGamle(fra: mappe)
        let r = await søk("gammel"); XCTAssertEqual(r, [1])
        XCTAssertFalse(FileManager.default.fileExists(atPath: mappe.appendingPathComponent("brev-tekstindeks.json").path))
    }

    /// Måler plass og tid med 10 000 oppdiktede e-poster, mot den gamle måten (JSON i minnet). Skrives i byggeloggen.
    func testMål() async throws {
        let stavelser = "ka ri nor man fak tu ra strøm møte tog plan bå øst sen læ re kon fe ran se bud sjett sty ret der bil ag kvit te ring ta le søk uke dag tid sak frem ung bygg vei".split(separator: " ")
        var g = SystemRandomNumberGenerator()
        let ordliste = (0..<20_000).map { _ in (0..<Int.random(in: 1...4, using: &g)).map { _ in String(stavelser.randomElement(using: &g)!) }.joined() }
        func ord(_ n: Int) -> String { (0..<n).map { _ in ordliste[Int(pow(Double.random(in: 0..<1, using: &g), 3) * 20_000)] }.joined(separator: " ") }
        let antall = 10_000
        var poster: [MailItem] = [], tekster: [String] = []
        for i in 1...antall {
            poster.append(epost(UInt32(i), ord(6), fra: "\(ord(2)) <a\(i % 900)@test.no>", mid: "<m\(i)@test.no>", mappe: alt, dato: Double(i) * 1000))
            tekster.append(ord(i % 10 == 0 ? 1500 : 250))
        }
        var t = Date()
        for s in stride(from: 0, to: antall, by: 200) {
            await indeks.leggTil(poster[s..<s + 200].map { .init(item: $0, rolle: "archive") })
            await indeks.settTekst((s..<s + 200).map { (poster[$0], tekster[$0]) })
        }
        let bygg = Date().timeIntervalSince(t)
        var ny: [Double] = []
        for q in ["fak", "faktura", ordliste[15], ordliste[19_000], "finnesikkenoesteds", "møte strøm"] {
            t = Date(); _ = await søk(q); ny.append(Date().timeIntervalSince(t) * 1000)
        }
        // Den gamle: les og dekod filene (første søk), og gå gjennom alt for hvert tastetrykk
        let hoder = try JSONEncoder().encode(poster), tekst = try JSONEncoder().encode(tekster)
        t = Date()
        _ = try JSONDecoder().decode([MailItem].self, from: hoder); let tt = try JSONDecoder().decode([String].self, from: tekst)
        let åpne = Date().timeIntervalSince(t) * 1000
        t = Date(); _ = zip(poster, tt).filter { $0.0.subject.lowercased().contains("faktura") || $0.1.contains("faktura") }.count
        let gammel = Date().timeIntervalSince(t) * 1000
        let mb = Double(indeks.byte) / 1e6, tekstMB = Double(tekst.count) / 1e6
        print("MÅLT-SØK \(antall) e-poster (\(Int(tekstMB)) MB tekst): indeks \(Int(mb)) MB, bygget på \(Int(bygg)) s, søk ms \(ny.map { Int($0.rounded()) }); gammel: første søk \(Int(åpne)) ms, så \(Int(gammel)) ms per tastetrykk")
        XCTAssertLessThan(ny.max()!, 1000)
    }
}

/// Søketjenesten på Visning. Svaret er det den ekte tjenesten (epostkopi) ga på oppdiktet e-post 22.12.2026.
final class VisningSokTester: XCTestCase {
    private let på = VisningSok.Oppsett(på: true, adresse: "https://visning.prove1234.ts.net", nøkkel: "hemmelig")
    private let svar = """
    {"treff": [{"messageId": "prove-60@example.com", "konto": "sparhell", "dato": 1705184000, "fra": "Kari Prøve <kari@example.com>", "emne": "Faktura for strøm", "utdrag": "Hei", "vedlegg": ["regning.pdf"], "steder": [{"konto": "sparhell", "mapper": ["INBOX"], "iPostkassen": true}]},
     {"messageId": null, "steder": [{"iPostkassen": true}]}, {"messageId": "slettet@example.com", "steder": [{"iPostkassen": false}]}], "neste": null, "ms": 1}
    """
    private func kilde(_ o: VisningSok.Oppsett?) -> VisningSok { VisningSok(nett: .shared, oppsett: { o }) }

    func testSpørringOgSvar() async throws {
        let s = svar
        FalsktNett.sett { _ in (200, s) }
        let t = try await kilde(på).søk(MailSearchQuery("lynving \"for strøm\" fra:kari+liste@test.no"), kontoer: [], høyst: 250)
        XCTAssertEqual(t, [EksterntTreff(messageID: "prove-60@example.com", mapper: ["INBOX"])], "uten Message-ID og slettet i postkassen vises ikke")
        let u = try XCTUnwrap(FalsktNett.kall.first?.url.absoluteString)
        XCTAssertEqual(u, "https://visning.prove1234.ts.net/sok?q=lynving%20%22for%20str%C3%B8m%22%20fra:kari%2Bliste@test.no&maks=200")
    }
    func testAvSpørAldri() async {
        FalsktNett.sett { _ in (200, "{\"treff\":[]}") }
        var av = på; av.på = false
        var åpen = på; åpen.adresse = "http://visning.prove1234.ts.net"
        for o in [nil, av, åpen] {
            let t = try? await kilde(o).søk(MailSearchQuery("hei"), kontoer: [], høyst: 10); XCTAssertNil(t)
        }
        XCTAssertTrue(FalsktNett.kall.isEmpty)
    }
    func testGirOppRasktOgTarPause() async {
        FalsktNett.sett { _ in Thread.sleep(forTimeInterval: 2); return (200, "{\"treff\":[]}") }
        let k = kilde(på), start = Date()
        var t = try? await k.søk(MailSearchQuery("hei"), kontoer: [], høyst: 10); XCTAssertNil(t)
        XCTAssertLessThan(Date().timeIntervalSince(start), 1.5)
        t = try? await k.søk(MailSearchQuery("hei"), kontoer: [], høyst: 10); XCTAssertNil(t)
        XCTAssertEqual(FalsktNett.kall.count, 1, "ikke spurt på nytt før det har gått et minutt")
    }

    /// Nøkkelen og søkeordene skal bare kunne gå til en maskin i Tailscale-nettet, kryptert
    func testBareAdresserITailscale() {
        for a in ["https://visning.prove1234.ts.net", "https://pi-4.yak-bebop.ts.net:8443"] { XCTAssertNotNil(VisningSok.godkjent(a), a) }
        for a in ["http://visning.prove1234.ts.net", "https://visning.no", "https://ts.net", "https://a.ts.net", "https://evil.com/visning.prove1234.ts.net",
                  "https://visning.prove1234.ts.net@evil.com", "https://meg:pass@visning.prove1234.ts.net", "https://visning.prove1234.ts.net.evil.com",
                  "https://visning.prove1234.ts.net/sti", "https://visning.prove1234.ts.net?a=b", "https://evil.com#.a.ts.net", "https://evil.com\\.a.ts.net",
                  "https://127.0.0.1", "http://localhost:8765", "https://visning.prove1234.ts.net\n", " https://visning.prove1234.ts.net", "brev://visning.prove1234.ts.net", ""] {
            XCTAssertNil(VisningSok.godkjent(a), a)
            XCTAssertNil(VisningSok.Oppsett(på: true, adresse: a, nøkkel: "x").url, a)
        }
    }
    func testKoden() {
        let n = String(repeating: "aZ_-", count: 10)
        func kode(_ a: String, _ n: String, _ v: Int = 1) -> String { "{\"epostkopi\":\(v),\"adresse\":\"\(a)\",\"nokkel\":\"\(n)\"}" }
        let god = "https://visning.prove1234.ts.net"
        XCTAssertEqual(VisningSok.tolkKode(kode(god, n)), .init(på: true, adresse: god, nøkkel: n))
        for k in [kode("https://evil.com", n), kode("http://visning.prove1234.ts.net", n), kode(god, "kort"), kode(god, n + "\\n"), kode(god, n, 2), "", "hei", god,
                  "{\"epostkopi\":1}", String(kode(god, n).dropLast(3)), kode(god, String(repeating: "a", count: 5000))] { XCTAssertNil(VisningSok.tolkKode(k), k) }
    }
    func testStatusenTilInnstillinger() async {
        FalsktNett.sett { k in XCTAssertEqual(k.sti, "/helse"); return (200, "{\"ok\":true,\"antall\":5,\"skal\":9,\"sist\":null}") }
        var k = await kilde(på).sjekk(); XCTAssertEqual(k, .koblet(klare: 5, alle: 9))
        FalsktNett.sett { _ in (503, "{}") }; k = await kilde(på).sjekk(); XCTAssertEqual(k, .lagerIndeks)
        FalsktNett.sett { _ in (401, "{}") }; k = await kilde(på).sjekk(); XCTAssertEqual(k, .feilNøkkel)
        FalsktNett.utenNett(); k = await kilde(på).sjekk(); XCTAssertEqual(k, .ingen)
        var av = på; av.på = false
        k = await kilde(av).sjekk(); XCTAssertNil(k)
        k = await kilde(nil).sjekk(); XCTAssertNil(k)
    }
    func testKontaktenApnesNaarTorTrykkerISokefeltet() async throws {
        let k = kilde(på)
        FalsktNett.utenNett()
        await k.varm()
        FalsktNett.sett { _ in (200, "{\"treff\":[]}") }
        let t = try? await k.søk(MailSearchQuery("hei"), kontoer: [], høyst: 10)
        XCTAssertNil(t); XCTAssertTrue(FalsktNett.kall.isEmpty, "PC-en er av: søket spør den ikke")
        await k.glem()
        let u = try await k.søk(MailSearchQuery("hei"), kontoer: [], høyst: 10); XCTAssertEqual(u, [])
    }
    func testTreffSomManglerIIndeksen() {
        let treff = (1...80).map { EksterntTreff(messageID: "T\($0)@t.no", mapper: ["Arkiv/Møter"]) }
        let m = EksterntTreff.mangler(treff, funnet: [epost(1, mid: "<t1@t.no>"), epost(3, mid: "<t3@t.no>")])
        XCTAssertEqual(m.prefix(2).map(\.messageID), ["T2@t.no", "T4@t.no"], "nyeste først, uten dem telefonen alt har")
        XCTAssertEqual(m.count, 60)
    }
    /// Hele veien: ordet står bare i et vedlegg (indeksen på enheten har det ikke), og søket viser e-posten likevel.
    /// Er PC-en av, gir det samme søket det samme som før
    @MainActor func testVedleggstreffBlirEnRad() async throws {
        let konto = Account.gmail()
        let lager = AccountStore()
        lager.upsert(konto)
        let foer = Søkekilder.ekstra
        defer { lager.delete(konto); Søkekilder.ekstra = foer }
        let e = epost(7, "Gammel kontrakt", mid: "<vedlegg@t.no>", konto: konto.id, mappe: alt)
        await Epostindeks.delt.leggTil([.init(item: e, rolle: "archive")])
        let s = MailStore(accounts: lager, settings: SettingsStore())
        Søkekilder.ekstra = [kilde(på)]
        FalsktNett.utenNett()
        await s.search("lynvingen", scope: .all)
        XCTAssertEqual(s.searchResults.map(\.id), [], "PC-en er av")
        Søkekilder.ekstra = [kilde(på)]
        FalsktNett.sett { k in
            guard k.url.host == "visning.prove1234.ts.net" else { throw URLError(.notConnectedToInternet) }
            return (200, "{\"treff\":[{\"messageId\":\"vedlegg@t.no\",\"steder\":[{\"konto\":\"gmail\",\"mapper\":[],\"iPostkassen\":true}]}]}")
        }
        await s.search("lynvingen", scope: .all, force: true)
        XCTAssertEqual(s.searchResults.map(\.id), [e.id])
        XCTAssertEqual(s.item(e.id)?.folder, alt, "raden kan åpnes: riktig konto, mappe og UID")
        await Epostindeks.delt.fjern(konto: konto.id, mappe: alt, uider: [7])
    }
}

final class NettoppArkivertTester: XCTestCase {
    /// Innboks-kopien er arkivert, men står i indeksen til neste oppdatering: da skal arkivkopien vises, ikke ingenting
    func testArkivkopienVisesNårInnboksraderErBorte() {
        let inn = epost(1, mid: "<a@t.no>"), ark = epost(50, mid: "<a@t.no>", mappe: alt)
        let borte: Set<String> = [inn.id]
        XCTAssertEqual(Søketreff.slåSammen(vist: [], nye: [inn, ark].filter { !borte.contains($0.id) }, kontoer: kontoer).map(\.id), [ark.id])
    }
}

/// «Slett» på en åpen e-post tar hele samtalen, og «Angre» henter alle tilbake (Tor 22.12.2026)
@MainActor
final class SlettSamtaleTester: XCTestCase {
    private let ko = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    private func lager(_ innboks: [MailItem]) throws -> MailStore {
        PendingAction.saveAll([])
        let mappe = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        for m in [mappe, ko] {
            try FileManager.default.createDirectory(at: m, withIntermediateDirectories: true)
            try JSONEncoder().encode(innboks).write(to: m.appendingPathComponent("brev-epostliste-innboks.json"))
        }
        return MailStore(accounts: AccountStore(), settings: SettingsStore())
    }

    func testHeleSamtalenSlettesOgKommerTilbakeUtenNett() async throws {
        FalsktNett.utenNett()
        let a = epost(1, "Hei", mid: "<a@test.no>"), b = epost(2, "Sv: Hei", mid: "<b@test.no>"), annen = epost(3, "Noe annet", mid: "<c@test.no>")
        let eldre = epost(4, "Hei", mid: "<d@test.no>")   // bare hentet til leseren
        let s = try lager([a, b, annen])
        XCTAssertEqual(Set(s.items.map(\.id)), [a.id, b.id, annen.id])
        s.samtaleTillegg = [eldre]
        for m in [a, b, eldre] { await s.trash(m) }
        XCTAssertEqual(s.items.map(\.id), [annen.id])
        XCTAssertEqual(Set(s.pendingActions.map(\.itemID)), [a.id, b.id, eldre.id], "ingen hoppes over")
        XCTAssertTrue(s.pendingActions.allSatisfy { $0.kind == .trash && !$0.isReady }, "til papirkurven, etter angrefristen")
        XCTAssertEqual(PendingAction.loadAll().count, 3, "overlever at appen lukkes")
        s.undoRemoval()
        XCTAssertEqual(Set(s.items.map(\.id)), [a.id, b.id, annen.id])
        XCTAssertEqual(s.samtaleTillegg.map(\.id), [eldre.id])
        XCTAssertTrue(s.pendingActions.isEmpty); XCTAssertTrue(PendingAction.loadAll().isEmpty)
    }

    func testBareSammeMappeOgIkkeEgneSvarIAlleEposter() {
        let foer = MailItem.egneAdresser
        MailItem.egneAdresser = ["meg@gmail.test"]
        defer { MailItem.egneAdresser = foer }
        let inn = epost(1), svar = epost(2, fra: "Meg <meg@gmail.test>", mappe: "Sent"), ark = epost(3, mappe: alt), ark2 = epost(4, mappe: alt)
        let mitt = epost(5, fra: "Meg <meg@gmail.test>", mappe: alt)
        XCTAssertEqual(MailStore.slettesSammen(inn, [inn, svar, ark]).map(\.id), [inn.id])
        XCTAssertEqual(MailStore.slettesSammen(ark, [ark, ark2, mitt, inn]).map(\.id), [ark.id, ark2.id])
        XCTAssertEqual(MailStore.slettesSammen(mitt, [mitt, ark]).map(\.id), [mitt.id, ark.id])
        XCTAssertEqual(MailStore.slettesSammen(inn, []).map(\.id), [inn.id])
    }
}

/// Avbrutt henting er ikke en feil, men en avbrutt lagring sies fra om (Tor 22.12.2026)
@MainActor
final class AvbruddTester: XCTestCase {
    func testAvbrudd() {
        XCTAssertTrue(KalenderFeil.avbrutt(CancellationError()))
        XCTAssertTrue(KalenderFeil.avbrutt(URLError(.cancelled)))
        XCTAssertTrue(KalenderFeil.avbrutt(NSError(domain: NSURLErrorDomain, code: NSURLErrorCancelled)))
        XCTAssertFalse(KalenderFeil.avbrutt(URLError(.timedOut)))
        XCTAssertFalse(KalenderFeil.avbrutt(MailError.tidsavbrudd))
        XCTAssertEqual(MailStore.describe(URLError(.cancelled)), "Avbrutt.")
        XCTAssertEqual(MailStore.describe(CancellationError()), "Avbrutt.")
    }
}
