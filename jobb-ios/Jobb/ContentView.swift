import SwiftUI
import WebKit

/// Bruker Apples egne beholdere (TabView + NavigationStack med .toolbar), slik at
/// iOS selv legger fanene og knappene på høyre side på iPhone Duo og nederst/øverst
/// på vanlige iPhoner. En hjemmelaget fanelinje ville blitt liggende i bunnen.
struct ContentView: View {
    @StateObject private var store = WebStore()
    @ObservedObject private var innst = Innstillinger.shared
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.horizontalSizeClass) private var bredde
    @State private var backgroundSince: Date? = .distantPast   // første start teller som «lenge borte»

    /// Ytre skjerm: høyst fire faner + «Mer» (designreglene: 4 faner, Tor 21.12.2026: Dagsverk, Tog, FIDO, SharePoint).
    /// Med flere ble systemets fanemeny så høy at den la seg over knappene. Indre skjerm har alle i sidepanelet.
    private var smal: Bool { bredde == .compact }
    private var faste: [Site] { Array(innst.synlige.filter { $0 != .innstillinger }.prefix(4)) }
    private var iMer: [Site] { innst.synlige.filter { $0 != .innstillinger && !faste.contains($0) } }

    /// Trykk på fanen du allerede står i = gå til startsiden for den siden.
    private var selection: Binding<Site> {
        Binding(
            get: { store.selected },
            set: { new in
                if new == store.selected {
                    // Trykk på «Mer» igjen: tilbake til lista
                    if smal && new == .innstillinger { store.merValgt = nil } else { store.goHome(new) }
                } else { store.selected = new }
            })
    }

    var body: some View {
        TabView(selection: selection) {
            ForEach(smal ? faste : innst.synlige) { site in
                Tab(site.title, systemImage: site.symbol, value: site) {
                    Self.side(site, store: store)
                }
                // Antallet som må kvitteres i TOPAS (sirkulærer og dagsverk), til det er kvittert (Tor 12.12.2026)
                .badge(site == .dagsverk ? store.kvitterAntall : 0)
            }
            if smal {
                // «Mer» bruker verdien til Innstillinger, så alle steder som åpner en side virker som før
                Tab("Mer", systemImage: "ellipsis", value: Site.innstillinger) {
                    MerSide(store: store, sider: iMer)
                }
            }
        }
        // En side som ikke står blant de fire fanene, åpnes under «Mer» (varsel, Almanakk, knapper i appen)
        .onChange(of: store.selected, initial: true) { _, valgt in
            if smal, valgt != .innstillinger, !faste.contains(valgt) {
                store.merValgt = valgt
                store.selected = .innstillinger
            }
        }
        // Bretting: siden Tor ser på følger med begge veier (feiljakt 22.12.2026). Før flyttet koden bare når
        // valgt side endret seg, så TPO under «Mer» ble til Innstillinger på indre skjerm, og en side utenfor de
        // fire fanene hadde ingen fane på ytre skjerm.
        .onChange(of: smal) { _, erSmal in
            if erSmal {
                // Indre → ytre: Innstillinger og sidene utenfor de fire fanene vises under «Mer»
                if store.selected == .innstillinger { store.merValgt = .innstillinger }
                else if !faste.contains(store.selected) {
                    store.merValgt = store.selected
                    store.selected = .innstillinger
                }
            } else if store.selected == .innstillinger {
                // Ytre → indre: siden som sto åpen under «Mer» har egen rad i sidepanelet.
                // Sto lista «Mer» fremme, finnes det ingen slik side på indre skjerm – da vises Innstillinger.
                if let s = store.merValgt, s != .innstillinger, innst.synlige.contains(s) { store.selected = s }
                store.merValgt = nil
            }
        }
        // Sidepanel med alle sidene på den indre skjermen til iPhone Duo og på iPad (design-review 30.11.2026)
        .tabViewStyle(.sidebarAdaptable)
        // Menyen med alle sidene skal alltid stå fremme, aldri krympes til bare gjeldende side
        .tabBarMinimizeBehavior(.never)
        .onAppear {
            WebStore.slettNedlastinger()   // rester fra forhåndsvisning av nedlastede filer
            Innstillinger.shared.onChange = { [weak store] in store?.pushFido() }
            Kjoring.shared.lokparkering = { [weak store] id in await store?.folgLokparkering(id) }
        }
        // «Se i Jobb» fra Almanakk: jobb://dagsverk?dato=… (Tor 6.12.2026)
        .onOpenURL { store.apne($0) }
        // Trykk på «Åpne TPO» i et varsel
        .onReceive(NotificationCenter.default.publisher(for: JobbVarsler.visSide)) { n in
            if let id = n.object as? String, let side = Site(rawValue: id) { store.selected = side }
        }
        // Telefonlisten hentes fra SharePoint av seg selv (én gang i døgnet)
        .onChange(of: scenePhase, initial: true) { _, phase in
            if phase == .active {
                JobbAlarm.ryddEnGang()
                JobbEksport.skriv(store.tpo)   // jobbkalenderen fra Almanakk kan ha endret seg
                HjemmeDeling.aktiv(store.tpo)  // det Hjemme på iPaden viser
                store.pushTPOEndringer()       // banneret på Dagsverk (Godta/Avvis kan være gjort i Almanakk)
                store.refreshPhonebook()
                store.refreshTPO()   // henter ferske TPO-data hvis du fortsatt er innlogget
                // Bare tid appen faktisk lå i bakgrunnen teller. Før ble tiden regnet fra forrige bakgrunn også når
                // du bare dro ned Kontrollsenter, så Tog-fanen hoppet bort fra toget du så på.
                store.wakeUp(after: backgroundSince.map { Date().timeIntervalSince($0) } ?? 0)
                backgroundSince = nil
                store.oppdaterWidgeter()   // live-aktiviteten starter/stopper når appen åpnes
            } else if phase == .background {
                backgroundSince = Date()
            }
        }
        // Se etter vognopptaket jevnlig (det legges ut like før avgang)
        .sensoryFeedback(.success, trigger: store.skjemaResult)
        .sheet(item: $store.skjema) { SkjemaSheet(req: $0) }
        .sheet(item: $store.sporvalg) { v in SporSheet(valg: v) { store.setSpor(v, $0) } }
        .sheet(isPresented: Binding(get: { store.stederFokus != nil }, set: { if !$0 { store.stederFokus = nil } })) {
            StederSheet(store: store, fokus: store.stederFokus == "" ? nil : store.stederFokus)
        }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(10 * 60))
                store.runBriefing()
                store.refreshLok()
                store.oppdaterWidgeter()
            }
        }
    }
}

