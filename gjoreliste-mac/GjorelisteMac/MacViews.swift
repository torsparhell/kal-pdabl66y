import Felles
import SwiftUI
import AppKit
import UserNotifications

/// Appens grønne farge, den samme som på iPhone.
/// Grønnfargen for tekst og symboler: lysere i mørk modus, ellers er den vanskelig å lese på mørk bunn
let accent = Color(nsColor: NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
    ? NSColor(srgbRed: 0.18, green: 0.59, blue: 0.45, alpha: 1) : NSColor(srgbRed: 0.12, green: 0.42, blue: 0.33, alpha: 1) })
/// Den mørke grønne bak hvit tekst, lik i lys og mørk modus
let accentFyll = Color(red: 0.12, green: 0.42, blue: 0.33)

// MARK: - Listene i sidepanelet

enum MacListe: Hashable {
    case idag, gjoremal, husarbeid, senereIDag, lagtBort, gjort, venter, prosjekt(String)

    /// Navnet lista lagres under, så den er valgt neste gang appen åpnes (samme navn som SideList på iPhone)
    var lagret: String {
        switch self {
        case .idag: return "idag"
        case .gjoremal: return "gjoremal"
        case .husarbeid: return "husarbeid"
        case .senereIDag: return "senereIDag"
        case .lagtBort: return "lagtBort"
        case .gjort: return "gjort"
        case .venter: return "venter"
        case .prosjekt(let k): return "p:" + k
        }
    }
    init?(lagret s: String) {
        if s.hasPrefix("p:") { self = .prosjekt(String(s.dropFirst(2))); return }
        guard let l = Self.faste.first(where: { $0.lagret == s }) else { return nil }
        self = l
    }

    /// Listene med fast plass (⌘1–⌘7). «I morgen» og «Senere» er slått sammen til «Lagt bort» (Tor 12.12.2026).
    /// Venter (⌘7) kom til 13.12.2026 (skisse fg-gjoreliste-07). «Gjort i dag» og «Gjort» er slått sammen
    /// til én side «Gjort» (⌘6) samme dag, så ⌘8 er borte.
    static let faste: [MacListe] = [.idag, .gjoremal, .husarbeid, .senereIDag, .lagtBort, .gjort, .venter]

    @MainActor var title: String {
        switch self {
        case .idag: return "I dag"
        case .gjoremal: return "Gjøremål"
        case .husarbeid: return "Husarbeid"
        case .senereIDag: return "Senere i dag"
        case .lagtBort: return "Lagt bort"
        case .gjort: return "Gjort"
        case .venter: return "Venter"
        case .prosjekt(let k): return Store.shared.projects[k] ?? k
        }
    }
    var symbol: String {
        switch self {
        case .idag: return "sun.max"
        case .gjoremal: return "checklist"
        case .husarbeid: return "house"
        case .senereIDag: return "clock"
        case .lagtBort: return "tray"
        case .gjort: return "checkmark.circle"
        case .venter: return "person.2.wave.2"
        case .prosjekt: return "folder"
        }
    }
}

// MARK: - Hovedvinduet: lister | oppgaver | oppgaven

struct MacMainView: View {
    @ObservedObject private var radVakt = RadVakt.shared
    /// Bytter raden når lista har gitt den for liten høyde (se `RadHoyde`)
    private func hoyde(_ id: String) -> RadHoyde { RadHoyde(id: id, nr: radVakt.nr[id] ?? 0) }
    @EnvironmentObject var store: Store
    @EnvironmentObject var ui: MacUI
    /// Huskes til neste gang, som på iPhone (Tor 13.12.2026: aldri bytt hvor på siden han ser når appen åpner)
    @AppStorage("gjoreliste.extra") private var extra = 0
    /// ⌘F setter markøren i søkefeltet (funksjonsgjennomgang 12.12.2026)
    @FocusState private var sokFokus: Bool
    /// Alle prosjektene i sidepanelet, eller bare de to største (Tor 21.12.2026)
    @AppStorage("gjoreliste.visAlleProsjekter") private var visAlleProsjekter = false
    /// Pausespillene i høyre rute når ingen oppgave er valgt (Tor 21.12.2026)
    @State private var visSpill = false
    /// «Dagens hjemmeting» vist selv om kalenderen sier møte/kontor
    @State private var visHjemmeLikevel = false
    /// Oppgaven fra en lenke mens plakaten er oppe: vises i et ark over plakaten, som på iPhone
    @State private var plakatOppgave: PlakatOppgave?
    private struct PlakatOppgave: Identifiable { let id: String }

    var body: some View {
        Group {
            if let p = store.plakat {
                PlakatView(plakat: p, oppgaver: store.plakatOppgaver.map { ($0.id, $0.t) },
                           gjort: { id in if let t = store.tasks.first(where: { $0.id == id }) { Task { await store.complete(t) } } },
                           apne: { id in plakatOppgave = PlakatOppgave(id: id) },
                           taNed: { withAnimation(.snappy) { store.settPlakat(nede: true) } })
                    .sheet(item: $plakatOppgave) { o in plakatArk(o.id) }
                    .toolbar {
                        ToolbarItem(placement: .primaryAction) {
                            Button { ui.showNew = true } label: { Label("Ny oppgave", systemImage: "plus") }
                        }
                    }
            } else {
                delt
            }
        }
        // Et vindu viser ett ark om gangen: står oppgaven i arket over plakaten, viser det arket datovelgeren selv
        .modifier(LeggBortDatoArk(aktiv: plakatOppgave == nil))
        .sheet(isPresented: $ui.showNew) { MacNewTaskSheet().environmentObject(store) }
        .sheet(isPresented: $ui.showSort) { SorteringView().environmentObject(store) }
        .overlay(alignment: .bottom) {
            BunnBobler { MacUndoBanner(item: $0) }
        }
        .task { await ticker() }
        .onAppear { apneLenke() }
        .onChange(of: store.openTaskId) { _, _ in apneLenke() }
        .onChange(of: store.tasks.count) { _, _ in apneLenke() }
        .onChange(of: ui.fokuserSok) { _, _ in sokFokus = true }
    }

