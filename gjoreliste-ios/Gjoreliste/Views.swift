import SwiftUI
import UIKit
import UserNotifications

/// Grønnfargen for tekst og symboler: lysere i mørk modus, ellers er den vanskelig å lese på svart (samme som i spillene)
let accent = Color(UIColor { $0.userInterfaceStyle == .dark
    ? UIColor(red: 0.18, green: 0.59, blue: 0.45, alpha: 1) : UIColor(red: 0.12, green: 0.42, blue: 0.33, alpha: 1) })
/// Den mørke grønne bak hvit tekst, lik i lys og mørk modus
let accentFyll = Color(red: 0.12, green: 0.42, blue: 0.33)

struct LoginView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    var adding = false
    @State private var email = ""
    @State private var password = ""
    @State private var message = ""
    @State private var busy = false

    var body: some View {
        Form {
            Section {
                Text(adding ? "Legg til konto" : "Gjøreliste").font(.largeTitle.bold())
                Text("Logg inn med e-posten og passordet du laget på nettsiden (knappen «Lag passord» nederst i lista).")
                    .foregroundStyle(.secondary)
            }
            Section {
                TextField("E-post", text: $email)
                    .textContentType(.emailAddress)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                SecureField("Passord", text: $password)
                    .textContentType(.password)
            }
            Section {
                Button(busy ? "Logger inn" : "Logg inn") { Task { await login() } }
                    .disabled(busy || email.isEmpty || password.isEmpty)
                if !message.isEmpty {
                    Text(message).foregroundStyle(.red).font(.footnote)
                }
            }
        }
    }

    private func login() async {
        busy = true
        defer { busy = false }
        let mail = email.trimmingCharacters(in: .whitespaces).lowercased()
        do {
            try await API.shared.signIn(email: mail, password: password)
            UserDefaults.standard.set(mail, forKey: "email")
            password = ""
            if adding { dismiss() }
            await store.accountAdded()
        } catch {
            message = "Kunne ikke logge inn. \(norskFeil(error, innlogging: true))"
        }
    }
}

/// Listene i sidepanelet på den indre skjermen.
enum SideList: Hashable {
    case idag, gjoremal, husarbeid, senereIDag, lagtBort, gjort, venter, prosjekt(String)

    /// Navnet lista lagres under, så valget huskes når iOS har kastet appen ut av minnet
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
        switch s {
        case "idag": self = .idag
        case "gjoremal": self = .gjoremal
        case "husarbeid": self = .husarbeid
        case "senereIDag": self = .senereIDag
        case "lagtBort": self = .lagtBort
        case "gjort": self = .gjort
        case "venter": self = .venter
        default:
            guard s.hasPrefix("p:") else { return nil }
            self = .prosjekt(String(s.dropFirst(2)))
        }
    }
}

/// Holder rede på hvilke rader som synes i hovedlista, så appen kan rulle tilbake dit Tor var (ytelsesgjennomgang
/// 22.12.2026). En vanlig klasse som ingen skjerm observerer: rulling gir ingen ny tegning.
final class SynligeRader {
    private var synlige: [String] = []
    /// Radene som syntes sist en rad kom til syne. Når skjermen rives ned (bytte mellom ytre og indre), forsvinner
    /// radene én og én uten at nye kommer – da står dette igjen som det siste Tor faktisk så.
    private var sist: [String] = []
    func inn(_ id: String) {
        if !synlige.contains(id) { synlige.append(id) }
        sist = synlige
    }
    func ut(_ id: String) { synlige.removeAll { $0 == id } }
    /// Den øverste av radene som syntes, i listas rekkefølge
    func topp(_ rekke: [String]) -> String? {
        let sett = Set(sist)
        return rekke.first { sett.contains($0) } ?? sist.first
    }
}

extension EnvironmentValues {
    @Entry var synligeRader: SynligeRader? = nil
}

/// Melder fra når en rad kommer til syne og forsvinner
struct SporRad: ViewModifier {
    @Environment(\.synligeRader) private var synlige
    let id: String
    func body(content: Content) -> some View {
        content.onAppear { synlige?.inn(id) }.onDisappear { synlige?.ut(id) }
    }
}

struct MainView: View {
    @EnvironmentObject var store: Store
    /// Varsel uten gjøremål som Tor har trykket på (Tor 20.12.2026)
    @ObservedObject private var varsler = VarselVisning.shared
    @State private var selected: TaskRow?
    // Huskes også når iOS har kastet appen ut av minnet i bakgrunnen (ytelsesgjennomgang 22.12.2026, Tors regel:
    // «aldri bytt hvor på en side jeg ser når appen åpner»)
    @SceneStorage("gjoreliste.extra") private var extra = 0   // hvor mange flere enn toppen som vises («Vis fem til»)
    @SceneStorage("gjoreliste.extraChores") private var extraChores = 0
    /// Valgt liste i sidepanelet og øverste synlige oppgave, lagret når appen går i bakgrunnen
    @SceneStorage("gjoreliste.liste") private var listeLagret = ""
    @SceneStorage("gjoreliste.topp") private var toppLagret = ""
    /// Hvilke rader som synes nå, én for hver skjerm (ytre og indre). Ikke observert, så rulling tegner ingenting på nytt.
    @State private var synligSmal = SynligeRader()
    @State private var synligBred = SynligeRader()
    /// Skjermen rulleposisjonen sist ble satt tilbake for (én gang per bytte mellom ytre og indre, og ved oppstart)
    @State private var rulletFor: UserInterfaceSizeClass?
    @Environment(\.scenePhase) private var fase
    @State private var showSettings = false
    @State private var showNew = false
    @State private var showSort = false
    @State private var liste: SideList? = .idag
    /// Søk i oppgavene (2.12.2026, likt på nettsiden)
    @State private var sok = ""
    /// Alle prosjektene i sidepanelet, eller bare de to største (Tor 21.12.2026)
    @AppStorage("gjoreliste.visAlleProsjekter") private var visAlleProsjekter = false
    /// Pausespillene i høyre rute når ingen oppgave er valgt (Tor 21.12.2026)
    @State private var visSpill = false
    @Environment(\.horizontalSizeClass) private var bredde

    var body: some View {
        Group {
            if let p = store.plakat { plakatSkjerm(p) }
            else if bredde == .regular { wide } else { narrow }
        }
        .tint(accent)
        .onAppear { if liste == .idag, let l = SideList(lagret: listeLagret) { liste = l } }
        .onChange(of: liste) { _, ny in listeLagret = ny?.lagret ?? "" }
        .onChange(of: fase) { _, f in
            if f != .active { toppLagret = (bredde == .regular ? synligBred : synligSmal).topp(rekkefolge()) ?? "" }
        }
        .onChange(of: store.openTaskId) { _, _ in openRequested() }
        .onReceive(store.$tasks) { _ in openRequested() }
        // Åpnes en oppgave eller et ark, lukkes tastaturet – og det kommer ikke tilbake når arket lukkes (Tor 19.12.2026)
        .onChange(of: selected?.id) { _, ny in if ny != nil { lukkTastatur() } }
        .onChange(of: showSettings) { _, på in if på { lukkTastatur() } }
        .onChange(of: showNew) { _, på in if på { lukkTastatur() } }
        .sheet(isPresented: $showSettings) {
            SettingsView().environmentObject(store)
        }
        // «Ny oppgave» nederst i søylen åpner et lite ark i stedet for et fast felt i lista (Tor 1.12.2026, forslag A)
        .sheet(isPresented: $showNew) {
            NewTaskSheet().environmentObject(store)
        }
        .overlay(alignment: .bottom) {
            BunnBobler { UndoBanner(item: $0) }
        }
        .sheet(isPresented: $showSort) {
            SorteringView().environmentObject(store)
        }
        // Trykk på et varsel uten gjøremål: infopunktet i samme ark som en åpen oppgave (Tor 20.12.2026)
        // isPresented, ikke item: arket blir stående når teksten fra varselet byttes ut med hele raden fra databasen
        .sheet(isPresented: Binding(get: { varsler.vist != nil }, set: { if !$0 { varsler.lukk() } })) {
            if let v = varsler.vist { VarselDetaljView(rad: v) }
        }
        // «Legg bort → Til en dato» fra lista (fra oppgavearket viser arket det selv)
        .modifier(LeggBortDatoArk(aktiv: selected == nil || bredde == .regular))
    }

    /// Radene i den rekkefølgen hovedlista viser dem, for å finne den øverste som synes
    private func rekkefolge() -> [String] {
        store.dagensHjemmeting().map(\.id) + store.todoList().map(\.id) + store.choreList().map(\.id)
    }

