import Felles
import SwiftUI
import AppKit

struct HjemMacApp: App {
    @StateObject private var store = Store.shared
    @StateObject private var data = MacData.shared
    @StateObject private var varsler = Varsler.shared
    @StateObject private var synk = Synk.shared
    @AppStorage("menylinje") private var menylinje = true

    init() {
        Krasjrapport.start(app: "hjem")
        // Feilloggen sender med Tors innlogging, så databasen merker radene som hans (app_feil.fra_eier, 21.12.2026)
        Feillogg.tilgang = { try? await API.shared.token() }
        Store.koblHandle()
        Synk.shared.start()
    }

    var body: some Scene {
        Window("Hjem", id: "hoved") {
            HovedVindu()
                .environmentObject(store)
                .environmentObject(data)
                .environmentObject(synk)
                .frame(minWidth: 820, minHeight: 560)
                .feiring()   // grønn helskjerm når noen trykker på en knapp hjemme (Tor 21.12.2026)
        }
        .defaultSize(width: 1180, height: 780)
        .commands { HjemKommandoer(store: store, synk: synk) }

        Settings {
            InnstillingerVindu()
                .environmentObject(store)
                .environmentObject(data)
                .environmentObject(varsler)
        }

        MenuBarExtra("Hjem", systemImage: "house.fill", isInserted: $menylinje) {
            Menylinje()
                .environmentObject(store)
                .environmentObject(data)
                .environmentObject(synk)
        }
        .menuBarExtraStyle(.window)
    }
}

/// Henter alt hvert 20. sekund så lenge appen kjører (også uten vindu, fra menylinjen).
@MainActor
final class Synk: ObservableObject {
    static let shared = Synk()
    @Published var henter = false
    @Published var visNyBeskjed = false
    @Published var valgt: Seksjon? = .oversikt
    private var startet = false

    func start() {
        guard !startet else { return }
        startet = true
        Varsler.shared.start()
        WifiVakt.shared.start()
        FeiringLive.shared.start(token: { try? await API.shared.token() }, endret: { await MacData.shared.lastOppgaver() })
        Task {
            while !Task.isCancelled {
                await oppdater()
                // Hvert 20. sekund bare mens Tor har Hjem framme; ellers hvert minutt som iPhone. Før gikk alt hvert
                // 20. sekund hele døgnet, også bare med menylinja (ytelsesgjennomgang 22.12.2026, yt-hjem-2).
                try? await Task.sleep(for: .seconds(NSApp.isActive ? 20 : 60))
            }
        }
        NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in
            Task { @MainActor in await Synk.shared.oppdater() }
        }
        // Avsluttes appen mens angre-boblen står, legges slettingen i køen på disk først (feiljakt gj-b22-01).
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { _ in
            // En avkryssing i angre-vinduet er alt husket på disk og sendes ved neste start (fl-hjem-01)
            MainActor.assumeIsolated { _ = Store.shared.leggSlettingIKo() }
        }
    }

    /// `vis`: Tor trykket selv på Oppdater – bare da vises «Oppdaterer …». Bakgrunnsrundene blinket teksten i
    /// sidepanelet hvert 20. sekund og tegnet alt som følger Synk på nytt (yt-hjem-2).
    private var opptatt = false
    func oppdater(vis: Bool = false) async {
        guard !opptatt, Store.shared.innlogget else { return }
        opptatt = true
        if vis { henter = true }
        defer { opptatt = false; if henter { henter = false } }
        await Store.shared.last()
        Varsler.shared.sjekk(Store.shared)
        // Sparing, julegaver, Home Assistant og kalender bare når et vindu faktisk vises (gk-hjem-07: før hvert
        // 20. sekund døgnet rundt, også bare med menylinja). Julegavearket og sparingen høyst hvert 5. minutt.
        let synlig = NSApp.windows.contains { $0.isVisible && !$0.isMiniaturized && $0.occlusionState.contains(.visible) && $0.canBecomeMain }
        if synlig { await MacData.shared.lastAlt(trykk: vis) } else { await MacData.shared.lastOppgaver() }
    }
}

