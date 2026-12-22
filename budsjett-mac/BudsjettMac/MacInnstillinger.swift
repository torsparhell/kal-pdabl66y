import SwiftUI
import AuthenticationServices

/// Innstillinger (⌘,): banker, kontoer, kategorier, regler og innlogging.
struct MacInnstillinger: View {
    @EnvironmentObject var store: Store
    var body: some View {
        if store.innlogget {
            TabView {
                Tab("Banker", systemImage: "building.columns") { BankerFane() }
                Tab("Kontoer", systemImage: "wallet.bifold") { KontoerFane() }
                Tab("Kategorier", systemImage: "square.grid.2x2") { KategorierFane() }
                Tab("Regler", systemImage: "wand.and.rays") { ReglerFane() }
                Tab("Planlagte", systemImage: "calendar.badge.clock") { PlanlagteFane() }
                Tab("Innlogging", systemImage: "person.crop.circle") { InnloggingFane() }
            }
        } else {
            ContentUnavailableView("Ikke logget inn", systemImage: "person.crop.circle.badge.questionmark",
                                   description: Text("Logg inn i hovedvinduet først."))
        }
    }
}

private struct BankerFane: View {
    @EnvironmentObject var store: Store
    @State private var koble: BankNavn?

    struct BankNavn: Identifiable { var navn: String?; var id: String { navn ?? "ny" } }

    var body: some View {
        Form {
            Section {
                ForEach((store.oversikt?.koblinger ?? []).filter { !store.slettet.contains($0.id) }) { k in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(k.aspsp)
                            Group {
                                if let f = k.feilTekst { Text(f).foregroundStyle(.orange) }
                                else if let g = k.gyldig_til.flatMap(Fmt.datoFraTid) {
                                    Text("Samtykket gjelder til \(g.formatted(date: .long, time: .omitted))")
                                        .foregroundStyle(g.timeIntervalSinceNow < 14 * 86400 ? Color.orange : Color.secondary)
                                }
                                if let s = Fmt.tidspunkt(k.sist_synk) { Text("Sist hentet \(s)").foregroundStyle(.secondary) }
                            }
                            .font(.caption)
                        }
                        Spacer()
                        Text(k.statusTekst)
                            .foregroundStyle(k.status == "aktiv" ? Color.green : Color.orange)
                        Button("Forny") { koble = BankNavn(navn: k.aspsp) }
                        // Fjernes med en gang, med angre-boble nederst (designgjennomgangen 20.12.2026)
                        Button("Fjern", role: .destructive) { store.fjernKoblingMedAngre(k.id, bank: k.aspsp) }
                    }
                }
                if (store.oversikt?.koblinger ?? []).isEmpty { Text("Ingen banker koblet til").foregroundStyle(.secondary) }
            } header: { Text("Bankkoblinger") } footer: {
                Text("Hentes tre ganger om dagen. Forny med BankID hvert halvår.")
            }
            HStack {
                Button("Koble til bank") { koble = BankNavn(navn: nil) }
                Spacer()
                SynkKnapp()
            }
        }
        .formStyle(.grouped)
        .sheet(item: $koble) { b in MacKobleBank(forhandsvalgt: b.navn).feilBannerIArk() }
        .angreBoble()
    }
}

private struct KontoerFane: View {
    @EnvironmentObject var store: Store
    @State private var nyKonto = false
    @State private var omdop: Konto?
    @State private var nyttNavn = ""
    @State private var valgt: String?
    @State private var visSkjulte = false

