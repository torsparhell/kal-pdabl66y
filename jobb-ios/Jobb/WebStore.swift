import SwiftUI
import WebKit
import UserNotifications
import QuickLook

/// Nettvindu som sier fra når fanen kommer på skjermen
final class FaneVindu: WKWebView {
    var vises: (() -> Void)?
    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil { vises?() }
    }
}

/// Holder ett nettvindu per jobbside i live, så du kan hoppe mellom fanene
/// uten at sidene lastes på nytt.
@MainActor
final class WebStore: NSObject, ObservableObject {
    /// Siden som vises under «Mer» på den ytre skjermen (nil = lista)
    @Published var merValgt: Site?
    /// Nedlasting som feilet: banner øverst i fanen (kodegjennomgang 21.12.2026)
    @Published var nedlastFeil: NedlastFeil?
    @Published var selected: Site = .dagsverk {
        // GTPS: vis hvor loket er nå hver gang fanen åpnes, ikke der det var sist
        didSet { if selected == .gtps, oldValue != .gtps { views[.gtps]?.evaluateJavaScript("window.__jobbVisLok && window.__jobbVisLok()", in: nil, in: .page, completionHandler: nil) } }
    }
    @Published var loading: [Site: Bool] = [:]
    /// Siden lot seg ikke åpne i det hele tatt (uten nett o.l.) og fanen er tom: feilteksten vises med «Prøv igjen»
    /// i stedet for en blank side (funksjonsgjennomgangen 12.12.2026)
    @Published var lastFeil: [Site: String] = [:]
    /// Filer nettvinduet ikke kan vise selv lastes ned og åpnes i systemets forhåndsvisning (del og skriv ut derfra)
    private var nedlastinger: [WKDownload: URL] = [:]
    private var forhandsvisning: Forhandsvisning?
    /// Fanen viser en PDF eller en annen fil (ikke en nettside): adressen fila hentes fra når du velger «Del» (12.12.2026)
    @Published var delbar: [Site: URL] = [:]
    /// MIME-typen fra siste svar i hovedrammen: `ventMime` til siden er tatt i bruk (didCommit), så `sideMime`
    private var ventMime: [Site: String] = [:]
    private var sideMime: [Site: String] = [:]
    /// Nedlastinger som skal til delingsarket (ikke forhåndsvisningen), og fanen de kom fra
    private var delNedlasting: [WKDownload: Site] = [:]
    private var delerFra: Site?
    /// Fanene som har fått lastet en side minst én gang
    private var harSide: Set<Site> = []
    @Published var phonebookCount: Int = Phonebook.load().count

    let views = Nettvinduer<Site, WKWebView> { $0.reload() }
    private var vekkTask: Task<Void, Never>?
    private var pendingTrain: (id: String, date: String)?
    private var phonebookPending = false
    @Published var phonebookStatus: String = ""
    @Published var contactsStatus: String = ""
    @Published var skjema: SkjemaRequest?
    var skjemaSender: SkjemaSender?
    /// Skjemaet som fylles ut mens angrefristen går. «Send» trykkes først når den er ute (fe-jobb-4, 22.12.2026)
    private var skjemaKlargjor: SkjemaSender?
    @Published var skjemaResult = 0
    /// Ja/Nei er trykket, men ikke sendt ennå: boblen nederst viser «Sender Ja om 5 s» og «Angre» (12.12.2026)
    @Published var skjemaVenter: SkjemaRequest?
    private(set) var skjemaVentTil = Date()
    private var skjemaVentTask: Task<Void, Never>?
    /// Toppen av Dagsverk fra skallet: tittel («Dagsverk 1234»), dag («I morgen») og om forrige/neste dag finnes
    @Published var dagTopp = DagTopp()
    /// «Tog 1234» mens Tog-fanen viser et tog (tom ellers) – vist i navigasjonstittelen (12.12.2026)
    @Published var togTittel = ""
    /// Kartknappene i søylen (Tor 13.12.2026, skisse «Kartknappene flyttes til søylen»): lokarket i GTPS,
    /// og om mobilvisningen er på i GTPS og FIDO (meldt av skriptene)
    @Published var visGtpsVelger = false
    @Published var gtpsMobil = MobilValg.pa(.gtps)
    @Published var fidoDrakt = MobilValg.pa(.fido)
    /// «Mobilvisning» i Lokparkering og SharePoint (bryterne i Innstillinger, 28.12.2026)
    @Published var lokMobil = MobilValg.pa(.lok)
    @Published var spMobil = MobilValg.pa(.vognopptak)
    /// Fanene der nettvinduet har noe å gå tilbake til
    @Published var harTilbake: Set<Site> = []
    private var tilbakeVakt: [Site: NSKeyValueObservation] = [:]
    /// Sist en fane ble oppdatert med dra ned (både systemets og `dra-ned.js` kan melde det samme draget)
    private var sistDratt: [Site: Date] = [:]
    /// TOPAS-fanene som viser vanlig TOPAS (ikke skallet): «Kompakt visning» står da øverst i søylen (13.12.2026)
    @Published var topasOriginal: Set<Site> = []
    /// Langt trykk på et tog i Dagsverk: Apples valgark (13.12.2026)
    @Published var lpmeny: LpMeny?
    @Published var sporvalg: SporValg?
    /// Koder og telefonnumre per sted (nøkkelringen). `stederFokus` != nil: arket er åpent.
    @Published var steder: [Sted] = StedLager.load()
    @Published var stederFokus: String?
    /// Adressen til «Innsett og uttak» fra nøkkelringen (nil: fanen viser «Legg inn adressen», 0.4.19)
    @Published var innsettUttakURL: URL? = Oppsett.innsettUttakURL
    /// Satt av «Legg inn adressen»: Innstillinger åpner Interne adresser med en gang
    @Published var visInterneAdresser = false
    /// FIDO-merker per stasjon for neste tog (K+, ubetjent, kunngjøringer) og status til Innstillinger
    @Published var fidoStatus = ""
    var fidoStasjoner: [String: Any] = [:]
    /// SharePoint-fanen viser en PDF (vognopptak): ATC-tabellen vises i et ark under
    @Published var spPdf: URL?
    @Published var atcHidden = false
    @Published var tpo: TPOSnapshot? = TPOStore.load() {
        // Ferske TPO-data: gi Almanakk detaljene om vaktene (Tor 7.12.2026)
        didSet { JobbEksport.skriv(tpo); pushTPOEndringer() }
    }
    @Published var tpoStatus: String = ""
    @Published var tpoFetchedAt: Date?
    private var tpoPending = false
    /// TPO svarte «ikke innlogget» og appen klarte ikke logge inn av seg selv
    @Published var tpoTrengerInnlogging = false
    private var tpoSistInnlogging: Date?
    /// Dagen TPO-fanen skal åpne (fra «Se i Jobb» i Almanakk)
    @Published var tpoVisDag: String?

    // Dagsverk vises med en gang fra et lagret bilde til skallet er klart (Tor 6.12.2026)
    @Published var dagKlar = false
    private var onsketDag: String?
    let dagBilde = DagsverkCache.load()
    /// Datoene TOPAS har dagsverk for (forrige, denne, neste)
    @Published var topasDager: [String: String] = DagsverkCache.topasDager
    /// Hvor mange sirkulærer og dagsverk som må kvitteres i TOPAS (fra skallet). Vises som tall på
    /// Dagsverk-fanen og som merke på app-ikonet til det er kvittert; 0 = intet merke (Tor 12.12.2026).
    @Published var kvitterAntall: Int = UserDefaults.standard.integer(forKey: "kvitter.antall")
    private var tpoURLWatch: NSKeyValueObservation?

    // Brief før jobb (Briefing.swift)
    var nextTrains: [NextTrain] = []
    /// Økta du er på eller skal på, til widgetene og live-aktiviteten (Widgetdata.swift)
    var okt: JobbWidgetOkt? = JobbWidgetData.les().okt
    @Published var trainInfo: [String: TrainInfo] = [:]
    @Published var lokSummary: String = ""
    var briefingRunning = false
    var lokRefreshing = false
    /// Køen av skriptkall mot fanene (Briefing.swift, `iKo`): ett om gangen
    var faneOpptatt = false
    var faneVentere: [CheckedContinuation<Void, Never>] = []
    var lokVarselSig: [String: String] = [:]
    /// Datoen opplysningene i `trainInfo` gjelder, per tognummer (Briefing.swift, `trainsChanged`)
    var infoDato: [String: String] = [:]
    /// Lok lest fra vendingslista per tog (tekstgjenkjenning er treg, så den gjøres ikke på nytt ved hver oppfrisking)
    var vendingShorts: [String: [String]] = [:]
    /// Det tekstgjenkjenningen fant i en vendingsliste, per tog og filinnhold (Briefing.swift) – bare i minnet
    var vendingLest: [String: [String]] = [:]
    var lastBriefing: Date?
    /// Har du selv gått et annet sted i FIDO/GTPS? Da lar appen den være.
    var fidoUserNavigated = false
    var gtpsUserNavigated = false

    func view(for site: Site) -> WKWebView {
        if let v = views[site] { return v }
        let v = makeWebView(for: site)
        views[site] = v
        if site == .tpo {
            // TPO er en enkeltside-app: etter innlogging byttes adressen uten ny sidelasting
            tpoURLWatch = v.observe(\.url, options: [.new]) { [weak self] wv, _ in
                Task { @MainActor in
                    guard let self, self.tpoPending, self.isTPOLoggedIn(wv.url) else { return }
                    try? await Task.sleep(for: .seconds(1)) // la TPO lagre innloggingen først
                    self.runTPOFetch(in: wv)
                }
            }
        }
        v.load(URLRequest(url: site.home))
        return v
    }

    /// Nettvinduet slik det er, for tegningen av fanen: en skjult fane som tegnes på nytt, skal ikke lastes av det
    func vindu(for site: Site) -> WKWebView { views.alle[site] ?? view(for: site) }

    /// Last skjulte faner iOS har stengt, én om gangen og etter det som alt lastes, så det Tor ser på kommer først.
    /// I bakgrunnen lastes ingen; det fortsetter når appen kommer fram (`wakeUp`).
    func vekkStengte() {
        guard vekkTask == nil, views.neste != nil else { return }
        vekkTask = Task { [weak self] in
            while let self, self.views.neste != nil {
                try? await Task.sleep(for: .seconds(1))
                for _ in 0..<20 where self.views.alle.values.contains(where: \.isLoading) { try? await Task.sleep(for: .milliseconds(500)) }
                if UIApplication.shared.applicationState == .background { break }
                if let s = self.views.neste { self.views.vekk(s) }
            }
            self?.vekkTask = nil
        }
    }

    /// Bytt fane, og åpne eventuelt en bestemt adresse der.
    func open(_ url: URL, in site: Site) {
        selected = site
        let v = view(for: site)
        if v.url != url { v.load(URLRequest(url: url)) }
    }

