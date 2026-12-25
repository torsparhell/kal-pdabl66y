import SwiftUI
import Felles

struct InboxView: View {
    /// Dagens poeng, i samme system som Gjøreliste (Tor 3.12.2026)
    @ObservedObject private var poeng = PoengStore.shared
    /// Ett gjøremål øverst i innboksen (Tor 4.12.2026)
    @ObservedObject private var neste = NesteGjoremalStore.shared
    @AppStorage(NesteGjoremalStore.visKey) private var visNesteGjoremal = true
    /// Utkast Claude har laget til deg – blå KI-knapp i søylen (Tor 6.12.2026)
    @ObservedObject private var claudeUtkast = ClaudeUtkastStore.shared
    @EnvironmentObject var mail: MailStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @EnvironmentObject var accounts: AccountStore
    @EnvironmentObject var settings: SettingsStore
    @State private var compose: ComposeContext?
    @ObservedObject private var oppfolging = OppfolgingStore.shared
    @State private var showSettings = false
    /// Gjøreliste-innloggingen mangler: spør ved oppstart (CLAUDE.md «Innlogging skal synes», Tor 2.12.2026).
    /// Uten den virker ikke gjøremål, regelsynk, Send senere og push (den felles nøkkelen er fjernet 7.12.2026).
    @State private var visGjorelisteInnlogging = false
    private static var harSpurtOmGjoreliste = false
    /// Dagen i panelet på den indre skjermen (felles kalenderskjermer, 3.12.2026)
    @State private var valgtDag = CalendarMath.cal.startOfDay(for: Date())
    @State private var showOutbox = false
    /// Mappen «Fra Claude» (Tor 15.12.2026)
    @State private var showFraClaude = false
    @State private var fikenAddressDraft = ""
    /// Bredden på lista, til søkefeltet i topplinja (i stedet for UIScreen.main, som ikke vet hvilken skjerm på Duo)
    @State private var listeBredde: CGFloat = 0
    @State private var newFilter: SmartFilter?
    @State private var moving: MailItem?
    /// «Velg» i Innboks-menyen (skisse 9, Tor 12.12.2026): velg flere rader og arkiver, slett, flytt eller merk lest
    @State private var velger = false
    /// Radene som er valgt (ID-en til raden; en samtale står som én rad)
    @State private var valgte: Set<String> = []
    /// «Flytt» for de valgte: mappelista, med kontoene de valgte e-postene hører til (flere kontoer: felles mapper øverst)
    @State private var flytterValgte: ValgtKonto?
    @State private var path: [MailItem] = []
    @State private var visVenter = false
    @State private var følgOppEtterArk: ComposeContext?
    @State private var showCalendar = false
    @State private var newEvent: EventDraft?
    @State private var taskCompose: TaskComposeRequest?
    @State private var showCalendars = false
    @State private var snoozing: MailItem?
    @State private var didInitialRefresh = false
    @State private var searchText = ""
    @State private var searchFocused = false
    /// Forslagene under søkefeltet. De blir stående når rulling legger ned tastaturet, og går bort når du velger et av dem,
    /// trykker Søk eller krysset. Før fulgte de tastaturet, så det å rulle i dem avsluttet søket (Tor 23.12.2026)
    @State private var visForslag = false
    /// Søket er åpent, med eller uten tastatur
    private var soker: Bool { searchFocused || visForslag || isSearchActive }
    @State private var searchScope: SearchScope = .current
    @State private var radendring = Radendring()
    /// Søket som sto oppe sist (som i Spark): vises igjen når appen åpnes, uansett hvor lenge siden
    @AppStorage("brev.activeSearch") private var savedSearch = ""
    @AppStorage("brev.activeSearchScope") private var savedSearchScope = SearchScope.current.rawValue
    @EnvironmentObject var tasks: TaskStore
    @ObservedObject private var notifications = NotificationManager.shared
    /// VIP-postkassa og merkene i lista oppdateres med en gang
    @ObservedObject private var vipDemp = VipDemp.shared
    @EnvironmentObject var calendar: CalendarStore

    @Environment(\.horizontalSizeClass) private var bredde
    /// Bredden på hele vinduet, så skillet i delt visning havner ved bretten
    @State private var vinduBredde: CGFloat = 0
    /// Lista og e-posten vises alltid side om side på indre skjerm. Uten denne kunne iOS starte med lista
    /// gjemt bak en fane til venstre, så bare «Ingen e-post valgt» syntes (Tor 16.12.2026).
    @State private var kolonner: NavigationSplitViewVisibility = .all
    @Environment(\.scenePhase) private var scenePhase
    /// Når Brev sist gikk i bakgrunnen, og når en e-post sist ble åpnet fra et varsel
    @State private var iBakgrunnenFra: Date?
    @State private var varselÅpnet = Date.distantPast
    /// Pågående åpning fra varsel; et nytt varseltrykk avbryter den gamle (Tor 7.12.2026)
    @State private var varselOppgave: Task<Void, Never>?
    /// Har Brev vært borte så lenge, åpnes innboksen i stedet for e-posten som sto åpen (Tor 4.12.2026)
    private static let glemÅpenEtter: TimeInterval = 10 * 60
    /// Indre skjerm (Duo): lista til venstre og e-posten til høyre, som Mail på iPad (designchatten 1.12.2026).
    /// Kalenderen bruker hele bredden.
    private var deltVisning: Bool { bredde == .regular && !showCalendar }