struct HjemKommandoer: Commands {
    @ObservedObject var store: Store
    @ObservedObject var synk: Synk

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("Ny beskjed") { synk.visNyBeskjed = true }
                .keyboardShortcut("n", modifiers: [.command, .shift])
        }
        CommandGroup(after: .undoRedo) {
            Button("Angre sletting") { store.angreSletting() }
                .keyboardShortcut("z", modifiers: [.command, .option])
                .disabled(store.angreRad == nil)
        }
        CommandMenu("Vis") {
            ForEach(Array(Seksjon.allCases.enumerated()), id: \.element) { i, s in
                if i < 9 {
                    Button(s.navn) { synk.valgt = s }
                        .keyboardShortcut(KeyEquivalent(Character("\(i + 1)")), modifiers: .command)
                } else {
                    Button(s.navn) { synk.valgt = s }
                }
            }
            Divider()
            Button("Oppdater") { Task { await synk.oppdater(vis: true) } }
                .keyboardShortcut("r")
        }
    }
}

// MARK: - Skjermbildeprøven (BARE i grenen skjermbilder-mac/hjem). Alt er oppdiktet, ingenting snakker med nettet.

@main
enum Start {
    @MainActor static func main() { if Skjermtest.paa { SkjermtestApp.main() } else { HjemMacApp.main() } }
}

@MainActor
enum Skjermtest {
    nonisolated static let fullt: String? = {
        let a = ProcessInfo.processInfo.arguments
        guard let i = a.firstIndex(of: "-skjermbilde"), i + 1 < a.count else { return nil }
        return a[i + 1]
    }()
    nonisolated static var paa: Bool { fullt != nil }
    nonisolated static var navn: String { fullt ?? "" }
    nonisolated static func stopp() async throws { if paa { try await Task.sleep(for: .seconds(3600)); throw APIError.notLoggedIn } }

    static func om(_ timer: Double) -> Date { Date().addingTimeInterval(timer * 3600) }
    static func dagOm(_ d: Int) -> String { Dato.dag(Calendar.current.date(byAdding: .day, value: d, to: Date())!) }