    func goHome(_ site: Site) {
        if site == .lokhjelp { return }   // ikke en nettside
        // Viser fanen vanlig TOPAS: «Til start» går tilbake til skallet (Tor 13.12.2026)
        if topasOriginal.contains(site) { return tilSkallStart(site) }
        if site.topasView != nil { return refreshTopas(site, fallback: site.home) }
        // FIDO: til ruta for toget ditt, ikke startsiden (skiftemodus brukes nesten bare på Alnabru)
        if site == .fido, let url = fidoRouteURL() {
            fidoUserNavigated = false
            view(for: site).load(URLRequest(url: url))
            return
        }
        view(for: site).load(URLRequest(url: site.home))
    }
    func reload(_ site: Site) {
        // Åpnet uten nett: fanen har ingen side å laste på nytt, så `reload()` gjør ingenting. Åpne startsiden.
        if tom(site), !view(for: site).isLoading { view(for: site).load(URLRequest(url: site.home)); return }
        if site.topasView != nil { return refreshTopas(site, fallback: nil) }
        view(for: site).reload()
    }

    /// Fanen har aldri fått lastet en side
    private func tom(_ site: Site) -> Bool { !harSide.contains(site) }

    /// Appen kommer fram igjen: prøv på nytt i fanene som ikke fikk åpnet siden sin
    func provFeiledeIgjen() {
        for (site, v) in views.alle where lastFeil[site] != nil && tom(site) && !v.isLoading { v.load(URLRequest(url: site.home)) }
    }

    /// Mappen for filer som er lastet ned for forhåndsvisning. Tømmes når visningen lukkes, ved oppstart og med «Slett alt».
    static var nedlastingsmappe: URL { FileManager.default.temporaryDirectory.appendingPathComponent("jobb-nedlasting", isDirectory: true) }
    static func slettNedlastinger() { try? FileManager.default.removeItem(at: nedlastingsmappe) }

    // MARK: Del fila fanen viser (Tor 12.12.2026, skisse 10)

