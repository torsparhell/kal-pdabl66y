import Felles
import SwiftUI

/// En rad i budsjett-tabellen: enten en gruppe (med kategorier under) eller en kategori.
struct BudsjettRad: Identifiable, Hashable {
    var id: String
    var navn: String
    var fordelt: Double
    var brukt: Double
    var tilgjengelig: Double
    var kategori: BudsjettKategori?
    var barn: [BudsjettRad]?
}

/// Budsjettet som et regneark, som YNAB på datamaskinen: grupper som kan felles sammen,
/// fordelt-kolonnen kan skrives rett i (også «+500»), og en inspektør til høyre for valgt kategori.
struct MacBudsjett: View {
    @EnvironmentObject var store: Store
    @State private var valgt: String?
    @State private var visInspektor = true
    @AppStorage("macSammenslatte") private var sammenslattRa = "Kredittkortbetalinger"

    private var sammenslatte: Set<String> { Set(sammenslattRa.split(separator: "|").map(String.init)) }

    private var rader: [BudsjettRad] {
        guard let ov = store.oversikt else { return [] }
        let grupper = ov.grupper.sorted { a, b in
            // Kredittkortene nederst, som på iPhone
            let ak = a.navn == "Kredittkortbetalinger", bk = b.navn == "Kredittkortbetalinger"
            if ak != bk { return bk }
            return (a.sortering ?? 0) < (b.sortering ?? 0)
        }
        return grupper.compactMap { g in
            let k = g.kategorier ?? []
            guard !k.isEmpty else { return nil }
            let barn = k.map { BudsjettRad(id: $0.id, navn: $0.navn, fordelt: $0.fordelt, brukt: $0.aktivitet,
                                           tilgjengelig: $0.tilgjengelig, kategori: $0, barn: nil) }
            return BudsjettRad(id: "g:" + g.id, navn: g.navn == "Kredittkortbetalinger" ? "Kredittkort" : g.navn,
                               fordelt: barn.reduce(0) { $0 + $1.fordelt }, brukt: barn.reduce(0) { $0 + $1.brukt },
                               tilgjengelig: barn.reduce(0) { $0 + $1.tilgjengelig }, kategori: nil, barn: barn)
        }
    }

    private func utvidet(_ gruppeNavn: String) -> Binding<Bool> {
        Binding(get: { !sammenslatte.contains(gruppeNavn) }, set: { apen in
            var s = sammenslatte
            if apen { s.remove(gruppeNavn) } else { s.insert(gruppeNavn) }
            sammenslattRa = s.sorted().joined(separator: "|")
        })
    }

    private var valgtKategori: BudsjettKategori? {
        guard let valgt else { return nil }
        return store.alleKategorierIBudsjett.first { $0.id == valgt }
    }

    @State private var visInntekter = false
    @State private var visFramover = false
    @State private var visVanlig = false
    private var framtid: Bool { store.maned > Date().forsteIManed }