    static func rad(_ liste: String, _ tekst: String, _ frist: String? = nil, done: Bool = false, nr: Int = 0) -> ListeRad {
        ListeRad(id: "\(liste)-\(tekst)", liste: liste, tekst: tekst, frist: frist, hvem: nil, done: done, done_at: done ? Dato.iso(om(-0.2)) : nil,
                 laget_av: "Kari", created_at: Dato.iso(om(-10 + Double(nr) * 0.01)))
    }
    static let blomst = Tegning(w: 4, h: 3, strokes: [
        Strek(c: "#ff2d55", w: 8, p: (0...40).map { (i: Int) -> [Double] in let t = Double(i) / 40 * 2 * .pi; return [0.5 + 0.14 * cos(t), 0.35 + 0.18 * sin(t), 0.5] }),
        Strek(c: "#34c759", w: 8, p: [[0.5, 0.53, 0.5], [0.49, 0.7, 0.5], [0.5, 0.95, 0.5]]),
        Strek(c: "#000000", w: 6, p: [[0.1, 0.9, 0.5], [0.3, 0.92, 0.5], [0.9, 0.9, 0.5]]),
    ])
    static func beskjed(_ id: String, _ fra: String, _ tekst: String?, _ t: Tegning? = nil, timer: Double, sett: Bool = true) -> Beskjed {
        Beskjed(id: id, fra: fra, til: "Alle", tekst: tekst, tegning: t, sett_at: sett ? Dato.iso(om(timer + 0.1)) : nil, arkivert: false, created_at: Dato.iso(om(timer)))
    }
    static func vaer(_ kode: [String]) -> Vaer {
        let start = Calendar.current.dateInterval(of: .hour, for: Date())!.start
        return Vaer(hentet: Date(), lat: 60, lon: 10, timer: (0..<50).map { i in
            Vaer.Time(tid: start.addingTimeInterval(Double(i) * 3600), temp: -12 + 5 * sin(Double(i) / 4), vind: 7,
                      symbol: kode[(i / 3) % kode.count], nedbor: i > 1 && i % 5 < 3 ? 1.4 : 0) })
    }
    static let handleFaa = ["Melk", "Egg", "Kaffe", "Kattemat"]
    static let handleMye = ["Melk", "Egg", "Laktosefri kremfløte til julekaka", "Toalettpapir", "Grovbrød uten nøtter fra bakeriet på hjørnet",
                            "Oppvasktabletter", "Appelsinjuice", "Batterier AA og AAA til fjernkontrollene", "Bananer", "Ost", "Smør", "Tomater på boks", "Pasta", "Havregryn"]
    static let huskeMye = ["Hente pakken på posthuset før de stenger klokka seksten", "Vanne plantene i stua, på kjøkkenet og i vinterhagen", "Søppel ut",
                           "Ringe rørleggeren om lekkasjen under kjøkkenbenken", "Ta med gymtøy", "Betale regninga", "Levere bøkene på biblioteket",
                           "Kjøpe gave", "Bestille time", "Skru ned varmen"]
    static let oppgaver: [Oppgave] = [
        Oppgave(id: "1", t: "Støvsuge stua", p: "hjem", d: dagOm(0), dropped: false),
        Oppgave(id: "2", t: "Skifte pære i gangen og se etter hvorfor den ryker så ofte", p: "hjem", d: dagOm(-4), dropped: false),
        Oppgave(id: "3", t: "Rydde boden", p: "hjem", d: dagOm(3), dropped: false),
        Oppgave(id: "4", t: "Finne ny lampe", p: "hjem", d: nil, dropped: false),
        Oppgave(id: "5", t: "Male gjerdet mot nabotomta og stakittet ved innkjørselen", p: "hjem", d: dagOm(40), dropped: false),
    ]
    static var sparing: SparingData {
        let h = (0..<52).map { i in SparingData.Punkt(dato: dagOm((i - 51) * 7), sum: 80_000 + Double(i) * 1_100 + (i % 6 == 0 ? 3000 : 0),
                                                       kontoer: ["a": 50_000 + Double(i) * 900, "b": 30_000 + Double(i) * 200]) }
        return SparingData(kontoer: [.init(id: "a", navn: "Bufferkonto", saldo: 95_900), .init(id: "b", navn: "Felles sparekonto til oppussing av bad og kjøkken", saldo: 1_240_200)], historikk: h)
    }
    static let mal: [Sparemal] = [
        Sparemal(id: "m1", navn: "Platting", konto: "a", belop: 150_000, dato: dagOm(120)),
        Sparemal(id: "m2", navn: "Nytt kjøkken med benkeplate i stein og nye hvitevarer", konto: "b", belop: 1_500_000, dato: dagOm(400)),
        Sparemal(id: "m3", navn: "Sykkel", konto: "a", belop: 20_000, dato: nil),
        Sparemal(id: "m4", navn: "Ferie", konto: "a", belop: 120_000, dato: dagOm(-30)),
    ]
    static let gaver: [JulegaveRad] = [
        JulegaveRad(gruppe: "Familien", navn: "Kari", gave: "Ullsokker", kjopt: true, rad: 2, kol: 3),
        JulegaveRad(gruppe: "Familien", navn: "Ola", gave: "Kokebok om surdeigsbrød og en stor deigbolle med lokk", kjopt: false, rad: 3, kol: 3),
        JulegaveRad(gruppe: "Familien", navn: "Tante Ingeborg og onkel Fredrik", gave: "", kjopt: false, rad: 4, kol: 3),
        JulegaveRad(gruppe: "Venner", navn: "Per", gave: "Vin", kjopt: false, rad: 2, kol: 6),
        JulegaveRad(gruppe: "Venner", navn: "Pål", gave: "Spill", kjopt: true, rad: 3, kol: 6),
    ]
    static let hus: [HAEntitet] = [
        HAEntitet(id: "light.stue", state: "on", navn: "Stue", attr: ["brightness": .n(180)]),
        HAEntitet(id: "light.kjokken", state: "off", navn: "Kjøkkenbenk", attr: nil),
        HAEntitet(id: "light.gang", state: "on", navn: "Taklampa i gangen oppe", attr: nil),
        HAEntitet(id: "light.sov", state: "off", navn: "Soverom", attr: nil),
        HAEntitet(id: "light.bad", state: "off", navn: "Bad", attr: nil),
        HAEntitet(id: "vacuum.robot", state: "cleaning", navn: "Robot", attr: ["battery_level": .n(64)]),
        HAEntitet(id: "climate.bil", state: "off", navn: "Bil", attr: ["current_temperature": .n(-3)]),
        HAEntitet(id: "sensor.model_battery_level", state: "71", navn: "Batteri", attr: nil),
        HAEntitet(id: "media_player.stue", state: "playing", navn: "Høyttaler i stua", attr: ["media_title": .s("Oppdiktet sang med ganske langt navn"), "media_artist": .s("Testorkesteret"), "volume_level": .n(0.4)]),
        HAEntitet(id: "script.lydbok", state: "off", navn: "Lydbok", attr: nil),
    ]
    static func hendelse(_ t: String, _ start: Date, _ timer: Double, heldag: Bool = false, _ f: Color = .blue) -> Hendelse {
        Hendelse(id: t, tittel: t, start: start, slutt: start.addingTimeInterval(timer * 3600), heldag: heldag, farge: f, kalender: "Test")
    }