    /// Ruller tilbake dit Tor var: ved bytte mellom ytre og indre skjerm til raden som sto øverst på den andre
    /// skjermen, og ved oppstart til raden som sto øverst da appen gikk i bakgrunnen. Én gang per bytte – ikke når
    /// han kommer tilbake fra en underliste. Sto han øverst, røres ingenting.
    private func rullTilbake(_ rull: ScrollViewProxy, fra andre: SynligeRader) {
        guard rulletFor != bredde else { return }
        let forste = rulletFor == nil
        rulletFor = bredde
        let rekke = rekkefolge()
        let lagret = toppLagret.isEmpty ? nil : toppLagret
        guard let id = forste ? lagret : andre.topp(rekke), id != rekke.first,
              store.tasks.contains(where: { $0.id == id }) else { return }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(60))
            rull.scrollTo(id, anchor: .top)
        }
    }

    // MARK: Plakaten: fridag eller ferie (Tor 24.12.2026, skisse A)
    private func plakatSkjerm(_ p: Plakat) -> some View {
        NavigationStack {
            PlakatView(plakat: p, oppgaver: store.plakatOppgaver.map { ($0.id, $0.t) },
                       gjort: { id in if let t = store.tasks.first(where: { $0.id == id }) { Task { await store.complete(t) } } },
                       apne: { id in selected = store.tasks.first { $0.id == id } },
                       taNed: { withAnimation(.snappy) { store.settPlakat(nede: true) } })
                .refreshable { await store.load() }
                .task { await ticker() }
                .sheet(item: $selected) { t in DetailView(taskId: t.id).environmentObject(store) }
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { showSettings = true } label: { Label("Innstillinger og historikk", systemImage: "gearshape") }
                    }
                    ToolbarItemGroup(placement: .bottomBar) {
                        Spacer()
                        Button { showNew = true } label: { Label("Ny oppgave", systemImage: "plus") }
                            .buttonStyle(.glassProminent)
                    }
                }
        }
    }

    // MARK: Ytre skjerm: én liste
    private var narrow: some View {
        NavigationStack {
            ScrollViewReader { rull in
            List {
                if !sok.trimmingCharacters(in: .whitespaces).isEmpty {
                    sokeresultat(bred: false)
                } else {
                    Section {
                        HeroView()
                            .listRowBackground(Color.clear)
                            .listRowInsets(EdgeInsets(top: 0, leading: 4, bottom: 4, trailing: 4))
                    }
                    todaySections(bred: false)
                }
            }
            .environment(\.rullTil, { (id: String) in withAnimation(.snappy) { rull.scrollTo(id, anchor: .top) } })
            .environment(\.synligeRader, synligSmal)
            .onAppear { rullTilbake(rull, fra: synligBred) }
            // Tastaturet lukkes når du ruller, som i Mail og Meldinger (Tor 19.12.2026)
            .scrollDismissesKeyboard(.immediately)
            .modifier(SidemargTest())
            }
            .searchable(text: $sok, prompt: "Søk i oppgavene")
            .refreshable { await store.load() }
            .task { await ticker() }
            .toolbar { mainToolbar }
        }
        // Arket henger på hele stabelen, så det også åpnes fra «Lagt bort» (12.12.2026)
        .sheet(item: $selected) { t in
            DetailView(taskId: t.id).environmentObject(store)
        }
        .sheet(isPresented: $visSpill) { PausespillView(farge: accent, lukkeknapp: true) }
    }

    // MARK: Indre skjerm: lister | oppgaver | oppgaven, som Påminnelser (Tor 1.12.2026)
    private var wide: some View {
        NavigationSplitView {
            List(selection: $liste) {
                Section {
                    HeroView()
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets(top: 0, leading: 4, bottom: 4, trailing: 4))
                        .selectionDisabled()
                }
                // Tallene regnes ut én gang, uten sortering (feiljakt 12.12.2026)
                let tall = store.sideTall()
                Section("Lister") {
                    sideRow(.idag, "I dag", "sun.max", tall.idag)
                    sideRow(.gjoremal, "Gjøremål", "checklist", tall.gjoremal)
                    sideRow(.husarbeid, "Husarbeid", "house", tall.husarbeid)
                    if tall.senere > 0 { sideRow(.senereIDag, "Senere i dag", "clock", tall.senere) }
                    sideRow(.lagtBort, "Lagt bort", "tray", tall.lagtBort)
                    // «Gjort i dag» og «Gjort» er slått sammen: dagens øverst, historikken under (Tor 13.12.2026)
                    sideRow(.gjort, "Gjort", "checkmark.circle", tall.gjort)
                    // Venter, som fanen på nettsiden (Tor 13.12.2026, skisse fg-gjoreliste-07)
                    NavigationLink(value: SideList.venter) { VenterSideLabel() }
                }
                let prosjekter = store.projects.keys.sorted { (store.projects[$0] ?? $0) < (store.projects[$1] ?? $1) }
                    .map { ($0, tall.prosjekt[$0] ?? 0) }.filter { $0.1 > 0 }
                if !prosjekter.isEmpty {
                    // Bare de to største prosjektene, resten bak «Vis alle prosjekter» (Tor 21.12.2026). Valgt vises alltid.
                    let topp = Set(prosjekter.sorted { $0.1 > $1.1 }.prefix(2).map(\.0))
                    let valgt: String? = { if case .prosjekt(let k) = liste { return k } else { return nil } }()
                    let synlige = visAlleProsjekter ? prosjekter : prosjekter.filter { topp.contains($0.0) || $0.0 == valgt }
                    Section("Prosjekter") {
                        ForEach(synlige, id: \.0) { k, n in
                            sideRow(.prosjekt(k), store.projects[k] ?? k, "folder", n)
                        }
                        if prosjekter.count > 2 {
                            Button { withAnimation(.snappy) { visAlleProsjekter.toggle() } } label: {
                                Label(visAlleProsjekter ? "Vis færre" : "Vis alle prosjekter (\(prosjekter.count - synlige.count) til)",
                                      systemImage: visAlleProsjekter ? "chevron.up" : "chevron.down")
                                    .foregroundStyle(.secondary)
                            }
                            .selectionDisabled()
                        }
                    }
                }
            }
            .navigationTitle("Gjøreliste")
            .navigationSplitViewColumnWidth(min: 240, ideal: 290, max: 340)
        } content: {
            ScrollViewReader { rull in
            List {
                if !sok.trimmingCharacters(in: .whitespaces).isEmpty {
                    sokeresultat(bred: true)
                } else {
                    content(for: liste ?? .idag)
                }
            }
            .environment(\.rullTil, { (id: String) in withAnimation(.snappy) { rull.scrollTo(id, anchor: .top) } })
            .environment(\.synligeRader, synligBred)
            .onAppear { rullTilbake(rull, fra: synligSmal) }
            // Tastaturet lukkes når du ruller, som i Mail og Meldinger (Tor 19.12.2026)
            .scrollDismissesKeyboard(.immediately)
            }
            .searchable(text: $sok, prompt: "Søk i oppgavene")
            .navigationTitle(title(for: liste ?? .idag))
            .refreshable { await store.load() }
            .task { await ticker() }
            .toolbar { mainToolbar }
            .navigationSplitViewColumnWidth(min: 300, ideal: 380, max: 480)
        } detail: {
            if let t = selected {
                DetailView(taskId: t.id, iPanel: true).environmentObject(store).id(t.id)
            } else if visSpill {
                // Pausespill (Tor 21.12.2026): felles kode i felles/Pausespill
                PausespillView(farge: accent)
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button { visSpill = false } label: { Label("Lukk spillene", systemImage: "xmark") }
                        }
                    }
            } else {
                VStack(spacing: 14) {
                    Image(systemName: "checkmark.circle").font(.largeTitle).foregroundStyle(accent)
                    Text("Velg en oppgave for å se den her").font(.title3)
                    Text("Eller ta en kort pause").foregroundStyle(.secondary)
                    Button { visSpill = true } label: {
                        KnappEtikett(tekst: "Pausespill", symbol: "puzzlepiece", hoyde: 30)
                    }
                    .buttonStyle(.bordered)
                    .padding(.top, 4)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .navigationSplitViewStyle(.balanced)
    }

    /// En liste i sidepanelet. Du kan slippe oppgaver på den for å flytte dem.
    private func sideRow(_ l: SideList, _ navn: String, _ symbol: String, _ n: Int) -> some View {
        NavigationLink(value: l) {
            Label(navn, systemImage: symbol)
                .badge(n)
        }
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

    private func flytt(_ t: TaskRow, til l: SideList) async {
        switch l {
        case .idag, .gjoremal: await store.bringBack(t)
        case .lagtBort: await store.ikkeNaa(t)
        case .gjort: await store.complete(t)
        case .prosjekt(let k): await store.setProject(t, k)
        case .husarbeid, .senereIDag, .venter: break
        }
    }

    private func title(for l: SideList) -> String {
        switch l {
        case .idag: return "I dag"
        case .gjoremal: return "Gjøremål"
        case .husarbeid: return "Husarbeid"
        case .senereIDag: return "Senere i dag"
        case .lagtBort: return "Lagt bort"
        case .gjort: return "Gjort"
        case .venter: return "Venter"
        case .prosjekt(let k): return store.projects[k] ?? k
        }
    }

    @ViewBuilder
    private func content(for l: SideList) -> some View {
        switch l {
        case .idag:
            todaySections(bred: true)
        case .gjoremal:
            rows(store.todoList().filter { !store.isChore($0) }, leadFirst: store.settings.forste_stor, empty: "Alt er gjort. Ta fri.")
        case .husarbeid:
            rows(store.ranked(store.openList().filter(store.isChore)), empty: "Ikke noe husarbeid nå.")
        case .senereIDag:
            rows(store.laterToday(), empty: "Ingenting senere i dag.")
        case .lagtBort:
            lagtBortRader(bred: true)
        case .gjort:
            // Dagens gjort øverst, så historikken per dag (Tor 13.12.2026: «slå sammen gjort og gjort i dag»)
            GjortSeksjoner(apne: { selected = $0 })
        case .venter:
            VenterSeksjon()
        case .prosjekt(let k):
            rows(store.projectList(k), empty: "Ingen åpne oppgaver i prosjektet.")
        }
    }

    @ViewBuilder
    private func rows(_ list: [TaskRow], leadFirst: Bool = false, empty: String) -> some View {
        Section {
            if list.isEmpty { Text(empty).foregroundStyle(.secondary) }
            ForEach(list) { t in
                TaskRowView(task: t, lead: leadFirst && t.id == list.first?.id, bred: true) { selected = t }
            }
        }
        .animation(.spring(duration: 0.45), value: list.map(\.id))
    }

    /// «Lagt bort»: én liste uten dag-overskrifter, nærmeste først. Samme rader på den ytre og den indre skjermen.
    @ViewBuilder
    private func lagtBortRader(bred: Bool) -> some View {
        let list = store.lagtBortList()
        Section {
            if list.isEmpty { Text("Ingenting er lagt bort.").foregroundStyle(.secondary) }
            ForEach(list) { t in
                TaskRowView(task: t, lead: false, bred: bred) { selected = t }
            }
        }
        .animation(.spring(duration: 0.45), value: list.map(\.id))
    }

    /// Treff i alle oppgavene: åpne først, så gjort og strøket (dempet)
    @ViewBuilder
    private func sokeresultat(bred: Bool) -> some View {
        let treff = store.sok(sok)
        Section {
            if treff.isEmpty {
                Text("Ingen oppgaver med «\(sok)».").foregroundStyle(.secondary)
            }
            ForEach(treff) { t in
                let ferdig = (t.done ?? false) || (t.dropped ?? false)
                if ferdig {
                    Button { selected = t } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(t.t).foregroundStyle(.secondary).strikethrough(t.done ?? false)
                            Text((t.dropped ?? false) ? "Strøket" : "Gjort").font(.caption).foregroundStyle(.tertiary)
                        }
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        if t.e == nil {
                            Button { Task { await store.settTilbake(t) } } label: { Label("Sett tilbake", systemImage: "arrow.uturn.backward") }
                        }
                    }
                } else {
                    TaskRowView(task: t, lead: false, bred: bred) { selected = t }
                }
            }
        } header: {
            Text(treff.count == 1 ? "1 treff" : "\(treff.count) treff")
        }
    }

    /// Gjøremål og husarbeid (og senere i dag), brukt på den ytre skjermen og under «I dag» på den indre.
    @ViewBuilder
    private func todaySections(bred: Bool) -> some View {
        // To lister: gjøremål og husarbeid, hver sortert etter score (eller én samleliste, se Innstillinger).
        let todo = store.todoList()
        // Regnes én gang per tegning, ikke fire ganger (gk-gjoreliste-1-07)
        let husarbeid = store.choreList()
        // Kortet «Klar til å trykke» står midt i lista, ikke som egen rad i tillegg (Tor 18.12.2026)
        let klar = store.klarOppgaver(todo)
        SidenSistKort()
        // «Dagens hjemmeting» (Tor 18.12.2026): 2–3 husarbeid øverst til Hjemme-ringen er full. Erstatter
        // husarbeid-seksjonen nederst; hele husarbeidslista ligger i sidepanelet og i raden «Husarbeid» under.
        let hjemme = store.dagensHjemmeting()
        if !hjemme.isEmpty {
            Section {
                ForEach(hjemme) { t in
                    TaskRowView(task: t, lead: false, bred: bred) { selected = t }
                        .modifier(SporRad(id: t.id))
                }
            } header: {
                // Stokke-knappen helt til høyre i overskriften viser tre andre – erstatter raden «Vis 3 andre»
                // (Tor 19.12.2026, skisse A: sparer en hel rad)
                HStack {
                    Text("Dagens hjemmeting")
                    Spacer()
                    if husarbeid.count > hjemme.count {
                        Button {
                            withAnimation { store.hjemmeForskyv += 1 }
                        } label: {
                            Image(systemName: "shuffle").font(.body.weight(.semibold))
                        }
                        .buttonStyle(.borderless)
                        .tint(accent)
                        .accessibilityLabel("Vis \(hjemme.count) andre husarbeid")
                    }
                }
            }
            .animation(.spring(duration: 0.45), value: hjemme.map(\.id))
        }
        listSection(store.settings.tody_samlet ? "Gjøremål og husarbeid" : "Gjøremål", todo.filter { t in !klar.contains { $0.id == t.id } }, extra: $extra,
                    empty: "Alt er gjort. Ta fri.", leadFirst: store.settings.forste_stor, bred: bred, klar: klar, handle: true)
        TellerSeksjon()
        let later = store.laterToday()
        if !later.isEmpty {
            Section("Senere i dag") {
                ForEach(later) { t in
                    Button { selected = t } label: {
                        LabeledContent(t.t, value: t.kl ?? "")
                    }
                    .foregroundStyle(.secondary)
                }
            }
        }
        // Ytre skjerm: én rad nederst som åpner «Lagt bort» (på den indre skjermen ligger lista i sidepanelet)
        // Venter og Gjort (i dag og hele historikken) står på samme måte (Tor 13.12.2026, skisse fg-gjoreliste-07)
        let bortlagt = store.lagtBortList().count
        if !bred {
            Section {
                if !store.settings.tody_samlet && !husarbeid.isEmpty {
                    NavigationLink {
                        List { listSection("Husarbeid", husarbeid, extra: $extraChores, empty: "Ikke noe husarbeid nå.", bred: false) }
                            .navigationTitle("Husarbeid")
                    } label: {
                        Label("Husarbeid", systemImage: "house")
                            .badge(husarbeid.count)
                    }
                }
                if bortlagt > 0 {
                    NavigationLink {
                        List { lagtBortRader(bred: false) }
                            .navigationTitle("Lagt bort")
                    } label: {
                        Label("Lagt bort", systemImage: "tray")
                            .badge(bortlagt)
                    }
                }
                if store.venterTall().alle > 0 {
                    NavigationLink {
                        List { VenterSeksjon() }
                            .navigationTitle("Venter")
                            .refreshable { await store.load() }
                    } label: {
                        VenterSideLabel()
                    }
                }
                NavigationLink {
                    List { GjortSeksjoner(apne: { selected = $0 }) }
                        .navigationTitle("Gjort")
                        .refreshable { await store.load() }
                } label: {
                    GjortSideLabel()
                }
                // Pausespill (Tor 21.12.2026): på den indre skjermen ligger de i den tomme høyre ruten
                Button { visSpill = true } label: {
                    Label("Pausespill", systemImage: "puzzlepiece")
                }
            }
        }
        // Feil står i banneret øverst (gk-gjoreliste-1-04), ikke her nederst
        // «Innlogget som …» står under Kontoer i Innstillinger, ikke nederst i lista (Tor 19.12.2026)
    }

    @ToolbarContentBuilder
    private var mainToolbar: some ToolbarContent {
        // Lukk tastaturet: knapp rett over tastaturet, siden søylen ikke kan nås mens det er oppe (Tor 19.12.2026).
        // Lukker også feltet hvis det er tomt.
        ToolbarItemGroup(placement: .keyboard) {
            Spacer()
            Button {
                lukkTastatur()
                withAnimation(.spring(duration: 0.35)) { store.siSkriv = nil }
            } label: {
                Label("Lukk tastaturet", systemImage: "keyboard.chevron.compact.down")
            }
        }
        // Innstillinger (tannhjul) i sin egen kapsel øverst, husarbeidsknappene samlet i én under (Tor 19.12.2026).
        // Grønne ikoner beholdes: de hører til appen, svart er systemknapper som Tilbake.
        ToolbarItem(placement: .topBarTrailing) {
            Button { showSettings = true } label: {
                Label("Innstillinger og historikk", systemImage: "gearshape")
            }
        }
        // Plakaten tatt ned: knapp i søylen for å sette den opp igjen (Tor 24.12.2026)
        if let p = store.plakatTattNed {
            ToolbarItem(placement: .topBarTrailing) {
                Button { withAnimation(.snappy) { store.settPlakat(nede: false) } } label: {
                    Label("Sett opp plakaten", systemImage: p.symbol)
                }
            }
        }
        // Vanlige ikonknapper havner i knapperaden på siden. Tallet for i dag tegnes inn i ikonet.
        ToolbarItemGroup(placement: .topBarTrailing) {
            ForEach(Chains.groups, id: \.id) { g in ChainToolbarButton(group: g) }
            // Sorteringsrunden for nye oppgaver fra Claude (Tor 3.12.2026). Merket viser bare én runde (maks 20).
            // Regnes én gang (gk-gjoreliste-1-07)
            let sortering = store.aktiv(.sortering) ? store.sorteringsListe().count : 0
            if sortering > 0 {
                Button { showSort = true } label: {
                    Label("Sorter nye oppgaver", systemImage: "rectangle.stack")
                }
                .badge(min(sortering, SorteringView.rundeStr))
            }
        }
        // «Ny oppgave» uthevet nederst i søylen, der tommelen hviler (Tor 30.11.2026)
        ToolbarItemGroup(placement: .bottomBar) {
            Spacer()
            Button { showNew = true } label: { Label("Ny oppgave", systemImage: "plus") }
                .buttonStyle(.glassProminent)
                .accessibilityLabel("Ny oppgave")
        }
    }

    /// Oppgaver med klokkeslett dukker opp når tiden er inne.
    private func ticker() async {
        var n = 0
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(30))
            store.tick()
            // Tellerne teller ned av seg selv (Tor 7.12.2026): nytt tall hvert minutt mens appen er åpen
            n += 1
            // Bare når innboksene vises og Live ikke står (Live melder endringer i tellerne selv, gk-gjoreliste-1-08)
            if n % 2 == 0 && store.settings.innbokser && !GjoreLive.shared.tilkoblet { await store.lastTellere() }
        }
    }

    /// Viser de øverste (antall i innstillingene) og «Vis 5 til» for resten. Den brede skjermen viser 5 flere.
    @ViewBuilder
    private func listSection(_ title: String, _ list: [TaskRow], extra: Binding<Int>, empty: String,
                             leadFirst: Bool = false, bred: Bool = false, klar: [TaskRow] = [], handle: Bool = false) -> some View {
        let n = min(list.count, max(1, store.settings.antall) + (bred ? 5 : 0))
        let shown = min(extra.wrappedValue, list.count - n)
        let left = list.count - n - shown
        let synlige = Array(list.prefix(n + shown))
        Section {
            // Handlelista som ÉN rad (Tor 21.12.2026, skisse 3A): borte når lista er tom, trykk åpner den felles lista
            if handle { HandleGjoremalRad(poeng: Store.handlePoengVerdi, farge: accent) }
            if list.isEmpty && klar.isEmpty { Text(empty).foregroundStyle(.secondary) }
            // Kortene spres: etter rad 3, 6, 9 og 12 (Tor 18.12.2026). Er lista kortere, kommer resten nederst.
            ForEach(Array(synlige.enumerated()), id: \.element.id) { i, t in
                TaskRowView(task: t, lead: leadFirst && t.id == list.first?.id, bred: bred) { selected = t }
                    .modifier(SporRad(id: t.id))
                if (i + 1) % 3 == 0, (i + 1) / 3 - 1 < klar.count {
                    let k = klar[(i + 1) / 3 - 1]
                    KlarKort(task: k) { selected = k }.id(k.id)
                        .listRowSeparator(.hidden)
                }
            }
            ForEach(Array(klar.dropFirst(synlige.count / 3))) { k in
                KlarKort(task: k) { selected = k }.id(k.id)
                    .listRowSeparator(.hidden)
            }
            if left > 0 {
                Button {
                    // Uten animasjon: med den sprang lista oppover, så Tor måtte rulle opp igjen for å lese (19.12.2026).
                    // De nye radene kommer rett under, og du blir stående der du er.
                    var t = Transaction(); t.disablesAnimations = true
                    withTransaction(t) { extra.wrappedValue = shown + 5 }
                } label: {
                    Label("Vis \(min(5, left)) til", systemImage: "chevron.down")
                }
            } else if shown > 0 {
                Button {
                    withAnimation { extra.wrappedValue = 0 }
                } label: {
                    Label("Vis færre", systemImage: "chevron.up")
                }
            }
        } header: {
            Text(title)
        } footer: {
            if left > 0 { Text("\(left) til i lista.") }
        }
        // Kortene er med, så et kort som forsvinner etter et valg i «Claude foreslår» glir ut (Tor 21.12.2026: «poppet vekk»)
        .animation(.spring(duration: 0.45), value: list.map(\.id) + klar.map { "kort-" + $0.id })
    }

    /// Åpner oppgaven en widget pekte på, når lista er lastet.
    private func openRequested() {
        guard let id = store.openTaskId, let t = store.tasks.first(where: { $0.id == id }) else { return }
        selected = t
        store.openTaskId = nil
    }
}

