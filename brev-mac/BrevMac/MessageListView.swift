import SwiftUI
import Felles
import AppKit
import SwiftMail

/// Lista i midten. Velg med klikk, ⇧/⌘-klikk for flere. Sveip med to fingre på styreflaten.
struct MessageListView: View {
    @EnvironmentObject var mail: MailStore
    @EnvironmentObject var accounts: AccountStore
    @EnvironmentObject var settings: SettingsStore
    @EnvironmentObject var state: MacState
    @EnvironmentObject var tasks: TaskStore
    @ObservedObject private var poeng = PoengStore.shared
    /// Ett gjøremål øverst i innboksen (Tor 4.12.2026), som på iPhone
    @ObservedObject private var neste = NesteGjoremalStore.shared
    @AppStorage(NesteGjoremalStore.visKey) private var visNesteGjoremal = true
    @Environment(\.openWindow) private var openWindow
    /// Magasin-designet (Tor 13.12.2026): mørkeblå topp og dato-skillene i serif
    @Environment(\.brevMagasin) private var magasin
    /// Antall rader i lista, til toppen i Magasin (oppdateres sammen med rekkefølgen, ikke ved hver tegning)
    @State private var antallRader = 0
    @State private var search = ""
    /// Søkefeltet delt i bobler (fra:/til: som navnebobler) og teksten du skriver etter dem (Tor 12.12.2026)
    @State private var fritekst = ""
    @State private var bobler: [SokeBoble] = []
    @State private var searchScope: SearchScope = .current
    /// Markøren står i søkefeltet. Settes av «Søk» (⌘F) i menyen Postkasse (12.12.2026)
    @FocusState private var søkFokus: Bool
    /// Direkte sveip (Tor 3.12.2026): Apples egne sveip-handlinger, men handlingen skjer idet du slipper,
    /// uten stopp med knapper. `fingreNede` følger styreflaten; `venter` er en rad som er sveipet opp.
    @State private var fingreNede = false
    @State private var venter: (id: String, action: SwipeAction)?
    @State private var lukk: [String: Int] = [:]
    @State private var monitor: Any?
    /// Av rett etter mappebytte, så hele lista ikke animeres inn
    @State private var animerRader = true
    @State private var radendring = Radendring()
    @State private var animerOppgave: Task<Void, Never>?
    @ObservedObject private var oppfolging = OppfolgingStore.shared
    /// Radene som glir ut (arkiver/slett); bare lista følger dem (Tor 17.12.2026)
    @ObservedObject private var utgangRader = RadUtgang.shared

    private var isSearchActive: Bool { !search.trimmingCharacters(in: .whitespaces).isEmpty }
    /// E-postene gjøremålene sist ble hentet for, og når (leses ikke i body – tegner ikke noe på nytt)
    @State private var gjoremalSpurt: Set<String> = []
    @State private var gjoremalSpurtTid = Date.distantPast

    private var items: [MailItem] {
        // Lista leses flere ganger per tegning (rader, animasjon, tom-sjekk, undertittel): husket til neste endring (yt-brev-23)
        let alle = isSearchActive ? mail.searchResults : mail.synligeHusket
        return utgangRader.fjernes.isEmpty ? alle : alle.filter { !utgangRader.fjernes.contains($0.id) }
    }

    private var isDrafts: Bool { mail.scope == .folder(.drafts) }
    private var isFolderScope: Bool {
        if case .folder = mail.scope { return true }
        return false
    }

