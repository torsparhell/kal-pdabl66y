import Felles
import SwiftUI
import AppKit

/// Meny for å sette kategori på én eller flere transaksjoner, gruppert som i budsjettet.
struct KategoriMeny: View {
    @EnvironmentObject var store: Store
    let tittel: String
    let velg: (String?) -> Void

    var body: some View {
        Menu(tittel) {
            if let inn = store.inntektKategori {
                Button("Inntekt – klar til fordeling") { velg(inn.id) }
                Divider()
            }
            ForEach(store.valgbareGrupper) { g in
                Section(g.gruppe.navn) {
                    ForEach(g.kategorier) { k in Button(k.navn) { velg(k.id) } }
                }
            }
            Divider()
            Button("Uten kategori") { velg(nil) }
        }
    }
}

// MARK: - Transaksjoner (alle eller én konto)

struct MacTransaksjoner: View {
    @EnvironmentObject var store: Store
    let kontoId: String?
    @State private var transaksjoner: [Transaksjon] = []
    @State private var valgte = Set<String>()
    @State private var sok = ""
    @State private var bareManed = true
    @State private var laster = false
    /// Utvalget lista viser (konto, måned og søk) – nytt utvalg fylles med det lagrede med en gang
    @State private var vist: String?
    @State private var redigerer: Transaksjon?
    @State private var ny = false
    @State private var avstem = false
    @State private var avstemTekst = ""
    @State private var sortering = [KeyPathComparator(\Transaksjon.dato, order: .reverse)]

    private var konto: Konto? { store.oversikt?.kontoer.first { $0.id == kontoId } }
    /// Lista slik den vises (uten slettede, sortert). Regnes ut bare når transaksjonene, sorteringen eller det slettede
    /// endres – før ble alt filtrert og sortert ved hver tegning, altså ved hvert klikk og hver piltast (yt-budsjett-2).
    @State private var sortert: [Transaksjon] = []
    private func sorter() { sortert = transaksjoner.filter { !store.slettet.contains($0.id) }.sorted(using: sortering) }