    var body: some View {
        VStack(spacing: 0) {
            Button { visInntekter = true } label: {
                HStack(spacing: 0) {
                    KlarTilFordelingLinje()
                    InntektStatus().padding(.horizontal, 16)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .sheet(isPresented: $visInntekter) {
                NavigationStack {
                    InntekterView(maned: store.maned)
                        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Lukk") { visInntekter = false } } }
                }
                .frame(minWidth: 480, minHeight: 620)
                .angreBoble()
                .feilBannerIArk()
            }
            HStack {
                Button("Framover", systemImage: "calendar.badge.clock") { visFramover = true }
                if let t = store.oversikt?.til_gode {
                    Button("\(t.navn) \(Fmt.belop(t.belop))", systemImage: "person") { valgt = t.kategori_id; visInspektor = true }
                }
                if let t = store.oversikt?.skylder {
                    Button("\(t.navn) \(Fmt.belop(t.belop))", systemImage: "arrow.uturn.backward.circle") { valgt = t.kategori_id; visInspektor = true }
                }
                Spacer()
                if framtid { Toggle("Vanlig budsjett", isOn: $visVanlig).toggleStyle(.switch) }
            }
            .padding(.horizontal, 16).padding(.bottom, 6)
            .sheet(isPresented: $visFramover) {
                NavigationStack {
                    FramoverView()
                        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Lukk") { visFramover = false } } }
                }
                .frame(minWidth: 480, minHeight: 620)
                .feilBannerIArk()
            }
            .onChange(of: store.maned) { visVanlig = false }
            if framtid && !visVanlig {
                PrognoseListe(maned: store.maned) { EmptyView() }.id(store.manedIso)
            } else {
                Table(of: BudsjettRad.self, selection: $valgt) {
                    TableColumn("Kategori") { r in
                        if r.barn != nil {
                            Text(r.navn).font(.headline)
                        } else {
                            HStack(spacing: 6) {
                                Text(r.navn)
                                if let f = r.kategori?.malFremdrift {
                                    ProgressView(value: f).progressViewStyle(.linear).frame(width: 46)
                                        .tint(f >= 1 ? .green : .yellow)
                                }
                            }
                            .contextMenu { hurtigMeny(r) }
                        }
                    }
                    .width(min: 200, ideal: 300)
                    TableColumn("Fordelt") { r in
                        if let k = r.kategori {
                            FordeltCelle(store: store, kategori: k)
                        } else {
                            Text(Fmt.kolonne(r.fordelt)).monospacedDigit().fontWeight(.semibold)
                                .frame(maxWidth: .infinity, alignment: .trailing)
                        }
                    }
                    .width(min: 90, ideal: 120)
                    TableColumn("Brukt") { r in
                        Text(Fmt.kolonne(r.brukt)).monospacedDigit()
                            .foregroundStyle(.secondary)
                            .fontWeight(r.barn != nil ? .semibold : .regular)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                    .width(min: 90, ideal: 120)
                    TableColumn("Tilgjengelig") { r in
                        HStack {
                            Spacer()
                            if let k = r.kategori {
                                Text(Fmt.kolonne(r.tilgjengelig))
                                    .monospacedDigit().fontWeight(.medium)
                                    .padding(.horizontal, 8).padding(.vertical, 1)
                                    .background(k.status.farge.opacity(k.status == .null ? 0.12 : 0.25), in: Capsule())
                                    .foregroundStyle(k.status == .null ? Color.secondary : Color.primary)
                            } else {
                                Text(Fmt.kolonne(r.tilgjengelig)).monospacedDigit().fontWeight(.semibold)
                            }
                        }
                    }
                    .width(min: 100, ideal: 130)
                } rows: {
                    ForEach(rader) { g in
                        DisclosureTableRow(g, isExpanded: utvidet(g.kategori == nil && g.navn == "Kredittkort" ? "Kredittkortbetalinger" : g.navn)) {
                            ForEach(g.barn ?? []) { k in TableRow(k) }
                        }
                    }
                }
                .tableStyle(.inset(alternatesRowBackgrounds: true))
                .overlay { if store.oversikt == nil && store.laster { ProgressView() } }
            }
        }
        .navigationTitle(Fmt.manedNavn(store.maned))
        .navigationSubtitle(store.oversikt.map { "Inntekt denne måneden: \(Fmt.belop($0.inntekt_maned ?? 0))" } ?? "")
        .toolbar {
            MacManedVelger(store: store)
            budsjettVerktoy
        }
        .inspector(isPresented: $visInspektor) {
            Group {
                if let k = valgtKategori {
                    MacKategoriInspektor(kategori: k).id(k.id)
                } else {
                    ContentUnavailableView("Velg en kategori", systemImage: "square.grid.2x2",
                                           description: Text("Skriv beløp rett i Fordelt-kolonnen, eller velg en kategori for mål, flytting og transaksjoner."))
                }
            }
            .inspectorColumnWidth(min: 280, ideal: 320, max: 420)
        }
    }

    @ToolbarContentBuilder
    private var budsjettVerktoy: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            Menu {
                Button("Dekk mål og forbruk") { Task { await store.fordelSmart() } }
                Button("Fyll opp alle mål") { Task { await store.autoFordel("mal") } }
                Button("Som forrige måned") { Task { await store.autoFordel("forrige") } }
                Button("Det som ble brukt forrige måned") { Task { await store.autoFordel("brukt_forrige") } }
                Button("Snitt siste 12 måneder") { Task { await store.fordelSnitt12() } }
                Divider()
                Button("Nullstill fordelingen", role: .destructive) { Kommando.send(.nullstill) }
            } label: { Label("Fordel automatisk", systemImage: "wand.and.stars") } primaryAction: {
                Task { await store.fordelSmart() }
            }
            .disabled(store.fordeler)
            .help("Trykk for å fordele, hold inne for flere valg")
            SynkKnapp()
            Button { visInspektor.toggle() } label: { Label("Inspektør", systemImage: "sidebar.right") }
                .help("Vis eller skjul detaljer om kategorien")
        }
    }

    @ViewBuilder
    private func hurtigMeny(_ r: BudsjettRad) -> some View {
        if let k = r.kategori {
            ForEach(Hurtigvalg.liste(k)) { h in
                Button(h.tittel) { Task { await store.fordel(k.id, h.belop) } }
            }
        }
    }
}

/// Hurtigvalg for fordeling av én kategori (samme som på iPhone).
struct Hurtigvalg: Identifiable {
    let tittel: String
    let belop: Double
    var id: String { tittel }

