import SwiftUI

// Smarte filtre på Macen (Tor 2.12.2026), som på iPhone: egne postkasser som henter fra alle innboksene,
// f.eks. «Foreningen». De står i sidemenyen og deles med iPhone via serveren (RegelSynk).

/// Brev → Innstillinger → Filtre
struct MacFiltersPane: View {
    @EnvironmentObject var settings: SettingsStore
    @State private var editing: SmartFilter?
    @State private var selection: SmartFilter.ID?
    /// Angre-boblen etter sletting (Tor 12.12.2026)
    @State private var angre: Angring?

    var body: some View {
        VStack(spacing: 0) {
            List(selection: $selection) {
                ForEach(settings.filters) { filter in
                    Label(filter.name.isEmpty ? "Uten navn" : filter.name, systemImage: filter.icon)
                        .tag(filter.id)
                        .contextMenu {
                            Button("Rediger …") { editing = filter }
                            Button("Slett filteret", role: .destructive) { slett(filter.id) }
                        }
                }
                .onMove { settings.filters.move(fromOffsets: $0, toOffset: $1) }
            }
            .overlay {
                if settings.filters.isEmpty {
                    ContentUnavailableView("Ingen filtre", systemImage: "line.3.horizontal.decrease.circle",
                                           description: Text("F.eks. «Foreningen»: alt fra foreningens adresser. Filtrene står i sidemenyen."))
                }
            }
            .overlay(alignment: .bottom) { AngreBoble(angre: $angre) }
            .onDeleteCommand { if let selection { slett(selection) } }
            Divider()
            HStack(spacing: 8) {
                Button { editing = SmartFilter() } label: { Image(systemName: "plus") }.help("Nytt filter")
                Button { if let selection { slett(selection) } } label: { Image(systemName: "minus") }
                    .disabled(selection == nil)
                    .help("Slett filteret")
                Button("Rediger …") { editing = settings.filters.first { $0.id == selection } }
                    .disabled(selection == nil)
                Spacer()
                Text("Filtrene er egne postkasser i sidemenyen.").font(.caption).foregroundStyle(.secondary)
            }
            .buttonStyle(.borderless)
            .padding(8)
        }
        .sheet(item: $editing) { filter in
            MacFilterEditView(filter: filter, isNew: !settings.filters.contains { $0.id == filter.id })
        }
        .task { await RegelSynk.synk(settings) }
        .onChange(of: settings.filters) { _, _ in Task { await RegelSynk.synk(settings) } }
    }

    private func slett(_ id: SmartFilter.ID) {
        selection = nil
        guard let plass = settings.filters.firstIndex(where: { $0.id == id }) else { return }
        let filter = settings.filters[plass]
        settings.filters.remove(at: plass)
        let store = settings
        withAnimation {
            angre = Angring(tekst: "Filteret er slettet", fjernet: [], tilbake: {
                guard !store.filters.contains(where: { $0.id == filter.id }) else { return }
                store.filters.insert(filter, at: min(plass, store.filters.count))
            })
        }
    }
}

struct MacFilterEditView: View {
    @EnvironmentObject var settings: SettingsStore
    @EnvironmentObject var mail: MailStore
    @Environment(\.dismiss) private var dismiss
    @State private var filter: SmartFilter
    /// Antall treff regnes ut litt etter siste endring av vilkårene, ikke for hvert tastetrykk i navnet (feiljakt b12-10)
    @State private var hits: Int?
    let isNew: Bool

    init(filter: SmartFilter, isNew: Bool) {
        _filter = State(initialValue: filter)
        self.isNew = isNew
    }

    /// Filteret uten navn og ikon: endres bare når vilkårene endres
    private var vilkår: SmartFilter {
        var f = filter
        f.name = ""
        f.icon = ""
        return f
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    TextField("Navn (f.eks. Foreningen)", text: $filter.name)
                    Picker("Ikon", selection: $filter.icon) {
                        ForEach(SmartFilter.icons, id: \.self) { Label($0, systemImage: $0).labelStyle(.iconOnly).tag($0) }
                    }
                    MacAccountPicker(accountID: $filter.accountID)
                    Toggle("Bare uleste", isOn: $filter.onlyUnread)
                    Toggle("Bare festede", isOn: $filter.onlyFlagged)
                }
                MacConditionsSection(match: $filter.match, conditions: $filter.conditions)
                Section {
                    if let hits {
                        Text(hits == 1 ? "1 e-post passer nå" : "\(hits) e-poster passer nå").foregroundStyle(.secondary)
                    } else {
                        Text("Teller e-poster som passer").foregroundStyle(.secondary)
                    }
                }
                .task(id: vilkår) {
                    if hits != nil { try? await Task.sleep(for: .milliseconds(300)) }
                    guard !Task.isCancelled else { return }
                    let f = filter
                    hits = mail.items.filter { f.includes($0) }.count
                }
            }
            .formStyle(.grouped)
            HStack {
                Spacer()
                Button("Avbryt", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(isNew ? "Lag filter" : "Lagre") {
                    if filter.name.isEmpty { filter.name = "Filter" }
                    settings.upsert(filter)
                    Task { await RegelSynk.synk(settings) }
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
            }
            .padding()
        }
        .frame(minWidth: 520, minHeight: 520)
    }
}
