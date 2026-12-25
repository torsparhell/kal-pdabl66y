import SwiftUI

@main
struct AlmanakkApp: App {
    @StateObject private var accounts: AccountStore
    @StateObject private var settings: SettingsStore
    @StateObject private var calendar: CalendarStore
    @StateObject private var weather: WeatherStore

    init() {
        if Skjermtest.på { Skjermtestdata.start() } else { AlmanakkFelles.start() }
        let store = AccountStore()
        let prefs = SettingsStore()
        _accounts = StateObject(wrappedValue: store)
        _settings = StateObject(wrappedValue: prefs)
        let kal = CalendarStore(accounts: store, settings: prefs)
        let vaer = WeatherStore(settings: prefs)
        if Skjermtest.på { Skjermtestdata.fyll(store, prefs, kal, vaer) }
        _calendar = StateObject(wrappedValue: kal)
        _weather = StateObject(wrappedValue: vaer)
        _ = NotificationManager.shared
        AlmanakkSynk.shared.start(settings: prefs, accounts: store)
        // Apple Watch får kalenderen fra iPhonen (6.12.2026)
        KlokkeSynk.shared.start()
    }

    var body: some Scene {
        WindowGroup {
            RootView().modifier(SkjermtestIndre())
                .environmentObject(accounts)
                .environmentObject(settings)
                .environmentObject(calendar)
                .environmentObject(weather)
                .tint(Theme.accent)
                .preferredColorScheme(colorScheme)
        }
    }

    private var colorScheme: ColorScheme? {
        switch settings.appearance {
        case "light": return .light
        case "dark": return .dark
        default: return nil
        }
    }
}

struct RootView: View {
    @EnvironmentObject var accounts: AccountStore
    @EnvironmentObject var calendar: CalendarStore
    @EnvironmentObject var settings: SettingsStore
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject private var synk = AlmanakkSynk.shared

    @State private var newEvent: EventDraft?
    @State private var showSets = false
    @State private var showSearch = false
    @State private var testArk: SkjermtestArk?
    /// Trykk på et møte i widgeten åpner det direkte (Tor 7.12.2026)
    @State private var aapneHendelse: AapneHendelse?
    /// Dagen i panelet på den indre skjermen; «+» lager hendelsen der
    @State private var valgtDag = Self.startDag()
    /// Listevisningen åpner der Tor var sist, også etter at appen er lukket (regel 13.12.2026, gjennomgang 21.12.2026).
    /// Måneden starter som før på i dag.
    private static func startDag() -> Date {
        let lagret = UserDefaults.standard.double(forKey: "almanakkListeDag")
        if UserDefaults.standard.string(forKey: "almanakkVisning") == AlmanakkVisning.liste.rawValue,
           UserDefaults.standard.bool(forKey: "almanakkListeKnapp"), lagret > 0 {
            return Date(timeIntervalSince1970: lagret)
        }
        return CalendarMath.cal.startOfDay(for: Date())
    }
    @Environment(\.horizontalSizeClass) private var bredde
    /// Måned eller liste (forslag 20.12.2026)
    @AppStorage("almanakkVisning") private var visning = AlmanakkVisning.maned.rawValue
    /// Ukelista vises bare når Tor har slått på bryteren i Innstillinger (Tor 20.12.2026)
    @AppStorage("almanakkListeKnapp") private var listeKnapp = false
    /// «I dag» som flytende knapp (standard) eller fast i søylen (Tor 23.12.2026)
    @AppStorage(FlytendeIDag.nokkel) private var flytendeIDag = true
    /// Innstillinger bak tannhjul øverst i søylen, som i de andre appene (Tor 20.12.2026, skisse 1)
    @State private var visInnstillinger = false
    /// Kalenderfil åpnet før innlogging: åpnes når kontoen er lagt til (gjennomgang 21.12.2026)
    @State private var ventendeFil: URL?
    /// Kalenderfil åpnet mens et ark var oppe: vises når arket er lukket (onDismiss), ikke etter en fast pause
    @State private var ventendeUtkast: EventDraft?
    /// Forslag fra Gjøreliste som kom mens et ark var oppe: vises når arket er lukket
    @State private var ventendeForslag: Gjoremalsforslag?