    private func avsluttSøk() {
        guard !search.isEmpty || !fritekst.isEmpty || !bobler.isEmpty else { return }
        // Feltet slipper markøren først og tømmes direkte (ikke bare via `search`): et søkefelt som er i bruk,
        // kan skrive den gamle teksten tilbake når det mister markøren, og da ble søket stående (feiljakt 20.12.2026)
        søkFokus = false
        tømSøk()
        state.selection = []
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(150))
            if !search.isEmpty || !fritekst.isEmpty || !bobler.isEmpty { tømSøk() }
        }
    }

    private func tømSøk() {
        bobler = []
        fritekst = ""
        search = ""
        mail.clearSearch()
    }

    /// Samtaler som én rad, som på iPhone (Tor 2.12.2026). Ikke i søk, kladd og utsatt.
    private var threads: (rows: [MailItem], members: [String: [MailItem]]) {
        guard settings.groupThreads, !isSearchActive, !isDrafts, mail.scope != .snoozed else {
            state.samtaler.ingen()
            return (items, [:])
        }
        var v = Hasher()
        v.combine(mail.endringer)
        v.combine(utgangRader.fjernes)
        v.combine(settings.groupThreads)
        // Lista avhenger også av ting utenfor MailStore: VIP-lista, hvilke kontoer som er på, og filteret som er
        // valgt. Uten dem sto gammelt innhold til neste henting (fe-brev-11).
        for k in accounts.active { v.combine(k.id); v.combine(k.inboxHidden) }
        switch mail.scope {
        case .vip: v.combine(VipDemp.shared.vip)
        case .filter(let id): v.combine(settings.filter(id))
        default: break
        }
        return state.samtaler.samtaler(versjon: v.finalize()) { items }
    }

    /// Radene i den rekkefølgen de vises, så «neste e-post» etter arkivering blir riktig
    private var samtaleRekkefølge: [String] { threads.rows.map(\.id) }

    /// Hele samtalen for de valgte radene (arkiver/slett/lest gjelder alle e-postene i den)
    private func expanded(_ selected: [MailItem]) -> [MailItem] {
        let members = threads.members
        return selected.flatMap { members[$0.id] ?? [$0] }
    }
    private var showsRecipient: Bool {
        if case .folder(let f) = mail.scope { return f.showsRecipient }
        return false
    }

    var body: some View {
        bodyLag2
    }

    // body er delt i biter så kompilatoren klarer den (15.12.2026) – rekkefølgen er den samme som før
    @ViewBuilder private var bodyKjerne: some View {
        List(selection: $state.selection) {
            bodyDel1
        }
    }

    @ViewBuilder private var bodyDel1: some View {
        // Kontofeil med «Prøv igjen» (gk-brev-4-04)
        ForEach(errorLines, id: \.id) { linje in
            HStack {
                Label(linje.text, systemImage: "exclamationmark.triangle.fill")
                    .font(.callout)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                // Google-innloggingen utløpt: «Logg inn» for riktig konto (25.12.2026, som på iPhone)
                Button(mail.googleUtlopt(linje.id) ? "Logg inn" : "Prøv igjen") {
                    Task {
                        if mail.googleUtlopt(linje.id) { await mail.loggInnGoogle(linje.id) } else { await mail.refresh() }
                    }
                }
                    .buttonStyle(.borderless)
            }
        }
        if isSearchActive {
            HStack(spacing: 6) {
                if mail.isSearching { ProgressView().controlSize(.small) }
                Text(searchStatus).font(.callout).foregroundStyle(.secondary)
                SøkMangler(status: mail.søkestatus, prøvIgjen: søkIgjen).font(.callout)
                Spacer(minLength: 8)
                Toggle("Søk i vedlegg", isOn: $settings.sokIVedlegg).toggleStyle(.checkbox)
            }
        }
        // Ett gjøremål øverst, valgt for å få deg i gang (Tor 4.12.2026)
        if visNesteGjoremal, !isSearchActive, !isFolderScope, mail.scope != .snoozed, mail.scope != .flagged {
            if let bobla = tasks.doneBubble {
                MacGjortLinje(tittel: bobla.title)
            } else if let oppgave = neste.oppgave {
                MacNesteGjoremalRad(oppgave: oppgave)
            }
        }
        // Påminn meg hvis ingen svarer: det som har gått ut uten svar (Tor 2.12.2026)
        if !isSearchActive, mail.scope == .all, !oppfolging.due.isEmpty {
            Section("Venter på svar") {
                ForEach(oppfolging.due) { o in MacOppfolgingRad(o: o) }
            }
        }
        let samtaler = threads
        // De siste radene: kommer en av dem til syne, hentes de neste treffene (S9)
        let nærBunnen: Set<String> = isSearchActive && mail.flereTreff ? Set(samtaler.rows.suffix(40).map(\.id)) : []
        ForEach(DateSections.group(samtaler.rows, enabled: mail.scope != .snoozed)) { section in
            Section {
                ForEach(section.items) { item in
                    row(item, count: samtaler.members[item.id]?.count ?? 1,
                        vedlegg: MailItem.vedleggNavn(i: samtaler.members[item.id] ?? [item]),
                        svar: MailStore.svarOppsummering(samtaler.members[item.id] ?? [item]))
                        .onAppear { if nærBunnen.contains(item.id) { hentFlere() } }
                }
            } header: {
                if let title = section.title { seksjonsTittel(title) }
            }
        }
        flereRad(samtaler.rows.count)
    }

    private var bodyLag1: some View {
        bodyKjerne
        .listStyle(.inset)
        // Antallet vises i den blå toppen i Magasin
        .preference(key: MagasinAntallNokkel.self, value: antallRader)
        // Macen står åpen lenge: hent gjøremålet på nytt hvert femte minutt
        .task {
            while !Task.isCancelled {
                await neste.oppdater(tving: true)
                try? await Task.sleep(for: .seconds(300))
            }
        }
        .contextMenu(forSelectionType: String.self) { ids in
            menu(for: ids.compactMap { mail.item($0) })
        } primaryAction: { ids in
            // Dobbeltklikk: kladd åpnes for redigering, annen e-post i eget vindu som svar
            guard let id = ids.first, let item = mail.item(id) else { return }
            if isDrafts {
                Task {
                    guard let message = await mail.hentForSkriving(item, feiltekst: "Fikk ikke hentet kladden") else { return }
                    openWindow(id: "compose", value: state.newCompose(mail.kladdKontekst(item, message)))
                }
            } else {
                openWindow(id: "reader", value: item.id)
            }
        }
        .onDeleteCommand {
            // Hele samtalen, som sveip og høyreklikk (Tor 7.12.2026)
            let selected = state.helSamtale(state.selection.compactMap { mail.item($0) }, mail)
            state.fjern(selected, som: .trash) { await mail.trash($0) }
        }
        // Fritekst, "eksakt frase", fra:/til:/emne: – i denne mappen (som Spark) eller alle mapper
        .searchable(text: $fritekst, tokens: $bobler, placement: .toolbar, prompt: "Søk i \(title.lowercased())") { boble in
            Label(boble.visning, systemImage: boble.ikon)
        }
        .onChange(of: fritekst) { _, tekst in
            let (nye, rest) = SokeBobler.del(tekst)
            if !nye.isEmpty { bobler += nye.filter { !bobler.contains($0) }; fritekst = rest }
            settSammenSøk()
        }
        .onChange(of: bobler) { _, _ in settSammenSøk() }
        .onChange(of: search) { _, tekst in
            // Søket satt utenfra (tømt, nylige søk): del det opp i bobler og tekst igjen
            guard SokeBobler.sett(bobler.map(\.tekst), fritekst) != tekst else { return }
            let (nye, rest) = SokeBobler.del(tekst)
            bobler = nye
            fritekst = rest
        }
        .searchScopes($searchScope) {
            Text(title).tag(SearchScope.current)
            Text("Alle mapper").tag(SearchScope.all)
        }
        .searchSuggestions { suggestions }
        .searchFocused($søkFokus)
        .onChange(of: søkFokus) { _, på in if på { mail.forberedSøk() } }
        .onChange(of: state.fokuserSøk) { _, _ in søkFokus = true }
        .onSubmit(of: .search) {
            mail.rememberSearch(search)
            Task { await mail.search(search, scope: searchScope, force: true) }
        }
        .task(id: "\(search)|\(searchScope.rawValue)|\(title)|\(settings.sokIVedlegg)|\(mail.accountFilter?.uuidString ?? "")") {
            guard isSearchActive else {
                mail.clearSearch()
                return
            }
            // Treffene fra Mac-en kommer mens du skriver; serveren venter til du stopper litt (MailStore.search)
            try? await Task.sleep(for: .milliseconds(80))
            guard !Task.isCancelled else { return }
            await mail.search(search, scope: searchScope)
        }
        .navigationTitle(title)
        .navigationSubtitle(subtitle)
        // Ikke når du bytter mappe: å animere hundrevis av rader inn på en gang fikk Brev til å henge i
        // opptil et minutt (Tor 17.12.2026: «fra Festet tilbake til Innboks»)
        // Og ikke når søket bytter ut hele lista (Tor 23.12.2026)
        .animation(radendring.skalGli(items.map(\.id)) && animerRader && mail.loadingFolder == nil ? .smooth(duration: 0.3) : nil, value: items.map(\.id))
    }

    private var bodyLag2: some View {
        bodyLag1
        .overlay {
            if items.isEmpty {
                if mail.isLoading || mail.loadingFolder != nil {
                    ProgressView()
                } else if isSearchActive {
                    if mail.isSearching || mail.henterFlere { ProgressView() } else if !mail.flereTreff { IngenTreff(søk: search, status: mail.søkestatus, prøvIgjen: søkIgjen) }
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
                    ContentUnavailableView("Ingen e-post her", systemImage: "tray")
                }
            }
        }
        .onChange(of: samtaleRekkefølge, initial: true) { _, ider in nyRekkefølge(ider) }
        // Gjøremålene til e-postene, så poengene vises på radene (Tor 3.12.2026)
        // Ikke ett fullt oppslag per arkivert e-post (yt-brev-24): er e-poster bare blitt borte siden forrige
        // oppslag og det er under fem minutter siden, spørres det ikke; ellers ventes det til lista har stått
        // stille i 2,5 s (en ny endring avbryter ventingen). Første gang spørres det med en gang, som før.
        .task(id: mail.items.count) {
            if !gjoremalSpurt.isEmpty {
                let ider = Set(mail.items.map(\.id))
                if ider.isSubset(of: gjoremalSpurt), Date().timeIntervalSince(gjoremalSpurtTid) < 300 { return }
                try? await Task.sleep(for: .seconds(2.5))
                guard !Task.isCancelled else { return }
            }
            let nå = mail.items
            await tasks.refresh(for: nå, threads: await mail.loadGmailThreads(for: nå))
            guard !Task.isCancelled else { return }
            gjoremalSpurt = Set(nå.map(\.id))
            gjoremalSpurtTid = Date()
        }
        .onAppear { følgFingre() }
        .onDisappear {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
        }
        .onChange(of: settings.afterAction, initial: true) { _, valg in state.gåTilNeste = valg == .next }
        .onChange(of: state.avsluttSøk) { _, _ in avsluttSøk() }
        .onChange(of: state.sidebar) { _, _ in
            avsluttSøk()
            animerRader = false
            // Forrige ventetid stoppes, ellers slo den animasjonen på midt i neste mappebytte (feiljakt 20.12.2026)
            animerOppgave?.cancel()
            animerOppgave = Task { try? await Task.sleep(for: .seconds(1.5)); if !Task.isCancelled { animerRader = true } }
        }
        // Mappene til «Flytt til mappe» hentes i bakgrunnen (12.12.2026)
        .task(id: accounts.active.map(\.id)) {
            for konto in accounts.active { state.hentMapper(mail, for: konto.id) }
        }
        .onChange(of: state.selection) { _, ids in
            // Åpnet et treff: da var det dette søket han ville ha, og det huskes (S14, 23.12.2026)
            if isSearchActive, ids.count == 1 { mail.rememberSearch(search) }
            // Feilet hentingen ved oppstart (uten nett), prøves det igjen når du velger en e-post
            if let id = ids.first, let valgt = mail.item(id) { state.hentMapper(mail, for: valgt.accountID) }
            // Hele samtalen, som på iPhone: raden kan vise en lest e-post mens en nyere reaksjon er ulest
            guard settings.markReadOnOpen, ids.count == 1, let id = ids.first, let item = mail.item(id) else { return }
            let uleste = mail.thread(for: item).filter { !$0.isSeen && ($0.id == item.id || $0.folder == "INBOX") }
            guard !uleste.isEmpty else { return }
            Task {
                try? await Task.sleep(for: .seconds(1))
                if state.selection == [id] { for u in uleste { await mail.markSeen(u) } }
            }
        }
    }


    /// Dato-skillet over radene: i serif i Magasin (Tor 13.12.2026). Egen funksjon, så body ikke blir for
    /// stor for kompilatoren (bygget 13.12 feilet med «unable to type-check»).
    @ViewBuilder
    private func seksjonsTittel(_ tittel: String) -> some View {
        if magasin {
            Text(tittel).font(Magasin.serif(18)).foregroundStyle(.primary)
                .listRowInsets(EdgeInsets(top: 10, leading: 8, bottom: 3, trailing: 8))
        } else {
            // Litt luft over «I dag» og «I går», som på iPhone (Tor 22.12.2026 kl. 15:08)
            Text(tittel).listRowInsets(EdgeInsets(top: 10, leading: 8, bottom: 3, trailing: 8))
        }
    }

    private func nyRekkefølge(_ ider: [String]) {
        state.rekkefølge = ider
        antallRader = ider.count
    }

    /// «→ Fiken» på fakturaer, bare med innstillingen «Fiken-knapp i innboksen» – som på iPhone (Tor 22.12.2026)
    private func fikenTilstand(_ item: MailItem) -> MacMessageRow.FikenTilstand {
        guard settings.fikenILista else { return .ingen }
        _ = mail.fikenSent
        if let sendt = Fiken.sentDate(item) { return .sendt(sendt) }
        if Fiken.looksLikeInvoice(item) { return .kan }
        // Regning for en hytte: merket viser hvor den foreslås sendt (Tor 21.12.2026); kortet i e-posten sender
        if let h = Fiken.hytte(item) { return .hytte(MacMessageRow.FikenTilstand.hytteNavn(h)) }
        return .ingen
    }

    private func row(_ item: MailItem, count: Int = 1, vedlegg: [String]? = nil,
                     svar: (tittel: String, linje: String)? = nil) -> some View {
        MacMessageRow(item: item,
                      count: count,
                      luft: settings.listeLuft,
                      task: tasks.task(for: item),
                      fiken: fikenTilstand(item),
                      onFiken: { Task { await mail.sendToFiken(item) } },
                      fikenSender: mail.senderTilFiken.contains(item.id),
                      account: accounts.account(item.accountID),
                      showAccount: mail.accountFilter == nil && accounts.active.count > 1,
                      showRecipient: showsRecipient,
                      snoozedUntil: mail.snoozeDate(for: item),
                      vedlegg: vedlegg ?? item.vedleggNavn,
                      // «Ikke spam» på hver rad i Søppelpost, som på iPhone (Tor 7.12.2026)
                      // Merkes grønn og blir liggende til du går ut av mappa (Tor 7.12.2026)
                      onIkkeSpam: mail.scope == .folder(.junk) ? {
                          guard !mail.ikkeSpamMerket.contains(item.id) else { return }
                          NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                          mail.ikkeSpam(item, samtale: expanded([item]))
                      } : nil,
                      ikkeSpamMerket: mail.ikkeSpamMerket.contains(item.id),
                      svar: svar,
                      iSok: isSearchActive, utdrag: isSearchActive ? mail.søkeutdrag[item.id] : nil)
            .listRowBackground(mail.ikkeSpamMerket.contains(item.id) ? Color.green.opacity(0.14) : nil)
            // Første linje hentes når raden vises, også langt nede i søk og mapper (Tor 5.12.2026)
            .onAppear {
                mail.ensurePreview(item)
                if isSearchActive { mail.ensureUtdrag(item) }
            }
            .onDisappear { mail.dropPreview(item) }
            .modifier(UtgangsAnimasjon(handling: utgangRader.utgang[item.id]))
            // Dra e-post til en mappe i sidemenyen (forslag 20.12.2026). Er raden valgt, følger hele utvalget med.
            .draggable(state.selection.contains(item.id) ? state.selection.sorted().joined(separator: "\n") : item.id)
            .modifier(sveip(item))
            .id("\(item.id)#\(lukk[item.id] ?? 0)")
            .tag(item.id)
    }

    /// Det samme som på iPhone (`Søkeforslag`). Boblene står for seg selv i feltet her
    @ViewBuilder
    private var suggestions: some View {
        ForEach(Søkeforslag.grupper(fritekst, bobler: SokeBobler.sett(bobler.map(\.tekst), ""), nylige: mail.recentSearches,
                                    personer: { mail.contactSuggestions(for: $0) })) { gruppe in
            Section(gruppe.tittel) {
                ForEach(gruppe.rader) { rad in
                    if case .person(_, let adresse) = rad.slag {
                        Label("\(rad.tittel) – \(adresse)", systemImage: rad.ikon).searchCompletion(rad.tekst)
                            .onAppear { Søkeforslag.valgt(rad) }
                    } else {
                        Label(rad.tittel, systemImage: rad.ikon).searchCompletion(rad.tekst)
                    }
                }
            }
        }
    }

    private func søkIgjen() { Task { await mail.search(search, scope: searchScope, force: true) } }
    private func hentFlere() { Task { await mail.hentFlere() } }

    /// Under det siste treffet når det finnes eldre: hentes av seg selv når den kommer til syne, som på iPhone
    @ViewBuilder private func flereRad(_ antall: Int) -> some View {
        if isSearchActive, mail.flereTreff {
            Group {
                if mail.henterFlere || mail.isSearching {
                    ProgressView().controlSize(.small).accessibilityLabel("Henter flere treff")
                } else {
                    Button("Hent flere", systemImage: "arrow.down", action: hentFlere).buttonStyle(.borderless)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 32)
            .selectionDisabled()
            .id("flere-\(antall)-\(mail.isSearching)")
            .onAppear(perform: hentFlere)
        }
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

    /// Søketeksten = boblene + det som står skrevet etter dem
    private func settSammenSøk() {
        let ny = SokeBobler.sett(bobler.map(\.tekst), fritekst)
        if search != ny { search = ny }
    }

    private var errorLines: [(id: UUID, text: String)] {
        mail.accountErrors.compactMap { id, text in
            accounts.account(id).map { (id: id, text: "\($0.label): \(text)") }
        }.sorted { $0.text < $1.text }
    }

    private var title: String {
        switch mail.scope {
        case .all: return "Innboks"
        case .unread: return "Ulest"
        case .flagged: return "Festet"
        case .snoozed: return "Utsatt"
        case .vip: return "VIP"
        case .folder(let f): return f.title
        case .account(let id): return accounts.account(id)?.label ?? "Innboks"
        case .filter(let id): return settings.filter(id)?.name ?? "Filter"
        case .egenMappe(_, let navn): return navn.split(separator: "/").last.map(String.init) ?? navn
        }
    }

    private var subtitle: String {
        let name = mail.accountFilter.flatMap { accounts.account($0)?.label } ?? "Alle kontoer"
        let unread = items.filter { !$0.isSeen }.count
        return unread > 0 ? "\(name) · \(unread) uleste" : name
    }

    // MARK: Handlinger

    /// Apples egne sveip-handlinger (samme som Mail på Mac). Med «Gjør handlingen med en gang»
    /// vises bare den første handlingen, og den utføres idet du slipper (Tor 3.12.2026).
    private func sveip(_ item: MailItem) -> MacSveip<some View> {
        MacSveip(direkte: settings.directSwipe,
                 venstre: settings.swipeLeftFirst, venstre2: settings.swipeLeftSecond,
                 høyre: settings.swipeRightFirst, høyre2: settings.swipeRightSecond,
                 knapp: { swipeButton($0, item) },
                 vist: { action, synlig in
                     if synlig {
                         venter = (item.id, action)
                         if !fingreNede { utførVenter() }
                     } else if venter?.id == item.id {
                         venter = nil
                     }
                 })
    }

    /// Sveip på en samtale gjelder hele samtalen, som på iPhone. Før ble bare den nyeste snudd: en rad som var ulest på
    /// grunn av en eldre e-post, ble stående ulest (kontroll 22.12.2026)
    private func byttLest(_ rad: MailItem) {
        let alle = expanded([rad]).filter { $0.isSeen == rad.isSeen }
        Task { for m in alle { await mail.toggleSeen(m) } }
    }

    private func byttFestet(_ rad: MailItem) {
        let alle = expanded([rad])
        let mål = rad.isFlagged ? alle.filter(\.isFlagged) : [alle.first { $0.id == rad.id } ?? rad]
        Task { for m in mål { await mail.toggleFlag(m) } }
    }

    private func utførVenter() {
        guard let v = venter else { return }
        venter = nil
        let id = v.id, action = v.action
        // Raden, ikke bare e-posten: den er ulest/festet når noe i samtalen er det
        guard let item = threads.rows.first(where: { $0.id == id }) ?? mail.item(id) else { return }
        switch action {
        case .archive: state.fjern(expanded([item]), glid: false) { await mail.archive($0) }
        case .trash: state.fjern(expanded([item]), glid: false) { await mail.trash($0) }
        case .toggleRead:
            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
            byttLest(item)
            withAnimation(.snappy) { lukk[id, default: 0] += 1 }
        case .flag:
            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
            byttFestet(item)
            withAnimation(.snappy) { lukk[id, default: 0] += 1 }
        case .snooze:
            state.snoozing = item
            lukk[id, default: 0] += 1
        default: break
        }
    }

    /// Ser bare på styreflaten (svelger ingenting): når slipper fingrene?
    private func følgFingre() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { e in
            switch e.phase {
            case .began, .mayBegin, .changed: fingreNede = true
            case .ended, .cancelled:
                fingreNede = false
                if settings.directSwipe, venter != nil {
                    // Gi systemet et øyeblikk til å legge knappen i ro først
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { utførVenter() }
                }
            default: break
            }
            return e
        }
    }

    @ViewBuilder
    private func swipeButton(_ action: SwipeAction, _ item: MailItem) -> some View {
        switch action {
        case .none:
            EmptyView()
        case .archive:
            Button(role: .destructive) { state.fjern(expanded([item]), glid: false) { await mail.archive($0) } } label: { Label("Arkiver", systemImage: "archivebox.fill") }
                .tint(Theme.archive)
        case .trash:
            Button(role: .destructive) { state.fjern(expanded([item]), glid: false) { await mail.trash($0) } } label: { Label("Slett", systemImage: "trash.fill") }
                .tint(.red)
        case .toggleRead:
            Button { byttLest(item) } label: {
                Label(item.isSeen ? "Ulest" : "Lest", systemImage: item.isSeen ? "envelope.badge.fill" : "envelope.open.fill")
            }
            .tint(Theme.accent)
        case .flag:
            Button { byttFestet(item) } label: {
                Label(item.isFlagged ? "Løsne" : "Fest", systemImage: item.isFlagged ? "pin.slash.fill" : "pin.fill")
            }
            .tint(Theme.flag)
        case .snooze:
            Button { state.snoozing = item } label: { Label("Utsett", systemImage: "clock.fill") }
                .tint(.purple)
        case .move, .task:
            EmptyView()
        }
    }

    @ViewBuilder
    private func menu(for selected: [MailItem]) -> some View {
        if let item = selected.first, selected.count == 1 {
            Button("Svar") { compose(item) { .reply(item, $0, all: false) } }
            Button("Svar alle") { compose(item) { .reply(item, $0, all: true) } }
            Button("Videresend") { compose(item) { .forward(item, $0) } }
            Divider()
            Menu("Utsett") {
                if mail.snoozeDate(for: item) != nil {
                    Button("Avbryt utsettelse") { mail.unsnooze(item) }
                } else {
                    ForEach(SnoozeOption.options()) { option in
                        Button("\(option.title) (\(option.whenText))") { mail.snooze(item, until: option.date) }
                    }
                }
            }
        }
        if let item = selected.first, selected.count == 1 {
            Divider()
            Button("Lag regel for \(item.senderName)") { state.ruleBuilderItem = item }
            // Forslag 20.12.2026: VIP-avsender
            Button(VipDemp.shared.erVip(item) ? "Fjern \(item.senderName) fra VIP" : "Legg \(item.senderName) til VIP",
                   systemImage: VipDemp.shared.erVip(item) ? "star.slash" : "star") { VipDemp.shared.byttVip(item) }
            if mail.scope == .folder(.junk) {
                Button("Ikke spam") { mail.ikkeSpam(item, samtale: expanded([item])) }
            }
            // Alt i Fiken: valget er borte, som på iPhone – aldri samme faktura to ganger (fl-brev-01)
            if Fiken.sentDate(item) == nil, Fiken.looksLikeInvoice(item) || !settings.fikenAddress.isEmpty {
                Button("Send til Fiken") { Task { await mail.sendToFiken(item) } }
            }
            Divider()
        }
        let alle = expanded(selected)
        if !alle.isEmpty {
            Button(alle.allSatisfy(\.isSeen) ? "Merk som ulest" : "Merk som lest") {
                let target = !alle.allSatisfy(\.isSeen)
                Task { for i in alle where i.isSeen != target { await mail.toggleSeen(i) } }
            }
            Button(alle.allSatisfy(\.isFlagged) ? "Løsne" : "Fest") {
                let target = !alle.allSatisfy(\.isFlagged)
                Task { for i in alle where i.isFlagged != target { await mail.toggleFlag(i) } }
            }
            if alle.count == 1, let én = alle.first { FlaggfargeMeny(item: én) }
            // Forslag 20.12.2026: demp samtalen (ingen varsler for nye svar)
            Button(alle.contains(where: VipDemp.shared.erDempet) ? "Opphev demping" : "Demp samtalen",
                   systemImage: alle.contains(where: VipDemp.shared.erDempet) ? "bell" : "bell.slash") { VipDemp.shared.byttDemp(alle) }
            // Flytt til mappe og Til innboks, som på iPhone (skisse 2, Tor 12.12.2026).
            // Mappene er kontoens, så menyen vises når alt som er valgt ligger i samme konto og mappe.
            if let første = alle.first, alle.allSatisfy({ $0.accountID == første.accountID && $0.folder == første.folder }) {
                Menu("Flytt til mappe") {
                    MacFlyttValg(mapper: state.mapper[første.accountID], unntatt: første.folder) { mappe in
                        state.fjern(alle, som: .move) { await mail.move($0, to: mappe) }
                    }
                }
            }
            if alle.allSatisfy({ MailStore.isArchived($0) }) {
                Button("Til innboks") {
                    state.fjern(alle, som: .move) { await mail.moveToInbox($0) }
                }
            }
            Divider()
            Button("Arkiver") {
                state.fjern(alle) { await mail.archive($0) }
            }
            Button("Slett", role: .destructive) {
                state.fjern(alle, som: .trash) { await mail.trash($0) }
            }
        }
    }

    /// Innholdet hentes for e-posten du høyreklikket – før ble sitat og vedlegg tatt fra den som var markert
    private func compose(_ item: MailItem, _ make: @escaping (Message?) -> ComposeContext) {
        Task {
            guard let message = await mail.hentForSkriving(item, feiltekst: "Fikk ikke hentet e-posten") else { return }
            openWindow(id: "compose", value: state.newCompose(make(message)))
        }
    }
}

