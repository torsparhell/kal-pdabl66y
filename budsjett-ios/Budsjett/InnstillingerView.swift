import Felles
import SwiftUI

struct InnstillingerView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    @State var fornyBank: String?
    @State var visOm = false
    @State var sporLoggUt = false
    @ObservedObject private var planlagte = PlanlagteLager.shared

    var body: some View {
        List {
            Section {
                ForEach((store.oversikt?.koblinger ?? []).filter { !store.slettet.contains($0.id) }) { k in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(k.aspsp)
                            Spacer()
                            Text(k.statusTekst).font(.subheadline).foregroundStyle(k.status == "aktiv" ? Color.secondary : Color.orange)
                            // Synlig knapp – sveip alene er usynlig (Tor 11.12.2026, gk-budsjett-19)
                            Button { fornyBank = k.aspsp } label: { KnappEtikett(tekst: "Forny", symbol: "arrow.clockwise", hoyde: 28) }   // ikke Label: ble en høy, tom pille
                                .buttonStyle(.bordered).controlSize(.small)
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
                        Button(role: .destructive) { store.fjernKoblingMedAngre(k.id, bank: k.aspsp) } label: { Label("Fjern", systemImage: "trash") }
                        Button { fornyBank = k.aspsp } label: { Label("Forny", systemImage: "arrow.clockwise") }.tint(.blue)   // sveip: Label, som de andre
                    }
                    .contextMenu {
                        Button { fornyBank = k.aspsp } label: { Label("Forny med BankID", systemImage: "arrow.clockwise") }
                        Button(role: .destructive) { store.fjernKoblingMedAngre(k.id, bank: k.aspsp) } label: { Label("Fjern koblingen", systemImage: "trash") }
                    }
                }
                Button {
                    Task { await store.synk() }
                } label: {
                    HStack { Label("Hent fra banken nå", systemImage: "arrow.down.circle"); if store.synker { Spacer(); ProgressView() } }
                }
                .disabled(store.synker)
            } header: { Text("Bankkoblinger") } footer: {
                Text("Hentes tre ganger om dagen. Forny med BankID hvert halvår.")
            }

            Section {
                NavigationLink { KategoriAdmin().angreBoble() } label: { Label("Kategorier", systemImage: "square.grid.2x2") }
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
                        Text("\(planlagte.alle.count)").monospacedDigit()
                    } label: { Label("Planlagte transaksjoner", systemImage: "calendar.badge.clock") }
                }
                Button { visOm = true } label: { Label("Slik virker budsjettet", systemImage: "questionmark.circle") }
            }

            PCSikkerhetSeksjon()

            Section {
                if let e = API.shared.session?.email { LabeledContent("Logget inn som", value: e) }
                if store.loggUtNarSendt {
                    Label("Logger ut når \(store.ko.count == 1 ? "1 endring" : "\(store.ko.count) endringer") er sendt", systemImage: "clock.arrow.circlepath")
                        .foregroundStyle(.secondary)
                } else {
                    // Valgboks bare når noe venter på nett (skisse 1 A, Tor 21.12.2026, gk-budsjett-01)
                    Button("Logg ut", role: .destructive) {
                        if store.ko.isEmpty { store.logout(); dismiss() } else { sporLoggUt = true }
                    }
                    .confirmationDialog("", isPresented: $sporLoggUt, titleVisibility: .hidden) {
                        Button("Logg ut når de er sendt") { store.loggUtNarKoErSendt(); dismiss() }
                        Button("Logg ut og kast \(store.ko.count == 1 ? "1 endring" : "\(store.ko.count) endringer")", role: .destructive) { store.logout(); dismiss() }
                        Button("Avbryt", role: .cancel) {}
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Innstillinger")
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Ferdig") { dismiss() } } }
        .sheet(item: Binding(get: { fornyBank.map { BankNavn(navn: $0) } }, set: { fornyBank = $0?.navn })) { b in
            KobleBankView(forhandsvalgt: b.navn).feilBannerIArk()
        }
        .sheet(isPresented: $visOm) { OmMetoden() }
        .task {
            await store.hentSkjulteKontoer()
            await planlagte.hent(store)   // tallet i raden «Planlagte transaksjoner» (gk-budsjett-12)
        }
        // Fjerning skjer med en gang, med angre-boble nederst (designgjennomgangen 20.12.2026)
        .angreBoble()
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
                        Button { Task { await store.visKontoIgjen(k) } } label: {
                            // Ikke Label: med fast størrelse ble den bare et symbol
                            HStack(spacing: 6) { Image(systemName: "eye"); Text("Vis igjen") }.fixedSize()
                        }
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
    /// Klient-id for neste nye kategori/gruppe, så et nytt trykk etter tidsavbrudd ikke lager to (gk-budsjett-09)
    @State var nyId = UUID().uuidString.lowercased()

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
                                // Synlig knapp for Skjul/Vis (før bare sveip, gk-budsjett-20)
                                if k.spesial == nil {
                                    Button { Task { await lagre(k, skjult: !k.skjult) } } label: {
                                        Image(systemName: k.skjult ? "eye" : "eye.slash")
                                    }
                                    .buttonStyle(.borderless)
                                    .accessibilityLabel(k.skjult ? "Vis" : "Skjul")
                                }
                            }
                            .contentShape(Rectangle())
                        }
                        .accessibilityHint(k.spesial == nil ? "Endre navn" : "")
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
            Button("Lag kategorien") {
                if let g = nyKategoriGruppe { Task { await ny(g) } }
            }
            .disabled(nyttNavn.count > maksKategorinavn)
        } message: { Text("Høyst \(maksKategorinavn) tegn") }
        .alert("Ny gruppe", isPresented: $visNyGruppe) {
            TextField("Navn", text: $nyttNavn)
            Button("Avbryt", role: .cancel) {}
            Button("Lag gruppen") { Task { await nyGruppe() } }
        }
        .alert("Endre navn", isPresented: Binding(get: { omdop != nil }, set: { if !$0 { omdop = nil } })) {
            TextField("Navn", text: $omdopNavn)
            Button("Avbryt", role: .cancel) {}
            Button("Lagre det nye navnet") { if let k = omdop { Task { await lagre(k, navn: omdopNavn) } } }
                .disabled(omdopNavn.count > maksKategorinavn)
        } message: { Text("Høyst \(maksKategorinavn) tegn") }
    }

    private func lagre(_ k: KategoriInfo, skjult: Bool? = nil, navn: String? = nil, angrer: Bool = false) async {
        // Tomt navn lagres ikke (gk-budsjett-13)
        let navn = navn?.trimmingCharacters(in: .whitespaces)
        if let navn, navn.isEmpty { return }
        let b: [String: Any] = ["id": k.id, "navn": navn ?? k.navn, "gruppe_id": jsonVerdi(k.gruppe_id), "skjult": skjult ?? k.skjult,
                                "sortering": k.sortering ?? 0, "notat": jsonVerdi(k.notat), "mal_type": jsonVerdi(k.mal_type),
                                "mal_belop": jsonVerdi(k.mal_belop), "mal_dato": jsonVerdi(k.mal_dato)]
        do {
            try await API.shared.kall("kategori_lagre", b)
            await store.last()
            if let skjult, skjult != k.skjult, !angrer {
                store.tilbyAngre("\(k.navn) er \(skjult ? "skjult" : "vist igjen")", angre: { await lagre(k, skjult: k.skjult, angrer: true) })
            }
        } catch { store.vis(error) }
    }

    private func ny(_ g: GruppeInfo) async {
        let navn = nyttNavn.trimmingCharacters(in: .whitespaces)
        guard !navn.isEmpty else { return }
        let sort = (store.kategorier.filter { $0.gruppe_id == g.id }.compactMap(\.sortering).max() ?? 0) + 1
        do {
            try await API.shared.kall("kategori_lagre", ["gruppe_id": g.id, "navn": navn, "sortering": sort, "ny_id": nyId])
            nyId = UUID().uuidString.lowercased()
            await store.last()
        } catch { store.vis(error) }
    }

    private func nyGruppe() async {
        let navn = nyttNavn.trimmingCharacters(in: .whitespaces)
        guard !navn.isEmpty else { return }
        let sort = (store.grupper.map(\.sortering).max() ?? 0) + 1
        do {
            try await API.shared.kall("gruppe_lagre", ["navn": navn, "sortering": sort, "ny_id": nyId])
            nyId = UUID().uuidString.lowercased()
            await store.last()
        } catch { store.vis(error) }
    }
}

