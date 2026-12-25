#if DEBUG
import SwiftUI
import WebKit
import Network

/// Bare i grenen skjermbilder/jobb (25.12.2026): viser appens ekte skjermer med OPPDIKTEDE data i simulatoren.
/// Startes med `-skjermbilde <navn>`. Ingen nett: hvert nettvindu får en liten lokal side, `fetch` er byttet ut, og
/// nettvinduene peker på en proxy som ikke finnes. Alle navn, tognumre, tider, koder og numre er funnet på.
@MainActor
enum Skjermtest {
    nonisolated private static let raa: String = {
        let a = ProcessInfo.processInfo.arguments
        guard let i = a.firstIndex(of: "-skjermbilde"), i + 1 < a.count else { return "" }
        return a[i + 1]
    }()
    /// «indre-…»: samme skjerm lagt ut i målene til den indre skjermen (669 × 951, bred), krympet så den får plass
    nonisolated static var indre: Bool { raa.hasPrefix("indre-") }
    nonisolated static let navn: String = raa.hasPrefix("indre-") ? String(raa.dropFirst(6)) : raa
    nonisolated static var aktiv: Bool { !navn.isEmpty }
    nonisolated static func er(_ n: String...) -> Bool { n.contains(navn) }

    static func klargjor() {
        guard aktiv else { return }
        if let id = Bundle.main.bundleIdentifier { UserDefaults.standard.removePersistentDomain(forName: id) }
        WKWebsiteDataStore.default().proxyConfigurations = [ProxyConfiguration(httpCONNECTProxy: .hostPort(host: "127.0.0.1", port: 9))]
        Oppsett.lager = ["skjema": er("innst-topp", "innst-interne-tom") ? "" : "https://example.com/skjema", "spOmrade": "Testomrade", "voMappe": "Vognopptak test",
                         "innsettUttak": "", "atc": er("atc-tom", "innst-interne-tom") ? "" : atcJSON]
        try? Phonebook.importText("Testesen;Kari;00000001;Alnabru\nPrøvesen-Langenavnsrud;Bjørn Kristoffer Alexander;00000002;Alnabru")
        UserDefaults.standard.set(Date(), forKey: "telefonliste.hentet")
        for h in Innlogginger.alle() { Innlogginger.slett(h) }
        if navn.hasPrefix("innst") {
            Innlogginger.lagre("tog.personell.vy.no", user: "test.bruker", pass: nil)
            Innlogginger.lagre("login.eksempel-med-langt-navn.example.com", user: "kari.test.langenavnsrud@example.com", pass: nil)
        }
        Innstillinger.shared.kiNokkel = navn.hasPrefix("lokhjelp") || er("innst-bunn")
    }

    static let atcJSON = #"{"t":[[100,1,2],[200,2,3],[300,3,4],[400,4,5],[500,5,6],[600,6,7],[700,7,8],[800,8,9],[900,9,10]],"r":[[30,40,11,12],[41,60,21,22],[61,80,31,32],[81,100,41,null],[101,142,51,null]],"los":[["Test 1",80,85,40,60,80,75,100],["Test Lang",120,125,70,90,null,75,null]],"kilde":"Oppdiktede tall, bare til test"}"#

    // MARK: Nettvinduene

    static func leggInn(_ ucc: WKUserContentController) {
        guard aktiv else { return }
        for w in [WKContentWorld.page, .defaultClient] {
            ucc.addUserScript(WKUserScript(source: "window.__testNavn = '\(navn)';\n" + SkjermtestJS.kode, injectionTime: .atDocumentStart, forMainFrameOnly: true, in: w))
        }
    }