    /// Samme oppgaverute som til høyre i vinduet, i et ark. Lukkes når oppgaven krysses av eller strykes, så angre-boblen synes.
    private func plakatArk(_ id: String) -> some View {
        let t = store.tasks.first { $0.id == id }
        return NavigationStack {
            MacDetailView(taskId: id)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Lukk") { plakatOppgave = nil }
                    }
                }
        }
        .environmentObject(store)
        .environmentObject(ui)
        .frame(minWidth: 520, idealWidth: 560, minHeight: 520, idealHeight: 640)
        // «Ikke nå» → «Velg dato» i arket: før hang datovelgeren bare på hovedvinduet, som alt viste dette arket, så
        // ingenting skjedde (kontroll 26.12.2026). iPhone har det samme i oppgavearket.
        .modifier(LeggBortDatoArk())
        .onChange(of: t?.done == true || t?.dropped == true) { _, ferdig in if ferdig { plakatOppgave = nil } }
    }

    private var delt: some View {
        NavigationSplitView {
            sidebar
                .navigationSplitViewColumnWidth(min: 230, ideal: 270, max: 340)
        } content: {
            content
                .navigationSplitViewColumnWidth(min: 470, ideal: 520)
        } detail: {
            if let id = ui.selectedId, store.tasks.contains(where: { $0.id == id }) {
                MacDetailView(taskId: id).id(id)
            } else if visSpill {
                // Pausespill (Tor 21.12.2026): felles kode i felles/Pausespill
                PausespillView(farge: accent)
                    .toolbar {
                        ToolbarItem(placement: .primaryAction) {
                            Button { visSpill = false } label: { Label("Lukk spillene", systemImage: "xmark") }
                                .help("Lukk spillene")
                        }
                    }
            } else {
                // Tom rute (Tor 21.12.2026): klikk i tomt område i lista eller trykk Esc for å komme hit
                VStack(spacing: 14) {
                    Image(systemName: "checkmark.circle").font(.largeTitle).foregroundStyle(accent)
                    Text("Velg en oppgave for å se den her").font(.title3)
                    Text("Eller ta en kort pause").foregroundStyle(.secondary)
                    Button { visSpill = true } label: {
                        KnappEtikett(tekst: "Pausespill", symbol: "puzzlepiece", hoyde: 22)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                    .padding(.top, 4)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .onChange(of: ui.selectedId) { _, ny in if ny != nil { visSpill = false } }
    }

    /// gjoreliste://task/<id> (f.eks. fra Brev): vis lista oppgaven ligger i og marker den.
    /// Venter til oppgavene er lastet hvis lenken kom ved oppstart.
    private func apneLenke() {
        guard let id = store.openTaskId, let t = store.tasks.first(where: { $0.id == id }) else { return }
        store.openTaskId = nil
        let has: ([TaskRow]) -> Bool = { $0.contains { $0.id == id } }
        let liste: MacListe
        if t.done == true || t.dropped == true { liste = .gjort }
        else if has(store.todoList().filter { !store.isChore($0) }) { liste = .gjoremal }
        else if store.isChore(t) { liste = .husarbeid }
        else if has(store.laterToday()) { liste = .senereIDag }
        else if has(store.lagtBortList()) { liste = .lagtBort }
        else { liste = .prosjekt(t.p ?? "inn") }
        ui.search = ""
        ui.liste = liste
        ui.selectedId = id
        if store.plakat != nil { plakatOppgave = PlakatOppgave(id: id) }
        NSApp.activate()
    }

    // MARK: Sidepanelet

    private var sidebar: some View {
        List(selection: $ui.liste) {
            Section {
                MacHero()
                    .selectionDisabled()
                    .listRowSeparator(.hidden)
            }
            // Tallene regnes ut én gang, uten sortering (feiljakt 12.12.2026)
            let tall = store.sideTall()
            Section("Lister") {
                sideRow(.idag, tall.idag)
                sideRow(.gjoremal, tall.gjoremal)
                sideRow(.husarbeid, tall.husarbeid)
                if tall.senere > 0 { sideRow(.senereIDag, tall.senere) }
                sideRow(.lagtBort, tall.lagtBort)
                // «Gjort i dag» og «Gjort» er slått sammen: dagens øverst, historikken under (Tor 13.12.2026)
                sideRow(.gjort, tall.gjort)
                // Venter, som fanen på nettsiden (Tor 13.12.2026, skisse fg-gjoreliste-07)
                VenterSideLabel().tag(MacListe.venter)
            }
            let prosjekter = store.projects.keys.sorted { (store.projects[$0] ?? $0) < (store.projects[$1] ?? $1) }
                .map { ($0, tall.prosjekt[$0] ?? 0) }.filter { $0.1 > 0 }
            if !prosjekter.isEmpty {
                // Bare de to største prosjektene, resten bak «Vis alle prosjekter» (Tor 21.12.2026: «Denne massive
                // listen … er too much»). Et valgt prosjekt vises alltid. Valget huskes.
                let topp = Set(prosjekter.sorted { $0.1 > $1.1 }.prefix(2).map(\.0))
                let valgt: String? = { if case .prosjekt(let k) = ui.liste { return k } else { return nil } }()
                let synlige = visAlleProsjekter ? prosjekter : prosjekter.filter { topp.contains($0.0) || $0.0 == valgt }
                Section("Prosjekter") {
                    ForEach(synlige, id: \.0) { k, n in sideRow(.prosjekt(k), n) }
                    if prosjekter.count > synlige.count || visAlleProsjekter, prosjekter.count > 2 {
                        Button { withAnimation(.snappy) { visAlleProsjekter.toggle() } } label: {
                            Label(visAlleProsjekter ? "Vis færre" : "Vis alle prosjekter (\(prosjekter.count - synlige.count) til)",
                                  systemImage: visAlleProsjekter ? "chevron.up" : "chevron.down")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .selectionDisabled()
                    }
                }
            }
        }
        .listStyle(.sidebar)
    }

    private func sideRow(_ l: MacListe, _ n: Int) -> some View {
        Label(l.title, systemImage: l.symbol)
            .badge(n)
            .tag(l)
            .dropDestination(for: String.self) { ids, _ in
                let ts = ids.compactMap { id in store.tasks.first { $0.id == id } }
                guard !ts.isEmpty else { return false }
                // Husarbeid og «Senere i dag» kan ikke ta imot oppgaver: slippet godtas ikke (12.12.2026)
                switch l {
                case .husarbeid, .senereIDag: return false
                default: break
                }
                Task { for t in ts { await flytt(t, til: l) } }
                return true
            }
    }

    private func flytt(_ t: TaskRow, til l: MacListe) async {
        switch l {
        case .idag, .gjoremal: await store.bringBack(t)
        case .lagtBort: await store.ikkeNaa(t)
        case .gjort: await store.complete(t)
        case .prosjekt(let k): await store.setProject(t, k)
        case .husarbeid, .senereIDag, .venter: break
        }
    }

    // MARK: Midten

    private var content: some View {
        let l = ui.liste ?? .idag
        let soker = !ui.search.trimmingCharacters(in: .whitespaces).isEmpty
        return List(selection: $ui.selectedId) {
            // Søk leter i alle oppgavene, også gjort og strøket, som på iPhone og nettsiden
            // (før bare i lista som var valgt – funksjonsgjennomgang 12.12.2026)
            if soker {
                sokeresultat
            } else {
            switch l {
            case .idag:
                todaySections
            case .gjoremal:
                rows(store.todoList().filter { !store.isChore($0) }, leadFirst: store.settings.forste_stor, empty: "Alt er gjort. Ta fri.")
            case .husarbeid:
                rows(store.husarbeidListe(), empty: "Ikke noe husarbeid nå.")
            case .senereIDag:
                rows(store.laterToday(), empty: "Ingenting senere i dag.")
            case .lagtBort:
                rows(store.lagtBortList(), empty: "Ingenting er lagt bort.")
            case .gjort:
                // Dagens gjort øverst, så historikken per dag. Radene velges med .tag, som de andre listene.
                GjortSeksjoner()
            case .venter:
                VenterSeksjon()
            case .prosjekt(let k):
                rows(store.projectList(k), empty: "Ingen åpne oppgaver i prosjektet.")
            }
            }
            // Feil står i banneret øverst (gk-gjoreliste-2-09), ikke som rød fotnote nederst
        }
        .listStyle(.inset)
        .navigationTitle(l.title)
        .navigationSubtitle(subtitle)
        .searchable(text: $ui.search, placement: .toolbar, prompt: "Søk i oppgavene")
        .searchFocused($sokFokus)
        .onDeleteCommand {
            // Bare åpne oppgaver kan strykes (gjort og strøket kan nå velges i søket)
            if let id = ui.selectedId, let t = store.tasks.first(where: { $0.id == id }), t.done != true, t.dropped != true {
                Task { await store.drop(t) }
            }
        }
        .toolbar { toolbar }
        .refreshable { await store.load() }
        // Esc fjerner valget, så høyre rute blir tom (Tor 21.12.2026)
        .onExitCommand { ui.selectedId = nil }
    }

    private var subtitle: String {
        let st = store.todayStats()
        return "\(st.p) poeng i dag · \(st.n) gjort"
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            if let p = store.plakatTattNed {
                Button { store.settPlakat(nede: false) } label: { Label("Sett opp plakaten", systemImage: p.symbol) }
                    .help("Sett opp plakaten")
            }
            ForEach(Chains.groups, id: \.id) { g in MacChainMenu(group: g) }
            if store.aktiv(.sortering) && !store.sorteringsListe().isEmpty {
                Button { ui.showSort = true } label: {
                    Label("Sorter nye oppgaver", systemImage: "rectangle.stack")
                }
                .badge(min(store.sorteringsListe().count, SorteringView.rundeStr))
                .help("Sorter nye oppgaver fra Claude: ← stryk, ↓ ikke nå, → behold (⇧⌘S)")
            }
            Button { Task { await store.load() } } label: {
                Label("Oppdater", systemImage: "arrow.clockwise")
            }
            .help("Hent det nyeste (⌘R)")
            Button { ui.showNew = true } label: {
                Label("Ny oppgave", systemImage: "plus")
            }
            .help("Ny oppgave (⌘N)")
        }
    }

    private func filtered(_ list: [TaskRow]) -> [TaskRow] {
        let q = ui.search.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return list }
        return list.filter { $0.t.lowercased().contains(q) || ($0.w ?? "").lowercased().contains(q) }
    }

    /// Treff i alle oppgavene: åpne først, så gjort og strøket (dempet), som på iPhone
    @ViewBuilder
    private var sokeresultat: some View {
        let treff = store.sok(ui.search)
        Section {
            if treff.isEmpty {
                Text("Ingen oppgaver med «\(ui.search)».").foregroundStyle(.secondary)
            }
            ForEach(treff) { t in
                if t.done == true || t.dropped == true {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(t.t).foregroundStyle(.secondary).strikethrough(t.done == true)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(t.dropped == true ? "Strøket" : "Gjort").font(.callout).foregroundStyle(.tertiary)
                    }
                    .padding(.vertical, 3)
                    .tag(t.id)
                    .contextMenu {
                        if t.e == nil {
                            Button { Task { await store.settTilbake(t) } } label: { Label("Sett tilbake", systemImage: "arrow.uturn.backward") }
                        }
                    }
                } else {
                    MacTaskRow(task: t, lead: false).modifier(hoyde(t.id)).tag(t.id)
                }
            }
        } header: {
            Text(treff.count == 1 ? "1 treff" : "\(treff.count) treff")
        }
    }

    @ViewBuilder
    private var todaySections: some View {
        // Fontenen står øverst av alt når den er forfalt, til den er krysset av (Tor 28.12.2026), også når han er borte
        let fontene = filtered(store.fonteneForfalt())
        let todo = filtered(store.todoList()).filter { t in !fontene.contains { $0.id == t.id } }
        // Kortet «Klar til å trykke» midt i lista, og «Dagens hjemmeting» øverst (Tor 18.12.2026).
        // Hele husarbeidslista ligger i sidepanelet («Husarbeid»).
        let klar = ui.search.isEmpty ? store.klarOppgaver(todo) : []
        if !fontene.isEmpty {
            Section {
                ForEach(fontene) { t in
                    MacTaskRow(task: t, lead: false).modifier(hoyde(t.id)).tag(t.id)
                }
            }
            .animation(.spring(duration: 0.45), value: fontene.map(\.id))
        }
        SidenSistKort()
        let hjemme = ui.search.isEmpty ? store.dagensHjemmeting() : []
        if !hjemme.isEmpty {
            // I møte eller på kontoret (kalenderen): lagt sammen, med et trykk for å vise dem (Tor 21.12.2026)
            let sammen = store.borteNa && !visHjemmeLikevel
            Section {
                if sammen {
                    Button { withAnimation(.snappy) { visHjemmeLikevel = true } } label: {
                        Label("Vis \(hjemme.count) hjemmeting – du er borte nå", systemImage: "chevron.down")
                    }
                    .buttonStyle(.link)
                } else {
                ForEach(hjemme) { t in
                    MacTaskRow(task: t, lead: false).modifier(hoyde(t.id)).tag(t.id)
                }
                }
                if !sammen, store.choreList().count > hjemme.count {
                    Button { withAnimation { store.hjemmeForskyv += 1 } } label: {
                        Label("Vis \(hjemme.count) andre", systemImage: "arrow.triangle.2.circlepath")
                    }
                    .buttonStyle(.link)
                }
            } header: {
                Text("Dagens hjemmeting")
            }
            .animation(.spring(duration: 0.45), value: hjemme.map(\.id))
        }
        listSection(store.settings.tody_samlet ? "Gjøremål og husarbeid" : "Gjøremål", todo.filter { t in !klar.contains { $0.id == t.id } }, extra: $extra,
                    empty: "Alt er gjort. Ta fri.", leadFirst: store.settings.forste_stor, klar: klar, handle: true)
        TellerSeksjon()
        let later = filtered(store.laterToday())
        if !later.isEmpty {
            Section("Senere i dag") {
                ForEach(later) { t in
                    LabeledContent(t.t, value: t.kl ?? "")
                        .foregroundStyle(.secondary)
                        .tag(t.id)
                }
            }
        }
    }

    @ViewBuilder
    private func rows(_ list: [TaskRow], leadFirst: Bool = false, empty: String) -> some View {
        let l = filtered(list)
        Section {
            if l.isEmpty { Text(ui.search.isEmpty ? empty : "Ingen treff.").foregroundStyle(.secondary) }
            ForEach(l) { t in
                MacTaskRow(task: t, lead: leadFirst && ui.search.isEmpty && t.id == l.first?.id).modifier(hoyde(t.id)).tag(t.id)
            }
        }
        .animation(.spring(duration: 0.45), value: l.map(\.id))
    }

    /// De øverste (antall i innstillingene + 5 på Mac) og «Vis 5 til» for resten.
    @ViewBuilder
    private func listSection(_ title: String, _ list: [TaskRow], extra: Binding<Int>, empty: String, leadFirst: Bool = false,
                             klar: [TaskRow] = [], handle: Bool = false) -> some View {
        let n = min(list.count, max(1, store.settings.antall) + 5)
        let shown = min(extra.wrappedValue, list.count - n)
        let left = list.count - n - shown
        let synlige = Array(list.prefix(n + shown))
        Section {
            // Handlelista som ÉN rad (Tor 21.12.2026, skisse 3A), som på iPhone. Ikke i søk.
            if handle && ui.search.isEmpty { HandleGjoremalRad(poeng: Store.handlePoengVerdi, farge: accent) }
            if list.isEmpty && klar.isEmpty { Text(ui.search.isEmpty ? empty : "Ingen treff.").foregroundStyle(.secondary) }
            // Kortene spres: etter rad 3, 6, 9 og 12 (Tor 18.12.2026). Hvert kort er sin egen rad som ikke kan
            // velges – før lå kortet i samme rad som oppgaven over, og valget farget begge grønne (Tor 21.12.2026)
            ForEach(Self.radElementer(synlige, klar)) { e in
                switch e {
                case .oppgave(let t):
                    MacTaskRow(task: t, lead: leadFirst && ui.search.isEmpty && t.id == list.first?.id).modifier(hoyde(t.id)).tag(t.id)
                case .kort(let k):
                    KlarKort(task: k) { ui.selectedId = k.id }
                        .modifier(hoyde("kort-" + k.id))
                        .selectionDisabled()
                }
            }
            if left > 0 {
                Button { withAnimation { extra.wrappedValue = shown + 5 } } label: {
                    Label("Vis \(min(5, left)) til (\(left) igjen)", systemImage: "chevron.down")
                }
                .buttonStyle(.link)
            } else if shown > 0 {
                Button { withAnimation { extra.wrappedValue = 0 } } label: {
                    Label("Vis færre", systemImage: "chevron.up")
                }
                .buttonStyle(.link)
            }
        } header: {
            Text(title)
        }
        // Kortene er med, så et kort som forsvinner etter et valg i «Claude foreslår» glir ut (Tor 21.12.2026: «poppet vekk»)
        .animation(.spring(duration: 0.45), value: list.map(\.id) + klar.map { "kort-" + $0.id })
    }

    /// En rad i lista: en oppgave eller et «Klar til å trykke»-kort
    enum RadElement: Identifiable {
        case oppgave(TaskRow), kort(TaskRow)
        var id: String {
            switch self {
            case .oppgave(let t): return t.id
            case .kort(let t): return "kort-" + t.id
            }
        }
    }
    static func radElementer(_ synlige: [TaskRow], _ klar: [TaskRow]) -> [RadElement] {
        var r: [RadElement] = []
        for (i, t) in synlige.enumerated() {
            r.append(.oppgave(t))
            if (i + 1) % 3 == 0, (i + 1) / 3 - 1 < klar.count { r.append(.kort(klar[(i + 1) / 3 - 1])) }
        }
        for k in klar.dropFirst(synlige.count / 3) { r.append(.kort(k)) }
        return r
    }

    private func ticker() async {
        var n = 0
        var borteOk = await store.oppdaterBorte()
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(30))
            store.tick()
            // Tellerne teller ned av seg selv (Tor 7.12.2026): nytt tall hvert minutt mens appen er åpen
            n += 1
            // Bare når innboksene vises og Live ikke står (Live melder endringer i tellerne, gk-gjoreliste-2-14)
            if n % 2 == 0 && store.settings.innbokser && !GjoreLive.shared.tilkoblet { await store.lastTellere() }
            // Kalenderen hvert femte minutt: møte eller kontordag legger hjemmetingene sammen
            // Mellom hentingene regnes det på nytt hvert halve minutt fra kalenderen som alt er hentet, og en henting
            // som feilet, prøves igjen ved neste tikk i stedet for å bli stående som «ikke borte» (Tors funn 21.12.2026)
            borteOk = await store.oppdaterBorte(hent: n % 10 == 0 || !borteOk)
            if !store.borteNa { visHjemmeLikevel = false }
        }
    }
}