    var body: some View {
        Group {
            if accounts.accounts.isEmpty {
                WelcomeView(ventendeFil: ventendeFil != nil)
                    .onOpenURL { url in if url.isFileURL { ventendeFil = url } }
            } else {
                NavigationStack {
                    Group {
                        // Forslag 20.12.2026: liste med ukestripe på den ytre skjermen. Indre skjerm beholder måned + dag.
                        if listeKnapp && visning == AlmanakkVisning.liste.rawValue && bredde != .regular {
                            ListeVisning(valgtDag: $valgtDag, newEvent: $newEvent)
                        } else {
                            CalendarMonthView(newEvent: $newEvent, valgtDag: $valgtDag, aapne: $aapneHendelse, flytendeIDag: flytendeIDag)
                        }
                    }
                        .toolbar { if listeKnapp && bredde != .regular { VisningKnapp() } }
                        .toolbar {
                            ToolbarItem(placement: .topBarTrailing) {
                                Button { visInnstillinger = true } label: { Label("Innstillinger", systemImage: "gearshape") }
                                    .accessibilityLabel("Innstillinger")
                            }
                        }
                        .sheet(isPresented: $visInnstillinger, onDismiss: visVentendeUtkast) { SettingsView() }
                        // ⚠ med antall vakter endret i TPO: åpner neste endring rett i hendelseskortet (Tor 20.12.2026, skisse 1)
                        .toolbar { TPOEndringKnapp { e in
                            showSearch = false
                            showSets = false
                            aapneHendelse = AapneHendelse(id: e.id, dato: e.start)
                        } }
                        .navigationTitle("")
                        .navigationBarTitleDisplayMode(.inline)
                        // Søylen på iPhone Duo (Tor 30.11.2026, se almanakk-ios/DESIGN.md):
                        // søk øverst, Kalendere og «+» nederst der tommelen hviler. Innstillinger ligger i Kalendere-arket.
                        // 12.12.2026 (designvalg): «I dag» er et kalendersymbol, og «+» og Kalendere står alltid i søylen –
                        // blir det trangt, er det hurtigknappene for sett som flyttes til «…» først.
                        .almanakkSoyle(
                            sok: SokKnapp { showSearch = true },
                            kalendere: IDagOgKalendere(settNavn: calendar.activeSetName, visIDag: !flytendeIDag) { showSets = true },
                            hurtig: HurtigSettKnapper(sett: settings.calendarSets.filter { $0.ikon != nil }),
                            ny: NyHendelseKnapp { newEvent = EventDraft.at(valgtDag) /* dagen sist trykket på, også ytterskjermen (Tor 17.12.2026) */ }
                        )
                        .sheet(isPresented: $showSearch, onDismiss: visVentendeUtkast) {
                            NavigationStack { EventSearchView() }
                                .presentationDetents([.large])
                                // Angre-boblen må synes over søkearket, ellers ble slettingen endelig uten at Tor så den
                                // (gjennomgang 21.12.2026)
                                .skjulAngreBoble(calendar)
                        }
                        // Øverst i arket: innloggingsraden når innloggingen mangler, ellers «Finn et tidspunkt» (Tor 12.12.2026, skisse 13)
                        .sheet(isPresented: $showSets, onDismiss: visVentendeUtkast) { CalendarsSheet(topp: synk.innloggetSom == nil ? AnyView(SynkInnloggingRad()) : AnyView(MoteforslagRad()), visInnstillinger: false) }
                        .sensoryFeedback(.selection, trigger: settings.activeCalendarSet)
                }
                // Fra widgeten: «+» åpner ny hendelse, trykk på et møte åpner møtet (Tor 7.12.2026)
                .onOpenURL { url in
                    // En kalenderfil (.ics) fra Filer eller Mail: det vanlige skjemaet for ny hendelse, ferdig utfylt.
                    // Ingenting lagres før «Legg til»; «Avbryt» forkaster (Tor 12.12.2026, skisse 11).
                    if url.isFileURL {
                        aapneKalenderfil(url)
                        return
                    }
                    // «Almanakk» på et datoforslag i Gjøreliste (Tor 22.12.2026): dagen med forslaget blant avtalene.
                    if let f = Gjoremalsforslag(url) {
                        if showSearch || showSets || visInnstillinger {
                            ventendeForslag = f
                            showSearch = false; showSets = false; visInnstillinger = false
                        } else {
                            calendar.forslag = f
                        }
                        return
                    }
                    switch Kalenderlenke(url) {
                    case .ny: newEvent = EventDraft.at(Date())
                    // Dagsoverskriften og tomrommet i widgeten (almanakk://today) gjorde ingenting her: gå til i dag,
                    // samme som «I dag»-knappen (gjennomgang 12.12.2026)
                    case .iDag:
                        showSearch = false
                        showSets = false
                        NotificationCenter.default.post(name: .almanakkIDag, object: nil)
                    case .hendelse(let id, let dato):
                        showSearch = false
                        showSets = false
                        aapneHendelse = AapneHendelse(id: id, dato: dato ?? Date())
                    case nil: break
                    }
                }
            }
        }
        .defaultScrollAnchor(Skjermtest.bunn ? .bottom : nil)
        .sheet(item: $testArk) { a in a.innhold.environmentObject(calendar).defaultScrollAnchor(Skjermtest.bunn ? .bottom : nil) }
        .task {
            guard Skjermtest.på else { await NotificationManager.shared.refreshStatus(); return }
            try? await Task.sleep(for: .milliseconds(400))
            switch Skjermtestdata.handling(calendar) {
            case .ingen: break
            case .kort(let e): aapneHendelse = AapneHendelse(id: e.id, dato: e.start)
            case .dag(let d): NotificationCenter.default.post(name: Skjermtest.dagVarsel, object: d)
            case .rull(let d): NotificationCenter.default.post(name: Skjermtest.rullVarsel, object: d)
            case .ny(let d): newEvent = d
            case .sok: showSearch = true
            case .sett: showSets = true
            case .innstillinger: visInnstillinger = true
            case .ark(let v): testArk = SkjermtestArk(innhold: v)
            }
            if Skjermtest.bunn { for _ in 0..<3 { try? await Task.sleep(for: .milliseconds(700)); Skjermtest.rullTilBunn() } }
        }
        // Lagring skjer i bakgrunnen (2.12.2026): avviser Google en endring, sies det her – som banner øverst
        // med tjeneste, feilkode og «Prøv igjen», ikke popup (designgjennomgang 20.12.2026)
        .kalenderFeilbanner(calendar)
        .onChange(of: accounts.accounts.isEmpty) { _, tom in
            if !tom, let fil = ventendeFil { ventendeFil = nil; aapneKalenderfil(fil) }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active, !accounts.accounts.isEmpty {
                Task {
                    // Måneden som vises, ikke månedene rundt i dag – og ikke når forrige henting er under to
                    // minutter gammel og Tor ikke har endret noe (ytelse 22.12.2026, som på Mac)
                    await calendar.hentVedForgrunn()
                    await AlmanakkSynk.shared.synk()   // innstillinger og kalendersett fra Mac (2.12.2026)
                }
            }
        }
    }
}

