import SwiftUI
import Felles

// Skjermene for regelpakker (Tor 7.12.2026, skisse B): sortert etter om reglene fortsatt treffer.
// Felles med Mac (åpnes som ark fra Innstillinger → Regler der).
// Knapper er fargede med tekst, rader som åpner noe har pil, brytere er brytere, grå tekst er bare info.

/// Linja i Regler-lista som åpner pakken
struct RegelPakkeRad: View {
    @EnvironmentObject var settings: SettingsStore
    let pakke: String

    var body: some View {
        let regler = settings.rules.filter { $0.pakke == pakke }
        HStack(spacing: 12) {
            Image(systemName: "shippingbox").foregroundStyle(.tint).frame(width: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text(pakke)
                Text("\(RegelPakke.grupper(regler).count) grupper · \(regler.count) avsendere")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Text(regler.contains { $0.pakkeTest != nil } ? "Test" : "\(regler.filter(\.enabled).count) på")
                .foregroundStyle(.secondary)
        }
    }
}

/// Selve pakken
struct RegelPakkeVisning: View {
    @EnvironmentObject var settings: SettingsStore
    @EnvironmentObject var mail: MailStore
    @ObservedObject private var teller = TreffTeller.shared
    let pakke: String
    @State private var spørFjernDøde = false
    /// Hvor mange e-poster reglene som er på, ville tatt nå. Regnes i bakgrunnen når reglene eller innboksen
    /// endres – ikke i visningen, som tegnes på nytt for hver regel treff-telleren blir ferdig med (gk-brev-3-14)
    @State private var villeTatt: Int?
    @State private var angre: Angring?

    private var regler: [MailRule] { settings.rules.filter { $0.pakke == pakke } }

    var body: some View {
        let alle = regler
        let tellNøkkel = alle.filter(\.pakkePa).map(\.id).hashValue &+ mail.items.count
        let døde = alle.filter(RegelPakke.erDød)
        let levende = alle.filter { !RegelPakke.erDød($0) }
        let sjekkes = levende.filter { $0.borSjekkes == true }
        let virker = levende.filter { $0.borSjekkes != true && $0.talt != nil }
        let utalt = levende.filter { $0.borSjekkes != true && $0.talt == nil }

        List {
            tellSeksjon(alle)
            testSeksjon(alle)

            if !virker.isEmpty {
                Section("Gjør noe nå") { grupperader(virker) }
            }
            if !sjekkes.isEmpty {
                Section {
                    grupperader(sjekkes)
                } header: {
                    Text("Bør sjekkes")
                } footer: {
                    Text("Kan skjule post du trenger, f.eks. til Budsjett eller Fiken. Av fra start.")
                }
            }
            if !utalt.isEmpty {
                Section {
                    grupperader(utalt)
                } header: {
                    Text("Ikke talt ennå")
                } footer: {
                    Text("Trykk «Tell treff i all e-post» for å se hvilke som fortsatt gjør noe.")
                }
            }
            if !døde.isEmpty {
                Section {
                    NavigationLink {
                        RegelGruppeVisning(tittel: "Døde filtre", ids: Set(døde.map(\.id)))
                    } label: {
                        gruppelabel(RegelGruppe(navn: "Døde filtre", regler: døde),
                                    under: døde.map(\.name).prefix(3).joined(separator: ", ") + (døde.count > 3 ? " +\(døde.count - 3)" : ""),
                                    status: "\(døde.count)")
                    }
                    Button(role: .destructive) {
                        spørFjernDøde = true
                    } label: {
                        Text("Fjern de \(døde.count) døde filtrene")
                    }
                } header: {
                    Text("Ingen treff på 3 år")
                }
            }
        }
        .task(id: tellNøkkel) {
            let på = alle.filter(\.pakkePa).map { r -> MailRule in var r = r; r.enabled = true; return r }
            let innboks = mail.items
            villeTatt = await Task.detached(priority: .utility) {
                innboks.filter { item in på.contains { $0.applies(to: item) } }.count
            }.value
        }
        #if os(iOS)
        .listStyle(.insetGrouped)
        .navigationBarTitleDisplayMode(.large)
        #endif
        .navigationTitle(pakke)
        .confirmationDialog("Fjerne \(døde.count) filtre som ikke har truffet noe på tre år?",
                            isPresented: $spørFjernDøde, titleVisibility: .visible) {
            Button("Fjern \(døde.count) filtre", role: .destructive) {
                let fjernet = RegelPakke.fjern(ids: Set(døde.map(\.id)), settings: settings)
                angre = Angring(tekst: "\(fjernet.count) filtre fjernet", fjernet: fjernet)
            }
            Button("Avbryt", role: .cancel) {}
        }
        .overlay(alignment: .bottom) { AngreBoble(angre: $angre) }
        // Endringene her (testmodus, av/på, fjernet) deles med den andre enheten og push-serveren
        .onDisappear { Task { await RegelSynk.synk(settings) } }
    }