    static func liste(_ k: BudsjettKategori) -> [Hurtigvalg] {
        var v: [Hurtigvalg] = []
        if let b = k.mal_behov, b > 0.5 { v.append(.init(tittel: "Fyll målet (\(Fmt.kolonne(k.fordelt + b)))", belop: k.fordelt + b)) }
        if let s = k.snitt12, s > 0.5, abs(s - k.fordelt) > 0.5 { v.append(.init(tittel: "Snitt siste 12 mnd (\(Fmt.kolonne(s)))", belop: s)) }
        if k.tilgjengelig < -0.5 { v.append(.init(tittel: "Dekk overforbruket (\(Fmt.kolonne(k.fordelt - k.tilgjengelig)))", belop: k.fordelt - k.tilgjengelig)) }
        if k.aktivitet < -0.5 && abs(-k.aktivitet - k.fordelt) > 0.5 { v.append(.init(tittel: "Brukt denne måneden (\(Fmt.kolonne(-k.aktivitet)))", belop: -k.aktivitet)) }
        if abs(k.fordelt) > 0.5 { v.append(.init(tittel: "Nullstill", belop: 0)) }
        return v
    }
}

/// Fordelt-cellen: skriv et beløp og trykk ↩ (eller gå ut av feltet). «+500» og «-200» regnes fra det som står.
struct FordeltCelle: View {
    // Gis inn, ikke @EnvironmentObject: tabellceller på Mac får ikke alltid med seg miljøet, og da krasjer appen
    // (krasjrapport 1.1.2027, 1.0.41)
    @ObservedObject var store: Store
    let kategori: BudsjettKategori
    @State private var tekst = ""
    /// Teksten slik den sto da feltet fikk fokus – er den uendret, lagres ingenting
    /// (ellers ville det avrundede tallet i cellen blitt skrevet tilbake over øre/snitt).
    @State private var vist = ""
    /// Måneden og beløpet feltet gjaldt da det fikk fokus: byttes måneden mens han skriver, lagres det i riktig måned
    /// (kontroll 2026-12-22-ko-budsjett-1)
    @State private var vistManed = ""
    @State private var vistBelop = 0.0
    @FocusState private var fokus: Bool

    var body: some View {
        TextField("0", text: $tekst)
            .textFieldStyle(.plain)
            .multilineTextAlignment(.trailing)
            .monospacedDigit()
            .focused($fokus)
            .onAppear { tekst = Fmt.kolonne(kategori.fordelt) }
            .onChange(of: kategori.fordelt) { _, ny in if !fokus { tekst = Fmt.kolonne(ny) } }
            .onChange(of: fokus) { _, f in if !f { lagre() } else { huskVist(); tekst = tekst == "0" ? "" : tekst } }
            .onChange(of: store.manedIso) { if fokus { lagre(); tekst = Fmt.kolonne(kategori.fordelt); huskVist() } }
            .onSubmit { lagre() }
            // ⌘Q mens beløpet skrives (kontroll 2026-12-22-slutt-apper-3)
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in if fokus { lagre() } }
    }