    var body: some View {
        Group {
            if deltVisning {
                NavigationSplitView(columnVisibility: $kolonner) {
                    innhold
                        .navigationSplitViewColumnWidth(vinduBredde > 0 ? vinduBredde / 2 : 334)
                        // Ingen knapp som gjemmer lista: den skal alltid stå der, som før
                        .toolbar(removing: .sidebarToggle)
                } detail: {
                    NavigationStack {
                        if let item = path.last {
                            MessageDetailView(itemID: item.id, start: item, fraSok: isSearchActive, compose: $compose, path: $path)
                                .id(item.id)
                        } else {
                            ContentUnavailableView("Ingen e-post valgt", systemImage: "envelope",
                                                   description: Text("Velg en e-post i lista."))
                        }
                    }
                }
                .navigationSplitViewStyle(.balanced)
                .onChange(of: kolonner) { _, nå in if nå != .all { kolonner = .all } }
            } else {
                NavigationStack(path: $path) {
                    innhold
                        .navigationDestination(for: MailItem.self) { item in
                            MessageDetailView(itemID: item.id, start: item, fraSok: isSearchActive, compose: $compose, path: $path)
                                // Egen side per e-post. Uten denne gjenbrukte iOS siden som sto åpen når et varsel ble
                                // trykket: emnet ble byttet, men samtalen og innholdet var fra den forrige (Tor 23.12.2026)
                                .id(item.id)
                                // Uten delt visning dekker e-posten innboksen: boblene og feilbanneret må ligge her
                                // også (25.12.2026). Delt visning har dem over lista, ved siden av.
                                .overlay(alignment: .bottom) { bobler }
                                .brevFeilbanner(mail, skjult: compose != nil)
                        }
                }
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { vinduBredde = $0 }
        // Åpnet et treff: da var det dette søket han ville ha, og det huskes (S14, 23.12.2026)
        .onChange(of: path) { gammel, ny in
            if isSearchActive, !ny.isEmpty, ny.last?.id != gammel.last?.id { mail.rememberSearch(searchText) }
        }
        // Varseltrykk lyttes på her ytterst, ikke på lista: med en e-post åpen er lista «forsvunnet»
        // i navigasjonen, og .task på den kjørte ikke – trykket gjorde ingenting (Tor 7.12.2026).
        .onChange(of: notifications.openItemID, initial: true) { _, id in
            guard id != nil else { return }
            varselOppgave?.cancel()
            varselOppgave = Task { await openFromNotification() }
        }
        // «E-post ikke sendt – trykk for å rette»: Utboks åpnes (gk-brev-40)
        .onChange(of: notifications.openOutbox, initial: true) { _, åpne in
            guard åpne else { return }
            notifications.openOutbox = false
            showOutbox = true
        }
    }

    /// Innboksen er delt i lag, så kompilatoren klarer å typesjekke hver del (Tor 15.12.2026:
    /// én kjede på 320 linjer stoppet bygget). Rekkefølgen på modifikatorene er den samme som før.
    /// Angre-boblene nederst
    private var bobler: some View {
        VStack(spacing: 8) {
            // «Kladd lagret · Forkast» / «Kladd forkastet · Angre» etter skrivevinduet (Tor 20.12.2026)
            AngreBoble(angre: $mail.kladdAngre)
            UndoRemovalBar()
            TaskDoneBar()
            UndoSendBar()
        }
    }

    private var innhold: some View {
        innholdMedArk
            .overlay(alignment: .bottom) { bobler }
            // Fiken-adressen mangler: skriv den inn én gang, så sendes fakturaen (Tor 2.12.2026)
            .fikenAdresseSpørsmål(vis: Binding(get: { mail.fikenAddressPrompt != nil },
                                               set: { if !$0 { mail.fikenAddressPrompt = nil } }),
                                  adresse: $fikenAddressDraft) {
                let item = mail.fikenAddressPrompt
                settings.fikenAddress = fikenAddressDraft.trimmingCharacters(in: .whitespaces)
                mail.fikenAddressPrompt = nil
                if let item, settings.fikenOn { Task { await mail.sendToFiken(item) } }
            }
            // Feilbanner øverst i stedet for popupen «Det gikk ikke» (designgjennomgang 20.12.2026)
            .brevFeilbanner(mail, skjult: compose != nil)
            // Kalenderfeil (Google avviste en endring) vises som banner her også, ellers forsvant endringen stille
            // i Brevs kalender (gjennomgang 21.12.2026)
            .kalenderFeilbanner(calendar)
    }


    private var innholdKjerne: some View {
            Group {
                if showCalendar {
                    CalendarMonthView(newEvent: $newEvent, valgtDag: $valgtDag)
                } else {
                    mailList
                }
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { listeBredde = $0 }
            .navigationTitle(showCalendar ? "" : title)
            .navigationBarTitleDisplayMode(.inline)
            // Tittelen vises som meny øverst til venstre (som i Spark), ikke midt på
            .toolbar(removing: .title)
            .onChange(of: mail.scope) { _, scope in
                avsluttVelg()
                // Ny mappe: forslagene hører til søket i den forrige. Er noe skrevet, søkes det videre her
                visForslag = false
                searchFocused = false
                if case .folder(let folder) = scope { Task { await mail.loadFolder(folder) } }
            }
            .onChange(of: mail.accountFilter) { _, _ in avsluttVelg() }
            .modifier(SnoozeDialog(item: $snoozing))
    }

    private var innholdMedSoyle: some View {
        innholdKjerne
            .toolbar { vanligSoyle }
            // Velgemodus (skisse 9, Tor 12.12.2026): Ferdig og Slett øverst i søylen – Slett ikke der tommelen
            // hviler – og Lest, Flytt og Arkiver nederst.
            .toolbar { velgSoyle }
            .sensoryFeedback(.selection, trigger: valgte)
    }

    private var innholdMedOppgaver: some View {
        innholdMedSoyle
            .task {
                // Lista fra forrige gang vises med en gang; hent nytt i bakgrunnen én gang ved oppstart
                if !didInitialRefresh {
                    didInitialRefresh = true
                    mail.wakeScheduledSends()
                    // Standardsignatur på kontoer som ikke har egen (Tor 2.12.2026)
                    Task { await accounts.fillDefaultSignatures() }
                    // Dine egne navn på adresser deles mellom iPhone og Mac (Tor 5.12.2026)
                    Task { await NavnSynk.hent() }
                    // Regler laget på Macen kommer hit, og omvendt (Tor 2.12.2026)
                    Task { await RegelSynk.synk(settings) }
                    if !savedSearch.isEmpty {
                        searchScope = SearchScope(rawValue: savedSearchScope) ?? .current
                        searchText = savedSearch
                    }
                    await refresh()
                    await claudeUtkast.oppdater(mail: mail, kontoer: accounts.active, tving: true)
                    // Utkast lagt til side som alt er sendt et annet sted, forsvinner fra søylen (Tor 16.12.2026)
                    await mail.ryddSendteMinimerte()
                    await mail.ryddOvertatteMinimerte()
                    await mail.leggGamleIKladd()
                    // Én gang: rydd sparhell-innboksen for det du alt har arkivert i Gmail (Tor 1.12.2026)
                    await mail.catchUpMirrorArchive()
                }
            }
            .sheet(item: $taskCompose) { request in
                TaskComposerView(item: request.item, suggestion: request.suggestion)
            }
            .sheet(isPresented: $showCalendars) {
                CalendarsSheet()
                    .presentationDetents([.large, .medium])
            }
            // Borte i 10 minutter eller mer: vis innboksen, ikke e-posten som sto åpen (Tor 4.12.2026).
            // Søket og skrivevinduet beholdes; e-post åpnet fra et varsel beholdes.
            .onChange(of: scenePhase) { _, fase in
                switch fase {
                case .background:
                    iBakgrunnenFra = Date()
                case .active:
                    Task { await neste.oppdater() }
                    Task { await claudeUtkast.oppdater(mail: mail, kontoer: accounts.active) }
                    Task { await mail.ryddSendteMinimerte(); await mail.ryddOvertatteMinimerte(); await mail.leggGamleIKladd() }
                    if let fra = iBakgrunnenFra, Date().timeIntervalSince(fra) >= Self.glemÅpenEtter,
                       notifications.openItemID == nil, Date().timeIntervalSince(varselÅpnet) > 5 {
                        path = []
                    }
                    iBakgrunnenFra = nil
                default:
                    break
                }
            }
            .sheet(item: $compose) { context in
                ComposeView(context: context)
                    // Feil mens du skriver (vedlegg, kladd) vises her, ikke bare på innboksen bak (25.12.2026)
                    .brevFeilbanner(mail)
            }
            // Skrivevinduet lukket: sendt eller slettet utkast fra Claude forsvinner fra knappen
            .onChange(of: compose == nil) { _, lukket in
                guard lukket else { return }
                Task {
                    // Utboksen sletter kladden litt etter at e-posten er sendt – se igjen etter noen sekunder
                    await claudeUtkast.oppdater(mail: mail, kontoer: accounts.active, tving: true)
                    try? await Task.sleep(for: .seconds(10))
                    await claudeUtkast.oppdater(mail: mail, kontoer: accounts.active, tving: true)
                }
            }
    }

    private var innholdMedArk: some View {
        innholdMedOppgaver
            .sheet(isPresented: $showOutbox) {
                OutboxView()
            }
            // Venter på svar: alt du har bedt Brev minne deg på (Tor 17.12.2026)
            // «Følg opp» lukker arket først, så åpnes skrivevinduet når arket er borte
            .sheet(isPresented: $visVenter, onDismiss: {
                if let ctx = følgOppEtterArk { følgOppEtterArk = nil; compose = ctx }
            }) {
                OppfolgingListe { ctx in
                    følgOppEtterArk = ctx
                    visVenter = false
                }
            }
            .sheet(isPresented: $showFraClaude) { fraClaudeArk }
            .sheet(isPresented: $showSettings) {
                SettingsView()
            }
            .task {
                guard !Self.harSpurtOmGjoreliste, GjorelisteInnlogging.innloggetSom == nil else { return }
                Self.harSpurtOmGjoreliste = true
                visGjorelisteInnlogging = true
            }
            .sheet(isPresented: $visGjorelisteInnlogging) {
                NavigationStack {
                    GjorelisteInnloggingView(tittel: "Logg inn i gjørelista")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) { Button("Senere") { visGjorelisteInnlogging = false } }
                        }
                }
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
            }
            .sheet(item: $newFilter) { filter in
                NavigationStack { FilterEditView(filter: filter, isNew: true) }
            }
            .sheet(item: $moving) { item in
                FolderPicker(accountID: item.accountID, fraMappe: item.folder) { folder in
                    Task { await mail.move(item, to: folder) }
                }
            }
            // Flytt for de valgte: samme mappeliste. Er det valgt e-post fra flere kontoer, står mappene som finnes
            // i alle kontoene øverst, og hver e-post flyttes til mappa i sin egen konto (Tor 12.12.2026).
            .sheet(item: $flytterValgte) { valg in
                FolderPicker(accountID: valg.id,
                             flere: valg.kontoer.count > 1
                                ? FolderPicker.FlereKontoer(kontoer: valg.kontoer,
                                                            antall: valgtePerKonto,
                                                            felles: { mapper, navn in flyttValgte(til: mapper, navn: navn) },
                                                            opprett: { finnes, opprettes, navn in
                                                                opprettOgFlyttValgte(finnes: finnes, opprettes: opprettes, navn: navn)
                                                            })
                                : nil) { folder in
                    flyttValgte(i: valg.id, til: folder)
                }
            }
            // initial: true – en mailto-lenke som starter appen setter reopenCompose før lista er tegnet (12.12.2026)
            .onChange(of: mail.reopenCompose?.id, initial: true) { _, id in
                if id != nil, let ctx = mail.reopenCompose {
                    compose = ctx
                    mail.reopenCompose = nil
                }
            }
    }

    /// Søylen og topplinja i vanlig modus
    @ToolbarContentBuilder
    private var vanligSoyle: some ToolbarContent {
        if !showCalendar {
            // ☰ = mappe og konto (undermeny per mappe), «Innboks ⌄» = hvilken mappe
            ToolbarItem(placement: .topBarLeading) { accountMenu.tint(.primary) }
            ToolbarItem(placement: .topBarLeading) { folderMenu }
                .sharedBackgroundVisibility(.hidden)
            // I topplinjen står søket som et felt du trykker på. Mens du søker, får selve søkefeltet
            // en egen linje i full bredde over lista, så du ser hva du skriver (Tor 2.12.2026).
            if settings.searchPlacement.showsField && !soker {
                ToolbarItem(placement: .topBarLeading) { searchOpener }
                    .sharedBackgroundVisibility(.hidden)
            }
        }
        // Søkeknapp øverst i søylen (innstillingen «Søk», Tor 1.12.2026)
        if !showCalendar && !velger && settings.searchPlacement.showsButton && !soker {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    searchFocused = true   // uten animasjon: hele lista fór over skjermen (Tor 23.12.2026)
                } label: {
                    Image(systemName: "magnifyingglass")
                }
                .tint(.primary)
                .accessibilityLabel("Søk")
            }
        }
        // Avslutt søket og gå tilbake dit du kom fra (øverst i sidemenyen mens du søker)
        if !showCalendar && !velger && soker {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    visForslag = false
                    searchFocused = false
                    searchText = ""
                    savedSearch = ""
                } label: {
                    Image(systemName: "xmark")
                }
                .tint(.primary)
                .accessibilityLabel("Avslutt søket")
            }
        }
        // Rekkefølge i sidemenyen, ovenfra: e-post/kalender, (kalendersett), innstillinger, ny.
        // Hvite symboler på grått glass og blå «skriv ny», som Spark – lett å se i mørk modus.
        // Mens du velger flere, viser søylen bare Ferdig, Slett, Lest, Flytt og Arkiver (se under)
        if !velger {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { showCalendar.toggle() }
                } label: {
                    Image(systemName: showCalendar ? "tray.full" : "calendar")
                }
                .tint(.primary)
                .accessibilityLabel(showCalendar ? "Innboks" : "Kalender")
            }
        }
        if showCalendar {
            ToolbarSpacer(.fixed, placement: .topBarTrailing)
            ToolbarItem(placement: .topBarTrailing) { calendarSetMenu.tint(.primary) }
        }
        // Utkast fra Claude: blå KI-knapp med antallet som åpner mappen «Fra Claude»;
        // borte når det ikke er noen (Tor 6.12.2026, mappe 15.12.2026)
        if !showCalendar, !velger, !claudeUtkast.treff.isEmpty {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showFraClaude = true } label: {
                    Label(claudeUtkast.tittel, systemImage: "sparkles")
                }
                .buttonStyle(.glassProminent)
                .tint(Theme.accent)
                .accessibilityLabel(claudeUtkast.tittel)
                .badge(claudeUtkast.treff.count)
            }
        }
        // Minimerte utkast: én knapp i søylen med eget symbol (side med tekst), ikke blyanten som «Ny e-post»
        // har – de var umulige å skille (Tor 16.12.2026, erstatter én blyantknapp per utkast fra 30.11.2026).
        // Ett utkast: trykk åpner det. Flere: trykk viser emnene, velg ett.
        if !mail.minimizedDrafts.isEmpty && !velger {
            ToolbarItem(placement: .topBarTrailing) {
                if mail.minimizedDrafts.count == 1, let draft = mail.minimizedDrafts.first {
                    Button {
                        compose = mail.restoreMinimized(draft.id)
                    } label: {
                        Label(draft.subject.isEmpty ? "Utkast" : draft.subject, systemImage: "doc.text")
                    }
                    .tint(.primary)
                    .accessibilityLabel("Fortsett utkastet \(draft.subject)")
                } else {
                    Menu {
                        ForEach(mail.minimizedDrafts) { draft in
                            Button {
                                compose = mail.restoreMinimized(draft.id)
                            } label: {
                                Label(draft.subject.isEmpty ? "Utkast uten emne" : draft.subject, systemImage: "doc.text")
                            }
                        }
                    } label: {
                        Label("\(mail.minimizedDrafts.count) utkast", systemImage: "doc.on.doc")
                    }
                    .tint(.primary)
                    .badge(mail.minimizedDrafts.count)
                    .accessibilityLabel("\(mail.minimizedDrafts.count) utkast lagt til side")
                }
            }
        }
        // «Ny e-post» / «Ny hendelse» nederst i søylen, der tommelen hviler (Tor 30.11.2026, se brev-ios/DESIGN.md)
        if !velger {
            ToolbarItemGroup(placement: .bottomBar) {
                Spacer()
                Button {
                    if showCalendar {
                        newEvent = EventDraft.at(Date())
                    } else {
                        compose = ComposeContext.new(accountID: mail.defaultAccountID)
                    }
                } label: {
                    Image(systemName: showCalendar ? "plus" : "square.and.pencil")
                }
                .buttonStyle(.glassProminent)
                .tint(Theme.accent)
                .accessibilityLabel(showCalendar ? "Ny hendelse" : "Ny e-post")
            }
        }
    }

    /// Søylen mens du velger flere e-poster
    @ToolbarContentBuilder
    private var velgSoyle: some ToolbarContent {
        if velger {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button {
                    withAnimation(reduceMotion ? nil : .snappy) { avsluttVelg() }
                } label: {
                    Label("Ferdig", systemImage: "checkmark")
                }
                .tint(.primary)
                Button {
                    utforValgte(.trash)
                } label: {
                    Label("Slett", systemImage: "trash")
                }
                .tint(.red)
                .disabled(valgte.isEmpty)
            }
            ToolbarItemGroup(placement: .bottomBar) {
                Spacer()
                Button {
                    utforValgte(.toggleRead)
                } label: {
                    Label("Lest", systemImage: "envelope.open")
                }
                .tint(.primary)
                .disabled(valgte.isEmpty)
                .accessibilityLabel("Merk som lest")
                Button {
                    let kontoer = valgteKontoer
                    flytterValgte = kontoer.first.map { ValgtKonto(id: $0.id, kontoer: kontoer) }
                } label: {
                    Label("Flytt", systemImage: "folder")
                }
                .tint(.primary)
                .disabled(valgte.isEmpty)
                Button {
                    utforValgte(.archive)
                } label: {
                    Label("Arkiver", systemImage: "archivebox")
                }
                .buttonStyle(.glassProminent)
                .tint(Theme.accent)
                .disabled(valgte.isEmpty)
            }
        }
    }
    private var mailList: some View {
        // Samtalene regnes ut én gang per tegning, ikke for hver rad (Tor 7.12.2026: Søppelpost hakket ved
        // rulling – hver rad filtrerte og hashet hele lista på nytt, så det ble rader × e-poster for hver ny linje)
        let samtaler = threaded
        // De siste radene: kommer en av dem til syne, hentes de neste treffene, før Tor er helt nederst (S9)
        let nærBunnen: Set<String> = isSearchActive && mail.flereTreff ? Set(samtaler.rows.suffix(30).map(\.id)) : []
        // Søkefeltet på egen linje i full bredde mens du søker (Tor 2.12.2026). Det står fast over lista: som rad i den
        // rullet det bort med treffene (Tor 23.12.2026)
        return VStack(spacing: 0) {
        if soker {
            searchField
                .padding(EdgeInsets(top: 4, leading: 16, bottom: 6, trailing: 16))
                .background(Theme.background)
        }
        // Rull til toppen når søket åpnes, så forslagene synes (Tor 10.12.2026)
        ScrollViewReader { rulle in
        List {
            // Ett gjøremål øverst, valgt for å få deg i gang (Tor 4.12.2026). Én lav linje i lista, ikke i topplinja,
            // så søkefeltet til høyre for «Innboks» får beholde plassen.
            if visNesteGjoremal, !soker, !isFolderScope, mail.scope != .snoozed, mail.scope != .flagged, mail.scope != .vip,
               let oppgave = neste.oppgave {
                NesteGjoremalRad(oppgave: oppgave)
                    .listRowInsets(EdgeInsets(top: 0, leading: 4, bottom: 0, trailing: 16))
                    .listRowSeparator(.hidden)
                    .listRowBackground(Theme.background)
            }
            oppfolgingRader
            utboksRader

            feilRader

            sokevalg

            if visForslag {
                searchSuggestionRows
            }

            // Søkeresultatet: i dag, i går, denne uken … og eldre år under årstallet (Tor 2.12.2026)
            ForEach(DateSections.group(samtaler.rows, enabled: mail.scope != .snoozed, byYear: isSearchActive)) { section in
                Section {
                    ForEach(section.items) { item in
                        if velger {
                            velgRad(item, alle: samtaler.members[item.id] ?? [item], sist: item.id == section.items.last?.id)
                        } else {
                            messageRow(item, alle: samtaler.members[item.id] ?? [item], sist: item.id == section.items.last?.id)
                                .onAppear { if nærBunnen.contains(item.id) { hentFlere() } }
                        }
                    }
                } header: {
                    if let title = section.title {
                        datoOverskrift(title)
                    }
                }
            }
            flereRad(samtaler.rows.count)
        }
        .listStyle(.plain)
        .listSectionSpacing(0)
        .environment(\.defaultMinListHeaderHeight, 0)
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        // iOS 26 legger et grått slør øverst som tar med seg dagsoverskriften som står fast. I Sendt (mange
        // e-poster samme dag) vokste sløret og dekket hele lista når du rullet (Tor 15.12.2026). Overskriften
        // har egen bakgrunn i stedet.
        .scrollEdgeEffectHidden(true, for: .top)
        .scrollDismissesKeyboard(.immediately)
        .refreshable {
            if isSearchActive {
                await mail.search(searchText, scope: searchScope, force: true)
            } else {
                await refresh()
            }
        }
        // Lista lukker seg rolig etter en rad som er sveipet eller arkivert bort
        .animation(reduceMotion || !radendring.skalGli(samtaler.rows.map(\.id)) ? nil : .smooth(duration: 0.38), value: samtaler.rows.map(\.id))
        .onChange(of: searchText) { _, text in
            // Lagres bare etter oppstart, så et tomt felt ved start ikke sletter forrige søk
            if didInitialRefresh { savedSearch = text.trimmingCharacters(in: .whitespaces).isEmpty ? "" : text }
        }
        .onChange(of: searchScope) { _, scope in savedSearchScope = scope.rawValue }
        // Koble til søket og frisk opp indeksen når du begynner å søke
        .onChange(of: searchFocused) { _, focused in
            guard focused else { return }
            visForslag = true
            mail.forberedSøk()
            Task { @MainActor in
                await Task.yield()
                rulle.scrollTo(Self.sokefeltID, anchor: .top)
            }
        }
        .task(id: "\(searchText)|\(searchScope.rawValue)|\(title)|\(settings.sokIVedlegg)|\(mail.accountFilter?.uuidString ?? "")") {
            guard !searchText.trimmingCharacters(in: .whitespaces).isEmpty else {
                if path.isEmpty { mail.clearSearch() }
                return
            }
            // Treffene fra telefonen kommer mens du skriver; serveren venter til du stopper litt (MailStore.search)
            try? await Task.sleep(for: .milliseconds(60))
            guard !Task.isCancelled else { return }
            await mail.search(searchText, scope: searchScope)
        }
        .overlay {
            // Ikke over forslagene mens du skriver
            // Samtalene fra toppen av mailList, ikke regnet ut på nytt (gj-b10-03)
            if isSearchActive && samtaler.rows.isEmpty && !mail.isSearching && !mail.flereTreff && !visForslag {
                IngenTreff(søk: searchText, status: mail.søkestatus, prøvIgjen: søkIgjen)
            } else if !isSearchActive && samtaler.rows.isEmpty {
                if mail.isLoading || (isFolderScope && mail.loadingFolder != nil) {
                    ProgressView("Henter e-post")
                } else if mail.scope == .all, let tom = poeng.tomFeiring {
                    // Tom innboks: +25 første gang i dag, og rekken (Tor 3.12.2026)
                    ContentUnavailableView {
                        Label("Tom innboks!", systemImage: "checkmark.seal.fill")
                            .foregroundStyle(.green)
                            .symbolEffect(.bounce, value: tom.poeng)
                    } description: {
                        Text((tom.poeng > 0 ? "+\(tom.poeng) poeng. " : "")
                             + (tom.rekke > 1 ? "\(tom.rekke) dager på rad." : "Første dag i rekken."))
                    }
                } else {
                    ContentUnavailableView(emptyTitle, systemImage: "tray",
                                           description: Text("Dra ned for å oppdatere."))
                }
            }
        }
        }
        }
        // Tett flate bak tittelen: uten den rullet radene rett gjennom «Innboks» og poengene (Tor 23.12.2026)
        .overlay(alignment: .top) {
            Color.clear.frame(height: 0).background(Theme.background, ignoresSafeAreaEdges: .top)
                .allowsHitTesting(false)
        }
    }

    @ViewBuilder private var sokevalg: some View {
        if soker {
            // Én kompakt linje: hvor det søkes + antall treff (Tor 30.11)
            // Får den ikke plass (stor skrift, langt mappenavn, «uten e-postkopien»), står antallet på linja under.
            // Er mappenavnet for langt også da, heter valget «Denne mappa»
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) { hvorDetSøkes(title); Spacer(minLength: 4); søketall }
                VStack(alignment: .trailing, spacing: 4) {
                    HStack(spacing: 10) { hvorDetSøkes(title); Spacer(minLength: 4) }
                    søketall
                }
                VStack(alignment: .trailing, spacing: 4) {
                    HStack(spacing: 10) { hvorDetSøkes("Denne mappa"); Spacer(minLength: 4) }
                    søketall
                }
            }
            .id(Self.sokefeltID)
            .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
            .listRowSeparator(.hidden)
            .listRowBackground(Theme.background)
        }
    }

    @ViewBuilder private func hvorDetSøkes(_ her: String) -> some View {
        Picker("Søk i", selection: $searchScope) {
            Text(her).tag(SearchScope.current)
            Text("Alle mapper").tag(SearchScope.all)
        }
        .pickerStyle(.segmented)
        .fixedSize()
        // Binders: også ord som bare står inne i vedlegg (Tor 23.12.2026). Står med tekst i Innstillinger → Søk
        Toggle(isOn: $settings.sokIVedlegg) { Label("Søk i vedlegg", systemImage: "paperclip") }
            .toggleStyle(.button)
            .labelStyle(.iconOnly)
            .buttonBorderShape(.capsule)
    }

    @ViewBuilder private var søketall: some View {
        if isSearchActive {
            HStack(spacing: 10) {
                // Tar plass også når den er borte, så linja ikke bytter form når søket er ferdig
                ProgressView().controlSize(.small).opacity(mail.isSearching ? 1 : 0).accessibilityHidden(!mail.isSearching)
                VStack(alignment: .trailing, spacing: 1) {
                    Text(Søkestatus.antall(mail.searchResults.count, flere: mail.flereTreff, søker: mail.isSearching))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)   // aldri ellipse (gk-brev-2-09)
                        .accessibilityLabel(searchStatus)
                    SøkMangler(status: mail.søkestatus, prøvIgjen: søkIgjen).font(.caption)
                }
            }
        }
    }

    private func søkIgjen() { Task { await mail.search(searchText, scope: searchScope, force: true) } }
    private func hentFlere() { Task { await mail.hentFlere() } }

    /// Under det siste treffet når det finnes eldre: hentes av seg selv når den kommer til syne
    @ViewBuilder private func flereRad(_ antall: Int) -> some View {
        if isSearchActive, mail.flereTreff {
            Group {
                if mail.henterFlere || mail.isSearching {
                    ProgressView().accessibilityLabel("Henter flere treff")
                } else {
                    Button("Hent flere", systemImage: "arrow.down", action: hentFlere).font(.subheadline)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .listRowSeparator(.hidden)
            .listRowBackground(Theme.background)
            .id("flere-\(antall)-\(mail.isSearching)")
            .onAppear(perform: hentFlere)
        }
    }

    @ViewBuilder private var oppfolgingRader: some View {
        // Påminn meg hvis ingen svarer: det som har gått ut uten svar (Tor 2.12.2026)
        if !isSearchActive {
            ForEach(oppfolging.due) { o in
                OppfolgingRad(o: o) { compose = o.composeContext }
                    .listRowSeparator(.hidden)
                    .listRowBackground(Theme.background)
            }
        }
    }

    @ViewBuilder private var utboksRader: some View {
        // Utboks: e-post som venter på nett. Trykk = åpne Utboks, sveip = slett.
        // Bare det som trenger deg (feil, uten nett, planlagt) – ikke e-post som sendes helt vanlig akkurat nå.
        // Ellers dukket «Venter på å bli sendt» opp øverst et par sekunder etter Send og arkiver og skjøv
        // lista ned og opp igjen (Tor 4.12.2026).
        ForEach(mail.outbox.filter { $0.id != mail.pendingSend?.entryID && Self.visesIUtboksLinja($0) }) { entry in
            Button {
                showOutbox = true
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "paperplane.circle")
                        .font(.title3)
                        .foregroundStyle(Theme.accent)
                    VStack(alignment: .leading, spacing: 2) {
                        Text((entry.delivered == true ? "Sendt: "
                              : entry.scheduled == true && (entry.sendAfter ?? .distantPast) > Date()
                              ? "" : "Venter på å bli sendt: ") + (entry.subject.isEmpty ? "(uten emne)" : entry.subject))
                            .font(.subheadline.weight(.medium))
                        Text(entry.delivered == true ? "Kopien lagres i Sendt når nettet er tilbake"
                             : entry.lastError.map { "Ikke sendt: \($0)" }
                             // Samme tekst som i Utboks (25.12.2026: sto «så snart det er nett»)
                             ?? (Self.planlagtTekst(entry)
                                 ?? (entry.attempts == 0 ? "Sendes så snart det er nett"
                                 : "Sendes av seg selv når nettet er tilbake · trykk for å se Utboks")))
                            .font(.caption)
                            .foregroundStyle(entry.lastError != nil && entry.delivered != true ? Color.orange : Color.secondary)
                    }
                }
            }
            .buttonStyle(.plain)
            .listRowInsets(EdgeInsets(top: 6, leading: 32, bottom: 6, trailing: 16))
            .listRowSeparator(.hidden)
            .listRowBackground(Theme.background)
            .swipeActions(edge: .trailing) {
                Button(role: .destructive) {
                    // Samme sletting som inne i Utboks, med angreboble – før var e-posten borte for godt (kontroll 22.12.2026)
                    if let a = mail.slettFraUtboksMedAngre(entry.id) { mail.kladdAngre = a }
                } label: {
                    Label("Slett", systemImage: "trash")
                }
            }
        }
    }

    private func datoOverskrift(_ title: String) -> some View {
        Text(title)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Color.secondary)
            .textCase(nil)
            .frame(maxWidth: .infinity, alignment: .leading)
            // Egen bakgrunn bak overskriften som står fast øverst, så radene ikke synes gjennom
            .background { Theme.background.padding(.horizontal, -40).padding(.top, -settings.listeLuft.datoOver).padding(.bottom, -settings.listeLuft.datoUnder) }
            // Litt luft over «I dag» og «I går», så dagene skilles (Tor 22.12.2026 kl. 15:08)
            .listRowInsets(EdgeInsets(top: settings.listeLuft.datoOver, leading: 20, bottom: settings.listeLuft.datoUnder, trailing: 16))
    }

    @ViewBuilder private var feilRader: some View {
        // Rolig linje, ikke rødt banner (Tor 30.11)
        // Kontofeil med «Prøv igjen», tydeligere enn en grå linje (gk-brev-2-08)
        ForEach(errorBanners) { banner in
            HStack(spacing: 8) {
                Label(banner.text, systemImage: "wifi.exclamationmark")
                    .font(.footnote)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                Button(mail.googleUtlopt(banner.id) ? "Logg inn" : "Prøv igjen") {
                    Task {
                        if mail.googleUtlopt(banner.id) { await mail.loggInnGoogle(banner.id) } else { await mail.refresh() }
                    }
                }
                    .font(.footnote.weight(.semibold))
                    .buttonStyle(.borderless)
            }
                .listRowInsets(EdgeInsets(top: 2, leading: 32, bottom: 2, trailing: 16))
                .listRowSeparator(.hidden)
                .listRowBackground(Theme.background)
        }
    }

    private static let sokefeltID = "sokefelt"

    /// «Planlagt: fredag 1. januar 08:00» så lenge tidspunktet ikke er nådd, ellers nil
    static func planlagtTekst(_ e: OutboxEntry) -> String? {
        guard e.scheduled == true, let tid = e.sendAfter, tid > Date() else { return nil }
        return "Planlagt: \(tid.formatted(.dateTime.weekday(.wide).day().month(.wide).hour().minute()))"
    }

    /// Utboks-linja øverst i lista: bare e-post som har feilet, venter på nett eller er planlagt.
    /// (Under en vanlig sending er e-posten også «levert» en liten stund mens kopien lagres i Sendt – den vises ikke.)
    static func visesIUtboksLinja(_ e: OutboxEntry) -> Bool {
        if e.lastError != nil || e.attempts > 0 { return true }
        if e.scheduled == true, let t = e.sendAfter, t > Date() { return true }
        return false
    }

    // MARK: Rad

    @ViewBuilder
    /// Faktura: «→ Fiken» på raden, eller «Sendt til Fiken». Bare med innstillingen «Fiken-knapp i innboksen»
    private func fikenState(_ item: MailItem) -> MessageRow.FikenState {
        guard settings.fikenILista else { return .none }
        _ = mail.fikenSent
        if let sent = Fiken.sentDate(item) { return .sent(sent) }
        if Fiken.looksLikeInvoice(item) { return .available }
        // Regning for en hytte: merket viser hvor den foreslås sendt (Tor 21.12.2026); kortet i e-posten sender
        if let h = Fiken.hytte(item) { return .hytte(h == "granholtet" ? "Granholtet" : h == "lillebu" ? "Lillebu" : h.capitalized) }
        return .none
    }

    /// `sist`: siste rad før neste datooverskrift, uten strek under
    private func messageRow(_ item: MailItem, alle: [MailItem], sist: Bool) -> some View {
        // Usynlig lenke under raden: ingen pil til høyre, som i Mail
        MessageRow(item: item, account: accounts.account(item.accountID),
                   threadCount: alle.count, luft: settings.listeLuft,
                   showAccount: showAccountDots,
                   showRecipient: showsRecipient,
                   snoozedUntil: mail.snoozeDate(for: item),
                   hasSuggestion: mail.suggestion(for: item.id).map { $0.iKalenderen == nil } ?? false,
                   task: tasks.task(for: item),
                   ruleFailure: mail.ruleFailures[item.id],
                   fiken: fikenState(item),
                   onFiken: { Task { await mail.sendToFiken(item) } },
                   fikenSender: mail.senderTilFiken.contains(item.id),
                   vedlegg: MailItem.vedleggNavn(i: alle),
                   // «Ikke spam» på hver rad i Søppelpost (Tor 7.12.2026)
                   // Merkes grønn og blir liggende – lista hopper ikke (Tor 7.12.2026)
                   onIkkeSpam: mail.scope == .folder(.junk) ? {
                       guard !mail.ikkeSpamMerket.contains(item.id) else { return }
                       UINotificationFeedbackGenerator().notificationOccurred(.success)
                       mail.ikkeSpam(item, samtale: members(of: item))
                   } : nil,
                   ikkeSpamMerket: mail.ikkeSpamMerket.contains(item.id),
                   svar: MailStore.svarOppsummering(alle),
                   iSok: isSearchActive, utdrag: isSearchActive ? mail.søkeutdrag[item.id] : nil)
            // Første linje hentes når raden vises, også langt nede i søk og mapper (Tor 5.12.2026)
            .onAppear {
                mail.ensurePreview(item)
                if isSearchActive { mail.ensureUtdrag(item) }
                // Siden gjøres ferdig før du trykker (Tor 23.12.2026)
                if mail.scope != .folder(.drafts) { Apneklar.delt.synlig(item, fraSok: isSearchActive, mail: mail) }
            }
            .onDisappear { mail.dropPreview(item); Apneklar.delt.borte(item) }
            .background {
                if mail.scope != .folder(.drafts) && !deltVisning {
                    NavigationLink(value: item) { EmptyView() }.opacity(0)
                }
            }
            // Delt visning: trykk viser e-posten til høyre
            .simultaneousGesture(TapGesture().onEnded { path = [item] },
                                 including: deltVisning && mail.scope != .folder(.drafts) ? .all : .subviews)
            .accessibilityAddTraits(deltVisning && path.last?.id == item.id ? .isSelected : [])
            // Kladd åpnes i skrivevinduet (gjelder bare i Kladd-mappen)
            .simultaneousGesture(TapGesture().onEnded {
                Task {
                    guard let message = await mail.hentForSkriving(item, feiltekst: "Fikk ikke hentet kladden") else { return }
                    compose = mail.kladdKontekst(item, message)
                }
            }, including: mail.scope == .folder(.drafts) ? .all : .subviews)
        .modifier(DirectSwipe(enabled: settings.directSwipe,
                              left: settings.swipeLeftFirst,
                              right: settings.swipeRightFirst,
                              // Luft til venstre for blå prikk og tekst, som Spark (Tor 30.11)
                              // Tre linjer, luften etter «E-poster på skjermen» i Innstillinger (Tor 22.12.2026 kl. 15:10)
                              insets: EdgeInsets(top: settings.listeLuft.rad, leading: 32, bottom: settings.listeLuft.rad, trailing: 14),
                              leaving: mail.leaving[item.id],
                              perform: { perform($0, on: item) }))
        .swipeActions(edge: .trailing, allowsFullSwipe: settings.swipeLeftFirst != .none) {
            if !settings.directSwipe {
                swipeButton(settings.swipeLeftFirst, item)
                swipeButton(settings.swipeLeftSecond, item)
            }
        }
        .swipeActions(edge: .leading, allowsFullSwipe: settings.swipeRightFirst != .none) {
            if !settings.directSwipe {
                swipeButton(settings.swipeRightFirst, item)
                swipeButton(settings.swipeRightSecond, item)
            }
        }
        .contextMenu {
            MessageActions(item: item, samtale: alle, compose: $compose, moving: $moving, taskCompose: $taskCompose)
        } preview: {
            MessagePeek(item: item)
                .environmentObject(mail)
        }
        .listRowBackground(mail.ikkeSpamMerket.contains(item.id) ? AnyView(Color.green.opacity(0.14))
                           : deltVisning && path.last?.id == item.id
                           ? AnyView(Theme.accent.opacity(0.18)) : AnyView(Theme.background))
        .modifier(TynnStrek(sist: sist))
    }

    // MARK: Velg flere (skisse 9, Tor 12.12.2026)

    /// Kontoen mappelista åpnes for, og alle kontoene de valgte e-postene hører til (i kontolistas rekkefølge)
    /// Mappen «Fra Claude» som ark (Tor 15.12.2026) – egen egenskap så body ikke blir for tung for kompilatoren
    private var fraClaudeArk: some View {
        NavigationStack {
            FraClaudeView { t in
                showFraClaude = false
                Task {
                    guard let message = await mail.hentForSkriving(t.item, feiltekst: "Fikk ikke hentet kladden") else { return }
                    compose = mail.kladdKontekst(t.item, message, claudeRad: t.id, gjoremal: t.rad.gjoremal)
                }
            }
            .navigationTitle("Fra Claude")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Ferdig") { showFraClaude = false }
                }
            }
        }
    }

    private struct ValgtKonto: Identifiable {
        let id: UUID
        let kontoer: [Account]
    }

    /// Raden i velgemodus: sirkel til venstre (fylt når valgt), og trykk velger eller fravelger i stedet for å åpne.
    /// Ingen sveip, meny eller knapper på raden her – handlingene står i søylen.
    private func velgRad(_ item: MailItem, alle: [MailItem], sist: Bool) -> some View {
        let valgt = valgte.contains(item.id)
        return Button {
            if valgt { valgte.remove(item.id) } else { valgte.insert(item.id) }
        } label: {
            HStack(alignment: .center, spacing: 26) {
                Image(systemName: valgt ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(valgt ? Theme.accent : Color.secondary)
                    .frame(width: 26)
                MessageRow(item: item, account: accounts.account(item.accountID),
                           threadCount: alle.count, luft: settings.listeLuft,
                           showAccount: showAccountDots,
                           showRecipient: showsRecipient,
                           snoozedUntil: mail.snoozeDate(for: item),
                           task: tasks.task(for: item),
                           vedlegg: MailItem.vedleggNavn(i: alle),
                           svar: MailStore.svarOppsummering(alle),
                           iSok: isSearchActive, utdrag: isSearchActive ? mail.søkeutdrag[item.id] : nil)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onAppear { mail.ensurePreview(item) }
        .onDisappear { mail.dropPreview(item) }
        .listRowInsets(EdgeInsets(top: settings.listeLuft.rad, leading: 12, bottom: settings.listeLuft.rad, trailing: 14))
        .listRowBackground(valgt ? AnyView(Theme.accent.opacity(0.18)) : AnyView(Theme.background))
        .modifier(TynnStrek(sist: sist))
        .accessibilityAddTraits(valgt ? .isSelected : [])
        .accessibilityHint(valgt ? "Trykk for å fjerne fra valget" : "Trykk for å velge")
    }

    /// Kontoene de valgte e-postene hører til, i samme rekkefølge som kontolista
    private var valgteKontoer: [Account] {
        let ider = Set(valgteEposter.map(\.accountID))
        return accounts.accounts.filter { ider.contains($0.id) }
    }

    /// Antall valgte rader per konto, til knappene i valgboksen når mappa mangler i en konto
    private var valgtePerKonto: [UUID: Int] {
        var antall: [UUID: Int] = [:]
        for rad in valgteRader.rader { antall[rad.accountID, default: 0] += 1 }
        return antall
    }

    private func avsluttVelg() {
        velger = false
        valgte = []
    }

    /// Radene som er valgt og fortsatt står i lista, og alle e-postene de står for (hele samtalen, som ved sveip)
    private var valgteRader: (rader: [MailItem], eposter: [MailItem]) {
        let samtaler = threaded
        let rader = samtaler.rows.filter { valgte.contains($0.id) }
        return (rader, rader.flatMap { samtaler.members[$0.id] ?? [$0] })
    }

    private var valgteEposter: [MailItem] { valgteRader.eposter }

    /// Arkiver, slett eller merk lest for alle de valgte, med de samme funksjonene som sveip bruker.
    /// Arkiver og slett havner i ÉN angre-boble («3 arkivert · Angre») som angrer alle.
    private func utforValgte(_ handling: SwipeAction) {
        let (rader, eposter) = valgteRader
        guard !rader.isEmpty else { return }
        withAnimation(reduceMotion ? nil : .snappy) { avsluttVelg() }
        Task {
            switch handling {
            case .archive:
                for m in eposter { await mail.archive(m) }
                if rader.count > 1 { mail.navngiAngreBoble("\(rader.count) arkivert") }
            case .trash:
                for m in eposter { await mail.trash(m) }
                if rader.count > 1 { mail.navngiAngreBoble("\(rader.count) slettet") }
            case .toggleRead:
                for m in eposter where !m.isSeen { await mail.markSeen(m) }
            default:
                break
            }
        }
    }

    /// Flytt de valgte i én konto til mappa som ble valgt. E-post fra andre kontoer står igjen som valgt.
    private func flyttValgte(i konto: UUID, til mappe: String) {
        let (rader, eposter) = valgteRader
        let flyttes = eposter.filter { $0.accountID == konto }
        guard !flyttes.isEmpty else { return }
        let antall = rader.filter { $0.accountID == konto }.count
        let igjen = Set(rader.filter { $0.accountID != konto }.map(\.id))
        withAnimation(reduceMotion ? nil : .snappy) {
            valgte = igjen
            if igjen.isEmpty { velger = false }
        }
        Task {
            for m in flyttes { await mail.move(m, to: mappe) }
            if antall > 1 {
                mail.navngiAngreBoble("\(antall) flyttet til \(mappe.split(separator: "/").last.map(String.init) ?? "mappe")")
            }
        }
    }

    /// Flytt de valgte fra flere kontoer i ett trykk: hver e-post til mappa i sin egen konto (Tor 12.12.2026).
    /// `mapper` er mappenavnet per konto, `navn` det som står i angre-boblen («3 flyttet til Arkiv»).
    private func flyttValgte(til mapper: [UUID: String], navn: String) {
        let (rader, eposter) = valgteRader
        let flyttes = eposter.filter { mapper[$0.accountID] != nil }
        guard !flyttes.isEmpty else { return }
        let antall = rader.filter { mapper[$0.accountID] != nil }.count
        let igjen = Set(rader.filter { mapper[$0.accountID] == nil }.map(\.id))
        withAnimation(reduceMotion ? nil : .snappy) {
            valgte = igjen
            if igjen.isEmpty { velger = false }
        }
        Task {
            for m in flyttes {
                if let mappe = mapper[m.accountID] { await mail.move(m, to: mappe) }
            }
            if antall > 1 { mail.navngiAngreBoble("\(antall) flyttet til \(navn)") }
        }
    }

    /// Mappa mangler i noen av kontoene, og Tor valgte «Opprett mappa … og flytt alle» (12.12.2026):
    /// opprett den i kontoene som mangler den, og flytt så alle valgte, hver til mappa i sin egen konto.
    /// Feiler opprettingen i en konto, vises feilen fra serveren med kontonavnet (lagres i Feillogg via
    /// `actionError`), og e-postene i den kontoen blir liggende og står fortsatt som valgt.
    private func opprettOgFlyttValgte(finnes: [UUID: String], opprettes: [(konto: Account, mappe: String)], navn: String) {
        Task {
            var mapper = finnes
            var feil: [String] = []
            for ny in opprettes {
                do {
                    try await mail.opprettMappe(ny.mappe, i: ny.konto.id)
                    mapper[ny.konto.id] = ny.mappe
                } catch {
                    feil.append("Fikk ikke opprettet mappa «\(navn)» i \(ny.konto.label): \(MailStore.describe(error))")
                }
            }
            if !feil.isEmpty { mail.actionError = feil.joined(separator: "\n") }
            flyttValgte(til: mapper, navn: navn)
        }
    }

    // MARK: Søk

    private var isSearchActive: Bool {
        !searchText.trimmingCharacters(in: .whitespaces).isEmpty
    }

    private var listItems: [MailItem] { threaded.rows }

    /// Én rad per samtale (Innstillinger → Samle samtaler). Ikke i Kladd og Utsatt.
    private var threaded: (rows: [MailItem], members: [String: [MailItem]]) {
        var list = isSearchActive ? mail.searchResults : mail.visibleItems
        // E-post en ny regel holder på å arkivere, vises ikke
        if !mail.hiddenByRule.isEmpty { list = list.filter { !mail.hiddenByRule.contains($0.id) } }
        guard settings.groupThreads, mail.scope != .snoozed, mail.scope != .folder(.drafts) else { return (list, [:]) }
        return threadCache.collapse(list)
    }
    /// Samtalene regnes ut én gang per endring i lista, ikke for hver rad
    @State private var threadCache = ThreadCache()

    /// Alle e-postene raden står for (hele samtalen), til sveip og handlinger
    private func members(of item: MailItem) -> [MailItem] {
        threaded.members[item.id] ?? [item]
    }

    private var isFolderScopeForSearch: Bool {
        if case .folder = mail.scope { return true }
        if case .egenMappe = mail.scope { return true }
        return false
    }

    private var searchStatus: String {
        Søkestatus.lang(mail.searchResults.count, flere: mail.flereTreff, søker: mail.isSearching,
                        sted: Søkestatus.sted(alle: searchScope == .all, iMappe: isFolderScopeForSearch, tittel: title))
    }

    /// Kontakter, nylige søk og «eksakt frase»/«i emnet» (som Spark). Hva som står der, bestemmes i `Søkeforslag`, felles med Mac
    @ViewBuilder
    private var searchSuggestionRows: some View {
        ForEach(Søkeforslag.grupper(searchText, nylige: mail.recentSearches, personer: { mail.contactSuggestions(for: $0) })) { gruppe in
            Section(gruppe.tittel) {
                ForEach(gruppe.rader) { rad in forslagsrad(rad) }
                if gruppe.kanTømmes {
                    Button("Tøm nylige søk", role: .destructive) { mail.clearRecentSearches() }
                        .font(.footnote)
                        .listRowBackground(Theme.background)
                }
            }
        }
    }

    @ViewBuilder
    private func forslagsrad(_ rad: Søkeforslag.Rad) -> some View {
        switch rad.slag {
        case .person(let navn, let adresse):
            HStack(spacing: 12) {
                Avatar(name: navn, key: adresse, size: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(navn).foregroundStyle(.primary)
                    Text(adresse).font(.caption).foregroundStyle(.secondary)
                }
            }
            .suggestionTap { velg(rad) }
        case .nylig:
            Label(rad.tittel, systemImage: rad.ikon)
                .suggestionTap { velg(rad) }
                // Fjern ett av dem (S14)
                .swipeActions(edge: .trailing) {
                    Button("Fjern", systemImage: "minus.circle", role: .destructive) { mail.forgetSearch(rad.lagret) }
                }
        case .snever:
            Label(rad.tittel, systemImage: rad.ikon).suggestionTap { velg(rad) }
        }
    }

    private func velg(_ rad: Søkeforslag.Rad) {
        Søkeforslag.valgt(rad)
        complete(rad.tekst)
    }

    /// Fyller inn et forslag og søker (som et trykk på et søkeforslag i Mail)
    /// Tastaturet legges alltid ned: oftest vil Tor bare se alle e-poster fra personen.
    /// Vil han snevre inn, trykker han i feltet igjen og skriver videre etter boblen (Tor 12.12.2026).
    private func complete(_ text: String) {
        searchText = text
        visForslag = false
        searchFocused = false
        mail.rememberSearch(text.trimmingCharacters(in: .whitespaces))
    }

    /// Selve søkefeltet: egen linje i full bredde mens du søker
    private var searchField: some View {
        SearchTextField(text: $searchText, isFocused: $searchFocused, prompt: "Søk i \(title.lowercased())") {
            visForslag = false
            searchFocused = false
            mail.rememberSearch(searchText)
            Task { await mail.search(searchText, scope: searchScope, force: true) }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 36)
    }

    /// «Søk»-feltet i topplinjen: trykk, så kommer søkefeltet på egen linje med tastaturet oppe
    private var searchOpener: some View {
        Button {
            searchFocused = true
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                Text("Søk").lineLimit(1)
                Spacer(minLength: 0)
            }
            .foregroundStyle(.secondary)
            .padding(.horizontal, 10)
            .frame(width: searchFieldWidth, height: 36)
            .background(Color(.tertiarySystemFill), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Søk i \(title.lowercased())")
    }

    /// Plassen som er igjen til høyre for «Innboks ⌄» i topplinjen
    private var searchFieldWidth: CGFloat {
        let screen = listeBredde > 0 ? listeBredde : 400
        let titleWidth = CGFloat(title.count) * 11 + 30
        return max(110, min(260, screen - 44 - titleWidth - 110))
    }

    // MARK: Sveip

    private func perform(_ action: SwipeAction, on item: MailItem) {
        // Sveip på en samtale gjelder hele samtalen (som i Mail)
        let all = members(of: item)
        switch action {
        case .none: break
        case .archive: Task { for m in all { await mail.archive(m) } }
        case .trash: Task { for m in all { await mail.trash(m) } }
        case .toggleRead:
            let makeSeen = !item.isSeen
            Task { for m in all where m.isSeen != makeSeen { await mail.toggleSeen(m) } }
        case .flag:
            // Raden for en samtale viser «festet» når en hvilken som helst e-post i den er festet –
            // løsne må derfor ta de som faktisk er festet, ikke bare den nyeste
            if item.isFlagged {
                Task { for m in all where m.isFlagged { await mail.toggleFlag(m) } }
            } else {
                Task { await mail.toggleFlag(all.first { $0.id == item.id } ?? item) }
            }
        case .move: moving = item
        case .task: taskCompose = TaskComposeRequest(item: item, suggestion: tasks.suggestion(for: item))
        case .snooze:
            if mail.snoozeDate(for: item) != nil { mail.unsnooze(item) } else { snoozing = item }
        }
    }

    @ViewBuilder
    private func swipeButton(_ action: SwipeAction, _ item: MailItem) -> some View {
        switch action {
        case .none:
            EmptyView()
        case .archive:
            Button { perform(.archive, on: item) } label: {
                Label("Arkiver", systemImage: "archivebox.fill")
            }.tint(Theme.archive)
        case .trash:
            Button { perform(.trash, on: item) } label: {
                Label("Slett", systemImage: "trash.fill")
            }.tint(.red)
        case .toggleRead:
            Button { perform(.toggleRead, on: item) } label: {
                Label(item.isSeen ? "Ulest" : "Lest",
                      systemImage: item.isSeen ? "envelope.badge.fill" : "envelope.open.fill")
            }.tint(Theme.accent)
        case .flag:
            Button { perform(.flag, on: item) } label: {
                Label(item.isFlagged ? "Løsne" : "Fest",
                      systemImage: item.isFlagged ? "pin.slash.fill" : "pin.fill")
            }.tint(Theme.flag)
        case .move:
            Button { moving = item } label: {
                Label("Flytt", systemImage: "folder.fill")
            }.tint(.indigo)
        case .snooze:
            Button { perform(.snooze, on: item) } label: {
                Label("Utsett", systemImage: "clock.fill")
            }.tint(.purple)
        case .task:
            Button { taskCompose = TaskComposeRequest(item: item, suggestion: tasks.suggestion(for: item)) } label: {
                Label("Gjøremål", systemImage: "checklist")
            }.tint(.teal)
        }
    }

    // MARK: Oppdatering og varsler

    private func refresh() async {
        Task { await neste.oppdater(tving: true) }
        await mail.refresh()
        await tasks.refresh(for: mail.items, threads: await mail.loadGmailThreads(for: mail.items))
        await tasks.autoSuggest(items: mail.items, accounts: accounts) { mail.cachedText(for: $0) }
        NotificationManager.shared.updateBadge(unread: mail.items.filter { !$0.isSeen }.count,
                                               enabled: settings.badgeUnread)
    }

    /// Trykk på et e-postvarsel: gå rett til den e-posten (Tor 4.12.2026).
    /// E-posten som sto åpen fra før, lukkes med en gang, så du aldri ser en gammel e-post først.
    private func openFromNotification() async {
        guard let id = notifications.openItemID else { return }
        let messageID = notifications.openMessageID
        showCalendar = false
        path = []
        let item = await mail.finnFraVarsel(itemID: id, messageID: messageID)
        // Et nyere varseltrykk har tatt over: la det bestemme hva som vises
        guard !Task.isCancelled, notifications.openItemID == id else { return }
        if let item {
            await Apneklar.delt.klargjørFør(item, mail: mail)
            guard !Task.isCancelled, notifications.openItemID == id else { return }
            path = [item]
            varselÅpnet = Date()
        }
        notifications.openItemID = nil
        notifications.openMessageID = nil
    }

    // MARK: Kalendersett

    private var calendarSetMenu: some View {
        Button { showCalendars = true } label: {
            Image(systemName: "square.stack.3d.up")
        }
        .accessibilityLabel("Kalendersett: \(calendar.activeSetName)")
    }

    // MARK: Postkasser

    private var showAccountDots: Bool {
        if case .account = mail.scope { return false }
        return mail.accountFilter == nil && accounts.active.count > 1
    }

    /// ☰-menyen: alle mappene (Innboks, Sendt, Kladd …), og «Konto» nederst
    /// (Tor 7.12.2026: innboksvelgeren gjorde ingenting når man sto i Sendt).
    private var accountMenu: some View {
        Menu {
            Section {
                mappeValg(.all, "Innboks", "tray")
                mappeValg(.flagged, "Festet", "pin")
                mappeValg(.vip, "VIP", "star")
                mappeValg(.snoozed, "Utsatt", "clock")
                Button { visVenter = true } label: {
                    Label("Venter på svar (\(oppfolging.all.count))", systemImage: "bell")
                }
            }
            // Innstillinger rett under Innboks-gruppa, så den synes uten å rulle;
            // «Ulest» er fjernet fra menyen (Tor 7.12.2026)
            Section {
                Button { showSettings = true } label: { Label("Innstillinger", systemImage: "gearshape") }
            }
            Section {
                ForEach([SpecialFolder.drafts, .sent, .archive, .junk, .trash], id: \.self) { folder in
                    mappeValg(.folder(folder), folder.title, folder.icon)
                }
                Button { showOutbox = true } label: {
                    let waiting = mail.outbox.filter { $0.delivered != true }.count
                    Label(waiting > 0 ? "Utboks (\(waiting))" : "Utboks", systemImage: "tray.and.arrow.up")
                }
                if !claudeUtkast.treff.isEmpty {
                    Button { showFraClaude = true } label: {
                        Label("Fra Claude (\(claudeUtkast.treff.count))", systemImage: "sparkles")
                    }
                }
            }
            kontoMeny
            if !settings.filters.isEmpty {
                Section("Filtre") {
                    ForEach(settings.filters) { f in
                        scopeButton(.filter(f.id), f.name, f.icon)
                    }
                }
            }
            if accounts.accounts.contains(where: \.isPaused) {
                Section("Pauset") {
                    ForEach(accounts.accounts.filter(\.isPaused)) { acc in
                        Text(acc.label)
                    }
                }
            }
        } label: {
            Image(systemName: "line.3.horizontal")
        }
        .accessibilityLabel("Velg mappe")
    }

    /// Én mappe i ☰-menyen. Trykk går rett til felles mappe (alle kontoer); kontoen velges
    /// i «Konto»-raden nederst (Tor 7.12.2026: Apples meny kan ikke ha egen pil på raden).
    private func mappeValg(_ scope: MailboxScope, _ name: String, _ icon: String) -> some View {
        Button {
            mail.accountFilter = nil
            mail.scope = scope
            path = []
        } label: {
            Label(mappeTittel(scope, name, konto: nil),
                  systemImage: mail.scope == scope ? "checkmark" : icon)
        }
    }

    /// «Konto: Alle ›» nederst i ☰-menyen: bytter konto og blir stående i samme mappe.
    @ViewBuilder
    private var kontoMeny: some View {
        if accounts.active.count > 1 {
            Section {
                Menu {
                    kontoValg(nil, "Alle kontoer", "tray.2")
                    ForEach(accounts.active) { acc in
                        kontoValg(acc.id, acc.label, "person.crop.circle")
                    }
                } label: {
                    let navn = mail.accountFilter.flatMap { accounts.account($0)?.label } ?? "Alle"
                    Label("Konto: \(navn)", systemImage: "person.crop.circle")
                }
            }
        }
    }

    private func kontoValg(_ konto: UUID?, _ name: String, _ icon: String) -> some View {
        Button {
            mail.accountFilter = konto
            path = []
        } label: {
            Label(name, systemImage: mail.accountFilter == konto ? "checkmark" : icon)
        }
    }

    /// Navnet med antall uleste (antall utsatte for Utsatt). Mappene på serveren har ikke tall.
    private func mappeTittel(_ scope: MailboxScope, _ name: String, konto: UUID?) -> String {
        let count: Int
        switch scope {
        // Husket til neste endring – menyen bygges ved hver tegning av innboksen (yt-brev-15)
        case .all: count = mail.tallUlesteInnboks(konto)
        case .unread, .flagged, .snoozed, .vip:
            count = mail.tall(i: scope, konto: konto, bareUleste: scope != .snoozed)
        default: count = 0
        }
        // Utsatt viser alltid antallet, også 0 (Tor 17.12.2026)
        return count > 0 || scope == .snoozed ? "\(name) (\(count))" : name
    }

    /// «Innboks ⌄»: Innboks, Ulest, Festet, Utsatt, Kladd, Sendt …
    private var folderMenu: some View {
        Menu {
            mailboxMenu
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 4) {
                    // Lange navn (filter, mappe, konto) over to linjer: på én linje flyttet systemet tittelen og
                    // søkefeltet inn i «…» (25.12.2026)
                    if title.count > 16 {
                        // Navnet brytes i full lengde i stedet for å kuttes; svært lange navn får mindre skrift (etter-brev-03)
                        Text(title).font((title.count > 32 ? Font.caption2 : .footnote).weight(.bold))
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(width: 170, alignment: .leading)
                            .dynamicTypeSize(...(title.count > 32 ? DynamicTypeSize.large : .xLarge))
                    } else {
                        Text(title).font(.title3.weight(.bold))
                    }
                    Image(systemName: "chevron.down").font(.footnote.weight(.semibold)).foregroundStyle(Color.secondary)
                }
                if let id = mail.accountFilter, let acc = accounts.account(id) {
                    Text(acc.label).font(.caption).foregroundStyle(Color.secondary)
                }
                // Mens du søker: hvor det søkes, også langt nede i treffene (Tor 23.12.2026)
                if soker {
                    Text(searchScope == .all ? "Søker i alle mapper" : isFolderScopeForSearch ? "Søker her" : "Søker her og i arkivet")
                        .font(.caption).foregroundStyle(Color.secondary)
                } else if let s = poeng.status {
                    // Poengene i dag og dagsmålet, under tittelen (ingen egen linje)
                    HStack(spacing: 4) {
                        Text("\(s.poeng) p i dag").foregroundStyle(.green).fontWeight(.semibold)
                        Text("· \(s.lukket)/\(s.dagsmal)").foregroundStyle(Color.secondary)
                        if let g = poeng.gevinst {
                            Text("+\(g.poeng)").foregroundStyle(.green).fontWeight(.heavy)
                                .transition(.scale(scale: 0.4).combined(with: .opacity))
                        }
                    }
                    .font(.caption)
                    .monospacedDigit()
                    .contentTransition(.numericText())
                }
            }
            .foregroundStyle(.primary)
            .fixedSize()
        }
        .accessibilityLabel("Postkasse: \(title)")
    }

    private var title: String {
        switch mail.scope {
        case .all: return "Innboks"
        case .unread: return "Ulest"
        case .flagged: return "Festet"
        case .snoozed: return "Utsatt"
        case .account(let id): return accounts.account(id)?.label ?? "Innboks"
        case .filter(let id): return settings.filter(id)?.name ?? "Filter"
        case .folder(let folder): return folder.title
        case .vip: return "VIP"
        case .egenMappe(_, let navn): return navn.split(separator: "/").last.map(String.init) ?? navn
        }
    }

    private var emptyTitle: String {
        switch mail.scope {
        case .all: return "Innboksen er tom"
        case .flagged: return "Ingen festede e-poster"
        case .vip: return "Ingen e-post fra VIP"
        case .snoozed: return "Ingen utsatte e-poster"
        default: return "Ingen e-post her"
        }
    }

    private var isFolderScope: Bool {
        if case .folder = mail.scope { return true }
        return false
    }

    private var showsRecipient: Bool {
        if case .folder(let folder) = mail.scope { return folder.showsRecipient }
        return false
    }

    /// Menyen bak tittelen
    @ViewBuilder
    private var mailboxMenu: some View {
        // Velg flere e-poster (skisse 9, Tor 12.12.2026). Ikke i Kladd, der et trykk åpner skrivevinduet.
        if mail.scope != .folder(.drafts) {
            Section {
                Button {
                    withAnimation(reduceMotion ? nil : .snappy) {
                        if velger { avsluttVelg() } else { velger = true }
                    }
                } label: {
                    Label(velger ? "Ferdig med å velge" : "Velg", systemImage: velger ? "checkmark" : "checkmark.circle")
                }
            }
        }
        Section {
            scopeButton(.all, "Innboks", "tray")
            scopeButton(.flagged, "Festet", "pin")
            scopeButton(.vip, "VIP", "star")
            scopeButton(.snoozed, "Utsatt", "clock")
        }
        Section {
            ForEach([SpecialFolder.drafts, .sent, .archive, .junk, .trash], id: \.self) { folder in
                scopeButton(.folder(folder), folder.title, folder.icon)
            }
            // Utboks: det som venter på å bli sendt (Tor 1.12.2026)
            Button { showOutbox = true } label: {
                let waiting = mail.outbox.filter { $0.delivered != true }.count
                Label(waiting > 0 ? "Utboks (\(waiting))" : "Utboks", systemImage: "tray.and.arrow.up")
            }
            if !claudeUtkast.treff.isEmpty {
                Button { showFraClaude = true } label: {
                    Label("Fra Claude (\(claudeUtkast.treff.count))", systemImage: "sparkles")
                }
            }
        }
        if !settings.filters.isEmpty {
            Section("Filtre") {
                ForEach(settings.filters) { f in
                    scopeButton(.filter(f.id), f.name, f.icon)
                }
            }
        }
    }

    private func scopeButton(_ scope: MailboxScope, _ title: String, _ icon: String) -> some View {
        let count: Int = {
            if case .folder = scope { return 0 }
            // Husket til neste endring (yt-brev-15)
            return mail.tallValgt(i: scope, bareUleste: scope != .snoozed)
        }()
        return Button {
            mail.scope = scope
            path = []
        } label: {
            Label(count > 0 || scope == .snoozed ? "\(title) (\(count))" : title,
                  systemImage: mail.scope == scope ? "checkmark" : icon)
        }
    }

    private struct Banner: Identifiable {
        let id: UUID
        let text: String
    }

    private var errorBanners: [Banner] {
        mail.accountErrors
            .filter { id, _ in
                if case .account(let shown) = mail.scope { return id == shown }
                return true
            }
            .map { Banner(id: $0.key, text: "\(accounts.account($0.key)?.label ?? "Konto"): \($0.value)") }
            .sorted { $0.text < $1.text }
    }
}

/// Handlingene i menyen ved langt trykk (og i lesevisningen)
struct MessageActions: View {
    let item: MailItem
    /// E-postene raden står for. Lest, Fest, Arkiver og Slett gjelder hele samtalen, som sveip og som på Mac: før traff
    /// de bare den nyeste, så raden ble stående som ulest, festet eller i innboksen (kontroll 22.12.2026)
    var samtale: [MailItem] = []
    private var alle: [MailItem] { samtale.isEmpty ? [item] : samtale }
    @Binding var compose: ComposeContext?
    @Binding var moving: MailItem?
    @Binding var taskCompose: TaskComposeRequest?
    @EnvironmentObject var mail: MailStore
    @EnvironmentObject var tasks: TaskStore
    @EnvironmentObject var settings: SettingsStore

    var body: some View {
        Button {
            Task {
                guard let message = await mail.hentForSkriving(item, feiltekst: "Fikk ikke hentet e-posten") else { return }
                compose = .reply(item, message, all: false)
            }
        } label: { Label("Svar", systemImage: "arrowshape.turn.up.left") }
        Button {
            Task {
                guard let message = await mail.hentForSkriving(item, feiltekst: "Fikk ikke hentet e-posten") else { return }
                compose = .forward(item, message)
            }
        } label: { Label("Videresend", systemImage: "arrow.right") }
        Divider()
        Button { Task { for m in alle where m.isSeen == item.isSeen { await mail.toggleSeen(m) } } } label: {
            Label(item.isSeen ? "Merk som ulest" : "Merk som lest",
                  systemImage: item.isSeen ? "envelope.badge" : "envelope.open")
        }
        Button {
            Task {
                if item.isFlagged { for m in alle where m.isFlagged { await mail.toggleFlag(m) } }
                else { await mail.toggleFlag(alle.first { $0.id == item.id } ?? item) }
            }
        } label: {
            Label(item.isFlagged ? "Løsne" : "Fest", systemImage: item.isFlagged ? "pin.slash" : "pin")
        }
        FlaggfargeMeny(item: item)   // samme farge som i Apple Mail (Tor 6.12.2026)
        Button { taskCompose = TaskComposeRequest(item: item, suggestion: tasks.suggestion(for: item)) } label: {
            Label(tasks.task(for: item) == nil ? "Lag gjøremål" : "Lag nytt gjøremål", systemImage: "checklist")
        }
        Menu {
            SnoozeMenuItems(item: item)
        } label: {
            Label(mail.snoozeDate(for: item) == nil ? "Utsett" : "Utsatt", systemImage: "clock")
        }
        VipDempValg(item: item, samtale: alle)
        if Fiken.sentDate(item) == nil && item.hasAttachments {
            Button { Task { await mail.sendToFiken(item) } } label: { Label("Send til Fiken", systemImage: "doc.text") }
        }
        Button { moving = item } label: { Label("Flytt til", systemImage: "folder") }
        Button { Task { for m in alle { await mail.archive(m) } } } label: { Label("Arkiver", systemImage: "archivebox") }
        Button(role: .destructive) { Task { for m in alle { await mail.trash(m) } } } label: { Label("Slett", systemImage: "trash") }
    }
}

/// «Legg til VIP» og «Demp samtalen», i menyen ved langt trykk og i leseren (skisse 3A, Tor 25.12.2026).
/// Samme ord og symboler som høyreklikkmenyen på Mac. Angre i boblen nederst.
struct VipDempValg: View {
    let item: MailItem
    /// E-postene i samtalen: dempingen gjelder alle
    let samtale: [MailItem]
    @EnvironmentObject var mail: MailStore
    /// Teksten på valgene følger med etter trykket
    @ObservedObject private var vipDemp = VipDemp.shared

    var body: some View {
        let vip = vipDemp.erVip(item)
        let dempet = samtale.contains(where: vipDemp.erDempet)
        if !item.senderAddress.isEmpty {
            Button {
                VipDemp.shared.byttVip(item)
                mail.kladdAngre = Angring(tekst: vip ? "\(item.senderName) er fjernet fra VIP" : "\(item.senderName) er lagt til VIP",
                                          fjernet: [], tilbake: { VipDemp.shared.byttVip(item) })
            } label: {
                Label(vip ? "Fjern \(item.senderName) fra VIP" : "Legg \(item.senderName) til VIP",
                      systemImage: vip ? "star.slash" : "star")
            }
        }
        Button {
            VipDemp.shared.byttDemp(samtale)
            mail.kladdAngre = Angring(tekst: dempet ? "Demping opphevet" : "Samtalen er dempet",
                                      fjernet: [], tilbake: { VipDemp.shared.byttDemp(samtale) })
        } label: {
            Label(dempet ? "Opphev demping" : "Demp samtalen", systemImage: dempet ? "bell" : "bell.slash")
        }
    }
}

/// Tittevisning ved langt trykk. Merker aldri e-posten som lest.
struct MessagePeek: View {
    let item: MailItem
    @EnvironmentObject var mail: MailStore
    @State private var text: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Avatar(name: item.senderName, key: item.senderAddress, size: 34)
                VStack(alignment: .leading) {
                    Text(item.senderName).font(.headline).fixedSize(horizontal: false, vertical: true)
                    Text(DateText.list(item.date)).font(.caption).foregroundStyle(.secondary)
                }
            }
            Text(item.subject).font(.subheadline.weight(.semibold))
            Divider()
            if let text {
                Text(text).font(.callout).frame(maxWidth: .infinity, alignment: .leading)
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
            Spacer(minLength: 0)
        }
        .padding()
        .frame(width: 360, height: 460, alignment: .topLeading)
        .task {
            text = await mail.plainText(for: item) ?? item.preview ?? ""
        }
    }
}