    /// Lokal side i stedet for nettsiden. Ukjente sider blir tomme.
    static func side(_ url: URL?) -> (html: String, base: URL?) {
        let u = url ?? URL(string: "about:blank")!
        let h = u.host ?? ""
        let hode = "<!doctype html><html lang='nb'><head><meta charset='utf-8'><meta name='viewport' content='width=device-width,initial-scale=1,viewport-fit=cover'></head>"
        if h.hasSuffix("cnlok.org") { return (hode + SkjermtestJS.lok(tom: er("lok-tom"), feil: er("lok-feil")) + "</html>", u) }
        if h == "fido.banenor.no" { return (hode + SkjermtestJS.fido + "</html>", u) }
        if h == "nsbas.sharepoint.com" {
            var b = "https://nsbas.sharepoint.com/sites/Testomrade"
            if er("sp-vo", "sp-vo-tom") { b += "#fd-tog=9901,9902" }
            if er("sp-mappe") { b += "/Forms/AllItems.aspx?id=%2Fsites%2FTestomrade%2FDelte%20dokumenter%2FRutiner" }
            return (hode + "<body></body></html>", URL(string: b))
        }
        return (hode + "<body></body></html>", u)
    }

    static var nettfeil: Bool { er("nettfeil") }

    // MARK: Styring av appen