// MARK: - En oppgave i lista

// MARK: - Høyden på radene i lista
// Lista på Mac husker høyden hver rad hadde sist den ble målt. Endres innholdet eller bredden samtidig som lista flyttes,
// blir den gamle høyden av og til stående, og kortet eller tittelen kuttes i bunnen (den grønne boksen, 21.12.2026).
// Å be tabellen måle på nytt hjelper ikke; en ny rad blir alltid målt riktig. Derfor sjekker hver rad seg selv når den
// har falt til ro, og byttes med en ny hvis den er høyere enn plassen den fikk. Prøvd i ekte liste: 0 av 89 runder mot 4 av 54 før.

@MainActor final class RadVakt: ObservableObject {
    static let shared = RadVakt()
    /// Hvor mange ganger raden er byttet
    @Published fileprivate(set) var nr: [String: Int] = [:]
    /// Bytter på rad uten at det passet. Stopper etter fire, så en rad som aldri passer, ikke byttes i det uendelige.
    fileprivate var forsok: [String: Int] = [:]
}

struct RadHoyde: ViewModifier {
    let id: String
    let nr: Int
    func body(content: Content) -> some View {
        content.background(RadMaaler(id: id).accessibilityHidden(true)).id("\(id)#\(nr)")
    }
}

private struct RadMaaler: NSViewRepresentable {
    let id: String
    func makeNSView(context: Context) -> Maaler { let v = Maaler(); v.radId = id; return v }
    func updateNSView(_ v: Maaler, context: Context) { v.radId = id }

    final class Maaler: NSView {
        var radId = ""
        private var planlagt = false
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        override func setFrameSize(_ s: NSSize) {
            let gammel = frame.size
            super.setFrameSize(s)
            guard s != gammel else { return }
            if gammel.height > 0 { RadVakt.shared.forsok[radId] = nil }   // nytt innhold eller ny bredde: nye forsøk
            sjekkSnart()
        }
        override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); sjekkSnart() }
        private func sjekkSnart(om s: Double = 0.3) {
            guard !planlagt, window != nil else { return }
            planlagt = true
            DispatchQueue.main.asyncAfter(deadline: .now() + s) { [weak self] in self?.planlagt = false; self?.sjekk() }
        }
        private func sjekk() {
            var v: NSView? = superview
            while v != nil, !(v is NSTableRowView) { v = v?.superview }
            guard let rad = v, let w = window else { return }
            let f = convert(bounds, to: rad), vakt = RadVakt.shared
            guard f.maxY > rad.bounds.height + 0.6 || f.minY < -0.6 else { vakt.forsok[radId] = nil; return }
            // Skriver Tor i feltet i denne raden, byttes den ikke før han er ferdig: ellers mister feltet markøren
            if let skriver = w.firstResponder as? NSView, skriver.isDescendant(of: rad) { sjekkSnart(om: 1); return }
            guard vakt.forsok[radId, default: 0] < 4 else { return }
            vakt.forsok[radId, default: 0] += 1
            var t = Transaction(); t.disablesAnimations = true
            withTransaction(t) { vakt.nr[radId, default: 0] += 1 }
        }
    }
}

