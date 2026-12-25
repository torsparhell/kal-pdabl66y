import Felles
import SwiftUI

/// Skjermbilderunden 25.12.2026 – finnes BARE i grenen skjermbilder/hjem, aldri på main.
/// Startes med -skjermbilde <navn>. Alt er oppdiktet, og ingenting snakker med nettet (API.rest/funksjon/token står stille).
/// «-s1», «-s2» … bakerst i navnet: rull så mange skjermer ned.
@MainActor
enum Skjermtest {
    nonisolated static let fullt: String? = {
        let a = ProcessInfo.processInfo.arguments
        guard let i = a.firstIndex(of: "-skjermbilde"), i + 1 < a.count else { return nil }
        return a[i + 1]
    }()
    nonisolated static var paa: Bool { fullt != nil }
    nonisolated static var rull: Int {
        guard let f = fullt, let r = f.range(of: "-s[0-9]$", options: .regularExpression) else { return 0 }
        return Int(f[r].dropFirst(2)) ?? 0
    }
    nonisolated static var navn: String {
        guard let f = fullt else { return "" }
        guard let r = f.range(of: "-s[0-9]$", options: .regularExpression) else { return f }
        return String(f[..<r.lowerBound])
    }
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

    /// Legger inn dataene før første tegning
    static func klargjor() {
        guard paa else { return }
        let d = UserDefaults.standard, s = Store.shared, m = MacData.shared, n = navn
        d.set(n.contains("huskeliste") || n == "velg-dato" ? "huske" : "handle", forKey: "valgtListe")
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
        if n.contains("angre") {
            if n.contains("gjoremal") { m.angreOppgave = oppgaver[1] }
            else if n.contains("sparing") { m.angreSparemal = SlettetSparemal(mal: mal[1], plass: 1) }
            else { s.angreRad = rad("huske", huskeMye[0]) }
        }
        if n == "feiring" {
            Task { for i in 0..<14 { Feiring.shared.vis(rad: ["feires": NSNumber(value: 50), "id": "f\(i)", "label": "Tømte oppvaskmaskinen"]); try? await Task.sleep(for: .milliseconds(600)) } }
        }
        if n.contains("liggende") {
            Task { for _ in 0..<3 { try? await Task.sleep(for: .milliseconds(600))
                (UIApplication.shared.connectedScenes.first as? UIWindowScene)?.requestGeometryUpdate(.iOS(interfaceOrientations: .landscapeRight)) } }
        }
        Task { try? await Task.sleep(for: .seconds(3)); tegn() }
        if rull > 0 {
            Task { for _ in 0..<4 { try? await Task.sleep(for: .milliseconds(500)); rullNed() } }
        }
    }

    /// Reserve når simctl ikke gir et bilde: appen tegner vinduene sine selv.
    static func tegn() {
        let vinduer = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows).filter { !$0.isHidden }
        guard let v = vinduer.first else { return }
        let f = UIGraphicsImageRendererFormat(); f.scale = 2
        let b = UIGraphicsImageRenderer(bounds: v.bounds, format: f).image { _ in vinduer.forEach { $0.drawHierarchy(in: $0.bounds, afterScreenUpdates: true) } }
        let dok = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        try? b.jpegData(compressionQuality: 0.8)?.write(to: dok.appendingPathComponent("app.jpg"), options: .atomic)
    }

    /// Ruller den største rullbare flata i det øverste vinduet ned `rull` skjermer
    static func rullNed() {
        let vinduer = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
        var funnet: [UIScrollView] = []
        func let_(_ v: UIView) {
            if let s = v as? UIScrollView, s.contentSize.height > s.bounds.height * 0.9, s.bounds.height > 250, !v.isHidden { funnet.append(s) }
            v.subviews.forEach(let_)
        }
        vinduer.forEach(let_)
        guard let s = funnet.last else { return }
        let i = s.adjustedContentInset, synlig = s.bounds.height - i.top - i.bottom
        let maks = s.contentSize.height + i.bottom - s.bounds.height
        s.setContentOffset(CGPoint(x: s.contentOffset.x, y: max(-i.top, min(maks, -i.top + synlig * 0.88 * CGFloat(rull)))), animated: false)
    }
}

extension View {
    /// Arket åpnes over den ekte forsiden, som i bruk
    func testark<V: View>(_ vis: Bool, @ViewBuilder _ v: @escaping () -> V) -> some View { modifier(Testark(vis: vis, ark: v)) }
}
struct Testark<V: View>: ViewModifier {
    let vis: Bool
    let ark: () -> V
    @State private var pa = false
    func body(content: Content) -> some View { content.sheet(isPresented: $pa) { ark() }.task { pa = vis } }
}

struct SkjermtestVisning: View {
    @EnvironmentObject var store: Store
    @State private var sti = NavigationPath()
    private var n: String { Skjermtest.navn }

    var body: some View {
        Group {
            if n == "innlogging" { LoginView() }
            else if n == "innlogging-feil" { LoginView(email: "ola@example.com", password: "test", feil: "Kunne ikke logge inn. Sjekk e-post og passord.") }
            else if n.hasPrefix("gjoremal") { side { GjoremalView().overlay(alignment: .bottom) { AngreBobler() } } }
            else if n.hasPrefix("sparing") { side { SparingView().overlay(alignment: .bottom) { AngreBobler() } } }
            else if n.hasPrefix("julegaver") { side { JulegaverView() } }
            else if n.hasPrefix("huset") { side { HusetView() } }
            else if n.hasPrefix("fest") { side { GjoremalView() }.testark(true) { FestArk().environmentObject(MacData.shared) } }
            else if n == "mal-nytt" { side { SparingView() }.testark(true) { MalArk(mal: Sparemal(konto: "alle")).environmentObject(MacData.shared) } }
            else if n == "mal-endre" { side { SparingView() }.testark(true) { MalArk(mal: Skjermtest.mal[1]).environmentObject(MacData.shared) } }
            else {
                HjemView()
                    .testark(n.hasPrefix("innstillinger")) { InnstillingerView().environmentObject(store) }
                    .testark(n.hasPrefix("nybeskjed")) { TegneView().environmentObject(store) }
                    .testark(n == "handleark") { HandleArk() }
            }
        }
    }

    /// Siden åpnet fra «Mer», med Tilbake-knapp som i appen
    private func side<V: View>(@ViewBuilder _ v: @escaping () -> V) -> some View {
        NavigationStack(path: $sti) {
            Color.clear.navigationTitle(Dato.overskrift())
                .navigationDestination(for: String.self) { _ in v() }
        }
        .environmentObject(MacData.shared)
        .task { if sti.isEmpty { sti.append("x") } }
    }
}