    private static var startet = false
    static func start(_ store: WebStore) {
        guard aktiv, !startet else { return }
        startet = true
        if navn.hasPrefix("tpo") {
            store.tpo = er("tpo-tom") ? nil : tpo(gammel: er("tpo-gammel"))
            if er("tpo-gammel") { store.tpoTrengerInnlogging = true; store.tpoStatus = "Viser lagret kopi. Logg inn i TPO for å hente nytt." }
        } else { store.tpo = er("dag-tom", "mer") ? nil : tpo(gammel: false) }
        store.steder = steder
        if er("dag-pagar", "dag-pagar-topp", "dag-pagar-bunn", "dag-pagar-lang") { store.nextTrains = [NextTrain(id: "9901", date: TPOFormat.today(), start: "", end: "")] }
        store.trainInfo = info
        switch navn {
        case let n where n.hasPrefix("dag"): store.selected = .dagsverk
        case let n where n.hasPrefix("tog"): store.selected = .tog
        case let n where n.hasPrefix("sirk"): store.selected = .sirkulaerer
        case let n where n.hasPrefix("tpo"): store.selected = .tpo
        case let n where n.hasPrefix("sp-"): store.selected = .vognopptak
        case let n where n.hasPrefix("lokhjelp"): lokhjelp(); store.selected = .lokhjelp
        case let n where n.hasPrefix("lok"): store.selected = .lok
        case let n where n.hasPrefix("innst-"): store.selected = .innstillinger; store.merValgt = .innstillinger
        case "innsettuttak": store.selected = .innsettuttak
        case "fido", "nettfeil", "nedlastfeil": store.selected = .fido
        case "gtps-velg": store.selected = .gtps
        case "mer": store.selected = .innstillinger
        default: break
        }
        if er("innst-interne", "innst-interne-tom") { store.visInterneAdresser = true }
        if er("tpo-dag") { store.tpoVisDag = TPOFormat.today() }
        if er("tpo-dag-natt") { store.tpoVisDag = TPOFormat.today(2) }
        if er("tpo-dag-fri") { store.tpoVisDag = TPOFormat.today(3) }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(900))
            switch navn {
            case "steder": store.stederFokus = ""
            case "spor-lok": store.sporvalg = SporValg(key: "t", felt: "lok", valg: ["R52", "R53", "R54", "R55"], valgt: "R53", tittel: "Lok – skifting 9901")
            case "spor-stamme": store.sporvalg = SporValg(key: "t", felt: "stamme", valg: ["R31", "R32", "R42", "R43", "R44", "R45"], valgt: "", tittel: "Stamme – skifting 9901")
            case "spor-gruppe": store.sporvalg = SporValg(key: "t", felt: "stamme", valg: [], valgt: "", tittel: "Stamme", totrinn: true)
            case "lpmeny": store.lpmeny = LpMeny(id: "9901", dato: TPOFormat.today(), tittel: "Tog 9901", site: .dagsverk)
            case "dag-boble":
                store.skjemaVentTil = Date().addingTimeInterval(60)
                store.skjemaVenter = SkjemaRequest(svar: "ja", tog: "9901", dato: TPOFormat.today())
            case "gtps-velg": store.visGtpsVelger = true
            case "nettfeil": store.loading[.fido] = false; store.lastFeil[.fido] = "Uten nett · feilkode -1009"
            case "nedlastfeil": store.nedlastFeil = NedlastFeil(site: .fido, tittel: "Fikk ikke lastet ned fila fra FIDO", kode: -1001, tekst: "Siden svarte ikke i tide") {}
            case "sp-atc": store.trainInfo = info; store.spPdf = URL(string: "https://nsbas.sharepoint.com/sites/Testomrade/9901%20test.pdf")
            case "innst-topp", "innst-midt": store.fidoStatus = "Sist lest 06:12 for 9901: 24 stasjoner, K+ på 6, ubetjent på 9, 3 kunngjøringer"; store.phonebookStatus = "Fikk ikke hentet telefonlista. Logg inn i SharePoint-fanen og prøv igjen."; store.phonebookCount = 142
            default: break
            }
            store.pushInfoToTopas(); store.pushSteder(); store.pushTPOEndringer()
            for _ in 0..<3 {
                rull()
                try? await Task.sleep(for: .milliseconds(700))
                store.pushInfoToTopas(); store.pushSteder(); store.pushTPOEndringer()
            }
        }
    }

    /// Rull den største lista: «-midt» halvveis, «-bunn» helt ned
    static func rull() {
        let andel: CGFloat = navn.hasSuffix("-midt") ? 0.5 : navn.hasSuffix("-tredel") ? 0.3 : navn.hasSuffix("-bunn") ? 1 : 0
        guard andel > 0, let w = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first else { return }
        var best: UIScrollView?
        func let_(_ v: UIView) {
            if let s = v as? UICollectionView, s.window != nil, s.bounds.height > 200, s.contentSize.height > (best?.contentSize.height ?? 0) { best = s }
            v.subviews.forEach(let_)
        }
        let_(w)
        guard let s = best else { return }
        let maks = s.contentSize.height - s.bounds.height + s.adjustedContentInset.bottom
        if maks > 0 { s.setContentOffset(CGPoint(x: 0, y: maks * andel), animated: false) }
    }

    // MARK: Oppdiktede data

    static let steder: [Sted] = [
        Sted(navn: "Alnabru", felt: [StedFelt(navn: "Utstyrscontainer gruppe 5", type: "kode", verdi: "0000")]),
        Sted(navn: "Testdalen", felt: [StedFelt(navn: "Dørkode", type: "kode", verdi: "1234#"), StedFelt(navn: "Nøkkelskap i ekspedisjonsbygget", type: "kode", verdi: "00-11-22-33"),
                                       StedFelt(navn: "Skifteren", type: "tlf", verdi: "00000003"), StedFelt(navn: "Ekspedisjonsbygget", type: "tlf", verdi: "00000004"), StedFelt(navn: "TXP Testdalen", type: "tlf", verdi: "")]),
        Sted(navn: "Prøvestad", felt: [])]

    static var info: [String: TrainInfo] {
        if er("dag-lok-mangler", "tog-uten-info") {
            return ["9901": TrainInfo(lok: nil, lokStatus: "Fant ikke 9901 i lokparkering, ingen vendingsliste på SharePoint, og vognopptaket er ikke lagt ut", lokHentet: "06:02", vognStatus: "Vognopptaket er ikke lagt ut ennå")]
        }
        return ["9901": TrainInfo(lok: LokInfo(tekst: "lok 199-801 + 199-802", sted: "199-801: Alnabru, spor R53 (2. fra syd)\n199-802: Ikke kommet til gruppen ennå (planlagt R54, 3. fra syd) · nå nær Testdalen", kilde: "lokparkering og GTPS", kart: "7", klar: false,
                                               park: "R54", parkStatus: "planlagt", parkDetaljer: "801: står på R53 · 802: planlagt R54"),
                                  lokHentet: "06:02", parkTid: "06:02",
                                  vogn: VognInfo(lengde: 564, vekt: 1187, bremseprosent: 74, bremsegruppe: "P", sth: 90, loktype: "Test 1", laget: "25.12 05.12"), vognNy: "05:42")]
    }

    nonisolated static func iso(_ dag: Int, _ kl: String) -> String { TPOFormat.today(dag) + "T" + kl + ":00" }
    static func dv(_ id: String, _ dag: Int, _ fra: String, _ til: String, slutt dag2: Int? = nil, lang: Bool = false) -> TPODagsverk {
        TPODagsverk(id: id, start: iso(dag, fra), slutt: iso(dag2 ?? dag, til), fra: "ALB", til: lang ? "TES" : "ALB", varighet: "08:56",
                    oppgaver: lang ? ["Uttak", "9901", "Skift Testdalen", "9902", "Innsett"] : ["9903", "9904"],
                    oppgaveTider: lang ? [
                        TPOOppgave(tekst: "Oppmøte og klargjøring av materiell på gruppe 5", start: iso(dag, "06:10"), slutt: iso(dag, "06:40"), til: "ALB", type: "Forberedelse"),
                        TPOOppgave(tekst: "9901", start: iso(dag, "06:52"), slutt: iso(dag, "09:14"), til: "TES", type: "Kjøring"),
                        TPOOppgave(tekst: "Pause", start: iso(dag, "09:14"), slutt: iso(dag, "09:44"), til: "TES", type: "Pause"),
                        TPOOppgave(tekst: "9902", start: iso(dag, "10:01"), slutt: iso(dag, "12:33"), til: "ALB", type: "Kjøring"),
                        TPOOppgave(tekst: "Pass til Testdalen med rutegående tog 9977", start: iso(dag, "12:50"), slutt: iso(dag, "15:06"), til: "TES", type: "Passreise")] : nil)
    }

    static func tpo(gammel: Bool) -> TPOSnapshot {
        let f = ISO8601DateFormatter()
        var mine: [TPODag] = []
        for i in -1...60 {
            let d = TPOFormat.today(i)
            switch i {
            case 0: mine.append(TPODag(dato: d, type: "Dag med tjeneste", kode: "", fri: false, dagsverk: [dv("9001", i, "06:10", "15:06", lang: true)]))
            case 1: mine.append(TPODag(dato: d, type: "Dag med tjeneste", kode: "", fri: false, dagsverk: [dv("9002", i, "05:40", "13:20"), dv("9003", i, "16:00", "20:15")]))
            case 2: mine.append(TPODag(dato: d, type: "Dag med tjeneste", kode: "", fri: false, dagsverk: [dv("9004", i, "22:15", "06:40", slutt: i + 1, lang: true)]))
            case 3: mine.append(TPODag(dato: d, type: "Fridag", kode: "T", fri: true, dagsverk: []))
            case 6, 7, 13: mine.append(TPODag(dato: d, type: "Dag med tjeneste", kode: "930", fri: false, dagsverk: []))
            case 9: mine.append(TPODag(dato: d, type: "Avspasering etter avtale med tjenestekontoret", kode: "", fri: false, dagsverk: []))
            default: mine.append(i % 5 == 0 ? TPODag(dato: d, type: "Fridag", kode: "", fri: true, dagsverk: []) : TPODag(dato: d, type: "Dag med tjeneste", kode: "", fri: false, dagsverk: [dv("90\(10 + i)", i, "11:10", "18:17")]))
            }
        }
        let navn = ["Kari Testesen", "Bjørn Kristoffer Alexander Prøvesen-Langenavnsrud", "Ola Eksempel", "Åse Ånonsen-Østbyhaugen"]
        let rader: [TPORad] = (0..<14).map { i in
            TPORad(dv: "91\(10 + i)", navn: navn[i % 4], start: "0\(4 + i % 5):15", slutt: "1\(2 + i % 6):40",
                   oppgaver: i % 5 == 0 ? "Reserve Alnabru, ramme" : "9905 Alnabru–Testdalen, pause, 9906 Testdalen–Alnabru, skifting gruppe 5, innsett 199-803",
                   materiell: i % 3 == 0 ? "199-803" : "")
        }
        return TPOSnapshot(hentet: f.string(from: Date().addingTimeInterval(gammel ? -30 * 3600 : -300)), bruker: "Test", base: "Alnabru", mine: mine,
                           dagsliste: [TPOFormat.today(): rader, TPOFormat.today(1): Array(rader.prefix(3))],
                           ledige: gammel ? [] : [dv("9501", 3, "08:00", "15:30"), dv("9502", 5, "12:00", "20:00"), dv("9503", 1, "14:00", "22:00"), dv("9504", 10, "05:15", "13:05")],
                           varsler: 2, varselListe: gammel ? [] : [
                               ["title": "Søknad om avspasering 14. januar er innvilget", "date": "2026-12-20"],
                               ["title": "Henvendelsen din om bytte av tjeneste i uke 3 med en kollega ved en annen stasjon er avslått fordi hviletiden blir for kort", "date": "2026-12-19T14:22:31.123Z"]])
    }

    nonisolated static func kalender() -> PrivateCalendar {
            func e(_ id: String, _ k: String, _ t: String, _ d: Int, _ fra: String, _ til: String, hele: Bool = false, dager: Int = 1) -> PrivateCalendar.Event {
                let s = TPOTime.date(iso(d, fra)) ?? Date()
                return .init(id: id, calendarKey: k, title: t, start: s, end: hele ? s.addingTimeInterval(Double(dager) * 86400) : (TPOTime.date(iso(d, til)) ?? s), allDay: hele, location: nil, birthday: false)
            }
            return PrivateCalendar(updated: Date(), calendars: [.init(key: "j", name: "Jobb test", colorHex: "#FF9500"), .init(key: "p", name: "Privat test", colorHex: "#34C759"), .init(key: "l", name: "Familie og venner med et ganske langt navn", colorHex: "#AF52DE")], hideBirthdays: false, events: [
                e("1", "j", "Tidlig", 0, "06:10", "15:06"), e("2", "j", "Kveld (test)", 1, "12:00", "20:00"), e("3", "j", "Tidlig", 3, "07:00", "15:00"),
                e("4", "j", "Tidlig", 6, "07:00", "15:00"),
                e("5", "p", "Middag hos venner i Prøveveien", 0, "18:00", "21:00"), e("6", "p", "Tannlege", 5, "13:00", "14:00"),
                e("7", "l", "Hyttetur til Testdalen", 10, "00:00", "00:00", hele: true, dager: 4), e("8", "l", "Konsert med hele gjengen", 5, "19:00", "22:30"), e("9", "p", "Trening", 5, "07:00", "08:00"),
                e("10", "l", "Slutt", 30, "10:00", "11:00")])
    }

    private static func lokhjelp() {
        let l = Lokhjelp.shared
        guard !er("lokhjelp-tom") else { l.typer = []; return }
        l.typer = [Loktype(id: "a", navn: "Testlok 199 med ganske langt navn", boker: [Handbok(id: "b1", navn: "Førerhåndbok Testlok 199 – feilsøking og nødprosedyrer rev 4", sider: 312), Handbok(id: "b2", navn: "Hurtigguide", sider: 8)]),
                   Loktype(id: "c", navn: "", boker: [])]
        l.valgt = "a"
        l.sporsmal = er("lokhjelp") ? "" : "Lampen for hovedbryter blinker, og feilkode 042 vises. Hva gjør jeg?"
        if er("lokhjelp-feil") { l.feil = "Claude svarte med feil 529 (overbelastet). Vent litt og prøv igjen." }
        if er("lokhjelp-venter") { l.sporrer = true }
        if er("lokhjelp-svar", "lokhjelp-svar-bunn") {
            let k = [LokKilde(bok: "b1", bokNavn: "Førerhåndbok Testlok 199 – feilsøking og nødprosedyrer rev 4", side: 112), LokKilde(bok: "b2", bokNavn: "Hurtigguide", side: 3)]
            l.svar = LokSvar(tekst: "1. Senk strømavtakeren og vent 30 sekunder (Førerhåndbok, s. 112).\n2. Legg ut hovedbryteren og prøv på nytt.\n3. Kommer koden igjen, kontakt teknisk vakt.\n\nDette er et oppdiktet svar.", kilder: k, sendt: k)
        }
    }

    // MARK: Egne røtter (skjermer uten egen inngang utenfra)

    @ViewBuilder static var egenRot: some View {
        switch navn {
        case "tpo2-paajobb": NavigationStack { TPOPaaJobb(snap: tpo(gammel: false), dag: TPOFormat.today()) }
        case "atc", "atc-tom": Color.clear.sheet(isPresented: .constant(true)) { ATCSheet(tog: "9901", vogn: info["9901"]?.vogn) }
        case "lokhjelp2-boker": NavigationStack { LokHandboker() }.onAppear { lokhjelp() }
        case "lokhjelp2-kilde": Color.clear.sheet(isPresented: .constant(true)) { LokKildeArk(kilde: LokKilde(bok: "finnes-ikke", bokNavn: "Førerhåndbok Testlok 199 – feilsøking og nødprosedyrer rev 4", side: 112)) }
        case "widgeter-for", "widgeter-under", "widgeter-tom", "widgeter-lang": SkjermtestWidgeter()
        case "live": SkjermtestLive()
        default: EmptyView()
        }
    }
    static var harEgenRot: Bool { navn.hasPrefix("tpo2") || navn.hasPrefix("atc") || navn.hasPrefix("lokhjelp2") || navn.hasPrefix("widgeter") || er("live") }

    static func widgetData() -> JobbWidgetData {
        if er("widgeter-tom") { return JobbWidgetData() }
        let lang = er("widgeter-lang")
        // Minutt under ti (etterkontroll 25.12): oppmøte HH:01, eller HH:21 så toget går HH+1:03
        let time = (Date().timeIntervalSince1970 / 3600).rounded(.down) * 3600
        let opp = Date(timeIntervalSince1970: time + (er("widgeter-under", "live") ? -4 * 3600 : 5 * 3600) + (lang ? 21 * 60 : 60))
        let m = { (x: Double) in opp.addingTimeInterval(x * 60) }
        let fra = lang ? "Alnabru godsterminal" : "Alnabru", til = lang ? "Prøvestad-Østbyhaugen" : "Testdalen"
        let tog = [JobbWidgetTog(id: "9901", start: m(42), slutt: m(184), oppmote: opp, fra: fra, til: til, dv: "9001", lok: "lok 199-801 + 199-802", lokSted: "Alnabru, spor R53 (2. fra syd)", lengde: 564, vekt: 1187),
                   JobbWidgetTog(id: "9902", start: m(231), slutt: m(383), oppmote: opp, fra: til, til: fra, dv: "9001", lok: "lok 199-801", lokSted: "Nær Testdalen", lengde: 480, vekt: 990)]
        let o = [JobbWidgetOppg(tittel: "Uttak 199-801", sub: fra, start: m(0), slutt: m(30), tog: ""), JobbWidgetOppg(tittel: "Kjør 9901", sub: "\(fra) → \(til)", start: m(42), slutt: m(184), tog: "9901"),
                 JobbWidgetOppg(tittel: "Pause", sub: til, start: m(184), slutt: m(214), tog: ""), JobbWidgetOppg(tittel: "Kjør 9902", sub: "\(til) → \(fra)", start: m(231), slutt: m(383), tog: "9902"),
                 JobbWidgetOppg(tittel: "Innsett 199-801", sub: fra, start: m(383), slutt: m(410), tog: "")]
        return JobbWidgetData(tog: tog, okt: JobbWidgetOkt(oppmote: opp, slutt: m(420), sted: fra, dv: lang ? "9001 → 9002" : "9001", oppg: o))
    }
}