/// Lite ark for ny oppgave. Retur legger til og lukker; «Neste» lar deg skrive en til; «Gjort med en gang» huker av.
struct NewTaskSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    /// Arket er på vei ned etter et valg: det som skjer i feltet nå, er ikke en kladd
    @State private var lukkes = false
    private var tom: Bool { text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        NavigationStack {
            Form {
                // Retur slipper ikke tastaturet først, så arket og tastaturet går ned sammen i én bevegelse
                // (ellers faller arket til en mellomstilling før det forsvinner – Tor 1.12.2026).
                ReturnField(placeholder: "Noe du må huske?", text: $text,
                            onDone: { legg(.gjort) }, onNext: { legg(.neste) }) { legg(.lukk) }
                    .frame(minHeight: 22)
            }
            .navigationTitle("Ny oppgave")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Avbryt") { lukkes = true; text = ""; NyKladd.tom(); dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Legg til") { legg(.lukk) }.disabled(tom) }
            }
        }
        .presentationDetents([.height(220)])
        .presentationDragIndicator(.visible)
        // Sveipes arket ned, eller rydder systemet bort appen, står teksten der neste gang (kontroll 22.12.2026)
        .onAppear { if text.isEmpty { text = NyKladd.les() } }
        // Etter «Legg til», «Gjort med en gang» og «Avbryt» lagres ingenting: autokorrektur kan legge ordet tilbake i feltet
        // idet arket lukkes, og da sto det sendte der igjen neste gang (kontroll 22.12.2026)
        .onChange(of: text) { _, ny in if !lukkes { NyKladd.lagre(ny) } }
    }

    private enum Modus { case lukk, neste, gjort }
    private func legg(_ m: Modus) {
        let v = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !v.isEmpty else { return }
        if m != .neste { lukkes = true }
        text = ""
        NyKladd.tom()
        switch m {
        case .lukk: Task { await store.add(v) }; dismiss()
        case .neste: Task { await store.add(v) }
        case .gjort: Task { await store.addDone(v) }; dismiss()
        }
    }
}

// MARK: - Toppen: det store tallet (Tor 30.11.2026, se gjoreliste-ios/DESIGN.md)
// A «Poengtavla» er standard. B «Dagens strekning» velges i Innstillinger. Nettsiden har det samme.