    /// Adressen til fila fanen viser, eller nil når den viser en vanlig nettside.
    static func filAdresse(_ url: URL?, mime: String?) -> URL? {
        guard let url, let skjema = url.scheme?.lowercased(), skjema == "http" || skjema == "https" else { return nil }
        let mime = mime ?? ""
        if mime == "application/pdf" || mime.hasPrefix("image/") { return url }
        let filtyper: Set<String> = ["pdf", "png", "jpg", "jpeg", "gif", "heic", "tif", "tiff"]
        // Uten MIME-type (siden kom fra mellomlageret ved Tilbake): gå etter endelsen
        if !mime.contains("html"), filtyper.contains(url.pathExtension.lowercased()) { return url }
        // SharePoints egen PDF-visning: fila står i «id» i adressen (…/AllItems.aspx?id=/sites/…/fil.pdf)
        if url.host?.lowercased().hasSuffix("sharepoint.com") == true,
           let sti = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "id" })?.value,
           sti.hasPrefix("/"), sti.lowercased().hasSuffix(".pdf") {
            var k = URLComponents()
            k.scheme = skjema
            k.host = url.host
            k.path = sti
            return k.url
        }
        return nil
    }

    private func oppdaterDelbar(_ site: Site, _ webView: WKWebView) {
        let ny = Self.filAdresse(webView.url, mime: sideMime[site])
        if delbar[site] != ny { delbar[site] = ny }
    }

    /// «Del» i menyen: hent fila med innloggingen fanen alt har, og åpne systemets delingsark
    /// (Skriv ut, Arkiver i Filer, AirDrop). Fila slettes fra telefonen når arket lukkes.
    func del(_ site: Site) {
        guard delerFra == nil, let url = delbar[site], let v = views[site] else { return }
        delerFra = site
        loading[site] = true   // linja øverst viser at fila hentes
        v.startDownload(using: URLRequest(url: url)) { [weak self] nedlasting in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.delNedlasting[nedlasting] = site
                nedlasting.delegate = self
            }
        }
    }

    private func delingFerdig(_ site: Site) {
        if delerFra == site { delerFra = nil }
        if views[site]?.isLoading != true { loading[site] = false }
    }

    private func overst() -> UIViewController? {
        guard let rot = UIApplication.shared.connectedScenes
            .compactMap({ ($0 as? UIWindowScene)?.keyWindow?.rootViewController }).first else { return nil }
        var top = rot
        while let p = top.presentedViewController { top = p }
        return top
    }

    private func visDeling(_ fil: URL, fra site: Site) {
        let mappe = fil.deletingLastPathComponent()
        guard let top = overst() else { try? FileManager.default.removeItem(at: mappe); return }
        let ark = UIActivityViewController(activityItems: [fil], applicationActivities: nil)
        ark.completionWithItemsHandler = { type, _, _, _ in
            // Utskrift kan lese fila litt etter at arket er lukket: den ryddes ved neste oppstart (slettNedlastinger)
            if type != UIActivity.ActivityType.print { try? FileManager.default.removeItem(at: mappe) }
        }
        // Den indre skjermen viser arket som en boble: pek på prikke-menyen øverst til høyre
        if let boble = ark.popoverPresentationController, let flate = top.view {
            boble.sourceView = flate
            boble.sourceRect = CGRect(x: flate.bounds.maxX - 60, y: flate.safeAreaInsets.top + 4, width: 44, height: 44)
        }
        top.present(ark, animated: true)
    }

    /// TOPAS-fanene: be skallet hente nye data, så vanlig TOPAS aldri glimter fram.
    /// Bare hvis skallet ikke kjører (innlogging o.l.) lastes siden på vanlig måte.
    private func refreshTopas(_ site: Site, fallback: URL?) {
        let v = view(for: site)
        v.evaluateJavaScript("window.__jobbRefresh ? window.__jobbRefresh() : false", in: nil, in: .page) { result in
            if case .success(let ok) = result, (ok as? Bool) == true { return }
            Task { @MainActor in
                if let fallback { v.load(URLRequest(url: fallback)) } else { v.reload() }
            }
        }
    }
    /// Ruta i FIDO for toget du kjører nå eller skal kjøre.
    func fidoRouteURL() -> URL? {
        guard let t = nextTrains.first else { return nil }
        let p = t.date.split(separator: "-")
        guard p.count == 3 else { return nil }
        return URL(string: "https://fido.banenor.no/Rolle/Rute/\(p[2]).\(p[1]).\(p[0])/\(t.id)")
    }

    /// Siste gang appen logget inn selv på et nettsted (stopper hvis passordet er feil, så den ikke går i ring)
    private var autoLogin: [String: Date] = [:]
    /// Siste gang appen sendte inn det lagrede passordet selv. Ber siden om passord igjen like etter, er det avvist.
    private var autoPassord: [String: Date] = [:]

    /// Passord som er sendt inn, men ikke bekreftet ennå (feiljakt 12.12): lagres først når siden
    /// ikke ber om passord igjen innen 8 s, så et feilskrevet passord ikke erstatter det riktige.
    private var ventendeInnlogging: [String: (user: String, pass: String, id: UUID)] = [:]

    private func innlogging(_ host: String, _ d: [String: Any]) {
        if d["lagre"] as? Bool == true {
            let user = d["user"] as? String ?? ""
            guard let pass = d["pass"] as? String, !pass.isEmpty else {
                Innlogginger.lagre(host, user: user, pass: nil)   // bare brukernavnet
                return
            }
            let id = UUID()
            ventendeInnlogging[host] = (user, pass, id)
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(8))
                guard let self, let v = self.ventendeInnlogging[host], v.id == id else { return }
                self.ventendeInnlogging[host] = nil
                Innlogginger.lagre(host, user: v.user, pass: v.pass)
            }
            return
        }
        // Ber siden om passord igjen rett etter innsending, feilet innloggingen: behold det gamle passordet
        if d["trenger"] as? Bool == true, d["harPassordfelt"] as? Bool == true, ventendeInnlogging[host] != nil {
            ventendeInnlogging[host] = nil
            return
        }
        guard d["trenger"] as? Bool == true, var k = Innlogginger.hent(host) else { return }
        let harPassordfelt = d["harPassordfelt"] as? Bool ?? false
        // Ber siden om passord igjen rett etter at appen sendte det lagrede: passordet er avvist (f.eks. byttet).
        // Huskes også når appen åpnes igjen, så den ikke prøver det gamle passordet hver gang og låser kontoen
        // (feiljakt 2026-12-12-gk-jobb-13). Du logger inn selv; et passord som virker, lagres og opphever det.
        if harPassordfelt, let sist = autoPassord[host], Date().timeIntervalSince(sist) < 120 {
            autoPassord[host] = nil
            Innlogginger.avvis(host)
            k.avvist = true
        }
        if harPassordfelt && (k.pass == nil || k.avvist == true) { return }
        var send = Innlogginger.automatisk
        if let sist = autoLogin[host], Date().timeIntervalSince(sist) < 120 { send = false }   // innloggingen feilet nettopp
        if send { autoLogin[host] = Date() }
        if send && harPassordfelt { autoPassord[host] = Date() }
        guard let args = try? JSONSerialization.data(withJSONObject: [k.user, harPassordfelt ? (k.pass ?? "") : "", send]),
              let json = String(data: args, encoding: .utf8) else { return }
        for v in views.alle.values where v.url?.host == host {
            v.evaluateJavaScript("window.__jobbFyllInn && window.__jobbFyllInn(...\(json))", in: nil, in: .page, completionHandler: nil)
        }
    }

    /// Dine tog i dag og de neste (fra Dagsverk) til SharePoint-snarveien («Vognopptak i dag – Dine tog»)
    func pushMineTog() {
        // Dagens tog (også de du allerede har kjørt) først, så de neste fra TOPAS.
        // Bare de neste ga feil: etter siste tog i dag sto bare morgendagens tog der.
        let iDag = ISO8601DateFormatter.string(from: Date(), timeZone: .current, formatOptions: [.withFullDate])
        let dagens = DagsverkCache.kjoreTog[iDag] ?? []
        let ids = Array(NSOrderedSet(array: dagens + nextTrains.prefix(4).map(\.id))) as? [String] ?? []
        UserDefaults.standard.set(ids, forKey: "mineTog")
        guard let d = try? JSONSerialization.data(withJSONObject: ids), let json = String(data: d, encoding: .utf8) else { return }
        views[.vognopptak]?.evaluateJavaScript("window.__jobbMineTog = \(json); window.__jobbSetMineTog && window.__jobbSetMineTog(\(json))", in: nil, in: .defaultClient, completionHandler: nil)
    }

    /// Fortell FIDO-drakten hvilket tog som er ditt, så togfeltet i søket ikke står med et gammelt nummer.
    func fillFIDOTrain() {
        guard let t = nextTrains.first, let v = views[.fido],
              let d = try? JSONSerialization.data(withJSONObject: ["tog": t.id, "dato": t.date]),
              let json = String(data: d, encoding: .utf8) else { return }
        v.evaluateJavaScript("window.__jobbTog = \(json); window.__jobbFyllTog && window.__jobbFyllTog();", in: nil, in: .page, completionHandler: nil)
    }

    /// Les K+, ubetjent og kunngjøringer per stasjon fra ruta i FIDO-fanen, og gi det til Tog-fanen.
    func fetchFIDOStations(_ t: NextTrain) async {
        let p = t.date.split(separator: "-")
        guard p.count == 3 else { return }
        let sti = "/Rolle/Rute/\(p[2]).\(p[1]).\(p[0])/\(t.id)"
        guard let res = try? await runJS(.fido, file: "fido-stasjoner", world: .page, ready: { $0.path.hasPrefix(sti) }) as? [String: Any],
              let st = res["stasjoner"] as? [[String: Any]], !st.isEmpty else {
            fidoStatus = "Fikk ikke lest ruta for \(t.id) i FIDO (innlogget? står FIDO-fanen på ruta?)"
            return
        }
        let k = st.filter { $0["kpluss"] as? Bool == true }.count
        let u = st.filter { $0["ubetjent"] as? Bool == true }.count
        let kg = st.reduce(0) { $0 + ($1["kunngj"] as? Int ?? 0) }
        let f = DateFormatter(); f.dateFormat = "HH:mm"
        fidoStatus = "Sist lest \(f.string(from: Date())) for \(t.id): \(st.count) stasjoner, K+ på \(k), ubetjent på \(u), \(kg) kunngjøringer"
        fidoStasjoner = ["tog": t.id, "dato": t.date, "stasjoner": st]
        pushFido()
    }

    func pushFido() {
        let i = Innstillinger.shared
        var o = fidoStasjoner
        o["vis"] = ["k": i.fidoKpluss, "u": i.fidoUbetjent, "kg": i.fidoKunngjoringer]
        guard let d = try? JSONSerialization.data(withJSONObject: o), let json = String(data: d, encoding: .utf8) else { return }
        for site in [Site.tog, .dagsverk] {
            views[site]?.evaluateJavaScript("window.__jobbSetFido && window.__jobbSetFido(\(json))", in: nil, in: .page, completionHandler: nil)
        }
    }

    /// Er det noe å gå tilbake til? TOPAS-skallet dekker nettsiden, så historikken bak det teller ikke – pilen gjorde
    /// ingenting der (Tor 28.12.2026). Vises vanlig TOPAS (APC, Hendelser), går pilen til skallet igjen.
    func kanTilbake(_ site: Site) -> Bool {
        if site.topasView != nil { return topasOriginal.contains(site) || (delbar[site] != nil && harTilbake.contains(site)) }
        return harTilbake.contains(site)
    }
    func back(_ site: Site) {
        if topasOriginal.contains(site) { return kompaktVisning(site) }
        if view(for: site).canGoBack { view(for: site).goBack() }
    }

    /// Dra ned i en side som ruller inne i seg selv (TOPAS-skallet, Lok, SharePoint), meldt av `dra-ned.js`
    private func draNed(_ site: Site) {
        guard Date().timeIntervalSince(sistDratt[site] ?? .distantPast) > 2 else { return }
        sistDratt[site] = Date()
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        reload(site)
    }

    /// Hent telefonlisten fra SharePoint (i SharePoint-fanen, der innloggingen er).
    /// Kjøres når appen starter/kommer fram og lista er eldre enn et døgn, eller når du ber om det.
    func refreshPhonebook(force: Bool = false) {
        guard force || Phonebook.isStale else { return }
        phonebookPending = true
        phonebookStatus = "Henter telefonlista"
        let v = view(for: .vognopptak)
        if !v.isLoading, v.url?.host?.lowercased() == "nsbas.sharepoint.com" { runPhonebookFetch(in: v) }
        // Uten innlogging i SharePoint skjedde ingenting mer, og «Henter telefonliste …» ble stående for alltid
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(25))
            if self?.phonebookPending == true {
                self?.phonebookStatus = "Fikk ikke hentet telefonlista. Logg inn i SharePoint-fanen og prøv igjen."
            }
        }
    }

    private func runPhonebookFetch(in v: WKWebView) {
        guard phonebookPending, let js = Phonebook.extractorJS else { return }
        phonebookPending = false
        v.callAsyncJavaScript(js, arguments: [:], in: nil, in: .page) { [weak self] result in
            Task { @MainActor in
                guard let self else { return }
                switch result {
                case .success(let value):
                    let dict = value as? [String: Any]
                    let lines = dict?["linjer"] as? [String] ?? []
                    let source = dict?["kilde"] as? String ?? ""
                    if lines.isEmpty {
                        self.phonebookStatus = "Fant ingen navn i telefonlisten"
                    } else {
                        let changed = Phonebook.save(lines, source: source)
                        self.phonebookStatus = "Telefonliste: \(lines.count) personer"
                        if changed { self.phonebookChanged() }
                        self.syncContacts(userInitiated: false)
                    }
                case .failure(let error):
                    print("Telefonliste:", error)
                    self.phonebookStatus = "Fikk ikke lest telefonlista fra SharePoint. Prøv igjen."
                }
            }
        }
    }

    // MARK: TPO

    /// Hent et nytt øyeblikksbilde fra TPO så snart TPO-vinduet er innlogget.
    func refreshTPO(force: Bool = false) {
        if !force, let d = tpo?.hentetDato, Date().timeIntervalSince(d) < 15 * 60 { return }
        tpoPending = true
        let v = view(for: .tpo)
        if !v.isLoading, isTPOLoggedIn(v.url) { runTPOFetch(in: v) }
        else {
            tpoStatus = "Logger inn i TPO"
            // Står TPO på innloggingssiden: last den på nytt, så fyller appen inn den lagrede innloggingen
            if !v.isLoading, Date().timeIntervalSince(tpoSistInnlogging ?? .distantPast) > 120 {
                tpoSistInnlogging = Date()
                v.load(URLRequest(url: Site.tpo.home))
            }
            // Klarer ikke appen å logge inn selv (ingen lagret innlogging), må du gjøre det
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(25))
                if self.tpoPending { self.tpoTrengerInnlogging = true; self.tpoStatus = "Viser lagret kopi. Logg inn i TPO for å hente nytt." }
            }
        }
    }

    // MARK: Se et bestemt dagsverk (Tor 6.12.2026)

    /// jobb://dagsverk?dato=2026-12-07 – fra «Se i Jobb» i Almanakk.
    /// Snart (finnes i TOPAS): Dagsverk-fanen på den dagen. Ellers: dagen i TPO.
    func apne(_ url: URL) {
        guard url.scheme == "jobb" else { return }
        let q = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        guard let dato = q.first(where: { $0.name == "dato" })?.value, dato.count == 10 else { return }
        let naer = [TPOFormat.today(-1), TPOFormat.today(), TPOFormat.today(1)].contains(dato)
        if topasDager[dato] != nil || (topasDager.isEmpty && naer) {
            visDagsverk(dato)
        } else {
            selected = .tpo
            tpoVisDag = dato
        }
    }

    /// Dagsverk-fanen med dagsverket for en bestemt dato (skallet velger forrige/denne/neste)
    func visDagsverk(_ dato: String) {
        selected = .dagsverk
        onsketDag = dato   // sendes igjen når skallet melder seg klart (siden kan være midt i lasting)
        Task { @MainActor in try? await Task.sleep(for: .seconds(20)); if self.onsketDag == dato { self.onsketDag = nil } }
        let d = jsString(dato)
        view(for: .dagsverk).evaluateJavaScript("window.__jobbVisDag ? window.__jobbVisDag(\(d)) : (window.__jobbOnsketDag = \(d))",
                                               in: nil, in: .page, completionHandler: nil)
    }

    private func isTPOLoggedIn(_ url: URL?) -> Bool {
        guard let url, url.host?.lowercased() == "tpowebservice.nsb.no" else { return false }
        return url.path.hasPrefix("/app/") && !url.path.hasPrefix("/app/login")
    }

    private func runTPOFetch(in v: WKWebView) {
        guard tpoPending, let js = TPOStore.script else { return }
        tpoPending = false
        tpoStatus = "Henter fra TPO"
        // Tidsgrense 20 s (feiljakt 12.12): svarer ikke TPO, skal statusen ikke stå på «Henter» for alltid
        let flagg = EngangsFlagg()
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(20))
            guard let self, flagg.ta() else { return }
            self.tpoPending = true
            self.tpoStatus = "Viser lagret kopi. TPO svarte ikke – prøv Oppdater fra TPO."
        }
        v.callAsyncJavaScript(js, arguments: [:], in: nil, in: .page) { [weak self] result in
            Task { @MainActor in
                guard let self, flagg.ta() else { return }
                switch result {
                case .success(let value):
                    do {
                        guard let json = value as? String else { throw NSError(domain: "Jobb", code: 2) }
                        let ny = try TPOStore.save(json: json)
                        self.tpo = ny
                        HjemmeDeling.vakter(ny)
                        self.tpoStatus = "Lagret fra TPO \(TPOFormat.ago(Date()))"
                        self.tpoFetchedAt = Date()
                        self.varsleTPOEndringer()
                        self.tpoTrengerInnlogging = false
                    } catch {
                        self.tpoStatus = "Klarte ikke lese svaret fra TPO"
                    }
                case .failure(let error):
                    self.tpoPending = true // prøv igjen når du har logget inn
                    // TPO har logget deg ut: last TPO på nytt, så logger appen inn selv (lagret innlogging)
                    if "\(error)".localizedCaseInsensitiveContains("innlogget"),
                       Date().timeIntervalSince(self.tpoSistInnlogging ?? .distantPast) > 120 {
                        self.tpoSistInnlogging = Date()
                        self.tpoStatus = "Logger inn i TPO"
                        v.load(URLRequest(url: Site.tpo.home))
                        Task { @MainActor in
                            try? await Task.sleep(for: .seconds(25))
                            if self.tpoPending { self.tpoTrengerInnlogging = true; self.tpoStatus = "Viser lagret kopi. Logg inn i TPO for å hente nytt." }
                        }
                    } else {
                        self.tpoTrengerInnlogging = true
                        self.tpoStatus = "Viser lagret kopi. Logg inn i TPO for å hente nytt."
                    }
                }
            }
        }
    }

    /// Nye avvik mellom TPO og jobbkalenderen, og nye svar på henvendelser: varsling på telefonen.
    func varsleTPOEndringer() {
        guard let snap = tpo else { return }
        let funnet = TPOAvvik.finnMedNokkel(snap, PrivateCalendar.load())
        let svar = (snap.varselListe ?? []).map(TPOVarsel.fra).filter { $0.status != nil }
        let d = UserDefaults.standard
        // Ordnet liste (eldste først) med faste nøkler – ikke «I dag»/«I morgen», og ikke et Set som kastes tilfeldig (feiljakt 12.12)
        var liste = d.stringArray(forKey: "tpo.varslet") ?? []
        let kjent = Set(liste)
        let nyeAvvik = funnet.filter { !kjent.contains($0.nokkel) && !kjent.contains($0.tekst) }.map { $0.tekst }
        let nyeSvar = svar.filter { !kjent.contains($0.id) }
        for n in funnet.map({ $0.nokkel }) + svar.map({ $0.id }) where !kjent.contains(n) && !liste.contains(n) { liste.append(n) }
        d.set(Array(liste.suffix(300)), forKey: "tpo.varslet")
        guard !nyeAvvik.isEmpty || !nyeSvar.isEmpty else { return }
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound, .badge]) { ok, _ in
            guard ok else { return }
            if !nyeAvvik.isEmpty {
                let c = UNMutableNotificationContent()
                c.title = nyeAvvik.count == 1 ? "Endret tjeneste i TPO" : "\(nyeAvvik.count) endrede tjenester i TPO"
                c.body = nyeAvvik.prefix(4).joined(separator: "\n")
                c.categoryIdentifier = JobbVarsler.kategori
                center.add(UNNotificationRequest(identifier: "tpo-avvik-\(Date().timeIntervalSince1970)", content: c, trigger: nil))
            }
            for v in nyeSvar.prefix(3) {
                let c = UNMutableNotificationContent()
                c.title = "Henvendelse \(v.status?.lowercased() ?? "")"
                c.body = v.tekst
                c.categoryIdentifier = JobbVarsler.kategori
                center.add(UNNotificationRequest(identifier: "tpo-svar-\(v.id.hashValue)", content: c, trigger: nil))
            }
        }
    }

    /// Appen kommer fram etter en stund borte (på vei til jobb): vis toget du skal kjøre
    /// i Tog og FIDO, oppdater TOPAS og hent lok/vognopptak på nytt.

    /// Toget vognopptaket i SharePoint gjelder (tognummer i filnavnet), ellers neste tog.
    func atcTrain() -> (String?, VognInfo?) {
        let name = spPdf?.lastPathComponent.removingPercentEncoding ?? ""
        if let hit = trainInfo.first(where: { k, v in v.vogn != nil && name.range(of: "(^|[^0-9])\(k)([^0-9]|$)", options: .regularExpression) != nil }) {
            return (hit.key, hit.value.vogn)
        }
        if let t = nextTrains.first { return (t.id, trainInfo[t.id]?.vogn) }
        return (nil, nil)
    }

    /// Interne adresser er endret: legg inn skriptene på nytt og last sidene som bruker dem.
    func oppsettEndret() {
        for (site, v) in views.alle where site == .vognopptak || site.topasView != nil {
            installScripts(in: v.configuration.userContentController, for: site)
            if site == .vognopptak { v.load(URLRequest(url: Oppsett.spURL)) } else { v.reload() }
        }
    }

    /// Adressen til «Innsett og uttak» er lagt inn, endret eller fjernet: fanen åpner den nye adressen
    func innsettUttakEndret() {
        let ny = Oppsett.innsettUttakURL
        guard ny != innsettUttakURL else { return }
        innsettUttakURL = ny
        lastFeil[.innsettuttak] = nil
        if let v = views[.innsettuttak] { v.load(URLRequest(url: ny ?? URL(string: "about:blank")!)) }
    }

    /// «Registrer uttak» / «Registrer innsett» på en oppgave i Dagsverk: åpne fanen «Innsett og uttak».
    /// Står den ikke i sidemenyen, åpnes den bak de tre prikkene.
    func visInnsettUttak() {
        selected = .innsettuttak
    }

    /// Fyll ut og send «Lok til stamme»-skjemaet i bakgrunnen, og vis resultatet på raden i Dagsverk.
    func sendSkjema(_ req: SkjemaRequest) {
        guard skjemaSender == nil else { return }
        guard Oppsett.skjemaURL != nil else {
            pushSkjemaStatus(req.key, ["status": "feil", "svar": req.svar, "msg": "Legg inn skjemalenken under Innstillinger → Interne adresser"])
            return
        }
        pushSkjemaStatus(req.key, ["status": "sender", "svar": req.svar])
        let sender = skjemaKlargjor ?? SkjemaSender()
        skjemaKlargjor = nil
        skjemaSender = sender
        // Ferdig også om appen legges bort midt i sendingen (kodegjennomgang 21.12.2026)
        var bg = UIBackgroundTaskIdentifier.invalid
        bg = UIApplication.shared.beginBackgroundTask(withName: "skjema") { UIApplication.shared.endBackgroundTask(bg); bg = .invalid }
        sender.send(req) { [weak self] ok, msg, sum, usikker in
            defer { if bg != .invalid { UIApplication.shared.endBackgroundTask(bg); bg = .invalid } }
            guard let self else { return }
            self.skjemaSender = nil
            let f = DateFormatter(); f.dateFormat = "HH:mm"
            // «usikker»: kan være sendt – raden ber deg sjekke før du sender igjen, aldri en blind ny sending
            let status = ok ? "sendt" : (usikker ? "usikker" : "feil")
            self.pushSkjemaStatus(req.key, ["status": status, "svar": req.svar, "tid": f.string(from: Date()), "msg": ok ? sum : msg])
            self.skjemaResult += ok ? 1 : 0
        }
    }

    /// Vent 5 sekunder før skjemaet sendes, så et feiltrykk kan angres (Tor 12.12.2026).
    /// Et skjema som alt er sendt kan ikke trekkes tilbake – derfor ventes det før, ikke etter.
    func ventMedSkjema(_ req: SkjemaRequest) {
        // Mangler lenken, kommer feilmeldingen med en gang (sendSkjema viser den på raden)
        guard Oppsett.skjemaURL != nil else { sendSkjema(req); return }
        // Opptatt med et annet skjema: gi raden knappene tilbake, så du kan trykke igjen etterpå
        guard skjemaSender == nil, skjemaVenter == nil else { pushSkjemaStatus(req.key, nil); return }
        skjemaVentTil = Date().addingTimeInterval(5)
        skjemaVenter = req
        // Fyll ut skjemaet i mellomtiden, uten å sende: låser du telefonen, er det bare «Send» som står igjen
        let klargjor = SkjemaSender()
        klargjor.klargjor(req)
        skjemaKlargjor = klargjor
        skjemaVentTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled, let self, let r = self.skjemaVenter, r.id == req.id else { return }
            self.skjemaVenter = nil
            self.sendSkjema(r)
        }
    }

    /// Appen går i bakgrunnen mens skjemaet venter (låst skjerm, byttet app): send med en gang, så svaret aldri blir
    /// liggende usendt. Kontrollsenter og varselsenter teller ikke – da står boblen og angrefristen (21.12.2026).
    func sendVentendeSkjemaNaa() {
        skjemaVentTask?.cancel()
        skjemaVentTask = nil
        guard let r = skjemaVenter else { return }
        skjemaVenter = nil
        sendSkjema(r)
    }

    /// «Angre» i boblen: ingenting sendes, og raden i Dagsverk får «Send Ja» / «Send Nei» tilbake.
    func angreSkjema() {
        skjemaVentTask?.cancel()
        skjemaVentTask = nil
        skjemaKlargjor?.avbryt()
        skjemaKlargjor = nil
        guard let r = skjemaVenter else { return }
        skjemaVenter = nil
        pushSkjemaStatus(r.key, nil)
    }

    /// `st` = nil tar bort statusen (raden får knappene tilbake).
    private func pushSkjemaStatus(_ key: String, _ st: [String: String]?) {
        let verdi: Any
        if let st { verdi = st } else { verdi = NSNull() }
        let par: [Any] = [key, verdi]
        guard let data = try? JSONSerialization.data(withJSONObject: par), let args = String(data: data, encoding: .utf8) else { return }
        let js = "window.__jobbSkjemaStatus && window.__jobbSkjemaStatus(...\(args))"
        for site in [Site.dagsverk, .tog] { views[site]?.evaluateJavaScript(js, in: nil, in: .page, completionHandler: nil) }
    }

    func saveSteder() {
        StedLager.save(steder)
        pushSteder()
    }

    /// Bare steder med noe utfylt sendes til Dagsverk; navnene på tomme steder sendes for «Legg inn»-lenken.
    func pushSteder() {
        let list: [[String: Any]] = steder.map { s in
            ["navn": s.navn, "felt": s.felt.filter { !$0.verdi.trimmingCharacters(in: .whitespaces).isEmpty }.map { ["navn": $0.navn, "type": $0.type, "verdi": $0.verdi] }]
        }
        guard let d = try? JSONSerialization.data(withJSONObject: list), let json = String(data: d, encoding: .utf8) else { return }
        let js = "window.__jobbSetSteder && window.__jobbSetSteder(\(json))"
        for site in [Site.dagsverk, .tog] { views[site]?.evaluateJavaScript(js, in: nil, in: .page, completionHandler: nil) }
    }

    /// Vaktene som er endret i TPO, til banneret øverst på Dagsverk (Tor 20.12.2026). Godta/Avvis som venter på
    /// Almanakk regnes som besvart. Én linje per dag: «Fre. 8. Jan.: Kveld → Tidlig 11:10–18:17».
    func pushTPOEndringer() {
        var linjer: [String] = []
        if let snap = tpo {
            let samlet = TPOAvvik.samlet(snap, PrivateCalendar.load())
            let ventende = Set(JobbSvar.les().map(\.nokkel))
            for a in samlet.avvik where !ventende.contains(TPOAvvik.nokkelFor(a)) {
                let dag = TPOEndringRad.dag(a)
                if let f = samlet.forslag[a] {
                    let gammel = f.kalTittel.components(separatedBy: " (").first ?? f.kalTittel   // balanse-ok: «(» i strengen
                    if f.slett { linjer.append("\(dag): \(gammel) → ikke på jobb") }
                    else if let s = f.nyStart, let e = f.nySlutt {
                        linjer.append("\(dag): \(gammel) → \(f.navn ?? "Vakt") \(TPOTime.hm(s))–\(TPOTime.hm(e))")
                    }
                } else {
                    linjer.append("\(dag): se TPO")
                }
            }
        }
        guard let d = try? JSONSerialization.data(withJSONObject: linjer), let json = String(data: d, encoding: .utf8) else { return }
        views[.dagsverk]?.evaluateJavaScript("window.__jobbSetTpoEndringer && window.__jobbSetTpoEndringer(\(json))", in: nil, in: .page, completionHandler: nil)
    }

    /// Sporet du valgte i arket: tilbake til Dagsverk-siden.
    func setSpor(_ v: SporValg, _ spor: String) {
        guard let k = try? JSONSerialization.data(withJSONObject: [v.key, v.felt, spor]),
              let args = String(data: k, encoding: .utf8) else { return }
        let js = "window.__jobbSetSpor && window.__jobbSetSpor(...\(args))"
        for site in [Site.dagsverk, .tog] { views[site]?.evaluateJavaScript(js, in: nil, in: .page, completionHandler: nil) }
    }

    func wakeUp(after seconds: TimeInterval) {
        provFeiledeIgjen()
        vekkStengte()
        if seconds > 30 * 60 {
            fidoUserNavigated = false
            gtpsUserNavigated = false
            views[.tog]?.evaluateJavaScript("window.__jobbResetTrain && window.__jobbResetTrain()", in: nil, in: .page, completionHandler: nil)
            views[.dagsverk]?.evaluateJavaScript("window.__jobbRefresh && window.__jobbRefresh()", in: nil, in: .page, completionHandler: nil)
            runBriefing(force: true)
        } else {
            runBriefing()
        }
        // Rundt oppmøtet: står ikke loket klart, les lokparkering på nytt hver gang appen åpnes
        if !briefingRunning { refreshLok() }
    }

    /// Legg kollegaene inn i Kontakter som «Fornavn CN Etternavn». Første gang spør iOS om lov;
    /// etter det synkes det av seg selv hver gang telefonlista er hentet på nytt.
    func syncContacts(userInitiated: Bool) {
        guard userInitiated || ContactsSync.enabled else { return }
        let lines = Phonebook.load()
        guard !lines.isEmpty else { contactsStatus = "Telefonlista er ikke hentet ennå"; return }
        Task {
            guard await ContactsSync.requestAccess() else {
                contactsStatus = "Jobb har ikke tilgang til Kontakter (Innstillinger › Apper › Jobb)"
                return
            }
            ContactsSync.enabled = true
            UserDefaults.standard.set(true, forKey: "kontakter.harSynket")
            contactsStatus = "Synker kontakter"
            do {
                let r = try await Task.detached(priority: .utility) { try ContactsSync.sync(lines) }.value
                var deler: [String] = []
                if r.nye > 0 { deler.append("\(r.nye) nye") }
                if r.oppdatert > 0 { deler.append("\(r.oppdatert) oppdatert") }
                if r.finnesFraFor > 0 { deler.append("\(r.finnesFraFor) har du fra før") }
                contactsStatus = "Kontakter: " + (deler.isEmpty ? "alt er oppdatert" : deler.joined(separator: ", "))
            } catch {
                print("Kontakter:", error)
                contactsStatus = "Kontakter ble ikke synket. Prøv igjen senere."
            }
        }
    }

    /// Etter ny telefonliste: bygg skriptene på nytt og last TOPAS på nytt.
    func phonebookChanged() {
        phonebookCount = Phonebook.load().count
        for (site, v) in views.alle {
            installScripts(in: v.configuration.userContentController, for: site)
            if site.topasView != nil { v.reload() }
        }
    }

    // MARK: - Oppsett

    private func makeWebView(for site: Site) -> WKWebView {
        let cfg = WKWebViewConfiguration()
        cfg.websiteDataStore = .default() // felles og varig innlogging for alle fanene
        cfg.applicationNameForUserAgent = "Version/26.0 Mobile/15E148 Safari/604.1"
        cfg.allowsInlineMediaPlayback = true
        cfg.defaultWebpagePreferences.preferredContentMode = .mobile
        cfg.dataDetectorTypes = [.phoneNumber]
        installScripts(in: cfg.userContentController, for: site)
        cfg.userContentController.add(MessageProxy(self), name: "jobb")

        // Sidene må få en størrelse selv om fanen ikke vises (lokparkering leses ut fra oppsettet)
        let v = FaneVindu(frame: CGRect(x: 0, y: 0, width: 393, height: 852), configuration: cfg)
        v.vises = { [weak self] in self?.views.vekk(site) }
        v.navigationDelegate = self
        v.uiDelegate = self
        v.allowsBackForwardNavigationGestures = true
        #if DEBUG
        v.isInspectable = true
        #endif
        v.scrollView.contentInsetAdjustmentBehavior = .automatic
        // Dra ned for å laste siden på nytt, som i Safari (design-review 30.11.2026)
        let rc = UIRefreshControl()
        rc.addAction(UIAction { [weak self, weak rc] _ in
            self?.sistDratt[site] = Date()
            self?.reload(site)
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(0.8))
                rc?.endRefreshing()
            }
        }, for: .valueChanged)
        v.scrollView.refreshControl = rc
        tilbakeVakt[site] = v.observe(\.canGoBack, options: [.initial, .new]) { [weak self] wv, _ in
            Task { @MainActor in
                guard let self else { return }
                if wv.canGoBack { self.harTilbake.insert(site) } else { self.harTilbake.remove(site) }
            }
        }
        return v
    }

    private func installScripts(in ucc: WKUserContentController, for site: Site) {
        ucc.removeAllUserScripts()
        // Interne adresser (SharePoint-område, mapper) fra nøkkelringen, i begge skriptverdenene
        for world in [WKContentWorld.page, .defaultClient] {
            // Bare på jobbsidene som bruker dem (TOPAS og SharePoint), ikke på sider en lenke fører til (21.12.2026)
            ucc.addUserScript(WKUserScript(source: "if (location.hostname === 'tog.personell.vy.no' || location.hostname === 'nsbas.sharepoint.com') { \(Oppsett.js) }",
                                           injectionTime: .atDocumentStart, forMainFrameOnly: true, in: world))
        }
        // GTPS og FIDO: appen har kartknappene og mobilvisningen i søylen, så skriptene tegner ikke egne
        // knapper (Tor 13.12.2026). Android setter ikke flagget og beholder knappene i siden.
        ucc.addUserScript(WKUserScript(
            source: "if (location.hostname === 'gtps2.cargonet.no' || location.hostname === 'fido.banenor.no') { window.__jobbNativ = true; }",
            injectionTime: .atDocumentStart, forMainFrameOnly: true, in: .page))
        // «Mobilvisning» av eller på (Innstillinger): skriptene leser valget her, også etter omstart av appen
        if let m = MobilValg.nettsted(site) {
            ucc.addUserScript(WKUserScript(
                source: "if (location.hostname\(m.vert)) { try { sessionStorage.\(MobilValg.pa(site) ? "removeItem('\(m.nokkel)')" : "setItem('\(m.nokkel)', '1')"); } catch (e) {} }",
                injectionTime: .atDocumentStart, forMainFrameOnly: true, in: .page))
        }
        // Hvilken TOPAS-visning denne fanen skal vise (skallet skjuler da sin egen meny)
        if let view = site.topasView {
            // Skjul vanlig TOPAS fra første stund; skallet (i egen shadow-host) vises likevel.
            ucc.addUserScript(WKUserScript(
                source: """
                if (location.hostname === 'tog.personell.vy.no') {
                  window.__jobbView = '\(view)';
                  window.__jobbNativ = true;
                  if (!/^\\/login/.test(location.pathname) && !sessionStorage.getItem('topas-skall-av')) {
                    var st = document.createElement('style'); st.id = 'jobb-skjul';
                    st.textContent = 'body{visibility:hidden!important}';
                    document.documentElement.appendChild(st);
                  }
                }
                """,
                injectionTime: .atDocumentStart, forMainFrameOnly: true, in: .page))
        }
        // Telefonlisten legges klar før TOPAS-skallet starter.
        let tlf = Phonebook.load().joined(separator: "\n")
        let tlfJSON = (try? String(data: JSONEncoder().encode(tlf), encoding: .utf8)) ?? "\"\""
        ucc.addUserScript(WKUserScript(
            source: "if (location.hostname === 'tog.personell.vy.no') { window.__jobbTlf = \(tlfJSON); }",
            injectionTime: .atDocumentStart, forMainFrameOnly: true, in: .page))

        // Lokparkering og SharePoint-snarveien (isolert verden): appen har tittelen, og «Mobilvisning» står i Innstillinger,
        // så skriptene tegner ikke egen topplinje eller flytende knapp (kodegjennomgang 21.12.2026)
        ucc.addUserScript(WKUserScript(
            source: "if (/(^|\\.)cnlok\\.org$/.test(location.hostname) || location.hostname === 'nsbas.sharepoint.com') { window.__jobbNativ = true; }",
            injectionTime: .atDocumentStart, forMainFrameOnly: true, in: .defaultClient))

        let mine = (try? String(data: JSONSerialization.data(withJSONObject: UserDefaults.standard.stringArray(forKey: "mineTog") ?? []), encoding: .utf8)) ?? "[]"
        ucc.addUserScript(WKUserScript(
            source: "if (/sharepoint\\.com$/.test(location.hostname)) { window.__jobbMineTog = \(mine); }",
            // samme verden som sharepoint-snarvei.js (isolert), ellers ser skriptet aldri listen
            injectionTime: .atDocumentStart, forMainFrameOnly: true, in: .defaultClient))

        // TPO-innloggingen: merk feltene for brukernavn og passord, så iOS kjenner igjen skjemaet
        // og fyller ut begge feltene når du velger innloggingen fra nøkkelknappen over tastaturet.
        ucc.addUserScript(WKUserScript(
            source: """
            if (location.hostname === 'tpowebservice.nsb.no') {
              const merk = () => {
                const pw = document.querySelector('input[type=password]');
                if (!pw) return;
                pw.setAttribute('autocomplete', 'current-password');
                const form = pw.closest('form') || document;
                const u = [...form.querySelectorAll('input:not([type=password]):not([type=hidden]):not([type=checkbox])')][0];
                if (u) { u.setAttribute('autocomplete', 'username'); u.setAttribute('autocapitalize', 'none'); u.setAttribute('autocorrect', 'off'); }
              };
              new MutationObserver(merk).observe(document.documentElement, { childList: true, subtree: true });
              document.addEventListener('DOMContentLoaded', merk);
            }
            """,
            injectionTime: .atDocumentStart, forMainFrameOnly: true, in: .page))

        for s in PageScript.all {
            guard let src = s.source else { continue }
            ucc.addUserScript(WKUserScript(
                source: src,
                injectionTime: s.atStart ? .atDocumentStart : .atDocumentEnd,
                forMainFrameOnly: true,
                in: s.world == .page ? .page : .defaultClient))
        }
    }

    /// Klokka på stasjonsraden i Tog: hvilket tog/stasjon «Varsle når toget går herfra» gjelder
    func sendTogVarsel(_ nokler: [String]) {
        let arg = (try? JSONSerialization.data(withJSONObject: nokler)).flatMap { String(data: $0, encoding: .utf8) } ?? "[]"
        for v in views.alle.values { v.evaluateJavaScript("window.__jobbTogVarsel && window.__jobbTogVarsel(\(arg))", in: nil, in: .page, completionHandler: nil) }
    }

    private func site(of webView: WKWebView) -> Site? {
        views.alle.first(where: { $0.value === webView })?.key
    }

    /// Meldinger fra TOPAS-skallet: bytt fane, eller vis et tog i Tog-fanen.
    func handle(_ body: Any, opphav: String? = nil, fra webView: WKWebView? = nil) {
        let side = webView.flatMap { site(of: $0) }
        guard let msg = body as? [String: Any] else { return }
        // Bare jobbsidene får styre appen (kodegjennomgang 21.12.2026): en annen side som havner i en fane
        // (lenke, innloggingsside) kan bare melde innlogging for sitt eget domene, sjekket under.
        if msg["innlogging"] == nil {
            guard let opphav, !opphav.isEmpty, let u = URL(string: "https://" + opphav), Site.owner(of: u) != nil else { return }
        }
        if let list = msg["next"] as? [[String: Any]] {
            let tog: [NextTrain] = list.compactMap { d in
                guard let id = d["id"] as? String, let date = d["date"] as? String else { return nil }
                return NextTrain(id: id, date: date, start: d["start"] as? String ?? "", end: d["end"] as? String ?? "", oppmote: d["oppmote"] as? String ?? "", park: d["park"] as? Bool ?? false,
                                 fra: d["fra"] as? String ?? "", til: d["til"] as? String ?? "", dv: d["dv"] as? String ?? "")
            }
            // Skallet sender tom liste bare når TOPAS har svart uten tog. Ble alle togene i en
            // ikke-tom liste uleselige, er det ikke «ingen tog» – da beholdes det vi har.
            if tog.isEmpty && !list.isEmpty { return }
            trainsChanged(tog)
            return
        }
        if let o = msg["okt"] {
            // `okt: false` = TOPAS har svart og du har ingen økt framover (vakta er slettet eller flyttet):
            // da skal widget og klokke tømmes. En økt som ikke lar seg lese, endrer ingenting.
            if o as? Bool == false { oktChanged(nil, lest: true) }
            else if let ny = JobbWidgetOkt.fra(o as? [String: Any]) { oktChanged(ny) }
            return
        }
        if let d = msg["innlogging"] as? [String: Any], let host = d["host"] as? String {
            // En side på et annet domene skal ikke kunne overskrive innloggingen for en jobbside
            if let opphav, opphav.lowercased() != host.lowercased() { return }
            innlogging(host, d); return
        }
        // Banneret «vakter endret i TPO» på Dagsverk åpner TPO-fanen (Tor 20.12.2026)
        if let side = msg["visSide"] as? String, let s = Site(rawValue: side) { selected = s; return }
        if let k = msg["kvitter"] as? [String: Any] {
            if let n = (k["antall"] as? NSNumber)?.intValue { kvitterEndret(max(0, n)) }
            return
        }
        if let html = msg["dagCache"] as? String {
            DagsverkCache.save(html)
            if let dato = msg["dato"] as? String, !dato.isEmpty { HjemmeDeling.skjerm(html, dato: dato) }
            return
        }
        // Kartknappene i søylen og Apples valgark (13.12.2026)
        if msg["draNed"] != nil, let s = side { draNed(s); return }
        if let on = msg["gtpsMobil"] as? Bool { if on != gtpsMobil { gtpsMobil = on }; return }
        if let on = msg["fidoDrakt"] as? Bool { if on != fidoDrakt { fidoDrakt = on }; return }
        if let d = msg["topasOriginal"] as? [String: Any], let vis = d["vis"] as? String, let s = Site.fromTopasView(vis) {
            if d["pa"] as? Bool == true { topasOriginal.insert(s) } else { topasOriginal.remove(s) }
            return
        }
        if let d = msg["lpmeny"] as? [String: Any], let id = d["id"] as? String {
            let s = (d["vis"] as? String).flatMap { Site.fromTopasView($0) } ?? .dagsverk
            lpmeny = LpMeny(id: id, dato: d["dato"] as? String ?? "", tittel: d["tittel"] as? String ?? "Tog \(id)", site: s)
            return
        }
        if let d = msg["togVarsel"] as? [String: Any] {
            TogVarsel.shared.endret = { [weak self] k in self?.sendTogVarsel(k) }
            TogVarsel.shared.velg(d)
            return
        }
        if msg["klar"] != nil {
            TogVarsel.shared.endret = { [weak self] k in self?.sendTogVarsel(k) }
            sendTogVarsel(TogVarsel.shared.nokler)
            dagKlar = true
            if let d = onsketDag { onsketDag = nil; visDagsverk(d); onsketDag = nil }
            return
        }
        if let d = msg["kjoreTog"] as? [String: [String]] {
            var alle = DagsverkCache.kjoreTog
            for (dato, tog) in d { alle[dato] = tog }
            if alle != DagsverkCache.kjoreTog { DagsverkCache.kjoreTog = alle; JobbEksport.skriv(tpo); pushMineTog() }
            return
        }
        if let d = msg["planDager"] as? [String: String] {
            if d != topasDager { topasDager = d; DagsverkCache.topasDager = d }
            return
        }
        if let kart = msg["kart"] as? String { showOnMap(kart); return }
        if let sted = msg["steder"] as? String { stederFokus = sted; return }
        if msg["innsettUttak"] != nil { visInnsettUttak(); return }
        if let d = msg["sporvalg"] as? [String: Any], let key = d["key"] as? String, let felt = d["felt"] as? String {
            sporvalg = SporValg(key: key, felt: felt, valg: d["valg"] as? [String] ?? [], valgt: d["valgt"] as? String ?? "", tittel: d["tittel"] as? String ?? "Velg spor", totrinn: d["totrinn"] as? Bool ?? false)
            return
        }
        if let d = msg["skjema"] as? [String: Any] {
            let req = SkjemaRequest(svar: d["svar"] as? String ?? "ja", tog: d["tog"] as? String ?? "", dato: d["dato"] as? String ?? "")
            if d["aapne"] as? Bool == true { skjema = req } else { ventMedSkjema(req) }
            return
        }
        if let t = msg["topp"] as? [String: Any] {
            if t["side"] as? String == "tog" {
                let ny = t["tittel"] as? String ?? ""
                if ny != togTittel { togTittel = ny }
                return
            }
            let ny = DagTopp(tittel: t["tittel"] as? String ?? "", dag: t["dag"] as? String ?? "")
            if ny != dagTopp { dagTopp = ny }
            return
        }
        if let r = msg["lokRefresh"] {
            let d = r as? [String: Any]
            refreshLok(manual: true, id: d?["id"] as? String, date: d?["date"] as? String)
            return
        }
        if let go = msg["go"] as? String, let target = Site.fromTopasView(go) {
            selected = target
        } else if let t = msg["train"] as? [String: Any],
                  let id = t["id"] as? String, let date = t["date"] as? String {
            selected = .tog
            if let v = views[.tog], !v.isLoading {
                showTrain(id: id, date: date, in: v)
            } else {
                pendingTrain = (id, date)
                _ = view(for: .tog)
            }
        }
    }

    /// Nytt antall som må kvitteres: lagre det (med tidspunkt) og sett merket på app-ikonet.
    func kvitterEndret(_ n: Int) {
        let d = UserDefaults.standard
        d.set(Date(), forKey: "kvitter.oppdatert")
        if n != kvitterAntall { kvitterAntall = n }
        d.set(n, forKey: "kvitter.antall")
        Self.settIkonMerke(n)
    }

    /// Merket på app-ikonet. Ber om lov til merker (sammen med varsler) første gang det trengs.
    nonisolated static func settIkonMerke(_ n: Int) {
        UNUserNotificationCenter.current().getNotificationSettings { s in
            if n > 0 && s.authorizationStatus == .notDetermined {
                UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in
                    UNUserNotificationCenter.current().setBadgeCount(n, withCompletionHandler: nil)
                }
            } else {
                UNUserNotificationCenter.current().setBadgeCount(n, withCompletionHandler: nil)
            }
        }
    }

    /// Søkefeltet i Tog-fanen: åpne togsiden for et tognummer (dagens dato). Samme side som fra Dagsverk.
    func sokTog(_ tekst: String) {
        let id = tekst.filter { $0.isASCII && $0.isNumber }
        guard !id.isEmpty else { return }
        let date = TPOFormat.today()
        selected = .tog
        if let v = views[.tog], !v.isLoading {
            showTrain(id: id, date: date, in: v)
        } else {
            pendingTrain = (id, date)
            _ = view(for: .tog)
        }
    }

    /// Søkefeltet i Tog er åpnet eller lukket: skallet viser «Dine tog» mens det er åpent
    func togListe(_ vis: Bool) {
        views[.tog]?.evaluateJavaScript("window.__jobbTogListe && window.__jobbTogListe(\(vis ? "true" : "false"))", in: nil, in: .page, completionHandler: nil)
    }

    private func showTrain(id: String, date: String, in v: WKWebView) {
        let js = "window.__jobbShowTrain && window.__jobbShowTrain(\(jsString(id)), \(jsString(date)))"
        v.evaluateJavaScript(js, in: nil, in: .page, completionHandler: nil)
    }

    private func jsString(_ s: String) -> String {
        (try? String(data: JSONEncoder().encode(s), encoding: .utf8)) ?? "\"\""
    }
}

