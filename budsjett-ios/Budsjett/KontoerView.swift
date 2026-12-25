import SwiftUI
import AuthenticationServices

struct KontoerView: View {
    @EnvironmentObject var store: Store
    @State var visKobleBank = false
    @State var visNyKonto = false
    @State var visInnstillinger = false
    @State var visSkjulte = false
    @State var omdop: Konto?
    @State var nyttNavn = ""

    private func sum(_ k: [Konto]) -> Double { k.reduce(0) { $0 + $1.saldo } }
    struct Seksjon: Identifiable { let tittel: String; let kontoer: [Konto]; var id: String { tittel } }
    private var seksjoner: [Seksjon] {
        let alle = store.oversikt?.kontoer ?? []
        return [
            // Alt i budsjettet som ikke er sparing eller kredittkort (også lån), så ingen konto blir borte.
            Seksjon(tittel: "Brukskontoer", kontoer: alle.filter { $0.pa_budsjett && $0.type != "sparekonto" && $0.type != "kredittkort" }),
            Seksjon(tittel: "Sparing", kontoer: alle.filter { $0.pa_budsjett && $0.type == "sparekonto" }),
            Seksjon(tittel: "Kredittkort", kontoer: alle.filter { $0.pa_budsjett && $0.type == "kredittkort" }),
            Seksjon(tittel: "Utenfor budsjettet", kontoer: alle.filter { !$0.pa_budsjett }),
        ].filter { !$0.kontoer.isEmpty }
    }

    var body: some View {
        NavigationStack {
            List {
                if let o = store.oversikt {
                    Section {
                        LabeledContent("Nettoformue") {
                            Text(Fmt.belop(o.kontoer.reduce(0) { $0 + $1.saldo })).monospacedDigit().fixedSize().fontWeight(.semibold)
                        }
                        // Som «Alle transaksjoner» på Mac: samme side som for én konto, uten kontofilter (likhetsregelen, 22.12.2026)
                        NavigationLink { KontoView(konto: nil) } label: { Label("Alle transaksjoner", systemImage: "list.bullet.rectangle") }
                    } footer: {
                        // Sier fra når nettoformuen er uten skjulte kontoer; trykk åpner «Skjulte kontoer»
                        // (Ja i Skisser til valg 13.12.2026, 2026-12-07-gj-b14-07)
                        let n = store.skjulteKontoer.count
                        if n > 0 {
                            Button { visSkjulte = true } label: {
                                Text(n == 1 ? "Uten 1 skjult konto" : "Uten \(n) skjulte kontoer")
                                    .foregroundStyle(Color.secondary)   // .secondary her ble grått på grått
                            }
                            .buttonStyle(.plain)
                            .accessibilityHint("Viser de skjulte kontoene")
                        }
                    }
                }
                ForEach(seksjoner) { seksjon in
                    Section {
                        ForEach(seksjon.kontoer) { k in
                            NavigationLink(value: k) { KontoRad(konto: k) }
                                .swipeActions {
                                    Button { nyttNavn = k.navn; omdop = k } label: { Label("Endre navn", systemImage: "pencil") }.tint(.blue)
                                    Button { Task { await skjul(k) } } label: { Label("Skjul", systemImage: "eye.slash") }.tint(.gray)
                                }
                                .contextMenu {
                                    Button { nyttNavn = k.navn; omdop = k } label: { Label("Endre navn", systemImage: "pencil") }
                                    Button { Task { await skjul(k) } } label: { Label("Skjul kontoen", systemImage: "eye.slash") }
                                }
                        }
                    } header: {
                        HStack { Text(seksjon.tittel); Spacer(); Text(Fmt.belop(sum(seksjon.kontoer))).monospacedDigit().fixedSize() }
                    }
                }
                if (store.oversikt?.kontoer ?? []).isEmpty && !store.laster {
                    ContentUnavailableView {
                        Label("Ingen kontoer ennå", systemImage: "building.columns")
                    } description: {
                        Text("Koble til banken med BankID, eller legg inn en konto for hånd.")
                    } actions: {
                        Button("Koble til bank") { visKobleBank = true }.buttonStyle(.borderedProminent)
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Kontoer")
            .navigationDestination(for: Konto.self) { KontoView(konto: $0) }
            .navigationDestination(isPresented: $visSkjulte) { SkjulteKontoerView() }
            .task { await store.hentSkjulteKontoer() }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { visInnstillinger = true } label: { Image(systemName: "gearshape") }
                        .accessibilityLabel("Innstillinger")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button { visKobleBank = true } label: { Label("Koble til bank", systemImage: "link") }
                        Button { visNyKonto = true } label: { Label("Legg til konto for hånd", systemImage: "square.and.pencil") }
                    } label: { Image(systemName: "plus") }
                        .accessibilityLabel("Legg til konto")
                }
            }
            .refreshable { Task { await store.synk(); await store.hentSkjulteKontoer() } }
            .sheet(isPresented: $visKobleBank) { KobleBankView().feilBannerIArk() }
            .sheet(isPresented: $visNyKonto) { NyKontoView().feilBannerIArk() }
            .sheet(isPresented: $visInnstillinger) { NavigationStack { InnstillingerView() }.feilBannerIArk() }
            .alert("Endre navn", isPresented: Binding(get: { omdop != nil }, set: { if !$0 { omdop = nil } })) {
                TextField("Navn", text: $nyttNavn)
                Button("Avbryt", role: .cancel) {}
                Button("Lagre det nye navnet") { if let k = omdop { Task { await lagre(k, navn: nyttNavn) } } }
            }
        }
    }

