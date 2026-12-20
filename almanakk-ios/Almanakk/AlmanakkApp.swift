import SwiftUI

@main
struct AlmanakkApp: App {
    @StateObject private var accounts: AccountStore
    @StateObject private var settings: SettingsStore
    @StateObject private var calendar: CalendarStore
    @StateObject private var weather: WeatherStore

    init() {
        AlmanakkFelles.start()
        let store = AccountStore()
        let prefs = SettingsStore()
        _accounts = StateObject(wrappedValue: store)
        _settings = StateObject(wrappedValue: prefs)
        _calendar = StateObject(wrappedValue: CalendarStore(accounts: store, settings: prefs))
        _weather = StateObject(wrappedValue: WeatherStore(settings: prefs))
        _ = NotificationManager.shared
        AlmanakkSynk.shared.start(settings: prefs, accounts: store)
        // Apple Watch får kalenderen fra iPhonen (6.12.2026)
        KlokkeSynk.shared.start()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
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
    /// Trykk på et møte i widgeten åpner det direkte (Tor 7.12.2026)
    @State private var aapneHendelse: AapneHendelse?
    /// Dagen i panelet på den indre skjermen; «+» lager hendelsen der
    @State private var valgtDag = CalendarMath.cal.startOfDay(for: Date())
    @Environment(\.horizontalSizeClass) private var bredde
    /// Måned eller liste (forslag 20.12.2026)
    @AppStorage("almanakkVisning") private var visning = AlmanakkVisning.maned.rawValue
    /// Ukelista vises bare når Tor har slått på bryteren i Innstillinger (Tor 20.12.2026)
    @AppStorage("almanakkListeKnapp") private var listeKnapp = false
    /// Innstillinger bak tannhjul øverst i søylen, som i de andre appene (Tor 20.12.2026, skisse 1)
    @State private var visInnstillinger = false

    var body: some View {
        Group {
            if accounts.accounts.isEmpty {
                WelcomeView()
            } else {
                NavigationStack {
                    Group {
                        // Forslag 20.12.2026: liste med ukestripe på den ytre skjermen. Indre skjerm beholder måned + dag.
                        if listeKnapp && visning == AlmanakkVisning.liste.rawValue && bredde != .regular {
                            ListeVisning(valgtDag: $valgtDag, newEvent: $newEvent)
                        } else {
                            CalendarMonthView(newEvent: $newEvent, valgtDag: $valgtDag, aapne: $aapneHendelse)
                        }
                    }
                        .toolbar { if listeKnapp && bredde != .regular { VisningKnapp() } }
                        .toolbar {
                            ToolbarItem(placement: .topBarTrailing) {
                                Button { visInnstillinger = true } label: { Label("Innstillinger", systemImage: "gearshape") }
                                    .accessibilityLabel("Innstillinger")
                            }
                        }
                        .sheet(isPresented: $visInnstillinger) { SettingsView() }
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
                            kalendere: IDagOgKalendere(settNavn: calendar.activeSetName) { showSets = true },
                            hurtig: HurtigSettKnapper(sett: settings.calendarSets.filter { $0.ikon != nil }),
                            ny: NyHendelseKnapp { newEvent = EventDraft.at(valgtDag) /* dagen sist trykket på, også ytterskjermen (Tor 17.12.2026) */ }
                        )
                        .sheet(isPresented: $showSearch) {
                            NavigationStack { EventSearchView() }
                                .presentationDetents([.large])
                        }
                        // Øverst i arket: innloggingsraden når innloggingen mangler, ellers «Finn et tidspunkt» (Tor 12.12.2026, skisse 13)
                        .sheet(isPresented: $showSets) { CalendarsSheet(topp: synk.innloggetSom == nil ? AnyView(SynkInnloggingRad()) : AnyView(MoteforslagRad()), visInnstillinger: false) }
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
                    if url.host == "new" { newEvent = EventDraft.at(Date()) }
                    // Dagsoverskriften og tomrommet i widgeten (almanakk://today) gjorde ingenting her: gå til i dag,
                    // samme som «I dag»-knappen (gjennomgang 12.12.2026)
                    if url.host == "today" {
                        showSearch = false
                        showSets = false
                        NotificationCenter.default.post(name: .almanakkIDag, object: nil)
                    }
                    if url.host == "event",
                       let deler = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
                       let id = deler.first(where: { $0.name == "id" })?.value {
                        let sek = deler.first(where: { $0.name == "dato" })?.value.flatMap(Double.init)
                        showSearch = false
                        showSets = false
                        aapneHendelse = AapneHendelse(id: id, dato: sek.map(Date.init(timeIntervalSince1970:)) ?? Date())
                    }
                }
            }
        }
        .task {
            await NotificationManager.shared.refreshStatus()
        }
        // Lagring skjer i bakgrunnen (2.12.2026): avviser Google en endring, sies det her – som banner øverst
        // med tjeneste, feilkode og «Prøv igjen», ikke popup (designgjennomgang 20.12.2026)
        .kalenderFeilbanner(calendar)
        .onChange(of: scenePhase) { _, phase in
            if phase == .active, !accounts.accounts.isEmpty {
                Task {
                    await calendar.reload(around: Date())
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
        let annetArkOppe = showSearch || showSets
        showSearch = false
        showSets = false
        Task {
            // Et ark som lukkes må være borte før skjemaet kan vises
            if annetArkOppe { try? await Task.sleep(for: .seconds(0.45)) }
            newEvent = utkast
        }
    }
}

/// Første skjerm: logg inn med Google.
struct WelcomeView: View {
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
            if let error { Text(error).font(.footnote).foregroundStyle(.red).padding(.horizontal) }
            Spacer()
        }
    }

    private func signIn() async {
        working = true
        defer { working = false }
        error = await GoogleAccounts.add(accounts: accounts, calendar: calendar)
    }
}

/// Legge til en Google-konto (felles for velkomstskjermen og innstillingene).
enum GoogleAccounts {
    /// Returnerer en feilmelding, eller nil når det gikk bra (eller ble avbrutt).
    @MainActor
    static func add(accounts: AccountStore, calendar: CalendarStore) async -> String? {
        do {
            let result = try await GoogleAuth.signIn(hint: nil)
            var account = accounts.accounts.first { $0.email.lowercased() == result.email.lowercased() }
                ?? Account(displayName: "", label: result.email, email: result.email, username: result.email,
                           imapHost: "", smtpHost: "", kind: .gmail,
                           colorIndex: accounts.accounts.count)
            account.kind = .gmail
            Keychain.setPassword(result.refreshToken, for: account.id)
            await GoogleAuth.shared.remember(result, for: account.id)
            accounts.upsert(account)
            await calendar.reload(around: Date())
            await AlmanakkSynk.shared.hentFraServer()
            return nil
        } catch GoogleAuthError.cancelled {
            return nil
        } catch {
            return ErrorText.describe(error)
        }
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
                Button { aapne(forste) } label: {
                    HStack(spacing: 2) {
                        Image(systemName: "exclamationmark.triangle.fill")
                        Text("\(endret.count)").font(.caption.weight(.bold)).monospacedDigit()
                    }
                    .foregroundStyle(.orange)
                }
                .accessibilityLabel(endret.count == 1 ? "1 vakt endret i TPO" : "\(endret.count) vakter endret i TPO")
                .accessibilityHint("Åpner den første")
            }
        }
    }
}

/// «I dag» (kalendersymbol) og Kalendere – alltid i søylen
struct IDagOgKalendere: ToolbarContent {
    let settNavn: String
    let visKalendere: () -> Void
    var body: some ToolbarContent {
        ToolbarItemGroup(placement: .bottomBar) {
            Button { NotificationCenter.default.post(name: .almanakkIDag, object: nil) } label: {
                Label("I dag", systemImage: "calendar")
            }
            .accessibilityLabel("Gå til i dag")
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