extension WebStore: WKNavigationDelegate, WKUIDelegate {
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = action.request.url else { return decisionHandler(.allow) }

        // Telefon, e-post o.l. til iOS
        if let scheme = url.scheme?.lowercased(), !["http", "https", "about", "blob", "data"].contains(scheme) {
            UIApplication.shared.open(url)
            return decisionHandler(.cancel)
        }

        // Du har selv navigert i FIDO/GTPS: ikke flytt deg tilbake til neste tog
        if action.navigationType == .linkActivated || action.navigationType == .formSubmitted, let here = site(of: webView) {
            if here == .fido { fidoUserNavigated = true }
            if here == .gtps { gtpsUserNavigated = true }
        }

        // Lenke til en annen jobbside: bytt til den fanen i stedet
        let isMain = action.targetFrame?.isMainFrame ?? true
        if isMain, action.navigationType == .linkActivated,
           let target = Site.owner(of: url), let here = site(of: webView), !target.sameSite(as: here) {
            decisionHandler(.cancel)
            open(url, in: target)
            return
        }
        decisionHandler(.allow)
    }

    // target="_blank" og window.open: åpne i riktig fane i stedet for nytt vindu
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = action.request.url {
            if let target = Site.owner(of: url), let here = site(of: webView), !target.sameSite(as: here) { open(url, in: target) }
            else { webView.load(action.request) }
        }
        return nil
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        if let s = site(of: webView) {
            views.lastes(s)
            loading[s] = true
            ventMime[s] = nil
            if lastFeil[s] != nil { lastFeil[s] = nil }
        }
    }

    // Filer nettvinduet ikke kan vise (før: ingenting skjedde): last ned og åpne i forhåndsvisningen
    func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse,
                 decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        let lastNed = navigationResponse.isForMainFrame && !navigationResponse.canShowMIMEType
        // Husk hva slags innhold fanen får, så «Del» bare vises når den viser en PDF eller en annen fil
        if navigationResponse.isForMainFrame, !lastNed, let s = site(of: webView) {
            ventMime[s] = navigationResponse.response.mimeType?.lowercased() ?? ""
        }
        decisionHandler(lastNed ? .download : .allow)
    }
    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
        download.delegate = self
    }
    func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
        download.delegate = self
    }
    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        guard let s = site(of: webView) else { return }
        harSide.insert(s)
        sideMime[s] = ventMime.removeValue(forKey: s)
        oppdaterDelbar(s, webView)
    }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        webView.scrollView.refreshControl?.endRefreshing()
        guard let s = site(of: webView) else { return }
        loading[s] = false
        oppdaterDelbar(s, webView)
        // Innloggingen (eller en annen side enn TOPAS) skal synes – ikke det lagrede bildet
        if s == .dagsverk, webView.url?.host?.lowercased() != "tog.personell.vy.no" || webView.url?.path.hasPrefix("/login") == true { dagKlar = true }
        if s == .vognopptak {
            let u = webView.url
            let isPdf = u.map { $0.pathExtension.lowercased() == "pdf" || $0.absoluteString.lowercased().contains(".pdf") } ?? false
            if isPdf, u != spPdf { atcHidden = false }
            spPdf = isPdf ? u : nil
        }
        // TOPAS-skallet starter litt etter at siden er lastet: gi det lok-/vognopptaksinfo
        if s.topasView != nil {
            Task { @MainActor in
                for delay in [1.5, 5.0] {
                    try? await Task.sleep(for: .seconds(delay))
                    if !self.trainInfo.isEmpty { self.pushInfoToTopas() }
                    self.pushSteder()
                    self.pushTPOEndringer()
                    self.pushFido()
                }
            }
        }
        if s == .vognopptak { pushMineTog() }
        if s == .fido {
            fillFIDOTrain()
            if let t = nextTrains.first { Task { try? await Task.sleep(for: .seconds(2)); await self.fetchFIDOStations(t) } }
        }
        if s == .tpo, isTPOLoggedIn(webView.url) {
            if tpoPending || (tpo?.hentetDato).map({ Date().timeIntervalSince($0) > 15 * 60 }) ?? true {
                tpoPending = true
                runTPOFetch(in: webView)
            }
        }
        if s == .vognopptak, phonebookPending, webView.url?.host?.lowercased() == "nsbas.sharepoint.com" {
            runPhonebookFetch(in: webView)
        }
        if s == .tog, let t = pendingTrain {
            pendingTrain = nil
            showTrain(id: t.id, date: t.date, in: webView)
        }
    }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        if let s = site(of: webView) { loading[s] = false }
    }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        guard let s = site(of: webView) else { return }
        loading[s] = false
        webView.scrollView.refreshControl?.endRefreshing()
        // Avbrutt av appen selv (ny adresse, lenke flyttet til en annen fane, nedlasting) er ikke en feil
        let e = error as NSError
        if e.domain == NSURLErrorDomain && e.code == NSURLErrorCancelled { return }
        if e.domain == "WebKitErrorDomain" { return }
        // Står det en side der fra før (f.eks. Dagsverk hentet tidligere), får den stå – bare en tom fane får feilteksten
        if tom(s) { lastFeil[s] = Self.norskNettfeil(e, ellers: "Siden svarte med en feil") + " · feilkode \(e.code)" }
    }

    // Prosessen bak en side kan bli stengt av iOS i bakgrunnen – last på nytt. Fanen som vises lastes med en gang, de skjulte etter tur.
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        guard webView.window == nil, let s = site(of: webView) else { webView.reload(); return }
        views.erStengt(s)
        vekkStengte()
    }

    // Enkle JavaScript-dialoger (alert/confirm) som sidene bruker
    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
        present(message, cancel: nil, ok: "Lukk") { _ in completionHandler() }
    }
    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
        present(message, cancel: "Avbryt", ok: "Godta") { completionHandler($0) }
    }
    /// Sidenes prompt(): før svarte appen alltid «avbrutt» (feiljakt 12.12.2026)
    func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String, defaultText: String?,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (String?) -> Void) {
        var felt: UITextField?
        present(prompt, cancel: "Avbryt", ok: "Bruk teksten", tekst: { f in f.text = defaultText; felt = f }) { svar in
            completionHandler(svar ? (felt?.text ?? "") : nil)
        }
    }

    private func present(_ message: String, cancel: String?, ok: String, tekst: ((UITextField) -> Void)? = nil,
                         done: @escaping (Bool) -> Void) {
        let a = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        if let tekst { a.addTextField(configurationHandler: tekst) }
        if let cancel { a.addAction(UIAlertAction(title: cancel, style: .cancel) { _ in done(false) }) }
        a.addAction(UIAlertAction(title: ok, style: .default) { _ in done(true) })
        guard let root = UIApplication.shared.connectedScenes
            .compactMap({ ($0 as? UIWindowScene)?.keyWindow?.rootViewController }).first else { return done(false) }
        var top = root
        while let p = top.presentedViewController { top = p }
        top.present(a, animated: true)
    }
}

