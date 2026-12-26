import SwiftUI

// MARK: Lister

/// «Endre» / «Ferdig» på norsk – gjør det samme som systemets `EditButton`, som viser «Edit»/«Done»
/// fordi appen ikke har norsk lokalisering (12.12.2026). Lista må ha `.environment(\.editMode, …)` med samme verdi.
struct EndreKnapp: View {
    @Binding var modus: EditMode

    var body: some View {
        Button(modus.isEditing ? "Ferdig" : "Endre") {
            withAnimation { modus = modus.isEditing ? .inactive : .active }
        }
    }
}

struct RulesListView: View {
    @EnvironmentObject var settings: SettingsStore
    @State private var editing: MailRule?
    @State private var endrer: EditMode = .inactive
    @State private var angre: Angring?

    /// Sletter og viser angre-boblen nederst (Tor 12.12.2026: sletting uten angre var for brått)
    private func slett(_ ids: Set<UUID>) {
        let fjernet = RegelPakke.fjern(ids: ids, settings: settings)
        guard !fjernet.isEmpty else { return }
        withAnimation {
            angre = Angring(tekst: fjernet.count == 1 ? "Regelen er slettet" : "\(fjernet.count) regler slettet", fjernet: fjernet)
        }
    }

    var body: some View {
        List {
            // Regelpakker (f.eks. de gamle Gmail-filtrene) som én linje hver (Tor 7.12.2026)
            let pakker = RegelPakke.pakker(settings.rules)
            if !pakker.isEmpty {
                Section {
                    ForEach(pakker, id: \.self) { p in
                        NavigationLink {
                            RegelPakkeVisning(pakke: p)
                        } label: {
                            RegelPakkeRad(pakke: p)
                        }
                    }
                }
            }
            Section {
                // Bare egne regler (pakkereglene står over) – sveip og flytting regnes i denne lista (feiljakt gk-brev-37)
                ForEach($settings.rules.filter { $0.wrappedValue.pakke == nil }) { $rule in
                    Group {
                        NavigationLink {
                            RuleEditView(rule: rule, isNew: false)
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(rule.name.isEmpty ? "Uten navn" : rule.name)
                                    Text(rule.summary).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Toggle("", isOn: $rule.enabled).labelsHidden()
                            }
                        }
                        .contextMenu {
                            Button(role: .destructive) { slett([rule.id]) } label: {
                                Label("Slett regelen", systemImage: "trash")
                            }
                        }
                    }
                }
                .onDelete { offsets in
                    let synlige = settings.rules.egne
                    slett(Set(offsets.map { synlige[$0].id }))
                }
                .onMove { settings.rules.flyttEgne(fromOffsets: $0, toOffset: $1) }
            } footer: {
                Text("Reglene kjøres hver gang innboksen oppdateres, ovenfra og ned. Den første regelen som passer, gjelder.")
            }
        }
        .overlay {
            if settings.rules.isEmpty {
                ContentUnavailableView("Ingen regler", systemImage: "wand.and.stars",
                                       description: Text("F.eks. «Fra inneholder nyhetsbrev → Arkiver»."))
            }
        }
        .overlay(alignment: .bottom) { AngreBoble(angre: $angre) }
        .environment(\.editMode, $endrer)
        .navigationTitle("Regler")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { editing = MailRule() } label: { Label("Ny regel", systemImage: "plus") }
            }
            // Synlig «Endre» for rekkefølge og sletting – sveip og langt trykk-dra alene er usynlig (Tor 12.12.2026)
            ToolbarItem(placement: .topBarTrailing) { EndreKnapp(modus: $endrer) }
        }
        .sheet(item: $editing) { rule in
            NavigationStack { RuleEditView(rule: rule, isNew: true) }
        }
    }
}

struct FiltersListView: View {
    @EnvironmentObject var settings: SettingsStore
    @State private var editing: SmartFilter?
    @State private var endrer: EditMode = .inactive
    @State private var angre: Angring?