    var body: some View {
        VStack(spacing: 0) {
            Table(store.oversikt?.kontoer ?? [], selection: $valgt) {
                TableColumn("Navn") { k in Label(k.navn, systemImage: k.ikon) }
                TableColumn("Type") { k in
                    Picker("", selection: Binding(get: { k.type }, set: { ny in Task { await lagre(k, type: ny) } })) {
                        Text("Brukskonto").tag("brukskonto"); Text("Sparekonto").tag("sparekonto")
                        Text("Kredittkort").tag("kredittkort"); Text("Kontanter").tag("kontanter")
                        Text("Lån").tag("lan"); Text("Annet").tag("annet")
                    }
                    .labelsHidden()
                }
                .width(130)
                TableColumn("I budsjettet") { k in
                    Toggle("", isOn: Binding(get: { k.pa_budsjett }, set: { ny in Task { await lagre(k, paBudsjett: ny) } })).labelsHidden()
                }
                .width(90)
                TableColumn("Saldo") { k in Text(Fmt.kolonne(k.saldo)).monospacedDigit().frame(maxWidth: .infinity, alignment: .trailing) }
                    .width(90)
            }
            .contextMenu(forSelectionType: String.self) { ids in
                if let id = ids.first, let k = store.oversikt?.kontoer.first(where: { $0.id == id }) {
                    Button("Endre navn") { nyttNavn = k.navn; omdop = k }
                    // Skjuler med en gang og gir angre-boble (designvalg punkt 20)
                    Button("Skjul (lukk) kontoen") { Task { await store.skjulKonto(k) } }
                }
            }
            HStack {
                // Synlige knapper for den valgte kontoen, ikke bare høyreklikk (gk-budsjett-20)
                Button("Endre navn") { if let k = valgtKonto { nyttNavn = k.navn; omdop = k } }.disabled(valgtKonto == nil)
                Button("Skjul") { if let k = valgtKonto { Task { await store.skjulKonto(k) } } }.disabled(valgtKonto == nil)
                Spacer()
                // Skjulte kontoer kan vises igjen herfra (designvalg punkt 21)
                Button("Skjulte kontoer  \(store.skjulteKontoer.count)") { visSkjulte = true }
                Button("Legg til konto for hånd") { nyKonto = true }
            }
            .padding(12)
        }
        // Felles angre-boble (før egen boble her, gk-budsjett-28)
        .angreBoble()
        .task { await store.hentSkjulteKontoer() }
        .sheet(isPresented: $visSkjulte) { MacSkjulteKontoer().feilBannerIArk() }
        .sheet(isPresented: $nyKonto) { MacNyKonto().feilBannerIArk() }
        .alert("Endre navn", isPresented: Binding(get: { omdop != nil }, set: { if !$0 { omdop = nil } })) {
            TextField("Navn", text: $nyttNavn)
            Button("Avbryt", role: .cancel) {}
            Button("Lagre det nye navnet") { if let k = omdop { Task { await lagre(k, navn: nyttNavn) } } }
        }
    }

    private var valgtKonto: Konto? { store.oversikt?.kontoer.first { $0.id == valgt } }

    private func lagre(_ k: Konto, navn: String? = nil, type: String? = nil, paBudsjett: Bool? = nil, lukket: Bool = false) async {
        if let navn, navn.trimmingCharacters(in: .whitespaces).isEmpty { return }   // tomt navn lagres ikke (gk-budsjett-13)
        // Raden viser det nye valget med en gang; feiler lagringen, legges det gamle tilbake (før sto bryteren
        // på den gamle verdien til serveren hadde svart, yt-budsjett-6)
        if let i = store.oversikt?.kontoer.firstIndex(where: { $0.id == k.id }) {
            if let navn { store.oversikt?.kontoer[i].navn = navn }
            if let type { store.oversikt?.kontoer[i].type = type }
            if let paBudsjett { store.oversikt?.kontoer[i].pa_budsjett = paBudsjett }
        }
        do {
            try await API.shared.kall("konto_lagre", ["id": k.id, "navn": navn ?? k.navn, "type": type ?? k.type,
                                                      "pa_budsjett": paBudsjett ?? k.pa_budsjett, "lukket": lukket])
            await store.last()
        } catch {
            if let i = store.oversikt?.kontoer.firstIndex(where: { $0.id == k.id }) { store.oversikt?.kontoer[i] = k }
            store.vis(error)
        }
    }
}

/// Skjulte kontoer med «Vis igjen» per konto (designvalg punkt 21, Tor 12.12.2026).
private struct MacSkjulteKontoer: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Skjulte kontoer").font(.title3.bold())
            if store.skjulteKontoer.isEmpty {
                Text("Ingen skjulte kontoer").foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 120)
            } else {
                List(store.skjulteKontoer) { k in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(k.navn)
                            if let b = k.bank { Text(b).font(.caption).foregroundStyle(.secondary) }
                        }
                        Spacer()
                        Button("Vis igjen") { Task { await store.visKontoIgjen(k) } }
                    }
                }
                .frame(minHeight: 200)
            }
            HStack { Spacer(); Button("Ferdig") { dismiss() }.keyboardShortcut(.defaultAction) }
        }
        .padding(20)
        .frame(width: 420)
        .task { await store.hentSkjulteKontoer() }
    }
}