// MARK: - Nedlastede filer i systemets forhåndsvisning (funksjonsgjennomgangen 12.12.2026)
extension WebStore: WKDownloadDelegate {
    func download(_ download: WKDownload, decideDestinationUsing response: URLResponse, suggestedFilename: String,
                  completionHandler: @escaping (URL?) -> Void) {
        // Egen undermappe per fil, så navnet beholdes og målet aldri finnes fra før
        let mappe = Self.nedlastingsmappe.appendingPathComponent(UUID().uuidString, isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: mappe, withIntermediateDirectories: true)
        } catch {
            completionHandler(nil)
            return
        }
        let navn = suggestedFilename.replacingOccurrences(of: "/", with: "-")
        let fil = mappe.appendingPathComponent(navn.isEmpty ? "Dokument" : navn)
        nedlastinger[download] = fil
        completionHandler(fil)
    }

    func downloadDidFinish(_ download: WKDownload) {
        let delFra = delNedlasting.removeValue(forKey: download)
        if let delFra { delingFerdig(delFra) }
        guard let fil = nedlastinger.removeValue(forKey: download) else { return }
        Personvern.beskytt(fil)
        // Hentet for «Del»: rett til delingsarket, ikke forhåndsvisningen
        if let delFra { visDeling(fil, fra: delFra); return }
        let kilde = Forhandsvisning(fil: fil)
        kilde.lukket = { [weak self] in self?.forhandsvisning = nil }
        let ql = QLPreviewController()
        ql.dataSource = kilde
        ql.delegate = kilde
        guard let root = UIApplication.shared.connectedScenes
            .compactMap({ ($0 as? UIWindowScene)?.keyWindow?.rootViewController }).first else { return }
        var top = root
        while let p = top.presentedViewController { top = p }
        forhandsvisning = kilde
        top.present(ql, animated: true)
    }

    func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        if let fil = nedlastinger.removeValue(forKey: download) { try? FileManager.default.removeItem(at: fil.deletingLastPathComponent()) }
        if let delFra = delNedlasting.removeValue(forKey: download) { delingFerdig(delFra) }
        let e = error as NSError
        if e.domain == NSURLErrorDomain && e.code == NSURLErrorCancelled { return }
        // Banner øverst med tjeneste, feilkode og «Prøv igjen» – ikke en boks som må trykkes bort (kodegjennomgang 21.12.2026)
        let site = download.webView.flatMap { self.site(of: $0) } ?? selected
        let req = download.originalRequest
        nedlastFeil = NedlastFeil(site: site, tittel: "Fikk ikke lastet ned fila fra \(site.title)", kode: e.code,
                                  tekst: Self.norskNettfeil(e)) { [weak self] in
            guard let self else { return }
            guard let req else { self.reload(site); return }
            self.view(for: site).startDownload(using: req) { [weak self] d in
                MainActor.assumeIsolated { d.delegate = self }
            }
        }
    }

    /// «Prøv igjen» i banneret
    func provNedlastingIgjen() {
        guard let f = nedlastFeil else { return }
        nedlastFeil = nil
        f.provIgjen()
    }

    /// Kort norsk forklaring av en nettverksfeil (localizedDescription kan være engelsk)
    nonisolated static func norskNettfeil(_ e: NSError, ellers: String = "Nedlastingen stoppet") -> String {
        guard e.domain == NSURLErrorDomain else { return ellers }
        switch e.code {
        case NSURLErrorNotConnectedToInternet, NSURLErrorNetworkConnectionLost: return "Uten nett"
        case NSURLErrorTimedOut: return "Siden svarte ikke i tide"
        case NSURLErrorUserAuthenticationRequired, NSURLErrorUserCancelledAuthentication: return "Logget ut – logg inn og prøv igjen"
        case NSURLErrorCannotFindHost, NSURLErrorCannotConnectToHost, NSURLErrorDNSLookupFailed: return "Fant ikke serveren"
        default: return ellers
        }
    }
}