extension RootView {
    /// Leser den første hendelsen i fila og åpner skjemaet med den. Finnes det ingen, sies det i feilboksen.
    private func aapneKalenderfil(_ url: URL) {
        guard let utkast = Kalenderfil.utkast(fra: url) else {
            calendar.meldFeil(Kalenderfil.feiltekst, tjeneste: "Kalenderfil", sted: "kalenderfil")
            return
        }
        // Et ark som lukkes må være borte før skjemaet kan vises: det åpnes fra arkets onDismiss
        if showSearch || showSets {
            ventendeUtkast = utkast
            showSearch = false
            showSets = false
        } else {
            newEvent = utkast
        }
    }

    private func visVentendeUtkast() {
        if let f = ventendeForslag { ventendeForslag = nil; calendar.forslag = f; return }
        guard let u = ventendeUtkast else { return }
        ventendeUtkast = nil
        newEvent = u
    }
}

/// Første skjerm: logg inn med Google.
struct WelcomeView: View {
    /// En kalenderfil venter på at Tor logger inn
    var ventendeFil = false
    @EnvironmentObject var accounts: AccountStore
    @EnvironmentObject var calendar: CalendarStore
    @State private var error: String?
    @State private var working = false

    var body: some View {
        VStack(spacing: 20) {
            Spacer()
            Image(systemName: "calendar")
                .font(.system(size: 72, weight: .light))
                .foregroundStyle(Theme.accent)
            Text("Almanakk").font(.largeTitle.bold())
            Text("Logg inn med Google-kontoen din for å se kalenderne. Du kan legge til flere kontoer senere.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 32)
            Button {
                Task { await signIn() }
            } label: {
                HStack {
                    if working { ProgressView().tint(.white) }
                    Text("Logg inn med Google").bold()
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal, 32)
            .disabled(working)
            if ventendeFil {
                Label("Kalenderfila åpnes når du har logget inn.", systemImage: "calendar.badge.clock")
                    .font(.footnote).foregroundStyle(.secondary)
                    .padding(.horizontal, 32)
            }
            Spacer()
        }
        // Banner øverst med «Prøv igjen», ikke rød tekst (gjennomgang 21.12.2026)
        .feilbanner($error, tjeneste: "Google-innlogging", sted: "innlogging", provIgjen: { await signIn() })
    }

    private func signIn() async {
        working = true
        defer { working = false }
        error = await GoogleAccounts.add(accounts: accounts, calendar: calendar)
    }
}
// Notification.Name.almanakkIDag ligger nå i felles/KalenderSkjermer/CalendarMonthView.swift

/// Øverst i Kalendere-arket når innloggingen for synk mangler – innlogging skal synes, ikke bare ligge i Innstillinger (12.12.2026)
struct SynkInnloggingRad: View {
    var body: some View {
        NavigationLink {
            AlmanakkSynkView()
        } label: {
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Logg inn for synk")
                    Text("Kalendersett synkes ikke med Mac").font(.footnote).foregroundStyle(.secondary)
                }
            } icon: {
                Image(systemName: "arrow.triangle.2.circlepath").foregroundStyle(.orange)
            }
        }
    }
}