private struct KategorierFane: View {
    @EnvironmentObject var store: Store
    @State private var nyIGruppe: GruppeInfo?
    @State private var nyGruppe = false
    @State private var omdop: KategoriInfo?
    @State private var navn = ""
    @State private var nyeIder: [String: String] = [:]

    var body: some View {
        VStack(spacing: 0) {
            List {
                ForEach(store.grupper.filter { !$0.skjult }.sorted { $0.sortering < $1.sortering }) { g in
                    Section {
                        ForEach(store.kategorier.filter { $0.gruppe_id == g.id && $0.spesial == nil }.sorted { ($0.sortering ?? 0) < ($1.sortering ?? 0) }) { k in
                            HStack {
                                Text(k.navn).foregroundStyle(k.skjult ? Color.secondary : Color.primary)
                                if k.skjult { Text("Skjult").font(.caption).foregroundStyle(.secondary) }
                                Spacer()
                                Button("Endre navn") { navn = k.navn; omdop = k }.buttonStyle(.borderless)
                                Button(k.skjult ? "Vis" : "Skjul") { Task { await lagre(k, skjult: !k.skjult) } }.buttonStyle(.borderless)
                            }
                        }
                        Button("Ny kategori i \(g.navn)") { navn = ""; nyIGruppe = g }.buttonStyle(.borderless)
                    } header: { Text(g.navn) }
                }
            }
            HStack { Spacer(); Button("Ny gruppe") { navn = ""; nyGruppe = true } }.padding(12)
        }
        .alert("Ny kategori i \(nyIGruppe?.navn ?? "")", isPresented: Binding(get: { nyIGruppe != nil }, set: { if !$0 { nyIGruppe = nil } })) {
            TextField("Navn", text: $navn)
            Button("Avbryt", role: .cancel) {}
            Button("Lag kategorien") { if let g = nyIGruppe { Task { await ny(g) } } }
        }
        .alert("Ny gruppe", isPresented: $nyGruppe) {
            TextField("Navn", text: $navn)
            Button("Avbryt", role: .cancel) {}
            Button("Lag gruppen") { Task { await lagNyGruppe() } }
        }
        .alert("Endre navn", isPresented: Binding(get: { omdop != nil }, set: { if !$0 { omdop = nil } })) {
            TextField("Navn", text: $navn)
            Button("Avbryt", role: .cancel) {}
            Button("Lagre det nye navnet") { if let k = omdop { Task { await lagre(k, navn: navn) } } }
        }
    }

    private func lagre(_ k: KategoriInfo, skjult: Bool? = nil, navn: String? = nil) async {
        if let navn, navn.trimmingCharacters(in: .whitespaces).isEmpty { return }   // tomt navn lagres ikke (gk-budsjett-13)
        let b: [String: Any] = ["id": k.id, "navn": navn ?? k.navn, "gruppe_id": jsonVerdi(k.gruppe_id), "skjult": skjult ?? k.skjult,
                                "sortering": k.sortering ?? 0, "notat": jsonVerdi(k.notat), "mal_type": jsonVerdi(k.mal_type),
                                "mal_belop": jsonVerdi(k.mal_belop), "mal_dato": jsonVerdi(k.mal_dato)]
        do { try await API.shared.kall("kategori_lagre", b); await store.last() } catch { store.vis(error) }
    }

    private func ny(_ g: GruppeInfo) async {
        let n = navn.trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty else { return }
        let sort = (store.kategorier.filter { $0.gruppe_id == g.id }.compactMap(\.sortering).max() ?? 0) + 1
        // ny_id: samme navn i samme gruppe sendes med samme id, så et nytt trykk etter tidsavbrudd ikke lager to
        let id = nyId("k|\(g.id)|\(n)")
        do { try await API.shared.kall("kategori_lagre", ["gruppe_id": g.id, "navn": n, "sortering": sort, "ny_id": id]); nyeIder["k|\(g.id)|\(n)"] = nil; await store.last() }
        catch { store.vis(error) }
    }

    private func lagNyGruppe() async {
        let n = navn.trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty else { return }
        let sort = (store.grupper.map(\.sortering).max() ?? 0) + 1
        let id = nyId("g|\(n)")
        do { try await API.shared.kall("gruppe_lagre", ["navn": n, "sortering": sort, "ny_id": id]); nyeIder["g|\(n)"] = nil; await store.last() }
        catch { store.vis(error) }
    }