    private func lagre(_ k: Konto, navn: String? = nil, lukket: Bool = false) async {
        // Tomt navn lagres ikke (gk-budsjett-13)
        if let navn, navn.trimmingCharacters(in: .whitespaces).isEmpty { return }
        do {
            try await API.shared.kall("konto_lagre", ["id": k.id, "navn": navn ?? k.navn, "type": k.type,
                                                      "pa_budsjett": k.pa_budsjett, "lukket": lukket])
            await store.last()
        } catch { store.vis(error) }
    }
    // Skjuler med en gang og gir angre-boble (designvalg punkt 20, Tor 12.12.2026)
    private func skjul(_ k: Konto) async { await store.skjulKonto(k) }
}

struct KontoRad: View {
    @Environment(\.dynamicTypeSize) private var skrift
    let konto: Konto
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: konto.ikon)
                .foregroundStyle(.tint)
                .frame(width: 28)
            let belop = Text(Fmt.belop(konto.saldo)).monospacedDigit().fixedSize()
                .foregroundStyle(konto.saldo < 0 ? Color.orange : Color.primary)
            VStack(alignment: .leading, spacing: 2) {
                Text(konto.navn)
                Text(konto.bank ?? konto.typeNavn)
                    .font(.caption).foregroundStyle(.secondary)
                if skrift.isAccessibilitySize { belop }   // ved siden av ble navnet delt bokstav for bokstav
            }
            Spacer()
            if !skrift.isAccessibilitySize { belop }
        }
    }
}

/// Transaksjonene på én konto, eller på alle kontoene når `konto` er nil (som MacTransaksjoner).
struct KontoView: View {
    @EnvironmentObject var store: Store
    let konto: Konto?
    @State var transaksjoner: [Transaksjon] = []
    @State var sok = ""
    @State var redigerer: Transaksjon?
    @State var ny = false
    @State var visAvstem = false
    @State var avstemTekst = ""
    @State var godkjent = 0
    @State var omdop = false
    @State var nyttNavn = ""
    /// Siste side var full, så det kan finnes eldre transaksjoner
    @State var harFlere = false
    @State var henterFlere = false
    private static let side = 300

    private var levende: Konto? { konto.map { k in store.oversikt?.kontoer.first { $0.id == k.id } ?? k } }

