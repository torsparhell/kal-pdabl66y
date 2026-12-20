import SwiftUI

struct InnstillingerView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    @State var fornyBank: String?
    @State var fjern: Kobling?
    @State var visOm = false

    var body: some View {
        List {
            Section {
                ForEach(store.oversikt?.koblinger ?? []) { k in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(k.aspsp)
                            Spacer()
                            Text(k.statusTekst).font(.subheadline).foregroundStyle(k.status == "aktiv" ? Color.secondary : Color.orange)
                        }
                        if let g = Fmt.datoFraTid(k.gyldig_til), k.status == "aktiv" {
                            Text("Samtykket gjelder til \(g.formatted(date: .long, time: .omitted))").font(.caption).foregroundStyle(.secondary)
                        }
                        // Feilet siste henting, står det her i stedet for å se ut som alt gikk bra (feiljakt gk-budsjett-10)
                        if let f = k.feilTekst {
                            Text(f).font(.caption).foregroundStyle(.orange)
                        }
                        if let s = Fmt.tidspunkt(k.sist_synk) {
                            Text("Sist hentet \(s)").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .swipeActions {
                        Button(role: .destructive) { fjern = k } label: { Label("Fjern", systemImage: "trash") }
                        Button { fornyBank = k.aspsp } label: { Label("Forny", systemImage: "arrow.clockwise") }.tint(.blue)
                    }
                    .contextMenu {
                        Button { fornyBank = k.aspsp } label: { Label("Forny med BankID", systemImage: "arrow.clockwise") }
                        Button(role: .destructive) { fjern = k } label: { Label("Fjern koblingen", systemImage: "trash") }
                    }
                }
                Button {
                    Task { await store.synk() }
                } label: {
                    HStack { Label("Hent fra banken nå", systemImage: "arrow.down.circle"); if store.synker { Spacer(); ProgressView() } }
                }
                .disabled(store.synker)
            } header: { Text("Bankkoblinger") } footer: {
                Text("Banken henter nye transaksjoner tre ganger om dagen. Samtykket må fornyes med BankID omtrent hvert halvår – sveip på banken for å fornye.")
            }

            Section {
                NavigationLink { KategoriAdmin() } label: { Label("Kategorier", systemImage: "square.grid.2x2") }
                // Skjulte kontoer kan vises igjen herfra (designvalg punkt 21, Tor 12.12.2026)
                NavigationLink { SkjulteKontoerView() } label: {
                    LabeledContent {
                        Text("\(store.skjulteKontoer.count)").monospacedDigit()
                    } label: { Label("Skjulte kontoer", systemImage: "eye.slash") }
                }
                NavigationLink { RegelView() } label: { Label("Regler for kategorier", systemImage: "wand.and.rays") }
                // Forslag 20.12.2026 (gren forslag/budsjett-planlagte)
                NavigationLink { PlanlagteView() } label: {
                    LabeledContent {
                        Text("\(PlanlagteLager.shared.alle.count)").monospacedDigit()
                    } label: { Label("Planlagte transaksjoner", systemImage: "calendar.badge.clock") }
                }
                Button { visOm = true } label: { Label("Slik virker budsjettet", systemImage: "questionmark.circle") }
            }

            Section {
                if let e = API.shared.session?.email { LabeledContent("Logget inn som", value: e) }
                Button("Logg ut", role: .destructive) { store.logout(); dismiss() }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Innstillinger")
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Ferdig") { dismiss() } } }
        .sheet(item: Binding(get: { fornyBank.map { BankNavn(navn: $0) } }, set: { fornyBank = $0?.navn })) { b in
            KobleBankView(forhandsvalgt: b.navn)
        }
        .sheet(isPresented: $visOm) { OmMetoden() }
        .task { await store.hentSkjulteKontoer() }
        .confirmationDialog("Fjerne koblingen til \(fjern?.aspsp ?? "")?", isPresented: Binding(get: { fjern != nil }, set: { if !$0 { fjern = nil } }), titleVisibility: .visible) {
            Button("Fjern", role: .destructive) {
                if let k = fjern { Task {
                    do { try await API.shared.kall("kobling_slett", ["id": k.id]); await store.last() }
                    catch { store.vis(error) }
                } }
            }
        } message: { Text("Kontoene og transaksjonene blir liggende, men det hentes ikke mer fra banken.") }
    }

}

struct BankNavn: Identifiable { let navn: String; var id: String { navn } }

/// Skjulte kontoer med «Vis igjen» per konto (designvalg punkt 21, Tor 12.12.2026).
struct SkjulteKontoerView: View {
    @EnvironmentObject var store: Store

    var body: some View {
        List {
            Section {
                ForEach(store.skjulteKontoer) { k in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(k.navn)
                            if let b = k.bank { Text(b).font(.caption).foregroundStyle(.secondary) }
                        }
                        Spacer()
                        Button { Task { await store.visKontoIgjen(k) } } label: { Label("Vis igjen", systemImage: "eye") }
                            .buttonStyle(.borderless)
                    }
                }
            } footer: {
                if !store.skjulteKontoer.isEmpty {
                    Text("En konto du viser igjen, kommer tilbake under Kontoer med saldo og transaksjoner.")
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Skjulte kontoer")
        .overlay {
            if store.skjulteKontoer.isEmpty {
                ContentUnavailableView("Ingen skjulte kontoer", systemImage: "eye.slash")
            }
        }
        .refreshable { await store.hentSkjulteKontoer() }
        .task { await store.hentSkjulteKontoer() }
    }
}

struct KategoriAdmin: View {
    @EnvironmentObject var store: Store
    @State var nyKategoriGruppe: GruppeInfo?
    @State var nyttNavn = ""
    @State var visNyGruppe = false
    @State var omdop: KategoriInfo?
    @State var omdopNavn = ""

    var body: some View {
        List {
            ForEach(store.grupper.filter { g in !store.kategorier.contains { $0.gruppe_id == g.id && $0.spesial == "inntekt" } }) { g in
                Section {
                    ForEach(store.kategorier.filter { $0.gruppe_id == g.id }) { k in
                        // Knapp (ikke trykkgest), så raden markeres ved trykk og virker med VoiceOver.
                        Button { if k.spesial == nil { omdopNavn = k.navn; omdop = k } } label: {
                            HStack {
                                Text(k.navn).foregroundStyle(k.skjult ? Color.secondary : Color.primary)
                                Spacer()
                                if k.skjult { Text("Skjult").font(.caption).foregroundStyle(.secondary) }
                            }
                            .contentShape(Rectangle())
                        }
                        .accessibilityHint(k.spesial == nil ? "Gi nytt navn" : "")
                        .swipeActions {
                            if k.spesial == nil {
                                Button { Task { await lagre(k, skjult: !k.skjult) } } label: {
                                    Label(k.skjult ? "Vis" : "Skjul", systemImage: k.skjult ? "eye" : "eye.slash")
                                }.tint(.gray)
                            }
                        }
                    }
                    if !store.kategorier.contains(where: { $0.gruppe_id == g.id && $0.spesial == "kortbetaling" }) {
                        Button { nyttNavn = ""; nyKategoriGruppe = g } label: { Label("Ny kategori", systemImage: "plus") }
                    }
                } header: { Text(g.navn) }
            }
            Section {
                Button { nyttNavn = ""; visNyGruppe = true } label: { Label("Ny gruppe", systemImage: "folder.badge.plus") }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Kategorier")
        .alert("Ny kategori i \(nyKategoriGruppe?.navn ?? "")", isPresented: Binding(get: { nyKategoriGruppe != nil }, set: { if !$0 { nyKategoriGruppe = nil } })) {
            TextField("Navn", text: $nyttNavn)
            Button("Avbryt", role: .cancel) {}
            Button("Legg til") {
                if let g = nyKategoriGruppe { Task { await ny(g) } }
            }
        }
        .alert("Ny gruppe", isPresented: $visNyGruppe) {
            TextField("Navn", text: $nyttNavn)
            Button("Avbryt", role: .cancel) {}
            Button("Legg til") { Task { await nyGruppe() } }
        }
        .alert("Gi nytt navn", isPresented: Binding(get: { omdop != nil }, set: { if !$0 { omdop = nil } })) {
            TextField("Navn", text: $omdopNavn)
            Button("Avbryt", role: .cancel) {}
            Button("Lagre") { if let k = omdop { Task { await lagre(k, navn: omdopNavn) } } }
        }
    }

    private func lagre(_ k: KategoriInfo, skjult: Bool? = nil, navn: String? = nil) async {
        let b: [String: Any] = ["id": k.id, "navn": navn ?? k.navn, "gruppe_id": jsonVerdi(k.gruppe_id), "skjult": skjult ?? k.skjult,
                                "sortering": k.sortering ?? 0, "notat": jsonVerdi(k.notat), "mal_type": jsonVerdi(k.mal_type),
                                "mal_belop": jsonVerdi(k.mal_belop), "mal_dato": jsonVerdi(k.mal_dato)]
        do { try await API.shared.kall("kategori_lagre", b); await store.last() } catch { store.vis(error) }
    }

    private func ny(_ g: GruppeInfo) async {
        let navn = nyttNavn.trimmingCharacters(in: .whitespaces)
        guard !navn.isEmpty else { return }
        let sort = (store.kategorier.filter { $0.gruppe_id == g.id }.compactMap(\.sortering).max() ?? 0) + 1
        do { try await API.shared.kall("kategori_lagre", ["gruppe_id": g.id, "navn": navn, "sortering": sort]); await store.last() }
        catch { store.vis(error) }
    }

    private func nyGruppe() async {
        let navn = nyttNavn.trimmingCharacters(in: .whitespaces)
        guard !navn.isEmpty else { return }
        let sort = (store.grupper.map(\.sortering).max() ?? 0) + 1
        do { try await API.shared.kall("gruppe_lagre", ["navn": navn, "sortering": sort]); await store.last() }
        catch { store.vis(error) }
    }
}

struct RegelView: View {
    @EnvironmentObject var store: Store
    @State var regler: [Regel] = []

    var body: some View {
        List {
            Section {
                ForEach(regler) { r in
                    LabeledContent(r.monster, value: r.kategori ?? "–")
                }
                .onDelete { idx in
                    let slett = idx.map { regler[$0] }
                    regler.remove(atOffsets: idx)
                    // Feiler slettingen, legges regelen tilbake i lista og feilen vises (før ble den svelget).
                    Task {
                        for r in slett {
                            do { try await API.shared.kall("regel_slett", ["id": r.id]) }
                            catch {
                                if !regler.contains(where: { $0.id == r.id }) { regler.append(r); regler.sort { $0.monster < $1.monster } }
                                store.vis(error)
                            }
                        }
                    }
                }
            } footer: {
                Text("Regler lages når du slår på «Bruk alltid for …» på en transaksjon. Uten regel bruker appen kategorien du valgte sist for samme mottaker.")
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Regler")
        .toolbar { EditButton() }
        .task {
            // Feil vises i stedet for en tom liste som ser ut som «ingen regler».
            do { regler = try await API.shared.hent(RegelListe.self, "regler").regler }
            catch { store.vis(error) }
        }
    }
}