    /// Klient-id for en ny kategori eller gruppe. Den samme id-en brukes om Tor trykker «Legg til» igjen med samme
    /// navn etter en feil – serveren lager da ikke raden to ganger (som iPhone, gk-budsjett-09).
    private func nyId(_ nokkel: String) -> String {
        if let id = nyeIder[nokkel] { return id }
        let id = UUID().uuidString.lowercased()
        nyeIder[nokkel] = id
        return id
    }
}

private struct ReglerFane: View {
    @EnvironmentObject var store: Store
    @State private var regler: [Regel] = []
    @State private var valgte = Set<String>()

    var body: some View {
        VStack(spacing: 0) {
            Table(regler, selection: $valgte) {
                TableColumn("Mottaker inneholder", value: \.monster)
                TableColumn("Kategori") { r in Text(r.kategori ?? "–") }
            }
            .onDeleteCommand { slett() }
            HStack {
                Text("Lages med «Husk valget» på en transaksjon.").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Slett valgte") { slett() }.disabled(valgte.isEmpty)
            }
            .padding(12)
        }
        .angreBoble()
        .task {
            // Feil vises i stedet for en tom liste som ser ut som «ingen regler».
            do { regler = try await API.shared.hent(RegelListe.self, "regler").regler }
            catch { store.vis(error) }
        }
    }

    /// Fjernes med en gang, med angre-boble; slettes på serveren når angre-tiden er ute (gk-budsjett-26)
    private func slett() {
        let ids = valgte
        valgte = []
        let fjernet = regler.filter { ids.contains($0.id) }
        guard !fjernet.isEmpty else { return }
        regler.removeAll { ids.contains($0.id) }
        store.tilbyAngre(fjernet.count == 1 ? "Regelen er slettet" : "\(fjernet.count) regler er slettet") {
            for r in fjernet {
                do { try await API.shared.kall("regel_slett", ["id": r.id]) }
                catch { regler.append(r); regler.sort { $0.monster < $1.monster }; store.vis(error) }
            }
        } angre: {
            regler.append(contentsOf: fjernet); regler.sort { $0.monster < $1.monster }
        }
        // ⌘Q mens boblen står: slettingen legges i køen på disk (rest fra 2026-12-22-ff-budsjett-1)
        store.vedAvslutning { for r in fjernet { store.skrivNa("regel_slett", ["id": r.id]) } }
    }
}

private struct InnloggingFane: View {
    @EnvironmentObject var store: Store
    @State private var sporLoggUt = false
    var body: some View {
        Form {
            if let e = API.shared.session?.email { LabeledContent("Logget inn som", value: e) }
            if !store.ko.isEmpty { LabeledContent("Endringer som venter på nett", value: "\(store.ko.count)") }
            if store.loggUtNarSendt {
                Label("Logger ut når \(store.ko.count == 1 ? "1 endring" : "\(store.ko.count) endringer") er sendt", systemImage: "clock.arrow.circlepath")
            } else {
                // Valgboks bare når noe venter (skisse 1 A, Tor 21.12.2026, gk-budsjett-01)
                Button("Logg ut", role: .destructive) {
                    if store.ko.isEmpty { store.logout() } else { sporLoggUt = true }
                }
                .confirmationDialog("", isPresented: $sporLoggUt, titleVisibility: .hidden) {
                    Button("Logg ut når de er sendt") { store.loggUtNarKoErSendt() }
                    Button("Logg ut og kast \(store.ko.count == 1 ? "1 endring" : "\(store.ko.count) endringer")", role: .destructive) { store.logout() }
                    Button("Avbryt", role: .cancel) {}
                }
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - Koble til bank (BankID i nettleservindu)

struct MacKobleBank: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    @Environment(\.webAuthenticationSession) private var webAuth
    let forhandsvalgt: String?
    @State private var banker: [Bank] = []
    @State private var sok = ""
    @State private var laster = true
    @State private var kobler: String?
    @State private var feil: String?

    private var filtrert: [Bank] { sok.isEmpty ? banker : banker.filter { $0.navn.localizedCaseInsensitiveContains(sok) } }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Koble til bank").font(.title3.bold())
                Spacer()
                TextField("Søk etter bank", text: $sok).textFieldStyle(.roundedBorder).frame(width: 220)
            }
            .padding(14)
            List(filtrert) { b in
                HStack {
                    Text(b.navn)
                    if b.beta == true { Text("beta").font(.caption).foregroundStyle(.secondary) }
                    Spacer()
                    if kobler == b.navn { ProgressView().controlSize(.small) }
                    Button("Koble") { Task { await koble(b.navn) } }.disabled(kobler != nil)
                }
            }
            .overlay { if laster { ProgressView() } }
            Divider()
            HStack {
                Text("**Bare lesetilgang** – appen kan aldri flytte penger.").font(.caption)
                Spacer()
                Button("Lukk") { dismiss() }.keyboardShortcut(.cancelAction)
            }
            .padding(14)
        }
        .frame(width: 520, height: 520)
        .task {
            do {
                banker = try await API.shared.hent(BankListe.self, "banker").banker
                if let f = forhandsvalgt { await koble(f) }
            } catch { store.vis(error) /* banner med kode, i app_feil (gk-budsjett-25) */ }
            laster = false
        }
    }