    // MARK: Seksjoner

    @ViewBuilder
    private func tellSeksjon(_ alle: [MailRule]) -> some View {
        Section {
            if teller.kjører {
                VStack(alignment: .leading, spacing: 6) {
                    ProgressView(value: Double(teller.ferdige), total: Double(max(teller.totalt, 1)))
                    Text("Teller \(teller.ferdige) av \(teller.totalt) avsendere")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            } else {
                Button {
                    teller.tell(pakke: pakke, settings: settings, mail: mail)
                } label: {
                    KnappEtikett(tekst: "Tell treff i all e-post", symbol: "arrow.clockwise", hoyde: 22, fyll: true)
                        .padding(.vertical, 4)
                }
                .buttonStyle(.borderedProminent)
                .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))
            }
            if let feil = teller.feil {
                Text(feil).font(.footnote).foregroundStyle(.orange)
            }
        } footer: {
            let sist = alle.compactMap(\.talt).max()
            Text("Sist talt: \(sist.map { $0.formatted(date: .abbreviated, time: .shortened) } ?? "aldri") · søker i alle \(mail.accounts.active.count) kontoene, så langt bakover de går. Bruker ikke KI.")
        }
    }

    @ViewBuilder
    private func testSeksjon(_ alle: [MailRule]) -> some View {
        let fra = RegelPakke.testFra(alle, pakke: pakke)
        Section {
            Toggle(isOn: Binding(
                get: { fra != nil },
                set: { RegelPakke.settTest($0, pakke: pakke, settings: settings) }
            )) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Testmodus")
                    Text(testUndertekst(fra)).font(.caption).foregroundStyle(.secondary)
                }
            }
        } footer: {
            if fra != nil {
                let ville = villeTatt ?? 0
                Text(ville == 0 ? "Ingen e-poster i innboksen ville blitt tatt nå."
                     : "\(ville) e-post\(ville == 1 ? "" : "er") i innboksen ville blitt tatt nå. Slå av testmodus for å ta reglene i bruk.")
            }
        }
    }

    private func testUndertekst(_ fra: Date?) -> String {
        guard let fra else { return "Av – reglene som er på, virker" }
        let gått = Calendar.current.dateComponents([.day], from: fra, to: Date()).day ?? 0
        let igjen = RegelPakke.testDager - gått
        return igjen > 0 ? "Reglene gjør ingenting ennå · \(igjen) dager igjen" : "Testperioden er over – se over og slå av"
    }

    @ViewBuilder
    private func grupperader(_ regler: [MailRule]) -> some View {
        ForEach(RegelPakke.grupper(regler)) { g in
            NavigationLink {
                RegelGruppeVisning(tittel: g.navn, ids: Set(g.regler.map(\.id)))
            } label: {
                gruppelabel(g, under: g.avsendere + (g.regler.contains { $0.talt != nil } ? " · \(g.treff) treff" : ""),
                            status: g.status)
            }
        }
    }

    private func gruppelabel(_ g: RegelGruppe, under: String, status: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: g.ikon).foregroundStyle(.tint).frame(width: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text(g.navn).fixedSize(horizontal: false, vertical: true)
                Text(under).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Text(status).foregroundStyle(.secondary)
        }
    }
}

/// Én gruppe: slå av/på, velg hva den gjør, og se hver avsender med treff. «Fjern» eller sveip fjerner en avsender.
struct RegelGruppeVisning: View {
    @EnvironmentObject var settings: SettingsStore
    let tittel: String
    let ids: Set<UUID>
    @State private var angre: Angring?

    private var regler: [MailRule] { settings.rules.filter { ids.contains($0.id) } }

