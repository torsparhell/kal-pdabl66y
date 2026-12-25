#if DEBUG
import Felles
import SwiftUI
#if os(iOS)
import UIKit
#else
import AppKit
#endif

/// Testinngang for skjermbilderunden: appens ekte skjermer med oppdiktede data. All nettrafikk stoppes i appen (SkjermbildeNett).
/// Startes med `-skjermbilde <navn>` eller `<navn>+1` (rullet ned ett skjermbilde). Bare i grenen skjermbilder/regnskap.
@MainActor
enum Skjermbilde {
    nonisolated static let argument: String? = {
        let a = ProcessInfo.processInfo.arguments
        guard let i = a.firstIndex(of: "-skjermbilde"), i + 1 < a.count else { return nil }
        return a[i + 1]
    }()
    nonisolated static var navn: String { String((argument ?? "").split(separator: "+").first ?? "") }
    nonisolated static var rull: Int { Int((argument ?? "").split(separator: "+").dropFirst().first ?? "0") ?? 0 }
    nonisolated static var tom: Bool { navn.hasSuffix("-tom") }
    nonisolated static var logginn: Bool { navn == "logginn" }
    nonisolated static let data: [String: Any] =
        (try? JSONSerialization.jsonObject(with: Data(SkjermbildeData.json.utf8))) as? [String: Any] ?? [:]