/// Velg mappe å flytte til
struct FolderPicker: View {
    /// Valgt e-post fra flere kontoer (Tor 12.12.2026): mappene som finnes i alle kontoene står øverst, og
    /// `felles` får mappenavnet per konto, så hver e-post flyttes til mappa i sin egen konto. Under står
    /// mappene som ikke finnes i alle kontoene. Velges en av dem, spør en valgboks om mappa skal opprettes
    /// der den mangler (`opprett`: mappene som finnes, og kontoene den skal opprettes i med navnet den får),
    /// eller om bare e-posten i kontoene som har mappa skal flyttes (`felles` med færre kontoer).
    struct FlereKontoer {
        let kontoer: [Account]
        /// Antall valgte rader per konto, til tallene i knappene
        let antall: [UUID: Int]
        let felles: ([UUID: String], String) -> Void
        let opprett: ([UUID: String], [(konto: Account, mappe: String)], String) -> Void
    }

    let accountID: UUID
    var flere: FlereKontoer? = nil
    /// Mappa e-posten ligger i nå – «Innboks» vises ikke når den alt ligger der
    var fraMappe: String? = nil
    let onPick: (String) -> Void
    @EnvironmentObject var mail: MailStore
    @Environment(\.dismiss) private var dismiss
    @State private var folders: [String]?
    @State private var search = ""
    /// Mappene per konto når det er valgt e-post fra flere kontoer
    @State private var kontoMapper: [KontoMapper]?
    /// En konto svarte ikke: feilmeldingen fra serveren
    @State private var feil: String?
    /// Mappa som ble valgt, men som ikke finnes i alle kontoene: valgboksen spør hva som skal skje
    @State private var mangler: FellesMappe?