struct MacTaskRow: View {
    @EnvironmentObject var store: Store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let task: TaskRow
    let lead: Bool
    @State private var visUke = false
    @AppStorage(UkeValg.plasseringNokkel) private var ukePlassering = "begge"
    @State private var huket = false
    /// Sveip «Stryk» spør om grunnen, som «Stryk fordi» i ⋯-menyen (Tor 20.12.2026)
    @State private var strykGrunn = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
        HStack(alignment: .top, spacing: 10) {
            Button {
                guard !huket else { return }
                withAnimation(reduceMotion ? nil : .spring(duration: 0.35, bounce: 0.45)) { huket = true }
                Task {
                    // Raden blir stående et øyeblikk med haken og overstreket tittel, så glir den ut (Tor 21.12.2026)
                    try? await Task.sleep(for: .seconds(reduceMotion ? 0.2 : 0.9))
                    await store.complete(task)
                    // Gikk avkryssingen ikke gjennom (oppgaven er fortsatt åpen), skal haken bort igjen (Tor 14.12.2026)
                    if store.tasks.first(where: { $0.id == task.id }).map(store.isOpenIgnoringTime) ?? false { huket = false }
                }
            } label: {
                // «Si noe om denne» (Tor 18.12.2026): spinnende grønn ring mens Claude jobber, gave når valgene er klare
                Group {
                    if store.siFor(task.id)?.status == "jobber" {
                        SiRing(storrelse: 18)
                    } else if store.siFor(task.id)?.status == "klar" {
                        SiGave(storrelse: 18)
                    } else {
                        Image(systemName: huket ? "checkmark.circle.fill" : "circle")
                            .font(.title3)
                            .foregroundStyle(huket ? AnyShapeStyle(accent) : AnyShapeStyle(.secondary))
                            .contentTransition(.symbolEffect(.replace))
                            .symbolEffect(.bounce, value: huket)
                            .scaleEffect(huket ? 1.15 : 1)
                    }
                }
            }
            .buttonStyle(.plain)
            .help("Merk som gjort (⌘↩)")
            .accessibilityLabel("Merk som gjort")
            // Angre (Tor 14.12.2026): raden kom tilbake med haken på og kunne ikke krysses av igjen.
            // SwiftUI beholdt `huket` for samme oppgave, så den nullstilles når raden vises igjen eller blir åpen.
            .onAppear { huket = false }
            .onChange(of: task.done == true || task.dropped == true) { _, lukket in if !lukket { huket = false } }

            VStack(alignment: .leading, spacing: 3) {
                if lead {
                    Text("Neste").font(.callout.bold()).textCase(.uppercase).foregroundStyle(accent)
                }
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    // «(Tody)» vises som et lite hus-ikon, som på iPhone (Tor 19.12.2026)
                    let tt = Store.todyTittel(task.t), tittel = tt.0, tody = tt.1
                    // «Vask toalettet · bad nede»: rommet i grått (Tor 19.12.2026)
                    let deler = tittel.components(separatedBy: " · ")
                    (deler.count == 2 ? Text("\(deler[0]) \(Text("· \(deler[1])").foregroundStyle(.secondary))") : Text(tittel))
                        .font(lead ? .headline : .body)
                        // Avkrysset: tittelen strekes over og blekner før raden glir ut (Tor 21.12.2026: «ikke bare popper vekk»)
                        .strikethrough(huket, color: .secondary)
                        .opacity(huket ? 0.45 : 1)
                        // Titler kuttes aldri (Tor 12.12.2026): hele teksten brytes over flere linjer
                        .fixedSize(horizontal: false, vertical: true)
                    if tody {
                        Image(systemName: "house").font(.callout).foregroundStyle(.secondary).help("Husarbeid fra Tody")
                    }
                    // ✦ = Claude har gjort denne klar; den blir kort når du har tatt en av de andre (Tor 18.12.2026)
                    if store.kanKlar(task) {
                        Image(systemName: "sparkles").font(.caption).foregroundStyle(accent)
                            .help("Klar til å trykke – kommer som kort når du har tatt en av de andre")
                    }
                    // Ringer deg på iPhonen når du drar hjemmefra (Tor 23.12.2026)
                    if task.ring == true, task.done != true, task.dropped != true {
                        Image(systemName: "phone.arrow.up.right").font(.caption).foregroundStyle(accent)
                            .help("iPhonen ringer deg når du drar hjemmefra")
                    }
                }
                if store.kildeKort(task) != nil || task.frist != nil || task.star == 1 {
                    HStack(spacing: 10) {
                        if let k = store.kildeKort(task) { Label(k.0, systemImage: k.1) }
                        if let f = task.frist {
                            Label("Frist " + Day.label(f, today: store.today).lowercased(), systemImage: "calendar")
                        }
                        // «Viktig» er grønn, som på iPhone (Tor 12.12.2026, designvalg 4) – aldri oransje
                        if task.star == 1 { Label("viktig", systemImage: "star.fill").foregroundStyle(accent) }
                    }
                    .font(.callout)
                    .foregroundStyle(.secondary)
                }
                // Lagt bort: diskret grå linje, aldri «i morgen» eller ukedag (Tor 12.12.2026)
                if let bort = store.lagtBortTekst(task) {
                    Text(bort).font(.callout).foregroundStyle(.secondary)
                }
                // Uka fra kalenderen glir ned rett under oppgaven (Tor 21.12.2026, skisse godkjent)
                if let a = task.avtale, ukePlassering != "oppgaven", task.done != true, task.dropped != true {
                    UkeLinje(task: task, avtale: a, apen: $visUke)
                }
                Button {
                    if store.siFor(task.id)?.status == "klar" {
                        withAnimation(.spring(duration: 0.45, bounce: 0.3)) { _ = store.siApen.insert(task.id) }
                    }
                } label: { SiMerke(task: task) }
                .buttonStyle(.plain)
                if store.siApen.contains(task.id), let r = store.siFor(task.id), r.status == "klar" {
                    SiValgBoks(task: task, rad: r)
                        .padding(.top, 4)
                        .transition(.scale(scale: 0.5, anchor: .top).combined(with: .opacity))
                }
            }
            Spacer(minLength: 8)
            if let z = task.snooze, z > store.today {
                Button("Hent tilbake") { Task { await store.bringBack(task) } }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .fixedSize()
            }
            MacImportance(task: task)
        }
            // Uka får hele radens bredde, under poengkapselen (Tor 21.12.2026: «kalenderen må få full bredde»)
            if let a = task.avtale, ukePlassering != "oppgaven", task.done != true, task.dropped != true, visUke {
                UkeKort(task: task, avtale: a)
                    .padding(8)
                    .background(accent.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(.vertical, 3)
        .listRowBackground(store.siFor(task.id).map { $0.status == "feil" } == false ? accent.opacity(0.12) : nil)
        .modifier(SiRist(puls: store.siPuls[task.id] ?? 0))
        .animation(.spring(duration: 0.45, bounce: 0.3), value: store.siFor(task.id)?.status)
        .draggable(task.id)
        .contextMenu { MacTaskMenu(task: task) }
        // Sveip med to fingre på styreflaten: til venstre spør om grunnen og stryker (som «Stryk fordi» i ⋯, Tor 20.12.2026),
        // til høyre «Ikke nå» / «Hent tilbake» (som på iPhone)
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button(role: .destructive) { strykGrunn = true } label: { Label("Stryk", systemImage: "xmark") }
        }
        .modifier(StrykFordi(task: task, vis: $strykGrunn))
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            if let z = task.snooze, z > store.today {
                Button { Task { await store.bringBack(task) } } label: {
                    Label("Hent tilbake", systemImage: "tray.and.arrow.up")
                }
                .tint(.gray)
            } else {
                Button { Task { await store.ikkeNaa(task) } } label: {
                    Label("Ikke nå", systemImage: "tray.and.arrow.down")
                }
                .tint(.gray)
            }
        }
    }
}

/// Høyreklikk-menyen på en oppgave.
struct MacTaskMenu: View {
    @EnvironmentObject var store: Store
    let task: TaskRow
    var body: some View {
        Button { Task { await store.complete(task) } } label: { Label("Gjort", systemImage: "checkmark.circle") }
        if let z = task.snooze, z > store.today {
            Button { Task { await store.bringBack(task) } } label: { Label("Hent tilbake", systemImage: "tray.and.arrow.up") }
        } else {
            Menu { IkkeNaaInnhold(task: task) } label: { Label("Ikke nå", systemImage: "tray.and.arrow.down") }
        }
        PrioritetMenyvalg(task: task)
        Menu { FlereValgInnhold(task: task) } label: { Label("Flere valg", systemImage: "ellipsis.circle") }
        if !store.projects.isEmpty {
            Menu {
                ForEach(store.projects.keys.sorted { (store.projects[$0] ?? $0) < (store.projects[$1] ?? $1) }, id: \.self) { k in
                    Button(store.projects[k] ?? k) { Task { await store.setProject(task, k) } }
                }
            } label: { Label("Flytt til prosjekt", systemImage: "folder") }
        }
        Divider()
        Button { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(task.t, forType: .string) } label: {
            Label("Kopier tekst", systemImage: "doc.on.doc")
        }
        Divider()
        Button(role: .destructive) { Task { await store.drop(task) } } label: { Label("Stryk", systemImage: "xmark") }
    }
}

/// Poengene for å fullføre, til høyre i raden. Klikk for å endre viktigheten.
struct MacImportance: View {
    @EnvironmentObject var store: Store
    let task: TaskRow
    static let names = [5: "Haster mest", 4: "Viktig", 3: "Vanlig", 2: "Kan vente litt", 1: "Kan vente"]

    var body: some View {
        let pr = store.prioritet(task)
        let topp = pr == .hevet
        Menu {
            PrioritetMenyvalg(task: task)
        } label: {
            Text("+\(store.pts(task))")
                .font(.callout.weight(.bold).monospacedDigit())
                .foregroundStyle(topp ? Color.white : accent)
                .padding(.horizontal, 8)
                .padding(.vertical, 2)
                .background(Capsule().fill(topp ? accentFyll : accent.opacity(0.12)))
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Prioritet: \(pr.navn.lowercased()) – klikk for å heve eller dempe (⌥⌘↑ / ⌥⌘↓)")
        .accessibilityLabel("\(store.pts(task)) poeng. Prioritet \(pr.navn.lowercased())")
    }
}

// MARK: - Poengtoppen

struct MacHero: View {
    @EnvironmentObject var store: Store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var gain = 0
    @State private var showGain = false
    /// Tallet som vises mens det teller opp etter «siden sist» (nil = det ekte tallet)
    @State private var visTall: Int?
    @State private var visBeste = false


    var body: some View {
        let st = store.todayStats()
        let goal = store.goal
        let ms = store.malStatus()
        let reached = ms.nadd
        Group {
            if reached {
                reachedCard(st)
            } else if store.settings.topp == "strekning" {
                strekning(st, goal: goal, ms: ms)
            } else {
                tavle(st, goal: goal, ms: ms)
            }
        }
        .animation(reduceMotion ? nil : .spring(duration: 0.45, bounce: 0.3), value: st.p)
        .onChange(of: st.p) { old, new in
            guard new > old, Date().timeIntervalSince(store.lastAction) < 3 else { return }
            gain = new - old
            withAnimation(reduceMotion ? nil : .spring(duration: 0.35, bounce: 0.5)) { showGain = true }
            Task {
                try? await Task.sleep(for: .seconds(1.4))
                withAnimation(.easeOut(duration: 0.4)) { showGain = false }
            }
        }
        .onChange(of: store.sidenSist) { _, s in tellOpp(s) }
        .onAppear { tellOpp(store.sidenSist) }
        .accessibilityElement(children: .combine)
    }