    static func start() {
        guard argument != nil else { return }
        URLProtocol.registerClass(SkjermbildeNett.self)
        #if os(macOS)
        // Uten sandkasse: ALDRI slett noe her. Bare test-ID-en får skrive egne innstillinger.
        guard let id = Bundle.main.bundleIdentifier, id.hasSuffix(".skjermprove") else { exit(9) }
        // Uten eget hjem (CFFIXED_USER_HOME) stopper prøven, så ekte filer i ~/Library aldri røres
        guard NSHomeDirectory().hasSuffix("/hjem") else { print("feil hjemmemappe"); exit(8) }
        UserDefaults.standard.removePersistentDomain(forName: id)
        UserDefaults.standard.set(navn.hasSuffix("-mag") ? MacDesign.magasin.rawValue : MacDesign.klassisk.rawValue, forKey: "regnskap-mac-design")
        #else
        if let b = Bundle.main.bundleIdentifier { UserDefaults.standard.removePersistentDomain(forName: b) }
        for m in [FileManager.SearchPathDirectory.cachesDirectory, .applicationSupportDirectory] {
            let mappe = FileManager.default.urls(for: m, in: .userDomainMask)[0]
            for f in (try? FileManager.default.contentsOfDirectory(at: mappe, includingPropertiesForKeys: nil)) ?? [] { try? FileManager.default.removeItem(at: f) }
        }
        #endif
        UserDefaults.standard.set("kasse@example.com", forKey: "googleEpost")
        UserDefaults.standard.set(true, forKey: "googleEpostTilgang")
        UserDefaults.standard.set(true, forKey: "regnskap-alle-kontoer")
        UserDefaults.standard.set("ola@example.com", forKey: "testEpost")
        if navn == "editor-a" { UserDefaults.standard.set("A", forKey: "fakturautkast.utseende") }
        #if os(iOS)
        // Reserve når simctl ikke får tatt bilde av Duo-skjermen: appen tegner vinduet selv
        Task {
            try? await Task.sleep(for: .seconds(6))
            guard let v = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.windows.first }).first else { return }
            let bilde = UIGraphicsImageRenderer(bounds: v.bounds).image { _ in v.drawHierarchy(in: v.bounds, afterScreenUpdates: true) }
            let mappe = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            try? bilde.jpegData(compressionQuality: 0.85)?.write(to: mappe.appendingPathComponent("app.jpg"))
        }
        if rull > 0 { Task { try? await Task.sleep(for: .seconds(4.5)); rullNed() } }
        #else
        print("start \(navn)"); fflush(stdout)
        // Vinduene flyttes straks ut av skjermen, og appen tar aldri fokus
        Task {
            for _ in 0..<60 {
                NSApp?.setActivationPolicy(.accessory)
                for w in NSApp?.windows ?? [] where w.sheetParent == nil && w.frame.origin.x > -10000 { w.setFrameOrigin(NSPoint(x: -20000, y: -20000)) }
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
        Task {
            try? await Task.sleep(for: .seconds(7))
            if rull > 0 { rullNedMac(); try? await Task.sleep(for: .seconds(1)) }
            tegn()
        }
        #endif
    }

    #if os(macOS)
    static func rullNedMac() {
        var logg = ""
        func gaa(_ v: NSView) {
            if let s = v as? NSScrollView, let d = s.documentView {
                logg += "rulleflate synlig \(s.contentView.bounds.size) innhold \(d.frame.size)\n"
                if d.frame.height > s.contentView.bounds.height + 20 {
                    let y = d.isFlipped ? d.frame.height - s.contentView.bounds.height : 0
                    s.contentView.scroll(to: NSPoint(x: s.contentView.bounds.origin.x, y: y)); s.reflectScrolledClipView(s.contentView)
                }
            }
            v.subviews.forEach(gaa)
        }
        for w in NSApp.windows { if let c = w.contentView { gaa(c) } }
        if let ut = ProcessInfo.processInfo.environment["SKJERM_UT"] { try? logg.write(toFile: ut + "-rull.txt", atomically: true, encoding: .utf8) }
    }

    static func tegn() {
        print("tegn: \(NSApp.windows.count) vinduer, synlige \(NSApp.windows.filter(\.isVisible).count)"); fflush(stdout)
        NSApp.setActivationPolicy(.accessory)
        for v in NSApp.windows where v.sheetParent == nil { v.setFrameOrigin(NSPoint(x: -20000, y: -20000)) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            let ut = ProcessInfo.processInfo.environment["SKJERM_UT"] ?? NSTemporaryDirectory() + "skjerm"
            var nr = 0
            for v in NSApp.windows where v.isVisible {
                guard let flate = v.contentView?.superview ?? v.contentView,
                      let bilde = flate.bitmapImageRepForCachingDisplay(in: flate.bounds) else { continue }
                flate.cacheDisplay(in: flate.bounds, to: bilde)
                try? bilde.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(ut)-\(nr).png"))
                nr += 1
            }
            exit(0)
        }
    }
    #else
    static func rullNed() {
        let vindu = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.windows.first }.first
        var topp = vindu?.rootViewController
        while let n = topp?.presentedViewController { topp = n }
        var beste: UIScrollView?
        func let_(_ v: UIView) {
            if v.isHidden || v.alpha < 0.01 { return }
            if let s = v as? UIScrollView, !(s is UITextView), s.window != nil, s.contentSize.height > s.bounds.height + 20,
               s.convert(s.bounds, to: nil).intersects(vindu?.bounds ?? .zero) {
                if beste == nil || s.bounds.width * s.bounds.height >= beste!.bounds.width * beste!.bounds.height { beste = s }
            }
            for u in v.subviews { let_(u) }
        }
        if let v = topp?.view { let_(v) }
        guard let s = beste else { return }
        // I trinn, så listene rekker å måle radene
        Task {
            for _ in 0..<(rull * 4) {
                let maks = max(0, s.contentSize.height - s.bounds.height + s.adjustedContentInset.bottom)
                s.setContentOffset(CGPoint(x: s.contentOffset.x, y: min(maks, s.contentOffset.y + s.bounds.height * 0.2)), animated: false)
                try? await Task.sleep(for: .milliseconds(90))
            }
        }
    }
    #endif
}

final class SkjermbildeNett: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { request.url?.scheme?.hasPrefix("http") == true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    private func j(_ v: Any) -> (Int, Data, String) {
        (200, (try? JSONSerialization.data(withJSONObject: v, options: [.fragmentsAllowed])) ?? Data(), "application/json")
    }
    private func f(_ k: String) -> (Int, Data, String) { j(Skjermbilde.data[k] ?? []) }

    private func kropp() -> [String: Any] {
        var d = request.httpBody ?? Data()
        if d.isEmpty, let s = request.httpBodyStream {
            s.open(); defer { s.close() }
            var b = [UInt8](repeating: 0, count: 4096)
            while s.hasBytesAvailable { let n = s.read(&b, maxLength: 4096); if n <= 0 { break }; d.append(b, count: n) }
        }
        return (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] ?? [:]
    }