struct HeroView: View {
    @EnvironmentObject var store: Store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .largeTitle) private var big: CGFloat = 72
    @State private var gain = 0
    @State private var showGain = false
    /// Tallet som vises mens det teller opp etter «siden sist» (nil = det ekte tallet)
    @State private var visTall: Int?
    @State private var visBeste = false
    @Environment(\.dynamicTypeSize) private var skrift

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
        .sensoryFeedback(.success, trigger: reached) { old, new in !old && new }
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

    /// Siden sist (skisse B): tallet starter der det sto da Tor gikk, og teller opp til det det er nå
    private func tellOpp(_ s: SidenSist?) {
        guard let s, s.ny, s.pluss > 0, !reduceMotion, visTall == nil else { return }
        visTall = s.fra
        Task {
            try? await Task.sleep(for: .seconds(0.5))
            withAnimation(.spring(duration: 1.1, bounce: 0.2)) { visTall = nil }
        }
    }

    // MARK: A · Poengtavla

    private func tavle(_ st: (n: Int, p: Int), goal: Int, ms: (verdi: Int, mal: Int, tekst: String, nadd: Bool)) -> some View {
        // Ingen hilsen øverst (Tor 19.12.2026). Ukas beste vises når du trykker på tallet (skisse A).
        VStack(alignment: .leading, spacing: 10) {
            tallRad(spacing: 12) {
                Button { if store.weekBest() > 0 { visBeste = true } } label: { bigNumber(st.p) }
                    .buttonStyle(.plain)
                    .popover(isPresented: $visBeste) {
                        Label("Ukas beste \(store.weekBest())", systemImage: "trophy.fill")
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 14).padding(.vertical, 10)
                            .presentationCompactAdaptation(.popover)
                    }
                    .accessibilityHint("Viser ukas beste")
            } tekst: {
                VStack(alignment: .leading, spacing: 2) {
                    Text("poeng i dag").font(.headline)
                    // «5 av 23 oppgaver» – forklarer stripa og erstatter brikken «5 gjort» (Tor 19.12.2026)
                    Text(store.aktiv(.dagsmal) ? "\(ms.verdi) av \(ms.mal) oppgaver" : ms.tekst)
                        .font(.subheadline).foregroundStyle(.secondary)
                }
            }
            sidenSistLinje()
            bar(value: stripe(Double(ms.verdi) / Double(max(1, ms.mal)), p: st.p))
            chips(st)
        }
        .padding(.vertical, 4)
    }

    // MARK: B · Dagens strekning

    private func strekning(_ st: (n: Int, p: Int), goal: Int, ms: (verdi: Int, mal: Int, tekst: String, nadd: Bool)) -> some View {
        let frac = min(1, Double(ms.verdi) / Double(max(1, ms.mal)))
        let dagsmal = store.aktiv(.dagsmal)
        let next = ((st.p / 25) + 1) * 25
        return VStack(alignment: .leading, spacing: 8) {
            Text("\(st.n) gjort").font(.subheadline).foregroundStyle(.secondary)
            tallRad(spacing: 10) {
                bigNumber(st.p)
            } tekst: {
                Group {
                    if dagsmal {
                        // Får ikke hele teksten plass ved tallet, deles den ved prikken – før ble den «poeng · 8 a…»
                        ViewThatFits(in: .horizontal) {
                            Text("poeng · \(ms.verdi) av \(ms.mal) unna").fixedSize()
                            VStack(alignment: .leading, spacing: 0) {
                                Text("poeng")
                                Text("\(ms.verdi) av \(ms.mal) unna").fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    } else {
                        Text("av \(goal)")
                    }
                }
                .font(.title3.weight(.semibold)).foregroundStyle(.secondary)
            }
            sidenSistLinje()
            TrackView(fraction: stripe(frac, p: st.p))
                .frame(height: 54)
                .accessibilityHidden(true)
            Text(dagsmal ? "\(ms.tekst)." : (next >= goal ? "\(goal - st.p) poeng igjen til målet." : "Neste stasjon om \(next - st.p) poeng."))
                .font(.subheadline).foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }

    /// Tallet, teksten ved siden av og Hjemme-ringen (begge variantene). Med de største skriftene står teksten under
    /// tallet: ved siden av ble hvert ord brutt midt i.
    private func tallRad(spacing: CGFloat, @ViewBuilder _ tall: () -> some View, @ViewBuilder tekst: () -> some View) -> some View {
        let t = tall(), x = tekst()
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 8) {
                HStack(alignment: .lastTextBaseline, spacing: spacing) {
                    t
                    if !skrift.isAccessibilitySize { x }
                }
                .overlay(alignment: .topTrailing) { gainBadge }
                Spacer(minLength: 8)
                HjemmeRing()
            }
            if skrift.isAccessibilitySize { x.fixedSize(horizontal: false, vertical: true) }
        }
    }

    // MARK: Målet nådd (begge variantene)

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
            // Rådet skal kunne leses helt ut: brytes, aldri kuttet
            Text(store.ajourLinje())
                .font(.footnote).opacity(0.85)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
        }
            // Ringen har egen plass, så ajour-teksten brytes før den (feiljakt gjoreliste-dagsmal-tekst-under-hjemme-ring)
            Spacer(minLength: 0)
            HjemmeRing(farge: .white)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(accentFyll.gradient, in: .rect(cornerRadius: 26))
        .overlay(alignment: .topTrailing) { Confetti().allowsHitTesting(false).accessibilityHidden(true) }
        .overlay(alignment: .topTrailing) { gainBadge.foregroundStyle(.white).padding(14) }
    }

    // MARK: Deler

    /// «+214 fra Regnskap, Fiken og Brev mens du var borte» – bare når det er nytt
    @ViewBuilder private func sidenSistLinje(farge: Color = .green) -> some View {
        if let s = store.sidenSist, s.ny, s.dag == store.today {
            Label(s.tekst, systemImage: "sparkles")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(farge)
                .fixedSize(horizontal: false, vertical: true)
                .transition(.opacity)
        }
    }

    private func bigNumber(_ p: Int, color: Color = accent) -> some View {
        let vis = visTall ?? p
        return Text("\(vis)")
            .font(.system(size: big, weight: .heavy, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(color)
            .contentTransition(.numericText(value: Double(vis)))
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            // Bare bredden får krympe tallet – aldri at linja «fra Regnskap …» tar høyden (Tor: like stort hele tiden)
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private var gainBadge: some View {
        if showGain {
            Text("+\(gain)")
                .font(.title2.weight(.heavy))
                .foregroundStyle(.green)
                .transition(reduceMotion ? .opacity : .asymmetric(insertion: .scale(scale: 0.4).combined(with: .opacity),
                                                                    removal: .move(edge: .top).combined(with: .opacity)))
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
                Capsule().fill(accent.gradient).frame(width: max(10, g.size.width * min(1, value)))
            }
        }
        .frame(height: 10)
        .accessibilityHidden(true)
    }

    private func chips(_ st: (n: Int, p: Int)) -> some View {
        // Én lav linje som alltid får plass – aldri sideveis rulling (Tor 19.12.2026). Er det for trangt, kortes
        // tekstene; ukas beste er tatt ut av raden og vises når du trykker på tallet.
        // Ajour regnes én gang, ikke én gang per utgave av raden (feiljakt 20.12.2026)
        let ajour: (tekst: String, trend: Int?)? = store.aktiv(.ajour) ? (store.ajourTekst(), store.ajourTrend()) : nil
        let andre = store.andreTing(on: store.today)   // én gang, ikke én per utgave av raden (gk-gjoreliste-1-07)
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) { chipItems(st, kort: 0, ajour: ajour, andre: andre) }
            HStack(spacing: 6) { chipItems(st, kort: 1, ajour: ajour, andre: andre) }
            HStack(spacing: 5) { chipItems(st, kort: 2, ajour: ajour, andre: andre) }
            // Stor skrift: får ikke de korteste tekstene plass, får brikkene tak på skriftstørrelsen. Før ble raden
            // bredere enn skjermen, og hele toppen ble kuttet i begge ender
            HStack(spacing: 5) { chipItems(st, kort: 1, ajour: ajour, andre: andre) }.dynamicTypeSize(...DynamicTypeSize.xxLarge)
            HStack(spacing: 5) { chipItems(st, kort: 2, ajour: ajour, andre: andre) }.dynamicTypeSize(...DynamicTypeSize.xxLarge)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func chipItems(_ st: (n: Int, p: Int), kort: Int, ajour: (tekst: String, trend: Int?)?,
                                        andre: (antall: Int, rader: Int)) -> some View {
        // Dager på rad er tatt ut; «andre ting» fra de andre appene står ved siden av gjøremålene (Tor 16.12.2026)
        // «X gjort» er flyttet opp til linja ved tallet («5 av 23 oppgaver», Tor 19.12.2026)
        if !store.aktiv(.dagsmal) {
            Chip(symbol: "checkmark.circle.fill", tint: accent, text: kort == 2 ? "\(max(0, st.n - andre.rader))" : "\(max(0, st.n - andre.rader)) gjort")
                .accessibilityLabel("\(max(0, st.n - andre.rader)) gjøremål gjort")
        }
        if andre.antall > 0 {
            Chip(symbol: "checkmark.circle.fill", tint: .green, text: kort < 2 ? "+\(andre.antall) andre" : "+\(andre.antall)")
                .accessibilityLabel("\(andre.antall) andre ting gjort")
        }
        if let ajour {
            let trend = ajour.trend
            Chip(symbol: "target", tint: .teal, text: kort < 2 ? ajour.tekst : ajour.tekst.replacingOccurrences(of: "Ajour: ", with: "").replacingOccurrences(of: "Ajour ", with: ""),
                 pil: trend.map { $0 < 0 ? "arrow.down" : ($0 > 0 ? "arrow.up" : "arrow.right") }, pilFarge: (trend ?? 0) < 0 ? accent : .secondary)
                .accessibilityLabel(ajour.tekst + (trend.map { $0 < 0 ? ", du tar innpå" : ($0 > 0 ? ", flytter seg lenger fram" : ", uendret") } ?? ""))
        }
        // Er det trangt, forsvinner «Siden sist» heller enn å bli et kryptisk «+80» (Tor 19.12.2026)
        if kort == 0, let s = store.sidenSist, !s.ny, s.dag == store.today, s.pluss > 0 {
            Chip(symbol: "sparkles", tint: .green, text: "Siden sist +\(s.pluss)")
                .accessibilityLabel("Siden sist: \(s.tekst)")
        }
    }

}

private struct Chip: View {
    let symbol: String
    let tint: Color
    let text: String
    /// Liten pil etter teksten (Ajour: ned = du tar innpå, opp = datoen flytter seg fram – grå, aldri rød)
    var pil: String? = nil
    var pilFarge: Color = .secondary
    var body: some View {
        Label {
            HStack(spacing: 2) {
                Text(text).fixedSize()
                if let pil { Image(systemName: pil).font(.caption.weight(.bold)).foregroundStyle(pilFarge) }
            }
        } icon: { Image(systemName: symbol).foregroundStyle(tint) }
            .labelStyle(TettLabel())
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Color(.secondarySystemGroupedBackground), in: .capsule)
    }
}