    /// Siden sist (skisse B, som på iPhone): tallet teller opp fra der det sto
    private func tellOpp(_ s: SidenSist?) {
        guard let s, s.ny, s.pluss > 0, !reduceMotion, visTall == nil else { return }
        visTall = s.fra
        Task {
            try? await Task.sleep(for: .seconds(0.5))
            withAnimation(.spring(duration: 1.1, bounce: 0.2)) { visTall = nil }
        }
    }

    @ViewBuilder private func sidenSistLinje(farge: Color = .green) -> some View {
        if let s = store.sidenSist, s.ny, s.dag == store.today {
            Label(s.tekst, systemImage: "sparkles")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(farge)
        }
    }

    private func tavle(_ st: (n: Int, p: Int), goal: Int, ms: (verdi: Int, mal: Int, tekst: String, nadd: Bool)) -> some View {
        // Ingen hilsen øverst; ukas beste når du klikker på tallet (Tor 19.12.2026, skisse A)
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 8) {
            tallOgTekst {
                Button { if store.weekBest() > 0 { visBeste = true } } label: { bigNumber(st.p) }
                    .buttonStyle(.plain)
                    .help("Klikk for ukas beste")
                    .popover(isPresented: $visBeste) {
                        Label("Ukas beste \(store.weekBest())", systemImage: "trophy.fill")
                            .font(.callout.weight(.semibold)).padding(12)
                    }
            } tekst: {
                VStack(alignment: .leading, spacing: 1) {
                    Text("poeng i dag").font(.headline)
                    // «5 av 23 oppgaver» erstatter brikken «5 gjort» (Tor 19.12.2026)
                    Text(store.aktiv(.dagsmal) ? "\(ms.verdi) av \(ms.mal) oppgaver" : ms.tekst).font(.subheadline).foregroundStyle(.secondary)
                }
            }
            .overlay(alignment: .topTrailing) { gainBadge }
                Spacer(minLength: 8)
                HjemmeRing()
            }
            sidenSistLinje()
            bar(value: stripe(Double(ms.verdi) / Double(max(1, ms.mal)), p: st.p))
            chips(st)
        }
        .padding(.vertical, 6)
    }

    /// B «Dagens strekning» (Tor 12.12.2026): samme innhold som på iPhone og nettsiden – toget kjører mot dagsmålet.
    /// Det store tallet er det samme som i Poengtavla (`bigNumber`), like stort.
    private func strekning(_ st: (n: Int, p: Int), goal: Int, ms: (verdi: Int, mal: Int, tekst: String, nadd: Bool)) -> some View {
        let frac = min(1, Double(ms.verdi) / Double(max(1, ms.mal)))
        let dagsmal = store.aktiv(.dagsmal)
        let next = ((st.p / 25) + 1) * 25
        return VStack(alignment: .leading, spacing: 8) {
            Text("\(st.n) gjort").font(.subheadline).foregroundStyle(.secondary)
            HStack(alignment: .center, spacing: 8) {
            tallOgTekst {
                bigNumber(st.p)
            } tekst: {
                Text(dagsmal ? "poeng · \(ms.verdi) av \(ms.mal) unna" : "av \(goal)").font(.headline).foregroundStyle(.secondary)
            }
            .overlay(alignment: .topTrailing) { gainBadge }
                Spacer(minLength: 8)
                HjemmeRing()
            }
            sidenSistLinje()
            MacTrackView(fraction: stripe(frac, p: st.p))
                .frame(height: 54)
                .accessibilityHidden(true)
            Text(dagsmal ? "\(ms.tekst)." : (next >= goal ? "\(goal - st.p) poeng igjen til målet." : "Neste stasjon om \(next - st.p) poeng."))
                .font(.subheadline).foregroundStyle(.secondary)
        }
        .padding(.vertical, 6)
    }

    private func reachedCard(_ st: (n: Int, p: Int)) -> some View {
        // Dager på rad og ukerekord er tatt ut; i stedet gjøremål og andre ting (Tor 16.12.2026)
        let extra: [String] = [store.gjortLinje(st, on: store.today)]
        return HStack(alignment: .bottom, spacing: 10) {
        VStack(alignment: .leading, spacing: 4) {
            Text("Dagsmålet er nådd!").font(.headline).opacity(0.9)
            bigNumber(st.p, color: .white)
            sidenSistLinje(farge: .white)
            Text(extra.joined(separator: " · ")).font(.subheadline.weight(.medium)).opacity(0.9)
                .fixedSize(horizontal: false, vertical: true)
            Text(store.ajourLinje()).font(.footnote).opacity(0.85)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 4)
        }
            // Ringen har egen plass, så ajour-teksten brytes før den (feiljakt gjoreliste-dagsmal-tekst-under-hjemme-ring)
            Spacer(minLength: 0)
            HjemmeRing(farge: .white)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(accentFyll.gradient, in: .rect(cornerRadius: 18))
        .overlay(alignment: .topTrailing) { gainBadge.foregroundStyle(.white).padding(12) }
        .padding(.vertical, 6)
    }

    /// Teksten ved siden av tallet. Er sidemenyen for smal til hele ordene, står teksten under tallet i stedet –
    /// før ble den kuttet til «poeng i…» og «0 av 8 opp…» (kontroll 22.12.2026).
    private func tallOgTekst(@ViewBuilder _ tall: () -> some View, @ViewBuilder tekst: () -> some View) -> some View {
        let t = tall(), x = tekst()
        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .lastTextBaseline, spacing: 10) { t; x }
            VStack(alignment: .leading, spacing: 0) { t; x.fixedSize(horizontal: false, vertical: true) }
        }
    }

    private func bigNumber(_ p: Int, color: Color = accent) -> some View {
        let vis = visTall ?? p
        return Text("\(vis)")
            .font(.system(size: 56, weight: .heavy, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(color)
            .contentTransition(.numericText(value: Double(vis)))
            .lineLimit(1) // kutt-ok: lang tekst i kompakt rad
            .minimumScaleFactor(0.6)
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private var gainBadge: some View {
        if showGain {
            Text("+\(gain)")
                .font(.title2.weight(.heavy))
                .foregroundStyle(.green)
                .transition(.scale(scale: 0.4).combined(with: .opacity))
                .accessibilityHidden(true)
        }
    }

    /// Stripa følger tallet mens det teller opp (Tor 7.12.2026: «animasjon som viser den grønne linja gå opp også»)
    private func stripe(_ v: Double, p: Int) -> Double {
        guard let vt = visTall, p > 0 else { return v }
        return v * Double(vt) / Double(p)
    }

    private func bar(value: Double) -> some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(accent.opacity(0.14))
                Capsule().fill(accent.gradient).frame(width: max(8, g.size.width * min(1, value)))
            }
        }
        .frame(height: 8)
        .accessibilityHidden(true)
    }

    private func chips(_ st: (n: Int, p: Int)) -> some View {
        // Er sidepanelet for smalt til alle brikkene, kortes tekstene, og «Siden sist» forsvinner først – som på iPhone
        // (GJELDER NÅ › Toppen). Før stakk raden ut over kanten på Mac (kontroll 22.12.2026).
        let andre = store.andreTing(on: store.today)
        let ajour: (tekst: String, trend: Int?)? = store.aktiv(.ajour) ? (store.ajourTekst(), store.ajourTrend()) : nil
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) { chipItems(st, kort: 0, ajour: ajour, andre: andre) }
            HStack(spacing: 6) { chipItems(st, kort: 1, ajour: ajour, andre: andre) }
            HStack(spacing: 5) { chipItems(st, kort: 2, ajour: ajour, andre: andre) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func chipItems(_ st: (n: Int, p: Int), kort: Int, ajour: (tekst: String, trend: Int?)?,
                                        andre: (antall: Int, rader: Int)) -> some View {
        // Dager på rad er tatt ut; «andre ting» fra de andre appene står ved siden av gjøremålene (Tor 16.12.2026)
        if !store.aktiv(.dagsmal) {
            let n = max(0, st.n - andre.rader)
            chip("checkmark.circle.fill", accent, kort == 2 ? "\(n)" : "\(n) gjort").help("Gjøremål gjort i dag")
        }
        if andre.antall > 0 {
            chip("checkmark.circle.fill", .green, kort < 2 ? "+\(andre.antall) andre" : "+\(andre.antall)")
                .help("Andre ting gjort i dag: svar og arkivering i Brev, føringer i Regnskap, vedlegg i Fiken")
        }
        if let ajour {
            // Pil: ned = du tar innpå, opp = datoen flytter seg fram (Tor 19.12.2026)
            let trend = ajour.trend
            HStack(spacing: 4) {
                Image(systemName: "target").foregroundStyle(.teal)
                Text(kort < 2 ? ajour.tekst : ajour.tekst.replacingOccurrences(of: "Ajour: ", with: "").replacingOccurrences(of: "Ajour ", with: "")).fixedSize()
                if let trend {
                    Image(systemName: trend < 0 ? "arrow.down" : (trend > 0 ? "arrow.up" : "arrow.right")).font(.caption.weight(.bold))
                        .foregroundStyle(trend < 0 ? accent : .secondary)
                }
            }
            .font(.callout.weight(.semibold))
            .padding(.horizontal, 9).padding(.vertical, 4)
            .background(Color(nsColor: .controlBackgroundColor), in: .capsule)
            .help(store.ajourMangler() != nil ? store.ajourLinje() : "Ajour med alt i tempoet ditt den siste uka" + ((trend ?? 0) < 0 ? " – du tar innpå" : (trend ?? 0) > 0 ? " – flytter seg lenger fram" : ""))
        }
        if kort == 0, let s = store.sidenSist, !s.ny, s.dag == store.today, s.pluss > 0 {
            chip("sparkles", .green, "Siden sist +\(s.pluss)").help(s.tekst)
        }
    }

    private func chip(_ symbol: String, _ tint: Color, _ text: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: symbol).foregroundStyle(tint)
            Text(text).fixedSize()
        }
        .font(.callout.weight(.semibold))
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(Color(nsColor: .controlBackgroundColor), in: .capsule)
    }
}