/// Widgetene i omtrent riktig størrelse (tegnet i appen, ikke på Hjem-skjermen)
struct SkjermtestWidgeter: View {
    private func ramme<V: View>(_ b: CGFloat, _ h: CGFloat, _ v: V) -> some View {
        v.padding(h < 100 ? 4 : 16).frame(width: b, height: h, alignment: .topLeading)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 22)).clipped()
    }
    var body: some View {
        let d = Skjermtest.widgetData()
        let igjen = d.tog.filter { $0.slutt > .now }.sorted { $0.start < $1.start }
        let e = JobbEntry(date: .now, tog: igjen.first, etter: igjen.dropFirst().first), o = OktEntry(date: .now, data: d)
        ScrollView {
            VStack(spacing: 10) {
                HStack(spacing: 10) { ramme(164, 164, JobbWidgetView(family: .systemSmall, entry: e)); ramme(164, 164, OppmoteView(family: .systemSmall, entry: o)) }
                ramme(344, 164, JobbWidgetView(family: .systemMedium, entry: e))
                ramme(344, 164, BriefView(entry: o))
                HStack(spacing: 10) { ramme(168, 76, JobbWidgetView(family: .accessoryRectangular, entry: e)); ramme(168, 76, OppmoteView(family: .accessoryRectangular, entry: o)) }
                ramme(280, 30, JobbWidgetView(family: .accessoryInline, entry: e)); ramme(280, 30, OppmoteView(family: .accessoryInline, entry: o))
            }.padding(.top, 8).frame(maxWidth: .infinity)
        }.background(Color(.systemGroupedBackground))
    }
}