// MARK: Rad

struct MacMessageRow: View {
    let item: MailItem
    /// Antall e-poster i samtalen (1 = ikke en samtale)
    var count = 1
    /// «Luft mellom e-postene» i Innstillinger
    var luft = ListeLuft()
    /// Gjøremålet e-posten er koblet til: poengene vises på raden (Tor 3.12.2026)
    var task: GjorelisteAPI.LinkedTask? = nil
    enum FikenTilstand: Equatable {
        case ingen, kan, sendt(Date), hytte(String)
        static func hytteNavn(_ h: String) -> String { h == "granholtet" ? "Granholtet" : h == "lillebu" ? "Lillebu" : h.capitalized }
    }
    var fiken: FikenTilstand = .ingen
    var onFiken: () -> Void = {}
    /// Sendingen til Fiken pågår: knappen slås av, som på iPhone (gjennomgang 12.12.2026)
    var fikenSender = false
    let account: Account?
    var showAccount: Bool
    var showRecipient = false
    var snoozedUntil: Date?
    /// Filnavnene på vedleggene i e-posten/samtalen
    var vedlegg: [String] = []
    /// Søppelpost: liten «Ikke spam»-knapp til venstre på raden (Tor 7.12.2026)
    var onIkkeSpam: (() -> Void)? = nil
    /// Merket «Ikke spam»: grønt hakemerke i stedet for knappen
    var ikkeSpamMerket = false
    /// Flere svar på møteinvitasjoner fra samme person samme dag: «Kanskje på 6 møter» (Tor 16.12.2026, som på iPhone)
    var svar: (tittel: String, linje: String)? = nil

