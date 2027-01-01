import Foundation
import XCTest
@testable import LokalKIKjerne

/// Motoren mot liksom-tjenesten: brudd, søvn, stopp, venting og synk
@MainActor
final class MotorTester: XCTestCase {
    var mappe: URL!
    override func setUp() async throws {
        mappe = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        LiksomTjeneste.nullstill()
    }
    func lag(_ endre: (inout Motor.Tider) -> Void = { _ in }) -> Motor {
        var t = Motor.Tider(); t.pauser = [0.03, 0.05]; t.nettvakt = false; t.tegning = 0
        endre(&t)
        return Motor(lager: Lager(mappe: mappe), nett: LiksomTjeneste.nett, tider: t, adresse: { LiksomTjeneste.adresse })
    }
    func koblet(_ endre: (inout Motor.Tider) -> Void = { _ in }) async -> Motor { let m = lag(endre); m.start(); await vent("kontakt") { m.koblet }; return m }

    func testSvarStrommesOgLagresPaaPCen() async throws {
        let m = await koblet()
        m.utkast.tekst = "Hei du"
        XCTAssertEqual(m.send(), .sendt); XCTAssertEqual(m.utkast, Utkast())
        await vent("svar") { !m.svarerNoen && m.ferdige == 1 }
        let v = try XCTUnwrap(m.apen?.meldinger.last?.varianter.first)
        XCTAssertEqual(v.tekst, "Hei! Jeg kjører på PC-en din."); XCTAssertEqual(v.tanker, "Brukeren hilser."); XCTAssertEqual(v.status, .ferdig); XCTAssertEqual(v.fart, 41.3)
        XCTAssertEqual(m.apen?.tittel, "Hei du"); XCTAssertEqual(m.svarIDag, 1)
        await vent("lagret") { LiksomTjeneste.lagrede.count == 1 && m.lokale.values.allSatisfy { !$0.skitten } }
        let sendt = try XCTUnwrap(LiksomTjeneste.kall.first { $0.sti == "chat" }?.kropp), k = try XCTUnwrap(JSONSerialization.jsonObject(with: sendt) as? [String: Any])
        XCTAssertEqual(k["modell"] as? String, "gemma-4-12b"); XCTAssertNil(k["bytt"], "ingen bytte når modellen er lastet")
        // Ny start av appen, uten nett: samtalen er der
        m.pause(); LiksomTjeneste.oppsett.feil = .timedOut
        let n = lag(); XCTAssertEqual(n.apen?.meldinger.last?.varianter.first?.tekst, v.tekst)
        await vent("lista") { n.liste.count == 1 }
    }
    func testToSamtalerKanSvareSamtidig() async {
        LiksomTjeneste.oppsett.svar = Array(repeating: "ord ", count: 200); LiksomTjeneste.oppsett.pause = 0.01
        let m = await koblet(); m.utkast.tekst = "første"; XCTAssertEqual(m.send(), .sendt)
        let en = m.valg.samtale
        m.aapne(nil); m.utkast.tekst = "andre"; XCTAssertEqual(m.send(), .sendt)
        let to = m.valg.samtale
        XCTAssertNotEqual(en, to); XCTAssertTrue(m.svarer(en)); XCTAssertTrue(m.svarer(to))
        m.utkast.tekst = "igjen"; XCTAssertEqual(m.send(), .koet, "ett svar om gangen i samme samtale")
        XCTAssertEqual(m.ko[to!]?.count, 1); XCTAssertTrue(m.utkast.tomt)
        m.stopp(to); await vent("den ene stoppet") { !m.svarer(to) }
        XCTAssertTrue(m.svarer(en), "den andre går videre")
        await vent("ferdig") { !m.svarerNoen }
    }
    func testKoenSendesNaarSvaretErFerdigOgHoldesVedStopp() async {
        LiksomTjeneste.oppsett.svar = Array(repeating: "ord ", count: 100); LiksomTjeneste.oppsett.pause = 0.01
        let m = await koblet(); m.utkast.tekst = "første"; m.send()
        m.utkast.tekst = "andre"; XCTAssertEqual(m.send(), .koet)
        await vent("begge svart") { m.ferdige == 2 }
        XCTAssertTrue(m.ko.isEmpty); XCTAssertEqual(m.apen?.meldinger.count, 4)
        m.utkast.tekst = "tredje"; m.send(); m.utkast.tekst = "fjerde"; m.send()
        m.stopp(); await vent("stoppet") { !m.svarerNoen }
        XCTAssertEqual(m.ko[m.apen!.id]?.first?.holdt, true, "stopp skal ikke sende det som venter")
    }
    func testRyddGirModellenBareSammendragetOgDetEtter() {
        var s = Samtale()
        s.meldinger = [Melding(bruker: "GAMMELT"), Melding(svar: "a", navn: "A"), Melding(sammendrag: "KORT", privat: true), Melding(bruker: "nytt")]
        let h = s.historikk(til: s.meldinger.count, modell: "a", serBilder: false)
        XCTAssertEqual(h.count, 1); XCTAssertTrue("\(h)".contains("KORT")); XCTAssertFalse("\(h)".contains("GAMMELT"))
        XCTAssertTrue(s.erPrivat)
    }
    func testStoppLukkerForbindelsen() async {
        LiksomTjeneste.oppsett.svar = Array(repeating: "ord ", count: 500); LiksomTjeneste.oppsett.pause = 0.01
        let m = await koblet(); m.utkast.tekst = "skriv langt"; m.send()
        await vent("noe tekst") { m.apen?.meldinger.last?.varianter.first?.tekst.isEmpty == false }
        m.stopp()
        await vent("stoppet") { !m.svarerNoen }
        XCTAssertEqual(m.apen?.meldinger.last?.varianter.first?.status, .stoppet); XCTAssertEqual(m.ferdige, 0)
        await vent("PC-en fikk vite det") { LiksomTjeneste.avbrutte == 1 }
    }
    func testBruddMidtISvaretBeholderTekstenOgKanProvesIgjen() async {
        LiksomTjeneste.oppsett.bruddEtter = 3
        let m = await koblet(); m.utkast.tekst = "hei"; m.send()
        await vent("brudd") { !m.svarerNoen }
        XCTAssertEqual(m.apen?.meldinger.last?.varianter.first?.status, .feil); XCTAssertEqual(m.apen?.meldinger.last?.varianter.first?.tekst, "Hei! ")
        LiksomTjeneste.oppsett.bruddEtter = nil
        await vent("kontakt igjen") { m.koblet }
        m.svarIgjen()
        await vent("nytt svar") { m.ferdige == 1 }
        XCTAssertEqual(m.apen?.meldinger.count, 2)
    }
    func testEnDodForbindelseOppdages() async {
        LiksomTjeneste.oppsett.stilleEtter = 3
        let m = await koblet { $0.stillhet = 0.3 }; m.utkast.tekst = "hei"; m.send()
        await vent("oppdaget") { !m.svarerNoen }
        XCTAssertEqual(m.apen?.meldinger.last?.varianter.first?.feilkode, "BRUDD")
    }
    func testPCenSoverOgVaakner() async {
        LiksomTjeneste.oppsett.feil = .timedOut
        let m = lag(); m.utkast.tekst = "vent på meg"; m.start()
        await vent("borte") { m.kontakt == .borte(.pcSvarerIkke) }
        XCTAssertEqual(m.send(), .venterPaaKontakt); XCTAssertEqual(m.utkast.tekst, "vent på meg", "teksten blir stående")
        LiksomTjeneste.oppsett.feil = nil
        await vent("sendt av seg selv") { m.ferdige == 1 }
        XCTAssertTrue(m.utkast.tomt)
        LiksomTjeneste.brytStrommer()
        await vent("kontakt igjen") { m.koblet }
    }
    func testVekkingBareNaarPCenErBorte() async {
        LiksomTjeneste.oppsett.feil = .cannotFindHost
        let m = lag { $0.vekk = 0.3 }; m.vekkekall = { LiksomTjeneste.oppsett.feil = nil }; m.start()
        await vent("tailscale") { m.kontakt == .borte(.tailscaleAv) }; XCTAssertFalse(m.kanVekke)
        LiksomTjeneste.oppsett.feil = .timedOut
        await vent("pc") { m.kontakt == .borte(.pcSvarerIkke) }; XCTAssertTrue(m.kanVekke)
        m.vekk(); XCTAssertTrue(m.vekker)
        await vent("våknet") { m.koblet }; XCTAssertEqual(m.vekking, .ingen); XCTAssertFalse(m.kanVekke)
    }
    func testVaaknetIkke() async {
        LiksomTjeneste.oppsett.feil = .timedOut
        let m = lag { $0.vekk = 0.2 }; m.vekkekall = {}; m.start()
        await vent("borte") { m.kanVekke }; m.vekk()
        await vent("gitt opp") { m.vekking == .vaaknetIkke }
    }
    func testUtenModellForeslaasEnOgTekstenVenter() async {
        LiksomTjeneste.nullstill(lastet: [])
        let m = await koblet(); m.utkast.tekst = "hei"
        XCTAssertEqual(m.send(), .trengerModell); XCTAssertTrue(m.trengerModell)
        XCTAssertEqual(m.forslag(bilder: false).first?.id, "gemma-4-12b"); XCTAssertEqual(m.forslag(bilder: true).map(\.id), ["gemma-4-12b"])
        m.lastInnOgSend("gemma-4-12b"); XCTAssertEqual(m.utkast.tekst, "hei"); XCTAssertFalse(m.trengerModell)
        await vent("svar") { m.ferdige == 1 }
    }
    func testBytteSierHvaSomLastesUt() async throws {
        let m = await koblet()
        XCTAssertEqual(m.plan(try XCTUnwrap(m.tilstand?.modell("qwen4-35b"))), .bytt(["gemma-4-12b"]))
        m.lastInn("qwen4-35b")
        await vent("byttet") { m.tilstand?.lastet.map(\.id) == ["qwen4-35b"] && m.tilstand?.lastet[0].status == .klar }
        LiksomTjeneste.endreModell("gemma-4-12b", ["passer": "nei", "mangler": 2.5])
        await vent("nei") { m.tilstand?.modell("gemma-4-12b")?.passer == .nei }
        XCTAssertEqual(m.plan(try XCTUnwrap(m.tilstand?.modell("gemma-4-12b"))), .nei("Mangler 2,5 GB nå."))
    }
    func testHukAvSeOgLastInnFlere() async {
        let m = await koblet(); m.serModeller = true
        XCTAssertTrue(m.kanVelgeFlere); XCTAssertTrue(m.huket("gemma-4-12b"))
        await vent("radene") { m.radplass["qwen-liten"] != nil }
        m.hukAv("qwen4-35b"); XCTAssertNil(m.plassen, "gamle tall vises aldri for et nytt valg"); XCTAssertEqual(m.plasslinje.tekst, "Regner ut plassen")
        await vent("svar") { m.plassen != nil }
        XCTAssertEqual(m.plassen?.samlet.passer, .delvis); XCTAssertTrue(m.plasslinje.advarsel); XCTAssertEqual(m.utvalgsknapp, "Last inn Qwen 4 35B")
        XCTAssertEqual(m.plassord(m.tilstand!.modell("qwen-liten")!), .fullt)
        XCTAssertFalse(LiksomTjeneste.kall.contains { $0.sti == "last-flere" }, "ingenting skjer på PC-en før knappen")
        m.hukAv("qwen4-35b"); XCTAssertTrue(m.huk.tomt)
        m.hukAv("gemma-4-12b"); XCTAssertEqual(m.utvalgsknapp, "Last ut Gemma 4 12B")
        m.hukAv("qwen-liten"); m.hukAv("glimmer-liten"); XCTAssertEqual(m.utvalgsknapp, "Last ned og inn 2 modeller, og ta ut Gemma 4 12B")
        m.hukAv("glimmer-liten"); await vent("svar 2") { m.plassen?.kanLastes == true }
        m.lastValgte()
        await vent("lastet") { m.tilstand?.lastet.map(\.id) == ["qwen-liten"] && m.tilstand?.lastet[0].status == .klar && m.lasterFlere == nil }
        XCTAssertTrue(m.huk.tomt); XCTAssertEqual(m.mottaker?.id, "qwen-liten")
    }
    func testUlestFjernesVedApning() {
        let m = lag(); m.leggInn(Samtale(id: "a")); m.settUlest("a", true); XCTAssertEqual(m.valg.ulest, ["a"])
        m.settUlest("a", false); XCTAssertTrue(m.valg.ulest.isEmpty)
        m.settUlest("a", true); m.aapne("a"); XCTAssertTrue(m.valg.ulest.isEmpty, "åpning fjerner ulest")
    }
    func testLedigErLedig() async throws {
        let m = await koblet(); m.serModeller = true
        await vent("radene") { m.radplass.count == 5 }
        for (id, p) in m.radplass {
            let g = p.samlet.gpu; XCTAssertEqual(p.samlet.passer == .ja, g.krever <= g.ledig, id); XCTAssertEqual(g.mangler, max(0, g.krever - g.ledig), accuracy: 0.01, id)
            let x = try XCTUnwrap(m.tilstand?.modell(id)); XCTAssertEqual(m.plassord(x) == .ja, g.krever <= g.ledig, id); XCTAssertEqual(m.kreverPaaKortet(id), g.krever)
        }
        m.hukAv("qwen-liten"); await vent("svar") { m.plassen != nil }
        XCTAssertEqual(m.kreverPaaKortet("qwen-liten") ?? 0, 4.5, accuracy: 0.01); XCTAssertFalse(m.plasslinje.advarsel); XCTAssertTrue(m.plasslinje.tekst.hasPrefix("Får plass."))
    }
    func testEldreTjenesteFaarKnappene() async {
        LiksomTjeneste.oppsett.gammel = true
        let m = await koblet(); XCTAssertFalse(m.kanVelgeFlere)
        // Sier at den kan, men svarer 404
        LiksomTjeneste.settEkstra(["flere": NSNull()]); await vent("kan") { m.kanVelgeFlere }
        m.hukAv("qwen-liten"); await vent("tilbake til knappene") { !m.kanVelgeFlere }; XCTAssertTrue(m.huk.tomt); XCTAssertNil(m.feil)
    }
    func testKuttetOgPrivatFolgerSamtalen() async throws {
        LiksomTjeneste.oppsett.forst = [["privat": true], ["verktoy": ["id": "kall_1", "status": "leser", "tekst": "Leser"]], ["hukommelse": ["brukt": 1]], ["kuttet": 4]]
        let m = await koblet(); m.utkast.tekst = "hei"; m.send(); await vent("svar") { m.ferdige == 1 }
        let v = try XCTUnwrap(m.apen?.meldinger.last?.varianter.first)
        XCTAssertEqual(v.kuttet, 4); XCTAssertNil(v.hvorfor); XCTAssertEqual(m.apen?.erPrivat, true)
        m.nyGren(fra: 1); XCTAssertEqual(m.apen?.erPrivat, true, "en gren av en privat samtale er også privat")
        m.utkast.tekst = "mer"; m.send(); await vent("svar 2") { m.ferdige == 2 }
        let k = try XCTUnwrap(LiksomTjeneste.kall.last { $0.sti == "chat" }?.kropp), o = try XCTUnwrap(JSONSerialization.jsonObject(with: k) as? [String: Any])
        XCTAssertEqual(o["privat"] as? Bool, true); XCTAssertEqual(o["torsTekst"] as? [String], ["hei", "mer"]); XCTAssertNil(o["nett"]); XCTAssertEqual(o["samtale"] as? String, m.apen?.id)
    }
    func testInkognitoLiggerAldriPaaEnheten() async throws {
        LiksomTjeneste.nullstill(lastet: ["gemma-4-12b-usensurert"])
        let m = await koblet(); m.utkast.tekst = "vanlig utkast"
        XCTAssertNil(m.mottaker, "en usensurert modell svarer aldri i en vanlig samtale"); XCTAssertFalse(m.forslag(bilder: false).contains { $0.bareInkognito })
        let ny = await m.nyInk(); XCTAssertTrue(ny); let id = try XCTUnwrap(m.ink?.id)
        XCTAssertEqual(m.mottaker?.id, "gemma-4-12b-usensurert"); XCTAssertTrue(m.utkast.tomt, "starter tom")
        m.utkast = Utkast(tekst: "HEMMELIGORD", vedlegg: [Vedlegg(type: .tekst, navn: "HEMMELIGFIL", tekst: "HEMMELIGFIL")]); m.lagreAlt()
        LiksomTjeneste.oppsett.svar = ["HEMMELIGSVAR"]
        XCTAssertEqual(m.send(), .sendt); await vent("svar") { m.ferdige == 1 }; await m.inkko?.value
        let k = try XCTUnwrap(LiksomTjeneste.kall.last { $0.sti == "chat" }?.kropp), o = try XCTUnwrap(JSONSerialization.jsonObject(with: k) as? [String: Any])
        XCTAssertEqual(o["inkognito"] as? String, id); for f in ["samtale", "torsTekst", "privat", "nett", "hentet"] { XCTAssertNil(o[f], f) }
        XCTAssertNotNil(LiksomTjeneste.ink[id]?["meldinger"]); m.nyGren(fra: 1); m.rullet(0, bunn: false)
        m.utkast.tekst = "HEMMELIGKLADD"
        m.lagreInk(); await vent("lagret på PC-en") { m.inkErLagret }; XCTAssertNotNil(LiksomTjeneste.inkLagret[id])
        await m.synk(); m.lagreAlt()
        XCTAssertTrue(m.liste.isEmpty); XCTAssertNil(m.valg.samtale); XCTAssertTrue(LiksomTjeneste.lagrede.isEmpty)
        for u in FileManager.default.enumerator(at: mappe, includingPropertiesForKeys: nil)!.compactMap({ $0 as? URL }) {
            XCTAssertFalse(u.path.contains("ink-"), u.path)
            if let t = try? String(contentsOf: u, encoding: .utf8) { XCTAssertFalse(t.contains("HEMMELIG") || t.contains("ink-") || t.contains("usensurert"), u.lastPathComponent) }
        }
        let treff = await m.sok("HEMMELIGORD"); XCTAssertTrue(treff.isEmpty)
        // Ut og inn igjen: hentes fra PC-en, og det vanlige utkastet står der fortsatt
        m.aapne(nil); XCTAssertNil(m.ink); XCTAssertEqual(m.utkast.tekst, "vanlig utkast"); XCTAssertNil(m.poster[id])
        let igjen = await m.aapneInk(id); XCTAssertTrue(igjen); XCTAssertEqual(m.apen?.meldinger.last?.varianter.first?.tekst, "HEMMELIGSVAR"); XCTAssertEqual(m.utkast.tekst, "HEMMELIGKLADD")
        // PC-en er startet på nytt: borte her også
        LiksomTjeneste.slettInk(id); m.sjekkInk(); await vent("borte") { m.ink == nil && m.inkBorte == 1 }; XCTAssertNil(m.apen); XCTAssertEqual(m.utkast.tekst, "vanlig utkast")
    }
    func testMeldingTilUsensurertLagerInkognito() async throws {
        LiksomTjeneste.nullstill(lastet: ["gemma-4-12b-usensurert"])
        let m = await koblet(); m.utkast.tekst = "HEMMELIGORD"
        LiksomTjeneste.oppsett.svar = ["HEMMELIGSVAR"]
        let gikk = await m.sendIInkognito("gemma-4-12b-usensurert"); XCTAssertTrue(gikk); XCTAssertNotNil(m.ink)
        await vent("svar") { m.ferdige == 1 }; await m.inkko?.value
        m.aapne(nil); m.lagreAlt()
        XCTAssertTrue(m.utkast.tomt, "teksten flyttet til inkognito"); XCTAssertTrue(m.liste.isEmpty)
    }
    func testLangInnlimingSkillesUt() throws {
        let lang = (1...471).map { "linje \($0)" }.joined(separator: "\n")
        XCTAssertEqual(Innliming.linjer(lang), 471)
        let d = try XCTUnwrap(Innliming.skill("Les dette:  takk", "Les dette: " + lang + " takk"))
        XCTAssertEqual(d.innlimt, lang); XCTAssertEqual(d.rest, "Les dette:  takk")
        XCTAssertNil(Innliming.skill("hei", "hei på deg")); XCTAssertNil(Innliming.skill("", String(repeating: "a", count: 500)))
    }
    func testBildemodellKanVelgesIInkognito() async throws {
        LiksomTjeneste.nullstill(lastet: ["gemma-4-12b"])
        LiksomTjeneste.endreModell("qwen-liten", ["type": "bilde", "inkognito": true])
        let m = await koblet()
        let ny = await m.nyInk(); XCTAssertTrue(ny)
        m.velgModell("qwen-liten", true)
        XCTAssertEqual(m.bildemodell?.id, "qwen-liten"); XCTAssertNil(m.valg.skrivTil, "valget i inkognito skal ikke lagres")
        m.velgModell("qwen-liten", false); XCTAssertNil(m.bildemodell)
    }
    func testLangtLagretUtkastBlirVedlegg() {
        let lang = String(repeating: "ord ", count: 5000)
        let u = Innliming.trygt(Utkast(tekst: lang))
        XCTAssertTrue(u.tekst.isEmpty); XCTAssertEqual(u.vedlegg.count, 1)
        XCTAssertEqual(Innliming.trygt(Utkast(tekst: "hei")).tekst, "hei")
    }
    func testNettadressenDelesUtenAaMisteTegn() {
        let f = Nettforespoersel(id: "1", samtale: "ink-1", url: "https://bruker@eksempel.no:8443/a?b=c")
        XCTAssertEqual(f.deler.vert, "eksempel.no"); XCTAssertEqual(f.deler.foran + f.deler.vert + f.deler.bak, f.url)
        XCTAssertEqual(Nettforespoersel(id: "2", samtale: "ink-1", url: "https://a.no/\u{202E}x").deler.bak, "/%E2%80%AEx")
    }
    func testSlettInkognitoKanAngres() async throws {
        LiksomTjeneste.nullstill(lastet: ["gemma-4-12b-usensurert"])
        let m = await koblet()
        let ny = await m.nyInk(); XCTAssertTrue(ny); let id = try XCTUnwrap(m.ink?.id)
        m.utkast.tekst = "hei"; XCTAssertEqual(m.send(), .sendt); await vent("svar") { m.ferdige == 1 }; await m.inkko?.value
        let antall = try XCTUnwrap(m.apen?.meldinger.count)
        m.slettInk(id); await vent("slettet") { m.ink == nil }
        let angret = await m.angreSlettInk(); XCTAssertTrue(angret); await vent("gjenoppstilt") { m.ink != nil && m.apen?.meldinger.count == antall }
        XCTAssertNotEqual(m.ink?.id, id, "gjenoppstilt med ny id")
    }
    func testUsensurerteVisesIkkeUtenInkognito() async {
        LiksomTjeneste.oppsett.gammel = true
        let m = await koblet(); XCTAssertFalse(m.harInkognito)
        XCTAssertFalse(m.forslag(bilder: false).contains { $0.bareInkognito })
    }
    func testToModellerSvarerPaaDetSamme() async {
        let m = await koblet(); m.utkast.tekst = "hei"; m.send(); await vent("ett") { m.ferdige == 1 }
        m.prov("qwen4-35b", paa: 1); await vent("to") { m.ferdige == 2 }
        XCTAssertEqual(m.apen?.meldinger[1].varianter.map(\.modell), ["gemma-4-12b", "qwen4-35b"])
        m.nyGren(fra: 1); XCTAssertEqual(m.liste.count, 2); XCTAssertEqual(m.apen?.meldinger.count, 2)
    }
    func testUtkastOverleverOgHorerTilSamtalen() async {
        let m = lag(); m.utkast.tekst = "halvferdig"; m.pause()
        let n = lag(); XCTAssertEqual(n.utkast.tekst, "halvferdig")
        n.leggInn(Samtale(id: "b")); n.aapne("b"); XCTAssertTrue(n.utkast.tomt)
        n.utkast.tekst = "i b"; n.aapne(nil); XCTAssertEqual(n.utkast.tekst, "halvferdig"); n.aapne("b"); XCTAssertEqual(n.utkast.tekst, "i b")
    }
    func testSynkBeggeVeier() async {
        var fjern = Samtale(id: "fra-pc"); fjern.tittel = "Fra PC-en"; fjern.endret = Tid.naa(); fjern.meldinger = [Melding(bruker: "x")]
        LiksomTjeneste.leggSamtale(fjern)
        let m = await koblet()
        await vent("hentet") { m.lokale["fra-pc"] != nil }
        // Begge har skrevet videre: ingenting går tapt
        m.aapne("fra-pc"); m.pause()
        m.endre("fra-pc") { $0.meldinger.append(Melding(bruker: "her")) }
        fjern.meldinger.append(Melding(bruker: "der")); fjern.endret = Tid.naa(Date().addingTimeInterval(5)); LiksomTjeneste.leggSamtale(fjern)
        await m.synk()
        XCTAssertEqual(m.liste.count, 2); XCTAssertEqual(LiksomTjeneste.lagrede.count, 2); XCTAssertEqual(m.apen?.meldinger.last?.tekst, "der")
        // Slettet på PC-en
        m.aapne(nil); LiksomTjeneste.slettSamtale("fra-pc"); await m.synk(); XCTAssertEqual(m.liste.count, 1)
        // Slettet her, og angret
        let id = m.liste[0].id; let s = m.slett(id); await vent("slettet") { LiksomTjeneste.lagrede.isEmpty && m.valg.slettet.isEmpty }
        m.angreSlett(s!); await vent("tilbake") { LiksomTjeneste.lagrede[id] != nil }; XCTAssertEqual(m.liste.map(\.id), [id])
    }
    func testVarselNaarKodejobbenSlutter() {
        let m = lag(); var sagt: [Motor.Ferdig] = []
        m.vedFerdig = { sagt.append($0) }
        var j = Kodejobb(id: "j", navn: "x", samtale: "s", startet: "", steg: 1, av: 4, andel: nil, gaar: true, feil: false, milepaler: [])
        m.folgJobber([j]); XCTAssertEqual(sagt, []); XCTAssertEqual(m.valg.jobbGaar, ["j"])
        j.steg = 4; m.folgJobber([j]); m.folgJobber([j])
        XCTAssertEqual(sagt, [.jobb(samtale: "s", stoppet: false)]); XCTAssertEqual(m.valg.jobbGaar, [])
    }
    func testLydVenterTrygtTilPCenKanTaDen() async throws {
        let fil = mappe.appendingPathComponent("o.wav"); try FileManager.default.createDirectory(at: mappe, withIntermediateDirectories: true); try Data("RIFF".utf8).write(to: fil)
        let m = lag(); m.utkast.tekst = "Notat:"; try m.skrivUt(fil, navn: "Opptak", maal: .utkast); m.pause()
        let n = lag(); XCTAssertEqual(n.ventelyd.count, 1)
        LiksomTjeneste.oppsett.talefeil = (409, #"{"feil":{"tjeneste":"Lokal KI","kode":"KREVER_BYTTE","tekst":"x","bytt":["gemma-4-12b"]}}"#)
        n.start(); await vent("spør") { n.lydTrengerBytte == ["gemma-4-12b"] }
        LiksomTjeneste.oppsett.talefeil = nil; n.byttForLyd()
        await vent("tekst") { n.ventelyd.isEmpty }; XCTAssertEqual(n.utkast.tekst, "Notat: Husk å bestille time til torsdag.")
    }
    func testFeilFraTjenestenKanProvesIgjen() async {
        let m = await koblet()
        LiksomTjeneste.settEkstra(["feil": ["tjeneste": "Språkmotoren", "kode": "STOPPET_1", "tekst": "x", "handling": ["navn": "Prøv igjen", "sti": "/api/slett-alt", "kropp": ["id": "gemma-4-12b"]]]])
        await vent("feil") { m.feil?.kode == "STOPPET_1" }; XCTAssertEqual(m.feil?.kanProves, false, "ukjente handlinger kjøres aldri")
        LiksomTjeneste.oppsett.chatfeil = "OPPTATT"; m.utkast.tekst = "hei"; m.send(); await vent("ferdig") { !m.svarerNoen }
        XCTAssertEqual(m.apen?.meldinger.last?.varianter.first?.feilkode, "OPPTATT")
    }
}

@MainActor func vent(_ hva: String, fil: StaticString = #filePath, linje: UInt = #line, til: @MainActor () -> Bool) async {
    for _ in 0..<300 { if til() { return }; try? await Task.sleep(for: .milliseconds(20)) }
    XCTFail("Ventet for lenge: \(hva)", file: fil, line: linje)
}