    var body: some View {
        List {
            if let l = levende { saldo(l) }
            Section {
                ForEach(transaksjoner.filter { !store.slettet.contains($0.id) }) { t in
                    HStack(spacing: 4) {
                        Button { redigerer = t } label: { TransaksjonRad(t: t, visKonto: konto == nil) }
                            .buttonStyle(.plain)
                        // Synlig knapp – sveip alene er usynlig (Tor 11.12.2026)
                        if !t.godkjent {
                            Button { godkjennMedAngre(t) } label: {
                                Image(systemName: "checkmark.circle").font(.title3)
                                    .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
                            }
                            .buttonStyle(.borderless)
                            .accessibilityLabel("Godkjenn \(t.tittel)")
                        }
                    }
                        .swipeActions(edge: .leading, allowsFullSwipe: true) {
                            if !t.godkjent {
                                Button { godkjennMedAngre(t) } label: {
                                    Label("Godkjenn", systemImage: "checkmark")
                                }.tint(.green)
                            }
                        }
                        // Ikke full sveip: sletting krever et trykk på «Slett», så et for langt sveip ikke sletter.
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            if t.kilde != "bank" {
                                // Slettes med en gang, med angre-boble nederst (designgjennomgangen 20.12.2026)
                                Button(role: .destructive) { store.slettMedAngre([t.id]) } label: {
                                    Label("Slett", systemImage: "trash")
                                }
                            }
                        }
                        // Henter eldre transaksjoner når den siste raden vises (før stoppet lista stille på 300).
                        .onAppear { if t.id == transaksjoner.last?.id && harFlere { Task { await hentFlere() } } }
                }
                if henterFlere { HStack { Spacer(); ProgressView(); Spacer() } }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle(levende.map { Fmt.kortTittel($0.navn) ? $0.navn : "Konto" } ?? "Alle transaksjoner")
        .searchable(text: $sok, prompt: "Søk i transaksjoner")
        .task(id: sok) {
            if !sok.isEmpty { try? await Task.sleep(for: .milliseconds(300)) }
            await last()
        }
        .refreshable { Task { await store.synk(); await last() } }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { ny = true } label: { Image(systemName: "plus") }.accessibilityLabel("Ny transaksjon")
            }
            // Gi nytt navn og Skjul som synlige valg, ikke bare sveip på lista (gk-budsjett-20)
            if let l = levende { ToolbarItem(placement: .topBarTrailing) { kontoMeny(l) } }
        }
        .alert("Endre navn", isPresented: $omdop) {
            TextField("Navn", text: $nyttNavn)
            Button("Avbryt", role: .cancel) {}
            Button("Lagre det nye navnet") { if let k = levende { Task { await store.endreKonto(k, navn: nyttNavn) } } }
        }
        // Lista hentes når lagringen er ferdig (transaksjonerEndret under), ikke også når arket lukkes (yt-budsjett-3)
        .sheet(item: $redigerer, onDismiss: { Task { await store.last() } }) { t in
            TransaksjonEditor(eksisterende: t, kontoId: t.konto_id).feilBannerIArk()
        }
        .sheet(isPresented: $ny, onDismiss: { Task { await store.last() } }) {
            TransaksjonEditor(eksisterende: nil, kontoId: nyKontoId).feilBannerIArk()
        }
        .alert("Avstem saldo", isPresented: $visAvstem) {
            TextField("Saldo", text: $avstemTekst).keyboardType(.numbersAndPunctuation)
            Button("Avbryt", role: .cancel) {}
            Button("Avstem og juster saldoen") { Task { await avstem() } }
        } message: {
            Text("Skriv saldoen slik den står i banken. Er det et avvik, legges det inn en justering.")
        }
        .sensoryFeedback(.success, trigger: godkjent)
        // Autolagringen i transaksjonen kan bli ferdig etter at arket er lukket: hent lista på nytt da
        .onChange(of: store.transaksjonerEndret) { Task { await last() } }
    }

    /// Kontoen en ny transaksjon starter på (alle kontoer: den første i budsjettet, som på Mac)
    private var nyKontoId: String { konto?.id ?? store.budsjettKontoer.first?.id ?? store.oversikt?.kontoer.first?.id ?? "" }

    @ViewBuilder private func saldo(_ levende: Konto) -> some View {
        Section {
            if !Fmt.kortTittel(levende.navn) { Text(levende.navn).font(.headline) }
            LabeledContent("Saldo i appen") {
                Text(Fmt.belop(levende.saldo, presis: true)).monospacedDigit().fixedSize()
            }
            if let b = levende.saldo_bank {
                LabeledContent("Saldo i banken") {
                    Text(Fmt.belop(b, presis: true)).monospacedDigit().fixedSize()
                        .foregroundStyle(abs(b - levende.saldo) > 0.5 ? Color.orange : Color.secondary)
                }
                if let t = Fmt.tidspunkt(levende.saldo_tid) {
                    Text("Hentet \(t)").font(.caption).foregroundStyle(.secondary)
                }
            }
            Button("Avstem saldo") {
                avstemTekst = String(format: "%.2f", levende.saldo_bank ?? levende.saldo).replacingOccurrences(of: ".", with: ",")
                visAvstem = true
            }
        }
    }

    /// Navn, type, «I budsjettet» og Skjul – det samme som i Kontoer-fanen på Mac (likhetsregelen, 22.12.2026)
    private func kontoMeny(_ k: Konto) -> some View {
        Menu {
            Button { nyttNavn = k.navn; omdop = true } label: { Label("Endre navn", systemImage: "pencil") }
            Picker(selection: Binding(get: { k.type }, set: { ny in Task { await store.endreKonto(k, type: ny) } })) {
                ForEach(Konto.typer, id: \.self) { Text(Konto.typeNavn($0)).tag($0) }
            } label: { Label("Type", systemImage: k.ikon) }
            .pickerStyle(.menu)
            Toggle("I budsjettet", isOn: Binding(get: { k.pa_budsjett }, set: { ny in Task { await store.endreKonto(k, paBudsjett: ny) } }))
            Button { Task { await store.skjulKonto(k) } } label: { Label("Skjul kontoen", systemImage: "eye.slash") }
        } label: { Image(systemName: "ellipsis.circle") }
        .accessibilityLabel("Flere valg")
    }

    private func filter(offset: Int) -> [String: Any] {
        var f: [String: Any] = ["limit": Self.side, "offset": offset]
        if let konto { f["konto_id"] = konto.id }
        if !sok.isEmpty { f["sok"] = sok }
        return f
    }

    private func last() async {
        // Henter like mange som vises nå, så lista ikke krymper etter en endring. Feilet hentingen, beholdes forrige liste.
        let antall = min(1000, max(Self.side, transaksjoner.count))
        var f = filter(offset: 0); f["limit"] = antall
        guard let l = await store.transaksjoner(f) else { return }
        transaksjoner = l
        harFlere = l.count >= antall
    }

    private func hentFlere() async {
        guard !henterFlere else { return }
        henterFlere = true
        defer { henterFlere = false }
        guard let l = await store.transaksjoner(filter(offset: transaksjoner.count)) else { return }
        let ider = Set(transaksjoner.map(\.id))
        let nye = l.filter { !ider.contains($0.id) }
        transaksjoner += nye
        harFlere = l.count >= Self.side && !nye.isEmpty
    }

    /// Godkjenner med en gang på skjermen, med angre-boble; sendes når tiden er ute (gk-budsjett-27, -32).
    private func godkjennMedAngre(_ t: Transaksjon) {
        if let i = transaksjoner.firstIndex(where: { $0.id == t.id }) { withAnimation(Bevegelse.snappy) { transaksjoner[i].godkjent = true } }
        godkjent += 1
        store.tilbyAngre("Godkjent") {
            await store.godkjenn([t.id])
            if store.ko.isEmpty { await store.last() }
        } angre: {
            if let i = transaksjoner.firstIndex(where: { $0.id == t.id }) { withAnimation(Bevegelse.snappy) { transaksjoner[i].godkjent = false } }
        }
    }

    private func avstem() async {
        guard let konto else { return }
        guard let v = tolkBelop(avstemTekst) else { store.ugyldigBelop(avstemTekst); return }
        do {
            try await API.shared.kall("avstem", ["konto_id": konto.id, "saldo": v])
            await store.last(); await last()
        } catch { store.vis(error) }
    }
}