    /// I et søk: egne e-poster viser «Til: …» eller «Kladd: …», som på iPhone
    var iSok = false
    /// I et søk: teksten rundt treffet, eller hvilket vedlegg ordet står i, som på iPhone
    var utdrag: String? = nil

    private var name: String { showRecipient ? item.recipientName : (iSok ? item.navnISok : nil) ?? item.senderName }
    private var fikenMerke: FikenILista.Tilstand? {
        switch fiken {
        case .ingen: return nil
        case .kan: return fikenSender ? .sender : .kan
        case .sendt(let dato): return .sendt(dato)
        case .hytte(let navn): return .hytte(navn)
        }
    }
    @ObservedObject private var vipDemp = VipDemp.shared
    /// Magasin (Tor 13.12.2026): emnet i serif, to linjer forhåndsvisning og litt mer luft
    @Environment(\.brevMagasin) private var magasin

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            // Liten, ikon uten tekst, til venstre – som på iPhone (Tor 7.12.2026)
            if let onIkkeSpam {
                Button(action: onIkkeSpam) {
                    Image(systemName: ikkeSpamMerket ? "checkmark" : "tray.and.arrow.down")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(ikkeSpamMerket ? Color.white : Color.green)
                        .frame(width: 24, height: 24)
                        .background(ikkeSpamMerket ? Color.green : Color.green.opacity(0.15), in: Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .frame(maxHeight: .infinity)
                .help("Ikke spam – flytter e-posten til innboksen, og e-post fra avsenderen havner der i framtiden")
                .accessibilityLabel("Ikke spam")
            }
            Circle()
                .fill(item.isSeen ? Color.clear : Theme.unreadDot)
                .frame(width: 8, height: 8)
                .padding(.top, 6)
            Avatar(name: name, key: showRecipient ? name : (item.senderAddress.isEmpty ? name : item.senderAddress), size: 34)
                .overlay(alignment: .bottomTrailing) {
                    if showAccount, let account {
                        Circle().fill(account.color).frame(width: 10, height: 10)
                            .overlay(Circle().stroke(.background, lineWidth: 1.5))
                            .offset(x: 2, y: 2)
                    }
                }
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(name)
                        .fontWeight(item.isSeen ? .regular : .semibold)
                    Spacer(minLength: 4)
                    if let task { PoengMerke(task: task) }
                    if vipDemp.erVip(item) { Image(systemName: "star.fill").font(.caption).foregroundStyle(.yellow).help("VIP") }
                    if vipDemp.erDempet(item) { Image(systemName: "bell.slash").font(.caption).foregroundStyle(.secondary).help("Samtalen er dempet") }
                    if item.erViktig { ViktigMerke() }
                    if item.erAutosvar { AutosvarMerke() }
                    if item.isFlagged { FestMerke(item: item) }
                    if let snoozedUntil {
                        Label(SnoozeOption.describe(snoozedUntil), systemImage: "clock")
                            .font(.caption).foregroundStyle(.purple)
                        VedleggMerke(navn: vedlegg)
                    } else {
                        if count > 1 {
                            Text("\(count)")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 5)
                                .background(.quaternary, in: Capsule())
                                .accessibilityLabel("\(count) e-poster i samtalen")
                        }
                        VedleggMerke(navn: vedlegg)
                        Text(DateText.list(item.date))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(svar?.tittel ?? item.subject)
                        .font(magasin ? Magasin.serif(16, item.isSeen ? .regular : .medium) : .callout)
                        .fontWeight(item.isSeen ? .regular : .medium)
                        .lineLimit(magasin ? 2 : 1)
                    if let fikenMerke {
                        Spacer(minLength: 0)
                        FikenILista(tilstand: fikenMerke, send: onFiken)
                    }
                }
                if let account, account.inboxHidden, item.folder == "INBOX" {
                    SkjultInnboksMerke(konto: account.label)
                }
                Text(svar?.linje ?? utdrag ?? item.preview.flatMap { $0.isEmpty ? nil : $0 } ?? " ")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(svar != nil ? nil : (magasin ? 2 : 1))
            }
        }
        .padding(.vertical, luft.macRad + (magasin ? 3 : 0))
    }
}