/// Toget i «Dagens strekning», Mac-utgaven av `TrackView` på iPhone (som ligger i iPhone-appens egne visninger).
private struct MacTrackView: View {
    let fraction: Double
    private let stations: [Double] = [0, 0.25, 0.5, 0.75, 1]
    var body: some View {
        GeometryReader { g in
            let w = g.size.width - 16
            let y: CGFloat = 32
            ZStack(alignment: .topLeading) {
                Path { p in p.move(to: CGPoint(x: 8, y: y)); p.addLine(to: CGPoint(x: 8 + w, y: y)) }
                    .stroke(Color(nsColor: .tertiaryLabelColor), style: StrokeStyle(lineWidth: 4, lineCap: .round, dash: [8, 4]))
                Path { p in p.move(to: CGPoint(x: 8, y: y)); p.addLine(to: CGPoint(x: 8 + w * fraction, y: y)) }
                    .stroke(accent, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                ForEach(stations, id: \.self) { s in
                    let on = fraction >= s
                    Circle()
                        .fill(on ? accent : Color(nsColor: .windowBackgroundColor))
                        .strokeBorder(on ? accent : Color(nsColor: .tertiaryLabelColor), lineWidth: 3)
                        .frame(width: 16, height: 16)
                        .position(x: 8 + w * s, y: y)
                    if s > 0 {
                        Text(s == 1 ? "Mål" : "\(Int(s * 100))")
                            .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                            // Siste stasjon står helt til høyre: teksten slutter ved kanten, som på iPhone
                            .frame(width: s == 1 ? g.size.width : nil, alignment: .trailing)
                            .position(x: s == 1 ? g.size.width / 2 : 8 + w * s, y: y + 18)
                    }
                }
                Image(systemName: "train.side.front.car")
                    .font(.title2)
                    .foregroundStyle(accent)
                    .position(x: 8 + w * fraction, y: y - 18)
            }
        }
    }
}

// MARK: - Husarbeid-knappene i verktøylinja

struct MacChainMenu: View {
    @EnvironmentObject var store: Store
    let group: ChainGroup

    var body: some View {
        let n = store.groupStepsToday(group.id)
        Menu {
            ForEach(Chains.chains(in: group.id), id: \.id) { c in
                let run = store.displayRun(c)
                Section(c.steps.count > 1 ? (c.bonus > 0 ? "Alle \(c.steps.count) gir +\(c.bonus) bonus" : "") : "") {
                    ForEach(c.steps, id: \.id) { s in
                        let kind = store.stepKind(s.id, run: run)
                        Button {
                            Task { await store.logStep(s.id) }
                        } label: {
                            if kind == "done" || kind == "clean" {
                                Label("\(s.title) – gjort", systemImage: "checkmark.circle.fill")
                            } else if kind != nil {
                                Label("\(s.title) – \(kind == "elisabeth" ? "Elisabeth" : "ikke aktuelt")", systemImage: "minus.circle")
                            } else {
                                Label("\(s.title)  +\(store.stepPoints(s))", systemImage: s.symbol)
                            }
                        }
                        // Ikke låst: et nytt klikk på et gjort steg starter en ny runde (Tor 14.12.2026)
                    }
                }
            }
        } label: {
            Label(n > 0 ? "\(group.name) (\(n))" : group.name, systemImage: group.symbol)
        }
        .help(store.groupHasOpenRun(group.id) ? "\(group.name) – ikke ferdig" : "\(group.name): \(n) i dag")
    }
}

// MARK: - Oppgaven til høyre

struct MacDetailView: View {
    @EnvironmentObject var store: Store
    let taskId: String
    @AppStorage(UkeValg.plasseringNokkel) private var ukePlassering = "begge"
    @State private var tittel = ""
    @State private var notat = ""
    /// Teksten slik oppgaven hadde den sist feltene ble fylt: bare det Tor selv har endret, lagres (som på iPhone)
    @State private var grunnTittel = ""
    @State private var grunnNotat = ""
    /// Tittelen og notatet har hvert sitt fokus. Før delte de ett, så tittelfeltet (som bare tegner første linje) tok over
    /// for den lesbare tittelen også når Tor skrev i notatet (kontroll 26.12.2026).
    private enum Felt: Hashable { case tittel, notat }
    @FocusState private var felt: Felt?
    private var skriver: Bool { felt != nil }