    /// Mappene i én konto, med nøkkelen de sammenlignes på
    private struct KontoMapper {
        let konto: Account
        let mapper: [Mappe]
    }

    /// Mappenavnet på serveren, og nøkkelen: rollen («rolle:archive») der mappa har en, ellers navnet («navn:prosjekt»)
    private struct Mappe {
        let navn: String
        let nokkel: String
    }

    /// En mappe på tvers av kontoene: navnet som vises, og mappenavnet i hver konto som har den.
    /// `mangler` er kontoene som ikke har den, med navnet mappa får der hvis den opprettes
    /// (tom liste: mappa finnes i alle kontoene).
    private struct FellesMappe: Identifiable {
        let id: String
        let tittel: String
        let ikon: String
        let mapper: [UUID: String]
        var mangler: [(konto: Account, mappe: String)] = []
        /// Kontoene som har mappa, til den grå linja under navnet
        var finnesI: String = ""
        /// Spesialmapper (arkiv, papirkurv …) opprettes ikke – serveren bestemmer dem
        var kanOpprettes = true
    }

    /// Søket treffer «Innboks» (eller er tomt)
    private var visInnboks: Bool {
        search.isEmpty || "innboks inbox".localizedCaseInsensitiveContains(search)
    }

    var body: some View {
        NavigationStack {
            List {
                if let flere {
                    flereRader(flere)
                } else if let folders {
                    // Innboks øverst (Tor 21.12.2026: «hvordan flytter jeg til Innboks?») – serveren
                    // lister den ikke blant mappene
                    if fraMappe?.uppercased() != "INBOX", visInnboks {
                        Button {
                            onPick("INBOX")
                            dismiss()
                        } label: {
                            Label("Innboks", systemImage: "tray")
                        }
                    }
                    ForEach(folders.filter { search.isEmpty || $0.localizedCaseInsensitiveContains(search) }, id: \.self) { f in
                        Button {
                            onPick(f)
                            dismiss()
                        } label: {
                            Label(f, systemImage: "folder")
                        }
                    }
                } else {
                    ProgressView()
                }
            }
            .searchable(text: $search, prompt: "Søk etter mappe")
            // Mappa finnes ikke i alle kontoene (Tor 12.12.2026): knappene sier hele handlingen
            .confirmationDialog("", isPresented: Binding(get: { mangler != nil }, set: { if !$0 { mangler = nil } }),
                                titleVisibility: .hidden, presenting: mangler) { mappe in
                if let flere {
                    let alle = flere.kontoer.reduce(0) { $0 + (flere.antall[$1.id] ?? 0) }
                    let harMappa = flere.kontoer.reduce(0) { $0 + (mappe.mapper[$1.id] == nil ? 0 : (flere.antall[$1.id] ?? 0)) }
                    if mappe.kanOpprettes {
                        Button(mappe.mangler.count == 1
                               ? "Opprett mappa i \(mappe.mangler[0].konto.label) og flytt alle \(alle)"
                               : "Opprett mappa i \(mappe.mangler.count) kontoer og flytt alle \(alle)") {
                            flere.opprett(mappe.mapper, mappe.mangler, mappe.tittel)
                            dismiss()
                        }
                    }
                    Button(harMappa == 1 ? "Flytt bare den ene som har mappa" : "Flytt bare de \(harMappa) som har mappa") {
                        flere.felles(mappe.mapper, mappe.tittel)
                        dismiss()
                    }
                }
                Button("Avbryt", role: .cancel) {}
            } message: { mappe in
                Text("Mappa «\(mappe.tittel)» finnes ikke i \(Self.ramsOpp(mappe.mangler.map { $0.konto.label })).")
            }
            .navigationTitle("Flytt til")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Avbryt") { dismiss() } }
            }
            .task {
                if let flere {
                    await hentFlere(flere.kontoer)
                } else {
                    folders = await mail.folders(for: accountID)
                }
            }
        }
    }

    // MARK: Flere kontoer

    @ViewBuilder
    private func flereRader(_ flere: FlereKontoer) -> some View {
        if let feil {
            Section {
                Text(feil)
                    .textSelection(.enabled)
                Button {
                    self.feil = nil
                    Task { await hentFlere(flere.kontoer) }
                } label: {
                    Label("Prøv igjen", systemImage: "arrow.clockwise")
                }
            }
        } else if let kontoMapper {
            let alle = Self.felles(kontoMapper)
            let synlige = alle.filter { $0.mangler.isEmpty && (search.isEmpty || $0.tittel.localizedCaseInsensitiveContains(search)) }
            let delvise = alle.filter { !$0.mangler.isEmpty && (search.isEmpty || $0.tittel.localizedCaseInsensitiveContains(search)) }
            if visInnboks {
                Section {
                    Button {
                        flere.felles(Dictionary(uniqueKeysWithValues: flere.kontoer.map { ($0.id, "INBOX") }), "Innboks")
                        dismiss()
                    } label: {
                        Label("Innboks", systemImage: "tray")
                    }
                }
            }
            if !synlige.isEmpty {
                Section("Alle kontoene") {
                    ForEach(synlige) { mappe in
                        Button {
                            flere.felles(mappe.mapper, mappe.tittel)
                            dismiss()
                        } label: {
                            Label(mappe.tittel, systemImage: mappe.ikon)
                        }
                    }
                }
            }
            // Mapper som mangler i minst én konto: én rad per mappe, med kontoene som har den i grått under.
            // Trykk åpner valgboksen (opprett der den mangler, eller flytt bare de som har mappa).
            if !delvise.isEmpty {
                Section("Finnes ikke i alle kontoene") {
                    ForEach(delvise) { mappe in
                        Button {
                            mangler = mappe
                        } label: {
                            Label {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(mappe.tittel)
                                    Text(mappe.finnesI)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            } icon: {
                                Image(systemName: mappe.ikon)
                            }
                        }
                    }
                }
            }
        } else {
            HStack(spacing: 10) {
                ProgressView()
                Text("Henter mappene")
                    .foregroundStyle(.secondary)
            }
        }
    }

    /// Henter mappene og spesialmappene (arkiv, papirkurv, søppelpost, sendt, kladd) i hver konto.
    /// Svarer ikke en konto, vises feilen fra serveren i stedet for en halv liste.
    private func hentFlere(_ kontoer: [Account]) async {
        var alle: [KontoMapper] = []
        for konto in kontoer {
            let svc = mail.service(for: konto)
            var navn = await mail.mapperStille(for: konto.id)
            if navn.isEmpty {
                // Tom liste betyr at kontoen ikke svarte: spør én gang til for å få selve feilen
                do {
                    navn = try await svc.folders()
                } catch where KalenderFeil.avbrutt(error) {
                    return   // arket ble lukket
                } catch {
                    let melding = "Fikk ikke hentet mappene i \(konto.label): \(MailStore.describe(error))"
                    Feillogg.logg("melding", melding)
                    feil = melding
                    return
                }
            }
            var roller: [String: SpecialFolder] = [:]
            for rolle in SpecialFolder.allCases {
                if let mappe = try? await svc.folderName(rolle), roller[mappe] == nil { roller[mappe] = rolle }
            }
            var mapper: [Mappe] = []
            for mappe in navn {
                if let rolle = roller[mappe] {
                    mapper.append(Mappe(navn: mappe, nokkel: "rolle:" + rolle.rawValue))
                } else {
                    mapper.append(Mappe(navn: mappe, nokkel: "navn:" + Self.kortNavn(mappe).lowercased()))
                }
            }
            alle.append(KontoMapper(konto: konto, mapper: mapper))
        }
        kontoMapper = alle
    }

    /// Mappenavnet uten kontoens eget prefiks («INBOX.Prosjekt» og «[Gmail]/Prosjekt» er samme mappe)
    private static func kortNavn(_ mappe: String) -> String {
        let lite = mappe.lowercased()
        for prefiks in ["inbox.", "inbox/", "[gmail]/", "[google mail]/"]
        where lite.hasPrefix(prefiks) && mappe.count > prefiks.count {
            return String(mappe.dropFirst(prefiks.count))
        }
        return mappe
    }

    /// «A», «A og B», «A, B og C»
    private static func ramsOpp(_ navn: [String]) -> String {
        guard navn.count > 1, let siste = navn.last else { return navn.first ?? "" }
        return navn.dropLast().joined(separator: ", ") + " og " + siste
    }

    /// Navnet en ny mappe får i en konto som mangler den: samme navn som i kontoen som har den, uten den
    /// kontoens prefiks, og med denne kontoens eget («INBOX.» der kontoens andre mapper ligger under INBOX).
    /// Undermapper følger kontoens skilletegn («Jobb/Kvittering» ↔ «INBOX.Jobb.Kvittering»).
    private static func nyttNavn(_ mappe: String, fra kilde: KontoMapper, i konto: KontoMapper) -> String {
        func underInnboks(_ km: KontoMapper) -> Bool { km.mapper.contains { $0.navn.lowercased().hasPrefix("inbox.") } }
        var navn = kortNavn(mappe)
        let fraPunktum = underInnboks(kilde), tilPunktum = underInnboks(konto)
        if fraPunktum, !tilPunktum { navn = navn.replacingOccurrences(of: ".", with: "/") }
        if !fraPunktum, tilPunktum { navn = navn.replacingOccurrences(of: "/", with: ".") }
        return tilPunktum ? "INBOX." + navn : navn
    }

    /// Alle mappene på tvers av kontoene, én gang per nøkkel, i rekkefølgen til den første kontoen og så de
    /// neste. Spesialmapper sammenlignes på rollen (arkiv hos én konto er arkiv hos den andre, uansett navn),
    /// resten på navnet uten prefiks og uten hensyn til store og små bokstaver. Mapper som finnes i alle
    /// kontoene har tom `mangler`; de andre sier hvilke kontoer som mangler dem.
    private static func felles(_ kontoer: [KontoMapper]) -> [FellesMappe] {
        guard kontoer.count > 1 else { return [] }
        var perKonto: [[String: String]] = []
        for km in kontoer {
            var kart: [String: String] = [:]
            for mappe in km.mapper where kart[mappe.nokkel] == nil { kart[mappe.nokkel] = mappe.navn }
            perKonto.append(kart)
        }
        var sett = Set<String>()
        var resultat: [FellesMappe] = []
        for kilde in kontoer {
            for mappe in kilde.mapper where sett.insert(mappe.nokkel).inserted {
                var mapper: [UUID: String] = [:]
                var mangler: [(konto: Account, mappe: String)] = []
                var har: [String] = []
                for (i, km) in kontoer.enumerated() {
                    if let navn = perKonto[i][mappe.nokkel] {
                        mapper[km.konto.id] = navn
                        har.append(km.konto.label)
                    } else {
                        mangler.append((konto: km.konto, mappe: nyttNavn(mappe.navn, fra: kilde, i: km)))
                    }
                }
                let rolle = mappe.nokkel.hasPrefix("rolle:") ? SpecialFolder(rawValue: String(mappe.nokkel.dropFirst(6))) : nil
                resultat.append(FellesMappe(id: mappe.nokkel,
                                            tittel: rolle?.title ?? kortNavn(mappe.navn),
                                            ikon: rolle?.icon ?? "folder",
                                            mapper: mapper,
                                            mangler: mangler,
                                            finnesI: ramsOpp(har),
                                            kanOpprettes: !mappe.nokkel.hasPrefix("rolle:")))
            }
        }
        return resultat
    }
}