    /// Sletter og viser angre-boblen nederst (Tor 12.12.2026)
    private func slett(_ ids: Set<UUID>) {
        let fjernet = settings.filters.enumerated().filter { ids.contains($0.element.id) }.map { ($0.offset, $0.element) }
        guard !fjernet.isEmpty else { return }
        settings.filters.removeAll { ids.contains($0.id) }
        let store = settings
        withAnimation {
            angre = Angring(tekst: fjernet.count == 1 ? "Filteret er slettet" : "\(fjernet.count) filtre slettet", fjernet: [], tilbake: {
                var liste = store.filters
                for (plass, filter) in fjernet where !liste.contains(where: { $0.id == filter.id }) {
                    liste.insert(filter, at: min(plass, liste.count))
                }
                store.filters = liste
            })
        }
    }

    var body: some View {
        List {
            Section {
                ForEach(settings.filters) { filter in
                    NavigationLink {
                        FilterEditView(filter: filter, isNew: false)
                    } label: {
                        Label(filter.name.isEmpty ? "Uten navn" : filter.name, systemImage: filter.icon)
                    }
                    .contextMenu {
                        Button(role: .destructive) { slett([filter.id]) } label: {
                            Label("Slett filteret", systemImage: "trash")
                        }
                    }
                }
                .onDelete { offsets in slett(Set(offsets.map { settings.filters[$0].id })) }
                .onMove { settings.filters.move(fromOffsets: $0, toOffset: $1) }
            } footer: {
                // Ikke når lista er tom: da la teksten seg oppå ikonet og forklaringen midt på siden
                if !settings.filters.isEmpty {
                    Text("Filtre er egne postkasser som henter fra alle innboksene. Du finner dem i menyen øverst til venstre i innboksen.")
                }
            }
        }
        .overlay {
            if settings.filters.isEmpty {
                ContentUnavailableView("Ingen filtre", systemImage: "line.3.horizontal.decrease.circle",
                                       description: Text("F.eks. «Foreningen»: alt fra foreningens adresser."))
            }
        }
        .overlay(alignment: .bottom) { AngreBoble(angre: $angre) }
        .environment(\.editMode, $endrer)
        .navigationTitle("Filtre")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { editing = SmartFilter() } label: { Label("Nytt filter", systemImage: "plus") }
            }
            ToolbarItem(placement: .topBarTrailing) { EndreKnapp(modus: $endrer) }
        }
        .sheet(item: $editing) { filter in
            NavigationStack { FilterEditView(filter: filter, isNew: true) }
        }
    }
}

// MARK: Redigering

/// Nøkkelen treffene i regel- og filterskjermen telles på nytt for (yt-brev-16)
private struct RegelTreffNøkkel<Hva: Hashable>: Hashable {
    let hva: Hva
    let endringer: Int
}

struct RuleEditView: View {
    @EnvironmentObject var settings: SettingsStore
    @EnvironmentObject var accounts: AccountStore
    @EnvironmentObject var mail: MailStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var rule: MailRule
    @State private var folders: [String] = []
    @State private var ranCount: Int?
    @State private var treff = 0
    @State private var talt = false
    let isNew: Bool

    init(rule: MailRule, isNew: Bool) {
        _rule = State(initialValue: rule)
        self.isNew = isNew
    }

    /// Autolagring (Tor 12.12.2026): en regel du har fra før, lagres når du går tilbake eller bytter app.
    /// Mangler mappe eller adresse, lagres ingenting – da ville regelen aldri gjort noe.
    private func autolagre() {
        guard !isNew, rule.mangler == nil, settings.rules.contains(where: { $0.id == rule.id }) else { return }
        var lagres = rule
        if lagres.name.isEmpty { lagres.name = lagres.summary }
        settings.upsert(lagres)
    }