    override func startLoading() {
        let (kode, data, type) = svar()
        let r = HTTPURLResponse(url: request.url!, statusCode: kode, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": type])!
        client?.urlProtocol(self, didReceive: r, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }

    private func svar() -> (Int, Data, String) {
        guard let url = request.url else { return (404, Data(), "text/plain") }
        let sti = url.path, siste = url.lastPathComponent, tom = Skjermbilde.tom
        let vert = url.host ?? ""
        if vert.contains("google") {
            if sti.contains("token") { return j(["access_token": "test", "expires_in": 3600]) }
            if sti.contains("calendars") { return tom ? j(["items": []]) : f("kalender") }
            if sti.hasSuffix("export") { return (200, Data((Skjermbilde.data["csv"] as? String ?? "").utf8), "text/csv") }
            return f("filer")
        }
        if vert.contains("fiken") { return fiken(url, sti, tom) }
        if sti.contains("/rpc/") { return rpc(siste, tom) }
        if sti.contains("/functions/") {
            switch siste {
            case "dokument": return (200, pdf(kropp()["document_id"] as? Int ?? 0), "application/pdf")
            case "vedlegg": return (200, pdf(kropp()["id"] as? Int ?? 0), "application/pdf")
            case "fil": return (200, pdf(0), "application/pdf")
            case "saldo":
                let d = kropp()["dato"] as? String ?? ""
                return j(["saldo": d.hasPrefix("2026-0") ? 245310.25 : 1_198_765.4])
            case "utkast_liste": return tom ? j(["utkast": []]) : f("utkastliste")
            case "utkast_hent": return f("utkasthent")
            case "usendte": return tom ? j(["fakturaer": []]) : f("usendte")
            case "dokumentasjon": return f("dokumentasjon")
            case "forslag": return f("soknad")
            case "kvittering_filer": return j(["vedlegg": [["url": "https://example.com/m.pdf", "navn": "Middag.pdf"]]])
            case "regnskap-utkast": return j([])
            default: return j(["ok": true])
            }
        }
        return j([])
    }

    private func rpc(_ n: String, _ tom: Bool) -> (Int, Data, String) {
        if n == "regnskap_data" {
            if Skjermbilde.navn == "feil" { return (500, Data("{}".utf8), "application/json") }
            return f(tom ? "tomdata" : "data")
        }
        switch n {
        case "regnskap_valg_hent": return j(["valg": [:], "flyttet": [:]] as [String: Any])
        case "regnskap_ki_status": return f("kistatus")
        case "regnskap_epost_status": return f("epoststatus")
        case "regnskap_poeng": return f("poeng")
        case "regnskap_kurs_kandidater": return j(["kjop": [], "bilag": []] as [String: Any])
        case "regnskap_bilag_navn_alle", "regnskap_kort_navn": return j([:] as [String: Any])
        case "regnskap_bilagsok": return f("bilagsok")
        case "regnskap_hent_logg_start": return j(1)
        case "regnskap_kjop_for_linje": return f("kjopforlinje")
        case "regnskap_kurs": return tom ? j(["kostnader": [], "epost": []] as [String: Any]) : f("kurs")
        case "regnskap_vipps_for_linjer": return f("vippslinjer")
        case "regnskap_kjop_hvorfor", "regnskap_kontakt_epost": return j(NSNull())
        default: break
        }
        if tom { return j([]) }
        let navn = ["regnskap_soknader": "soknader", "regnskap_kvittering_saker": "saker", "regnskap_utlegg": "utlegg", "regnskap_vipps_liste": "vippsliste",
                    "regnskap_bilag_info": "bilaginfo", "regnskap_ki_konto_alle": "kikonto", "regnskap_epost_les_selv": "lesselv", "regnskap_grunnlag": "grunnlag"]
        return navn[n].map { f($0) } ?? j([])
    }

    private func fiken(_ url: URL, _ sti: String, _ tom: Bool) -> (Int, Data, String) {
        let siste = url.lastPathComponent, q = url.query ?? ""
        if sti.hasPrefix("/filer/") { return (200, pdf(Int(siste) ?? 0), "application/pdf") }
        if sti.hasSuffix("bkbf/kontoer") { return f("kontoer") }
        if sti.hasSuffix("bkbf/linjer") {
            let alle = Skjermbilde.data["linjer"] as? [[String: Any]] ?? []
            let konto = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "bankkonto" }?.value
            let her = tom ? [] : alle.filter { "\($0["_k"] ?? "")" == konto && (q.contains("inkluderIgnorert=true") || ($0["ignorert"] as? Bool) != true) }
            return j(["data": q.contains("pageNumber=0") ? her : [], "totalResults": her.count] as [String: Any])
        }
        if sti.contains("bkbf/linjer/") { return j((Skjermbilde.data["detaljer"] as? [String: Any])?[siste] ?? [:]) }
        if sti.hasSuffix("oversiktOverViderefakturering") { return tom ? j([:] as [String: Any]) : f("vf") }
        if sti.hasSuffix("fakturautkast") { return f("futkast") }
        if sti.contains("fakturautkast/") { return f("futkast1") }
        if sti.hasSuffix("viderefaktureringAvKjop") { return q.contains("handel=8208") ? f("vf8208") : j([]) }
        if sti.hasSuffix("utbetalingerTilGodkjenning") { return tom ? j([:] as [String: Any]) : f("utbet") }
        if sti.contains("/handel/") { return f(siste == "8203" ? "handelhotell" : "handel") }
        if sti.hasSuffix("/ai") { return tom ? j([]) : f("ai") }
        return j([:] as [String: Any])
    }

    /// En oppdiktet kvittering med beløpet for bilaget
    private func pdf(_ id: Int) -> Data {
        let belop = (Skjermbilde.data["belop"] as? [String: String])?[String(id)] ?? "3 250,00"
        #if os(iOS)
        return UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 420, height: 595)).pdfData { c in
            c.beginPage()
            let t = "TESTBUTIKKEN\nOppdiktet kvittering \(id)\n\nDato: 14.10.2026\nVare A        1 stk\nVare B        2 stk\n\nTotalt NOK    \(belop)\n\nTakk for besøket"
            (t as NSString).draw(in: CGRect(x: 40, y: 50, width: 340, height: 500), withAttributes: [.font: UIFont.systemFont(ofSize: 20), .foregroundColor: UIColor.black])
        }
        #else
        let d = NSMutableData()
        var boks = CGRect(x: 0, y: 0, width: 420, height: 595)
        guard let forbruker = CGDataConsumer(data: d), let c = CGContext(consumer: forbruker, mediaBox: &boks, nil) else { return Data() }
        c.beginPDFPage(nil)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
        ("TESTBUTIKKEN\nOppdiktet kvittering \(id)\n\nTotalt NOK    \(belop)" as NSString).draw(in: CGRect(x: 40, y: 50, width: 340, height: 500), withAttributes: [.font: NSFont.systemFont(ofSize: 20), .foregroundColor: NSColor.black])
        NSGraphicsContext.restoreGraphicsState()
        c.endPDFPage(); c.closePDF()
        return d as Data
        #endif
    }
}