// MARK: - Søylen (Tor 12.12.2026, designvalg fra feiljakten)

/// Søk øverst i søylen
struct SokKnapp: ToolbarContent {
    let handling: () -> Void
    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Button(action: handling) { Label("Søk", systemImage: "magnifyingglass") }
                .accessibilityLabel("Søk")
        }
    }
}

/// Vakter endret i TPO som venter på Godta eller Avvis (Tor 20.12.2026): oransje ⚠ med antallet øverst i søylen.
/// Vises bare når det finnes noen. Trykk åpner den første (tidligste) i full høyde.
struct TPOEndringKnapp: ToolbarContent {
    let aapne: (CalEvent) -> Void
    @EnvironmentObject var calendar: CalendarStore

    var body: some ToolbarContent {
        let endret = TPOSvar.endredeVakter(calendar)
        ToolbarItem(placement: .topBarTrailing) {
            if let forste = endret.first {
                // Symbol med merke: en bred etikett havnet på egen linje og skjøv kalenderen ned (25.12.2026)
                Button { aapne(forste) } label: {
                    Label(endret.count == 1 ? "1 vakt endret i TPO" : "\(endret.count) vakter endret i TPO",
                          systemImage: "exclamationmark.triangle.fill")
                }
                .tint(.orange)
                .badge(endret.count)
                .accessibilityLabel(endret.count == 1 ? "1 vakt endret i TPO" : "\(endret.count) vakter endret i TPO")
                .accessibilityHint("Åpner den første")
            }
        }
    }
}

/// Kalendere står alltid i søylen; «I dag» (kalendersymbol) bare når den er valgt der (Tor 23.12.2026)
struct IDagOgKalendere: ToolbarContent {
    let settNavn: String
    let visIDag: Bool
    let visKalendere: () -> Void
    var body: some ToolbarContent {
        ToolbarItemGroup(placement: .bottomBar) {
            if visIDag {
                Button { NotificationCenter.default.post(name: .almanakkIDag, object: nil) } label: {
                    Label("I dag", systemImage: "calendar")
                }
                .accessibilityLabel("Gå til i dag")
            }
            Button(action: visKalendere) { Label("Kalendere", systemImage: "square.stack.3d.up") }
                .accessibilityLabel("Kalendere: \(settNavn)")
        }
    }
}

/// Hurtigbytte (Tor 6.12.2026): sett med ikon får egen knapp. Trykk igjen = alle kalendere.
/// Disse er de første som flyttes til «…» når søylen blir full.
struct HurtigSettKnapper: ToolbarContent {
    let sett: [CalendarSet]
    var body: some ToolbarContent {
        ToolbarItemGroup(placement: .bottomBar) {
            ForEach(sett) { s in
                HurtigSettKnapp(settID: s.id)
            }
            BursdagKnapp()
        }
    }
}

/// Vis/skjul bursdager med ett trykk (Tor 14.12.2026): gave i søylen, omriss når bursdagene er skjult
/// og fylt når de vises – samme mønster som hurtigknappene for sett. Samme innstilling som «Skjul bursdager».
struct BursdagKnapp: View {
    @EnvironmentObject var settings: SettingsStore
    var body: some View {
        let vises = !settings.hideBirthdays
        Button { settings.hideBirthdays.toggle() } label: {
            Label("Bursdager", systemImage: vises ? "gift.fill" : "gift")
        }
        .id("bursdag-\(vises)")
        .accessibilityLabel("Bursdager")
        .accessibilityAddTraits(vises ? .isSelected : [])
        .accessibilityHint(vises ? "Skjuler bursdagene" : "Viser bursdagene")
    }
}

/// «+» (ny hendelse) nederst i søylen, der tommelen hviler – alltid synlig
struct NyHendelseKnapp: ToolbarContent {
    let handling: () -> Void
    var body: some ToolbarContent {
        ToolbarItemGroup(placement: .bottomBar) {
            Spacer()
            Button(action: handling) { Label("Ny hendelse", systemImage: "plus") }
                .accessibilityLabel("Ny hendelse")
                .buttonStyle(.borderedProminent)
        }
    }
}

extension View {
    /// Kalendere og «+» får høy prioritet i søylen (iOS 27), så de aldri havner i «…».
    @ViewBuilder
    func almanakkSoyle(sok: SokKnapp, kalendere: IDagOgKalendere, hurtig: HurtigSettKnapper, ny: NyHendelseKnapp) -> some View {
        if #available(iOS 27.0, *) {
            toolbar {
                sok
                kalendere.visibilityPriority(.high)
                hurtig
                ny.visibilityPriority(.high)
            }
        } else {
            toolbar {
                sok
                kalendere
                hurtig
                ny
            }
        }
    }
}