struct TransaksjonRad: View {
    @Environment(\.dynamicTypeSize) private var skrift
    let t: Transaksjon
    let visKonto: Bool
    var body: some View {
        NavnOgBelop {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    if !t.godkjent {
                        Circle().fill(.tint).frame(width: 8, height: 8).accessibilityLabel("Ikke godkjent")
                    }
                    Text(t.tittel)
                }
                HStack(spacing: 4) {
                    if t.erForslag {
                        Image(systemName: "sparkles").font(.caption).foregroundStyle(.tint)
                            .accessibilityLabel("Forslag")
                    }
                    Text(t.kategoriTekst + (t.erForslag && t.detalj != nil && t.detalj != t.kategori ? " · \(t.detalj!)" : ""))
                        .font(.subheadline)
                        .foregroundStyle(t.trengerKategori ? Color.orange : Color.secondary)
                }
                if visKonto, let k = t.konto {
                    Text(k).font(.caption).foregroundStyle(.tertiary)
                }
            }
        } belop: {
            VStack(alignment: skrift.isAccessibilitySize ? .leading : .trailing, spacing: 3) {
                Text(Fmt.belop(t.belop, presis: true))
                    .monospacedDigit()
                    .foregroundStyle(t.belop > 0 ? Color.green : Color.primary)
                Text(Fmt.kortDato(t.dato)).font(.caption).foregroundStyle(.secondary)
            }
        }
        .contentShape(Rectangle())
    }
}

