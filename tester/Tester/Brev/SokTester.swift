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
    func testNorskeTegn() throws {
        // Samme tabell som testene av tjenesten på PC-en: de to skal aldri være uenige om en bokstav (S10)
        let fil = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../epostkopi/tester/tegn.json").standardizedFileURL
        let tabell = try JSONDecoder().decode([[String]].self, from: Data(contentsOf: fil))
        XCTAssertGreaterThan(tabell.count, 5)
        for t in tabell { XCTAssertEqual(Søketekst.normaliser(t[0]), t[1]) }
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
    private func dag(_ å: Int, _ m: Int, _ d: Int) -> Date { CalendarMath.cal.date(from: DateComponents(year: å, month: m, day: d))! }

    func testOperatorene() {
        let q = MailSearchQuery("faktura -kladd -\"to ord\" -fra:ola@test.no har:vedlegg etter:1.12.2026 før:2026-12-24 vedlegg:kontrakt e-post - ")
        XCTAssertEqual(q.words, ["faktura", "e-post", "-"])
        XCTAssertEqual(q.uten, [.init(felt: nil, tekst: "kladd"), .init(felt: nil, tekst: "to ord", frase: true), .init(felt: .fra, tekst: "ola@test.no")])
        XCTAssertTrue(q.harVedlegg); XCTAssertEqual(q.filnavn, ["kontrakt"])
        XCTAssertEqual(q.etter, dag(2026, 12, 1)); XCTAssertEqual(q.før, dag(2026, 12, 24))
        XCTAssertTrue(MailSearchQuery("har:").isEmpty); XCTAssertTrue(MailSearchQuery("etter:1").isEmpty, "ikke skrevet ferdig")
        XCTAssertFalse(MailSearchQuery("-ord").isEmpty); XCTAssertFalse(MailSearchQuery("-ord").harTekst)
    }
    func testDatoer() {
        let nå = dag(2026, 12, 23)
        XCTAssertEqual(MailSearchQuery.dato("3.2", nå: nå), dag(2026, 2, 3)); XCTAssertEqual(MailSearchQuery.dato("03.02.25", nå: nå), dag(2025, 2, 3))
        XCTAssertEqual(MailSearchQuery.dato("2025", nå: nå), dag(2025, 1, 1)); XCTAssertEqual(MailSearchQuery.dato("2025-07", nå: nå), dag(2025, 7, 1))
        for tull in ["", "31.2.2026", "13", "1.13", "i går", "1.2.3.4", "."] { XCTAssertNil(MailSearchQuery.dato(tull, nå: nå), tull) }
    }
    func testSpråkeneTilServerne() {
        XCTAssertEqual(MailSearchQuery("tog -buss fra:a@t.no fra:b@t.no har:vedlegg vedlegg:plan").gmail,
                       "tog {from:\"a@t.no\" from:\"b@t.no\"} filename:\"plan\" has:attachment -\"buss\"")
        let q = MailSearchQuery("tog -buss -til:ola"), d = MailSearchQuery("etter:2.1.1970")
        XCTAssertEqual(q.norsk, "tog"); XCTAssertEqual(q.norskUten, "buss til:ola")
        XCTAssertEqual(d.gmail, "after:\(Int(dag(1970, 1, 2).timeIntervalSince1970) - 1)")
        // IMAP finner deler av ord: «-buss» sendes ikke dit, men siles etterpå
        XCTAssertEqual(MailSearchQuery("tog -buss fra:a fra:b").criteria.count, 2)
    }
    func testAvgrensninger() {
        MailSearchQuery.glemSøkefelt()
        let e = epost(901, "Faktura for tog", dato: dag(2026, 12, 5).timeIntervalSince1970, vedlegg: "Kontrakt.pdf"), uten = epost(902, "Faktura for tog")
        func treff(_ t: String) -> [UInt32] { [e, uten].filter { MailSearchQuery(t).matches($0) }.map(\.uid) }
        XCTAssertEqual(treff("faktura"), [901, 902]); XCTAssertEqual(treff("faktura har:vedlegg"), [901]); XCTAssertEqual(treff("vedlegg:kont"), [901])
        XCTAssertEqual(treff("faktura -tog"), []); XCTAssertEqual(treff("faktura -og"), [901, 902], "bare starten av ord")
        XCTAssertEqual(treff("etter:5.12.2026"), [901]); XCTAssertEqual(treff("før:5.12.2026"), [902])
        XCTAssertEqual(treff("fra:kari@test.no fra:ola@test.no"), [901, 902], "to bobler: en av dem"); XCTAssertEqual(treff("tog -fra:kari@test.no"), [])
        XCTAssertFalse(MailSearchQuery("tog -hemmelig").matches(e, tekst: "dette er hemmelig"))
    }
    func testEgneMapper() {
        let egne = MailService.egne(av: ["INBOX", "INBOX.Arkiv", "INBOX.Prosjekt", "INBOX.Trash", "INBOX.Trash.Gammelt", "Spam", "S&APg-ppelpost", "Møter/2026"],
                                    spesial: [.archive: "INBOX.Arkiv", .trash: "INBOX.Trash"])
        XCTAssertEqual(egne, ["INBOX.Prosjekt", "Møter/2026"])
    }
    func testNyligeSøkOgBobler() {
        let token = "fra:kari.prove@test.no"
        SokeBobler.husk(navn: "Kari Prøve", for: token)
        XCTAssertEqual(SokeBobler.lesbart(token + " budsjett").tekst, "Kari Prøve budsjett")
        XCTAssertEqual(SokeBobler.lesbart("bare ord").tekst, "bare ord")
        XCTAssertEqual(SokeBobler.del(SokeBobler.ferdig(token)).bobler.count, 1, "blir en boble igjen"); XCTAssertEqual(SokeBobler.ferdig("møte"), "møte")
        SokeBobler.lagreNavn(for: [token]); XCTAssertEqual((UserDefaults.standard.dictionary(forKey: "brev.sokenavn") as? [String: String])?[token], "Kari Prøve")
        SokeBobler.lagreNavn(for: []); XCTAssertEqual(UserDefaults.standard.dictionary(forKey: "brev.sokenavn")?.count, 0)
    }
    func testForslagene() {
        let folk: (String) -> [(name: String, address: String)] = { $0.hasPrefix("kar") ? [("Kari", "kari@test.no")] : [] }
        let tomt = Søkeforslag.grupper("", nylige: ["strøm", "fra:ola@test.no"], personer: folk)
        XCTAssertEqual(tomt.map(\.tittel), ["Nylige søk"]); XCTAssertTrue(tomt[0].kanTømmes)
        XCTAssertEqual(tomt[0].rader.map(\.lagret), ["strøm", "fra:ola@test.no"]); XCTAssertEqual(tomt[0].rader[1].tekst, "fra:ola@test.no ")
        let g = Søkeforslag.grupper("kar", nylige: ["karneval", "makar"], personer: folk)
        XCTAssertEqual(g.map(\.tittel), ["Kontakter", "Nylige søk", "Søk etter"]); XCTAssertEqual(g[0].rader[0].tekst, "fra:kari@test.no ")
        XCTAssertEqual(g[1].rader.map(\.lagret), ["karneval"]); XCTAssertEqual(g[2].rader.count, 4, "ingen nye rader (V6)")
        XCTAssertEqual(Søkeforslag.grupper("faktura kar", bobler: "fra:ola@test.no ", nylige: [], personer: { _ in [("Kari", "kari@test.no")] }).map(\.tittel), ["Kontakter"])
        XCTAssertEqual(Søkeforslag.erstattSisteOrd(i: "faktura kar", med: "fra:kari@test.no "), "fra:kari@test.no faktura", "først, ellers blir den ikke en boble")
        XCTAssertEqual(Søkeforslag.erstattSisteOrd(i: "leder ", med: "fra:leder@test.no "), "fra:leder@test.no ", "tastaturet la på et mellomrom")
        XCTAssertEqual(Søkeforslag.erstattSisteOrd(i: "fra:ola@test.no tog kar", med: "fra:kari@test.no "), "fra:ola@test.no fra:kari@test.no tog")
        XCTAssertEqual(SokeBobler.del("fra:ola@test.no fra:kari@test.no tog").bobler.count, 2)
    }
    func testStatus() {
        XCTAssertNil(Søkestatus().kort); XCTAssertNil(Søkestatus().forklaring)
        XCTAssertEqual(Søkestatus(uten: ["e-postkopien"]).kort, "uten e-postkopien"); XCTAssertEqual(Søkestatus(uten: ["Gmail", "e-postkopien"]).kort, "uten 2 kilder")
        XCTAssertEqual(Søkestatus(uten: ["Gmail"], bareEnheten: true).kort, "bare fra Mac-en")
        XCTAssertEqual(Søkestatus(uten: ["Gmail"], bareEnheten: true, indeksMangler: true).kort, "bare deler av e-posten")
        func pc(_ kontoer: [String] = [], vedlegg: Bool = false, bare: Bool = false) -> String? {
            Søkestatus.av(kontoer: kontoer, kilder: ["e-postkopien"], iVedlegg: vedlegg, bareEnheten: bare, indeksMangler: false).kort
        }
        XCTAssertNil(pc(), "PC-en sover ofte: det maser ikke"); XCTAssertEqual(pc(vedlegg: true), "uten e-postkopien")
        XCTAssertEqual(pc(["Gmail"]), "uten Gmail"); XCTAssertEqual(pc(["Gmail"], bare: true), "bare fra Mac-en")
        XCTAssertEqual(Søkestatus.antall(250, flere: true, søker: false), "250+ treff"); XCTAssertEqual(Søkestatus.antall(1, flere: false, søker: false), "1 treff")
        XCTAssertEqual(Søkestatus.antall(0, flere: false, søker: true), "Søker")
    }
    func testUtdrag() {
        MailSearchQuery.glemSøkefelt()
        let e = epost(911, "Hei"), v = epost(912, "Hei", vedlegg: "sak.pdf"), n = epost(913, "Hei", vedlegg: "budsjett 2027.pdf")
        let lang = "Hei alle sammen her kommer en lang innledning før vi endelig er framme ved budsjettet for neste år som må vedtas"
        func u(_ i: MailItem, _ t: String?, _ q: String = "budsjett", på: Bool = false, e: EksterntTreff? = nil) -> String? {
            Søkeutdrag.lag(i, MailSearchQuery(q), tekst: t, iVedlegg: på, ekstern: e)
        }
        XCTAssertEqual(u(e, lang), "endelig er framme ved budsjettet for neste år som må vedtas")
        XCTAssertEqual(u(e, lang, "\"for neste\""), "framme ved budsjettet for neste år som må vedtas")
        XCTAssertNil(u(e, lang, "hei"), "står i emnet"); XCTAssertNil(u(e, lang, "fra:kari@test.no")); XCTAssertNil(u(e, nil))
        XCTAssertNil(u(e, "ingen treff"), "midt i ord eller ukjent: den vanlige linja")
        XCTAssertEqual(u(n, nil), "I vedlegg: budsjett 2027.pdf"); XCTAssertEqual(u(v, "ingen treff", på: true), "I vedlegg: sak.pdf"); XCTAssertNil(u(v, "ingen treff"))
        XCTAssertEqual(u(v, nil, e: EksterntTreff(messageID: "x", utdrag: "om budsjettet", iVedlegg: "annet.pdf")), "I vedlegg: annet.pdf")
        XCTAssertEqual(u(v, nil, e: EksterntTreff(messageID: "x", utdrag: "om budsjettet")), "om budsjettet", "eldre utgave av tjenesten")
        var synlig = e; synlig.preview = "Budsjettet er klart"
        XCTAssertNil(u(synlig, lang), "forhåndsvisningen viser det alt")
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
        for t in ["strøm", "strømfaktura", "KARI", "kari@te", "årsopp", "bjø", "øde", "betales fri", "\"innen fristen\"", "fra:kari emne:mai", "til:meg@privat"] {
            let r = await søk(t); XCTAssertTrue(r.contains(1), t)
        }
        var r = await søk("ås"); XCTAssertEqual(r, [2])
        r = await søk("as"); XCTAssertEqual(r, [], "as er ikke ås")
        r = await søk("betales annet"); XCTAssertEqual(r, [], "alle ordene må finnes")
        r = await søk("emne:fristen"); XCTAssertEqual(r, [])
        r = await søk("- \" * ("); XCTAssertEqual(r, [], "rare tegn gir ingen feil")
        r = await søk("k"); XCTAssertEqual(r, [2, 1], "nyeste først")
        r = await søk("faktura"); XCTAssertEqual(r, [], "starten av et ord: strømfaktura finnes ikke på faktura (Tor 23.12.2026)")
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
    func testSider() async {
        // Mange på samme sekund: ingen skal mangle eller komme to ganger der sidene møtes
        await indeks.leggTil((1...57).map { .init(item: epost($0, "Hei \($0)", mid: "<\($0)@t.no>", dato: Double($0 / 10)), rolle: "inbox") })
        var alleTreff: [UInt32] = [], merke: Epostindeks.Merke?, sider = 0
        repeat {
            let s = await indeks.side(MailSearchQuery("hei"), i: alle, høyst: 10, etter: merke)
            alleTreff += s.treff.map(\.uid); merke = s.neste; sider += 1
        } while merke != nil && sider < 20
        XCTAssertEqual(sider, 6); XCTAssertEqual(alleTreff.count, 57); XCTAssertEqual(Set(alleTreff).count, 57)
        XCTAssertEqual(alleTreff.map { $0 / 10 }, alleTreff.map { $0 / 10 }.sorted(by: >), "nyeste først")
    }
    func testOperatoreneIIndeksen() async {
        await legg(epost(1, "Faktura tog", mid: "<1@t.no>", dato: 100, vedlegg: "Kontrakt.pdf"), "om nestlederen")
        await legg(epost(2, "Faktura buss", fra: "Ola <ola@test.no>", mid: "<2@t.no>", dato: 200), "om lederen")
        await legg(epost(3, "Faktura fly", fra: "Per <per@test.no>", mid: "<3@t.no>", dato: 300), "om ingen")
        let uten = await søk("faktura -leder"), frase = await søk("faktura -\"om ingen\""), bare = await søk("-faktura"), begge = await søk("fra:ola@test.no fra:per@test.no")
        XCTAssertEqual(uten, [3, 1]); XCTAssertEqual(frase, [2, 1]); XCTAssertEqual(bare, []); XCTAssertEqual(begge, [3, 2], "to bobler er ELLER")
        let har = await søk("har:vedlegg"), fil = await søk("vedlegg:kontr"), ikkeOla = await søk("faktura -fra:ola@test.no"), navn = await søk("fra:ola fra:kari")
        XCTAssertEqual(har, [1]); XCTAssertEqual(fil, [1]); XCTAssertEqual(ikkeOla, [3, 1]); XCTAssertEqual(navn, [2, 1])
        let før = await søk("faktura før:1.1.1970"), etter = await søk("faktura etter:1.1.1970 fly")
        XCTAssertEqual(før, []); XCTAssertEqual(etter, [3])
    }
    func testSendtHosGmailOgEgneMapper() async {
        let foer = MailItem.egneAdresser; MailItem.egneAdresser = ["meg@gmail.test"]; defer { MailItem.egneAdresser = foer }
        await indeks.leggTil([.init(item: epost(1, fra: "Meg <meg@gmail.test>", til: "kari@test.no", mid: "<1@t.no>", mappe: alt), rolle: "archive"),
                              .init(item: epost(2, mid: "<2@t.no>", mappe: alt), rolle: "archive"),
                              .init(item: epost(3, mid: "<3@t.no>", konto: jobb, mappe: "Prosjekt"), rolle: Epostindeks.egenRolle),
                              .init(item: epost(4, mid: "<4@t.no>", konto: jobb, mappe: "Sendt"), rolle: "sent")])
        let sendt = await søk("hei", .init(kontoer: [gmail, jobb], roller: ["sent"], egne: ["meg@gmail.test"], kladder: false))
        XCTAssertEqual(Set(sendt), [1, 4])
        let innboks = await søk("hei", .init(kontoer: [gmail, jobb], roller: ["inbox", "archive"])), mappe = await søk("hei", .init(kontoer: [jobb], mappe: "Prosjekt"))
        XCTAssertEqual(Set(innboks), [1, 2], "egne mapper er ikke innboks og arkiv"); XCTAssertEqual(mappe, [3])
        // Arkivet blir aldri regnet som en egen mappe
        await indeks.leggTil([.init(item: epost(2, mid: "<2@t.no>", mappe: alt), rolle: Epostindeks.egenRolle)])
        await indeks.beholdEgne(konto: gmail, mapper: []); await indeks.beholdEgne(konto: jobb, mapper: ["Annet"])
        let etter = await søk("hei", .init(kontoer: [gmail, jobb])); XCTAssertEqual(Set(etter), [1, 2, 4], "mappa er slettet på serveren")
    }
    func testFerdig() async {
        var f = await indeks.ferdig(); XCTAssertFalse(f, "tom")
        _ = await indeks.klargjør(konto: gmail, mappe: "INBOX", gyldighet: 1); _ = await indeks.klargjør(konto: gmail, mappe: alt, gyldighet: 1)
        await legg(epost(1, mid: "<1@t.no>"), "tekst")
        f = await indeks.ferdig(); XCTAssertFalse(f, "«Alle e-poster» er ikke gått gjennom")
        await indeks.merkFull(konto: gmail, mappe: alt); f = await indeks.ferdig(); XCTAssertTrue(f)
        await legg(epost(2, mid: "<2@t.no>")); f = await indeks.ferdig(); XCTAssertFalse(f, "teksten mangler")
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
    /// Kan fila ikke åpnes et øyeblikk, blir den liggende (feiljakt 25.12.2026)
    func testUtilgjengeligFilSlettesIkke() async throws {
        await legg(epost(1, mid: "<a@t.no>"))
        let fil = mappe.appendingPathComponent("epost.sqlite")
        indeks = nil
        let fm = FileManager.default
        try fm.setAttributes([.posixPermissions: 0], ofItemAtPath: fil.path)
        indeks = Epostindeks(mappe: mappe)
        var r = await søk("hei"); XCTAssertEqual(r, [], "ikke tilgjengelig nå")
        XCTAssertTrue(fm.fileExists(atPath: fil.path))
        try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: fil.path)
        r = await søk("hei"); XCTAssertEqual(r, [1], "samme indeks prøver igjen")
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
    private func kilde(_ o: VisningSok.Oppsett?, frist: Double = 5) -> VisningSok { VisningSok(nett: .shared, frist: frist, oppsett: { o }) }
    private func prøv(_ k: VisningSok, _ t: String = "hei", iVedlegg: Bool = false, etter: String? = nil) async -> EksternSide? {
        try? await k.søk(MailSearchQuery(t), kontoer: [], høyst: 10, iVedlegg: iVedlegg, etter: etter)
    }

    func testSpørringOgSvar() async throws {
        let s = svar
        FalsktNett.sett { _ in (200, s) }
        let t = try await kilde(på).søk(MailSearchQuery("lynving \"for strøm\" fra:kari+liste@test.no"), kontoer: [], høyst: 250, iVedlegg: true, etter: nil)
        XCTAssertEqual(t.treff, [EksterntTreff(messageID: "prove-60@example.com", mapper: ["INBOX"], utdrag: "Hei")], "uten Message-ID og slettet i postkassen vises ikke")
        let u = try XCTUnwrap(FalsktNett.kall.first?.url.absoluteString)
        XCTAssertEqual(u, "https://visning.prove1234.ts.net/sok?q=lynving%20%22for%20str%C3%B8m%22%20fra:kari%2Bliste@test.no&maks=200&vedlegg=1")
    }
    func testAvSpørAldri() async {
        FalsktNett.sett { _ in (200, "{\"treff\":[]}") }
        var av = på; av.på = false
        var åpen = på; åpen.adresse = "http://visning.prove1234.ts.net"
        for o in [nil, av, åpen] {
            let t = await prøv(kilde(o)); XCTAssertNil(t)
        }
        XCTAssertTrue(FalsktNett.kall.isEmpty)
    }
    /// Et tregt svar er ikke grunn til å slutte å spørre, men når PC-en ikke kan nås, tas det en pause (S8)
    func testPause() async {
        FalsktNett.sett { _ in Thread.sleep(forTimeInterval: 1); return (200, "{\"treff\":[]}") }
        let k = kilde(på, frist: 0.2)
        for _ in 0..<3 { let t = await prøv(k); XCTAssertNil(t) }
        XCTAssertEqual(FalsktNett.kall.count, 2, "to trege på rad: pause")
        await k.nyttForsøk()
        FalsktNett.sett { _ in (503, "{}") }
        for _ in 0..<2 { let t = await prøv(k); XCTAssertNil(t) }
        XCTAssertEqual(FalsktNett.kall.count, 2, "indeksen bygges: spør igjen neste gang")
        FalsktNett.utenNett()
        for _ in 0..<3 { let t = await prøv(k); XCTAssertNil(t) }
        XCTAssertEqual(FalsktNett.kall.count, 1, "PC-en er borte")
        do { _ = try await k.søk(MailSearchQuery("hei"), kontoer: [], høyst: 10, iVedlegg: false, etter: nil); XCTFail("skal ikke se ut som null treff") }
        catch { XCTAssertEqual(error as? VisningSok.Feil, .pause) }
        FalsktNett.sett { _ in (200, "{\"treff\":[]}") }
        await k.nyttForsøk()   // Tor trykker «uten e-postkopien»
        let t = await prøv(k); XCTAssertEqual(t, EksternSide())
    }
    func testNyOgGammelUtgaveAvTjenesten() async throws {
        let q = "strøm -buss har:vedlegg fra:a@t.no fra:b@t.no"
        // Gammel: GET, og én avsender om gangen (den krever ellers begge samtidig). Det den ikke kjenner, står i egne felt
        FalsktNett.sett { k in k.sti == "/helse" ? (200, "{\"ok\":true,\"antall\":5,\"skal\":5}") : (200, "{\"treff\":[],\"neste\":\"7\"}") }
        let gammel = kilde(på)
        await gammel.varm()
        let g = await prøv(gammel, q)
        XCTAssertEqual(g, EksternSide(ufullstendig: true))
        let kall = FalsktNett.kall.dropFirst()
        XCTAssertEqual(kall.map(\.metode), ["GET", "GET"]); XCTAssertEqual(kall.map { $0.sporsmal("q") }, ["strøm fra:a@t.no", "strøm fra:b@t.no"])
        XCTAssertEqual(kall.first?.sporsmal("ikke"), "buss"); XCTAssertEqual(kall.first?.sporsmal("vedlegg"), "0")
        // Ny: ett kall, og søkeordene står ikke i adressen
        FalsktNett.sett { k in
            k.sti == "/helse" ? (200, "{\"ok\":true,\"utgave\":2,\"antall\":5,\"skal\":5}")
                : (200, "{\"treff\":[{\"messageId\":\"x@t.no\",\"utdrag\":\"om strøm\",\"iVedlegg\":\"a.pdf\"}],\"neste\":\"7\",\"ufullstendig\":false}")
        }
        let ny = kilde(på)
        await ny.varm()
        let n = await prøv(ny, q, iVedlegg: true, etter: "9")
        XCTAssertEqual(n, EksternSide(treff: [EksterntTreff(messageID: "x@t.no", utdrag: "om strøm", iVedlegg: "a.pdf")], neste: "7"))
        let k = try XCTUnwrap(FalsktNett.kall.last)
        XCTAssertEqual(k.metode, "POST"); XCTAssertEqual(k.url.absoluteString, "https://visning.prove1234.ts.net/sok"); XCTAssertEqual(FalsktNett.kall.count, 2)
        XCTAssertEqual(k.json as? [String: String], ["q": "strøm fra:a@t.no fra:b@t.no", "ikke": "buss", "har": "1", "maks": "10", "vedlegg": "1", "for": "9"])
    }

    /// Står Tor i én konto, spør Brev kopien bare om den (Tor 23.12.2026). En eldre tjeneste får det ikke i adressen
    func testSporBareOmKontoeneDetSokesI() async throws {
        for (utgave, venter) in [(1, nil), (2, "forening@t.no,meg@t.no")] as [(Int, String?)] {
            FalsktNett.sett { k in k.sti == "/helse" ? (200, "{\"ok\":true,\"utgave\":\(utgave),\"antall\":5,\"skal\":5}") : (200, "{\"treff\":[]}") }
            let k = kilde(på)
            await k.varm()
            _ = try await k.søk(MailSearchQuery("strøm"), kontoer: ["forening@t.no", "meg@t.no"], høyst: 10, iVedlegg: false, etter: nil)
            let kall = try XCTUnwrap(FalsktNett.kall.last)
            XCTAssertFalse(kall.url.absoluteString.contains("t.no"))
            XCTAssertEqual((kall.json as? [String: String])?["kontoer"], venter)
        }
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
        let t = await prøv(k)
        XCTAssertNil(t); XCTAssertTrue(FalsktNett.kall.isEmpty, "PC-en er av: søket spør den ikke")
        await k.glem()
        let u = await prøv(k); XCTAssertEqual(u, EksternSide())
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
        XCTAssertTrue(s.søkestatus.bareEnheten)
        XCTAssertEqual(s.søkestatus.uten.last, "e-postkopien", "ingen svarte, og det sies fra om (S8)")
        XCTAssertTrue(s.recentSearches.isEmpty || !s.recentSearches.contains("lynvingen"), "ikke lagret før Søk er trykket (S14)")
        Søkekilder.ekstra = [kilde(på)]
        FalsktNett.sett { k in
            guard k.url.host == "visning.prove1234.ts.net" else { throw URLError(.notConnectedToInternet) }
            return (200, "{\"treff\":[{\"messageId\":\"vedlegg@t.no\",\"steder\":[{\"konto\":\"gmail\",\"mapper\":[],\"iPostkassen\":true}]}]}")
        }
        await s.search("lynvingen", scope: .all, force: true)
        XCTAssertEqual(s.searchResults.map(\.id), [e.id])
        XCTAssertFalse(s.søkestatus.uten.contains("e-postkopien"))
        XCTAssertEqual(s.item(e.id)?.folder, alt, "raden kan åpnes: riktig konto, mappe og UID")
        await Epostindeks.delt.fjern(konto: konto.id, mappe: alt, uider: [7])
    }
}

/// Treffene hentes i sider når Tor ruller (S9)
@MainActor
final class SøkesiderTester: XCTestCase {
    func testAltKommerISiderUtenHopp() async throws {
        FalsktNett.utenNett()
        let konto = Account.gmail(), lager = AccountStore(), foer = Søkekilder.ekstra
        lager.upsert(konto)
        Søkekilder.ekstra = []
        defer { lager.delete(konto); Søkekilder.ekstra = foer }
        let poster = (1...620).map { epost(UInt32($0), "Sidetest \($0)", mid: "<side\($0)@t.no>", konto: konto.id, mappe: alt, dato: Double($0) * 1000) }
        await Epostindeks.delt.leggTil(poster.map { .init(item: $0, rolle: "archive") })
        let s = MailStore(accounts: lager, settings: SettingsStore())
        // Et nyere søk tar over for et som går
        let første = Task { await s.search("sidetes", scope: .all) }
        await vent("det første søket er i gang") { s.searchedText == "sidetes" }
        await s.search("sidetest", scope: .all)
        await første.value
        XCTAssertEqual(s.searchedText, "sidetest"); XCTAssertFalse(s.isSearching)
        XCTAssertEqual(s.searchResults.count, 250); XCTAssertEqual(s.searchResults.first?.uid, 620); XCTAssertTrue(s.flereTreff)
        XCTAssertEqual(s.søkestatus.uten, [konto.label], "serveren svarte ikke"); XCTAssertTrue(s.søkestatus.bareEnheten)
        let side1 = s.searchResults.map(\.id)
        async let en: Void = s.hentFlere()
        async let to: Void = s.hentFlere()   // to rader kommer til syne samtidig
        _ = await (en, to)
        XCTAssertEqual(s.searchResults.count, 500); XCTAssertEqual(Array(s.searchResults.prefix(250)).map(\.id), side1, "det som sto der, står")
        await s.hentFlere()
        XCTAssertEqual(s.searchResults.map(\.uid), Array((1...620).reversed())); XCTAssertFalse(s.flereTreff)
        await s.hentFlere(); XCTAssertEqual(s.searchResults.count, 620)
        s.clearSearch(); XCTAssertTrue(s.searchResults.isEmpty)
        await Epostindeks.delt.fjern(konto: konto.id, mappe: alt, uider: poster.map(\.uid))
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

/// Det Tor selv har hentet tilbake til innboksen, tar ikke reglene ut igjen (kontroll 26.12.2026). Alt er oppdiktet
@MainActor
final class HentetTilbakeTester: XCTestCase {
    private func butikk(_ uid: UInt32, merker: [Flag] = []) -> MailItem {
        let info = MessageInfo(sequenceNumber: SequenceNumber(1), uid: UID(uid), subject: "Tilbud", from: "Butikken <butikk@test.no>",
                               to: ["meg@privat.test"], date: Date(timeIntervalSince1970: 1_000_000),
                               messageId: MessageID("<b\(uid)@test.no>"), flags: merker, parts: [])
        return MailItem(accountID: gmail, info: info)!
    }
    private func butikkregel() -> MailRule {
        var regel = MailRule()
        regel.name = "Butikker"
        regel.conditions = [RuleCondition(field: .from, op: .contains, value: "butikk@test.no")]
        regel.action = .archive
        return regel
    }
    private func lager() -> (MailStore, SettingsStore) {
        FalsktNett.utenNett()
        let innst = SettingsStore()
        innst.rules = [butikkregel()]
        return (MailStore(accounts: AccountStore(), settings: innst), innst)
    }

    /// Merket følger e-posten på serveren, så den andre enheten også lar den ligge
    func testRegelenTarIkkeEpostMedMerketFraServeren() async {
        let (s, innst) = lager()
        defer { innst.rules = [] }
        let ny = butikk(11), tilbake = butikk(12, merker: [.seen, .custom("$BrevTilInnboks")])
        _ = await s.applyRulesInBackground([ny, tilbake])
        XCTAssertEqual(s.hiddenByRule, [ny.id], "ny e-post arkiveres som før, den som er hentet tilbake blir liggende")
    }

    /// Enheten som flyttet den, husker det selv – også når serveren ikke tar imot egne merker, og etter omstart
    func testHuskesPaaEnhetenOgOverleverOmstart() async {
        let (s, innst) = lager()
        defer { innst.rules = []; UserDefaults.standard.removeObject(forKey: "brev.hentetTilbake") }
        let ny = butikk(21), tilbake = butikk(22)
        s.merkHentetTilbake(tilbake.info.messageId?.description)
        XCTAssertTrue(s.erHentetTilbake(tilbake)); XCTAssertFalse(s.erHentetTilbake(ny))
        let etterOmstart = MailStore(accounts: AccountStore(), settings: innst)
        _ = await etterOmstart.applyRulesInBackground([ny, tilbake])
        XCTAssertEqual(etterOmstart.hiddenByRule, [ny.id])
    }

    /// «Kjør regelen nå» er Tors eget valg og tar også det som er hentet tilbake
    func testKjorNaaTarDenLikevel() async throws {
        let (_, innst) = lager()
        defer { innst.rules = []; PendingAction.saveAll([]) }
        PendingAction.saveAll([])
        let mapper = [FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0],
                      FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]]
        let tilbake = butikk(31, merker: [.custom("$BrevTilInnboks")])
        for m in mapper {
            try FileManager.default.createDirectory(at: m, withIntermediateDirectories: true)
            try JSONEncoder().encode([tilbake]).write(to: m.appendingPathComponent("brev-epostliste-innboks.json"))
        }
        defer { for m in mapper { try? FileManager.default.removeItem(at: m.appendingPathComponent("brev-epostliste-innboks.json")) } }
        let s = MailStore(accounts: AccountStore(), settings: innst)
        XCTAssertEqual(s.items.map(\.id), [tilbake.id])
        let antall = await s.runNow(innst.rules[0])
        XCTAssertEqual(antall, 1)
        XCTAssertEqual(s.pendingActions.map(\.itemID), [tilbake.id], "arkiveres, med angreboble")
        s.undoRemoval()
        XCTAssertEqual(s.items.map(\.id), [tilbake.id])
    }

    /// «Angre» etter «Kjør regelen nå» varer: regelen tar ikke de samme e-postene igjen ved neste oppdatering (slett2-2)
    func testAngreEtterKjorNaaVarerTilNesteOppdatering() async throws {
        FalsktNett.utenNett()
        let innst = SettingsStore()
        innst.rules = []   // regelen lages etterpå: finnes den når appen starter, er e-postene alt tatt ut av lista
        defer { innst.rules = []; PendingAction.saveAll([]); UserDefaults.standard.removeObject(forKey: "brev.hentetTilbake") }
        PendingAction.saveAll([])
        let mapper = [FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0],
                      FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]]
        let a = butikk(41), b = butikk(42)
        for m in mapper {
            try FileManager.default.createDirectory(at: m, withIntermediateDirectories: true)
            try JSONEncoder().encode([a, b]).write(to: m.appendingPathComponent("brev-epostliste-innboks.json"))
        }
        defer { for m in mapper { try? FileManager.default.removeItem(at: m.appendingPathComponent("brev-epostliste-innboks.json")) } }
        let s = MailStore(accounts: AccountStore(), settings: innst)
        innst.rules = [butikkregel()]
        XCTAssertTrue(s.hiddenByRule.isEmpty)
        let antall = await s.runNow(innst.rules[0])
        XCTAssertEqual(antall, 2)
        XCTAssertTrue(s.items.isEmpty)
        XCTAssertEqual(s.undoBubble?.entries.map(\.fraRegel), [true, true], "boblen vet at det var en regel som tok dem")
        s.undoRemoval()
        XCTAssertEqual(Set(s.items.map(\.id)), [a.id, b.id])
        XCTAssertTrue(s.erHentetTilbake(a) && s.erHentetTilbake(b), "huskes som hentet tilbake")
        _ = await s.applyRulesInBackground(s.items)   // det samme som skjer av seg selv etter neste henting
        XCTAssertTrue(s.hiddenByRule.isEmpty, "regelen tar ikke det Tor nettopp angret")
        XCTAssertTrue(s.pendingActions.isEmpty)
        let ny = butikk(43)
        _ = await s.applyRulesInBackground([ny])
        XCTAssertEqual(s.hiddenByRule, [ny.id], "ny e-post fra samme avsender tas som før")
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

/// Hva som hører med i treffene, og kontaktforslagene (Tor 23.12.2026). Alt er oppdiktet
final class SøkeutvalgTester: XCTestCase {
    private var mappe: URL!
    private var indeks: Epostindeks!
    private var egneFør: Set<String> = []
    override func setUp() {
        mappe = FileManager.default.temporaryDirectory.appendingPathComponent("utvalg-\(UUID().uuidString)")
        indeks = Epostindeks(mappe: mappe)
        egneFør = MailItem.egneAdresser
        MailItem.egneAdresser = ["meg@gmail.test", "kasse@lag.test"]
        MailSearchQuery.glemSøkefelt()   // testene bruker de samme id-ene om igjen
    }
    override func tearDown() { indeks = nil; try? FileManager.default.removeItem(at: mappe); MailItem.egneAdresser = egneFør }

    private func svar(_ uid: UInt32, på: String, mid: String) -> MailItem {
        var info = MessageInfo(sequenceNumber: SequenceNumber(1), uid: UID(uid), subject: "Sv: Hei", from: "Meg <meg@gmail.test>", to: ["kari@test.no"],
                               date: Date(timeIntervalSince1970: 2_000_000), messageId: MessageID(mid), flags: [])
        info.inReplyTo = MessageID(på)
        var i = MailItem(accountID: gmail, info: info)!
        i.folder = alt
        return i
    }
    private func mottatt(_ f: [MailItem], slåOpp: [MailItem] = []) async -> [UInt32] {
        await Søkeutvalg.mottatt(f) { ider, _ in slåOpp.filter { i in ider.contains { $0 == Søketreff.messageID(i) } } }.map(\.uid)
    }

    func testSendteErIkkeMedFraInnboksen() async {
        let sendt = epost(1, fra: "Meg <meg@gmail.test>", til: "bilag@regnskap.test", mid: "<s@t.no>", mappe: alt)
        let fått = epost(2, mid: "<f@t.no>", mappe: alt), tilMeg = epost(3, fra: "Meg <meg@gmail.test>", til: "kasse@lag.test", mid: "<m@t.no>", mappe: alt)
        let ut = await mottatt([sendt, fått, tilMeg])
        XCTAssertEqual(ut, [2, 3], "arkivert mottatt og e-post til meg selv er med")
    }
    func testSvaretMittErMedNårSamtalenHarMottattEpost() async {
        let fått = epost(2, mid: "<f@t.no>", mappe: alt), s = svar(5, på: "<f@t.no>", mid: "<s@t.no>")
        let sammen = await mottatt([s, fått]), bareSvaret = await mottatt([s], slåOpp: [fått]), ukjent = await mottatt([s])
        XCTAssertEqual(sammen, [5, 2]); XCTAssertEqual(bareSvaret, [5]); XCTAssertEqual(ukjent, [5], "ikke i indeksen ennå")
        let egen = epost(4, fra: "Meg <meg@gmail.test>", til: "kari@test.no", mid: "<e@t.no>", mappe: alt)
        let påMeg = await mottatt([svar(6, på: "<e@t.no>", mid: "<x@t.no>")], slåOpp: [egen])
        XCTAssertEqual(påMeg, [], "svar på min egen sendte er bare sendt")
    }
    func testOrdSomBareStårIVedlegget() async {
        let bare = epost(1, "Protokoll", mid: "<1@t.no>", mappe: alt, vedlegg: "sak.pdf"), tekst = epost(2, "Protokoll", mid: "<2@t.no>", mappe: alt, vedlegg: "sak.pdf")
        let ny = epost(3, "Protokoll", mid: "<3@t.no>", mappe: alt, vedlegg: "sak.pdf"), navn = epost(4, "Protokoll", mid: "<4@t.no>", mappe: alt, vedlegg: "Olga.pdf")
        let uten = epost(5, "Protokoll", mid: "<5@t.no>", mappe: alt), mottaker = epost(6, "Protokoll", til: "olga@test.no", mid: "<6@t.no>", mappe: alt, vedlegg: "sak.pdf")
        await indeks.leggTil([bare, tekst, ny, navn, uten, mottaker].map { .init(item: $0, rolle: "archive") })
        await indeks.settTekst([(bare, "Protokollutdrag til kjøpet"), (tekst, "Hei Olga")])
        let ut = await Søkeutvalg.riktige([bare, tekst, ny, navn, uten, mottaker], MailSearchQuery("olga"), indeks: indeks)
        XCTAssertEqual(ut.sikre.map(\.uid), [2, 4, 5, 6], "tekst, filnavn, mottaker, og treff uten vedlegg består")
        XCTAssertEqual(ut.usikre.map(\.uid), [3], "teksten må hentes først")
        XCTAssertTrue(MailSearchQuery("olga").matches(ny, tekst: "hei olga"))
    }
    func testUtenOrdSilesOgsåISvarFraServerne() async {
        let har = epost(1, "Tog", mid: "<1@t.no>", mappe: alt), ren = epost(2, "Tog", mid: "<2@t.no>", mappe: alt), ukjent = epost(3, "Tog", mid: "<3@t.no>", mappe: alt)
        await indeks.leggTil([har, ren, ukjent].map { .init(item: $0, rolle: "archive") })
        await indeks.settTekst([(har, "vi tar bussen"), (ren, "vi går, og nattbuss er midt i ordet")])
        let q = MailSearchQuery("tog -buss")
        let g = await Søkeutvalg.riktige([har, ren, ukjent], q, indeks: indeks), i = await Søkeutvalg.riktige([har, ren, ukjent], q, delstreng: [gmail], indeks: indeks)
        XCTAssertEqual(g.sikre.map(\.uid), [2, 3], "Gmail har alt sett etter"); XCTAssertEqual(g.usikre.count, 0)
        XCTAssertEqual(i.sikre.map(\.uid), [2]); XCTAssertEqual(i.usikre.map(\.uid), [3], "teksten må hentes først")
        let bare = await Søkeutvalg.riktige([har, ren], MailSearchQuery("-buss"), delstreng: [gmail], indeks: indeks); XCTAssertEqual(bare.sikre.map(\.uid), [2])
    }
    func testEgetNavnTrefferFraStartenAvOrd() {
        NameBook.set("Prøve Nestleder", for: "odd.navn@lag.test", synk: false); NameBook.set("Leder Prøve", for: "kari.navn@lag.test", synk: false)
        defer { for a in ["odd.navn@lag.test", "kari.navn@lag.test"] { NameBook.set(nil, for: a, synk: false) } }
        XCTAssertEqual(MailSearchQuery("leder").egneNavn, ["leder": ["kari.navn@lag.test"]], "«Nestleder» er ikke «leder», heller ikke i egne navn")
        XCTAssertEqual(MailSearchQuery("prøve").egneNavn["prøve"]?.count, 2)
    }
    /// Teksten er ikke i indeksen: da vet telefonen ikke om ordet som ikke skal være der, står i den
    func testUtelattOrdNårTekstenMangler() async {
        let ren = epost(1, "Tog", mid: "<1@t.no>"), ukjent = epost(2, "Tog", mid: "<2@t.no>"), nyest = epost(3, "Tog", mid: "<3@t.no>")
        await indeks.leggTil([ren, ukjent].map { .init(item: $0, rolle: "inbox") })
        await indeks.settTekst([(ren, "vi går")])
        let u = await indeks.medUtelatte(MailSearchQuery("tog -buss"), [ren, ukjent, nyest])
        XCTAssertEqual(u.har, []); XCTAssertEqual(u.ukjent, [ukjent.id, nyest.id])
    }
    func testBoblenKuttesIkke() {
        XCTAssertEqual(SokeBoble.kort("leder@avdeling.lag.test"), "leder@avdeling"); XCTAssertEqual(SokeBoble.kort("Leder, Laget for alle"), "Leder")
        XCTAssertEqual(SokeBoble.kort("Kari Marie Nordmann Hansen"), "Kari Marie"); XCTAssertEqual(SokeBoble.kort("Kari Nordmann"), "Kari Nordmann")
    }
    func testEgneViserMottakeren() {
        XCTAssertEqual(epost(1, fra: "Meg <meg@gmail.test>", til: "kari@test.no").navnISok, "Til: kari@test.no")
        XCTAssertNil(epost(2).navnISok)
    }
    func testBareSmåEndringerGlir() {
        let r = Radendring(), innboks = (0..<60).map { "i\($0)" }
        XCTAssertFalse(r.skalGli(innboks), "første visning")
        XCTAssertTrue(r.skalGli(Array(innboks.dropFirst()))); XCTAssertTrue(r.skalGli(Array(innboks.dropFirst())), "samme liste tegnet igjen")
        XCTAssertFalse(r.skalGli((0..<60).map { "s\($0)" }), "søket bytter ut lista")
    }

    private func iIndeks(_ t: String) async -> Set<UInt32> { Set(await indeks.søk(MailSearchQuery(t), i: .init(kontoer: [gmail]), høyst: 50).map(\.uid)) }

    func testLederErIkkeNestleder() async {
        let nest = epost(1, "Hei", fra: "Odd Nestleder <nestleder@lag.test>", mid: "<1@t.no>"), leder = epost(2, "Hei", fra: "Laget <leder@lag.test>", mid: "<2@t.no>")
        let omtalt = epost(3, "Hei", fra: "Odd Nestleder <nestleder@lag.test>", mid: "<3@t.no>"), fylke = epost(4, "Møte for fylkeslederne", mid: "<4@t.no>")
        let bøyd = epost(5, "LEDEREN er syk", mid: "<5@t.no>"), styre = epost(6, "Styremøte på Ås", mid: "<6@t.no>")
        let alle = [nest, leder, omtalt, fylke, bøyd, styre]
        await indeks.leggTil(alle.map { .init(item: $0, rolle: "inbox") })
        await indeks.settTekst([(nest, "Mvh Odd, nestleder"), (omtalt, "Spør vår leder om det")])
        let a = await iIndeks("leder"), c = await iIndeks("møte"), d = await iIndeks("Styremøte ås"), e = await iIndeks("\"vår leder\""), f = await iIndeks("nestleder")
        XCTAssertEqual(a, [2, 3, 5]); XCTAssertEqual(c, [4], "«møte» finner ikke «styremøte»")
        XCTAssertEqual(d, [6]); XCTAssertEqual(e, [3]); XCTAssertEqual(f, [1, 3])
        XCTAssertEqual(alle.filter { MailSearchQuery("leder").matches($0) }.map(\.uid), [2, 5], "samme regel i det som er lastet")
        // Vanlige e-postservere finner delstrenger
        let ut = await Søkeutvalg.riktige(alle, MailSearchQuery("leder"), delstreng: [gmail], indeks: indeks)
        XCTAssertTrue(Set(ut.sikre.map(\.uid)) == [2, 3, 5] && !ut.usikre.contains { $0.uid == 1 })
        XCTAssertTrue(Søketekst.starterOrd("@lag", i: "leder@lag.test")); XCTAssertFalse(Søketekst.starterOrd("eder", i: "leder nestleder"))
    }
    func testKontaktboblenErRentAvsenderfilter() async {
        let leder = epost(1, "Hei", fra: "Laget <Leder@lag.test>", mid: "<1@t.no>"), nest = epost(2, "Hei", fra: "Odd <nestleder@lag.test>", mid: "<2@t.no>")
        let nevnt = epost(3, "Hei", fra: "Odd <nestleder@lag.test>", til: "leder@lag.test", mid: "<3@t.no>"), nord = epost(4, "Hei", fra: "Nord <x.leder@lag.test>", mid: "<4@t.no>")
        let alle = [leder, nest, nevnt, nord]
        await indeks.leggTil(alle.map { .init(item: $0, rolle: "inbox") })
        await indeks.settTekst([(leder, "Budsjettet er klart"), (nevnt, "Skriv til leder@lag.test")])
        let q = MailSearchQuery("fra:leder@lag.test ")
        let a = await iIndeks("fra:leder@lag.test "), b = await iIndeks("fra:leder@lag.test budsjettet"), c = await iIndeks("fra:leder@lag.test ferie"), d = await iIndeks("til:leder@lag.test")
        XCTAssertEqual(a, [1]); XCTAssertEqual(b, [1]); XCTAssertEqual(c, []); XCTAssertEqual(d, [3])
        XCTAssertEqual(alle.filter { q.matches($0) }.map(\.uid), [1])
        let ut = await Søkeutvalg.riktige(alle, q, indeks: indeks)
        XCTAssertEqual(ut.sikre.map(\.uid), [1], "også når Gmail svarer med flere")
        XCTAssertEqual(alle.filter { q.tilMottaker.matches($0) }.map(\.uid), [3], "i Sendt er boblen mottakeren")
    }

    // MARK: Kontaktforslag

    private let nå = Date(timeIntervalSince1970: 1_800_000_000)
    private var folk: [Kontaktforslag.Person] {
        func p(_ a: String, _ n: [String], _ fått: Int, _ dager: Double?, _ sendt: Int = 0) -> Kontaktforslag.Person {
            .init(adresse: a, navn: n, fått: fått, sist: dager.map { nå.addingTimeInterval(-$0 * 86400) }, sendt: sendt)
        }
        return [p("fylke@parti.test", ["Fylkeslederne"], 90, 2), p("nestleder@lag.test", ["Odd Nestleder"], 80, 1, 40),
                p("leder.nord@lag.test", ["Leder Klubb Nord"], 25, 1, 20), p("leder@lag.test", ["Leder, Laget", "Henning Hansen"], 40, 1, 50),
                p("henning.hansen@privat.test", ["Festpåmelding - Berg Hansen"], 1, 300), p("noreply@docs.test", ["Henning Hansen (via Dokumenter)"], 60, 1),
                p("henning@gammel.test", ["Henning Moe"], 30, 900), p("kasse@lag.test", ["Leder Meg"], 99, 1)]
    }
    private func forslag(_ s: String) -> [String] {
        Kontaktforslag.velg(s, blant: folk, egne: ["kasse@lag.test"], nå: nå).map(\.address)
    }
    func testLeder() {
        XCTAssertEqual(forslag("leder"), ["leder@lag.test", "leder.nord@lag.test", "nestleder@lag.test", "fylke@parti.test"], "starten av et ord foran midt i ord")
    }
    func testHenning() {
        XCTAssertEqual(forslag("henning"), ["leder@lag.test", "henning@gammel.test", "henning.hansen@privat.test"])
        XCTAssertEqual(Kontaktforslag.velg("henning", blant: folk, nå: nå).first?.name, "Henning Hansen", "navnet som passer, vises")
    }
    func testNyligeSøk() {
        XCTAssertFalse(Kontaktforslag.nyligPasser("leder", "fra:nestleder@lag.test"))
        XCTAssertTrue(Kontaktforslag.nyligPasser("leder", "fra:leder.nord@lag.test"))
    }
    func testAvsendereFraIndeksen() async {
        await indeks.leggTil([epost(1, fra: "Laget <leder@lag.test>", mid: "<1@t.no>", dato: 300), epost(2, fra: "\"Leder, Laget\" <leder@lag.test>", mid: "<2@t.no>", dato: 100),
                              epost(3, fra: "\"Leder, Laget\" <leder@lag.test>", mid: "<3@t.no>", dato: 200)].map { .init(item: $0, rolle: "inbox") })
        let a = await indeks.avsendere()
        XCTAssertEqual(a.count, 1); XCTAssertEqual(a.first?.antall, 3)
        XCTAssertEqual(a.first?.navn, "Leder, Laget", "navnet som er brukt oftest"); XCTAssertEqual(a.first?.sist, Date(timeIntervalSince1970: 300))
    }
}