    var body: some View {
        let alle = regler
        let gjeldende = Set(alle.map(\.id))
        let iTest = alle.contains { $0.pakkeTest != nil }
        List {
            Section {
                Toggle("På", isOn: Binding(
                    get: { alle.contains(where: \.pakkePa) },
                    set: { RegelPakke.settPå($0, ids: gjeldende, settings: settings) }
                ))
                Picker("Gjør dette", selection: Binding(
                    get: { felles(alle) },
                    set: { valg in
                        if let h = RegelPakke.handlinger.first(where: { $0.tekst == valg })?.handlinger {
                            RegelPakke.settHandling(h, ids: gjeldende, settings: settings)
                        }
                    }
                )) {
                    if felles(alle) == "Blandet" { Text("Blandet").tag("Blandet") }
                    ForEach(RegelPakke.handlinger, id: \.tekst) { Text($0.tekst).tag($0.tekst) }
                }
            } footer: {
                Text("Gjelder alle \(alle.count) avsenderne under." + (iTest ? " Testmodus er på, så ingenting flyttes før du slår den av." : ""))
            }

            Section {
                ForEach(alle.sorted { ($0.treff ?? -1) > ($1.treff ?? -1) }) { r in
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack {
                                Text(r.name)
                                Spacer()
                                Text(RegelPakke.handlingTekst(r.effectiveActions)).foregroundStyle(.secondary)
                            }
                            Text(undertekst(r)).font(.caption).foregroundStyle(.secondary)
                        }
                        // Synlig knapp i tillegg til sveip (Tor 12.12.2026, designvalg fra feiljakten)
                        Button { fjern(r) } label: {
                            KnappEtikett(tekst: "Fjern", symbol: "minus", hoyde: 22)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .accessibilityLabel("Fjern \(r.name)")
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        Button(role: .destructive) { fjern(r) } label: {
                            Label("Fjern", systemImage: "trash")
                        }
                    }
                    .contextMenu {
                        Button(role: .destructive) { fjern(r) } label: {
                            Label("Fjern avsenderen", systemImage: "trash")
                        }
                    }
                }
            } header: {
                Text("Avsendere")
            } footer: {
                Text("Trykk «Fjern» eller sveip mot venstre for å fjerne en avsender. Det kan angres.")
            }
        }
        #if os(iOS)
        .listStyle(.insetGrouped)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .navigationTitle(tittel)
        .overlay(alignment: .bottom) { AngreBoble(angre: $angre) }
    }

    /// Fjerner avsenderen fra gruppen, med angre-boblen
    private func fjern(_ r: MailRule) {
        let fjernet = RegelPakke.fjern(ids: [r.id], settings: settings)
        angre = Angring(tekst: "\(r.name) fjernet", fjernet: fjernet)
    }

    private func felles(_ regler: [MailRule]) -> String {
        let tekster = Set(regler.map { r in
            RegelPakke.handlinger.first { Set($0.handlinger) == Set(r.effectiveActions) }?.tekst ?? "Blandet"
        })
        return tekster.count == 1 ? (tekster.first ?? "Blandet") : "Blandet"
    }

    private func undertekst(_ r: MailRule) -> String {
        let hva = r.conditions.filter { !$0.value.isEmpty }
            .map { ($0.op == .notContains ? "ikke " : "") + $0.value }
            .joined(separator: " + ")
        guard r.talt != nil else { return hva + " · ikke talt" }
        let treff = r.treff ?? 0
        let siste = r.sisteTreff.map { " · siste " + $0.formatted(date: .abbreviated, time: .omitted) } ?? ""
        return hva + " · \(treff) treff" + siste
    }
}

// MARK: Angre-boble (som i Mail: kort tekst + «Angre» i noen sekunder)

struct Angring: Identifiable {
    let id = UUID()
    let tekst: String
    let fjernet: [(Int, MailRule)]
    /// Egen angring for annet enn regler (filtre). nil = reglene i `fjernet` settes tilbake.
    var tilbake: (@MainActor () -> Void)? = nil
    /// Knappen i boblen; «Forkast» i «Kladd lagret»-boblen (Tor 20.12.2026)
    var knapp: String = "Angre"
    /// Tidspunktet boblen går bort. Følger angringen, ikke visningen, så den overlever at Tor åpner en e-post (etter-brev-05)
    let frist = Date().addingTimeInterval(6)
}

struct AngreBoble: View {
    @EnvironmentObject var settings: SettingsStore
    @Binding var angre: Angring?

    var body: some View {
        if let a = angre, a.frist > Date() {
            HStack(spacing: 14) {
                Text(a.tekst).fixedSize(horizontal: false, vertical: true)   // aldri ellipse (gk-brev-3-06)
                Button(a.knapp) {
                    if let tilbake = a.tilbake { tilbake() } else { RegelPakke.angre(a.fjernet, settings: settings) }
                    // tilbake() kan vise en ny boble («Kladd lagret» → «Kladd forkastet»): den skal bli stående
                    if angre?.id == a.id { angre = nil }
                }
                .fontWeight(.semibold)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(.regularMaterial, in: Capsule())
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)   // boblen skal ikke dekke skjermen
            .padding(.bottom, 12)
            .transition(.move(edge: .bottom).combined(with: .opacity))
            .task(id: a.id) {
                // Avbrutt fordi visningen forsvant (en e-post ble åpnet): boblen står videre der den vises nå
                do { try await Task.sleep(for: .seconds(max(0, a.frist.timeIntervalSinceNow))) } catch { return }
                if angre?.id == a.id { withAnimation { angre = nil } }
            }
        }
    }
}