    var body: some View {
        if let t = store.tasks.first(where: { $0.id == taskId }) {
            form(t)
                .onAppear { hentTekst(t) }
                .onChange(of: taskId) { gammel, _ in
                    // Lagre det som ble skrevet i forrige oppgave før den nye vises
                    if let o = store.tasks.first(where: { $0.id == gammel }) { lagreTekst(o) }
                    felt = nil
                    if let n = gjeldende { hentTekst(n, alt: true) }
                }
                .onChange(of: t.t) { _, _ in if let n = gjeldende { hentTekst(n) } }
                .onChange(of: t.w) { _, _ in if let n = gjeldende { hentTekst(n) } }
                .onChange(of: skriver) { _, på in if !på, let n = gjeldende { lagreTekst(n) } }
                // Visningen lages på nytt for hver oppgave, så det som står i feltene lagres når den forsvinner
                // (som på iPhone; gjennomgang 12.12.2026)
                // Står angre-boblen for en annen handling («Gjort»), får den stå: «Teksten er endret» byttet den ut (kontroll 22.12.2026)
                .onDisappear { if let n = gjeldende { lagreTekst(n, angre: store.undoItem == nil) } }
                // Bytter du til en annen app mens du skriver, lagres teksten (som på iPhone)
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.willResignActiveNotification)) { _ in
                    if let n = gjeldende { lagreTekst(n) }
                }
                // ⌘Q mens du skriver: en Task rekker aldri å kjøre, så teksten legges rett i køen på disk
                // (kontroll 26.12.2026, tekst-1 – som i Budsjett)
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
                    if let n = gjeldende { lagreTekst(n, straks: true) }
                }
        } else {
            ContentUnavailableView("Oppgaven finnes ikke lenger", systemImage: "questionmark.circle")
        }
    }

    private var gjeldende: TaskRow? { store.tasks.first { $0.id == taskId } }

    /// Mens Tor skriver, står det han har skrevet. Feltet han ikke har rørt, følger oppgaven – ellers ble en endring fra
    /// Claude eller en annen enhet skrevet over av den gamle teksten (som på iPhone, kontroll 22.12.2026).
    private func hentTekst(_ t: TaskRow, alt: Bool = false) {
        if alt || !skriver || tittel == grunnTittel { tittel = t.t }
        if alt || !skriver || notat == grunnNotat { notat = t.w ?? "" }
        grunnTittel = t.t; grunnNotat = t.w ?? ""
    }

    private func lagreTekst(_ t: TaskRow, angre: Bool = true, straks: Bool = false) {
        func ren(_ s: String) -> String { s.trimmingCharacters(in: .whitespacesAndNewlines) }
        if ren(tittel).isEmpty { tittel = t.t; grunnTittel = t.t }   // tom tittel lagres ikke, men notatet gjør det
        let a = tittel == grunnTittel ? t.t : tittel, b = notat == grunnNotat ? (t.w ?? "") : notat
        guard ren(a) != ren(t.t) || ren(b) != ren(t.w ?? "") else { return }
        if straks { store.endreTekstStraks(t, tittel: a, notat: b); return }
        Task { await store.endreTekst(t, tittel: a, notat: b, angre: angre) }
    }

    /// Høyre rute (Tor 21.12.2026, skisse godkjent): knappene rett under tittelen, notatet lesbart og venstrestilt,
    /// hvor oppgaven kom fra som én grå linje, og detaljene som korte rader – ingen forklaringstekster.
    /// «Legg bort til en dato» og «Stryk» ligger i ⋯; «Viktig for meg» / «Kan vente» er slått sammen med Prioritet.
    @ViewBuilder
    private func form(_ t: TaskRow) -> some View {
        let docs: [(String, URL)] = (t.docs ?? []).compactMap { d in
            guard let u = d.url, let url = URL(string: u) else { return nil }
            return (d.t ?? "Åpne", url)
        }
        let open = t.done != true && t.dropped != true
        Form {
            Section {
                // Tittel og notat kan endres rett i feltene; blyanten viser det (Tor 7.12.2026). Uten etikett, så teksten
                // står til venstre og ikke høyrestilt som en verdi (Tor 21.12.2026: «dårlig lesbarhet»)
                // Feltet tegnet bare første linje av lange titler. Teksten vises derfor av en vanlig Text, som også gir høyden,
                // og feltet ligger oppå og vises mens Tor skriver
                Text(tittel.isEmpty ? "Oppgave" : tittel)
                    .font(.title2.weight(.semibold))
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.bottom, 4)
                    .opacity(felt == .tittel ? 0 : 1)
                    .accessibilityHidden(true)
                    .overlay(alignment: .topLeading) {
                        TextField("", text: $tittel, prompt: Text("Oppgave"), axis: .vertical)
                            .labelsHidden()
                            .font(.title2.weight(.semibold))
                            .foregroundStyle(felt == .tittel ? Color.primary : Color.clear)
                            .textFieldStyle(.plain)
                            .multilineTextAlignment(.leading)
                            .focused($felt, equals: .tittel)
                            .onSubmit { lagreTekst(t) }
                    }
                    .padding(.trailing, 24)
                    .overlay(alignment: .topTrailing) {
                        if felt != .tittel {
                            Image(systemName: "pencil").foregroundStyle(.tertiary).padding(.top, 4)
                                .allowsHitTesting(false).accessibilityHidden(true)
                        }
                    }
                .help("Klikk for å endre")
                .listRowSeparator(.hidden)
                KildeLinje(task: t)
                    .listRowSeparator(.hidden)
                if open {
                    HStack(spacing: 10) {
                        Button { Task { await store.complete(t) } } label: {
                            KnappEtikett(tekst: "Gjort", symbol: "checkmark.circle.fill", hoyde: 22, fyll: true)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(accentFyll)
                        .controlSize(.large)
                        .keyboardShortcut(.return, modifiers: .command)
                        // «Ikke nå» med vage valg (Tor 21.12.2026, skisse godkjent). «Hent tilbake» når den alt er lagt bort.
                        IkkeNaaMeny(task: t)
                            .controlSize(.large)
                            .fixedSize()
                        GiTilMeny(task: t)
                            .controlSize(.large)
                            .fixedSize()
                        FlereValgMeny(task: t)
                            .controlSize(.large)
                            .fixedSize()
                    }
                    .listRowSeparator(.hidden)
                } else {
                    HStack {
                        Label(t.done == true ? "Gjort" : "Strøket", systemImage: t.done == true ? "checkmark.circle.fill" : "xmark.circle")
                            .foregroundStyle(.secondary)
                        Spacer()
                        // «Sett tilbake» (Tor 12.12.2026, skisse 5): åpen igjen, med angre-boblen
                        if t.e == nil {
                            Button { Task { await store.settTilbake(t) } } label: {
                                KnappEtikett(tekst: "Sett tilbake", symbol: "arrow.uturn.backward", hoyde: 16)
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                    }
                }
                // Notatet i vanlig tekstfarge og størrelse, venstrestilt
                TextField("", text: $notat, prompt: Text("Legg til notat"), axis: .vertical)
                    .labelsHidden()
                    .font(.body)
                    .textFieldStyle(.plain)
                    .multilineTextAlignment(.leading)
                    .lineSpacing(2)
                    .focused($felt, equals: .notat)
                // Lenkene i notatet som egne rader mens det ikke redigeres, som på iPhone (Tor 12.12.2026)
                if !skriver { NotatLenker(tekst: notat) }
                // Vedlegg (bilde eller PDF) med «Legg ved» (Tor 12.12.2026, designvalg punkt 7)
                VedleggRad(task: t)
                ForEach(docs.indices, id: \.self) { i in
                    Link(destination: docs[i].1) { Label(docs[i].0, systemImage: "doc") }
                }
            }
            // «Si noe om denne» (Tor 18.12.2026)
            if open {
                Section { SiNoeFelt(task: t) }
            }
            // Uka fra kalenderen og ringeknappen, som på iPhone (Tor 19.12.2026)
            if open, let a = t.avtale, ukePlassering != "lista" {
                Section { UkeKort(task: t, avtale: a) }
            }
            if open {
                Section { RaskeHandlinger(task: t) }
            }
            // Utkastet som hører til oppgaven (Tor 21.12.2026)
            if UtkastKort.gjelder(t) {
                Section { UtkastKort(task: t) }
            }
            HjelpSeksjoner(task: t)
            if open {
                Section {
                    Toggle(isOn: Binding(get: { t.ring == true }, set: { paa in Task { await store.settRing(t.id, paa) } })) {
                        Label("Ring meg når jeg drar hjemmefra", systemImage: "phone.arrow.up.right")
                    }
                    PrioritetVelger(task: t)
                    PoengRad(task: t)
                    GjentasRad(task: t)
                    IkkeForKlRad(task: t)
                    if !store.projects.isEmpty {
                        Picker("Prosjekt", selection: Binding(get: { t.p ?? "inn" }, set: { k in Task { await store.setProject(t, k) } })) {
                            ForEach(store.projects.keys.sorted { (store.projects[$0] ?? $0) < (store.projects[$1] ?? $1) }, id: \.self) { k in
                                Text(store.projects[k] ?? k).tag(k)
                            }
                        }
                    }
                }
            } else {
                Section { PoengRad(task: t) }
            }
            ForEach(Array((t.weeks ?? []).enumerated()), id: \.offset) { _, wk in
                Section(wk.title ?? "Uka") { MacMiniWeek(week: wk) }
            }
        }
        .formStyle(.grouped)
        // Esc fjerner valget, så ruten blir tom (Tor 21.12.2026)
        .onExitCommand { if !skriver { MacUI.shared.selectedId = nil } else { felt = nil } }
    }

    static func num(_ d: Double) -> String { d == d.rounded() ? String(Int(d)) : String(d).replacingOccurrences(of: ".", with: ",") }
    private static func time(_ kl: String?) -> Date {
        let hm = (kl ?? "18:00").split(separator: ":").compactMap { Int($0) }
        return Calendar.current.date(bySettingHour: hm.first ?? 18, minute: hm.count > 1 ? hm[1] : 0, second: 0, of: Date()) ?? Date()
    }
    private static func hhmm(_ d: Date) -> String {
        let c = Calendar.current.dateComponents([.hour, .minute], from: d)
        return String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
    }
}

/// En uke med det som skjer hver dag, og forslaget markert med en pil.
struct MacMiniWeek: View {
    let week: WeekProp
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let note = week.note, !note.isEmpty {
                Text(note).font(.callout).foregroundStyle(.secondary).padding(.bottom, 2)
            }
            ForEach(week.days ?? [], id: \.d) { day in
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Image(systemName: "arrowtriangle.right.fill").opacity(day.mark == true ? 1 : 0).accessibilityHidden(true).font(.caption.bold()).foregroundStyle(accent).frame(width: 12)
                    Text(Self.label(day.d))
                        .font(.callout)
                        .fontWeight(day.d == Day.today ? .bold : .regular)
                        .foregroundStyle(day.d == Day.today ? accent : Color.secondary)
                        .frame(width: 66, alignment: .leading)
                    HStack(spacing: 4) {
                        if (day.items ?? []).isEmpty { Text("–").font(.caption).foregroundStyle(.secondary) }
                        ForEach(Array((day.items ?? []).enumerated()), id: \.offset) { _, it in
                            Text(it.t)
                                .font(.callout.weight(it.k == "forslag" ? .semibold : .regular))
                                .padding(.horizontal, 7).padding(.vertical, 2)
                                .foregroundStyle(it.k == "forslag" ? Color.white : Color.primary)
                                .background(Capsule().fill(it.k == "forslag" ? accentFyll : Color.secondary.opacity(0.12)))
                        }
                    }
                }
                .padding(.vertical, 2)
                .padding(.horizontal, 4)
                .background(RoundedRectangle(cornerRadius: 6).fill(day.mark == true ? accent.opacity(0.14) : Color.clear))
            }
        }
    }
    static func label(_ d: String) -> String {
        let date = Day.parse(d)
        let wd = ["søn", "man", "tir", "ons", "tor", "fre", "lør"][Calendar.current.component(.weekday, from: date) - 1]
        return "\(wd) \(Calendar.current.component(.day, from: date)).\(Calendar.current.component(.month, from: date))"
    }
}

// MARK: - Ny oppgave

struct MacNewTaskSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @FocusState private var fokus: Bool
    private var tom: Bool { text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Ny oppgave").font(.headline)
            TextField("Noe du må huske?", text: $text)
                .textFieldStyle(.roundedBorder)
                .font(.title3)
                .focused($fokus)
                .onSubmit { legg(.lukk) }
            HStack {
                Button("Avbryt", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Button { legg(.gjort) } label: { Label("Gjort med en gang", systemImage: "checkmark.circle") }
                    .keyboardShortcut(.return, modifiers: .command)
                    .help("Legg til og kryss av (⌘↩)")
                    .disabled(tom)
                Button { legg(.neste) } label: { Label("Neste", systemImage: "plus") }
                    .keyboardShortcut(.return, modifiers: .option)
                    .help("Legg til og skriv en til (⌥↩)")
                    .disabled(tom)
                Button("Legg til") { legg(.lukk) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(tom)
            }
        }
        .padding(20)
        .frame(width: 520)
        .onAppear { fokus = true }
    }

    private enum Modus { case lukk, neste, gjort }
    private func legg(_ m: Modus) {
        let v = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !v.isEmpty else { return }
        text = ""
        switch m {
        case .lukk: Task { await store.add(v) }; dismiss()
        case .neste: Task { await store.add(v) }; fokus = true
        case .gjort: Task { await store.addDone(v) }; dismiss()
        }
    }
}

// MARK: - Angre-boblen

struct MacUndoBanner: View {
    @EnvironmentObject var store: Store
    let item: UndoItem
    var body: some View {
        HStack(spacing: 12) {
            Text(item.text).fixedSize(horizontal: false, vertical: true)
            Button("Angre") { Task { await store.undo(item) } }
                .buttonStyle(.link)
                .fontWeight(.semibold)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 9)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .shadow(color: .black.opacity(0.12), radius: 8, y: 2)
        .padding(.bottom, 14)
        .transition(.move(edge: .bottom).combined(with: .opacity))
        .id(item.id)
    }
}

// MARK: - Innlogging