    private func koble(_ navn: String) async {
        kobler = navn
        defer { kobler = nil }
        do {
            // Samtykkelengden står i banklista som alt er hentet, så serveren slipper å hente den én gang til
            var f: [String: Any] = ["aspsp": navn]
            if let d = banker.first(where: { $0.navn == navn })?.maks_dager { f["maks_dager"] = d }
            let svar = try await API.shared.hent(KobleSvar.self, "koble", f)
            guard let url = URL(string: svar.url) else { return }
            _ = try await webAuth.authenticate(using: url, callbackURLScheme: "budsjett")
            await store.last()
            dismiss()
        } catch let e as ASWebAuthenticationSessionError where e.code == .canceledLogin {
            await store.last()
        } catch {
            store.vis(error) /* banner med kode, i app_feil (gk-budsjett-25) */
        }
    }
}

struct MacNyKonto: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    @State private var navn = ""
    @State private var type = "brukskonto"
    @State private var saldoTekst = ""
    @State private var renteTekst = ""
    @State private var paBudsjett = true
    @State private var lagrer = false   // sperre mot to trykk / Retur to ganger

    var body: some View {
        VStack(spacing: 0) {
            Form {
                TextField("Navn", text: $navn)
                Picker("Type", selection: $type) {
                    Text("Brukskonto").tag("brukskonto"); Text("Sparekonto").tag("sparekonto")
                    Text("Kredittkort").tag("kredittkort"); Text("Kontanter").tag("kontanter")
                    Text("Lån").tag("lan"); Text("Annet").tag("annet")
                }
                TextField("Saldo nå", text: $saldoTekst)
                if type == "lan" || type == "kredittkort" { TextField("Rente (%)", text: $renteTekst) }
                Toggle("I budsjettet", isOn: $paBudsjett)
            }
            .formStyle(.grouped)
            Divider()
            HStack {
                Spacer()
                Button("Avbryt") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Legg til") { Task { await lagre() } }.keyboardShortcut(.defaultAction)
                    .disabled(navn.trimmingCharacters(in: .whitespaces).isEmpty || lagrer)
            }
            .padding(14)
        }
        .frame(width: 420, height: 340)
        .onChange(of: type) { _, t in paBudsjett = t != "lan" }
    }

    private func lagre() async {
        guard !lagrer else { return }
        lagrer = true
        defer { lagrer = false }
        var b: [String: Any] = ["navn": navn.trimmingCharacters(in: .whitespaces), "type": type, "pa_budsjett": paBudsjett]
        // Ugyldig beløp sier fra i stedet for at kontoen lages uten startsaldo (gk-budsjett-13)
        if !saldoTekst.trimmingCharacters(in: .whitespaces).isEmpty {
            guard let s = tolkBelop(saldoTekst) else { store.ugyldigBelop(saldoTekst); return }
            b["startsaldo"] = s
        }
        if !renteTekst.trimmingCharacters(in: .whitespaces).isEmpty {
            guard let r = tolkRente(renteTekst) else { store.ugyldigRente(renteTekst); return }
            b["rente"] = r
        }
        // Lukker med en gang; sendes i bakgrunnen med klient-id (gk-budsjett-07, -09)
        store.sendNy("konto_lagre", b)
        dismiss()
    }
}