/// Viser skjermen som er bedt om. De fem fanene vises med appens egen Hovedvisning; undersidene ligger oppå riktig fane.
struct SkjermbildeRot: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var web: FikenWeb
    @EnvironmentObject var m: SuperforingModell
    @EnvironmentObject var kb: KlareBilagModell
    @EnvironmentObject var disk: GoogleDisk
    @ObservedObject private var kurs = KursModell.delt
    @StateObject private var utlegg = UtleggModell()
    @State private var klar = false
    @State private var apen = false
    @State private var ark = false
    private let navn = Skjermbilde.navn

    private static let faner: [String: Store.Fane] = ["superforing": .superforing, "regnskap": .fiken, "innboks": .innboks, "salg": .salg, "oppfolging": .oversikt,
                                                      "feil": .superforing, "angre": .innboks, "melding": .salg]
    private var fane: Store.Fane? { Self.faner[navn.replacingOccurrences(of: "-tom", with: "").replacingOccurrences(of: "-mag", with: "")] }

    var body: some View {
        if let fane {
            Hovedvisning()
                .onAppear { store.fane = fane }
                .task {
                    try? await Task.sleep(for: .seconds(4))
                    if navn == "angre" { store.angre = .init(tekst: "«Faktura fra Nordre Prøvedalen Konferansehotell» er slettet") {} }
                    if navn == "melding" { store.melding = "Fakturaen er sendt til Norsk Testførerforbund, og kvitteringen for hotellet ligger ved." }
                }
        } else {
            TabView {
                Tab("Superføring", systemImage: "bolt.shield.fill") {
                    NavigationStack {
                        List {}.navigationTitle("Superføring")
                            .navigationDestination(isPresented: $apen) { side }
                            .navigationDestination(for: Banklinje.self) { BanklinjeView(linje: $0) }
                    }
                }
                Tab("Regnskap", systemImage: "building.columns") { Text("") }
                Tab("Innboks", systemImage: "tray") { Text("") }
                Tab("Salg", systemImage: "doc.text") { Text("") }
                Tab("Oppfølging", systemImage: "chart.bar.doc.horizontal") { Text("") }
            }
            .sheet(isPresented: $ark) { arket.arkStorrelse() }
            .task { await hent() }
        }
    }

    private func hent() async {
        await web.sjekk()
        await store.last()
        await m.last()
        await m.hentAndre(unntatt: m.valgt?.id ?? 0)
        await BilagInfoLager.delt.hent()
        await KvitteringSaker.delt.last()
        await KIKonto.delt.hent()
        if navn.hasPrefix("klarebilag") { await kb.finn(store: store, web: web, sm: m, disk: disk) }
        if navn.hasPrefix("kurs") || navn.hasPrefix("butikk") || navn.hasPrefix("ferdige") || navn.hasPrefix("annen") || navn.hasPrefix("send") || navn.hasPrefix("lagutkast") {
            await kurs.last(web: web, disk: disk, data: store.data)
        }
        if navn.hasPrefix("utlegg") { await utlegg.last(web: web, kontoer: m.kontoer) }
        if navn == "fikenut" { web.innlogget = false }
        klar = true
        var t = Transaction(); t.disablesAnimations = true
        withTransaction(t) { if Self.arkene.contains(navn) { ark = true } else { apen = true } }
    }

    private static let arkene: Set<String> = ["paminnelse", "editor", "editor-a", "nyeditor", "sendfaktura", "editor-dyr", "leggtilalle", "innstillinger", "kvitteringark", "lagutkast", "bilagdato", "belop"]

    private func linje(_ id: Int) -> Banklinje { m.linje(id) ?? m.samlet[0] }
    private func kurset(_ start: String) -> Kurs? { kurs.kurs.first { isoTekst($0.start) == start } }

    @ViewBuilder private var side: some View {
        if klar {
            switch navn {
            case "fikenut": SuperforingInnhold()
            case "linje-bilag": BanklinjeView(linje: linje(101))
            case "linje-koble": BanklinjeView(linje: linje(102))
            case "linje-klar": BanklinjeView(linje: linje(103))
            case "linje-mangler": BanklinjeView(linje: linje(111))
            case "linje-ut": BanklinjeView(linje: linje(106))
            case "linje-betaling": BanklinjeView(linje: linje(105))
            case "linje-valuta": BanklinjeView(linje: linje(107))
            case "linje-vipps": BanklinjeView(linje: linje(109))
            case "linje-inn": BanklinjeView(linje: linje(108))
            case "okt-klar": OktView(start: OktStart(type: .klare, ider: [103, 102, 105])) { _ in }
            case "okt-mangler": OktView(start: OktStart(type: .trenger, ider: [106, 111])) { _ in }
            case "okt-ferdig": OktFerdig(type: .klare, fort: 7, hoppet: 2, startMaaned: "2026-09") { _ in }
            case "okt-maaned": OktFerdig(type: .bilag, fort: 12, hoppet: 0, startMaaned: "2026-08") { _ in }
            case "klarebilag": KlareBilagOkt(start: KlareBilagStart(bilag: kb.klare)) { _ in }
            case "alle": Banklinjeliste(tittel: "Alle linjer", alltidAlleKontoer: true) { _ in }
            case "banksaldo": BankavstemmingView()
            case "fest": FestVedleggView()
            case "vipps": VippsSamleView()
            case "lesselv": LesSelvView()
            case "grundig": GrundigKISjekkView()
            case "utenbetaling": UtenBetalingView()
            case "kontingent": KontingentView(dato: "2026-12-03", linjer: [linje(112), linje(113)])
            case "kurs": KursOversikt()
            case "kurs-liste": if let k = kurset("2026-10-14") { KursView(kurs: k).environmentObject(kurs) } else { Text("Fant ikke kurset") }
            case "kurs-lonn": if let k = kurset("2026-11-11") { KursView(kurs: k).environmentObject(kurs) } else { Text("Fant ikke kurset") }
            case "ferdigekurs": FerdigeKurs(kurs: kurs.kurs.filter { kurs.ferdig($0) }).environmentObject(kurs)
            case "butikk": KvitteringButikkView(navn: kurs.manglerKvittering(sm: m).first?.navn ?? "").environmentObject(kurs)
            case "annenvf": AnnenViderefakturering().environmentObject(kurs)
            case "kjop": KjopDetaljView(k: store.data.a_betale[0])
            case "kjop-langt": KjopSide(v: Viderefakturering(id: 602, handel: 8203, kundeId: 1, kundeNavn: "Norsk Testførerforbund", dato: "2026-10-30", beskrivelse: "Hotell listekurs Kari Testesen, Ola Testmann, Per Prøve og Anne Eksempel", netto: 48900), kursType: "listekurs", ikkeKurset: {}, ikkeViderefakturer: {})
            case "ubetalt": FakturaOppfolgingView(u: store.data.utestaende[0])
            case "ubetalt-langt": FakturaOppfolgingView(u: store.data.utestaende[1])
            case "ikkeforfalt": IkkeForfaltView(fakturaer: store.data.utestaende.filter { !$0.forfalt })
            case "utlegg", "utlegg-tom": UtleggView(m: utlegg)
            case "utlegg-person": UtleggPersonView(navn: "Ola Testmann", krav: utlegg.krav.filter { $0.person == "Ola Testmann" }, m: utlegg)
            case "utlegg-ett": UtleggDetaljView(u: utlegg.krav.last!, m: utlegg)
            case "soknad": SoknadView(soknad: store.soknader[0])
            case "kvitteringsak": KvitteringSakView(sakId: 1)
            case "kvitteringepost": KvitteringEpostView(sak: KvitteringSaker.delt.saker[0]) { _ in }
            case "bokfor": BokforView(kilde: .fiken(store.data.innboks[2]))
            case "bokfor-utlegg": BokforView(kilde: .fiken(store.data.innboks[3]), forhand: { var f = Forhandsutfylling(filnavn: "Lunsj listekurs"); f.leverandor = 5; f.belop = 890; f.dato = "2026-10-14"; return f }())
            case "bokfor-epost": BokforView(kilde: .epost(store.data.epost[1], store.data.epost[1].vedlegg![0]))
            case "nyfaktura": NyFakturaView()
            case "faktura": FakturaDetalj(f: store.data.salg[2])
            case "kunde": KundeView(kunde: .init(id: "2", navn: "Prøvebyen Fagforening", kundeId: 2, fakturaer: store.data.salg.filter { $0.kunde_id == 2 }))
            case "bilagfil": FikenBilagVisning(sti: "/filer/8001", navn: "Faktura Papirhuset")
            default: Text("Ukjent skjerm \(navn)")
            }
        }
    }

    /// Store beløp og lang varelinje (etterkontroll 25.12, utkast-pris-kuttes)
    private static var dyrtUtkast: Any {
        var u = Skjermbilde.data["utkasthent"] as? [String: Any] ?? [:]
        u["linjer"] = [["tekst": "Leie av konferanserom med bevertning og teknisk utstyr for hele helgen", "antall": 1, "enhetspris": 124900.5, "mva": "OUTSIDE", "konto": "3900", "nr": 0],
                       ["tekst": "Genser", "antall": 120, "enhetspris": 4900, "mva": "OUTSIDE", "konto": "3900", "nr": 1]]
        return u
    }

    @ViewBuilder private var arket: some View {
        switch navn {
        case "paminnelse": PaminnelseView(u: store.data.utestaende[0])
        case "nyeditor": FakturaEditor(mal: FakturaMal(kundeId: nil))
        case "editor", "editor-a": FakturaEditor(mal: FakturaMal(utkast: J(Skjermbilde.data["utkasthent"])))
        case "editor-dyr": FakturaEditor(mal: FakturaMal(utkast: J(Self.dyrtUtkast)))
        case "sendfaktura": SendFakturaView(kilde: SendFakturaKilde(hva: .faktura(id: 9106)))
        case "leggtilalle": LeggTilAlleView(kandidater: m.samlet.filter { !$0.ignorert })
        case "innstillinger": InnstillingerView()
        case "kvitteringark": KvitteringArk(f: .lag(linje(106), mottaker: "Kari Testesen", epost: "kari@example.com"))
        case "lagutkast":
            let l = kurset("2026-10-14").map { kurs.klar($0) } ?? []
            KursUtkastView(kurs: kurset("2026-10-14"), kundeId: 1, kundeNavn: "Norsk Testførerforbund", linjer: l).environmentObject(kurs)
        case "bilagdato": BilagDatoArk(b: BilagVis.fra(store.data.innboks[2], lager: BilagInfoLager.delt)) { _ in }
        default: Text("Ukjent ark \(navn)")
        }
    }
}

/// Superføring uten egen NavigationStack rundt (den ligger alt i en), for «ikke innlogget i Fiken»
private struct SuperforingInnhold: View { var body: some View { SuperforingView() } }
#endif