/// Tynn strek mellom e-postene, fra der teksten begynner – ikke over datooverskriftene (Tor 22.12.2026)
private struct TynnStrek: ViewModifier {
    let sist: Bool
    func body(content: Content) -> some View {
        content
            .listRowSeparator(.hidden, edges: .top)
            .listRowSeparator(sist ? .hidden : .visible, edges: .bottom)
            .alignmentGuide(.listRowSeparatorLeading) { _ in 32 }
    }
}

struct MessageRow: View {
    let item: MailItem
    let account: Account?
    /// Antall e-poster i samtalen raden står for
    var threadCount: Int = 1
    /// Luften mellom linjene, etter «E-poster på skjermen» i Innstillinger
    var luft = ListeLuft()
    var showAccount: Bool
    /// Sendt/Kladd: vis mottaker i stedet for avsender
    var showRecipient = false
    var snoozedUntil: Date?
    var hasSuggestion = false
    var task: GjorelisteAPI.LinkedTask?
    /// En regel fikk ikke arkivert/slettet/flyttet denne: rødt emne og forklaring
    var ruleFailure: String?
    enum FikenState: Equatable { case none, available, sent(Date), hytte(String) }
    var fiken: FikenState = .none
    var onFiken: () -> Void = {}
    /// Sendingen til Fiken pågår: knappen står, men er slått av, med hjul ved siden av (gjennomgangen 7.12.2026)
    var fikenSender = false
    /// Filnavnene på vedleggene i e-posten/samtalen
    var vedlegg: [String] = []
    /// Søppelpost: liten «Ikke spam»-knapp til venstre på raden (Tor 7.12.2026)
    var onIkkeSpam: (() -> Void)? = nil
    /// Merket «Ikke spam»: grønt hakemerke i stedet for knappen
    var ikkeSpamMerket = false
    /// Flere svar på møteinvitasjoner fra samme person samme dag: «Kanskje på 6 møter» og møtene under (Tor 16.12.2026)
    var svar: (tittel: String, linje: String)? = nil

