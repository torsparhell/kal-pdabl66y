import Felles
import AVFoundation
import ImageIO
import XCTest
@testable import LokalKIKjerne

final class TilkoblingTester: XCTestCase {
    func testBareTailscaleSlipperGjennom() {
        XCTAssertNotNil(Tilkobling.tolk("https://pc.prove-nett.ts.net:9942"))
        XCTAssertNotNil(Tilkobling.tolk(" https://pc.prove-nett.ts.net:9942/ \n"))
        XCTAssertEqual(Tilkobling.tolk(#"{"lokalki":1,"adresse":"https://pc.prove-nett.ts.net:9942"}"#)?.absoluteString, "https://pc.prove-nett.ts.net:9942")
        for a in ["http://pc.prove-nett.ts.net:9942", "https://pc.prove-nett.ts.net.ond.no", "https://a@pc.prove-nett.ts.net", "https://pc.prove-nett.ts.net/sti", "https://ond.no/#.a.ts.net",
                  "lokalki://pc.prove-nett.ts.net", "https://localhost:9932", "", #"{"lokalki":2,"adresse":"https://pc.prove-nett.ts.net"}"#, #"{"lokalki":1,"adresse":"https://ond.no"}"#, #"{"epostkopi":1,"adresse":"https://pc.prove-nett.ts.net","nokkel":"x"}"#] {
            XCTAssertNil(Tilkobling.tolk(a), a)
        }
    }
    func testAdressenLagresOgFjernes() {
        let u = Tailnett.godkjent("https://pc.prove-nett.ts.net:9942")
        XCTAssertTrue(Tilkobling.lagre(u)); XCTAssertEqual(Tilkobling.lagret(), u)
        Tilkobling.lagre(nil); XCTAssertNil(Tilkobling.lagret())
    }
}

final class TolkeTester: XCTestCase {
    /// Et ekte svar fra tjeneste.mjs, med programnavnene byttet ut
    func testEkteTilstand() throws {
        let d = try Data(contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Data/tilstand.json"))
        let t = try JSONDecoder().decode(Tilstand.self, from: d)
        XCTAssertEqual(t.gpu.totalt, 15.92); XCTAssertEqual(t.gpu.deler.first?.type, .bluestacks); XCTAssertTrue(t.gpu.deler[0].kanLukkes)
        let g = try XCTUnwrap(t.modell("gemma-4-12b"))
        XCTAssertEqual(g.status, .ikkeNedlastet); XCTAssertFalse(g.kanSeBilder, "støtten for bilder er ikke lastet ned"); XCTAssertEqual(g.kontekstvalg.map(\.tokens), [8192, 32768, 65536])
        XCTAssertNil(g.lastetidSek); XCTAssertNotNil(t.logg.first?.dato)
    }
    func testUkjentStopperIkkeResten() throws {
        let j = #"{"modeller":[{"id":"a","status":"noe-nytt","passer":"kanskje","type":"video"},{"navn":"uten id"},7],"lastet":[{"id":"a","status":"hviler","framdrift":null}],"gpu":"feil","nytt":{}}"#
        let t = try JSONDecoder().decode(Tilstand.self, from: Data(j.utf8))
        XCTAssertEqual(t.modeller.map(\.id), ["a"]); XCTAssertEqual(t.modeller[0].status, .ikkeNedlastet); XCTAssertEqual(t.lastet[0].status, .ukjent)
        XCTAssertThrowsError(try JSONDecoder().decode(Tilstand.self, from: Data("{}".utf8)), "noe annet enn Lokal KI svarte")
    }
    func testBildehjelper() throws {
        func t(_ s: String) throws -> Tilstand { try JSONDecoder().decode(Tilstand.self, from: Data(s.utf8)) }
        XCTAssertNil(try t(#"{"modeller":[]}"#).bildehjelper, "eldre tjeneste")
        XCTAssertEqual(try t(#"{"modeller":[],"bildehjelper":{"klar":true}}"#).bildehjelper?.klar, true)
        XCTAssertEqual(try t(#"{"modeller":[],"bildehjelper":{"klar":false}}"#).bildehjelper?.klar, false)
    }
    @MainActor func testMacenBrukesAldriIInkognito() throws {
        let m = Motor(lager: Lager(mappe: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)), adresse: { nil })
        m.tilstand = try JSONDecoder().decode(Tilstand.self, from: Data(#"{"modeller":[],"lastet":[{"id":"gemma-4-e4b","type":"tekst","status":"klar","bilder":true,"mac":true}]}"#.utf8))
        XCTAssertEqual(m.mottaker(ink: false)?.id, "gemma-4-e4b"); XCTAssertTrue(m.serBilder("gemma-4-e4b")); XCTAssertNil(m.mottaker(ink: true))
    }
    func testVelgerSelv() throws {
        XCTAssertFalse(try JSONDecoder().decode(Tilstand.self, from: Data(#"{"modeller":[]}"#.utf8)).kanVelge, "eldre tjeneste")
        XCTAssertTrue(try JSONDecoder().decode(Tilstand.self, from: Data(#"{"modeller":[],"kanVelge":true}"#.utf8)).kanVelge)
    }
    func testNyttITilstanden() throws {
        func t(_ x: String) throws -> Tilstand { try JSONDecoder().decode(Tilstand.self, from: Data(#"{"modeller":[{"id":"a"}]\#(x)}"#.utf8)) }
        XCTAssertFalse(try t("").kanFlere); XCTAssertFalse(try t("").harNett)
        XCTAssertTrue(try t(#","flere":null,"nett":null"#).kanFlere); XCTAssertFalse(try t(#","nett":null"#).harNett); XCTAssertTrue(try t(#","nett":{"apen":false}"#).harNett)
        XCTAssertEqual(try t(#","flere":{"gaar":true,"steg":"laster-inn","id":"a","igjen":["a"]}"#).flere?.igjen, ["a"])
        let f = try t(#","feil":{"kode":"X","tekst":"y","handling":{"navn":"Prøv igjen","sti":"/api/last-flere","kropp":{"modeller":[{"id":"a","kontekst":8192}],"uten":[]}}}"#).feil
        XCTAssertEqual(f?.handling?.kropp?.utvalg, Utvalg(modeller: [.init(id: "a", kontekst: 8192)]))
    }
    func testKlokkaErNorskOg24Timer() throws {
        let d = try XCTUnwrap(Tid.tolk("2026-12-26T21:09:00.000Z")), s = try XCTUnwrap(TimeZone(identifier: "Europe/Oslo"))
        XCTAssertEqual(Klokke.tid(d.addingTimeInterval(6 * 3600), sone: s), "04.09"); XCTAssertEqual(Klokke.tid(d, sone: s), "22.09"); XCTAssertEqual(Klokke.datoTid(d, sone: s), "26. des. 22.09"); XCTAssertEqual(Klokke.ukedagTid(d, sone: s), "lør. 22.09")
    }
    func testStrommenSettesSammen() {
        var l = SSELeser(), ut: [String] = []
        for b in Array(": her\n\nretry: 2000\ndata: {\"a\":1}\r\n\r\ndata: æ\ndata:ø\n\ndata: siste".utf8) { if let s = l.ta(b) { ut.append(s) } }
        XCTAssertEqual(ut, [#"{"a":1}"#, "æ\nø"]); XCTAssertNil(l.slutt(), "en linje uten slutt er ikke en hel hendelse")
    }
    func testChatbiter() throws {
        XCTAssertEqual(try Chatbit.tolk(#"{"choices":[{"delta":{"reasoning_content":"hm","content":"Hei"}}]}"#), [.tanke("hm"), .tekst("Hei")])
        XCTAssertEqual(try Chatbit.tolk(#"{"choices":[{"delta":{},"finish_reason":"length"}],"timings":{"predicted_per_second":12.5,"prompt_n":null}}"#), [.ferdig(grunn: "length", fart: 12.5)])
        XCTAssertEqual(try Chatbit.tolk(#"{"kuttet":{"meldinger":3},"venter":"ny form","choices":[{"delta":{"content":"a"}}]}"#), [.kuttet(3), .tekst("a")], "et felt i ny form tar ikke med seg teksten")
        XCTAssertEqual(try Chatbit.tolk(#"{"verktoy":{"id":"kall_1","status":"leser","privat":true,"tekst":"Leser"}}"#), [.privat, .leser("Leser")])
        XCTAssertEqual(try Chatbit.tolk(#"{"verktoy":{"id":"kall_2","status":"venter","privat":true,"tekst":"Venter på godkjennelse på PC-en."}}"#), [.privat, .leser("Venter på godkjennelse på PC-en.")], "ventetekst fra verktoy skal synes, også med annen status enn leser")
        XCTAssertEqual(try Chatbit.tolk("[DONE]"), []); XCTAssertEqual(try Chatbit.tolk("tull"), [])
        XCTAssertThrowsError(try Chatbit.tolk(#"{"feil":{"tjeneste":"Språkmotoren","kode":"FOR_LANG_TEKST","tekst":"x"}}"#)) { XCTAssertEqual(($0 as? Motorfeil)?.kode, "FOR_LANG_TEKST") }
    }
    func testHvorforDetIkkeErKontakt() {
        XCTAssertEqual(Borte.av(URLError(.notConnectedToInternet)), .utenNett); XCTAssertEqual(Borte.av(URLError(.cannotFindHost)), .tailscaleAv)
        XCTAssertEqual(Borte.av(URLError(.timedOut)), .pcSvarerIkke)
        XCTAssertEqual(Motorfeil.svar(502, Data()).borte, .tjenestenNede)
        XCTAssertEqual(Motorfeil.svar(403, Data(#"{"feil":{"kode":"FEIL_KONTO","tekst":"x"}}"#.utf8)).borte, .ikkeTilgang("FEIL_KONTO"))
        XCTAssertNil(Motorfeil.svar(403, Data(#"{"feil":{"kode":"INGEN_TILGANG","tekst":"x"}}"#.utf8)).borte, "gjelder ett program, ikke appen")
    }
    func testLoggenHarAldriInnhold() {
        let f = Motorfeil(tjeneste: "Hemmelig program", kode: "min hemmelige tekst", tekst: "Hemmelig innhold")
        let l = f.loggtekst
        for s in [l.melding, l.tjeneste, l.kode] { XCTAssertFalse(s.lowercased().contains("hemmelig"), s) }
        XCTAssertEqual(Motorfeil(tjeneste: "Språkmotoren", kode: "STOPPET_1", tekst: "x").loggtekst.melding, "Språkmotoren: STOPPET_1")
    }
}

final class SamtaleTester: XCTestCase {
    func testUkjenteFeltFolgerMed() throws {
        let j = #"{"id":"x","tittel":"T","opprettet":"a","endret":"b","sammenlign":["p","q"],"meldinger":[{"rolle":"bruker","tekst":"hei","tid":"1","vedlegg":[{"type":"pdf","navn":"a.pdf","tekst":"t","sider":2,"nytt":1}],"rart":true},{"rolle":"svar","tid":"2","varianter":[{"modell":"m","navn":"M","tekst":"s","tanker":"","status":"skriver","fart":4.5,"feil":{"kode":"K","tekst":"F"}}]},{"rolle":"framtid","tekst":"?","tid":"3"}]}"#
        let s = try XCTUnwrap(Samtale(JSONDecoder().decode(JSONVerdi.self, from: Data(j.utf8)), id: "x"))
        XCTAssertEqual(s.meldinger[1].varianter[0].status, .stoppet, "et halvt svar er ikke i gang når det leses igjen")
        let igjen = try XCTUnwrap(Samtale(JSONDecoder().decode(JSONVerdi.self, from: JSONEncoder().encode(s.json)), id: "x"))
        XCTAssertEqual(igjen, s); XCTAssertEqual(s.ekstra["sammenlign"], .liste([.tekst("p"), .tekst("q")]))
        XCTAssertEqual(s.meldinger[0].ekstra["rart"], .bool(true)); XCTAssertEqual(s.meldinger[0].vedlegg[0].ekstra["nytt"], .tall(1)); XCTAssertEqual(s.meldinger[2].rolle, .ukjent("framtid"))
        XCTAssertNil(Samtale(.objekt([:]), id: "../../x"), "id-en blir et filnavn")
    }
    func testHistorikk() {
        var s = Samtale()
        s.meldinger = [Melding(lyd: "opptak", tekst: "lyd"), Melding(bruker: "les", vedlegg: [Vedlegg(type: .tekst, navn: "a.txt", tekst: "innhold"), Vedlegg(type: .bilde, navn: "b", data: "data:image/jpeg;base64,AA")]), Melding(svar: "m1", navn: "M1"), Melding(bruker: "igjen")]
        s.meldinger[2].varianter[0].tekst = "ett"; s.meldinger[2].varianter.append(Variant(modell: "m2", navn: "M2")); s.meldinger[2].varianter[1].tekst = "to"
        let h = s.historikk(til: 4, modell: "m2", serBilder: true)
        XCTAssertEqual(h.map(\.role), ["user", "assistant", "user"]); XCTAssertEqual(h[1].deler, [.tekst("to")], "hver modell får sine egne svar"); XCTAssertEqual(h[0].deler.count, 2)
        guard case .tekst(let t) = h[0].deler[0] else { return XCTFail() }
        XCTAssertTrue(t.contains("lyd") && t.contains("innhold") && t.contains("«a.txt»"))
        guard case .tekst(let u) = s.historikk(til: 2, modell: "m2", serBilder: false)[0].deler[0] else { return XCTFail() }
        XCTAssertTrue(u.contains("kan ikke se bilder"))
    }
    func testHentetNotatNaarModellen() throws {
        let j = #"{"meldinger":[{"rolle":"hentet","tema":"Hytta","tekst":"Taket lekker","privat":true},{"rolle":"bruker","tekst":"Hva nå?"}]}"#
        let s = try XCTUnwrap(Samtale(JSONDecoder().decode(JSONVerdi.self, from: Data(j.utf8)), id: "x")), h = s.historikk(til: 2, modell: "m", serBilder: false)
        guard h.count == 1, case .tekst(let t) = h[0].deler[0] else { return XCTFail() }
        XCTAssertTrue(t.contains("«Hytta»") && t.contains("Taket lekker") && t.hasSuffix("Hva nå?")); XCTAssertTrue(s.erPrivat)
        XCTAssertEqual(s.meldinger[0].json.somObjekt?["tema"], .tekst("Hytta"))
    }
    func testFletting() {
        var a = Samtale(id: "a"); a.meldinger = [Melding(bruker: "1")]; a.endret = "2026-01-01"
        var lokal = a; lokal.meldinger.append(Melding(bruker: "2")); lokal.endret = "2026-01-02"
        XCTAssertEqual(Samtale.flett(lokal: lokal, server: a, grunnlag: "2026-01-01"), .lokal)
        XCTAssertEqual(Samtale.flett(lokal: a, server: lokal, grunnlag: "2025"), .server)
        var annen = a; annen.meldinger.append(Melding(bruker: "3")); annen.endret = "2026-01-03"
        XCTAssertEqual(Samtale.flett(lokal: lokal, server: annen, grunnlag: "2026-01-01"), .begge)
    }
    func testTittel() {
        XCTAssertEqual(Samtale.lagTittel("  Hei \n du "), "Hei du")
        let t = Samtale.lagTittel("Dette er en ganske lang tekst som ikke får plass i tittelen, så den må kortes")
        XCTAssertLessThanOrEqual(t.count, 60); XCTAssertTrue("Dette er en ganske lang tekst som ikke får plass i tittelen, så den".hasPrefix(t))
    }
    func testSokFinnerAlleOrdene() async {
        var s = Samtale(); s.tittel = "Tur"; s.meldinger = [Melding(bruker: "Når går båten til Værøy i morgen tidlig?")]
        let t = await Motor.sok(["båten", "værøy"], i: [s, Samtale()])
        XCTAssertEqual(t.count, 1); XCTAssertEqual(t[0].melding, 0); XCTAssertTrue(t[0].utdrag.contains("båten"))
        let ingen = await Motor.sok(["båten", "fly"], i: [s]); XCTAssertTrue(ingen.isEmpty)
    }
}

final class SkjermvalgTester: XCTestCase {
    func testUlestOgModusOverleverLagring() throws {
        var v = Skjermvalg(); v.ulest = ["a"]; v.modus = .mork; v.automatisk = true
        let igjen = try JSONDecoder().decode(Skjermvalg.self, from: JSONEncoder().encode(v))
        XCTAssertEqual(igjen.ulest, ["a"]); XCTAssertEqual(igjen.modus, .mork); XCTAssertTrue(igjen.automatisk)
        XCTAssertNil(Skjermvalg().modus.colorScheme); XCTAssertEqual(Skjermvalg.Modus.lys.colorScheme, .light); XCTAssertEqual(Skjermvalg.Modus.mork.colorScheme, .dark)
    }
}

final class PDFTester: XCTestCase {
    func testPDFOgFilnavn() {
        let d = TekstPDF.data(for: "Samtale\nJeg: Håkon – 😀\nSvaret: Å")
        XCTAssertTrue(String(decoding: d.prefix(5), as: UTF8.self).hasPrefix("%PDF-"))
        XCTAssertEqual(SamtalePDF(tittel: "Tur: Oslo/Bergen?", tekst: "").filnavn, "Tur Oslo Bergen.pdf")
        XCTAssertEqual(SamtalePDF(tittel: "", tekst: "").filnavn, "Samtale.pdf")
    }
}

final class VedleggTester: XCTestCase {
    func testTekstOgFeil() throws {
        XCTAssertEqual(try Vedleggsleser.les(Data("hei".utf8), navn: "a.md").tekst, "hei")
        XCTAssertEqual(try Vedleggsleser.les(Data([0xE5]), navn: "a.txt").tekst, "å", "gamle filer fra Windows")
        for (d, n) in [(Data([0, 1, 2]), "a.bin"), (Data("  ".utf8), "tom.txt"), (Data("%PDF-tull".utf8), "a.pdf"), (Data([1]), "a.png")] { XCTAssertThrowsError(try Vedleggsleser.les(d, navn: n), n) }
        XCTAssertTrue(Vedleggsleser.erLyd("opptak.m4a")); XCTAssertFalse(Vedleggsleser.erLyd("a.pdf"))
    }
    func testBildeBlirJpegMedHvitBunn() throws {
        let c = CGContext(data: nil, width: 2000, height: 1000, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let ut = NSMutableData(), d = CGImageDestinationCreateWithData(ut, "public.png" as CFString, 1, nil)!
        CGImageDestinationAddImage(d, c.makeImage()!, nil); CGImageDestinationFinalize(d)
        let v = try Vedleggsleser.les(ut as Data, navn: "a.png")
        XCTAssertTrue(v.data!.hasPrefix("data:image/jpeg;base64,"))
        let b = CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithData(v.bildedata! as CFData, nil)!, 0, nil)!
        XCTAssertEqual(b.width, 1600)
        XCTAssertGreaterThan(CFDataGetBytePtr(b.dataProvider!.data!)![0], 250)
    }
    func testLydBlirWav() throws {
        let m = FileManager.default.temporaryDirectory, inn = m.appendingPathComponent(UUID().uuidString + ".caf"), ut = m.appendingPathComponent(UUID().uuidString + ".wav")
        try autoreleasepool {
            let f = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 2)!, fil = try AVAudioFile(forWriting: inn, settings: f.settings), b = AVAudioPCMBuffer(pcmFormat: f, frameCapacity: 88200)!
            b.frameLength = 88200; try fil.write(from: b)
        }
        try Lydfil.tilWav(inn, ut: ut)
        XCTAssertEqual(try Data(contentsOf: ut).prefix(4), Data("RIFF".utf8))
        let r = try AVAudioFile(forReading: ut); XCTAssertEqual(r.fileFormat.sampleRate, 16000); XCTAssertEqual(Double(r.length), 32000, accuracy: 600)
    }
}