struct RegelView: View {
    @EnvironmentObject var store: Store
    @State var regler: [Regel] = []
    @State private var lastet = false
    @State private var feil = false

    var body: some View {
        List {
            Section {
                ForEach(regler) { r in
                    LabeledContent(r.monster, value: r.kategori ?? "–")
                }
                .onDelete { idx in
                    let slett = idx.map { regler[$0] }
                    withAnimation { regler.remove(atOffsets: idx) }
                    // Slettes etter angre-tiden, med angre-boble (før slettet for godt med en gang, gk-budsjett-26)
                    store.tilbyAngre(slett.count == 1 ? "Regelen er slettet" : "\(slett.count) regler er slettet") {
                        for r in slett {
                            do { try await API.shared.kall("regel_slett", ["id": r.id]) }
                            catch {
                                if !regler.contains(where: { $0.id == r.id }) { regler.append(r); regler.sort { $0.monster < $1.monster } }
                                store.vis(error)
                            }
                        }
                    } angre: {
                        withAnimation { regler.append(contentsOf: slett); regler.sort { $0.monster < $1.monster } }
                    }
                }
            } footer: {
                if !regler.isEmpty { Text("Lages med «Bruk alltid for» på en transaksjon.") }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Regler")
        .toolbar { if !regler.isEmpty { EditButton() } }
        .overlay {
            if regler.isEmpty {
                if lastet {
                    ContentUnavailableView("Ingen regler", systemImage: "wand.and.rays",
                                           description: Text("Slå på «Bruk alltid for» på en transaksjon, så får nye kjøp samme sted samme kategori."))
                } else if feil { IkkeHentet { Task { await last() } } } else { ProgressView() }
            }
        }
        .angreBoble()
        .task { await last() }
    }

    private func last() async {
        // Feil vises i stedet for en tom liste som ser ut som «ingen regler».
        do {
            regler = try await API.shared.hent(RegelListe.self, "regler").regler
            lastet = true
            if feil { feil = false; store.hentetLikevel() }
        } catch {
            if Store.avbrutt(error) { return }
            feil = true
            store.vis(error, provIgjen: { await last() })
        }
    }
}