    var body: some View {
        Form {
            Section {
                TextField("Navn på regelen", text: $rule.name)
                Toggle("På", isOn: $rule.enabled)
                AccountPicker(accountID: $rule.accountID)
            }

            ConditionsSection(match: $rule.match, conditions: $rule.conditions)

            RuleActionsSection(rule: $rule, folders: folders) {
                folders = await mail.mapperForRegel(rule.accountID, valgt: rule.folder)
            }
            if !isNew, rule.mangler != nil {
                Section {
                    Text("Endringene dine lagres når det som mangler over, er fylt inn.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            if let note = rule.note, !note.isEmpty {
                Section("Hvorfor") { Text(note).foregroundStyle(.secondary) }
            }

            Section {
                let hits = treff
                Text(hits == 1 ? "1 e-post i innboksen passer nå" : "\(hits) e-poster i innboksen passer nå")
                    .foregroundStyle(.secondary)
                // Knappen sier antallet og hva som skjer, grå ved 0; angre-boble etterpå (skisse A, Tor 21.12.2026)
                Button(MailStore.kjørNåTekst(rule, antall: hits)) {
                    Task { ranCount = await mail.runNow(rule) }
                }
                .disabled(hits == 0)
                if let ranCount { Text(ranCount == 1 ? "Ferdig – 1 e-post behandlet." : "Ferdig – \(ranCount) e-poster behandlet.").font(.footnote) }
            }
        }
        .navigationTitle(isNew ? "Ny regel" : (rule.name.isEmpty ? "Regel" : rule.name))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            // Ny regel: Avbryt og Lagre. En regel du har fra før, lagres av seg selv ved Tilbake.
            if isNew {
                ToolbarItem(placement: .cancellationAction) { Button("Avbryt") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Lagre") {
                        if rule.name.isEmpty { rule.name = rule.summary }
                        settings.upsert(rule)
                        dismiss()
                    }
                    .disabled(rule.mangler != nil)
                }
            }
        }
        // Mappene hentes av seg selv når regelen flytter, og på nytt når kontoen byttes (feiljakt b11-04)
        // Treffene telles når regelen eller e-postene endres – første gang med en gang, deretter 0,3 s etter siste
        // tastetrykk, som på Mac – ikke ved hver tegning (yt-brev-16)
        .task(id: RegelTreffNøkkel(hva: rule, endringer: mail.endringer)) {
            if talt { try? await Task.sleep(for: .milliseconds(300)) }
            guard !Task.isCancelled else { return }
            let antall = mail.items.filter { rule.applies(to: $0) }.count
            if antall != treff { treff = antall }
            talt = true
        }
        .task(id: rule.accountID) {
            guard rule.effectiveActions.contains(.move) || !rule.folder.isEmpty else { return }
            folders = await mail.mapperForRegel(rule.accountID, valgt: rule.folder)
        }
        .onDisappear { autolagre() }
        .onChange(of: scenePhase) { _, fase in
            if fase != .active { autolagre() }
        }
    }
}

struct FilterEditView: View {
    @EnvironmentObject var settings: SettingsStore
    @EnvironmentObject var mail: MailStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var filter: SmartFilter
    @State private var treff = 0
    @State private var talt = false
    @FocusState private var navnFokus: Bool
    let isNew: Bool

    init(filter: SmartFilter, isNew: Bool) {
        _filter = State(initialValue: filter)
        self.isNew = isNew
    }

    /// Autolagring (Tor 12.12.2026): et filter du har fra før, lagres når du går tilbake eller bytter app
    private func autolagre() {
        guard !isNew, settings.filters.contains(where: { $0.id == filter.id }) else { return }
        var lagres = filter
        if lagres.name.isEmpty { lagres.name = "Filter" }
        settings.upsert(lagres)
    }