    static func klargjor() {
        guard paa else { return }
        let d = UserDefaults.standard, s = Store.shared, m = MacData.shared, n = navn
        d.removeObject(forKey: "hjem.ventendeFullforinger")
        d.removeObject(forKey: "email")
        s.innlogget = !n.hasPrefix("innlogging")
        s.visning = n.hasPrefix("vegg") ? "vegg" : "auto"
        let mye = n.contains("mye"), tom = n.contains("tom")
        s.sted = tom ? nil : Sted(lat: 60, lon: 10, navn: "Hjemme")
        s.vaer = tom || n.contains("vaerfeil") ? nil : vaer(mye ? ["heavysnowshowersandthunder_day", "lightsleetshowers_night"] : ["lightrain", "partlycloudy_day", "cloudy", "clearsky_night"])
        s.vaerFeil = n.contains("vaerfeil") ? "nett -1009" : nil
        if n.contains("regnna"), var v = s.vaer { for i in v.timer.indices { v.timer[i].nedbor = i == 0 ? 1.4 : 0 }; s.vaer = v }
        let handle = tom ? [] : mye ? handleMye : handleFaa
        HandleLager.felles.settTest(handle, kjente: tom ? [] : ["Brød", "Yoghurt naturell med vanilje", "Løk"])
        var l = handle.enumerated().map { rad("handle", $1, nr: $0) }
        if !tom {
            let h = mye ? huskeMye : ["Søppel ut", "Ta med paraply"]
            l += h.enumerated().map { rad("huske", $1, dagOm(0), nr: $0) }
            l += [rad("huske", "Skifte dekk", dagOm(1), nr: 30), rad("huske", "Dugnad i borettslaget med kaffe og vafler etterpå", dagOm(9), nr: 31),
                  rad("huske", "Ingen dato på denne", nil, nr: 32), rad("huske", "Mate katten", dagOm(0), done: true, nr: 33)]
        }
        s.liste = l
        var b: [Beskjed] = []
        if mye {
            b.append(beskjed("b1", "Kari", "Husk at rørleggeren kommer mellom åtte og tolv i morgen, nøkkelen ligger under den blå blomsterpotta ved bakdøra, og katten må holdes inne til han er ferdig.", blomst, timer: -0.5, sett: false))
            b.append(beskjed("b2", "Ola", nil, blomst, timer: -30))
            b.append(beskjed("b3", "Kari", "God tur!", timer: -80))
            b.append(beskjed("b4", "Ola", "Middag i ovnen", timer: -100))
        } else if !tom {
            b.append(beskjed("b1", "Kari", "Kommer hjem klokka fem", timer: -0.5, sett: false))
            b.append(beskjed("b2", "Ola", nil, blomst, timer: -30))
        }
        if mye, b.count > 2 {
            let igar = Calendar.current.date(byAdding: .day, value: -1, to: Calendar.current.startOfDay(for: Date()))!
            b[2].created_at = Dato.iso(igar.addingTimeInterval(3 * 3600 + 2 * 60))
        }
        if n.contains("klokke"), !b.isEmpty { b[0].created_at = Dato.iso(Calendar.current.startOfDay(for: Date()).addingTimeInterval(7 * 60)) }
        s.beskjeder = b
        m.festede = Festede(ids: ["4"], hjem: true)
        m.oppgaver = tom ? [] : oppgaver
        m.sparing = n.contains("feil") ? .feil("Noe gikk galt. Prøv igjen. (HTTP 503)") : .klar(sparing)
        m.sparemal = tom ? [] : mal
        m.jul = n.contains("feil") ? .feil("Ingen nett. Prøv igjen når du er på nett.") : n.contains("ikkeoppsatt") ? .ikkeOppsatt : .klar(gaver)
        m.ha = n.contains("feil") ? .feil("Det tok for lang tid å få svar. Prøv igjen.") : n.contains("ikkeoppsatt") ? .ikkeOppsatt : .klar(hus)
        m.kalenderTilgang = !n.contains("ingentilgang")
        let ig = Calendar.current.startOfDay(for: Date()), im = ig.addingTimeInterval(86400)
        var h: [Hendelse] = []
        func legg(_ t: String, _ dag: Date, _ kl: Double, _ timer: Double) { h.append(hendelse(t, dag.addingTimeInterval(kl * 3600), timer)) }
        if !tom {
            h.append(hendelse("Juleferie", ig.addingTimeInterval(-2 * 86400), 24 * 6 - 0.01, heldag: true, .green))
            if mye { legg("Foreldremøte på skolen i den store salen i andre etasje", ig, 22, 1.5) }
            legg("Middag hos Kari og Ola", ig, 23, 0.9)
            legg("Tannlege", im, 8, 1)
            if mye { legg("Trening", im, 10.5, 1); legg("Verksted", im, 12, 1); legg("Lunsj", im, 13, 1); legg("Kor", im, 17, 1); legg("Kino", im, 20, 2) }
        }
        m.hendelser = h
        if n.contains("frakoblet") { s.settFrakobletTest() }
        if n.contains("feilbanner") {
            s.feil = HjemFeil(tjeneste: "Lagring på serveren", kode: "HTTP 503", tekst: "En endring kunne ikke lagres. Noe gikk galt. Prøv igjen.", prov: {})
        }
        if n.contains("angre") { m.angreOppgave = oppgaver[1] }
    }
}