/// Feil ved nedlasting, vist som banner øverst i fanen
struct NedlastFeil: Identifiable {
    let id = UUID()
    let site: Site
    let tittel: String
    let kode: Int
    let tekst: String
    let provIgjen: () -> Void
}

/// Fila som vises i systemets forhåndsvisning. Slettes fra telefonen når visningen lukkes.
@MainActor
final class Forhandsvisning: NSObject, QLPreviewControllerDataSource, QLPreviewControllerDelegate {
    let fil: URL
    var lukket: (() -> Void)?
    init(fil: URL) { self.fil = fil }

    func numberOfPreviewItems(in controller: QLPreviewController) -> Int { 1 }
    func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem { fil as NSURL }
    func previewControllerDidDismiss(_ controller: QLPreviewController) {
        try? FileManager.default.removeItem(at: fil.deletingLastPathComponent())
        lukket?()
    }
}

/// Det skallet melder om toppen av Dagsverk, vist i navigasjonslinja og verktøylinja (12.12.2026)
struct DagTopp: Equatable {
    var tittel = ""
    var dag = ""
}

/// Holder svak referanse til WebStore, så meldingskanalen ikke holder den i live.
final class MessageProxy: NSObject, WKScriptMessageHandler {
    weak var store: WebStore?
    init(_ store: WebStore) { self.store = store }
    func userContentController(_ ucc: WKUserContentController, didReceive message: WKScriptMessage) {
        let body = message.body
        // Hvilket nettsted meldingen faktisk kommer fra (ikke det siden selv påstår) – feiljakt 12.12
        let opphav = message.frameInfo.securityOrigin.host
        let vindu = message.webView
        Task { @MainActor in self.store?.handle(body, opphav: opphav, fra: vindu) }
    }
}

