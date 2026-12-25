// Mac-skjermbilder av Møter med OPPDIKTEDE data. BARE på grenen skjermbilder-mac/mote, aldri i main.
// Ingen ekte nøkkelring, filer, Spotlight, varsler eller nett.
import AppKit
import Felles
import SwiftUI

enum SBStart {
    static let navn = UserDefaults.standard.string(forKey: "skjermbilde") ?? "moteliste"
    static var side: Int { navn.range(of: #"-s\d+$"#, options: .regularExpression).flatMap { Int(navn[$0].dropFirst(2)) } ?? 1 }
    static var scene: String { navn.replacingOccurrences(of: #"-s\d+$"#, with: "", options: .regularExpression) }
    static func er(_ s: String...) -> Bool { s.contains(scene) }
}


// Skygger for Security: alt ligger bare i minnet, den ekte nøkkelringen røres aldri.
nonisolated(unsafe) private var sbLager: [String: Data] = [:]
private func sbNokkel(_ q: CFDictionary) -> String { let d = q as NSDictionary; return "\(d[kSecAttrService as String] ?? "")|\(d[kSecAttrAccount as String] ?? "")" }
func SecItemCopyMatching(_ q: CFDictionary, _ r: UnsafeMutablePointer<CFTypeRef?>?) -> OSStatus {
    guard let d = sbLager[sbNokkel(q)] else { return errSecItemNotFound }
    r?.pointee = d as CFData; return errSecSuccess
}
@discardableResult func SecItemAdd(_ q: CFDictionary, _ r: UnsafeMutablePointer<CFTypeRef?>?) -> OSStatus {
    if let d = (q as NSDictionary)[kSecValueData as String] as? Data { sbLager[sbNokkel(q)] = d }; return errSecSuccess
}
@discardableResult func SecItemUpdate(_ q: CFDictionary, _ a: CFDictionary) -> OSStatus {
    guard sbLager[sbNokkel(q)] != nil, let d = (a as NSDictionary)[kSecValueData as String] as? Data else { return errSecItemNotFound }
    sbLager[sbNokkel(q)] = d; return errSecSuccess
}
@discardableResult func SecItemDelete(_ q: CFDictionary) -> OSStatus { sbLager[sbNokkel(q)] = nil; return errSecSuccess }

enum SBMappe {
    static let url: URL = {
        let u = FileManager.default.temporaryDirectory.appendingPathComponent("sb-mote-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }()
}

final class SBNett: URLProtocol {
    nonisolated(unsafe) static var feil = false
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        if request.url?.path.hasSuffix("/mote/spor") == true { return }   // KI-kallet svarer aldri: viser ventingen
        let r = HTTPURLResponse(url: request.url!, statusCode: Self.feil ? 503 : 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
        client?.urlProtocol(self, didReceive: r, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data((Self.feil ? "{\"message\":\"oppdiktet\"}" : SBTabeller.svar(request)).utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

enum SBTabeller {
    nonisolated(unsafe) static var rader: [String: [[String: Any]]] = [:]
    static func svar(_ req: URLRequest) -> String {
        guard let url = req.url, let k = URLComponents(url: url, resolvingAgainstBaseURL: false),
              var r = rader[(k.path as NSString).lastPathComponent] else { return "[]" }
        func verdi(_ rad: [String: Any], _ navn: String) -> Any? {
            let d = navn.components(separatedBy: ".")
            return d.count == 2 ? (rad[d[0]] as? [String: Any])?[d[1]] : rad[navn]
        }
        if (req.httpMethod ?? "GET") == "GET" {
            for q in k.queryItems ?? [] {
                guard let v = q.value, !["select", "order", "limit", "offset", "lagret_at"].contains(q.name) else { continue }
                if v.hasPrefix("eq.") { r = r.filter { verdi($0, q.name).map { "\($0)" == String(v.dropFirst(3)) } ?? false } }
                else if v == "is.null" { r = r.filter { verdi($0, q.name) == nil } }
                else if v.hasPrefix("in.(") { let l = v.dropFirst(4).dropLast().components(separatedBy: ","); r = r.filter { verdi($0, q.name).map { l.contains("\($0)") } ?? false } }
                else if v.hasPrefix("neq.") { r = r.filter { verdi($0, q.name).map { "\($0)" != String(v.dropFirst(4)) } ?? true } }
            }
        }
        return (try? JSONSerialization.data(withJSONObject: r)).flatMap { String(data: $0, encoding: .utf8) } ?? "[]"
    }
}


@MainActor
enum SkjermProve {
    static func tegn(etter sekunder: Double = 3) {
        NSApp.setActivationPolicy(.accessory)
        // Usynlig, men på skjermen, så innholdet faktisk tegnes
        for v in NSApp.windows { v.alphaValue = 0; v.ignoresMouseEvents = true; v.orderFrontRegardless() }
        DispatchQueue.main.asyncAfter(deadline: .now() + sekunder) {
            // Tving fram en ny opptegning av vinduer utenfor skjermen før vi tegner av dem
            for v in NSApp.windows where v.isVisible && v.sheetParent == nil {
                var r = v.frame; r.size.width += 1; v.setFrame(r, display: true); r.size.width -= 1; v.setFrame(r, display: true)
                v.display()
            }
            for v in NSApp.windows where v.isVisible { if let c = v.contentView { dytt(c) } }
            CATransaction.flush()
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { skriv() }
        }
    }

    static func dytt(_ v: NSView) {
        v.needsLayout = true; v.needsDisplay = true; v.layoutSubtreeIfNeeded(); v.layer?.setNeedsDisplay()
        v.subviews.forEach(dytt)
    }

    static var dok = 0
    /// Innholdet i hver rulleflate for seg, for det vindusbildet ikke får med
    static func rulleflater(_ v: NSView, _ ut: String) {
        if let s = v as? NSScrollView, let d = s.documentView, d.bounds.width > 100, dok < 6 {
            let r = NSRect(x: 0, y: 0, width: d.bounds.width, height: min(d.bounds.height, 3000))
            if let b = d.bitmapImageRepForCachingDisplay(in: r) {
                d.cacheDisplay(in: r, to: b)
                try? b.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(ut)-dok\(dok).png"))
                dok += 1
            }
        }
        v.subviews.forEach { rulleflater($0, ut) }
    }

    static func skriv() {
        let ut = NSTemporaryDirectory() + ((ProcessInfo.processInfo.environment["SKJERM_UT"] ?? "skjerm") as NSString).lastPathComponent
        var nr = 0
        for v in NSApp.windows where v.isVisible {
            guard let flate = v.contentView?.superview ?? v.contentView,
                  let bilde = flate.bitmapImageRepForCachingDisplay(in: flate.bounds) else { continue }
            flate.cacheDisplay(in: flate.bounds, to: bilde)
            try? bilde.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(ut)-\(nr).png"))
            // Lagene direkte, for innhold cacheDisplay gir gjennomsiktig
            let b = flate.bounds.size
            if let lag = flate.layer,
               let ctx = CGContext(data: nil, width: Int(b.width * 2), height: Int(b.height * 2), bitsPerComponent: 8, bytesPerRow: 0,
                                   space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) {
                ctx.scaleBy(x: 2, y: 2)
                if flate.isFlipped { ctx.translateBy(x: 0, y: b.height); ctx.scaleBy(x: 1, y: -1) }
                lag.render(in: ctx)
                if let cg = ctx.makeImage() {
                    try? NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(ut)-lag\(nr).png"))
                }
            }
            rulleflater(flate, ut)
            nr += 1
        }
        exit(0)
    }
}

@main
struct SkjermbildeMacApp: App {
    init() { SBMote.forbered() }
    var body: some Scene {
        WindowGroup("Møter") {
            SBMote.visning()
                .transaction { $0.animation = nil; $0.disablesAnimations = true }
                .frame(width: SBStart.scene.hasSuffix("-smal") ? 820 : 1280, height: 820)
                .task { await SBMote.etterpa() }
        }
    }
}

struct SBArk<Innhold: View>: View {
    @ViewBuilder var innhold: () -> Innhold
    @State private var vis = false
    var body: some View {
        Color(nsColor: .windowBackgroundColor).sheet(isPresented: $vis) { innhold() }.onAppear { vis = true }
    }
}

@MainActor
enum SBMote {
    static let store = Store()
    static func tid(_ dager: Int, _ time: Int, _ min: Int = 0) -> String {
        let d = Calendar.current.date(bySettingHour: time, minute: min, second: 0, of: Date().addingTimeInterval(Double(dager) * 86400)) ?? Date()
        return ISO8601DateFormatter().string(from: d)
    }
    static let lang = "Styret viser til forslaget fra arbeidsutvalget og til høringsrunden i avdelingene. Fire av seks avdelinger støtter forslaget slik det står, én vil utsette saken til neste årsmøte, og én har ikke svart.\n\n**Bakgrunn**\n\nOrdningen har stått uendret siden den ble innført. Kostnadene har økt mer enn inntektene tre år på rad, og reservefondet er nå under grensen landsmøtet satte.\n\n**Vurdering**\n\nArbeidsutvalget mener en gradvis økning over to år er lettere å bære for medlemmene enn én stor økning. Samtidig bør de som er under utdanning skjermes.\n\n- Økning i to trinn\n- Egen sats for de som er under utdanning\n- Evaluering etter ett år"


    static let langTekst = lang + "\n\n## Økonomi\n\n| Post | 2026 | 2027 |\n|---|---|---|\n| Kurs og opplæring for nye tillitsvalgte i alle avdelinger | 120 000 | 140 000 |\n| Reiser | 80 000 | 75 000 |\n| … + overnatting | 40 000 | 42 000 |\n\n" + lang + "\n\n" + lang
    static func tabeller() {
        func mote(_ id: String, _ tittel: String, _ organ: String, _ start: String, status: String = "kommende", _ ekstra: [String: Any] = [:]) -> [String: Any] {
            var m: [String: Any] = ["id": id, "tittel": tittel, "organ": organ, "start": start, "status": status, "mine_notater": "", "forberedt": false, "sted": "Eksempelgata 1, møterom Fjord"]
            for (k, v) in ekstra { m[k] = v }
            return m
        }
        let program: [[String: Any]] = [
            ["tid": tid(0, 0, 5), "tekst": "Åpning og konstituering", "type": "sak", "saker": ["1/27"]],
            ["tid": tid(0, 9, 30), "tekst": "Regnskap og budsjett", "type": "sak", "saker": ["2/27", "3/27"]],
            ["tid": tid(0, 11), "tekst": "Pause", "type": "pause"],
            ["tid": tid(0, 11, 15), "tekst": "Kontingent og vedtekter – innledning ved arbeidsutvalgets leder og åpen debatt", "type": "sak", "saker": ["4/27", "5/27"]],
            ["tid": tid(0, 12, 30), "tekst": "Lunsj", "type": "maltid"],
            ["tid": tid(0, 13, 15), "tekst": "Valg", "type": "sak", "saker": ["6/27"]],
            ["tid": tid(0, 23, 50), "tekst": "Slutt for dagen", "type": "slutt"],
            ["tid": tid(1, 9), "tekst": "Handlingsplan", "type": "sak", "saker": ["7/27"]],
            ["tid": tid(1, 12), "tekst": "Avslutning", "type": "slutt"],
        ]
        let punkter: [String: Any] = ["punkter": [["tekst": "Spør om reservefondet", "sak": "2/27"], ["tekst": "Støtter trinnvis økning med skjerming for de under utdanning", "sak": "4/27"], ["tekst": "Hent tallene fra Eksempelvik hos Ola"]], "fra": "x", "laget": tid(0, 8)]
        SBTabeller.rader["mote_moter"] = [
            mote("m1", "Årsmøte i Eksempelforeningen med valg og behandling av ny handlingsplan", "Eksempelforeningen, årsmøtet", tid(0, 0, 5),
                 ["tidsplan": program, "nummer": "1/27", "forberedt": true, "sammendrag": "Sju saker. Kontingenten og vedtektene er de store. Valgkomiteen har delt innstilling på kasserer.",
                  "mine_notater": "Husk å spørre om reservefondet.\n\nKari Oppdiktet tar ordet først i sak 4. Jeg støtter trinnvis økning, men vil ha med skjerming for de under utdanning.\n\nSpør Ola om tallene fra Eksempelvik.",
                  "notat_punkter": punkter]),
            mote("m2", "Styremøte", "Eksempelforeningen, styret", tid(3, 16, 30), ["nummer": "2/27"]),
            mote("m3", "Faglig utvalg (digitalt)", "LO Eksempelvik", tid(9, 10), ["sted": "Teams"]),
            mote("m4", "Landsstyremøte over to dager med middag", "Eksempelforbundet, landsstyret", tid(20, 12), ["heldag": true]),
            mote("m5", "Komitémøte om høstkonferansen", "Annet utvalg", tid(-200, 12), status: "utsatt"),
            mote("m6", "Styremøte", "Eksempelforeningen, styret", tid(-12, 16), status: "avholdt", ["sammendrag": "Budsjettet ble vedtatt mot én stemme. Saken om lokaler ble utsatt."]),
            mote("m7", "Medlemsmøte om ny turnusavtale", "Eksempelforeningen", tid(-30, 18), status: "avholdt"),
            mote("m8", "Representantskapsmøte", "LO Eksempelvik", tid(-45, 9), status: "avholdt"),
            mote("m9", "Gammelt arkivert møte", "Eksempelforeningen, styret", tid(-300, 9), status: "avholdt", ["arkivert": tid(-100, 9)]),
        ]
        // «Ta stilling» henter sakene med møtet innebygd (mote_moter)
        let moteKort: [String: [String: Any]] = [
            "m1": ["tittel": "Årsmøte i Eksempelforeningen med valg og behandling av ny handlingsplan", "start": tid(0, 0, 5), "status": "kommende"],
            "m2": ["tittel": "Styremøte", "start": tid(3, 16, 30), "status": "kommende"],
            "m6": ["tittel": "Styremøte", "start": tid(-12, 16), "status": "avholdt"],
        ]
        func sak(_ id: String, _ nr: String, _ r: Int, _ tittel: String, _ type: String, mote: String = "m1", _ ekstra: [String: Any] = [:]) -> [String: Any] {
            var s: [String: Any] = ["id": id, "mote_id": mote, "nr": nr, "rekkefolge": r, "tittel": tittel, "type": type, "tekst_md": lang,
                                    "status": "ny", "endringer": [[String: Any]](), "mine_notater": "", "lest": false]
            if let k = moteKort[mote] { s["mote_moter"] = k }
            for (k, v) in ekstra { s[k] = v }
            return s
        }
        let oversikt: [[String: Any]] = [
            ["tema": "Satsen", "forslag": [
                ["nr": "F1", "hvem": "Arbeidsutvalget", "tittel": "Økning i to trinn over to år", "innstilling": "vedtas", "begrunnelse": "Lettere å bære for medlemmene enn én stor økning."],
                ["nr": "F2", "hvem": "Avdeling Eksempelvik", "tittel": "Utsett saken til neste årsmøte og sett ned et utvalg som ser på hele økonomien samlet", "innstilling": "avvises", "begrunnelse": "Reservefondet er allerede under grensen."]]],
            ["tema": "Skjerming", "forslag": [
                ["nr": "F3", "hvem": "Kari Oppdiktet", "tittel": "Egen sats for de som er under utdanning", "innstilling": "apent", "ny_tekst": "Medlemmer under utdanning betaler halv sats."]]],
        ]
        let referat: [String: Any] = ["overskrift": "Fra opptaket", "opptak_id": "op1", "punkter": [["t": 62.0, "tekst": "Leder innledet og viste til høringsrunden."], ["t": 340.0, "tekst": "Eksempelvik ba om utsettelse og fikk støtte fra to delegater."]]]
        let endringer: [[String: Any]] = [["dato": tid(-1, 12), "hva": "Nytt forslag F3 fra Kari Oppdiktet"]]
        SBTabeller.rader["mote_saker"] = [
            sak("s1", "1/27", 1, "Åpning, godkjenning av innkalling og saksliste", "orientering", ["lest": true]),
            sak("s2", "2/27", 2, "Regnskap for 2026", "vedtak", ["forslag": "Regnskapet godkjennes.", "sammendrag": "Overskudd, men lavere enn budsjettert. Reservefondet er under grensen.", "mitt_standpunkt": "for", "lest": true]),
            sak("s3", "3/27", 3, "Budsjett for 2027", "vedtak", ["forslag": "Budsjettet vedtas slik det er lagt fram.", "mitt_standpunkt": "usikker"]),
            sak("s4", "4/27", 4, "Endring av kontingenten for alle medlemmer fra og med neste år, med egen sats for medlemmer under utdanning", "vedtak",
                ["forslag": "Kontingenten økes i to trinn. Medlemmer under utdanning betaler halv sats.", "sammendrag": "Arbeidsutvalget foreslår trinnvis økning. Fire av seks avdelinger støtter forslaget. Én vil utsette.",
                 "mitt_standpunkt": "endring", "mine_notater": "Vil foreslå at evalueringen skjer etter ett år, ikke to.\n\nSjekk hva Eksempelvik egentlig mener.",
                 "oversikt": oversikt, "status": "endret", "endringer": endringer, "referat": referat]),
            sak("s5", "5/27", 5, "Vedtektsendringer", "vedtak", ["forslag": "Paragraf 4 og 7 endres som foreslått."]),
            sak("s6", "6/27", 6, "Valg av styre, kasserer og valgkomité", "valg", ["mitt_standpunkt": "avstår"]),
            sak("s7", "7/27", 7, "Handlingsplan 2027–2028", "diskusjon"),
            sak("s8", "8/27", 8, "Sak som er trukket", "vedtak", ["status": "trukket"]),
            sak("s9", "9/27", 9, "Tillitsvalgtopplæring og samarbeidsavtalen med Eksempelforbundet", "vedtak", ["status": "endret", "fra_sak": "g2", "tekst_md": langTekst, "forslag": "Styret vedtar: 1. Avtalen fornyes. 2. Kostnadene dekkes av fondet. 3. Evalueres etter ett år.", "endringer": endringer]),
            sak("t1", "10/27", 1, "Lokaler", "vedtak", mote: "m2", ["forslag": "Leieavtalen fornyes i tre år."]),
            sak("t2", "11/27", 2, "Høstkonferansen", "orientering", mote: "m2"),
            sak("g1", "40/26", 1, "Budsjett", "vedtak", mote: "m6", ["referat": referat, "vedtak": "Budsjettet ble vedtatt mot én stemme.", "utfall": "vedtatt", "status": "behandlet"]),
            sak("g2", "41/26", 2, "Lokaler", "vedtak", mote: "m6", ["vedtak": "Saken ble utsatt til neste møte.", "utfall": "utsatt", "status": "behandlet"]),
        ]
        func dok(_ id: String, _ navn: String, _ rolle: String, sak: String? = nil, status: String = "ferdig") -> [String: Any] {
            var d: [String: Any] = ["id": id, "mote_id": "m1", "filnavn": navn, "mime": "application/pdf", "rolle": rolle, "mottatt": tid(-3, 10), "status": status,
                                    "avsender": "Sekretariatet i Eksempelforeningen", "sammendrag": "Oppdiktet sammendrag av dokumentet, to linjer langt, så vi ser hvordan det brytes."]
            if let sak { d["sak_id"] = sak }
            return d
        }
        SBTabeller.rader["mote_dokumenter"] = [
            dok("d1", "Innkalling til årsmøte i Eksempelforeningen 2027.pdf", "innkalling"),
            dok("d2", "Saksliste.pdf", "saksliste"),
            dok("d3", "Sak 4-27 Kontingent – saksframlegg med vedlegg og høringssvar fra avdelingene.pdf", "sakspapir", sak: "s4"),
            dok("d4", "Høringssvar Eksempelvik.docx", "vedlegg", sak: "s4"),
            dok("d5", "Tilleggspapir som leses nå.pdf", "tillegg", status: "behandles"),
        ]
        SBTabeller.rader["mote_samtaler"] = [
            ["id": "c1", "sporsmal": "Hva vedtok vi om lokaler sist?", "svar": "På styremøtet ble saken om lokaler **utsatt** til neste møte.\n\n- Leieavtalen går ut til sommeren\n- Styret ville ha et tilbud til før det bestemmer seg", "opprettet": tid(-1, 9)],
            ["id": "c2", "sporsmal": "Hvem har ansvaret for høstkonferansen, og når er fristen for programmet?", "svar": "Komiteen for høstkonferansen har ansvaret. Fristen for programmet er ikke satt i noen av sakspapirene jeg har.", "opprettet": tid(0, 8)],
        ]
        let spm: [[String: Any]] = [["sporsmal": "Skal arbeidsgiver kunne bruke KI til å sette opp vaktlister uten drøfting?", "fra": "Claude", "svar": "Nei, det skal drøftes."],
                                    ["sporsmal": "Hva mener du om krav til åpenhet om algoritmer som brukes i ansettelser og oppsigelser?", "fra": "Claude"]]
        let ingen = [[String: Any]]()
        SBTabeller.rader["politikk_standpunkter"] = [
            ["tema": "Kunstig intelligens i arbeidslivet", "beskrivelse": "Hvem eier gevinsten når maskinene tar over oppgaver?", "min_linje": "Teknologien skal avlaste, ikke overvåke. Gevinsten deles.",
             "sporsmal": spm, "symbol": "cpu", "rekkefolge": 1],
            ["tema": "Kjernekraft", "beskrivelse": "Oppdiktet tema", "sporsmal": ingen, "symbol": "atom", "rekkefolge": 2],
            ["tema": "Et tema med et veldig langt navn som går over flere linjer på den smale skjermen", "sporsmal": ingen, "rekkefolge": 3],
        ]
        func kilde(_ id: String, _ tittel: String, _ tema: [String], _ ekstra: [String: Any] = [:]) -> [String: Any] {
            var k: [String: Any] = ["id": id, "tema": tema, "tittel": tittel, "forfatter": "Navn Navnesen", "medium": "Eksempelavisa", "publisert": "2026-12-01",
                                    "punkter": ingen, "fakta": ingen, "status": "ferdig", "opprettet": tid(-2, 9)]
            for (a, b) in ekstra { k[a] = b }
            return k
        }
        let kpunkter: [[String: Any]] = [["punkt": "Arbeidsgiver har ansvaret uansett verktøy", "tor": "enig"], ["punkt": "Tillitsvalgte bør få innsyn i reglene programmet følger"]]
        let kfakta: [[String: Any]] = [["fakta": "Oppdiktet tall: 4 av 10 virksomheter bruker slike verktøy", "kilde": "Eksempelbyrået"]]
        SBTabeller.rader["politikk_kilder"] = [
            kilde("k1", "Når algoritmen setter opp vaktlista: hvem har egentlig ansvaret for at folk får hvile?", ["Kunstig intelligens i arbeidslivet"],
                  ["ingress": "En oppdiktet artikkel om vaktlister og maskiner.", "sammendrag": "Artikkelen mener at ansvaret alltid ligger hos arbeidsgiver, også når et program lager lista.",
                   "min_holdning": "enig", "mine_ord": "Dette er kjernen. Ansvar kan ikke settes bort til et program.",
                   "punkter": kpunkter, "fakta": kfakta, "lenke": "https:/" + "/eksempel.invalid/artikkel"]),
            kilde("k2", "Kort artikkel", ["Kjernekraft"]),
            kilde("k3", "Artikkel som leses nå", ["Kjernekraft"], ["status": "ny"]),
        ]

        func bit(_ i: Int, _ t: Double, _ tekst: String) -> [String: Any] { ["id": "b\(i)", "t": t, "text": tekst, "status": "ok", "kilde": i % 2 == 0 ? "Gemini" : "Apple"] }
        let biter = [bit(1, 5, "Velkommen til møtet. Vi går rett på sakslista."), bit(2, 62, "Høringsrunden viser at fire av seks avdelinger støtter forslaget slik det står. Det er verdt å merke seg at Eksempelvik ber om mer tid."),
                     bit(3, 340, "Vi ber om at saken utsettes til neste årsmøte, og at det settes ned et utvalg."), bit(4, 610, "Da går vi til votering.")]
        let merker: [[String: Any]] = [["id": "n1", "t": 0.0, "text": "SAK 4/27: Endring av kontingenten for alle medlemmer fra og med neste år, med egen sats for medlemmer under utdanning", "kind": "note"],
                      ["id": "n2", "t": 61.0, "text": "TALER: Kari Oppdiktet", "kind": "note"], ["id": "n3", "t": 341.0, "text": "Spør om utvalget koster noe", "kind": "note"],
                      ["id": "n4", "t": 400.0, "text": "Hvem betaler?", "kind": "q"], ["id": "n5", "t": 420.0, "text": "I 2024 vedtok årsmøtet det motsatte.", "kind": "vakt"]]
        let sum: [String: Any] = ["summary": "KORT SAMMENDRAG\nÅrsmøtet behandlet kontingenten og vedtok en trinnvis økning. Én avdeling ville utsette.\n\nHOVEDPUNKTER\n– Kontingent: Økning over to år\n– Reservefond: Er under grensen, og styret skal legge fram en plan\n\nBESLUTNINGER\n– Kontingenten økes i to trinn\n\nOPPGAVER\n– Ola Oppdiktet: Hente tallene fra Eksempelvik – før neste styremøte\n\nUAVKLART\n– Hvem som skal sitte i utvalget"]
        func opptak(_ id: String, _ tittel: String, _ mote: String?, _ dag: Int, _ dur: Double, _ ekstra: [String: Any] = [:]) -> [String: Any] {
            var d: [String: Any] = ["id": id, "title": tittel, "created": tid(dag, 10), "dur": dur, "segments": biter, "notes": [[String: Any]](), "updated": 1.0, "talere": ["Kari Oppdiktet", "Ola Oppdiktet", "Navn Navnesen-Langetternavn", "Leder"]]
            if let mote { d["mote_id"] = mote }
            for (k, v) in ekstra { d[k] = v }
            return ["id": id, "data": d, "deleted": false, "updated_at": tid(dag, 11), "lagret_at": tid(dag, 11)]
        }
        SBTabeller.rader["referat_sessions"] = [
            opptak("op1", "Årsmøte i Eksempelforeningen – kontingent", "m1", 0, 1580, ["notes": merker, "summary": sum]),
            opptak("op2", "Styremøte", "m6", -12, 5400, ["summary": sum]),
            opptak("op3", "Telefonsamtale om lokaler med en ganske lang tittel som må brytes", nil, -5, 480),
            opptak("op4", "", nil, -9, 65),
        ]
        SBTabeller.rader["mote_sakens_gang"] = []
        SBTabeller.rader["politikk_for_sak"] = SBTabeller.rader["politikk_standpunkter"]!.prefix(1).map { $0 }
        SBTabeller.rader["politikk_saker"] = [["sak_id": "s4", "nr": "4/27", "tittel": "Endring av kontingenten for alle medlemmer fra og med neste år", "mote_id": "m1", "mote_tittel": "Årsmøte", "start": tid(0, 0, 5), "organ": "Eksempelforeningen, årsmøtet"]]
        SBTabeller.rader["mote_sok"] = [["sak_id": "g1", "mote_id": "m6", "nr": "40/26", "tittel": "Budsjett", "vedtak": "Budsjettet ble vedtatt mot én stemme.", "mote_tittel": "Styremøte", "start": tid(-12, 16)],
                                        ["sak_id": "s3", "mote_id": "m1", "nr": "3/27", "tittel": "Budsjett for 2027", "mote_tittel": "Årsmøte i Eksempelforeningen med valg og behandling av ny handlingsplan", "start": tid(0, 0, 5), "utdrag": "… reservefondet er nå under grensen landsmøtet satte, og budsjettet må …"]]
        SBTabeller.rader["mote_sok_mer"] = [["art": "mote", "rad_id": "m9", "mote_id": "m9", "tittel": "Gammelt arkivert møte", "mote_tittel": "Eksempelforeningen, styret", "start": tid(-300, 9), "arkivert": tid(-100, 9)],
                                            ["art": "notat", "rad_id": "s4", "mote_id": "m1", "sak_id": "s4", "nr": "4/27", "tittel": "Endring av kontingenten", "mote_tittel": "Årsmøte", "start": tid(0, 0, 5), "utdrag": "Sjekk budsjettet med Ola"],
                                            ["art": "dokument", "rad_id": "d3", "mote_id": "m1", "tittel": "x", "mote_tittel": "Årsmøte", "start": tid(0, 0, 5), "utdrag": "budsjettet for 2027", "dok": SBTabeller.rader["mote_dokumenter"]![2]],
                                            ["art": "opptak", "rad_id": "op2", "mote_id": "m6", "tittel": "Styremøte", "mote_tittel": "Styremøte", "start": tid(-12, 16), "utdrag": "da går vi til budsjettet"]]
        SBTabeller.rader["mote_sakens_gang"] = [["sak_id": "g2", "mote_id": "m6", "mote_tittel": "Styremøte", "mote_start": tid(-12, 16), "nr": "41/26", "tittel": "Lokaler", "vedtak": "Saken ble utsatt til neste møte.", "utfall": "utsatt", "status": "behandlet"],
                                                ["sak_id": "s9", "mote_id": "m1", "mote_tittel": "Årsmøte i Eksempelforeningen med valg og behandling av ny handlingsplan", "mote_start": tid(0, 0, 5), "nr": "9/27", "tittel": "Tillitsvalgtopplæring", "status": "endret"]]
    }


    static func forbered() {
        URLProtocol.registerClass(SBNett.self)
        let d = UserDefaults.standard
        precondition(Bundle.main.bundleIdentifier?.hasSuffix(".skjermprove") == true)
        d.removePersistentDomain(forName: Bundle.main.bundleIdentifier!)
        Keychain.saveAll([Session(access_token: "oppdiktet", refresh_token: "oppdiktet", expires_at: Date().timeIntervalSince1970 + 86_400 * 365, email: "ola@example.com")])
        tabeller()
        d.set(SBStart.scene.hasPrefix("klassisk") ? "klassisk" : "magasin", forKey: MoteDesign.nokkel)
        if SBStart.er("moteliste-tom", "politikk-tom") { SBTabeller.rader = [:] }
    }

    static func side<V: View>(@ViewBuilder _ i: @escaping () -> V) -> AnyView {
        AnyView(NavigationStack { i() }.environment(store).overlay(alignment: .bottom) { AngreBoble().environment(store) }.feilbanner())
    }
    static func ark<V: View>(@ViewBuilder _ i: @escaping () -> V) -> AnyView { AnyView(SBArk { i().environment(store) }) }

    static func visning() -> AnyView {
        switch SBStart.scene {
        case "sak-lang": side { SakView(sakId: "s4") }
        case "sak-gang": side { SakView(sakId: "s9") }
        case "politikk-tema": side { TemaView(temaNavn: "Kunstig intelligens i arbeidslivet") }
        case "politikk-kilde": side { KildeView(kildeId: "k1") }
        case "opptak": side { OpptakView(moteId: "m1", opptakId: "op1") }
        case "opptak-uten-mote": side { OpptakView(moteId: nil) }
        case "endre-mote": ark { NyttMoteArk(endre: "m1") }
        case "program": ark { NavigationStack { ProgramRedigering(moteId: "m1") }.frame(width: 560, height: 640) }
        case "innstillinger": ark { NavigationStack { Innstillinger() }.frame(width: 520, height: 560) }
        default: AnyView(Hovedvisning().environment(store))
        }
    }

    static func etterpa() async {
        let n = NotificationCenter.default
        let s = SBStart.scene
        func fane(_ f: String) { n.post(name: .visFane, object: f) }
        if s.hasPrefix("ta-stilling") { fane("stilling") } else if s.hasPrefix("politikk") { fane("politikk") } else if s == "sok" { fane("sok") }
        else if s == "spor" { fane("spor") } else { fane("moter") }
        await store.lastMoter(stille: true)
        for m in ["m1", "m2", "m3", "m5", "m6"] { await store.lastMote(m) }
        await OpptakStore.shared.hent()
        if s.hasPrefix("politikk") || s.contains("sak") { await Politikk.shared.last() }
        if s.contains("opptak") && s.hasPrefix("mote") || s.hasPrefix("klassisk-opptak") {
            let o = OpptakStore.shared
            o.aktivt = o.alle.first { $0.id == "op1" }; o.sekunder = 1580; o.taler = "Kari Oppdiktet"; o.tarOpp = true
        }
        let apne = ["mote-arsmote": "m1", "mote-sak": "m1", "mote-forslag": "m1", "mote-opptak": "m1", "mote-opptak-smal": "m1", "mote-uten-saker": "m3", "mote-avholdt": "m6", "mote-utsatt": "m5",
                    "klassisk": "m1", "klassisk-opptak": "m1", "klassisk-utsatt": "m5"]
        try? await Task.sleep(for: .milliseconds(500))
        if let m = apne[s] { n.post(name: .apneMote, object: m) }
        try? await Task.sleep(for: .milliseconds(1800))
        for _ in 1..<max(1, SBStart.side) {
            guard let f = rulleflate(), let d = f.documentView else { break }
            let maks = max(0, d.frame.height - f.contentView.bounds.height)
            var y = f.contentView.bounds.origin.y
            let steg = f.contentView.bounds.height - 120
            y = d.isFlipped ? min(y + steg, maks) : max(y - steg, 0)
            f.contentView.scroll(to: NSPoint(x: 0, y: y)); f.reflectScrolledClipView(f.contentView)
            try? await Task.sleep(for: .milliseconds(400))
        }
        SkjermProve.tegn(etter: 1.5)
    }

    private static func rulleflate() -> NSScrollView? {
        var best: NSScrollView?
        func areal(_ s: NSScrollView) -> CGFloat { s.frame.width * s.frame.height }
        func let_(_ v: NSView) {
            if let s = v as? NSScrollView, let d = s.documentView, d.frame.height > s.contentView.bounds.height + 10, s.frame.width > 300, best.map({ areal(s) > areal($0) }) ?? true { best = s }
            v.subviews.forEach(let_)
        }
        for w in NSApp.windows where w.isVisible { if let c = w.contentView { let_(c) } }
        return best
    }
}