    var body: some View {
        VStack(spacing: 0) {
            if let k = konto { kontoTopp(k) }
            Table(sortert, selection: $valgte, sortOrder: $sortering) {
                TableColumn("") { t in statusIkon(t) }.width(22)
                TableColumn("Dato", value: \.dato) { t in Text(Fmt.kortDato(t.dato)).monospacedDigit() }
                    .width(min: 90, ideal: 100)
                TableColumn("Konto") { t in Text(t.konto ?? "").foregroundStyle(.secondary) }
                    .width(min: 90, ideal: 140)
                TableColumn("Mottaker") { t in
                    Text(t.tittel).help(t.tekst ?? t.tittel)
                }
                .width(min: 160, ideal: 260)
                TableColumn("Kategori") { t in
                    KategoriCelle(store: store, t: t) { id in settLokalt([t.id], id) }
                }
                .width(min: 140, ideal: 200)
                TableColumn("Notat") { t in Text(t.notat ?? t.detalj ?? "").foregroundStyle(.secondary) }
                    .width(min: 80, ideal: 160)
                TableColumn("Beløp", value: \.belop) { t in
                    Text(Fmt.belop(t.belop, presis: true)).monospacedDigit()
                        .foregroundStyle(t.belop > 0 ? Color.green : Color.primary)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
                .width(min: 90, ideal: 120)
            }
            .tableStyle(.inset(alternatesRowBackgrounds: true))
            .contextMenu(forSelectionType: String.self) { ids in
                radMeny(Array(ids))
            } primaryAction: { ids in
                if let id = ids.first, let t = transaksjoner.first(where: { $0.id == id }) { redigerer = t }
            }
            // Slettes med en gang, med angre-boble nederst (designgjennomgangen 20.12.2026)
            .onDeleteCommand { slett(Array(valgte)) }
            .overlay {
                if laster && transaksjoner.isEmpty { ProgressView() }
                else if !laster && transaksjoner.isEmpty {
                    ContentUnavailableView(sok.isEmpty ? "Ingen transaksjoner" : "Ingen treff", systemImage: "list.bullet.rectangle")
                }
            }
        }
        .navigationTitle(konto?.navn ?? "Alle transaksjoner")
        .navigationSubtitle(bareManed ? Fmt.manedNavn(store.maned) : "Alle måneder")
        .searchable(text: $sok, prompt: "Søk i mottaker, tekst og notat")
        .toolbar {
            if bareManed { MacManedVelger(store: store) }
            ToolbarItemGroup(placement: .primaryAction) {
                Toggle(isOn: $bareManed) { Label("Bare valgt måned", systemImage: "calendar") }
                    .help("Vis bare valgt måned")
                Button { Task { await godkjenn(Array(valgte)) } } label: { Label("Godkjenn", systemImage: "checkmark.circle") }
                    .help("Godkjenn valgte (⌘↩)")
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(valgte.isEmpty)
                Button { ny = true } label: { Label("Ny transaksjon", systemImage: "plus") }
                    .help("Ny transaksjon (⌘N)")
                SynkKnapp()
            }
        }
        .task(id: "\(kontoId ?? "")|\(bareManed)|\(store.manedIso)|\(sok)") {
            if !sok.isEmpty { try? await Task.sleep(for: .milliseconds(300)) }
            await last()
        }
        .onChange(of: store.oversikt?.ikke_godkjent) { _, _ in Task { await last() } }
        .onChange(of: sortering) { sorter() }
        .onChange(of: store.slettet) { sorter() }
        // Lista hentes når lagringen er ferdig (transaksjonerEndret under), ikke også når arket lukkes (yt-budsjett-6)
        .sheet(item: $redigerer) { t in MacTransaksjonEditor(eksisterende: t, kontoId: kontoId).feilBannerIArk() }
        .sheet(isPresented: $ny) { MacTransaksjonEditor(eksisterende: nil, kontoId: kontoId).feilBannerIArk() }
        .alert("Avstem saldo", isPresented: $avstem) {
            TextField("Saldo i banken", text: $avstemTekst)
            Button("Avbryt", role: .cancel) {}
            Button("Avstem og juster saldoen") { Task { await avstemNa() } }
        } message: { Text("Skriv saldoen banken viser nå. Er det et avvik, legges det inn en justering.") }
        // Autolagringen i transaksjonen kan bli ferdig etter at arket er lukket: hent lista på nytt da
        .onChange(of: store.transaksjonerEndret) { Task { await last() } }
        .paKommando { k in if k == .nyTransaksjon { ny = true } }
    }

    private func kontoTopp(_ k: Konto) -> some View {
        HStack(spacing: 24) {
            VStack(alignment: .leading) {
                Text("Saldo").font(.caption).foregroundStyle(.secondary)
                Text(Fmt.belop(k.saldo, presis: true)).font(.title3.bold()).monospacedDigit()
            }
            if let b = k.saldo_bank {
                VStack(alignment: .leading) {
                    Text("I banken").font(.caption).foregroundStyle(.secondary)
                    Text(Fmt.belop(b, presis: true)).font(.title3).monospacedDigit()
                        .foregroundStyle(abs(b - k.saldo) > 0.5 ? Color.orange : Color.primary)
                }
            }
            VStack(alignment: .leading) {
                Text(k.typeNavn).font(.caption).foregroundStyle(.secondary)
                Text(k.pa_budsjett ? "I budsjettet" : "Utenfor budsjettet").font(.callout)
            }
            if let t = Fmt.tidspunkt(k.saldo_tid) {
                Text("Oppdatert \(t)").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            // Med øre, som på iPhone – hele kroner ga en justering på opptil 50 øre
            Button("Avstem saldo") { avstemTekst = String(format: "%.2f", k.saldo_bank ?? k.saldo).replacingOccurrences(of: ".", with: ","); avstem = true }
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .background(.bar)
    }

    @ViewBuilder
    private func statusIkon(_ t: Transaksjon) -> some View {
        if t.erForslag {
            Image(systemName: "sparkles").foregroundStyle(.purple).help("Forslag – ikke godkjent")
        } else if t.trengerKategori {
            Image(systemName: "questionmark.circle").foregroundStyle(.orange).help("Trenger kategori")
        } else if !t.godkjent {
            Image(systemName: "circle").foregroundStyle(.secondary).help("Ikke godkjent")
        } else {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green.opacity(0.7))
        }
    }

    @ViewBuilder
    private func radMeny(_ ids: [String]) -> some View {
        if !ids.isEmpty {
            Button("Godkjenn") { Task { await godkjenn(ids) } }
            KategoriMeny(tittel: "Sett kategori") { id in
                // Radene oppdateres på stedet; lista hentes én gang når tallet til gjennomgang endres (før to ganger, yt-budsjett-2)
                Task {
                    // Sa serveren nei, hentes lista i stedet for å vise en kategori som ikke er lagret (kontroll 2026-12-22-ko-budsjett-5)
                    guard await store.settKategori(ids, id) else { await last(); return }
                    await store.godkjenn(ids); settLokalt(ids, id); await store.last()
                }
            }
            if ids.count == 1, let t = transaksjoner.first(where: { $0.id == ids[0] }) {
                Button("Rediger") { redigerer = t }
                if let m = t.motpart, !m.isEmpty {
                    Button("Kopier mottaker") {
                        NSPasteboard.general.clearContents(); NSPasteboard.general.setString(m, forType: .string)
                    }
                }
            }
            if !kanSlettes(ids).isEmpty {
                Divider()
                Button("Slett", role: .destructive) { slett(ids) }
            }
        }
    }

    /// Kjøp fra banken kan ikke slettes (serveren avviser det), som på iPhone
    private func kanSlettes(_ ids: [String]) -> [String] {
        transaksjoner.filter { ids.contains($0.id) && $0.kilde != "bank" }.map(\.id)
    }

    private func slett(_ alle: [String]) {
        let ids = kanSlettes(alle)
        guard !ids.isEmpty else { NSSound.beep(); return }
        valgte.subtract(ids)
        store.slettMedAngre(ids)
    }

    /// Viser den nye kategorien på radene med en gang, slik serveren lagrer den (godkjent, uten overføring).
    private func settLokalt(_ ids: [String], _ kategori: String?) {
        let navn = store.kategoriNavn(kategori)
        for i in transaksjoner.indices where ids.contains(transaksjoner[i].id) {
            transaksjoner[i].godkjent = true
            // Serveren lar delingen stå, så raden skal ikke vise en kategori den ikke fikk (kontroll 2026-12-22-ko-budsjett-13)
            if !(transaksjoner[i].deler ?? []).isEmpty { continue }
            transaksjoner[i].kategori_id = kategori
            transaksjoner[i].kategori = navn
            transaksjoner[i].overforing_konto_id = nil
            transaksjoner[i].overforing_konto = nil
        }
        sorter()
    }

    /// Godkjenning med angre-boble (gk-budsjett-27): sendes når angre-tiden er ute
    private func godkjenn(_ ids: [String]) async {
        guard !ids.isEmpty else { return }
        store.tilbyAngre(ids.count == 1 ? "Godkjent" : "\(ids.count) godkjent") {
            guard await store.godkjenn(ids) else { await last(); return }
            for i in transaksjoner.indices where ids.contains(transaksjoner[i].id) { transaksjoner[i].godkjent = true }
            sorter()
            await store.last()
        }
        store.vedAvslutning { store.skrivNa("godkjenn", ["ids": ids]) }
    }

    func last() async {
        laster = true
        defer { laster = false }
        // Side for side (1000 om gangen), så eldre transaksjoner ikke mangler stille når alle måneder vises.
        var f: [String: Any] = ["limit": 1000]
        if let kontoId { f["konto_id"] = kontoId }
        if bareManed { f["maned"] = store.manedIso }
        if !sok.isEmpty { f["sok"] = sok }
        let utvalg = "\(kontoId ?? "")|\(bareManed ? store.manedIso : "")|\(sok)"
        if vist != utvalg {
            vist = utvalg
            var lokalt = f
            lokalt["offset"] = 0
            transaksjoner = API.shared.lagredeTransaksjoner(lokalt) ?? []
            sorter()
        }
        var alle: [Transaksjon] = []
        var offset = 0
        while true {
            f["offset"] = offset
            // Feilet hentingen, beholdes forrige liste (feilen vises).
            guard let side = await store.transaksjoner(f) else { return }
            alle += side
            if side.count < 1000 { break }
            offset += 1000
        }
        transaksjoner = alle
        sorter()
        let finnes = Set(alle.map(\.id))
        valgte = valgte.filter { finnes.contains($0) }
    }

    private func avstemNa() async {
        guard let k = konto, let v = tolkBelop(avstemTekst) else { return }
        do {
            try await API.shared.kall("avstem", ["konto_id": k.id, "saldo": v])
            await last(); await store.last()
        } catch { store.vis(error) }
    }
}

/// Kategori-cellen i tabellen: viser kategorien (eller overføringen) og lar deg bytte med en meny.
struct KategoriCelle: View {
    @ObservedObject var store: Store   // tabellcelle: gis inn, som i FordeltCelle
    let t: Transaksjon
    /// Kalles med den nye kategorien når den er lagret, så raden kan oppdateres på stedet
    let ferdig: (String) -> Void

    var body: some View {
        if t.overforing_konto_id != nil || !(t.deler ?? []).isEmpty || t.kilde == "startsaldo" {
            Text(t.kategoriTekst).foregroundStyle(t.trengerKategori ? Color.orange : Color.secondary)
        } else {
            Menu {
                if let a = t.forslag?.alternativer, !a.isEmpty {
                    Section("Forslag") { ForEach(a) { alt in Button(alt.navn) { sett(alt.id) } } }
                }
                ForEach(store.valgbareGrupper) { g in
                    Section(g.gruppe.navn) { ForEach(g.kategorier) { k in Button(k.navn) { sett(k.id) } } }
                }
                if let inn = store.inntektKategori { Divider(); Button("Inntekt – klar til fordeling") { sett(inn.id) } }
            } label: {
                Text(t.kategoriTekst)
                    .foregroundStyle(t.trengerKategori ? Color.orange : (t.erForslag ? Color.purple : Color.primary))
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
        }
    }

    private func sett(_ id: String) {
        Task {
            guard await store.settKategori([t.id], id) else { return }   // banneret viser feilen, raden står som før
            ferdig(id); await store.last()
        }
    }
}

// MARK: - Til gjennomgang

struct MacGjennomgang: View {
    @EnvironmentObject var store: Store
    @State private var liste: [Transaksjon] = []
    @State private var laster = true
    @State private var valgte = Set<String>()
    @State private var husk = false
    @State private var redigerer: Transaksjon?
    @State private var nyKategoriFor: Transaksjon?
    @State private var nyttNavn = ""
    /// Gruppene står der de sto første gang, så lista ikke hopper når antallet endres (Tor 24.12.2026)
    @State private var rekkefolge: [String] = []
    @State private var venter: [Transaksjon] = []

    struct Gruppering: Identifiable {
        var id: String
        var kategori: String
        var kategoriId: String?
        var detalj: String?
        var transaksjoner: [Transaksjon]
        var sum: Double { transaksjoner.reduce(0) { $0 + $1.belop } }
    }

    private var grupper: [Gruppering] {
        // Godtatte skjules med en gang; angre-boblen kan hente dem tilbake (gk-budsjett-33)
        let d = Dictionary(grouping: liste.filter { !store.godtatt.contains($0.id) && !store.slettet.contains($0.id) }) { t in "\(t.kategori_id ?? "-")|\(t.detalj ?? "")" }
        return d.map { key, v in
            Gruppering(id: key, kategori: v.first?.kategori ?? "Trenger kategori", kategoriId: v.first?.kategori_id,
                       detalj: v.first?.detalj, transaksjoner: v.sorted { $0.dato > $1.dato })
        }
        .sorted { a, b in
            let pa = rekkefolge.firstIndex(of: a.id) ?? Int.max, pb = rekkefolge.firstIndex(of: b.id) ?? Int.max
            if pa != pb { return pa < pb }
            if (a.kategoriId == nil) != (b.kategoriId == nil) { return a.kategoriId == nil }
            return a.transaksjoner.count > b.transaksjoner.count
        }
    }

    var body: some View {
        List(selection: $valgte) {
            ForEach(grupper) { g in
                Section {
                    ForEach(g.transaksjoner) { t in rad(t).tag(t.id) }
                } header: {
                    HStack {
                        Text(g.kategori).font(.headline)
                        if let d = g.detalj, !d.isEmpty, d != g.kategori { Text("· \(d)").foregroundStyle(.secondary) }
                        Text("\(g.transaksjoner.count) stk · \(Fmt.belop(g.sum))").foregroundStyle(.secondary).monospacedDigit()
                        Spacer()
                        if g.kategoriId != nil {
                            Button("Godta alle") { Task { await godkjenn(g.transaksjoner.map(\.id)) } }
                                .buttonStyle(.borderless)
                        }
                    }
                }
            }
            if !venter.isEmpty {
                Section {
                    ForEach(venter) { v in
                        DisclosureGroup {
                            ForEach((v.deler ?? []).sorted { abs($0.belop) > abs($1.belop) }, id: \.id) { d in
                                HStack {
                                    Text(store.kategorier.first { $0.id == d.kategori_id }?.navn ?? "Uten kategori")
                                    Text("\(Int((abs(d.belop) / max(abs(v.belop), 0.01) * 100).rounded())) %").foregroundStyle(.secondary)
                                    Spacer()
                                    Text(Fmt.belop(d.belop, presis: true)).monospacedDigit()
                                }
                            }
                            Text("Antatt ut fra tidligere fakturaer. **Send lista i chatten når den kommer.**")
                                .font(.caption).foregroundStyle(.secondary)
                        } label: {
                            HStack {
                                Image(systemName: "clock").foregroundStyle(.orange)
                                Text("\(v.tittel.localizedCaseInsensitiveContains("avida") ? "Kredittkort Elisabeth" : v.tittel) · \(Fmt.kortDato(v.dato))")
                                Spacer()
                                Text(Fmt.belop(v.belop, presis: true)).monospacedDigit()
                            }
                        }
                    }
                } header: { Text("Venter på faktura").font(.headline) }
            }
        }
        .listStyle(.inset)
        .contextMenu(forSelectionType: String.self) { ids in
            if !ids.isEmpty {
                Button("Godta") { Task { await godkjenn(Array(ids)) } }
                KategoriMeny(tittel: "Sett kategori og godta") { id in Task { await sett(Array(ids), id) } }
            }
        } primaryAction: { ids in
            if let id = ids.first, let t = liste.first(where: { $0.id == id }) { redigerer = t }
        }
        .overlay {
            if laster && liste.isEmpty { ProgressView() }
            else if liste.isEmpty && venter.isEmpty {
                ContentUnavailableView("Alt er gjennomgått", systemImage: "checkmark.circle",
                                       description: Text("Nye transaksjoner fra banken dukker opp her med forslag til kategori."))
            }
        }
        .navigationTitle("Til gjennomgang")
        .navigationSubtitle("\(liste.count) transaksjoner")
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Toggle(isOn: $husk) { Label("Husk valget", systemImage: "wand.and.rays") }
                    .help("På: kategorien du velger, blir en fast regel for samme mottaker, og nye kjøp der får den automatisk.\nAv: valget gjelder bare transaksjonen du endrer. Neste gang foreslår Budsjett kategorien du brukte sist.")
                Button { Task { await godkjenn(Array(valgte)) } } label: { Label("Godta valgte", systemImage: "checkmark.circle") }
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(valgte.isEmpty)
                SynkKnapp()
            }
        }
        .task { await last() }
        .onChange(of: store.oversikt?.ikke_godkjent) { _, _ in Task { await last() } }
        .onChange(of: store.transaksjonerEndret) { Task { await last() } }
        .sheet(item: $redigerer, onDismiss: { Task { await last() } }) { t in MacTransaksjonEditor(eksisterende: t, kontoId: nil).feilBannerIArk() }
        .alert("Ny kategori", isPresented: Binding(get: { nyKategoriFor != nil }, set: { if !$0 { nyKategoriFor = nil } })) {
            TextField("Navn", text: $nyttNavn)
            // Transaksjonen og navnet hentes før alerten lukkes og nullstiller nyKategoriFor (gk-budsjett-15)
            Button("Lag i Variable kostnader") { if let t = nyKategoriFor { let n = nyttNavn; Task { await lagNy(t, n, "Variable kostnader") } } }
                .disabled(nyttNavn.count > maksKategorinavn)
            Button("Lag i Faste kostnader") { if let t = nyKategoriFor { let n = nyttNavn; Task { await lagNy(t, n, "Faste kostnader") } } }
                .disabled(nyttNavn.count > maksKategorinavn)
            Button("Avbryt", role: .cancel) {}
        } message: { Text("Transaksjonen flyttes dit. Høyst \(maksKategorinavn) tegn i navnet.") }
    }

    private func rad(_ t: Transaksjon) -> some View {
        HStack(spacing: 10) {
            Image(systemName: t.erForslag ? "sparkles" : "questionmark.circle")
                .foregroundStyle(t.erForslag ? Color.purple : Color.orange)
            VStack(alignment: .leading, spacing: 1) {
                Text(t.tittel)
                Text("\(Fmt.kortDato(t.dato)) · \(t.konto ?? "")").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Text(Fmt.belop(t.belop, presis: true)).monospacedDigit()
                .foregroundStyle(t.belop > 0 ? Color.green : Color.primary)
                .frame(width: 110, alignment: .trailing)
            if t.kategori_id != nil {
                Button("Godta") { Task { await godkjenn([t.id]) } }
            }
            if !(t.deler ?? []).isEmpty {
                // Oppdelt: kategoriene settes på delene i skjemaet
                Button("Rediger") { redigerer = t }
            } else {
            Menu("Endre") {
                if let a = t.forslag?.alternativer, !a.isEmpty {
                    Section("Andre forslag") { ForEach(a) { alt in Button(alt.navn) { Task { await sett([t.id], alt.id, motpart: t.motpart) } } } }
                }
                if let ny = t.forslag?.ny_kategori, !ny.isEmpty {
                    Button("Gjør «\(ny)» til egen kategori") { Task { await skillUt(t, ny) } }
                }
                Divider()
                ForEach(store.valgbareGrupper) { g in
                    Menu(g.gruppe.navn) { ForEach(g.kategorier) { k in Button(k.navn) { Task { await sett([t.id], k.id, motpart: t.motpart) } } } }
                }
                if let inn = store.inntektKategori { Button("Inntekt – klar til fordeling") { Task { await sett([t.id], inn.id, motpart: t.motpart) } } }
                Menu("Overføring til/fra") {
                    ForEach((store.oversikt?.kontoer ?? []).filter { $0.id != t.konto_id }) { k in
                        Button(k.navn) { Task { await overforing(t, k.id) } }
                    }
                }
                Divider()
                Button("Ny kategori") { nyttNavn = t.forslag?.ny_kategori ?? ""; nyKategoriFor = t }
                Button("Rediger") { redigerer = t }
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            }
        }
        .padding(.vertical, 2)
    }

    func last() async {
        laster = true
        defer { laster = false }
        var alle: [Transaksjon] = []
        var offset = 0
        while true {
            guard let side = await store.transaksjoner(["ikke_godkjent": true, "limit": 1000, "offset": offset]) else { return }
            alle += side
            if side.count < 1000 { break }
            offset += 1000
        }
        guard let uten = await store.transaksjoner(["ukategorisert": true, "limit": 500]) else { return }
        let ider = Set(alle.map(\.id))
        liste = alle + uten.filter { !ider.contains($0.id) }
        if let v = await store.transaksjoner(["venter_faktura": true, "limit": 50]) { venter = v }
        rekkefolge += grupper.map(\.id).filter { !rekkefolge.contains($0) }
        valgte = valgte.filter { ider.contains($0) }
    }

    /// Med angre-boble, som på iPhone (gk-budsjett-33)
    private func godkjenn(_ ids: [String]) async {
        let med = liste.filter { ids.contains($0.id) && $0.kategori_id != nil }.map(\.id)
        guard !med.isEmpty else { return }
        store.godtaMedAngre(med, tekst: med.count == 1 ? "1 forslag godtatt" : "\(med.count) forslag godtatt")
    }

    private func sett(_ ids: [String], _ id: String?, motpart: String? = nil) async {
        // Sa serveren nei, blir radene stående (banneret viser feilen) i stedet for å se ferdige ut (kontroll 2026-12-22-ko-budsjett-11)
        guard await store.settKategori(ids, id, husk: husk ? motpart : nil) else { return }
        await store.godkjenn(ids)
        liste.removeAll { ids.contains($0.id) }
        await store.last()
    }

    private func overforing(_ t: Transaksjon, _ konto: String) async {
        var f: [String: Any] = ["id": t.id, "konto_id": t.konto_id, "dato": t.dato, "belop": t.belop,
                                "motpart": jsonVerdi(t.motpart), "tekst": jsonVerdi(t.tekst), "notat": jsonVerdi(t.notat),
                                "overforing_konto_id": konto]
        f["deler"] = [[String: Any]]()
        if await store.lagre(f) { await store.godkjenn([t.id]); liste.removeAll { $0.id == t.id }; await store.last() }
    }

    private func skillUt(_ t: Transaksjon, _ navn: String) async {
        store.sendNy("skill_ut", ["detalj": t.detalj ?? navn, "navn": navn])
    }

    private func lagNy(_ t: Transaksjon, _ navnTekst: String, _ gruppe: String) async {
        let navn = navnTekst.trimmingCharacters(in: .whitespaces)
        guard !navn.isEmpty, let g = store.grupper.first(where: { $0.navn == gruppe }) else { return }
        do {
            let data = try await API.shared.kall("kategori_lagre", ["gruppe_id": g.id, "navn": navn, "sortering": 99])
            struct Svar: Decodable { var id: String }
            let id = try JSONDecoder().decode(Svar.self, from: data).id
            await store.last()
            await sett([t.id], id, motpart: t.motpart)
        } catch { store.vis(error) }
    }
}

// MARK: - Ny eller endre transaksjon

/// Beløpet på én del av en delt transaksjon. Teksten står slik den skrives: før ble feltet regnet om til hele kroner for
/// hvert tastetrykk, så øre ikke kunne skrives (kontroll 2026-12-22-ko-budsjett-11).
private struct DelBelopFelt: View {
    @Binding var belop: Double
    let ut: Bool
    @State private var tekst = ""

    private var verdi: Double { (tolkBelop(tekst).map { ut ? -abs($0) : abs($0) }) ?? 0 }
    private var vist: String {
        let b = abs(belop)
        if b < 0.005 { return "" }
        return String(format: b == b.rounded() ? "%.0f" : "%.2f", b).replacingOccurrences(of: ".", with: ",")
    }

    var body: some View {
        TextField("Beløp", text: $tekst)
            .onAppear { tekst = vist }
            .onChange(of: tekst) { if abs(abs(verdi) - abs(belop)) > 0.004 { belop = verdi } }
            .onChange(of: ut) { belop = verdi }   // Utgift ↔ Inntekt: delene bytter fortegn med summen
    }
}

struct MacTransaksjonEditor: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    let eksisterende: Transaksjon?
    let kontoId: String?

    @State private var konto = ""
    @State private var dato = Date()
    @State private var ut = true
    @State private var belopTekst = ""
    @State private var motpart = ""
    @State private var notat = ""
    @State private var valg = ""          // kategori-id, "o:<konto>" for overføring, "" for ingen
    @State private var splitt = false
    @State private var deler: [Del] = []
    @State private var husk = false
    @State private var lagrer = false
    /// Slik feltene så ut sist de ble lagret; autolagringen sender bare når noe er endret.
    @State private var lagret: String?
    @State private var slettes = false

    private var belop: Double? { tolkBelop(belopTekst).map { ut ? -abs($0) : abs($0) } }
    private var rest: Double { (belop ?? 0) - deler.reduce(0) { $0 + $1.belop } }
    /// Bankens egne tall kan ikke endres (serveren beholder dem), som på iPhone. Kunne beløpet skrives om her, ble delene
    /// lagret etter det nye beløpet mens kjøpet beholdt det gamle (kontroll 2026-12-22-slutt-apper-4).
    private var fraBank: Bool { eksisterende?.kilde == "bank" }
    private var alleKontoer: [Konto] { store.oversikt?.kontoer ?? [] }
    /// En del uten kategori ville ikke telt i noen kategori
    private var delMangler: Bool { splitt && deler.contains(where: \.manglerKategori) }
    private var gyldig: Bool { belop != nil && !konto.isEmpty && !(splitt && abs(rest) > 0.004) && !delMangler }
    private var tilstand: String {
        "\(konto)|\(Fmt.iso(dato))|\(ut)|\(belopTekst)|\(motpart)|\(notat)|\(valg)|\(splitt)|\(husk)|"
            + deler.map { "\($0.kategori_id ?? "-"):\(String(format: "%.2f", $0.belop)):\($0.notat ?? "")" }.joined(separator: ",")
    }
    private var endret: Bool { lagret != nil && lagret != tilstand }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    Picker("Konto", selection: $konto) {
                        ForEach(alleKontoer) { k in Text(k.navn).tag(k.id) }
                    }
                    .disabled(fraBank)
                    DatePicker("Dato", selection: $dato, displayedComponents: .date)
                        .disabled(fraBank)
                    Picker("Type", selection: $ut) {
                        Text("Utgift").tag(true)
                        Text("Inntekt").tag(false)
                    }
                    .pickerStyle(.segmented)
                    .disabled(fraBank)
                    TextField("Beløp", text: $belopTekst)
                        .disabled(fraBank)
                    TextField("Mottaker", text: $motpart)
                    if let t = eksisterende?.tekst, !t.isEmpty, t != motpart {
                        LabeledContent("Tekst fra banken") { Text(t).foregroundStyle(.secondary).textSelection(.enabled) }
                    }
                }
                Section {
                    Toggle("Del opp på flere kategorier", isOn: $splitt)
                    if splitt {
                        ForEach($deler) { $d in
                            HStack {
                                Picker("", selection: Binding(get: { d.kategori_id ?? "" }, set: { d.kategori_id = $0.isEmpty ? nil : $0 })) {
                                    Text("Velg kategori").tag("")
                                    kategoriValg
                                }
                                .labelsHidden()
                                .frame(minWidth: 180)
                                DelBelopFelt(belop: $d.belop, ut: ut)
                                    .frame(width: 100)
                                TextField("Notat", text: Binding(get: { d.notat ?? "" }, set: { d.notat = $0.isEmpty ? nil : $0 }))
                                Button { deler.removeAll { $0.id == d.id } } label: { Image(systemName: "minus.circle") }
                                    .buttonStyle(.borderless)
                                    .accessibilityLabel("Fjern delen")
                            }
                        }
                        HStack {
                            Button("Legg til del") { deler.append(Del(delId: nil, kategori_id: nil, belop: rest, notat: nil)) }
                            Spacer()
                            Text("Igjen: \(Fmt.belop(rest, presis: true))").monospacedDigit()
                                .foregroundStyle(abs(rest) > 0.004 ? Color.orange : Color.secondary)
                        }
                        if delMangler { Text("Velg kategori på alle delene, så kan de lagres.").foregroundStyle(.orange) }
                    } else {
                        Picker("Kategori", selection: $valg) {
                            Text("Ingen").tag("")
                            if let inn = store.inntektKategori { Text("Inntekt – klar til fordeling").tag(inn.id) }
                            kategoriValg
                            Divider()
                            ForEach(alleKontoer.filter { $0.id != konto }) { k in
                                Text("Overføring \(ut ? "til" : "fra") \(k.navn)").tag("o:" + k.id)
                            }
                        }
                        if !valg.isEmpty && !valg.hasPrefix("o:") && !motpart.isEmpty {
                            Toggle("Bruk alltid for «\(motpart)»", isOn: $husk)
                                .help("På: lager en fast regel. Nye kjøp hos «\(motpart)» får denne kategorien automatisk. Regelen kan slettes under Regler i Innstillinger.\nAv: gjelder bare dette kjøpet. Neste gang foreslår Budsjett kategorien du brukte sist hos «\(motpart)».")
                        }
                    }
                }
                Section {
                    TextField("Notat", text: $notat, axis: .vertical).lineLimit(1...4)
                }
            }
            .formStyle(.grouped)
            Divider()
            HStack {
                if let t = eksisterende, t.kilde != "bank" {
                    // Slettes med en gang, med angre-boble nederst (designgjennomgangen 20.12.2026)
                    Button("Slett", role: .destructive) {
                        slettes = true
                        store.slettMedAngre([t.id])
                        dismiss()
                    }
                }
                Spacer()
                if eksisterende == nil {
                    Button("Avbryt") { dismiss() }.keyboardShortcut(.cancelAction)
                    Button("Legg til") { Task { await lagre() } }
                        .keyboardShortcut(.defaultAction)
                        .disabled(!gyldig || lagrer)
                } else {
                    // En transaksjon du har fra før, lagres av seg selv (autolagring, designgjennomgangen 20.12.2026)
                    if endret && (belop == nil || splitt && abs(rest) > 0.004) {
                        Text("Beløpet må gå opp før endringen kan lagres").font(.caption).foregroundStyle(.orange)
                    }
                    // Lukker med en gang; autolagringen sender endringen (før ventet arket på nettet, gk-budsjett-07)
                    Button("Ferdig") { dismiss() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(endret && !gyldig)
                }
            }
            .padding(14)
        }
        .frame(width: 560, height: 560)
        .onAppear(perform: fyll)
        // Når arket lukkes, ved appbytte og ved avslutning (gk-budsjett-39; felles/Autolagring 21.12.2026)
        .lagreVedBortgang { autolagre() }
    }

    /// Autolagring for en transaksjon du har fra før, når arket lukkes.
    private func autolagre() {
        guard eksisterende != nil, !slettes, endret, gyldig else { return }
        lagret = tilstand
        let st = store
        // ⌘Q: en Task rekker aldri å kjøre, så endringen legges rett i køen på disk (feiljakt 2026-12-22-ff-budsjett-1)
        if Store.avslutter { if let f = felt() { st.lagreNa(f) }; return }
        Task { await lagre(lukk: false, st: st) }
    }

    @ViewBuilder
    private var kategoriValg: some View {
        ForEach(store.valgbareGrupper) { g in
            Section(g.gruppe.navn) {
                ForEach(g.kategorier) { k in Text(k.navn).tag(k.id) }
            }
        }
    }

    private func fyll() {
        guard let t = eksisterende else {
            konto = kontoId ?? store.budsjettKontoer.first?.id ?? alleKontoer.first?.id ?? ""
            return
        }
        konto = t.konto_id
        dato = Fmt.dag(t.dato) ?? Date()
        ut = t.belop < 0
        belopTekst = String(format: "%.2f", abs(t.belop)).replacingOccurrences(of: ".", with: ",")
        motpart = t.motpart ?? ""
        notat = t.notat ?? ""
        if let o = t.overforing_konto_id { valg = "o:" + o } else { valg = t.kategori_id ?? "" }
        if let d = t.deler, !d.isEmpty { splitt = true; deler = d }
        if lagret == nil { lagret = tilstand }
    }

    /// Feltene slik de sendes til serveren (nil når beløpet ikke kan leses)
    private func felt() -> [String: Any]? {
        guard let b = belop else { return nil }
        var f: [String: Any] = [
            "konto_id": konto, "dato": Fmt.iso(dato), "belop": b,
            "motpart": jsonVerdi(motpart.isEmpty ? nil : motpart),
            "notat": jsonVerdi(notat.isEmpty ? nil : notat),
            "tekst": jsonVerdi(eksisterende?.tekst),
            "kategori_id": NSNull(), "overforing_konto_id": NSNull(),
        ]
        if let id = eksisterende?.id { f["id"] = id }
        if splitt {
            f["deler"] = deler.filter { abs($0.belop) > 0.004 }.map { d -> [String: Any] in
                ["kategori_id": jsonVerdi(d.kategori_id), "belop": d.belop, "notat": jsonVerdi(d.notat)]
            }
        } else {
            f["deler"] = [[String: Any]]()
            if valg.hasPrefix("o:") { f["overforing_konto_id"] = String(valg.dropFirst(2)) }
            else if !valg.isEmpty { f["kategori_id"] = valg }
        }
        return f
    }

    private func lagre(lukk: Bool = true, st: Store? = nil) async {
        let lager = st ?? self.store
        guard let f = felt() else { return }
        lagrer = true
        defer { lagrer = false }
        if await lager.lagre(f) {
            if !splitt, husk, !valg.isEmpty, !valg.hasPrefix("o:"), let t = eksisterende, !motpart.isEmpty {
                if await lager.settKategori([t.id], valg, husk: motpart) { lager.transaksjonerEndret += 1 }
            }
            if let t = eksisterende, !t.godkjent { await lager.godkjenn([t.id]) }
            // Arket lukkes så snart transaksjonen er lagret; tallene hentes etterpå (før ventet «Legg til» på hentingen, yt-budsjett-6)
            if lukk { dismiss() }
            await lager.last()
        }
    }
}