    private func huskVist() { vist = tekst; vistManed = store.manedIso; vistBelop = kategori.fordelt }

    private func lagre() {
        let maned = vistManed.isEmpty ? store.manedIso : vistManed
        let basis = maned == store.manedIso ? kategori.fordelt : vistBelop
        let t = tekst.trimmingCharacters(in: .whitespaces)
        if t == vist.trimmingCharacters(in: .whitespaces) || (t.isEmpty && vist == "0") {
            tekst = Fmt.kolonne(kategori.fordelt); return
        }
        guard let v = tolkBelop(t, relativTil: basis) else {
            tekst = Fmt.kolonne(kategori.fordelt); return
        }
        tekst = Fmt.kolonne(v)
        vist = tekst  // ↩ og så tap av fokus skal ikke lagre det avrundede tallet en gang til
        guard abs(v - basis) > 0.004 else { return }
        if Store.avslutter { store.skrivNa("fordel", ["kategori_id": kategori.id, "maned": maned, "belop": v]); return }
        Task { await store.fordel(kategori.id, v, maned: maned) }
    }
}

/// Klar til fordeling som en rolig linje med farget prikk og beløp, lik iPhone – ikke helgrønt/helrødt felt
/// (budsjett-ios/DESIGN.md, Tor 30.11.2026; gk-budsjett-24).
struct KlarTilFordelingLinje: View {
    @EnvironmentObject var store: Store
    var body: some View {
        let hentet = store.oversikt != nil   // før de første tallene er hentet, vises ikke noe beløp
        let klar = store.oversikt?.klar_til_fordeling ?? 0
        let farge: Color = klar < -0.5 ? .orange : (klar > 0.5 ? .green : .secondary)
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Circle().fill(farge).frame(width: 9, height: 9).alignmentGuide(.firstTextBaseline) { $0[.bottom] - 1 }
            Text(klar < -0.5 ? "Fordelt for mye" : (klar > 0.5 || !hentet ? "Klar til fordeling" : "Alle kronene har en jobb"))
                .font(.headline)
            if hentet {
                Text(Fmt.belop(klar)).font(.title2.bold()).monospacedDigit().foregroundStyle(farge)
                    .contentTransition(.numericText(value: klar))
            }
            Spacer()
            if let n = store.oversikt?.ukategorisert, n > 0 {
                Label("\(n) uten kategori", systemImage: "questionmark.circle").font(.callout)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
        .overlay(alignment: .bottom) { Rectangle().fill(farge.opacity(0.5)).frame(height: 2) }
    }
}

/// Månedsvelger i verktøylinja: piler med stor trykkflate, tittelen bytter med en gang og tallene kommer etter.
struct MacManedVelger: ToolbarContent {
    @ObservedObject var store: Store
    var body: some ToolbarContent {
        ToolbarItemGroup(placement: .navigation) {
            ControlGroup {
                Button { store.byttManed(-1) } label: { Label("Forrige måned", systemImage: "chevron.left") }
                    .help("Forrige måned (⌥⌘←)")
                Button { store.gaTilDenneManed() } label: { Text(Fmt.manedNavn(store.maned)).monospacedDigit().frame(minWidth: 110) }
                    .help("Gå til denne måneden (⌘T)")
                Button { store.byttManed(1) } label: { Label("Neste måned", systemImage: "chevron.right") }
                    .help("Neste måned (⌥⌘→)")
            }
        }
    }
}

struct SynkKnapp: View {
    @EnvironmentObject var store: Store
    var body: some View {
        Button { Task { await store.synk() } } label: {
            if store.synker { ProgressView().controlSize(.small) } else { Label("Hent fra banken", systemImage: "arrow.triangle.2.circlepath") }
        }
        .help("Hent nye transaksjoner fra banken (⇧⌘R)")
        .disabled(store.synker)
    }
}

// MARK: - Inspektør for én kategori

struct MacKategoriInspektor: View {
    @EnvironmentObject var store: Store
    let kategori: BudsjettKategori
    @State private var velger = false
    @State private var visMer = false
    @State private var redigerer: Transaksjon?