    /// I et søk: egne e-poster viser «Til: …» eller «Kladd: …»
    var iSok = false
    /// I et søk: teksten rundt treffet, eller hvilket vedlegg ordet står i (V4, 23.12.2026)
    var utdrag: String? = nil
    @ObservedObject private var vipDemp = VipDemp.shared

    private var personName: String { showRecipient ? item.recipientName : (iSok ? item.navnISok : nil) ?? item.senderName }
    @AppStorage(Theme.fontStyleKey) private var fontStyle = Theme.FontStyle.spark.rawValue
    private var style: Theme.FontStyle { Theme.FontStyle(rawValue: fontStyle) ?? .spark }
    @Environment(\.dynamicTypeSize) private var tekststorrelse
    private var storTekst: Bool { tekststorrelse.isAccessibilitySize }

    private var fikenMerke: FikenILista.Tilstand? {
        switch fiken {
        case .none: return nil
        case .available: return fikenSender ? .sender : .kan
        case .sent(let dato): return .sendt(dato)
        case .hytte(let navn): return .hytte(navn)
        }
    }

    private var navn: some View {
        HStack(spacing: 4) {
            Text(personName)
                .font(.body.weight(item.isSeen ? style.readWeight : style.nameWeight))
                .lineLimit(1) // kutt-ok: rad i e-postlista, som i Mail (hele står i e-posten)
            // Som på Mac: gul stjerne for VIP, grå overstreket bjelle for dempet samtale
            if vipDemp.erVip(item) {
                Image(systemName: "star.fill").font(.caption).foregroundStyle(.yellow).accessibilityLabel("VIP")
            }
            if vipDemp.erDempet(item) {
                Image(systemName: "bell.slash").font(.caption).foregroundStyle(.secondary)
                    .accessibilityLabel("Samtalen er dempet")
            }
        }
    }