// MARK: - Bank

struct KobleBankView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    @Environment(\.webAuthenticationSession) var webAuth
    @State var banker: [Bank] = []
    @State var sok = ""
    @State var laster = true
    @State var kobler: String?
    @State var feil: String?
    var forhandsvalgt: String? = nil

    private var treff: [Bank] {
        let f = sok.trimmingCharacters(in: .whitespaces)
        let liste = f.isEmpty ? banker : banker.filter { $0.navn.localizedCaseInsensitiveContains(f) }
        let forst = ["Nordea", "Bank Norwegian", "SAS", "Coop", "SpareBank 1", "DNB", "Kredittbanken", "American Express"]
        return liste.sorted { a, b in
            let ia = forst.firstIndex { a.navn.localizedCaseInsensitiveContains($0) } ?? 99
            let ib = forst.firstIndex { b.navn.localizedCaseInsensitiveContains($0) } ?? 99
            return ia == ib ? a.navn < b.navn : ia < ib
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(treff) { b in
                        Button { Task { await koble(b.navn) } } label: {
                            HStack {
                                AsyncImage(url: b.logo.flatMap(URL.init(string:))) { img in
                                    img.resizable().scaledToFit()
                                } placeholder: { Image(systemName: "building.columns").foregroundStyle(.secondary) }
                                .frame(width: 32, height: 32)
                                VStack(alignment: .leading) {
                                    Text(b.navn).foregroundStyle(.primary)
                                    if let d = b.maks_dager { Text("Samtykke i opptil \(d) dager").font(.caption).foregroundStyle(.secondary) }
                                }
                                Spacer()
                                if kobler == b.navn { ProgressView() }
                            }
                        }
                        .disabled(kobler != nil)
                    }
                } footer: {
                    // Kort, ikke grå tekstvegg (Tor 21.12.2026, gk-budsjett-31)
                    Text("**Bare lesetilgang** – appen kan aldri flytte penger.")
                }
            }
            .overlay { if laster { ProgressView() } }
            .searchable(text: $sok, prompt: "Søk etter bank")
            .navigationTitle("Koble til bank")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Avbryt") { dismiss() } } }
            .task {
                do {
                    banker = try await API.shared.hent(BankListe.self, "banker").banker
                    if let f = forhandsvalgt { await koble(f) }
                } catch { store.vis(error) /* banner med kode, i app_feil (gk-budsjett-25) */ }
                laster = false
            }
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

struct NyKontoView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    @State var navn = ""
    @State var type = "brukskonto"
    @State var saldoTekst = ""
    @State var paBudsjett = true
    @State var renteTekst = ""
    @State private var lagrer = false   // sperre mot to trykk på Lagre (ga to kontoer med hver sin startsaldo)

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Navn, f.eks. Forbrukslån Norwegian", text: $navn)
                    Picker("Type", selection: $type) {
                        Text("Brukskonto").tag("brukskonto")
                        Text("Sparekonto").tag("sparekonto")
                        Text("Kredittkort").tag("kredittkort")
                        Text("Kontanter").tag("kontanter")
                        Text("Lån").tag("lan")
                        Text("Annet").tag("annet")
                    }
                    .onChange(of: type) { _, ny in paBudsjett = ny != "lan" }
                }
                Section {
                    TextField(type == "lan" || type == "kredittkort" ? "Saldo (gjeld skrives med minus)" : "Saldo i dag", text: $saldoTekst)
                        .keyboardType(.numbersAndPunctuation)
                    if type == "lan" || type == "kredittkort" {
                        TextField("Effektiv rente i %", text: $renteTekst).keyboardType(.decimalPad)
                    }
                } footer: {
                    Text("Et lån på 30 000 kr skrives som -30000.")
                }
                Section {
                    Toggle("Med i budsjettet", isOn: $paBudsjett)
                } footer: {
                    Text("Lån og investeringer følges vanligvis utenfor budsjettet. Nedbetalingen budsjetterer du i en egen kategori.")
                }
            }
            .navigationTitle("Ny konto")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Avbryt") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Legg til") { Task { await lagre() } }.disabled(navn.trimmingCharacters(in: .whitespaces).isEmpty || lagrer)
                }
            }
            .interactiveDismissDisabled(!(navn + saldoTekst + renteTekst).isEmpty)
        }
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