/// Én jobbside med sine knapper. Knappene ligger i systemets verktøylinje, så de
/// flyttes ut på siden sammen med fanene på iPhone Duo.
extension ContentView {
    @ViewBuilder static func side(_ site: Site, store: WebStore) -> some View {
        if site == .tpo { TPOPage(store: store) }
        else if site == .innstillinger { InnstillingerPage(store: store) }
        else if site == .lokhjelp { LokhjelpPage() }
        else { SitePage(site: site, store: store) }
    }
}

/// «Mer» på den ytre skjermen: sidene som ikke står blant de fire fanene, og Innstillinger.
/// Valgt side vises i stedet for lista; trykk på «Mer» igjen går tilbake.
struct MerSide: View {
    @ObservedObject var store: WebStore
    let sider: [Site]

    var body: some View {
        if let s = store.merValgt {
            ContentView.side(s, store: store)
                .environment(\.merTilbake, { store.merValgt = nil })
        } else {
            NavigationStack {
                List {
                    Section {
                        ForEach(sider) { s in
                            Button { store.merValgt = s } label: {
                                HStack {
                                    Label(s.title, systemImage: s.symbol)
                                    Spacer()
                                    Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.tertiary)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    Section {
                        Button { store.merValgt = .innstillinger } label: {
                            HStack {
                                Label("Innstillinger", systemImage: "gearshape")
                                Spacer()
                                Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.tertiary)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    } footer: {
                        Text("De fire første sidene under Innstillinger → Sider i menyen står som faner. Resten ligger her.")
                    }
                }
                .listStyle(.insetGrouped)
                .navigationTitle("Mer")
                .navigationBarTitleDisplayMode(.inline)
            }
        }
    }
}

/// Satt når siden vises bak «Mer»: veien tilbake til lista (Tor 25.12.2026, synlig pil øverst i søylen)
private struct MerTilbakeKey: EnvironmentKey {
    static let defaultValue: (() -> Void)? = nil
}

extension EnvironmentValues {
    var merTilbake: (() -> Void)? {
        get { self[MerTilbakeKey.self] }
        set { self[MerTilbakeKey.self] = newValue }
    }
}

/// Tilbakepilen på rotsiden i en side bak «Mer». Gjør ingenting ellers.
struct MerTilbakePil: ViewModifier {
    @Environment(\.merTilbake) private var tilbake

    func body(content: Content) -> some View {
        content.toolbar {
            if let tilbake {
                ToolbarItem(placement: .topBarLeading) {
                    Button(action: tilbake) { Label("Tilbake", systemImage: "chevron.backward") }
                }
            }
        }
    }
}

struct SitePage: View {
    let site: Site
    @ObservedObject var store: WebStore
    @Environment(\.merTilbake) private var merTilbake

    /// Tittelen i navigasjonslinja: det skallet har meldt for Dagsverk og Tog, ellers sidens navn
    private var tittel: String {
        if site == .dagsverk, !store.dagTopp.tittel.isEmpty { return store.dagTopp.tittel }
        if site == .tog, !store.togTittel.isEmpty { return store.togTittel }
        return site.title
    }

    var body: some View {
        // «Innsett og uttak» uten adresse: si hva som mangler, ikke en blank nettside (0.4.19)
        if site == .innsettuttak, store.innsettUttakURL == nil {
            NavigationStack {
                ContentUnavailableView {
                    Label("Legg inn adressen i Innstillinger", systemImage: site.symbol)
                } description: {
                    Text("Adressen til nettsiden for innsett og uttak av lok står ikke i appen. Du skriver den inn selv, én gang.")
                } actions: {
                    Button {
                        store.visInterneAdresser = true
                        // Ytre skjerm: fanen ligger under «Mer», som har verdien til Innstillinger –
                        // da må Mer vise Innstillinger, ellers skjer ingenting (kodegjennomgang 21.12.2026)
                        if store.selected == .innstillinger { store.merValgt = .innstillinger }
                        store.selected = .innstillinger
                    } label: { HStack(spacing: 6) { Image(systemName: "link"); Text("Legg inn") }.fixedSize() }
                        .buttonStyle(.borderedProminent)
                }
                .navigationTitle(site.title)
                .navigationBarTitleDisplayMode(.inline)
                .modifier(MerTilbakePil())
            }
        } else {
            nettside
        }
    }

    private var nettside: some View {
        NavigationStack {
            WebViewHost(webView: store.vindu(for: site))
                // Dagsverk: vis det lagrede bildet med en gang mens TOPAS lastes (Tor 6.12.2026)
                .overlay {
                    if site == .dagsverk, !store.dagKlar, let b = store.dagBilde {
                        // Feilet hentingen (uten nett): linja i kopien sier det, med «Prøv igjen» (skisse 10, 12.12.2026)
                        DagsverkBilde(html: b.html, lagret: b.lagret, feilet: store.lastFeil[.dagsverk] != nil,
                                      provIgjen: { store.reload(.dagsverk) })
                            .ignoresSafeArea()
                            .transition(.opacity)
                            .accessibilityHint(store.lastFeil[.dagsverk] != nil ? "Lagret kopi. Uten nett." : "Lagret kopi. Nye data hentes.")
                    }
                }
                .animation(.easeOut(duration: 0.2), value: store.dagKlar)
                // Siden lot seg ikke åpne (uten nett o.l.): si det, i stedet for en blank side. Har Dagsverk en lagret
                // kopi, står den framme i stedet (funksjonsgjennomgangen 12.12.2026)
                .overlay {
                    if let feil = store.lastFeil[site], !(site == .dagsverk && !store.dagKlar && store.dagBilde != nil) {
                        ContentUnavailableView {
                            Label("Fikk ikke åpnet \(site.title)", systemImage: "wifi.exclamationmark")
                        } description: {
                            Text(feil)
                        } actions: {
                            Button("Prøv igjen") { store.reload(site) }
                                .buttonStyle(.borderedProminent)
                        }
                        .background(Color(.systemBackground))
                    }
                }
                // Nedlasting som feilet: banner øverst med feilkode og «Prøv igjen» (kodegjennomgang 21.12.2026)
                .overlay(alignment: .top) { FeilBanner(store: store, site: site) }
                .overlay(alignment: .top) {
                    if store.loading[site] == true {
                        ProgressView().progressViewStyle(.linear).tint(.orange)
                    }
                }
                // Skjemaet «Lok til stamme» sendes først etter 5 sekunder: boble nederst med Angre (12.12.2026)
                .overlay(alignment: .bottom) {
                    if let r = store.skjemaVenter {
                        AngreBoble(angre: { store.angreSkjema() }) {
                            TimelineView(.periodic(from: .now, by: 1)) { t in
                                Text(Self.ventTekst(r, til: store.skjemaVentTil, na: t.date))
                                    .monospacedDigit()
                            }
                        }
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                .animation(.snappy, value: store.skjemaVenter?.id)
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in
                    store.sendVentendeSkjemaNaa()
                }
                // Dagsverk: nummeret står i tittelen og dagen i undertittelen, ikke en gang til i siden (12.12.2026)
                // Tog: «Tog 1234» mens et tog vises
                .navigationTitle(tittel)
                .navigationSubtitle(site == .dagsverk ? store.dagTopp.dag : "")
                .navigationBarTitleDisplayMode(.inline)
                .modifier(TogSok(aktiv: site == .tog, store: store))
                // Vognopptak (PDF) i SharePoint: ATC-tabellen i et ark under, så PDF-en kan leses samtidig
                .sheet(isPresented: Binding(
                    get: { site == .vognopptak && store.selected == .vognopptak && store.spPdf != nil && !store.atcHidden },
                    set: { if !$0 { store.atcHidden = true } })) {
                    let a = store.atcTrain()
                    ATCSheet(tog: a.0, vogn: a.1)
                        .presentationDetents([.fraction(0.35), .medium, .large])
                        .presentationBackgroundInteraction(.enabled(upThrough: .medium))
                        .presentationDragIndicator(.visible)
                }
                // GTPS: «Velg lok» i søylen åpner lokarket (13.12.2026, skisse «Kartknappene flyttes til søylen»)
                .sheet(isPresented: Binding(
                    get: { site == .gtps && store.visGtpsVelger },
                    set: { if !$0 { store.visGtpsVelger = false } })) {
                    GtpsLokVelger(store: store)
                }
                // Langt trykk på et tog i Dagsverk: Apples valgark (13.12.2026, skisse «Langt trykk på et tog gir Apples valgark»)
                .confirmationDialog(store.lpmeny?.tittel ?? "", isPresented: Binding(
                    get: { store.lpmeny?.site == site },
                    set: { if !$0 { store.lpmeny = nil } }), titleVisibility: .visible, presenting: store.lpmeny) { m in
                    Button("Vis toget") { store.lpValg("vis", m) }
                    Button("Åpne vognopptak") { store.lpValg("vognopptak", m) }
                    Button("Hent lokparkering på nytt") { store.lpValg("lok", m) }
                    Button("Avbryt", role: .cancel) {}
                }
                .toolbar { verktoy }
        }
    }

    @ToolbarContentBuilder private var verktoy: some ToolbarContent {
        // Dagsverk: ingen knapper i søylen – dra ned for å oppdatere, dagene blas i siden (Tor 21.12.2026)
        // Vanlig TOPAS vises: tilbake til skallet øverst i søylen (erstatter «Skall»-pillen, 13.12.2026). Tom ellers.
        ToolbarItemGroup(placement: .topBarTrailing) {
            if site.topasView != nil, store.topasOriginal.contains(site) {
                Button { store.kompaktVisning(site) } label: {
                    Label("Kompakt visning", systemImage: "rectangle.compress.vertical")
                }
            }
        }
        // Bak «Mer»: pilen går først tilbake i nettsiden, og til lista når det ikke er noe å gå tilbake til
        if site != .dagsverk || merTilbake != nil {
        ToolbarItem(placement: .topBarLeading) {
            Button {
                if let merTilbake, !store.view(for: site).canGoBack { merTilbake() }
                else { store.back(site) }
            } label: { Label("Tilbake", systemImage: "chevron.backward") }
        }
        }
        if site != .dagsverk {
        ToolbarItem(placement: .topBarTrailing) {
            Button { store.reload(site) } label: { Label("Last inn på nytt", systemImage: "arrow.clockwise") }
        }
        ToolbarItemGroup(placement: .topBarTrailing) {
            if site == .gtps {
                // Kartknappene (lå før i en egen stripe øverst i GTPS, 13.12.2026)
                Button { store.visGtpsVelger = true } label: { Label("Velg lok", systemImage: "tram.fill") }
                Button { store.gtpsVisAlle() } label: { Label("Vis alle", systemImage: "arrow.up.left.and.arrow.down.right") }
            }
        }
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                // Bare når fanen viser en PDF eller en annen fil (skisse 10, 12.12.2026)
                if store.delbar[site] != nil {
                    Button { store.del(site) } label: { Label("Del", systemImage: "square.and.arrow.up") }
                }
                Button { store.goHome(site) } label: { Label("Til start", systemImage: "house") }
                if let url = store.views.alle[site]?.url {
                    Button { UIApplication.shared.open(url) } label: { Label("Åpne i Safari", systemImage: "safari") }
                }
                // Mobilvisningen (var en flytende knapp i siden, 13.12.2026)
                if site == .gtps {
                    Toggle(isOn: Binding(get: { store.gtpsMobil }, set: { store.settGtpsMobil($0) })) {
                        Label("Mobilvisning", systemImage: "iphone")
                    }
                } else if site == .fido {
                    Toggle(isOn: Binding(get: { store.fidoDrakt }, set: { store.settFidoDrakt($0) })) {
                        Label("Mobilvisning i FIDO", systemImage: "iphone")
                    }
                } else if site == .lok {
                    Toggle(isOn: Binding(get: { store.lokMobil }, set: { store.settLokMobil($0) })) {
                        Label("Mobilvisning", systemImage: "iphone")
                    }
                } else if site == .vognopptak {
                    Toggle(isOn: Binding(get: { store.spMobil }, set: { store.settSpMobil($0) })) {
                        Label("Mobilvisning", systemImage: "iphone")
                    }
                }
                if site == .vognopptak && store.spPdf != nil {
                    Button { store.atcHidden = false } label: { Label("ATC-tabell", systemImage: "tablecells") }
                }
            } label: {
                Label("Flere valg", systemImage: "ellipsis.circle")
            }
        }
        }
    }
}

/// «Velg lok» i GTPS (Tor 13.12.2026, skisse «Kartknappene flyttes til søylen»): systemets ark med søkefelt,
/// de samme gruppene som lokarket i `gtps-mobil.js` (Sist valgt, I tog nå, per serie). Trykk åpner loket i kartet.
struct GtpsLokVelger: View {
    @ObservedObject var store: WebStore
    @Environment(\.dismiss) private var dismiss
    @State private var liste: GtpsListe?
    @State private var feil: String?
    @State private var sok = ""

    private var sokNorm: String { sok.lowercased().filter { !$0.isWhitespace } }

    var body: some View {
        NavigationStack {
            Group {
                if let liste {
                    innhold(liste)
                } else if let feil {
                    ContentUnavailableView {
                        Label("Fikk ikke hentet lok", systemImage: "tram")
                    } description: {
                        Text(feil)
                    } actions: {
                        Button("Prøv igjen") { Task { await hent() } }
                            .buttonStyle(.borderedProminent)
                    }
                } else {
                    ProgressView("Henter lok")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .navigationTitle("Velg lok")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $sok, placement: .navigationBarDrawer(displayMode: .always), prompt: "Lok, tognummer eller stasjon")
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Avbryt") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .task { await hent() }
    }

    @ViewBuilder private func innhold(_ l: GtpsListe) -> some View {
        if sokNorm.isEmpty {
            List {
                Section {
                    Button { velg("1") } label: {
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Alle lok").font(.headline)
                                Text("\(l.fersk) lok med posisjon siste døgn").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 8)
                            if l.cur == "1" { Image(systemName: "checkmark").foregroundStyle(.tint) }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)   // ellers tar all teksten knappens blåfarge (25.12.2026)
                }
                ForEach(l.seksjoner) { s in
                    Section(s.id) {
                        ForEach(s.lok) { rad($0, cur: l.cur) }
                    }
                }
            }
            .refreshable { await hent() }
        } else {
            let treff = l.lok.filter { $0.sok.contains(sokNorm) }
            if treff.isEmpty {
                ContentUnavailableView.search(text: sok)
            } else {
                List { ForEach(treff) { rad($0, cur: l.cur) } }
            }
        }
    }

    private func rad(_ v: GtpsLok, cur: String) -> some View {
        Button { velg(v.id) } label: {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(v.navn).font(.headline).monospacedDigit()
                VStack(alignment: .leading, spacing: 2) {
                    Text(v.tog.isEmpty ? "Ikke i tog" : v.tog)
                        .font(.subheadline)
                        .fontWeight(v.tog.isEmpty ? .regular : .semibold)
                    if !v.hvor.isEmpty {
                        Text(v.hvor).font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 2) {
                    if let a = v.avvik {
                        Text(a > 0 ? "+\(a)" : "\(a)")
                            .font(.subheadline.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(a > 0 ? Color.orange : a < 0 ? Color.green : Color.primary)
                    }
                    Text(v.info).font(.caption).foregroundStyle(.secondary)
                }
                if v.id == cur { Image(systemName: "checkmark").foregroundStyle(.tint) }
            }
            .opacity(v.fersk ? 1 : 0.5)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)   // ellers tar all teksten knappens blåfarge (25.12.2026)
        .accessibilityHint(v.fersk ? "" : "Posisjonen er over et døgn gammel")
    }

    private func velg(_ id: String) {
        store.velgGtpsLok(id)
        dismiss()
    }

    private func hent() async {
        do {
            let l = try await store.hentGtpsLok()
            liste = l
            feil = nil
        } catch {
            if liste == nil { feil = error.localizedDescription }
        }
    }
}

/// Tog-fanen: systemets søkefelt for tognummer (Tor 12.12.2026). Mens feltet er åpent viser siden
/// «Dine tog»; Søk på tastaturet åpner den vanlige togsiden for nummeret.
private struct TogSok: ViewModifier {
    let aktiv: Bool
    @ObservedObject var store: WebStore
    @State private var tekst = ""
    @State private var apen = false

    @ViewBuilder func body(content: Content) -> some View {
        if aktiv {
            content
                .searchable(text: $tekst, isPresented: $apen, prompt: "Tognummer")
                .keyboardType(.numbersAndPunctuation)
                .autocorrectionDisabled()
                .onSubmit(of: .search) {
                    store.sokTog(tekst)
                    tekst = ""
                    apen = false
                }
                .onChange(of: apen) { _, ny in store.togListe(ny) }
        } else {
            content
        }
    }
}

/// Liten boble nederst med kort tekst og «Angre», som i Mail. Den første i Jobb (12.12.2026) –
/// bruk den samme for nye handlinger som skal kunne angres. Legges i `.overlay(alignment: .bottom)`.
struct AngreBoble<Tekst: View>: View {
    private let angre: () -> Void
    private let tekst: Tekst

    init(angre: @escaping () -> Void, @ViewBuilder tekst: () -> Tekst) {
        self.angre = angre
        self.tekst = tekst()
    }

    var body: some View {
        HStack(spacing: 16) {
            tekst
            Button("Angre", action: angre)
                .fontWeight(.semibold)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .glassEffect(.regular, in: .capsule)
        .padding(.bottom, 8)
    }
}

extension SitePage {
    /// «Sender Ja om 4 s» – teksten i boblen mens skjemaet venter
    static func ventTekst(_ r: SkjemaRequest, til: Date, na: Date) -> String {
        let igjen = max(1, Int(til.timeIntervalSince(na).rounded(.up)))
        let svar = r.svar == "ja" ? "Ja" : "Nei"
        return "Sender \(svar) om \(igjen) s"
    }
}

/// Viser et eksisterende nettvindu i SwiftUI uten å lage det på nytt.
struct WebViewHost: UIViewRepresentable {
    let webView: WKWebView
    func makeUIView(context: Context) -> WKWebView { webView }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}

struct SporValg: Identifiable {
    let id = UUID()
    let key: String, felt: String, valg: [String], valgt: String, tittel: String
    /// Parkering av stammen: først gruppe 1–4, så spor 1–9 i gruppen (gruppe 2, spor 3 = R23)
    var totrinn = false
}

/// Store knapper for å velge spor – lett å treffe med én tommel, også i farta.
struct SporSheet: View {
    let valg: SporValg
    let pick: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var picked = 0
    @State private var gruppe: Int?

    private var knapper: [String] {
        guard valg.totrinn else { return valg.valg }
        if let g = gruppe { return (1...9).map { "R\(g)\($0)" } }
        return (1...4).map { "Gruppe \($0)" } + ["G-spor 🎉"]
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    ForEach(knapper, id: \.self) { k in
                        Button {
                            picked += 1
                            if valg.totrinn && gruppe == nil, !k.hasPrefix("G-spor"), let g = Int(k.filter(\.isNumber)) {
                                withAnimation { gruppe = g }
                            } else {
                                pick(k)
                                dismiss()
                            }
                        } label: {
                            Text(k)
                                .font(.system(size: k.hasPrefix("Gruppe") || k.hasPrefix("G-spor") ? 28 : 34, weight: .bold, design: .rounded)).monospacedDigit()
                                .frame(maxWidth: .infinity, minHeight: 84)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(k == valg.valgt ? Color.accentColor : Color(.secondarySystemFill))
                        .foregroundStyle(k == valg.valgt ? Color.white : Color.primary)
                        .buttonBorderShape(.roundedRectangle(radius: 16))
                        .accessibilityLabel(k.hasPrefix("Gruppe") ? k : "Spor \(k)")
                    }
                }
                .padding(.horizontal)
                .padding(.top, 8)
            }
            .navigationTitle(valg.totrinn ? (gruppe.map { "Gruppe \($0) – velg spor" } ?? "Velg gruppe") : valg.tittel)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if valg.totrinn, gruppe != nil {
                        Button { withAnimation { gruppe = nil } } label: { Label("Gruppe", systemImage: "chevron.left") }
                    } else {
                        Button("Avbryt") { dismiss() }
                    }
                }
            }
        }
        .presentationDetents(valg.totrinn ? [.large] : [.height(valg.valg.count > 4 ? 420 : 320), .medium])
        .presentationDragIndicator(.visible)
        .sensoryFeedback(.selection, trigger: picked)
    }
}

/// Banner øverst i fanen når en nedlasting eller et valg i valgarket feilet: hva, feilkode og «Prøv igjen»
/// (Tors regel 13.12.2026: feil er aldri en boks som må trykkes bort)
struct FeilBanner: View {
    @ObservedObject var store: WebStore
    let site: Site
    @Environment(\.dynamicTypeSize) private var skrift
    private var storSkrift: Bool { skrift.isAccessibilitySize }

    var body: some View {
        Group {
            if let f = store.nedlastFeil, f.site == site {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    // Stor skrift: knappen under teksten, ellers ble teksten én bokstav bred (25.12.2026)
                    let linje = storSkrift ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 10))
                    linje {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(f.tittel).font(.subheadline.weight(.semibold))
                            // String(…): rett i teksten fikk tallet tusenskille, «−1 001»
                            Text("\(f.tekst) · feilkode \(String(f.kode))").font(.footnote).foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        Button("Prøv igjen") { store.provNedlastingIgjen() }
                            .buttonStyle(.bordered).fixedSize()
                    }
                    Button { store.nedlastFeil = nil } label: { Image(systemName: "xmark") }
                        .buttonStyle(.borderless).foregroundStyle(.secondary)
                        .accessibilityLabel("Skjul feilmeldingen")
                }
                .padding(.horizontal, 14).padding(.vertical, 10)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
                .padding(.horizontal, 10).padding(.top, 6)
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.snappy, value: store.nedlastFeil?.id)
    }
}