    /// Til høyre på avsenderlinja: poeng, forslag, viktig, fest, antall i samtalen, binders og klokkeslett
    private var merker: some View {
        HStack(spacing: 6) {
            // Poengene gjøremålet gir (Tor 3.12.2026)
            if let task { PoengMerke(task: task) }
            if hasSuggestion {
                Image(systemName: "calendar.badge.plus").font(.caption).foregroundStyle(Theme.accent)
            }
            if item.erViktig { ViktigMerke() }
            if item.erAutosvar { AutosvarMerke() }
            if item.isFlagged { FestMerke(item: item) }
            if threadCount > 1 {
                Text("\(threadCount)")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .background(Color(.tertiarySystemFill), in: Capsule())
                    .accessibilityLabel("\(threadCount) e-poster i samtalen")
            }
            VedleggMerke(navn: vedlegg)
            if let snoozedUntil {
                HStack(spacing: 3) {
                    Image(systemName: "clock")
                    Text(SnoozeOption.describe(snoozedUntil))
                }
                .font(.caption)
                .foregroundStyle(.purple)
                .accessibilityElement(children: .combine)
            } else {
                Text(DateText.list(item.date))
                    .font(.caption)
                    .foregroundStyle(item.isSeen ? Color.secondary : Theme.accent)
            }
        }
    }

    var body: some View {
        // Uten avatar og kontoprikk, som Spark (Tor 30.11): bare blå prikk for ulest
        HStack(alignment: onIkkeSpam == nil ? .top : .center, spacing: onIkkeSpam == nil ? 12 : 8) {
            // Liten, ikon uten tekst, til venstre – langt fra høyre tommel når han ruller (Tor 7.12.2026)
            if let onIkkeSpam {
                Button(action: onIkkeSpam) {
                    Image(systemName: ikkeSpamMerket ? "checkmark" : "tray.and.arrow.down")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(ikkeSpamMerket ? Color.white : Color.green)
                        .frame(width: 28, height: 28)
                        .background(ikkeSpamMerket ? Color.green : Color.green.opacity(0.15), in: Circle())
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: 32, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(ikkeSpamMerket ? "Merket som ikke spam" : "Ikke spam")
                .accessibilityHint("Flytter e-posten til innboksen, og e-post fra avsenderen havner der i framtiden")
            }
            VStack(alignment: .leading, spacing: luft.linje) {
                // De største tekststørrelsene: merkene får egen linje, så ingenting klemmes eller dekker hverandre
                if storTekst {
                    navn
                    merker
                } else {
                    HStack(spacing: 6) {
                        navn
                        Spacer(minLength: 4)
                        merker.fixedSize()
                    }
                }
                HStack(spacing: 8) {
                    Text(svar?.tittel ?? item.subject)
                        .font(.subheadline.weight(item.isSeen && ruleFailure == nil ? style.readWeight : style.subjectWeight))
                        .foregroundStyle(ruleFailure != nil ? Color.orange : item.isSeen ? Color.secondary : Color.primary)
                        .lineLimit(1) // kutt-ok: rad i e-postlista, som i Mail (hele står i e-posten)
                    if !storTekst, let fikenMerke {
                        Spacer(minLength: 0)
                        FikenILista(tilstand: fikenMerke, send: onFiken)
                    }
                }
                if storTekst, let fikenMerke { FikenILista(tilstand: fikenMerke, send: onFiken).padding(.vertical, 8) }
                if let account, account.inboxHidden, item.folder == "INBOX" {
                    SkjultInnboksMerke(konto: account.label)
                }
                if let ruleFailure {
                    Label(ruleFailure, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                        .lineLimit(2)
                }
                if let svar {
                    Text(svar.linje)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text(utdrag ?? item.preview.flatMap { $0.isEmpty ? nil : $0 } ?? " ")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1) // kutt-ok: rad i e-postlista, som i Mail (hele står i e-posten)
                        .redacted(reason: item.preview == nil && utdrag == nil ? .placeholder : [])
                }
            }
        }
        .overlay(alignment: .leading) {
            if !item.isSeen {
                Circle().fill(Theme.unreadDot).frame(width: 9, height: 9).offset(x: -19)
            }
        }
        .contentShape(Rectangle())
    }
}

struct WelcomeView: View {
    @State private var editing: Account?

    var body: some View {
        VStack(spacing: 24) {
            Spacer()
            Image(systemName: "paperplane.circle.fill")
                .resizable().scaledToFit().frame(width: 100, height: 100)
                .foregroundStyle(Theme.accent.gradient)
            Text("Brev").font(.largeTitle.bold())
            Text("Legg til en konto for å komme i gang.")
                .foregroundStyle(.secondary)
            VStack(spacing: 12) {
                Button { editing = .sparhell() } label: {
                    KnappEtikett(tekst: "Legg til sparhell.no", symbol: "envelope", hoyde: 22, fyll: true)
                }
                Button { editing = .gmail() } label: {
                    KnappEtikett(tekst: "Legg til Gmail", symbol: "envelope", hoyde: 22, fyll: true)
                }
                Button { editing = .blank() } label: {
                    KnappEtikett(tekst: "Annen konto", symbol: "plus", hoyde: 22, fyll: true)
                }
                .buttonStyle(.bordered)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .padding(.horizontal, 32)
            Spacer()
        }
        .sheet(item: $editing) { account in
            NavigationStack { AccountEditView(account: account, isNew: true) }
        }
    }
}


/// «Arkivert · Angre» nederst etter arkiver/slett/flytt, som i Mail og Gmail (Tor 1.12.2026).
/// Kort tekst og Angre i 6 sekunder – ikke en snackbar med annen informasjon.
struct UndoRemovalBar: View {
    @EnvironmentObject var mail: MailStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if let bubble = mail.undoBubble {
                HStack(spacing: 14) {
                    Text(bubble.text)
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 12)
                    Button("Angre") {
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        withAnimation(reduceMotion ? nil : .snappy) { mail.undoRemoval() }
                    }
                    .fontWeight(.semibold)
                    .accessibilityHint("Angrer \(bubble.text.lowercased())")
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
                .glassEffect(.regular.interactive(), in: .capsule)
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)   // boblen skal ikke dekke skjermen
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
                .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                .onAppear {
                    UIAccessibility.post(notification: .announcement, argument: "\(bubble.text). Angre er tilgjengelig.")
                }
            }
        }
        .animation(reduceMotion ? nil : .snappy, value: mail.undoBubble)
    }
}

