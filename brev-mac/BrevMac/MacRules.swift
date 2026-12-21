import SwiftUI

// Regler på Macen (Tor 2.12.2026): samme regler som på iPhone, delt via push-serveren.
// Innstillinger → Regler, og «Lag regel for avsenderen …» når du høyreklikker en e-post.

/// Brev → Innstillinger → Regler
struct MacRulesPane: View {
    @EnvironmentObject var settings: SettingsStore
    @State private var editing: MailRule?
    @State private var selection: MailRule.ID?
    @State private var innlogget = true
    @State private var åpenPakke: String?
    /// Angre-boblen etter sletting (Tor 12.12.2026: minus slettet straks, uten angre)
    @State private var angre: Angring?

    var body: some View {
        VStack(spacing: 0) {
            List(selection: $selection) {
                // Regelpakker (f.eks. de gamle Gmail-filtrene) som én linje hver, som på iPhone (Tor 7.12.2026)
                let pakker = RegelPakke.pakker(settings.rules)
                if !pakker.isEmpty {
                    Section {
                        ForEach(pakker, id: \.self) { p in
                            Button { åpenPakke = p } label: {
                                HStack {
                                    RegelPakkeRad(pakke: p)
                                    Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                ForEach($settings.rules.filter { $0.wrappedValue.pakke == nil }) { $rule in
                    Group {
                        HStack {
                            Toggle("", isOn: $rule.enabled).labelsHidden()
                            VStack(alignment: .leading, spacing: 2) {
                                Text(rule.name.isEmpty ? "Uten navn" : rule.name)
                                Text(rule.summary).font(.callout).foregroundStyle(.secondary)
                            }
                        }
                        .tag(rule.id)
                        .contextMenu {
                            Button("Rediger") { editing = rule }
                            Button("Slett regelen", role: .destructive) { slett(rule.id) }
                        }
                    }
                }
                .onMove { settings.rules.flyttEgne(fromOffsets: $0, toOffset: $1) }
            }
            .overlay {
                if settings.rules.isEmpty {
                    ContentUnavailableView("Ingen regler", systemImage: "wand.and.stars",
                                           description: Text("F.eks. «Fra inneholder nyhetsbrev → Arkiver». Høyreklikk en e-post for å lage en regel for avsenderen."))
                }
            }
            .overlay(alignment: .bottom) { AngreBoble(angre: $angre) }
            .onDeleteCommand { if let selection { slett(selection) } }
            if !innlogget {
                Label("Reglene fra iPhone hentes via gjørelista. Logg inn under fanen Gjøreliste, så kommer de hit.",
                      systemImage: "exclamationmark.triangle.fill")
                    .font(.callout)
                    .foregroundStyle(.orange)
                    .padding(8)
            }
            Divider()
            HStack(spacing: 8) {
                Button { editing = MailRule() } label: { Image(systemName: "plus") }
                    .help("Ny regel")
                Button { if let selection { slett(selection) } } label: { Image(systemName: "minus") }
                    .disabled(selection == nil)
                    .help("Slett regelen")
                Button("Rediger") {
                    editing = settings.rules.first { $0.id == selection }
                }
                .disabled(selection == nil)
                Spacer()
                Text("Reglene kjøres ovenfra og ned når innboksen oppdateres. Dra for å endre rekkefølgen.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            .buttonStyle(.borderless)
            .padding(8)
        }
        .sheet(item: $editing) { rule in
            MacRuleEditView(rule: rule, isNew: !settings.rules.contains { $0.id == rule.id })
        }
        .sheet(item: Binding(get: { åpenPakke.map(PakkeValg.init) }, set: { åpenPakke = $0?.id })) { valg in
            NavigationStack {
                RegelPakkeVisning(pakke: valg.id)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) { Button("Ferdig") { åpenPakke = nil } }
                    }
            }
            .frame(minWidth: 560, minHeight: 640)
        }
        .task {
            innlogget = await GjorelisteInnlogging.tilgang() != nil
            await RegelSynk.synk(settings)
        }
        .onChange(of: settings.rules) { _, _ in
            Task { await RegelSynk.synk(settings) }
        }
    }

    private func slett(_ id: MailRule.ID) {
        let fjernet = RegelPakke.fjern(ids: [id], settings: settings)
        selection = nil
        guard !fjernet.isEmpty else { return }
        withAnimation { angre = Angring(tekst: "Regelen er slettet", fjernet: fjernet) }
    }
}

/// Regelen og hvor mye e-post som er lastet: trefftellingen i regelarkene regnes på nytt når en av dem endres
struct MacTreffNøkkel: Equatable {
    let rule: MailRule
    let antall: Int
}

/// Pakken som er åpen i arket
private struct PakkeValg: Identifiable { let id: String }

/// Ny regel eller endring, som et ark
struct MacRuleEditView: View {
    @EnvironmentObject var settings: SettingsStore
    @EnvironmentObject var mail: MailStore
    @Environment(\.dismiss) private var dismiss
    @State private var rule: MailRule
    @State private var folders: [String] = []
    @State private var ranCount: Int?
    /// Treff i innboksen, regnet ut litt etter at du sluttet å skrive – ikke for hvert tastetrykk (gk-brevmac-07)
    @State private var hits = 0
    @State private var talt = false
    let isNew: Bool

    init(rule: MailRule, isNew: Bool) {
        _rule = State(initialValue: rule)
        self.isNew = isNew
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    TextField("Navn på regelen", text: $rule.name)
                    Toggle("På", isOn: $rule.enabled)
                    MacAccountPicker(accountID: $rule.accountID)
                }
                MacConditionsSection(match: $rule.match, conditions: $rule.conditions)
                MacRuleActionsSection(rule: $rule, folders: folders) {
                    folders = await mail.mapperForRegel(rule.accountID, valgt: rule.folder)
                }
                if let note = rule.note, !note.isEmpty {
                    Section("Hvorfor") { Text(note).foregroundStyle(.secondary) }
                }
                Section {
                    // Knappen sier antallet og hva som skjer, grå ved 0; angre-boble etterpå (skisse A, Tor 21.12.2026)
                    LabeledContent(hits == 1 ? "1 e-post i innboksen passer nå" : "\(hits) e-poster i innboksen passer nå") {
                        Button(MailStore.kjørNåTekst(rule, antall: hits)) { Task { ranCount = await mail.runNow(rule) } }
                            .disabled(hits == 0)
                    }
                    if let ranCount { Text(ranCount == 1 ? "Ferdig – 1 e-post behandlet." : "Ferdig – \(ranCount) e-poster behandlet.").font(.footnote) }
                }
            }
            .formStyle(.grouped)
            HStack {
                // Det som mangler før regelen kan lagres, står ved knappen (Tor 12.12.2026)
                if let mangler = rule.mangler {
                    Text(mangler).font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                Button("Avbryt", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(isNew ? "Lag regel" : "Lagre") {
                    if rule.name.isEmpty { rule.name = rule.summary }
                    settings.upsert(rule)
                    Task { await RegelSynk.synk(settings) }
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(rule.mangler != nil
                          || !rule.conditions.contains { !$0.value.trimmingCharacters(in: .whitespaces).isEmpty })
            }
            .padding()
        }
        .frame(minWidth: 520, minHeight: 560)
        .task(id: MacTreffNøkkel(rule: rule, antall: mail.items.count)) {
            // Første gang med en gang, deretter når du har sluttet å skrive
            if talt { try? await Task.sleep(for: .milliseconds(300)) }
            guard !Task.isCancelled else { return }
            hits = mail.items.filter { rule.applies(to: $0) }.count
            talt = true
        }
        // Mappene hentes av seg selv når regelen flytter (feiljakt b11-04)
        .task(id: rule.accountID) {
            guard rule.effectiveActions.contains(.move) || !rule.folder.isEmpty else { return }
            folders = await mail.mapperForRegel(rule.accountID, valgt: rule.folder)
        }
    }
}

extension MailRule {
    /// Ny regel for avsenderen av en e-post: «Fra inneholder adressen → Arkiver»
    static func forSender(of item: MailItem) -> MailRule {
        var rule = MailRule()
        rule.accountID = item.accountID
        rule.conditions = [RuleCondition(field: .from, op: .contains, value: item.senderAddress.lowercased())]
        rule.name = "Fra \(item.senderName)"
        return rule
    }
}

// MARK: Byggeklosser (som på iPhone, tilpasset Mac)

struct MacAccountPicker: View {
    @Binding var accountID: UUID?
    @EnvironmentObject var accounts: AccountStore

    var body: some View {
        Picker("Konto", selection: $accountID) {
            Text("Alle kontoer").tag(UUID?.none)
            ForEach(accounts.accounts) { Text($0.label).tag(UUID?.some($0.id)) }
        }
    }
}

struct MacConditionsSection: View {
    @Binding var match: RuleMatch
    @Binding var conditions: [RuleCondition]

    var body: some View {
        Section("Når") {
            if conditions.count > 1 {
                Picker("Må stemme", selection: $match) {
                    ForEach(RuleMatch.allCases) { Text($0.title).tag($0) }
                }
            }
            ForEach($conditions) { $condition in
                HStack {
                    Picker("Felt", selection: $condition.field) {
                        ForEach(RuleField.allCases) { Text($0.title).tag($0) }
                    }
                    .labelsHidden()
                    .fixedSize()
                    Picker("Hvordan", selection: $condition.op) {
                        ForEach(RuleOperator.allCases) { Text($0.title).tag($0) }
                    }
                    .labelsHidden()
                    .fixedSize()
                    TextField("Tekst eller adresse", text: $condition.value)
                        .autocorrectionDisabled()
                        .textFieldStyle(.roundedBorder)
                    if conditions.count > 1 {
                        Button {
                            conditions.removeAll { $0.id == condition.id }
                        } label: { Image(systemName: "minus.circle") }
                        .buttonStyle(.borderless)
                        .help("Fjern betingelsen")
                    }
                }
            }
            Button {
                conditions.append(RuleCondition())
            } label: {
                Label("Legg til betingelse", systemImage: "plus.circle")
            }
            .buttonStyle(.borderless)
        }
    }
}

struct MacRuleActionsSection: View {
    @Binding var rule: MailRule
    let folders: [String]
    var loadFolders: () async -> Void

    private func binding(_ action: RuleAction) -> Binding<Bool> {
        Binding(
            get: { rule.effectiveActions.contains(action) },
            set: { on in
                var list = rule.effectiveActions.filter { $0 != action }
                if on {
                    if action.removesFromInbox { list.removeAll { $0.removesFromInbox } }
                    list.append(action)
                }
                rule.actions = list
                rule.action = list.first { $0.removesFromInbox } ?? list.first ?? .markRead
            }
        )
    }

    var body: some View {
        Section("Gjør dette") {
            ForEach([RuleAction.archive, .markRead, .silence, .flag, .move, .forward, .trash]) { action in
                Toggle(isOn: binding(action)) {
                    Label(action.title, systemImage: action.icon)
                }
                if action == .move && rule.effectiveActions.contains(.move) {
                    if folders.isEmpty {
                        Button("Hent mappene fra serveren") { Task { await loadFolders() } }
                    } else {
                        Picker("Mappe", selection: $rule.folder) {
                            Text("Velg mappe").tag("")
                            ForEach(folders, id: \.self) { Text($0).tag($0) }
                        }
                    }
                }
                if action == .forward && rule.effectiveActions.contains(.forward) {
                    TextField("Videresend til (e-postadresse)", text: Binding(
                        get: { rule.forwardTo ?? "" }, set: { rule.forwardTo = $0 }))
                        .autocorrectionDisabled()
                }
            }
        }
    }
}