// MARK: Angre sending

struct MacUndoSendBar: View {
    @EnvironmentObject var mail: MailStore

    var body: some View {
        // «Arkivert · Angre», «Slettet · Angre» og «Ikke spam · alltid fra … · Angre», som på iPhone.
        // Før 12.12.2026 viste Macen boblen bare for «Ikke spam», så arkiver og slett kunne ikke angres.
        if mail.pendingSend == nil, let bobla = mail.undoBubble {
            HStack(spacing: 12) {
                // Teksten brytes i stedet for å kuttes (Tor 13.12.2026, skisse gj-27)
                Text(bobla.text).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                // ⌘Z går via Rediger → Angre (BrevCommands), som angrer arkiver, slett og «Ikke spam»,
                // men tekst først når markøren står i et tekstfelt (Tor 13.12.2026, skisse gj-27)
                Button("Angre") { withAnimation(.snappy) { mail.undoRemoval() } }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .glassEffect(.regular, in: .capsule)
            .padding(.bottom, 12)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
        if let pending = mail.pendingSend {
            TimelineView(.periodic(from: .now, by: 0.25)) { timeline in
                let left = max(0, Int(ceil(pending.deadline.timeIntervalSince(timeline.date))))
                HStack(spacing: 12) {
                    Text("Sender om \(left) s").foregroundStyle(.secondary).monospacedDigit()
                    // Påminn meg hvis ingen svarer, rett fra boblen (Tor 15.12.2026)
                    FolgOppKnapp(entryID: pending.entryID)
                        .controlSize(.small)
                    Button("Angre sending") { withAnimation(.snappy) { mail.undoSend() } }
                        .keyboardShortcut("z")
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .glassEffect(.regular, in: .capsule)
                .padding(.bottom, 12)
            }
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}


/// Sveip med Apples egne `swipeActions`. Direkte: bare første handling, og den gjøres idet du slipper
/// (krever macOS 27 for å vite når knappen vises; ellers vanlig sveip med knapper).
struct MacSveip<Knapp: View>: ViewModifier {
    let direkte: Bool
    let venstre: SwipeAction, venstre2: SwipeAction
    let høyre: SwipeAction, høyre2: SwipeAction
    let knapp: (SwipeAction) -> Knapp
    let vist: (SwipeAction, Bool) -> Void

    func body(content: Content) -> some View {
        if direkte, #available(macOS 27, *) {
            content
                .swipeActions(edge: .trailing, allowsFullSwipe: venstre != .none) {
                    knapp(venstre)
                } onPresentationChanged: { vist(venstre, $0) }
                .swipeActions(edge: .leading, allowsFullSwipe: høyre != .none) {
                    knapp(høyre)
                } onPresentationChanged: { vist(høyre, $0) }
        } else {
            content
                .swipeActions(edge: .trailing, allowsFullSwipe: venstre != .none) {
                    knapp(venstre)
                    if !direkte { knapp(venstre2) }
                }
                .swipeActions(edge: .leading, allowsFullSwipe: høyre != .none) {
                    knapp(høyre)
                    if !direkte { knapp(høyre2) }
                }
        }
    }
}


/// Kontoens mapper som menyvalg (skisse 2, Tor 12.12.2026). Samme liste i høyreklikkmenyen i lista og
/// bak «Flytt» i leseren – de samme mappene som «Flytt til» viser på iPhone.
struct MacFlyttValg: View {
    let mapper: [String]?
    /// Mappa e-posten alt ligger i
    let unntatt: String
    let velg: (String) -> Void

    var body: some View {
        // Innboks øverst – serveren lister den ikke blant mappene (Tor 21.12.2026, som på iPhone)
        if unntatt.uppercased() != "INBOX" {
            Button("Innboks") { velg("INBOX") }
            Divider()
        }
        if let mapper {
            ForEach(mapper.filter { $0 != unntatt }, id: \.self) { mappe in
                Button(mappe) { velg(mappe) }
            }
        } else {
            Text("Henter mappene – prøv igjen om litt")
        }
    }
}

/// Arkivering/sletting med tastatur eller meny (Tor 3.12.2026): raden farges grønn (arkiv) eller rød (slett)
/// med ikonet til høyre, mens innholdet glir ut til venstre og blekner – så krymper raden bort.
struct UtgangsAnimasjon: ViewModifier {
    let handling: SwipeAction?

    func body(content: Content) -> some View {
        let aktiv = handling != nil
        let farge: Color = handling == .trash ? .red : handling == .move ? .indigo : Theme.archive
        content
            .offset(x: aktiv ? -90 : 0)
            .opacity(aktiv ? 0 : 1)
            .background {
                if aktiv {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(farge)
                        .overlay(alignment: .trailing) {
                            Image(systemName: handling == .trash ? "trash.fill" : handling == .move ? "folder.fill" : "archivebox.fill")
                                .font(.title3.weight(.semibold))
                                .foregroundStyle(.white)
                                .padding(.trailing, 18)
                        }
                        .padding(.horizontal, -6)
                        .transition(.opacity)
                }
            }
    }
}


/// Linja med ett gjøremål øverst i lista (Tor 4.12.2026): klikk på teksten = åpne i Gjøreliste,
/// avkrysningsboksen = huk av. «…» har Vis en annen, tommel opp/ned og Skjul linja.
struct MacNesteGjoremalRad: View {
    let oppgave: GjorelisteAPI.NesteOppgave
    @ObservedObject private var neste = NesteGjoremalStore.shared
    @AppStorage(NesteGjoremalStore.visKey) private var vis = true
    @State private var hukket = false

    var body: some View {
        HStack(spacing: 8) {
            Button(action: huk) {
                Image(systemName: hukket ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(hukket ? Color.green : Color.accentColor)
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(.borderless)
            .help("Huk av")
            .accessibilityLabel("Huk av «\(oppgave.t)»")

            Button { neste.apne() } label: {
                VStack(alignment: .leading, spacing: 1) {
                    Text(oppgave.t).fontWeight(.medium).strikethrough(hukket)
                    Label(NesteGjoremalStore.undertekst(oppgave), systemImage: NesteGjoremalStore.symbol(oppgave))
                        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Åpne i Gjøreliste")

            Menu {
                meny
            } label: { Image(systemName: "ellipsis.circle") }
            .accessibilityLabel("Flere valg").help("Flere valg")
            .menuStyle(.borderlessButton)
            .fixedSize()
        }
        .padding(.vertical, 3)
        .contextMenu { meny }
    }

    @ViewBuilder private var meny: some View {
        Button("Gjort", action: huk)
        Button("Åpne i Gjøreliste") { neste.apne() }
        Button("Vis en annen") { Task { await neste.annen() } }
        Divider()
        Section("Hjelper dette valget deg i gang?") {
            Button { neste.gi(tommel: 1) } label: {
                Label("Ja", systemImage: neste.tommel == 1 ? "hand.thumbsup.fill" : "hand.thumbsup")
            }
            Button { neste.gi(tommel: -1) } label: {
                Label("Nei", systemImage: neste.tommel == -1 ? "hand.thumbsdown.fill" : "hand.thumbsdown")
            }
        }
        Divider()
        Button("Skjul linja") { vis = false }
    }

    private func huk() {
        guard !hukket else { return }
        withAnimation(.snappy) { hukket = true }
        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
        Task {
            try? await Task.sleep(for: .milliseconds(450))
            await neste.gjort()
            hukket = false
        }
    }
}

/// «Gjort · +20 p · Angre» i noen sekunder etter avhukingen (Mac har ingen boble nederst)
struct MacGjortLinje: View {
    let tittel: String
    @EnvironmentObject var tasks: TaskStore

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).font(.title3)
            VStack(alignment: .leading, spacing: 1) {
                Text(tittel).fontWeight(.medium).strikethrough().foregroundStyle(.secondary)
                Text(tasks.doneTekst).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Button("Angre") { Task { await tasks.undoDone() } }
        }
        .padding(.vertical, 3)
    }
}


/// Én e-post du venter svar på (Tor 2.12.2026). Brukes både i «Venter på svar» øverst i innboksen og i
/// mappen «Venter på svar» i sidemenyen (Tor 17.12.2026) – samme rad begge steder.
struct MacOppfolgingRad: View {
    let o: Oppfolging
    @EnvironmentObject var state: MacState
    @EnvironmentObject var mail: MailStore
    @ObservedObject private var oppfolging = OppfolgingStore.shared
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: o.isDue ? "bell.badge" : "bell").foregroundStyle(o.isDue ? .orange : Theme.accent)
            VStack(alignment: .leading, spacing: 1) {
                Text(o.isDue ? "Ingen svar fra \(o.to)" : "Til \(o.to)").fontWeight(.medium)
                Text(o.subject.isEmpty ? "(uten emne)" : o.subject)
                    .font(.callout).foregroundStyle(.secondary)
                if !o.isDue {
                    Text("Minner deg \(o.due.formatted(.dateTime.weekday(.wide).day().month(.wide).hour().minute()))")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            Button("Følg opp") {
                openWindow(id: "compose", value: state.newCompose(o.composeContext))
                oppfolging.snooze(o.id, until: Date().addingTimeInterval(3 * 86400))
            }
            Menu {
                Button("Om 2 dager") { oppfolging.snooze(o.id, until: Date().addingTimeInterval(2 * 86400)) }
                Button("Om 1 uke") { oppfolging.snooze(o.id, until: Date().addingTimeInterval(7 * 86400)) }
                Divider()
                Button("Ferdig – trenger ikke svar") { mail.kladdAngre = oppfolging.ferdigMedAngre(o.id) }
            } label: { Image(systemName: "ellipsis.circle") }
            .accessibilityLabel("Flere valg").help("Flere valg")
            .menuStyle(.borderlessButton)
            .fixedSize()
        }
        .padding(.vertical, 3)
    }
}

/// Mappen «Venter på svar» (Tor 17.12.2026, skissen han valgte): alt du har bedt Brev minne deg på,
/// først det som har gått ut
struct MacOppfolgingView: View {
    @ObservedObject private var oppfolging = OppfolgingStore.shared

    var body: some View {
        List {
            ForEach(oppfolging.all.sorted { $0.due < $1.due }) { o in MacOppfolgingRad(o: o) }
        }
        .listStyle(.inset)
        .overlay {
            if oppfolging.all.isEmpty {
                ContentUnavailableView("Ingen venter på svar", systemImage: "bell",
                                       description: Text("Velg «Påminn meg hvis ingen svarer» når du sender."))
            }
        }
        .task { await oppfolging.synk(tving: true) }
        .navigationTitle("Venter på svar")
        .navigationSubtitle(oppfolging.all.isEmpty ? "" : "\(oppfolging.all.count) e-poster")
    }
}
