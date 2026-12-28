import SwiftUI

/// Innstillinger: rekkefølge og skjuling av sidene, og hva Tog-fanen viser fra FIDO.
/// Lagres på telefonen (UserDefaults).
@MainActor
final class Innstillinger: ObservableObject {
    static let shared = Innstillinger()
    private let d = UserDefaults.standard

    /// Sidene i den rekkefølgen de står i menyen. Innstillinger står alltid sist.
    @Published var rekkefolge: [Site] { didSet { d.set(rekkefolge.map(\.rawValue), forKey: "innst.rekkefolge") } }
    /// Sidene som er slått av i menyen. De ligger bak de tre prikkene, ingen side er helt borte (Tor 28.12.2026)
    @Published var skjult: Set<Site> { didSet { d.set(skjult.map(\.rawValue), forKey: "innst.skjult") } }
    /// Tog-fanen: merker fra FIDO per stasjon
    @Published var fidoKpluss: Bool { didSet { d.set(fidoKpluss, forKey: "innst.fido.kpluss"); endret() } }
    @Published var fidoUbetjent: Bool { didSet { d.set(fidoUbetjent, forKey: "innst.fido.ubetjent"); endret() } }
    @Published var fidoKunngjoringer: Bool { didSet { d.set(fidoKunngjoringer, forKey: "innst.fido.kunngj"); endret() } }
    /// Live-aktivitet på låseskjermen under vakta (Tor 7.12.2026)
    @Published var liveAktivitet: Bool { didSet { d.set(liveAktivitet, forKey: "innst.live") } }
    /// Lokhjelp: er API-nøkkelen til Claude lagt inn? Fanen vises bare da. Selve nøkkelen ligger i nøkkelringen (KINokkel).
    @Published var kiNokkel: Bool
    var onChange: (() -> Void)?

    private init() {
        let alle = Site.allCases.filter { $0 != .innstillinger }
        let lagret = (d.stringArray(forKey: "innst.rekkefolge") ?? []).compactMap(Site.init(rawValue:)).filter { $0 != .innstillinger }
        var r = lagret + alle.filter { !lagret.contains($0) }
        // Én gang (Tor 21.12.2026): de fire fanene på den ytre skjermen er Dagsverk, Tog, FIDO og SharePoint
        if !d.bool(forKey: "innst.fireFaner") {
            let fire: [Site] = [.dagsverk, .tog, .fido, .vognopptak]
            r = fire + r.filter { !fire.contains($0) }
            d.set(r.map(\.rawValue), forKey: "innst.rekkefolge")
            var sk = Set((d.stringArray(forKey: "innst.skjult") ?? ["sirkulaerer"]))
            fire.forEach { sk.remove($0.rawValue) }
            d.set(Array(sk), forKey: "innst.skjult")
            d.set(true, forKey: "innst.fireFaner")
        }
        // Én gang (Tor 28.12.2026): bryteren betyr «står i sidemenyen», ikke «skjult». Fem på, resten bak de tre prikkene
        if !d.bool(forKey: "innst.femFaner") {
            let fem: [Site] = [.dagsverk, .tog, .fido, .vognopptak, .tpo]
            r = fem + r.filter { !fem.contains($0) }
            d.set(r.map(\.rawValue), forKey: "innst.rekkefolge")
            d.set(alle.filter { !fem.contains($0) }.map(\.rawValue), forKey: "innst.skjult")
            d.set(true, forKey: "innst.femFaner")
        }
        rekkefolge = r
        skjult = Set((d.stringArray(forKey: "innst.skjult") ?? []).compactMap(Site.init(rawValue:)))
        fidoKpluss = d.object(forKey: "innst.fido.kpluss") as? Bool ?? true
        fidoUbetjent = d.object(forKey: "innst.fido.ubetjent") as? Bool ?? false
        fidoKunngjoringer = d.object(forKey: "innst.fido.kunngj") as? Bool ?? false
        liveAktivitet = d.object(forKey: "innst.live") as? Bool ?? true
        kiNokkel = KINokkel.finnes
    }

    /// Så mange sider får plass i sidemenyen på den ytre skjermen, i tillegg til de tre prikkene
    static let maksIMenyen = 7
    /// Lokhjelp er skjult så lenge API-nøkkelen mangler
    private var tilgjengelige: [Site] { rekkefolge.filter { $0 != .lokhjelp || kiNokkel } }
    var iMenyen: [Site] { Array(tilgjengelige.filter { !skjult.contains($0) }.prefix(Self.maksIMenyen)) }
    var bakPrikkene: [Site] { let m = iMenyen; return tilgjengelige.filter { !m.contains($0) } }
    var synlige: [Site] { iMenyen + bakPrikkene + [.innstillinger] }