/// «Sendt · gjøremålet er huket av · Angre» når et svar huket av et gjøremål (Tor 1.12.2026)
/// Linja øverst i innboksen med ett gjøremål (Tor 4.12.2026): trykk = åpne i Gjøreliste, sirkelen = huk av.
/// Sveip mot venstre = Gjort, mot høyre = vis en annen. Langt trykk: tommel opp/ned for om den hjelper.
struct NesteGjoremalRad: View {
    let oppgave: GjorelisteAPI.NesteOppgave
    @ObservedObject private var neste = NesteGjoremalStore.shared
    @AppStorage(NesteGjoremalStore.visKey) private var vis = true
    @State private var hukket = false

    var body: some View {
        HStack(spacing: 6) {
            Button(action: huk) {
                Image(systemName: hukket ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(hukket ? Color.green : Theme.accent)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(minWidth: 44, minHeight: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Huk av «\(oppgave.t)»")
            .sensoryFeedback(.success, trigger: hukket) { _, ny in ny }

            Button {
                neste.apne()
            } label: {
                VStack(alignment: .leading, spacing: 0) {
                    Text(oppgave.t)
                        .font(.callout.weight(.medium))   // 16 pt (Tor 22.12.2026: ett hakk større enn i skissen)
                        .foregroundStyle(.primary)
                        .strikethrough(hukket)
                    Label(NesteGjoremalStore.undertekst(oppgave), systemImage: NesteGjoremalStore.symbol(oppgave))
                        .labelStyle(.titleAndIcon)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Gjøremål: \(oppgave.t). \(NesteGjoremalStore.undertekst(oppgave))")
            .accessibilityHint("Åpner gjøremålet i Gjøreliste")
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button(action: huk) { Label("Gjort", systemImage: "checkmark") }
                .tint(.green)
        }
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button { Task { await neste.annen() } } label: {
                Label("Vis en annen", systemImage: "arrow.triangle.2.circlepath")
            }
            .tint(.indigo)
        }
        .contextMenu {
            Button(action: huk) { Label("Gjort", systemImage: "checkmark.circle") }
            Button { neste.apne() } label: { Label("Åpne i Gjøreliste", systemImage: "checklist") }
            Button { Task { await neste.annen() } } label: { Label("Vis en annen", systemImage: "arrow.triangle.2.circlepath") }
            Section("Hjelper dette valget deg i gang?") {
                Button { neste.gi(tommel: 1) } label: {
                    Label("Ja", systemImage: neste.tommel == 1 ? "hand.thumbsup.fill" : "hand.thumbsup")
                }
                Button { neste.gi(tommel: -1) } label: {
                    Label("Nei", systemImage: neste.tommel == -1 ? "hand.thumbsdown.fill" : "hand.thumbsdown")
                }
            }
            Button { withAnimation { vis = false } } label: { Label("Skjul linja", systemImage: "eye.slash") }
        }
    }

    private func huk() {
        guard !hukket else { return }
        withAnimation(.snappy) { hukket = true }
        Task {
            // Haken og streken får vises et øyeblikk før neste gjøremål tar plassen
            try? await Task.sleep(for: .milliseconds(450))
            await neste.gjort()
            hukket = false
        }
    }
}

struct TaskDoneBar: View {
    @EnvironmentObject var tasks: TaskStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if let bubble = tasks.doneBubble {
                HStack(spacing: 14) {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                    Text(tasks.doneTekst)
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 12)
                    Button("Angre") {
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        Task { await tasks.undoDone() }
                    }
                    .fontWeight(.semibold)
                    .accessibilityHint("Gjør «\(bubble.title)» uferdig igjen")
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
                .glassEffect(.regular.interactive(), in: .capsule)
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
                .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                .sensoryFeedback(.success, trigger: bubble.id)
                .onAppear {
                    UIAccessibility.post(notification: .announcement, argument: "Gjøremålet \(bubble.title) er huket av. Angre er tilgjengelig.")
                }
            }
        }
        .animation(reduceMotion ? nil : .snappy, value: tasks.doneBubble?.id)
    }
}

/// «Sender … Angre» nederst, som «Angre sending» i Apple Mail
struct UndoSendBar: View {
    @EnvironmentObject var mail: MailStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var tekststorrelse

    var body: some View {
        if let pending = mail.pendingSend {
            // Største skriftstørrelser: knappene under «Sender», ellers deles ordene bokstav for bokstav (25.12.2026)
            let stor = tekststorrelse.isAccessibilitySize
            let rad = stor ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 14))
            TimelineView(.periodic(from: .now, by: 0.25)) { timeline in
                let left = max(0, Int(ceil(pending.deadline.timeIntervalSince(timeline.date))))
                rad {
                    HStack(spacing: 14) {
                        ProgressView(value: Double(left),
                                     total: Double(max(mail.settings.undoSendSeconds, 1)))
                            .progressViewStyle(.circular)
                            .controlSize(.small)
                            .overlay { Text("\(left)").font(.caption2.monospacedDigit()) }
                        Text("Sender")
                            .foregroundStyle(.secondary)
                            .fixedSize()
                    }
                    if !stor { Spacer(minLength: 12) }
                    // Påminn meg hvis ingen svarer, rett fra boblen (Tor 15.12.2026)
                    FolgOppKnapp(entryID: pending.entryID)
                    Button("Angre sending") {
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        withAnimation(reduceMotion ? nil : .snappy) { mail.undoSend() }
                    }
                    .fontWeight(.semibold)
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
                .frame(maxWidth: stor ? .infinity : nil)
                .glassEffect(.regular.interactive(), in: RoundedRectangle(cornerRadius: stor ? 24 : 100, style: .continuous))
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
            }
            .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
        }
    }
}


/// Systemets søkefelt (UISearchTextField) – samme utseende som i Mail, med forstørrelsesglass og ⓧ.
struct SearchTextField: UIViewRepresentable {
    @Binding var text: String
    @Binding var isFocused: Bool
    var prompt: String
    var onSubmit: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UISearchTextField {
        let field = UISearchTextField()
        field.delegate = context.coordinator
        field.returnKeyType = .search
        field.autocorrectionType = .no
        field.autocapitalizationType = .none
        field.clearButtonMode = .always
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        field.addTarget(context.coordinator, action: #selector(Coordinator.changed(_:)), for: .editingChanged)
        return field
    }

    func updateUIView(_ field: UISearchTextField, context: Context) {
        context.coordinator.parent = self
        // fra:/til: først i søket vises som bobler, som navnene i e-posthodet (Tor 12.12.2026)
        let (bobler, rest) = SokeBobler.del(text)
        context.coordinator.setterFelt = true
        defer { context.coordinator.setterFelt = false }
        let naa = field.tokens.compactMap { $0.representedObject as? String }
        if naa != bobler.map(\.tekst) {
            field.tokens = bobler.map { boble in
                let token = UISearchToken(icon: UIImage(systemName: boble.ikon), text: boble.visning)
                token.representedObject = boble.tekst
                return token
            }
        }
        if field.text != rest { field.text = rest }
        field.placeholder = prompt
        if !isFocused && field.isFirstResponder { field.resignFirstResponder() }
        // Søkeknappen i søylen: feltet dukker opp og tastaturet kommer med en gang
        if isFocused && !field.isFirstResponder {
            Task { @MainActor in field.becomeFirstResponder() }
        }
    }

    final class Coordinator: NSObject, UITextFieldDelegate {
        var parent: SearchTextField
        /// Sann mens updateUIView setter bobler og tekst, så mellomtilstanden ikke skrives tilbake
        var setterFelt = false
        init(_ parent: SearchTextField) { self.parent = parent }

        @objc func changed(_ field: UITextField) { oppdater(field) }

        /// Søketeksten = boblene + det som står skrevet etter dem
        private func oppdater(_ field: UITextField) {
            guard !setterFelt else { return }
            let bobler = (field as? UISearchTextField)?.tokens.compactMap { $0.representedObject as? String } ?? []
            let ny = SokeBobler.sett(bobler, field.text ?? "")
            if parent.text != ny { parent.text = ny }
        }

        // Sletter du en boble med ⌫, kommer det ikke alltid editingChanged
        func textFieldDidChangeSelection(_ field: UITextField) { oppdater(field) }

        func textFieldDidBeginEditing(_ field: UITextField) { parent.isFocused = true }
        func textFieldDidEndEditing(_ field: UITextField) { parent.isFocused = false }

        func textFieldShouldReturn(_ field: UITextField) -> Bool {
            parent.onSubmit()
            field.resignFirstResponder()
            return true
        }

        func textFieldShouldClear(_ field: UITextField) -> Bool {
            parent.text = ""
            return true
        }
    }
}

private extension View {
    /// Gjør en forslagsrad trykkbar (erstatter .searchCompletion, som bare virker med .searchable)
    func suggestionTap(_ velg: @escaping () -> Void) -> some View {
        Button(action: velg) { self.contentShape(Rectangle()) }
            .buttonStyle(.plain)
            .foregroundStyle(.primary)
            // Samme bakgrunn som resten av lista: uten den ble radene svarte striper (Tor 23.12.2026)
            .listRowBackground(Theme.background)
    }
}


/// Husker sist utregnede samtaler, så lista ikke regnes ut på nytt for hver rad
@MainActor
final class ThreadCache {
    private var key = ""
    private var value: (rows: [MailItem], members: [String: [MailItem]]) = ([], [:])

    func collapse(_ list: [MailItem]) -> (rows: [MailItem], members: [String: [MailItem]]) {
        var hasher = Hasher()
        for item in list { hasher.combine(item.id); hasher.combine(item.isSeen); hasher.combine(item.isFlagged); hasher.combine(item.flaggBiter); hasher.combine(item.preview) }
        let k = "\(list.count)-\(hasher.finalize())"
        if k != key {
            key = k
            value = MailStore.collapseThreads(list)
        }
        return value
    }
}


/// Én e-post du venter svar på (Tor 2.12.2026). Samme rad i «Venter på svar» øverst i innboksen og i
/// lista «Venter på svar» fra ☰-menyen (Tor 17.12.2026).
struct OppfolgingRad: View {
    let o: Oppfolging
    var følgOpp: () -> Void
    @ObservedObject private var oppfolging = OppfolgingStore.shared
    @EnvironmentObject private var mail: MailStore
    @Environment(\.dynamicTypeSize) private var tekststorrelse

    var body: some View {
        // De største tekststørrelsene: «Følg opp» under teksten, så den ikke klemmes til en klump
        let oppsett = tekststorrelse.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 10))
        oppsett {
            Image(systemName: o.isDue ? "bell.badge" : "bell")
                .font(.title3)
                .foregroundStyle(o.isDue ? .orange : Theme.accent)
            VStack(alignment: .leading, spacing: 2) {
                Text(o.isDue ? "Ingen svar fra \(o.to)" : "Til \(o.to)")
                    .font(.subheadline.weight(.medium))
                Text(o.subject.isEmpty ? "(uten emne)" : o.subject)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if !o.isDue {
                    Text("Minner deg \(o.due.formatted(.dateTime.weekday(.wide).day().month(.wide).hour().minute()))")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            if !tekststorrelse.isAccessibilitySize { Spacer(minLength: 6) }
            Button("Følg opp") {
                følgOpp()
                oppfolging.snooze(o.id, until: Date().addingTimeInterval(3 * 86400))
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
        }
        .frame(minHeight: 44)
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button { mail.kladdAngre = oppfolging.ferdigMedAngre(o.id) } label: { Label("Ferdig", systemImage: "checkmark") }
                .tint(.green)
        }
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button { oppfolging.snooze(o.id, until: Date().addingTimeInterval(2 * 86400)) } label: {
                Label("Om 2 dager", systemImage: "clock")
            }
            .tint(.purple)
        }
        .contextMenu {
            Button { oppfolging.snooze(o.id, until: Date().addingTimeInterval(7 * 86400)) } label: {
                Label("Om 1 uke", systemImage: "clock")
            }
            Button { mail.kladdAngre = oppfolging.ferdigMedAngre(o.id) } label: { Label("Ferdig – trenger ikke svar", systemImage: "checkmark") }
        }
        .accessibilityElement(children: .combine)
        .accessibilityHint("Sveip mot venstre for Ferdig, mot høyre for å utsette")
    }
}

/// «Venter på svar» fra ☰-menyen (Tor 17.12.2026, skissen han valgte): det som har gått ut først
struct OppfolgingListe: View {
    var følgOpp: (ComposeContext) -> Void
    @ObservedObject private var oppfolging = OppfolgingStore.shared
    @EnvironmentObject private var mail: MailStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(oppfolging.all.sorted { $0.due < $1.due }) { o in
                    OppfolgingRad(o: o) { følgOpp(o.composeContext) }
                }
            }
            // Angre på «Ferdig» må synes her: boblen i innboksen ligger bak arket (fe-brev-14)
            .overlay(alignment: .bottom) { AngreBoble(angre: $mail.kladdAngre) }
            .overlay {
                if oppfolging.all.isEmpty {
                    ContentUnavailableView("Ingen venter på svar", systemImage: "bell",
                                           description: Text("Velg «Påminn meg hvis ingen svarer» når du sender."))
                }
            }
            .refreshable { await oppfolging.synk(tving: true) }
            .task { await oppfolging.synk(tving: true) }
            .navigationTitle("Venter på svar")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Lukk") { dismiss() }
                }
            }
        }
    }
}