    var body: some View {
        Form {
            Section {
                TextField("Navn (f.eks. Foreningen)", text: $filter.name, axis: .vertical)
                    // Feltet brytes for lange navn, men linjeskift-tasten skal ikke bli en del av navnet: det ble lagret,
                    // synket til Mac og ga en tom linje i menyen (2026-12-25-gj-brev-filternavn-linjeskift)
                    .submitLabel(.done)
                    .focused($navnFokus)
                    .onChange(of: filter.name) { forrige, navn in
                        guard navn.contains(where: \.isNewline) else { return }
                        filter.name = Emne.paaEnLinje(navn, forrige: forrige)
                        navnFokus = false
                    }
                Picker("Ikon", selection: $filter.icon) {
                    ForEach(SmartFilter.icons, id: \.self) { Image(systemName: $0).tag($0) }
                }
                AccountPicker(accountID: $filter.accountID)
                Toggle("Bare uleste", isOn: $filter.onlyUnread)
                Toggle("Bare festede", isOn: $filter.onlyFlagged)
            }

            ConditionsSection(match: $filter.match, conditions: $filter.conditions)

            Section {
                let hits = treff
                Text(hits == 1 ? "1 e-post passer nå" : "\(hits) e-poster passer nå")
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle(isNew ? "Nytt filter" : "Filter")
        // Som i regelskjermen: telles ved endring, ikke ved hver tegning (yt-brev-16)
        .task(id: RegelTreffNøkkel(hva: filter, endringer: mail.endringer)) {
            if talt { try? await Task.sleep(for: .milliseconds(300)) }
            guard !Task.isCancelled else { return }
            let antall = mail.items.filter { filter.includes($0) }.count
            if antall != treff { treff = antall }
            talt = true
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            // Nytt filter: Avbryt og Lagre. Et filter du har fra før, lagres av seg selv ved Tilbake.
            if isNew {
                ToolbarItem(placement: .cancellationAction) { Button("Avbryt") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Lagre") {
                        if filter.name.isEmpty { filter.name = "Filter" }
                        settings.upsert(filter)
                        mail.scope = .filter(filter.id)
                        dismiss()
                    }
                }
            }
        }
        .onDisappear { autolagre() }
        .onChange(of: scenePhase) { _, fase in
            if fase != .active { autolagre() }
        }
    }
}

// MARK: Byggeklosser

struct AccountPicker: View {
    @Binding var accountID: UUID?
    @EnvironmentObject var accounts: AccountStore

    var body: some View {
        Picker("Konto", selection: $accountID) {
            Text("Alle kontoer").tag(UUID?.none)
            ForEach(accounts.accounts) { Text($0.label).tag(UUID?.some($0.id)) }
        }
    }
}

struct ConditionsSection: View {
    @Binding var match: RuleMatch
    @Binding var conditions: [RuleCondition]
    @Environment(\.dynamicTypeSize) private var tekststorrelse

    var body: some View {
        // De største tekststørrelsene: valgene under hverandre, ellers ble de til «E…e» og «i…er»
        let valg = tekststorrelse.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout())
        Section {
            if conditions.count > 1 {
                Picker("Må stemme", selection: $match) {
                    ForEach(RuleMatch.allCases) { Text($0.title).tag($0) }
                }
            }
            ForEach($conditions) { $condition in
                VStack(alignment: .leading, spacing: 8) {
                    valg {
                        Picker("Felt", selection: $condition.field) {
                            ForEach(RuleField.allCases) { Text($0.title).tag($0) }
                        }
                        .labelsHidden()
                        Picker("Hvordan", selection: $condition.op) {
                            ForEach(RuleOperator.allCases) { Text($0.title).tag($0) }
                        }
                        .labelsHidden()
                        // Synlig knapp, ikke bare sveip (gk-brev-2-06)
                        if conditions.count > 1 {
                            if !tekststorrelse.isAccessibilitySize { Spacer(minLength: 0) }
                            Button(role: .destructive) {
                                let id = condition.id
                                withAnimation { conditions.removeAll { $0.id == id } }
                            } label: {
                                Image(systemName: "minus.circle.fill").frame(width: 44, height: 44)
                            }
                            .buttonStyle(.borderless)
                            .accessibilityLabel("Fjern betingelsen")
                        }
                    }
                    TextField("Tekst eller adresse", text: $condition.value)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .textFieldStyle(.roundedBorder)
                }
                .padding(.vertical, 4)
            }
            .onDelete { conditions.remove(atOffsets: $0) }
            Button {
                conditions.append(RuleCondition())
            } label: {
                Label("Legg til betingelse", systemImage: "plus.circle")
            }
        } header: {
            Text("Når")
        } footer: {
            Text("Fjern en betingelse med − eller ved å sveipe.")
        }
    }
}