// MARK: - Varsel når lokparkeringen endrer seg mens du kjører (Tor 7.12.2026)
@MainActor
extension WebStore {
    /// Kalles av `Kjoring` hvert 2. minutt mens en «Kjør»-oppgave pågår. Leser lokparkering på nytt og
    /// varsler når sporet (eller planen) for loket ditt endrer seg. At du selv parkerer det (planlagt → står der) varsles ikke.
    func folgLokparkering(_ id: String) async {
        // Ikke last siden på nytt mens du ser på den
        if UIApplication.shared.applicationState == .active, selected == .lok { return }
        guard !lokRefreshing else { return }
        let sig = { (l: LokInfo?) -> String? in
            guard let l, l.park != nil || l.parkDetaljer != nil else { return nil }
            return (l.parkDetaljer ?? l.park ?? "").replacingOccurrences(of: "står på", with: "planlagt")
        }
        if lokVarselSig[id] == nil { lokVarselSig[id] = sig(trainInfo[id]?.lok) ?? "" }
        let t = nextTrains.first { $0.id == id } ?? NextTrain(id: id, date: "", start: "", end: "")
        lokRefreshing = true
        await lookupLok(t, reloadParking: true)
        lokRefreshing = false
        // Fikk vi ikke lest parkeringen (f.eks. siden svarte ikke), sies det ingenting
        guard let lok = trainInfo[id]?.lok, let ny = sig(lok), ny != lokVarselSig[id] else { return }
        lokVarselSig[id] = ny
        let c = UNMutableNotificationContent()
        c.title = "Lokparkering endret – \(lok.tekst)"
        c.body = lok.parkDetaljer ?? lok.park ?? ""
        c.sound = .default
        c.interruptionLevel = .timeSensitive
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "lokpark-\(id)-\(Date().timeIntervalSince1970)", content: c, trigger: nil))
    }
}