struct SkjermtestApp: App {
    @NSApplicationDelegateAdaptor(SkjermDelegat.self) private var delegat
    var body: some Scene { Settings { EmptyView() } }
}

/// Eget vindu: scenen til appen åpnes ikke når den startes fra byggetjenesten
@MainActor
final class SkjermDelegat: NSObject, NSApplicationDelegate {
    private var vindu: NSWindow?
    func applicationDidFinishLaunching(_ n: Notification) {
        NSApp.setActivationPolicy(.accessory)
        NSApp.appearance = NSAppearance(named: ProcessInfo.processInfo.arguments.contains("Dark") ? .darkAqua : .aqua)
        Skjermtest.klargjor()
        let rot = SkjermtestRot()
            .environmentObject(Store.shared).environmentObject(MacData.shared)
            .environmentObject(Synk.shared).environmentObject(Varsler.shared)
        let c = NSHostingController(rootView: rot)
        c.sceneBridgingOptions = [.toolbars, .title]
        let w = NSWindow(contentViewController: c)
        w.styleMask = [.titled, .closable, .resizable]
        w.isReleasedWhenClosed = false
        w.setContentSize(c.sizeThatFits(in: CGSize(width: 1180, height: 1600)))
        w.setFrameOrigin(NSPoint(x: -20000, y: -20000))
        w.orderFrontRegardless()
        vindu = w
        SkjermProve.tegn(etter: 4)
    }
}