    var body: some View {
        KategoriPosteringer(kategori: kategori, velger: $velger, rediger: { redigerer = $0 }) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(kategori.navn).font(.title3.bold())
                    Spacer()
                    Button { velger = true } label: { Label("Velg flere", systemImage: "checklist") }
                        .labelStyle(.iconOnly).help("Velg flere")
                    Button { visMer = true } label: { Label("Mål og flytting", systemImage: "ellipsis") }
                        .labelStyle(.iconOnly).help("Mål, flytting og tall")
                }
                Text("\(Fmt.manedNavn(store.maned)) · brukt \(Fmt.kolonne(-kategori.aktivitet)) · igjen \(Fmt.kolonne(kategori.tilgjengelig))")
                    .font(.subheadline).foregroundStyle(.secondary).monospacedDigit()
                FordelKnapp(kategori: kategori, flyttPenger: { visMer = true })
                BetalTilbake(kategori: kategori)
                AnslagForklaring(kategoriId: kategori.id)
                if let n = kategori.notat, !n.isEmpty { Text(n).font(.callout).foregroundStyle(.secondary) }
            }
        }
        .sheet(item: $redigerer, onDismiss: { Task { await store.last() } }) { t in
            MacTransaksjonEditor(eksisterende: t, kontoId: nil).feilBannerIArk()
        }
        .sheet(isPresented: $visMer) {
            NavigationStack {
                MacKategoriMer(kategori: store.alleKategorierIBudsjett.first { $0.id == kategori.id } ?? kategori)
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Lukk") { visMer = false } } }
            }
            .frame(minWidth: 420, minHeight: 520)
            .feilBannerIArk()
        }
    }
}

struct MacKategoriMer: View {
    @EnvironmentObject var store: Store
    let kategori: BudsjettKategori
    @State private var flyttTekst = ""
    @State private var flyttInn = true
    @State private var flyttAndre = "klar"
    @State private var malType = "ingen"
    @State private var malBelop = ""
    /// Beløpet slik det ble vist (avrundet): står det urørt, beholdes det lagrede med øre (kontroll 2026-12-22-ko-budsjett-14)
    @State private var vistMalBelop: String?
    @State private var malDato = Date()
    /// Målet slik det sto da det ble hentet eller lagret
    @State private var malLagret = ""
    @State private var visUndergrupper = false

    private var info: KategoriInfo? { store.kategorier.first { $0.id == kategori.id } }

    var body: some View {
        Form {
            Section {
                LabeledContent("Fordelt", value: Fmt.belop(kategori.fordelt)).monospacedDigit()
                LabeledContent("Brukt", value: Fmt.belop(kategori.aktivitet)).monospacedDigit()
                LabeledContent("Tilgjengelig") {
                    Text(Fmt.belop(kategori.tilgjengelig)).monospacedDigit().fontWeight(.semibold)
                        .foregroundStyle(kategori.status == .null ? Color.primary : kategori.status.farge)
                }
                if let s = kategori.snitt12, s > 0.5 {
                    LabeledContent("Snitt siste 12 mnd", value: Fmt.belop(s)).monospacedDigit()
                }
                if let n = kategori.notat, !n.isEmpty { Text(n).font(.callout).foregroundStyle(.secondary) }
            } header: { Text(kategori.navn).font(.title3.bold()) }

            Section("Flytt penger") {
                Picker("Retning", selection: $flyttInn) {
                    Text("Hent hit").tag(true)
                    Text("Gi bort").tag(false)
                }
                .pickerStyle(.segmented)
                Picker(flyttInn ? "Fra" : "Til", selection: $flyttAndre) {
                    Text("Klar til fordeling").tag("klar")
                    ForEach(store.alleKategorierIBudsjett.filter { $0.id != kategori.id }) { k in
                        Text("\(k.navn) (\(Fmt.kolonne(k.tilgjengelig)))").tag(k.id)
                    }
                }
                HStack {
                    TextField("Beløp", text: $flyttTekst).onSubmit { Task { await flytt() } }
                    Button("Flytt") { Task { await flytt() } }.disabled(tolkBelop(flyttTekst) == nil)
                }
            }

            if kategori.navn == "Diverse" {
                // Samme liste som på iPhone (Undergrupper.swift, likhetsregelen 22.12.2026)
                Section {
                    Button { visUndergrupper = true } label: { Label("Undergrupper i Diverse", systemImage: "square.stack.3d.down.right") }
                }
            }

            Section("Mål") {
                Picker("Type", selection: $malType) {
                    Text("Ingen mål").tag("ingen")
                    Text("Fast beløp hver måned").tag("manedlig")
                    Text("Spar opp innen en dato").tag("innen_dato")
                    Text("Hold en saldo").tag("saldo")
                }
                if malType != "ingen" {
                    TextField("Beløp", text: $malBelop)
                    if malType == "innen_dato" {
                        DatePicker("Innen", selection: $malDato, displayedComponents: .date)
                    }
                    if let f = kategori.malFremdrift {
                        ProgressView(value: f) { Text("\(Int(f * 100)) % av målet") }
                    }
                }
                // Valgt måltype uten gyldig beløp: knappen er av (før ble målet slettet stille).
                HStack { Spacer(); Button("Lagre målet") { lagreMalNa() }.disabled(malMangler) }
            }

        }
        .formStyle(.grouped)
        .onAppear { fyllMal() }
        // Bytter du kategori eller lukker panelet uten å trykke Lagre, går målet ikke tapt, som på iPhone (Tor 7.12.2026)
        .lagreVedBortgang { if malTilstand != malLagret, !malMangler { lagreMalNa() } }
        .sheet(isPresented: $visUndergrupper) {
            NavigationStack {
                UndergrupperView()
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Lukk") { visUndergrupper = false } } }
            }
            .frame(minWidth: 480, minHeight: 460)
            .feilBannerIArk()
        }
    }