/// B: toget kjører mot dagsmålet, med en stasjon for hver 25. del.
private struct TrackView: View {
    let fraction: Double
    private let stations: [Double] = [0, 0.25, 0.5, 0.75, 1]
    var body: some View {
        GeometryReader { g in
            let w = g.size.width - 16
            let y: CGFloat = 32
            ZStack(alignment: .topLeading) {
                Path { p in p.move(to: CGPoint(x: 8, y: y)); p.addLine(to: CGPoint(x: 8 + w, y: y)) }
                    .stroke(Color(.systemGray3), style: StrokeStyle(lineWidth: 4, lineCap: .round, dash: [8, 4]))
                Path { p in p.move(to: CGPoint(x: 8, y: y)); p.addLine(to: CGPoint(x: 8 + w * fraction, y: y)) }
                    .stroke(accent, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                ForEach(stations, id: \.self) { s in
                    let on = fraction >= s
                    Circle()
                        .fill(on ? accent : Color(.systemBackground))
                        .strokeBorder(on ? accent : Color(.systemGray3), lineWidth: 3)
                        .frame(width: 16, height: 16)
                        .position(x: 8 + w * s, y: y)
                    if s > 0 {
                        Text(s == 1 ? "Mål" : "\(Int(s * 100))")
                            .font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                            // Siste stasjon står helt til høyre: teksten slutter ved kanten i stedet for å stikke ut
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

/// Litt konfetti i hjørnet når dagsmålet er nådd. Står stille (ingen animasjon), så den passer også med «Reduser bevegelse».
private struct Confetti: View {
    private let bits: [(x: CGFloat, y: CGFloat, r: Double, c: Color)] = [
        (-30, 14, 20, .yellow), (-80, 28, -30, .orange), (-130, 10, 50, .cyan),
        (-50, 52, -10, .pink), (-110, 60, 70, .white), (-170, 34, -60, .green),
    ]
    var body: some View {
        ZStack(alignment: .topTrailing) {
            ForEach(bits.indices, id: \.self) { i in
                RoundedRectangle(cornerRadius: 2)
                    .fill(bits[i].c)
                    .frame(width: 7, height: 12)
                    .rotationEffect(.degrees(bits[i].r))
                    .offset(x: bits[i].x, y: bits[i].y)
            }
        }
        .frame(width: 200, height: 80, alignment: .topTrailing)
    }
}

struct TaskRowView: View {
    @EnvironmentObject var store: Store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let task: TaskRow
    let lead: Bool
    var bred: Bool = false
    let open: () -> Void
    @State private var visUke = false
    @AppStorage(UkeValg.plasseringNokkel) private var ukePlassering = "begge"
    @State private var huket = false
    /// Sveip «Stryk» spør om grunnen, som «Stryk fordi» i ⋯-menyen (Tor 20.12.2026)
    @State private var strykGrunn = false

    /// «(Tody)» blir et lite hus-ikon, så husarbeidet får plass på én linje (Tor 19.12.2026).
    /// Én linje når den får plass, ellers litt mindre skrift, ellers brytes den – aldri «…».
    /// Bare husarbeid prøver flere varianter – vanlige rader er én tekst, så lista ikke hakker (Tor 19.12.2026).
    @ViewBuilder private var tittelBlokk: some View {
        let tt = Store.todyTittel(task.t)
        if tt.1 {
            // Samme skrift som resten av lista – den mindre varianten så for liten ut (Tor 19.12.2026)
            tittelLinje(tt.0, tody: true, font: lead ? .headline : .subheadline)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            Text(task.t)
                .font(lead ? .headline : .subheadline)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func tittelLinje(_ t: String, tody: Bool, font: Font) -> some View {
        // «Vask toalettet · bad nede»: rommet i grått etter prikken (Tor 19.12.2026)
        let deler = t.components(separatedBy: " · ")
        return HStack(alignment: .firstTextBaseline, spacing: 4) {
            if deler.count == 2 {
                Text("\(deler[0]) \(Text("· \(deler[1])").foregroundStyle(.secondary))").font(font)
            } else {
                Text(t).font(font)
            }
            if tody {
                Image(systemName: "house").font(.caption).foregroundStyle(.secondary)
                    .accessibilityLabel("Husarbeid fra Tody")
            }
        }
    }

    /// Litt mer kontekst når raden trykkes (Tor 21.12.2026: «alt er 1 linje nå»): notatet (høyst tre linjer, som en
    /// forhåndsvisning i Mail), og kilde og frist på én linje. Aldri en tekstvegg.
    @ViewBuilder private var kontekstVedTrykk: some View {
        let notat = (task.w ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let kilde = store.kildeKort(task)
        if !notat.isEmpty || kilde != nil || task.frist != nil {
            VStack(alignment: .leading, spacing: 4) {
                if !notat.isEmpty {
                    Text(notat).font(.subheadline).lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if kilde != nil || task.frist != nil {
                    HStack(spacing: 10) {
                        if let k = kilde { Label(k.0, systemImage: k.1) }
                        if let fr = task.frist {
                            Label("Frist " + Day.label(fr, today: store.today).lowercased(), systemImage: "calendar")
                        }
                    }
                    .font(.caption).foregroundStyle(.secondary)
                    .labelStyle(TettLabel())
                }
            }
            .padding(.top, 4)
        }
    }

    /// Under tittelen: feltet som spretter ut ved trykk (med ring og nettside, skisse B) og valgboksen fra Claude.
    @ViewBuilder private var siDel: some View {
        // Trykk på oppgaven: feltet spretter ut her (Tor 19.12.2026). ⓘ ved feltet åpner hele oppgaven.
        if store.siSkriv == task.id, store.siFor(task.id) == nil {
            kontekstVedTrykk
            // Ring og nettside ved feltet (Tor 19.12.2026, skisse B)
            RaskeHandlinger(task: task).padding(.top, 4)
            SiInput(task: task, autofokus: true, apne: open)
                .padding(.top, 4)
                .transition(.move(edge: .top).combined(with: .opacity))
        }
        if store.siApen.contains(task.id), let r = store.siFor(task.id), r.status == "klar" {
            SiValgBoks(task: task, rad: r)
                .padding(.top, 4)
                .transition(.scale(scale: 0.5, anchor: .top).combined(with: .opacity))
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
        HStack(alignment: .top, spacing: 12) {
            // Sirkelen fylles, telefonen gir et lite «suksess»-dunk, og raden står litt før den forsvinner,
            // som i Påminnelser (Tor 30.11.2026)
            Button {
                guard !huket else { return }
                withAnimation(reduceMotion ? nil : .spring(duration: 0.3, bounce: 0.4)) { huket = true }
                Task {
                    try? await Task.sleep(for: .seconds(reduceMotion ? 0.2 : 0.8))
                    await store.complete(task)
                    // Gikk avkryssingen ikke gjennom (oppgaven er fortsatt åpen), skal haken bort igjen (Tor 14.12.2026)
                    if store.tasks.first(where: { $0.id == task.id }).map(store.isOpenIgnoringTime) ?? false { huket = false }
                }
            } label: {
                // «Si noe om denne» (Tor 18.12.2026): spinnende grønn ring mens Claude jobber, gave når valgene er klare
                Group {
                    if store.siFor(task.id)?.status == "jobber" {
                        SiRing()
                    } else if store.siFor(task.id)?.status == "klar" {
                        SiGave()
                    } else {
                        Image(systemName: huket ? "checkmark.circle.fill" : "circle")
                            .font(.title2)
                            .foregroundStyle(huket ? AnyShapeStyle(accent) : AnyShapeStyle(.secondary))
                            .contentTransition(.symbolEffect(.replace))
                    }
                }
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.leading, -8)
            .padding(.vertical, -10)
            .sensoryFeedback(.success, trigger: huket) { _, ny in ny }
            .accessibilityLabel("Merk som gjort")
            // Angre (Tor 14.12.2026): raden kom tilbake med haken på og kunne ikke krysses av igjen.
            // SwiftUI beholdt `huket` for samme oppgave, så den nullstilles når raden vises igjen eller blir åpen.
            .onAppear { huket = false }
            .onChange(of: task.done == true || task.dropped == true) { _, lukket in if !lukket { huket = false } }

            VStack(alignment: .leading, spacing: 3) {
                if lead {
                    Text("Neste").font(.caption.bold()).textCase(.uppercase).foregroundStyle(accent)
                }
                // Kompakt (forslag A, Tor 1.12.2026): litt mindre skrift. Titler kuttes aldri (Tor 12.12.2026): hele teksten brytes over flere linjer.
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    tittelBlokk
                    // ✦ = Claude har gjort denne klar; den blir kort når du har tatt en av de andre (Tor 18.12.2026)
                    if store.kanKlar(task) {
                        Image(systemName: "sparkles").font(.caption).foregroundStyle(accent)
                            .accessibilityLabel("Klar til å trykke")
                    }
                    ringMerke
                    Spacer(minLength: 0)
                }
                // Indre skjerm: kilde og frist på samme linje
                if bred, store.kildeKort(task) != nil || task.frist != nil {
                    HStack(spacing: 10) {
                        if let k = store.kildeKort(task) { Label(k.0, systemImage: k.1) }
                        if let f = task.frist {
                            Label("Frist " + Day.label(f, today: store.today).lowercased(), systemImage: "calendar")
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .labelStyle(TettLabel())
                }
                if task.star == 1 {
                    Label("viktig", systemImage: "star.fill").font(.caption).foregroundStyle(accent)
                }
                // Lagt bort: diskret grå linje, aldri «i morgen» eller ukedag (Tor 12.12.2026)
                if let bort = store.lagtBortTekst(task) {
                    // «Hent tilbake» står på linja under tittelen, så tittelen får hele bredden (Tor 19.12.2026)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(bort).font(.caption).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        if lagtBort {
                            Button { Task { await store.bringBack(task) } } label: {
                                KnappEtikett(tekst: "Hent tilbake", symbol: "arrow.uturn.backward", hoyde: 26).font(.caption)
                            }
                            .buttonStyle(.bordered)
                            .tint(.primary)
                        }
                    }
                }
                // Uka fra kalenderen glir ned rett under oppgaven (Tor 21.12.2026, skisse godkjent)
                if let a = task.avtale, ukePlassering != "oppgaven", task.done != true, task.dropped != true {
                    UkeLinje(task: task, avtale: a, apen: $visUke)
                }
                SiMerke(task: task)
                siDel
            }
            .contentShape(Rectangle())
            .onTapGesture {
                // Klare valg: trykk åpner boksen («lootbox light»), ellers oppgaven som før
                if store.siFor(task.id)?.status == "klar" && !store.siApen.contains(task.id) {
                    Haptikk.valg()
                    withAnimation(.spring(duration: 0.45, bounce: 0.3)) { _ = store.siApen.insert(task.id) }
                } else if bred || store.siFor(task.id) != nil {
                    // Indre skjerm: oppgaven vises ved siden av, med feltet øverst – som før
                    open()
                } else {
                    withAnimation(.snappy) { store.siSkriv = store.siSkriv == task.id ? nil : task.id }
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityHint("Åpner oppgaven")
            // VoiceOver og Bryterkontroll åpner oppgaven med standardhandlingen (feiljakt gj-b19-07)
            .accessibilityAction { open() }
            Spacer(minLength: 0)
            ImportanceMenu(task: task)
        }
            ukeKortUnder
        }
        .modifier(DraIndreSkjerm(on: bred, id: task.id))
        // Låst grønn mens Claude jobber og når valgene er klare, og en liten risting når de blir klare
        .listRowBackground(store.siFor(task.id).map { $0.status == "feil" } == false ? accent.opacity(0.12) : nil)
        .modifier(SiRist(puls: store.siPuls[task.id] ?? 0))
        .animation(.spring(duration: 0.45, bounce: 0.3), value: store.siFor(task.id)?.status)
        // Langt trykk: de samme handlingene som sveipene, og viktighet (design-review 1.12.2026)
        .contextMenu {
            Button { Task { await store.complete(task) } } label: { Label("Gjort", systemImage: "checkmark.circle") }
            if lagtBort {
                Button { Task { await store.bringBack(task) } } label: { Label("Hent tilbake", systemImage: "tray.and.arrow.up") }
            } else {
                Menu { IkkeNaaInnhold(task: task) } label: { Label("Ikke nå", systemImage: "tray.and.arrow.down") }
            }
            PrioritetMenyvalg(task: task)
            Menu { FlereValgInnhold(task: task) } label: { Label("Flere valg", systemImage: "ellipsis.circle") }
            Button(action: open) { Label("Åpne", systemImage: "info.circle") }
            Divider()
            Button(role: .destructive) { Task { await store.drop(task) } } label: { Label("Stryk", systemImage: "xmark") }
        }
        // Sveip til venstre: stryk – spør om grunnen med de samme valgene som «Stryk fordi» i ⋯ (Tor 20.12.2026).
        // Sveip til høyre: «Ikke nå» (eller «Hent tilbake» når oppgaven er lagt bort), utført med en gang (som i Mail).
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button(role: .destructive) { strykGrunn = true } label: {
                Label("Stryk", systemImage: "xmark")
            }
        }
        .modifier(StrykFordi(task: task, vis: $strykGrunn))
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            sveipHoyre
        }
    }

    /// Ringer deg når du drar hjemmefra (Tor 23.12.2026, skisse A)
    @ViewBuilder private var ringMerke: some View {
        if task.ring == true, task.done != true, task.dropped != true {
            Image(systemName: "phone.arrow.up.right").font(.caption).foregroundStyle(accent)
                .accessibilityLabel("Ringer deg når du drar hjemmefra")
        }
    }

    /// Uka får hele radens bredde, under poengkapselen (Tor 21.12.2026: «kalenderen må få full bredde»)
    @ViewBuilder private var ukeKortUnder: some View {
        if let a = task.avtale, ukePlassering != "oppgaven", task.done != true, task.dropped != true, visUke {
            UkeKort(task: task, avtale: a)
                .padding(8)
                .background(accent.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .transition(.opacity.combined(with: .move(edge: .top)))
        }
    }

    /// Sveip til høyre: «Ikke nå» eller «Hent tilbake» når oppgaven er lagt bort
    @ViewBuilder private var sveipHoyre: some View {
        if lagtBort {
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

    /// Lagt bort fram i tid («Ikke nå» eller en valgt dato): raden får «Hent tilbake» i stedet for «Ikke nå».
    private var lagtBort: Bool {
        if let z = task.snooze { return z > store.today }
        return false
    }

}

/// Viktighet 1–5 til høyre i raden. Trykk for å velge en annen.
struct ImportanceMenu: View {
    @EnvironmentObject var store: Store
    let task: TaskRow

    var body: some View {
        let pr = store.prioritet(task)
        Menu {
            PrioritetMenyvalg(task: task)
        } label: {
            // Bonuspoengene for å fullføre (Tor 1.12.2026: mest dopaminvennlig).
            // Hevede oppgaver har fylt grønn kapsel. Trykk for å heve eller dempe.
            let p = store.pts(task)
            let topp = pr == .hevet
            Text("+\(p)")
                .font(.footnote.weight(.bold).monospacedDigit())
                .foregroundStyle(topp ? Color.white : accent)
                .padding(.horizontal, 8)
                .frame(minHeight: 24)
                .background(Capsule().fill(topp ? accentFyll : accent.opacity(0.12)))
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        // Trykkflaten er fortsatt 44 pt, men kapselen tar bare sin egen høyde i raden – som sirkelen til venstre.
        // Ellers ble hver rad 44 pt høy selv med én kort linje (Tor 19.12.2026: «veldig store knapper til veldig liten tekst»)
        .padding(.vertical, -10)
        .accessibilityLabel("\(store.pts(task)) poeng. Prioritet \(pr.navn.lowercased())")
        .accessibilityHint("Trykk for å heve eller dempe")
    }
}

struct DetailView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    let taskId: String
    /// I panelet på den indre skjermen: ingen egen «Ferdig»-knapp
    var iPanel = false
    /// Endre tekst (2.12.2026): tittelen og notatet kan skrives rett i feltene, som i Påminnelser
    @State private var tittel = ""
    @State private var notat = ""
    /// Teksten slik oppgaven hadde den sist feltene ble fylt: bare det Tor selv har endret, lagres
    @State private var grunnTittel = ""
    @State private var grunnNotat = ""
    @Environment(\.scenePhase) private var fase
    @FocusState private var skriver: Bool

    var body: some View {
        NavigationStack {
            Group {
                if let t = store.tasks.first(where: { $0.id == taskId }) {
                    form(t)
                } else {
                    Text("Oppgaven finnes ikke lenger.").foregroundStyle(.secondary)
                }
            }
            .overlay(alignment: .bottom) {
                if let u = store.undoItem { UndoBanner(item: u) }
            }
            .animation(.spring(duration: 0.3), value: store.undoItem?.id)
            .modifier(LeggBortDatoArk(aktiv: !iPanel))
            .onAppear { hentTekst() }
            .onChange(of: gjeldende?.t) { _, _ in hentTekst() }
            .onChange(of: gjeldende?.w) { _, _ in hentTekst() }
            .onChange(of: skriver) { _, på in if !på, let t = gjeldende { lagreTekst(t) } }
            .onDisappear { if let t = gjeldende { lagreTekst(t, angre: false) } }
            // Appbytte mens du skriver: lagre, så teksten ikke forsvinner hvis systemet rydder bort appen
            .onChange(of: fase) { _, f in if f != .active, let t = gjeldende { lagreTekst(t) } }
            .toolbar {
                if !iPanel {
                    // Systemets lukkeknapp (✕), som havner i søylen – ikke «Ferdig» som tekst oppe til høyre (Tor 19.12.2026)
                ToolbarItem(placement: .cancellationAction) { Button(role: .close) { dismiss() } }
                }
            }
        }
    }

    private var gjeldende: TaskRow? { store.tasks.first { $0.id == taskId } }

    private func hentTekst() {
        guard let t = gjeldende else { return }
        // Mens Tor skriver, står det han har skrevet. Feltet han ikke har rørt, følger oppgaven – ellers ble en endring fra
        // Claude eller en annen enhet skrevet over av den gamle teksten når feltet ble forlatt (kontroll 22.12.2026)
        if !skriver || tittel == grunnTittel { tittel = t.t }
        if !skriver || notat == grunnNotat { notat = t.w ?? "" }
        grunnTittel = t.t; grunnNotat = t.w ?? ""
    }

    private func lagreTekst(_ t: TaskRow, angre: Bool = true) {
        func ren(_ s: String) -> String { s.trimmingCharacters(in: .whitespacesAndNewlines) }
        if ren(tittel).isEmpty { tittel = t.t; grunnTittel = t.t }   // tom tittel lagres ikke, men notatet gjør det
        let a = tittel == grunnTittel ? t.t : tittel, b = notat == grunnNotat ? (t.w ?? "") : notat
        guard ren(a) != ren(t.t) || ren(b) != ren(t.w ?? "") else { return }
        Task { await store.endreTekst(t, tittel: a, notat: b, angre: angre) }
    }

    @ViewBuilder
    private func form(_ t: TaskRow) -> some View {
        let docs: [(String, URL)] = (t.docs ?? []).compactMap { d in
            guard let u = d.url, let url = URL(string: u) else { return nil }
            return (d.t ?? "Åpne", url)
        }
        let apen = t.done != true && t.dropped != true
        // Oppgavearket (Tor 21.12.2026, samme skisse som høyre rute på Mac): knappene rett under tittelen,
        // notatet lesbart, hvor oppgaven kom fra som én grå linje og detaljene som korte rader.
        // «Legg bort til en dato» og «Stryk» ligger i ⋯; «Viktig for meg» / «Kan vente» er slått sammen med Prioritet.
        Form {
            Section {
                // Blyanten viser at tittel og notat kan endres ved å trykke rett på dem (Tor 7.12.2026)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    TextField("Oppgave", text: $tittel, axis: .vertical)
                        .font(.title3.weight(.semibold))
                        .focused($skriver)
                        .submitLabel(.done)
                        .onChange(of: tittel) { _, ny in
                            // Retur i tittelen lagrer (tittelen er én linje som kan bryte over flere)
                            if ny.contains("\n") { tittel = ny.replacingOccurrences(of: "\n", with: ""); skriver = false }
                        }
                    if !skriver {
                        Image(systemName: "pencil").font(.subheadline).foregroundStyle(.tertiary)
                            .accessibilityHidden(true)
                    }
                }
                .accessibilityHint("Trykk for å endre")
                .listRowSeparator(.hidden)
                KildeLinje(task: t)
                    .listRowSeparator(.hidden)
                // Gjort eller strøket (åpnet fra søk eller «Gjort»): ingen knapper som krysser av en gang til
                if !apen {
                    // Stor skrift: knappen under, så «Gjort» ikke deles
                    ViewThatFits(in: .horizontal) {
                        HStack { ferdigMerke(t); Spacer(); settTilbakeKnapp(t) }
                        VStack(alignment: .leading, spacing: 8) { ferdigMerke(t); settTilbakeKnapp(t) }
                    }
                }
                // Det du gjør oftest, øverst (design-review 1.12.2026)
                if apen {
                // Knappene får plass med hele teksten: på én linje når det går, ellers Gjort alene øverst
                // og Ikke nå + ⋯ under (Tor 15.12.2026: fixedSize alene ga sirkler uten tekst på den ytre skjermen)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) {
                        gjortKnapp(t)
                        ikkeNaaKnapp(t)
                        FlereValgMeny(task: t, medGiTil: true) { dismiss() }
                    }
                    VStack(spacing: 10) {
                        gjortKnapp(t)
                        HStack(spacing: 10) {
                            ikkeNaaKnapp(t)
                            FlereValgMeny(task: t, medGiTil: true) { dismiss() }
                        }
                    }
                    VStack(spacing: 10) {
                        gjortKnapp(t)
                        ikkeNaaKnapp(t)
                        FlereValgMeny(task: t, medGiTil: true) { dismiss() }
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .listRowSeparator(.hidden)
                }
                // Notatet i vanlig tekstfarge (Tor 21.12.2026: «dårlig lesbarhet»)
                TextField("Legg til notat", text: $notat, axis: .vertical)
                    .font(.body)
                    .focused($skriver)
                    .lineLimit(1...12)
                // Lenkene i notatet som egne rader mens det ikke redigeres (Tor 12.12.2026)
                if !skriver { NotatLenker(tekst: notat) }
                // Vedlegg (bilde eller PDF) med «Legg ved» (Tor 12.12.2026, designvalg punkt 7)
                VedleggRad(task: t)
                ForEach(docs.indices, id: \.self) { i in
                    Link(destination: docs[i].1) { Label(docs[i].0, systemImage: "doc") }
                }
            }
            // Ring og nettside som ved raden, på Mac og nettsiden
            if apen, !RaskeHandlinger.knapper(t).isEmpty {
                Section { RaskeHandlinger(task: t) }
            }
            // «Si noe om denne» (Tor 18.12.2026): samme felt som i kortet
            if apen {
                Section { SiNoeFelt(task: t) }
            }
            // Uka fra kalenderen i avtale- og kollisjonsoppgaver (Tor 19.12.2026)
            if apen, let a = t.avtale, UserDefaults.standard.string(forKey: UkeValg.plasseringNokkel) != "lista" {
                Section { UkeKort(task: t, avtale: a) }
            }
            // Utkastet som hører til oppgaven (Tor 21.12.2026)
            if UtkastKort.gjelder(t) {
                Section { UtkastKort(task: t) }
            }
            HjelpSeksjoner(task: t)
            if apen {
                Section {
                    Toggle(isOn: Binding(get: { t.ring == true }, set: { paa in
                        Task { await store.settRing(t.id, paa); await Ring.shared.oppdater(straks: paa) }
                    })) { Label("Ring meg når jeg drar hjemmefra", systemImage: "phone.arrow.up.right") }
                    PrioritetVelger(task: t)
                    PoengRad(task: t)
                    GjentasRad(task: t)
                    IkkeForKlRad(task: t)
                }
            } else {
                Section { PoengRad(task: t) }
            }
            ForEach(Array((t.weeks ?? []).enumerated()), id: \.offset) { _, wk in
                Section(wk.title ?? "Uka") {
                    MiniWeek(week: wk)
                }
            }
        }
    }

    private func ferdigMerke(_ t: TaskRow) -> some View {
        // Ikke Label: inne i ViewThatFits i en listerad viste den bare symbolet, og ordet «Gjort» manglet
        HStack(spacing: 6) {
            Image(systemName: t.done == true ? "checkmark.circle.fill" : "xmark.circle").accessibilityHidden(true)
            Text(t.done == true ? "Gjort" : "Strøket")
        }
        .foregroundStyle(.secondary)
        .fixedSize()
    }

    // «Sett tilbake» (Tor 12.12.2026, skisse 5): åpen igjen, med angre-boblen
    @ViewBuilder private func settTilbakeKnapp(_ t: TaskRow) -> some View {
        if t.e == nil {
            Button { dismiss(); Task { await store.settTilbake(t) } } label: {
                KnappEtikett(tekst: "Sett tilbake", symbol: "arrow.uturn.backward")
            }
            .buttonStyle(.bordered)
            .tint(.primary)
            .controlSize(.small)
        }
    }

    // Hele teksten, aldri brutt bokstav for bokstav og aldri kuttet (Tor 15.12.2026)
    private func gjortKnapp(_ t: TaskRow) -> some View {
        Button { dismiss(); Task { await store.complete(t) } } label: {
            KnappEtikett(tekst: "Gjort", symbol: "checkmark.circle.fill", fyll: true)
        }
        .buttonStyle(.borderedProminent)
        .tint(accentFyll)
    }

    // «Ikke nå» med vage valg (Tor 21.12.2026, skisse godkjent). «Hent tilbake» når den alt er lagt bort.
    private func ikkeNaaKnapp(_ t: TaskRow) -> some View {
        IkkeNaaMeny(task: t, hoyde: 36) { dismiss() }
    }


}

struct UndoBanner: View {
    @EnvironmentObject var store: Store
    let item: UndoItem

    var body: some View {
        // Liten boble nederst, som «Angre» i e-postappene.
        HStack(spacing: 12) {
            Text(item.text).font(.subheadline).fixedSize(horizontal: false, vertical: true)
            Button("Angre") { Task { await store.undo(item) } }
                .font(.subheadline.bold())
                .frame(minHeight: 44)
        }
        .padding(.horizontal, 18)
        // Rundet rektangel: én linje ser ut som før, lange titler går ikke ut i hjørnene
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
        .transition(.move(edge: .bottom).combined(with: .opacity))
        .id(item.id)
    }
}

struct SettingsView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var showAdd = false
    @State private var sporLoggUt = false
    @State private var sporLeggTil = false
    /// Kontoen Tor vil bytte til mens endringer venter på nett (gk-gjoreliste-1-01)
    @State private var byttTil: String?
    @State private var kontoMelding = ""

    var body: some View {
        NavigationStack {
            List {
                // Lista først, så Historikk rett under (Tor 19.12.2026: de siste, og «Vis alle»)
                ListSettingsSections(historikk: true)
                EksperimentSections()
                LaertSection()
                Section {
                    Toggle("Synk med Påminnelser", isOn: $store.syncReminders)
                }
                Section {
                    ForEach(API.shared.accounts, id: \.self) { mail in
                        Button {
                            // Venter endringer på nett: valgboks (skisse 1 A, gk-gjoreliste-1-01). Ellers som før.
                            if mail != store.account { if !store.harVentende { Task { await store.switchAccount(mail) } } else { byttTil = mail } }
                        } label: {
                            HStack {
                                Label(mail, systemImage: "person.crop.circle")
                                Spacer()
                                if mail == store.account { Image(systemName: "checkmark").foregroundStyle(accent) }
                            }
                        }
                        .foregroundStyle(.primary)
                    }
                    // Venter endringer på nett, velger Tor selv om de skal sendes først eller forkastes (Tor 12.12.2026).
                    // Uten ventende endringer: som før.
                    Button {
                        if !store.harVentende { showAdd = true } else { sporLeggTil = true }
                    } label: { Label("Legg til konto", systemImage: "plus") }
                    .confirmationDialog("Endringer er ikke sendt ennå", isPresented: $sporLeggTil, titleVisibility: .hidden) {
                        Button("Send endringene først, så legg til konto") {
                            Task {
                                if await store.sendVentende() { kontoMelding = ""; showAdd = true }
                                else { kontoMelding = "Endringene kunne ikke sendes nå. Prøv igjen når du har nett." }
                            }
                        }
                        Button("Legg til konto og forkast \(store.ventendeTekst)") { showAdd = true }
                        Button("Avbryt", role: .cancel) {}
                    }
                    .confirmationDialog("\(store.ventendeTekst) er ikke sendt ennå", isPresented: Binding(get: { byttTil != nil }, set: { if !$0 { byttTil = nil } }), titleVisibility: .hidden) {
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
                        if !store.harVentende {
                            dismiss()
                            store.logout()
                        } else {
                            sporLoggUt = true
                        }
                    }
                    .confirmationDialog("Endringer er ikke sendt ennå", isPresented: $sporLoggUt, titleVisibility: .hidden) {
                        Button("Send endringene først, så logg ut") {
                            Task {
                                if await store.sendVentende() { dismiss(); store.logout() }
                                else { kontoMelding = "Endringene kunne ikke sendes nå. Du er fortsatt logget inn." }
                            }
                        }
                        Button("Logg ut og forkast \(store.ventendeTekst)") {
                            dismiss()
                            store.logout()
                        }
                        Button("Avbryt", role: .cancel) {}
                    }
                    if !kontoMelding.isEmpty {
                        Text(kontoMelding).font(.footnote).foregroundStyle(.secondary)
                    }
                } header: {
                    Text("Kontoer")
                } footer: {
                    Text("Alle kontoene er logget inn samtidig. Trykk på en for å bytte.")
                }
            }
            .navigationTitle("Innstillinger")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $showAdd) { LoginView(adding: true).environmentObject(store) }
            .toolbar {
                // Systemets lukkeknapp (✕), som havner i søylen – ikke «Ferdig» som tekst oppe til høyre (Tor 19.12.2026)
                ToolbarItem(placement: .cancellationAction) { Button(role: .close) { dismiss() } }
            }
        }
    }

}


/// Innstillinger for hvordan lista settes opp. Lagres i Supabase, så nettsiden bruker de samme.
struct ListSettingsSections: View {
    @EnvironmentObject var store: Store
    var historikk = false
    @AppStorage("gjoreliste.kjedemeny") private var kjedemeny = "vannrett"
    @AppStorage("gjoreliste.sidemarg") private var sidemarg = 0.0

    private func bind<T>(_ kp: WritableKeyPath<ListSettings, T>) -> Binding<T> {
        Binding(get: { store.settings[keyPath: kp] }, set: { v in var s = store.settings; s[keyPath: kp] = v; store.saveSettings(s) })
    }
    private func vektBind(_ k: String) -> Binding<Double> {
        Binding(get: { store.settings.w(k) }, set: { v in var s = store.settings; s.vekt[k] = v; store.saveSettings(s) })
    }

    var body: some View {
        // Ukevisningen fra kalenderen (Tor 21.12.2026): hvor den vises og hvilke kalendere den tar med
        Section("Ukevisning") { UkeInnstillinger() }
        Section {
            Picker("Toppen", selection: bind(\.topp)) {
                Text("Poengtavla").tag("tavle")
                Text("Dagens strekning").tag("strekning")
            }
            Toggle("Første oppgave stor", isOn: bind(\.forste_stor))
            Toggle("Husarbeid i samme liste", isOn: bind(\.tody_samlet))
            Toggle("Vis innbokser under gjøremålene", isOn: bind(\.innbokser))
            Stepper("Vis \(store.settings.antall) om gangen", value: bind(\.antall), in: 3...15)
            Picker("Husarbeidsmenyen", selection: $kjedemeny) {
                Text("Vannrett").tag("vannrett")
                Text("Loddrett").tag("loddrett")
            }
            #if os(iOS)
            // Midlertidig (Tor 19.12.2026): prøv tre marger, velg én fast, så fjernes innstillingen igjen
            Picker("Sidemarg (test)", selection: $sidemarg) {
                Text("Standard").tag(0.0)
                Text("16 pt").tag(16.0)
                Text("12 pt").tag(12.0)
                Text("8 pt").tag(8.0)
            }
            #endif
        } header: {
            // Ingen forklaringstekst og ingen «Standard prioritet» – poengene styrer det nå (Tor 19.12.2026)
            Text("Lista")
        }
        PlakatInnstillinger(valg: bind(\.plakat))
        if historikk { HistorikkSeksjon() }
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
            // Punkter, ikke grå tekstvegg (gk-gjoreliste-1-13)
            VStack(alignment: .leading, spacing: 2) {
                Text("**Opptil 100 poeng**")
                Text("• Din prioritet: 10 / 30 / 50")
                Text("• Frist: opptil 20")
                Text("• Claudes hast: opptil 20")
                Text("• Ventetid: opptil 10")
            }
            .foregroundStyle(.primary)
        }
    }
}

/// Midlertidig test av sidemargen på den ytre skjermens liste (Tor 19.12.2026). 0 = systemets standard.
/// Når Tor har valgt: sett verdien fast her og fjern innstillingen.
struct SidemargTest: ViewModifier {
    @AppStorage("gjoreliste.sidemarg") private var sidemarg = 0.0
    func body(content: Content) -> some View {
        if sidemarg > 0 {
            content.contentMargins(.horizontal, sidemarg, for: .scrollContent)
        } else {
            content
        }
    }
}

/// Viser en uke med det som skjer hver dag, og markerer forslaget med en pil.
struct MiniWeek: View {
    let week: WeekProp

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let note = week.note, !note.isEmpty {
                Text(note).font(.footnote).foregroundStyle(.secondary).padding(.bottom, 2)
            }
            ForEach(week.days ?? [], id: \.d) { day in
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Image(systemName: "arrowtriangle.right.fill")
                        .opacity(day.mark == true ? 1 : 0)
                        .accessibilityHidden(true)
                        .font(.caption.bold())
                        .foregroundStyle(accent)
                        .frame(width: 12)
                    Text(Self.label(day.d))
                        .font(.caption)
                        .fontWeight(day.d == Day.today ? .bold : .regular)
                        .foregroundStyle(day.d == Day.today ? accent : Color.secondary)
                        .frame(width: 66, alignment: .leading)
                    FlowChips(items: day.items ?? [])
                }
                .padding(.vertical, 3)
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

private struct FlowChips: View {
    let items: [WeekItem]
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            if items.isEmpty {
                Text("–").font(.caption).foregroundStyle(.secondary)
            }
            ForEach(Array(items.enumerated()), id: \.offset) { _, it in
                Text(it.t)
                    .font(.caption.weight(it.k == "forslag" ? .semibold : .regular))
                    .padding(.horizontal, 7).padding(.vertical, 2)
                    .foregroundStyle(fg(it.k))
                    .background(Capsule().fill(bg(it.k)))
            }
        }
    }
    private func fg(_ k: String?) -> Color {
        switch k {
        case "forslag": return .white
        case "vakt": return .orange
        case "mote": return .blue
        default: return .primary
        }
    }
    private func bg(_ k: String?) -> Color {
        switch k {
        case "forslag": return accent
        case "vakt": return Color.orange.opacity(0.15)
        case "mote": return Color.blue.opacity(0.13)
        default: return Color.secondary.opacity(0.12)
        }
    }
}


// MARK: - Kjedeknapper (oppvask, klesvask, søppel)

struct ChainRow: View {
    @EnvironmentObject var store: Store
    let chain: Chain

    var body: some View {
        let run = store.displayRun(chain)
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                ForEach(chain.steps, id: \.id) { s in
                    StepChip(step: s, kind: store.stepKind(s.id, run: run))
                }
            }
            if chain.bonus > 0 {
                if store.bonusEarned(chain, run: run) {
                    Label("Hele kjeden gjort: +\(chain.bonus) bonus", systemImage: "star.fill")
                        .font(.caption.weight(.bold)).foregroundStyle(.green)
                } else {
                    Text("Gjør alle \(chain.steps.count) for +\(chain.bonus) bonus")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }
}

/// Stegene i alle kjedene i en gruppe, og «Hele kjeden gjort» / «Gjør alle» under. To oppsett Tor velger mellom i
/// Innstillinger (19.12.2026): vannrett = én rad med like knapper uten rulling, loddrett = en smal kolonne med én rad
/// per steg. Rutenettet fra tidligere samme dag regnet feil i menyen (én smal kolonne, tom plass) og er borte.
struct ChainMeny: View {
    @EnvironmentObject var store: Store
    let chains: [Chain]
    let loddrett: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if loddrett {
                VStack(spacing: 6) {
                    ForEach(chains, id: \.id) { c in
                        let run = store.displayRun(c)
                        ForEach(c.steps, id: \.id) { s in StepRad(step: s, kind: store.stepKind(s.id, run: run)) }
                    }
                }
            } else {
                HStack(alignment: .top, spacing: 8) {
                    ForEach(chains, id: \.id) { c in
                        let run = store.displayRun(c)
                        ForEach(c.steps, id: \.id) { s in StepChip(step: s, kind: store.stepKind(s.id, run: run)).frame(width: 76) }
                    }
                }
            }
            ForEach(chains.filter { $0.bonus > 0 }, id: \.id) { c in
                let tekst = chains.count > 1 ? c.steps.map(\.title).joined(separator: " og ") : "alle \(c.steps.count)"
                if store.bonusEarned(c, run: store.displayRun(c)) {
                    Label(chains.count > 1 ? "\(tekst): +\(c.bonus) bonus" : "Hele kjeden gjort: +\(c.bonus) bonus", systemImage: "star.fill")
                        .font(.caption.weight(.bold)).foregroundStyle(.green)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text("Gjør \(tekst) for +\(c.bonus) bonus")
                        .font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

/// Ett steg som en lav rad: symbol, navn og poeng (loddrett meny).
struct StepRad: View {
    @EnvironmentObject var store: Store
    let step: ChainStep
    let kind: String?
    var body: some View {
        let mine = kind == "done" || kind == "clean"
        Button { Task { await store.logStep(step.id) } } label: {
            HStack(spacing: 10) {
                Image(systemName: kind == nil ? step.symbol : (mine ? "checkmark.circle.fill" : "minus.circle"))
                    .font(.body).frame(width: 24)
                Text(step.title).font(.subheadline.weight(.semibold))
                Spacer(minLength: 12)
                Text(kind == nil ? "+\(store.stepPoints(step))" : (mine ? "gjort" : (kind == "elisabeth" ? "Elisabeth" : "ikke aktuelt")))
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(mine ? Color.green : Color.secondary)
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .foregroundStyle(kind == nil ? accent : (mine ? Color.green : Color.secondary))
            .background(RoundedRectangle(cornerRadius: 12).fill(mine ? Color.green.opacity(0.15) : accent.opacity(0.08)))
            .contentShape(.rect)
            .animation(.default, value: kind)
        }
        .buttonStyle(.plain)
    }
}

struct StepChip: View {
    @EnvironmentObject var store: Store
    let step: ChainStep
    let kind: String?
    /// Fyller hele ruta i rutenettet, så alle knappene er like brede (Tor 19.12.2026)
    var fyll = false

    var body: some View {
        let mine = kind == "done" || kind == "clean"
        Button {
            Task { await store.logStep(step.id) }
        } label: {
            VStack(spacing: 3) {
                Image(systemName: kind == nil ? step.symbol : (mine ? "checkmark.circle.fill" : "minus.circle"))
                    .font(.title3)
                // Stegtittelen kuttes aldri – går over flere linjer (designgjennomgang 20.12.2026)
                Text(step.title).font(.caption.weight(.semibold))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Text(kind == nil ? "+\(store.stepPoints(step))" : (mine ? "gjort" : (kind == "elisabeth" ? "Elisabeth" : "ikke aktuelt")))
                    .font(.caption2.weight(.bold).monospacedDigit())
                    .foregroundStyle(mine ? Color.green : Color.secondary)
            }
            .frame(minWidth: 72, maxWidth: fyll ? .infinity : nil, minHeight: 64)
            .padding(.horizontal, 4)
            .foregroundStyle(kind == nil ? accent : (mine ? Color.green : Color.secondary))
            .background(RoundedRectangle(cornerRadius: 12).fill(mine ? Color.green.opacity(0.15) : accent.opacity(0.08)))
            .animation(.default, value: kind)
        }
        .buttonStyle(.plain)
        // Ikke låst etter ett trykk (Tor 14.12.2026): trykk igjen på et steg som er gjort, starter en ny runde,
        // så alt gjort i løpet av dagen kan hurtigregistreres. Ingen sperre – hvert trykk teller (Tor 15.12.2026).
    }
}


/// Knapp i sidemenyen. Trykk, så spretter stegene i kjeden ut som en liten meny ved knappen.
struct ChainToolbarButton: View {
    @EnvironmentObject var store: Store
    let group: ChainGroup
    @State private var open = false
    /// Vannrett eller loddrett meny – Tor velger i Innstillinger (19.12.2026)
    @AppStorage("gjoreliste.kjedemeny") private var kjedemeny = "vannrett"

    var body: some View {
        let n = store.groupStepsToday(group.id)
        // Et nytt trykk på samme ikon lukker menyen igjen
        Button { open.toggle() } label: {
            // Bare ikonet får ny id når tallet endres. Får selve knappen ny id mens menyen er åpen,
            // blir menyen hengende usynlig, og da virker ingen av knappene i sidemenyen.
            // SF Symbol med systemets merke (badge) for antallet i dag (Tor 30.11.2026, se DESIGN.md)
            Label { Text(group.name) } icon: { Image(systemName: group.symbol) }
        }
        .badge(n)
        .accessibilityValue(store.groupHasOpenRun(group.id) ? "ikke ferdig" : "\(n) i dag")
        // Menyen åpner seg til venstre for søylen (pila peker mot høyre), så ikonet og tommelplassen er fri og
        // et trykk der lukker den (Tor 19.12.2026: «for vanskelig å lukke»)
        .popover(isPresented: $open, arrowEdge: .trailing) {
            VStack(alignment: .leading, spacing: 8) {
                Text(group.name).font(.headline)
                ChainMeny(chains: Chains.chains(in: group.id), loddrett: kjedemeny == "loddrett")
            }
            .padding(12)
            .fixedSize()
            .environmentObject(store)
            .presentationCompactAdaptation(.popover)
            // Litt mer dekkende glass (Tor 21.12.2026: kortet bak skinte for mye gjennom menyen) – frostet, ikke helt tett
            .presentationBackground(.thickMaterial)
        }
    }
}

/// Dra oppgaver til listene i sidepanelet – bare på den indre skjermen, så langt trykk på den ytre er som før.
private struct DraIndreSkjerm: ViewModifier {
    let on: Bool
    let id: String
    func body(content: Content) -> some View {
        if on { content.draggable(id) } else { content }
    }
}

/// Tekstfelt der Retur kaller `onReturn` uten å lukke tastaturet først. Et `UITextView`, så lange tekster brytes over
/// flere linjer som i del-arket (et `UITextField` har bare én).
struct ReturnField: UIViewRepresentable {
    let placeholder: String
    @Binding var text: String
    var onDone: (() -> Void)? = nil
    var onNext: (() -> Void)? = nil
    let onReturn: () -> Void

    func makeUIView(context: Context) -> UITextView {
        let f = UITextView()
        f.backgroundColor = .clear
        f.isScrollEnabled = false
        f.textContainerInset = .zero
        f.textContainer.lineFragmentPadding = 0
        f.font = .preferredFont(forTextStyle: .body)
        f.adjustsFontForContentSizeCategory = true
        f.returnKeyType = .done
        f.enablesReturnKeyAutomatically = true
        f.accessibilityLabel = placeholder
        f.delegate = context.coordinator
        f.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let plass = context.coordinator.plass
        plass.text = placeholder
        plass.font = .preferredFont(forTextStyle: .body)
        plass.adjustsFontForContentSizeCategory = true
        plass.textColor = .placeholderText
        plass.numberOfLines = 0
        plass.isAccessibilityElement = false
        plass.translatesAutoresizingMaskIntoConstraints = false
        f.addSubview(plass)
        NSLayoutConstraint.activate([
            plass.topAnchor.constraint(equalTo: f.topAnchor),
            plass.leadingAnchor.constraint(equalTo: f.leadingAnchor),
            plass.widthAnchor.constraint(equalTo: f.widthAnchor),
        ])
        // «Gjort med en gang» og «Neste» over tastaturet
        let bar = UIToolbar()
        bar.sizeToFit()
        let c = context.coordinator
        let done = UIBarButtonItem(title: "Gjort med en gang", image: UIImage(systemName: "checkmark.circle"),
                                   primaryAction: UIAction { _ in c.parent.onDone?() })
        let next = UIBarButtonItem(title: "Neste", image: UIImage(systemName: "plus"),
                                   primaryAction: UIAction { _ in c.parent.onNext?() })
        done.isEnabled = false; next.isEnabled = false
        c.buttons = [done, next]
        bar.items = [done, .flexibleSpace(), next]
        f.inputAccessoryView = bar
        DispatchQueue.main.async { f.becomeFirstResponder() }
        return f
    }
    func updateUIView(_ f: UITextView, context: Context) {
        if f.text != text { f.text = text }
        context.coordinator.plass.isHidden = !text.isEmpty
        context.coordinator.parent = self
        context.coordinator.buttons.forEach { $0.isEnabled = !text.trimmingCharacters(in: .whitespaces).isEmpty }
    }
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize? {
        guard let bredde = proposal.width, bredde > 0, bredde.isFinite else { return nil }
        let hoyde = uiView.sizeThatFits(CGSize(width: bredde, height: .greatestFiniteMagnitude)).height
        return CGSize(width: bredde, height: hoyde)
    }
    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UITextViewDelegate {
        let plass = UILabel()
        var parent: ReturnField
        var buttons: [UIBarButtonItem] = []
        init(_ p: ReturnField) { parent = p }
        func textViewDidChange(_ f: UITextView) {
            // Innlimt tekst med linjeskift blir én oppgave på én linje
            if f.text.contains("\n") { f.text = f.text.replacingOccurrences(of: "\n", with: " ") }
            parent.text = f.text ?? ""
        }
        func textView(_ f: UITextView, shouldChangeTextIn range: NSRange, replacementText t: String) -> Bool {
            guard t == "\n" else { return true }
            if !f.text.trimmingCharacters(in: .whitespaces).isEmpty { parent.onReturn() }
            return false   // behold tastaturet; arket lukkes med det
        }
    }
}


/// Lukker tastaturet uansett hvilket felt som har det (Tor 19.12.2026).
func lukkTastatur() {
    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
}