struct MacLoginView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    var adding = false
    @State private var email = ""
    @State private var password = ""
    @State private var message = ""
    @State private var busy = false
    /// Riktig passord, men koden fra Proton mangler (29.12.2026)
    @State private var halv: HalvInnlogging?

    var body: some View {
        Group {
            if let halv {
                VStack(spacing: 0) {
                    Form { KodeDel(halv, farge: accent, tilbake: { self.halv = nil }) { await inne($0) } }
                        .formStyle(.grouped)
                        .frame(width: 380, height: 280)
                    if adding { Button("Avbryt") { dismiss() }.keyboardShortcut(.cancelAction) }
                }
            } else {
                felter
            }
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // Kontoen er kjent, men økta mangler koden: spør om den med en gang
        .onAppear { if !adding, halv == nil { halv = API.shared.venterPaKode } }
    }

    private var felter: some View {
        VStack(spacing: 16) {
            Image(systemName: "checklist").font(.system(size: 44)).foregroundStyle(accent)
            Text(adding ? "Legg til konto" : "Gjøreliste").font(.largeTitle.bold())
            PasskeyDel(farge: accentFyll) { await inne($0) }
                .frame(width: 340)
            Text("Logg inn med e-posten og passordet du bruker i appen på iPhone.")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Form {
                TextField("E-post", text: $email)
                    .textContentType(.username)
                SecureField("Passord", text: $password)
                    .textContentType(.password)
            }
            .formStyle(.grouped)
            .frame(width: 380, height: 130)
            HStack {
                if adding { Button("Avbryt") { dismiss() }.keyboardShortcut(.cancelAction) }
                Button(busy ? "Logger inn" : "Logg inn") { Task { await login() } }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                    .tint(accentFyll)
                    .disabled(busy || email.isEmpty || password.isEmpty)
            }
        }
    }

    /// Ferdig innlogget: først nå byttes kontoen og lista hentes
    private func inne(_ okt: SupabaseOkt) async {
        API.shared.taInn(okt)
        UserDefaults.standard.set(okt.email, forKey: "email")
        await ferdig()
    }

    private func ferdig() async {
        password = ""
        if adding { dismiss() }
        await store.accountAdded(forkast: adding)
    }

    private func login() async {
        busy = true
        defer { busy = false }
        let mail = email.trimmingCharacters(in: .whitespaces).lowercased()
        do {
            if let h = try await API.shared.signIn(email: mail, password: password) { password = ""; halv = h; return }
            UserDefaults.standard.set(mail, forKey: "email")
            await ferdig()
        } catch {
            // I banneret øverst med tjeneste og kode, ikke rød tekst (gk-gjoreliste-2-09)
            // «Prøv igjen» i banneret logger inn på nytt med det som står i feltene (fe-gjoreliste-15)
            store.visFeil("Kunne ikke logge inn. \(norskFeil(error, innlogging: true))", kode: Store.feilKode(error)) { await login() }
        }
    }
}

// MARK: - Innstillinger (⌘,)

struct MacSettingsView: View {
    @EnvironmentObject var store: Store
    var body: some View {
        TabView {
            MacListSettings().tabItem { Label("Lista", systemImage: "checklist") }
            Form { HistorikkListe() }.formStyle(.grouped).tabItem { Label("Historikk", systemImage: "clock") }
            Form { EksperimentSections() }.formStyle(.grouped).tabItem { Label("Spill", systemImage: "sparkles") }
            if !store.laert.isEmpty {
                Form { LaertSection() }.formStyle(.grouped).tabItem { Label("Lært", systemImage: "brain") }
            }
            MacAccounts().tabItem { Label("Kontoer", systemImage: "person.crop.circle") }
        }
        .frame(width: 560, height: 520)
    }
}

struct MacListSettings: View {
    @EnvironmentObject var store: Store

    private func bind<T>(_ kp: WritableKeyPath<ListSettings, T>) -> Binding<T> {
        Binding(get: { store.settings[keyPath: kp] }, set: { v in var s = store.settings; s[keyPath: kp] = v; store.saveSettings(s) })
    }
    private func vektBind(_ k: String) -> Binding<Double> {
        Binding(get: { store.settings.w(k) }, set: { v in var s = store.settings; s.vekt[k] = v; store.saveSettings(s) })
    }

    var body: some View {
        Form {
            Section {
                // Samme innstilling som på iPhone og nettsiden (`topp`), synkes mellom dem (Tor 12.12.2026)
                Picker("Toppen", selection: bind(\.topp)) {
                    Text("Poengtavla").tag("tavle")
                    Text("Dagens strekning").tag("strekning")
                }
                Toggle("Første oppgave stor", isOn: bind(\.forste_stor))
                Toggle("Husarbeid i samme liste", isOn: bind(\.tody_samlet))
                Toggle("Vis innbokser under gjøremålene", isOn: bind(\.innbokser))
                Stepper("Vis \(store.settings.antall) om gangen (+5 på Mac)", value: bind(\.antall), in: 3...15)
            } header: {
                Text("Lista")
            } footer: {
                Text("Innstillingene er de samme på iPhone, Mac og nettsiden.").font(.callout).foregroundStyle(.secondary)
            }
            PlakatInnstillinger(valg: bind(\.plakat))
            // Ukevisningen fra kalenderen (Tor 21.12.2026): hvor den vises og hvilke kalendere den tar med
            Section("Ukevisning") { UkeInnstillinger() }
            Section {
                ForEach(ListSettings.deler, id: \.key) { d in
                    Picker(d.name, selection: vektBind(d.key)) {
                        Text("Teller ikke").tag(0.0)
                        Text("Halvt").tag(0.5)
                        Text("Vanlig").tag(1.0)
                        Text("Mye").tag(1.5)
                        Text("Dobbelt").tag(2.0)
                    }
                }
            } header: {
                Text("Hvor mye teller")
            } footer: {
                // Punkter, ikke grå tekstvegg (gk-gjoreliste-2-11)
                VStack(alignment: .leading, spacing: 2) {
                    Text("**Opptil 100 poeng**")
                    Text("• Din prioritet: 10 / 30 / 50")
                    Text("• Frist: opptil 20")
                    Text("• Claudes hast: opptil 20")
                    Text("• Ventetid: opptil 10")
                }
                .font(.callout)
            }
        }
        .formStyle(.grouped)
    }
}

struct MacAccounts: View {
    @EnvironmentObject var store: Store
    @State private var showAdd = false
    @State private var sporLoggUt = false
    @State private var sporLeggTil = false
    /// Kontoen Tor vil bytte til mens endringer venter på nett (gk-gjoreliste-1-01)
    @State private var byttTil: String?
    @State private var kontoMelding = ""
    @State private var visTofaktor = false
    var body: some View {
        Form {
            Section {
                ForEach(API.shared.accounts, id: \.self) { mail in
                    HStack {
                        Label(mail, systemImage: "person.crop.circle")
                        Spacer()
                        if mail == store.account {
                            Image(systemName: "checkmark").foregroundStyle(accent)
                        } else {
                            // Venter endringer på nett: valgboks, ellers som før (skisse 1 A, gk-gjoreliste-1-01)
                            Button("Bytt til") { if !store.harVentende { Task { await store.switchAccount(mail) } } else { byttTil = mail } }
                        }
                    }
                }
                // Venter endringer på nett, velger Tor selv om de skal sendes først eller forkastes (Tor 12.12.2026).
                // Uten ventende endringer: som før. På Mac vises valgboksen som et varsel, så den har en kort tittel.
                Button {
                    if !store.harVentende { showAdd = true } else { sporLeggTil = true }
                } label: { Label("Legg til konto", systemImage: "plus") }
                .confirmationDialog("\(store.ventendeTekst) er ikke sendt ennå", isPresented: $sporLeggTil) {
                    Button("Send endringene først, så legg til konto") {
                        Task {
                            if await store.sendVentende() { kontoMelding = ""; showAdd = true }
                            else { kontoMelding = "Endringene kunne ikke sendes nå. Prøv igjen når du har nett." }
                        }
                    }
                    Button("Legg til konto og forkast \(store.ventendeTekst)") { showAdd = true }
                    Button("Avbryt", role: .cancel) {}
                }
                .confirmationDialog("\(store.ventendeTekst) er ikke sendt ennå", isPresented: Binding(get: { byttTil != nil }, set: { if !$0 { byttTil = nil } })) {
                    Button("Send endringene først, så bytt konto") {
                        let mail = byttTil
                        Task {
                            if let mail, await store.switchAccount(mail) { kontoMelding = "" }
                            else { kontoMelding = "Endringene kunne ikke sendes nå. Kontoen er ikke byttet." }
                        }
                    }
                    Button("Bytt konto og forkast \(store.ventendeTekst)") {
                        let mail = byttTil
                        Task { if let mail { await store.switchAccount(mail, forkast: true) } }
                    }
                    Button("Avbryt", role: .cancel) {}
                }
                Button("Logg ut av \(store.account ?? "kontoen")", role: .destructive) {
                    if !store.harVentende { store.logout() } else { sporLoggUt = true }
                }
                .confirmationDialog("\(store.ventendeTekst) er ikke sendt ennå", isPresented: $sporLoggUt) {
                    Button("Send endringene først, så logg ut") {
                        Task {
                            if await store.sendVentende() { kontoMelding = ""; store.logout() }
                            else { kontoMelding = "Endringene kunne ikke sendes nå. Du er fortsatt logget inn." }
                        }
                    }
                    Button("Logg ut og forkast \(store.ventendeTekst)") { store.logout() }
                    Button("Avbryt", role: .cancel) {}
                }
                if !kontoMelding.isEmpty {
                    Text(kontoMelding).foregroundStyle(.secondary)
                }
                Button { visTofaktor = true } label: { Label("Tofaktor", systemImage: "lock.shield") }
                    .disabled(!store.loggedIn)
            } header: {
                Text("Kontoer")
            } footer: {
                Text("Alle kontoene er logget inn samtidig. Påminnelser synkes av iPhone-appen, ikke Mac-en.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Section("Varsler") {
                Button("Slå på varsler for oppgaver med klokkeslett") {
                    UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
                }
            }
        }
        .formStyle(.grouped)
        .sheet(isPresented: $showAdd) { MacLoginView(adding: true).environmentObject(store).frame(width: 460, height: 520) }
        .sheet(isPresented: $visTofaktor) {
            VStack(spacing: 0) {
                TofaktorSide(konto: store.account ?? "", farge: accent, hentOkt: { try await API.shared.okt() }) { API.shared.taInn($0) }
                Button("Lukk") { visTofaktor = false }.keyboardShortcut(.cancelAction).padding(.bottom, 16)
            }
            .frame(width: 460, height: 560)
        }
    }
}