    private func fyllMal() {
        malType = info?.mal_type ?? kategori.mal_type ?? "ingen"
        if let b = info?.mal_belop ?? kategori.mal_belop { malBelop = Fmt.kolonne(b); vistMalBelop = malBelop }
        if let d = (info?.mal_dato ?? kategori.mal_dato).flatMap(Fmt.dag) { malDato = d }
        malLagret = malTilstand
    }

    private var malTilstand: String { "\(malType)|\(malBelop)|\(Fmt.iso(malDato))" }
    private var malMangler: Bool { malType != "ingen" && tolkBelop(malBelop) == nil }
    private func lagreMalNa() {
        malLagret = malTilstand
        // ⌘Q: en Task rekker aldri å kjøre, så målet legges rett i køen på disk (kontroll 2026-12-22-slutt-apper-3)
        if Store.avslutter { if let b = malFelt() { store.skrivNa("kategori_lagre", b) }; return }
        Task { await lagreMal() }
    }

    private func flytt() async {
        guard let b = tolkBelop(flyttTekst), b > 0 else { return }
        let andre: String? = flyttAndre == "klar" ? nil : flyttAndre
        if flyttInn { await store.flytt(fra: andre, til: kategori.id, b) } else { await store.flytt(fra: kategori.id, til: andre, b) }
        flyttTekst = ""
    }

    private func lagreMal() async {
        guard let b = malFelt() else { return }
        // Gjennom køen, som på iPhone: uten nett lagres målet når nettet er tilbake
        if await store.skriv("kategori_lagre", b), store.ko.isEmpty { await store.last() }
    }

    /// Målet slik det sendes til serveren
    private func malFelt() -> [String: Any]? {
        guard let i = info else { return nil }
        var b: [String: Any] = ["id": i.id, "navn": i.navn, "gruppe_id": jsonVerdi(i.gruppe_id), "skjult": i.skjult,
                                "sortering": i.sortering ?? 0, "notat": jsonVerdi(i.notat)]
        if malType == "ingen" {
            b["mal_type"] = NSNull(); b["mal_belop"] = NSNull(); b["mal_dato"] = NSNull()
        } else {
            b["mal_type"] = malType
            guard let belop = (malBelop == vistMalBelop ? i.mal_belop : nil) ?? tolkBelop(malBelop) else { return nil }
            b["mal_belop"] = belop
            b["mal_dato"] = jsonVerdi(malType == "innen_dato" ? Fmt.iso(malDato) : nil)
        }
        return b
    }
}