struct SkjermtestLive: View {
    var body: some View {
        let d = Skjermtest.widgetData()
        let s = JobbAktivitet.ContentState(okt: d.okt!, tog: d.tog, indeks: 3)
        let f = JobbAktivitet.ContentState(okt: d.okt!, tog: d.tog, indeks: 3, folg: JobbFolgTog(tog: "9902", status: "Står på Prøvestad-Østbyhaugen", info: "6 min forsinket · ved Prøvestad-Østbyhaugen 13:17", kl: Date().addingTimeInterval(900), fra: "Testdalen", til: "Alnabru godsterminal", andel: 0.4))
        let k = JobbAktivitet.ContentState(okt: d.okt!, tog: d.tog, indeks: 3, kjorer: JobbKjoring(tog: "9902", stasjon: "Prøvestad-Østbyhaugen", avvik: 12, avgang: Date().addingTimeInterval(300)))
        ScrollView {
            VStack(spacing: 10) {
                ForEach(Array([s, f].enumerated()), id: \.offset) { _, x in LaasView(state: x, dv: "9001").padding(16).frame(width: 360).background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 22)) }
                ForEach(Array([s, f, k].enumerated()), id: \.offset) { _, x in KlokkeView(state: x).padding(10).frame(width: 180, height: 84).background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16)) }
            }.frame(maxWidth: .infinity)
        }.background(Color(.systemGroupedBackground))
    }
}

struct SkjermtestIndre<V: View>: UIViewControllerRepresentable {
    let innhold: V
    func makeUIViewController(context: Context) -> UIViewController {
        let ytre = UIViewController(), barn = UIHostingController(rootView: innhold)
        ytre.view.backgroundColor = .systemGray
        ytre.addChild(barn)
        barn.traitOverrides.horizontalSizeClass = .regular
        barn.traitOverrides.verticalSizeClass = .regular
        barn.view.bounds = CGRect(x: 0, y: 0, width: 669, height: 951)
        barn.view.layer.anchorPoint = .zero
        barn.view.layer.position = .zero
        barn.view.transform = CGAffineTransform(scaleX: 0.69, y: 0.69)
        ytre.view.addSubview(barn.view)
        barn.didMove(toParent: ytre)
        return ytre
    }
    func updateUIViewController(_ vc: UIViewController, context: Context) {}
}
#endif