/// Kjører de rettede funksjonene med kjente tall og viser svarene (etterkontroll 25.12)
@MainActor
enum LogikkProve {
    static var linjer: [String] {
        var l: [String] = []
        for t in ["25.000", "25 000", "25000,50", "1.500.000", "25.000,50", "25,000", "25.5", ""] { l.append("tilBelop(\"\(t)\") = \(MalArk.tilBelop(t))") }
        let cal = Calendar.current
        let naa = Date(), time = cal.dateInterval(of: .hour, for: naa)!.start
        for n in [0, 1] {
            let v = Vaer(hentet: naa, lat: 60, lon: 10, timer: (0..<4).map { Vaer.Time(tid: time.addingTimeInterval(Double($0) * 3600), temp: 1, vind: 1, symbol: "rain", nedbor: $0 == n ? 1 : 0) })
            l.append("varsel, regn bare i time +\(n) = \(VaerHjelp.varsel(v) ?? "ingen")")
        }
        let ig = cal.startOfDay(for: naa)
        let dag = { (d: Int) in cal.date(byAdding: .day, value: d, to: ig)! }
        let tur = Hendelse(id: "t", tittel: "Tur", start: dag(0).addingTimeInterval(14 * 3600), slutt: dag(2).addingTimeInterval(10 * 3600), heldag: false, farge: .blue, kalender: "x")
        let kveld = Hendelse(id: "k", tittel: "Kveld", start: dag(0).addingTimeInterval(22 * 3600), slutt: dag(1), heldag: false, farge: .blue, kalender: "x")
        let heldag = Hendelse(id: "h", tittel: "Ferie", start: dag(0), slutt: dag(2).addingTimeInterval(-1), heldag: true, farge: .blue, kalender: "x")
        for (n, h) in [("tur d0 14 - d2 10", tur), ("kveld d0 22-24", kveld), ("heldag d0-d1", heldag)] {
            l.append(n + ": gjelder d0..d3 = " + (0..<4).map { h.gjelder(dag($0)) ? "J" : "N" }.joined() + ", hele = " + (0..<4).map { h.heleDagen(dag($0)) ? "J" : "N" }.joined())
        }
        l.append("strek #000000 mørk = \(strekFarge("#000000", mork: true) == .white ? "hvit" : "uendret"), #ff2d55 = \(strekFarge("#ff2d55", mork: true) == .white ? "hvit" : "uendret")")
        l.append("naar 03:02 i dag = " + Dato.naar(Dato.iso(ig.addingTimeInterval(3 * 3600 + 2 * 60))))
        for d in [-30, 3, 60, 400] { l.append("frist om \(d) d = " + Dato.fristTekst(Dato.dag(dag(d)))) }
        return l
    }
}

struct SkjermtestRot: View {
    private var n: String { Skjermtest.navn }
    var body: some View {
        innhold
    }
    @ViewBuilder private var innhold: some View {
        if n.hasPrefix("oversikt") { HovedVindu().frame(width: 1180, height: n.contains("hoy") ? 1500 : 860) }
        else if n.hasPrefix("kalender") { KalenderView().frame(width: 800, height: 800) }
        else if n.hasPrefix("sparing") { SparingView().frame(width: 800, height: 860) }
        else if n == "mal-nytt" { MalArk(mal: Sparemal(konto: "alle")) }
        else if n == "mal-endre" { MalArk(mal: Skjermtest.mal[1]) }
        else if n.hasPrefix("julegaver") { JulegaverView().frame(width: 700, height: 600) }
        else if n.hasPrefix("huset") { HusetView().frame(width: 900, height: 860) }
        else if n.hasPrefix("fest") { FestArk() }
        else if n.hasPrefix("beskjeder") { BeskjederView().frame(width: 700, height: 800) }
        else if n == "nybeskjed" { NyBeskjedArk() }
        else if n.hasPrefix("innstillinger") { InnstillingerVindu() }
        else if n.hasPrefix("menylinje") { Menylinje().frame(width: 340) }
        else if n == "logikk" { VStack(alignment: .leading, spacing: 4) { ForEach(LogikkProve.linjer, id: \.self) { Text($0).font(.system(size: 13, design: .monospaced)) } }.padding(20).frame(width: 760, height: 560, alignment: .topLeading) }
        else { Text("ukjent: \(n)") }
    }
}

@MainActor
enum SkjermProve {
    static func tegn(etter sekunder: Double = 3) {
        NSApp.setActivationPolicy(.accessory)
        for v in NSApp.windows { v.setFrameOrigin(NSPoint(x: -20000, y: -20000)) }
        DispatchQueue.main.asyncAfter(deadline: .now() + sekunder) {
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
}