    /// Slå en side av eller på i sidemenyen. Er det fullt, flyttes den nederste av de andre bak de tre prikkene.
    func settIMenyen(_ site: Site, _ pa: Bool) {
        var ny = Set(tilgjengelige).subtracting(iMenyen)
        if pa {
            if let ut = iMenyen.last(where: { $0 != site }), !iMenyen.contains(site), iMenyen.count >= Self.maksIMenyen { ny.insert(ut) }
            ny.remove(site)
        } else { ny.insert(site) }
        // Lokhjelp uten nøkkel beholder valget sitt
        skjult = ny.union(skjult.subtracting(tilgjengelige))
    }
    private func endret() { onChange?() }
}

struct InnstillingerPage: View {
    @ObservedObject var store: WebStore
    @ObservedObject var innst = Innstillinger.shared
    @State private var lagrede = Innlogginger.alle()
    /// Brukernavnet per lagret innlogging – lest når lista endres, ikke fra nøkkelringen ved hver tegning (feiljakt 22.12.2026)
    @State private var brukere: [String: String] = [:]
    @State private var bekreftSlett = false
    @State private var visAdresser = false
    /// Lokhjelp: nøkkelen mens den skrives inn. Vises aldri igjen etter «Lagre».
    @State private var nyKINokkel = ""
    /// Varsler avslått for Jobb i iOS: da vises en rad som åpner iOS-innstillingene (12.12.2026)
    @State private var varslerAv = false
    /// «Glem» og «Fjern» skjer med en gang, med Angre i boblen nederst (kodegjennomgang 21.12.2026)
    @State private var angre: InnstAngre?
    @AppStorage("kontakter.synk") private var kontakterSynk = false
    @AppStorage(HjemmeDeling.statusNokkel) private var hjemmeStatus = ""
    @AppStorage("kontakter.harSynket") private var harSynket = false
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        bodyKjerne
    }

    // body er delt i biter så kompilatoren klarer den (15.12.2026) – rekkefølgen er den samme som før
    @ViewBuilder private var bodyKjerne: some View {
        NavigationStack {
            bodyDel1
                .modifier(MerTilbakePil())
        }
    }

    private var bodyDel1: some View {
        bodyDel1Lag1
    }

    // bodyDel1 er delt i biter så kompilatoren klarer den (15.12.2026) – rekkefølgen er den samme som før
    @ViewBuilder private var bodyDel1Kjerne: some View {
        List {
            bodyDel1Del1
            bodyDel1Del2
            bodyDel1Del3
        }
    }

    @ViewBuilder private var bodyDel1Del1: some View {
        Section {
            ForEach(innst.rekkefolge) { site in
                Toggle(isOn: Binding(
                    get: { innst.iMenyen.contains(site) },
                    set: { vis in withAnimation { innst.settIMenyen(site, vis) } })) {
                    Label(site.title, systemImage: site.symbol)
                }
                // Lokhjelp kan ikke slås på før API-nøkkelen er lagt inn (seksjonen «Lokhjelp (KI)» under)
                .disabled(site == .lokhjelp && !innst.kiNokkel)
            }
            .onMove { innst.rekkefolge.move(fromOffsets: $0, toOffset: $1) }
        } header: {
            Text("Sider i sidemenyen")
        } footer: {
            Text("Høyst \(Innstillinger.maksIMenyen) på. Resten ligger bak de tre prikkene.\nDra i håndtaket for å endre rekkefølgen."
                 + (innst.kiNokkel ? "" : " Lokhjelp kommer fram når du har lagt inn API-nøkkelen lenger ned."))
        }

        // Lå før bak de tre prikkene øverst i hver fane (Tor 28.12.2026)
        Section {
            Toggle(isOn: Binding(get: { store.fidoDrakt }, set: { store.settFidoDrakt($0) })) { Label("FIDO", systemImage: Site.fido.symbol) }
            Toggle(isOn: Binding(get: { store.spMobil }, set: { store.settSpMobil($0) })) { Label("SharePoint", systemImage: Site.vognopptak.symbol) }
            Toggle(isOn: Binding(get: { store.gtpsMobil }, set: { store.settGtpsMobil($0) })) { Label("GTPS", systemImage: Site.gtps.symbol) }
            Toggle(isOn: Binding(get: { store.lokMobil }, set: { store.settLokMobil($0) })) { Label("Lok", systemImage: Site.lok.symbol) }
        } header: {
            Text("Mobilvisning")
        } footer: {
            Text("Av viser den vanlige nettsiden.")
        }

        // Lå før under ⋯ → «Flere valg» i hver fane (Tor 21.12.2026: «en meny inni en meny, virkelig?!»)
        Section {
            Button { store.stederFokus = "" } label: { Label("Koder og telefonnumre", systemImage: "key") }
            Button { store.refreshPhonebook(force: true) } label: {
                Label(store.phonebookCount > 0 ? "Oppdater telefonliste (\(store.phonebookCount))" : "Hent telefonliste",
                      systemImage: "person.crop.circle.badge.checkmark")
            }
            if !store.phonebookStatus.isEmpty { Text(store.phonebookStatus).font(.footnote).foregroundStyle(.secondary) }
            Button { store.syncContacts(userInitiated: true) } label: {
                Label("Synk kolleger til Kontakter", systemImage: "person.crop.circle.badge.plus")
            }
            if !store.contactsStatus.isEmpty { Text(store.contactsStatus).font(.footnote).foregroundStyle(.secondary) }
            // Etter første synk kan den slås av igjen – før skrev appen til Kontakter for alltid (kodegjennomgang 21.12.2026)
            if harSynket || kontakterSynk {
                Toggle(isOn: $kontakterSynk) { Label("Oppdater Kontakter av seg selv", systemImage: "arrow.triangle.2.circlepath") }
            }
        } header: {
            Text("Telefonliste og koder")
        }

        Section {
            Toggle(isOn: $innst.fidoKpluss) { Label("K+", systemImage: "k.circle") }
            Toggle(isOn: $innst.fidoUbetjent) { Label("Ubetjent stasjon (△)", systemImage: "triangle") }
            Toggle(isOn: $innst.fidoKunngjoringer) { Label("Kunngjøringer", systemImage: "exclamationmark.bubble") }
            if !store.fidoStatus.isEmpty {
                Text(store.fidoStatus).font(.footnote).foregroundStyle(.secondary)
            }
        } header: {
            Text("Tog: vis fra FIDO ved stasjonene")
        } footer: {
            Text("Leses fra ruta i FIDO-fanen for toget ditt. Står det feil, send et skjermbilde av ruta i FIDO.")
        }

        Section {
            Toggle(isOn: Binding(get: { innst.liveAktivitet },
                                 set: { innst.liveAktivitet = $0; store.oppdaterWidgeter() })) {
                Label("Live-aktivitet under vakta", systemImage: "platter.filled.bottom.iphone")
            }
            if varslerAv {
                Button { TogVarsel.aapneVarselInnstillinger() } label: {
                    Label("Slå på varsler i Innstillinger", systemImage: "bell.slash")
                }
            }
        } footer: {
            Text((varslerAv ? "Varsler er slått av for Jobb. Da kommer ingen togvarsler eller varsler om endringer i TPO.\n\n" : "")
                 + "Neste oppgave på låseskjermen og i Dynamic Island, fra 1 time før oppmøte.")
        }

        Section {
            // Knapp (ikke NavigationLink): lista står i redigeringsmodus, og da er lenker slått av
            Button { visAdresser = true } label: {
                HStack {
                    Label("Interne adresser", systemImage: "link")
                    Spacer()
                    Text(Oppsett.komplett ? "Lagt inn" : "Mangler").foregroundStyle(Oppsett.komplett ? Color.secondary : Color.orange)
                    Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                }
            }
        }

    }

    @ViewBuilder private var bodyDel1Del2: some View {
        Section {
            if innst.kiNokkel {
                HStack {
                    Label("API-nøkkel", systemImage: "key.horizontal")
                    Spacer()
                    Text("Lagt inn").foregroundStyle(.secondary)
                    Button("Fjern", role: .destructive) {
                        let gml = KINokkel.hent()
                        KINokkel.slett()
                        innst.kiNokkel = KINokkel.finnes
                        if let gml {
                            angre = InnstAngre(tekst: "API-nøkkelen er fjernet") { KINokkel.lagre(gml); innst.kiNokkel = KINokkel.finnes }
                        }
                    }
                    .buttonStyle(.borderless)
                }
            } else {
                HStack {
                    SecureField("Lim inn API-nøkkelen", text: $nyKINokkel)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                    Button { lagreKINokkel() } label: { Label("Lagre", systemImage: "checkmark") }
                        .buttonStyle(.borderless)
                        .disabled(nyKINokkel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        } header: {
            Text("Lokhjelp (KI)")
        } footer: {
            Text((innst.kiNokkel ? "" : "Lokhjelp kommer fram når nøkkelen er lagt inn. ")
                 + "Svarene skrives av Claude (Anthropic) med din egen API-nøkkel og koster noen øre per spørsmål.\n"
                 + "Kontroller alltid svaret mot håndboka.")
        }

        Section {
            Toggle(isOn: Binding(get: { Innlogginger.automatisk }, set: { Innlogginger.automatisk = $0; lagrede = Innlogginger.alle() })) {
                Label("Logg inn automatisk", systemImage: "person.badge.key")
            }
            ForEach(lagrede, id: \.self) { host in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(host)
                        Text(brukere[host] ?? "").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Glem", role: .destructive) {
                        let gml = Innlogginger.hent(host)
                        Innlogginger.slett(host); lagrede = Innlogginger.alle()
                        if let gml {
                            angre = InnstAngre(tekst: "Glemte \(host)") { Innlogginger.gjenopprett(host, gml); lagrede = Innlogginger.alle() }
                        }
                    }
                        .buttonStyle(.borderless)
                }
            }
        } header: {
            Text("Innlogginger")
        } footer: {
            Text("Innloggingene ligger bare i nøkkelringen på telefonen.\nTrykk Glem for å fjerne en.")
        }

    }

    @ViewBuilder private var bodyDel1Del3: some View {
        Section {
            Text(hjemmeStatus.isEmpty ? "Ingenting delt ennå. Hent fra TPO først." : hjemmeStatus)
                .font(.footnote).foregroundStyle(.secondary)
        } header: {
            Text("Hjemme på iPaden")
        }

        Section {
            Button("Slett alt på denne telefonen", role: .destructive) { bekreftSlett = true }
                .confirmationDialog("", isPresented: $bekreftSlett, titleVisibility: .hidden) {
                    Button("Slett alt Jobb har lagret, og logg ut", role: .destructive) {
                        Task {
                            await Personvern.slettAlt()
                            // Det som lå i minnet skal også bort – ellers skrev appen vakta tilbake til
                            // widget og klokke etter få minutter, og Steder/TPO sto der til omstart
                            store.steder = StedLager.mal; store.tpo = nil
                            store.nextTrains = []; store.okt = nil; store.trainInfo = [:]
                            lagrede = Innlogginger.alle(); store.selected = .dagsverk
                        }
                    }
                    Button("Avbryt", role: .cancel) {}
                }
        } header: {
            Text("Personvern")
        } footer: {
            // Skal være sann og fullstendig (feiljakt 22.12.2026): alt som forlater telefonen står her, én kort linje hver.
            // Krasjrapportene er slått av (Tor 22.12.2026). Endrer du hva appen sender (JobbEksport/JobbSvar til Almanakk,
            // Lokhjelp), rett teksten.
            Text("Alt Jobb lagrer, ligger bare på denne telefonen.\nIngenting sendes til han som har laget appen.\n\nDette går ut:\n• **Lokhjelp:** «Spør» sender spørsmålet, bildet og håndboksidene som passer, til Anthropic.\n• **Almanakk:** har du den appen, får den vaktene og endringene i TPO og legger dem i kalenderen din.\n• **Hjemme:** har du den appen, får dine egne enheter dagsverket og vaktene gjennom iCloud-nøkkelringen din.")
        }
    }

    private func lesBrukere() {
        brukere = Dictionary(lagrede.map { ($0, Innlogginger.hent($0)?.user ?? "") }, uniquingKeysWith: { a, _ in a })
    }

    private var bodyDel1Lag1: some View {
        bodyDel1Kjerne
        .listStyle(.insetGrouped)
        .environment(\.editMode, .constant(.active))
        .navigationTitle("Innstillinger")
        .navigationDestination(isPresented: $visAdresser) { InterneAdresser(store: store) }
        // «Legg inn adressen» i fanen Innsett og uttak åpner Interne adresser direkte
        .onChange(of: store.visInterneAdresser, initial: true) { _, vis in
            if vis { visAdresser = true; store.visInterneAdresser = false }
        }
        .onAppear { lagrede = Innlogginger.alle(); lesBrukere() }
        .onChange(of: lagrede) { _, _ in lesBrukere() }
        .overlay(alignment: .bottom) {
            if let a = angre {
                AngreBoble(angre: { a.gjor(); angre = nil }) { Text(a.tekst) }
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.snappy, value: angre?.id)
        .task(id: angre?.id) {
            guard angre != nil else { return }
            try? await Task.sleep(for: .seconds(6))
            if !Task.isCancelled { angre = nil }
        }
        // Hentes på nytt når Tor kommer tilbake fra iOS-innstillingene
        .task(id: scenePhase) { varslerAv = await TogVarsel.varslerAvslaatt() }
    }


}

extension InnstillingerPage {
    /// Lokhjelp: nøkkelen går rett i nøkkelringen, og feltet tømmes
    private func lagreKINokkel() {
        KINokkel.lagre(nyKINokkel)
        nyKINokkel = ""
        innst.kiNokkel = KINokkel.finnes
    }
}

/// Skjemalenke, SharePoint-område og mappe. Står ikke i koden (repoet er offentlig), bare i nøkkelringen.
struct InterneAdresser: View {
    @ObservedObject var store: WebStore
    @State private var skjema = Oppsett.skjema
    @State private var omrade = Oppsett.spOmrade
    @State private var mappe = Oppsett.voMappe
    @State private var innsettUttak = Oppsett.innsettUttak
    @State private var atcTekst = Oppsett.atc
    @State private var atcFeil = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Form {
            Section {
                TextField("https://forms.cloud.microsoft/…", text: $skjema, axis: .vertical)
                    .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL)
            } header: { Text("Skjema «Lok til stamme»") } footer: { Text("Hele lenken til Forms-skjemaet.") }
            Section {
                TextField("Navnet etter /sites/", text: $omrade)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
            } header: { Text("SharePoint-område") }
            Section {
                TextField("Mappenavn", text: $mappe)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
            } header: { Text("Mappe for vognopptak") } footer: {
                Text("Mappen i «Delte dokumenter» der vognopptakene ligger.")
            }
            // ATC-tabellen står ikke i koden (Tor 21.12.2026): lim inn teksten én gang
            Section {
                HStack {
                    if let t = ATCTabell.les(atcTekst) {
                        Label("Lagt inn – \(t.t.count + t.r.count + t.los.count) rader", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    } else {
                        Label(atcFeil ? "Teksten var ikke en ATC-tabell" : "Ikke lagt inn", systemImage: "tablecells")
                            .foregroundStyle(atcFeil ? Color.orange : Color.secondary)
                    }
                    Spacer()
                    PasteButton(payloadType: String.self) { tekster in
                        let ny = (tekster.first ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                        Task { @MainActor in
                            if ATCTabell.les(ny) != nil { atcTekst = ny; atcFeil = false } else { atcFeil = true }
                        }
                    }
                    .labelStyle(.iconOnly)
                    .buttonBorderShape(.capsule)
                }
            } header: { Text("ATC-tabell") } footer: {
                Text("Tallene fra CargoNets ATC-prosedyre. Kopier teksten du har fått, og trykk lim inn-knappen. Lagres bare i nøkkelringen på telefonen.")
            }
            Section {
                TextField("https://…", text: $innsettUttak, axis: .vertical)
                    .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL)
            } header: { Text("Innsett og uttak") } footer: {
                Text("Hele adressen til nettsiden der du registrerer innsett og uttak av lok. Den åpnes i fanen «Innsett og uttak». Alt her lagres bare i nøkkelringen på telefonen.")
            }
        }
        .navigationTitle("Interne adresser")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Lagre") {
                    lagre()
                    dismiss()
                }
            }
        }
        // Tilbake uten å trykke Lagre skal ikke miste det som er skrevet (gjennomgang 12.12.2026)
        .onDisappear { lagre() }
        // Appen legges bort for å kopiere neste lenke: det som alt er skrevet, skal ikke gå tapt (Tor 7.12.2026)
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in lagre() }
    }

    private func lagre() {
        let iuEndret = innsettUttak != Oppsett.innsettUttak
        let atcEndret = atcTekst != Oppsett.atc
        guard iuEndret || atcEndret || skjema != Oppsett.skjema || omrade != Oppsett.spOmrade || mappe != Oppsett.voMappe else { return }
        let annetEndret = atcEndret || skjema != Oppsett.skjema || omrade != Oppsett.spOmrade || mappe != Oppsett.voMappe
        Oppsett.skjema = skjema; Oppsett.spOmrade = omrade; Oppsett.voMappe = mappe; Oppsett.innsettUttak = innsettUttak
        Oppsett.atc = atcTekst
        skjema = Oppsett.skjema; omrade = Oppsett.spOmrade; mappe = Oppsett.voMappe; innsettUttak = Oppsett.innsettUttak
        // Bare adressen til «Innsett og uttak» endret: la TOPAS og SharePoint stå i fred
        if annetEndret { store.oppsettEndret() }
        if iuEndret { store.innsettUttakEndret() }
    }
}

/// Det som kan angres i Innstillinger (det slettede ligger bare i minnet til boblen er borte)
struct InnstAngre {
    let id = UUID()
    let tekst: String
    let gjor: () -> Void
}