// MARK: - Kartknappene i søylen og Apples valgark (Tor 13.12.2026, skissene b25-09 og b27-04)
/// Langt trykk på et tog i Dagsverk: tittelen og toget valgarket gjelder
struct LpMeny: Identifiable, Equatable {
    let id: String
    let dato: String
    let tittel: String
    let site: Site
}

/// Ett lok i lokarket i GTPS («Velg lok»), slik `gtps-mobil.js` sender det
struct GtpsLok: Identifiable {
    let id: String
    let navn: String
    let tog: String
    let hvor: String
    let info: String
    let sok: String
    let avvik: Int?
    let fersk: Bool
}

struct GtpsSeksjon: Identifiable {
    let id: String   // overskriften
    let lok: [GtpsLok]
}

/// «Mobilvisning» per nettsted, lagret på telefonen. Skriptene leser den samme nøkkelen i sessionStorage som før.
enum MobilValg {
    static func pa(_ s: Site) -> Bool { UserDefaults.standard.object(forKey: "innst.mobil.\(s.rawValue)") as? Bool ?? true }
    static func sett(_ s: Site, _ on: Bool) { UserDefaults.standard.set(on, forKey: "innst.mobil.\(s.rawValue)") }
    static func nettsted(_ s: Site) -> (vert: String, nokkel: String)? {
        switch s {
        case .gtps: (" === 'gtps2.cargonet.no'", "gtps-mobil-av")
        case .fido: (" === 'fido.banenor.no'", "fido-drakt-av")
        case .lok: (".endsWith('cnlok.org')", "lok-mobil-av")
        case .vognopptak: (" === 'nsbas.sharepoint.com'", "sp-snarvei-av")
        default: nil
        }
    }
}

struct GtpsListe {
    var lok: [GtpsLok] = []
    var seksjoner: [GtpsSeksjon] = []
    var cur = ""
    var fersk = 0
}

@MainActor
extension WebStore {
    /// Kjør en funksjon i skriptet i en fane (uten svar)
    private func kallSkript(_ site: Site, _ js: String) {
        views[site]?.evaluateJavaScript(js, in: nil, in: .page, completionHandler: nil)
    }

    // GTPS
    func gtpsVisAlle() { kallSkript(.gtps, "window.__jobbGtpsVisAlle && window.__jobbGtpsVisAlle()") }

    /// Lagre valget, og la skriptet som kjøres ved neste sidelasting følge det
    private func lagreMobil(_ site: Site, _ on: Bool) {
        MobilValg.sett(site, on)
        if let v = views.alle[site] { installScripts(in: v.configuration.userContentController, for: site) }
    }

    func settGtpsMobil(_ on: Bool) {
        gtpsMobil = on
        lagreMobil(.gtps, on)
        kallSkript(.gtps, "window.__jobbGtpsMobil && window.__jobbGtpsMobil(\(on ? "true" : "false"))")
    }

    func velgGtpsLok(_ id: String) {
        gtpsUserNavigated = true   // du har selv valgt lok: ikke flytt kartet tilbake til neste tog
        kallSkript(.gtps, "window.__jobbGtpsVelg && window.__jobbGtpsVelg(\(jsString(id)))")
    }

    /// Lok-lista til «Velg lok», hentet av skriptet i GTPS-fanen
    func hentGtpsLok() async throws -> GtpsListe {
        guard let v = views[.gtps] else {
            throw NSError(domain: "Jobb", code: 10, userInfo: [NSLocalizedDescriptionKey: "GTPS er ikke åpnet ennå."])
        }
        let r = try await Self.medTidsgrense(20, navn: "GTPS") {
            try await v.callAsyncJavaScript("return window.__jobbGtpsListe ? await window.__jobbGtpsListe() : null",
                                            arguments: [:], in: nil, contentWorld: .page)
        }
        guard let d = r as? [String: Any] else {
            throw NSError(domain: "Jobb", code: 11, userInfo: [NSLocalizedDescriptionKey: "Kartet i GTPS er ikke åpnet. Er du innlogget?"])
        }
        if let f = d["feil"] as? String, !f.isEmpty {
            throw NSError(domain: "Jobb", code: 12, userInfo: [NSLocalizedDescriptionKey: f])
        }
        let lok: [GtpsLok] = (d["lok"] as? [[String: Any]] ?? []).compactMap { x in
            guard let id = x["id"] as? String else { return nil }
            return GtpsLok(id: id, navn: x["navn"] as? String ?? id, tog: x["tog"] as? String ?? "",
                           hvor: x["hvor"] as? String ?? "", info: x["info"] as? String ?? "",
                           sok: x["sok"] as? String ?? "", avvik: (x["avvik"] as? NSNumber)?.intValue,
                           fersk: x["fersk"] as? Bool ?? false)
        }
        var perId: [String: GtpsLok] = [:]
        for l in lok where perId[l.id] == nil { perId[l.id] = l }
        let seksjoner: [GtpsSeksjon] = (d["seksjoner"] as? [[String: Any]] ?? []).compactMap { s in
            guard let t = s["tittel"] as? String else { return nil }
            let l = (s["ids"] as? [String] ?? []).compactMap { perId[$0] }
            return l.isEmpty ? nil : GtpsSeksjon(id: t, lok: l)
        }
        return GtpsListe(lok: lok, seksjoner: seksjoner, cur: d["cur"] as? String ?? "",
                         fersk: (d["fersk"] as? NSNumber)?.intValue ?? 0)
    }

    // Lokparkering og SharePoint: skriptene ligger i den isolerte verdenen
    func settLokMobil(_ on: Bool) {
        lokMobil = on
        lagreMobil(.lok, on)
        views[.lok]?.evaluateJavaScript("window.__jobbLokMobil && window.__jobbLokMobil(\(on ? "true" : "false"))", in: nil, in: .defaultClient, completionHandler: nil)
    }

    func settSpMobil(_ on: Bool) {
        spMobil = on
        lagreMobil(.vognopptak, on)
        views[.vognopptak]?.evaluateJavaScript("window.__jobbSpMobil && window.__jobbSpMobil(\(on ? "true" : "false"))", in: nil, in: .defaultClient, completionHandler: nil)
    }

    // FIDO
    func settFidoDrakt(_ on: Bool) {
        fidoDrakt = on
        lagreMobil(.fido, on)
        kallSkript(.fido, "window.__jobbDrakt && window.__jobbDrakt(\(on ? "true" : "false"))")
    }

    // TOPAS: «Kompakt visning» – det samme som «Skall»-knappen på Android
    func kompaktVisning(_ site: Site) {
        guard let v = views[site] else { return }
        v.evaluateJavaScript("window.__jobbSkall ? window.__jobbSkall() : false", in: nil, in: .page) { [weak self] result in
            if case .success(let ok) = result, (ok as? Bool) == true { return }
            Task { @MainActor in self?.tilSkallStart(site) }
        }
    }

    /// Slå på skallet igjen og åpne startsiden i TOPAS-fanen
    func tilSkallStart(_ site: Site) {
        topasOriginal.remove(site)
        let v = view(for: site)
        v.evaluateJavaScript("try { sessionStorage.removeItem('topas-skall-av'); } catch (e) {} true", in: nil, in: .page) { _ in
            Task { @MainActor in v.load(URLRequest(url: site.home)) }
        }
    }

    /// Et valg i valgarket ved langt trykk: kaller den samme funksjonen i skallet som menyen der
    func lpValg(_ valg: String, _ m: LpMeny) {
        guard let v = views[m.site] else { return }
        Task {
            let r: Any?
            do {
                r = try await v.callAsyncJavaScript("return window.__jobbLpValg ? window.__jobbLpValg(valg, id, dato) : null",
                                                    arguments: ["valg": valg, "id": m.id, "dato": m.dato],
                                                    in: nil, contentWorld: .page)
            } catch {
                // Før skjedde det ingenting når kallet feilet (kodegjennomgang 21.12.2026): banner med «Prøv igjen»
                let e = error as NSError
                nedlastFeil = NedlastFeil(site: m.site, tittel: valg == "vognopptak" ? "Fikk ikke åpnet vognopptaket" : valg == "lok" ? "Fikk ikke hentet lokparkering" : "Fikk ikke vist toget",
                                          kode: e.code, tekst: "Siden svarte ikke – er TOPAS innlogget?") { [weak self] in self?.lpValg(valg, m) }
                return
            }
            // «Åpne vognopptak»: som lenka i menyen (target=_blank) – i fanen adressen hører til
            guard valg == "vognopptak", let s = r as? String, let url = URL(string: s) else { return }
            if let target = Site.owner(of: url), !target.sameSite(as: m.site) { open(url, in: target) }
            else { v.load(URLRequest(url: url)) }
        }
    }
}
