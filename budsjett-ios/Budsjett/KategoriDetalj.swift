import Felles
import SwiftUI

struct KategoriDetalj: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    let kategoriId: String
    @State var fordeltTekst = ""
    @FocusState var fokus: Bool
    @State var transaksjoner: [Transaksjon] = []
    @State var redigerer: Transaksjon?
    @State var lagret = 0
    /// Det feltet viste før Tor skrev, beløpet bak og måneden det gjelder. Bare det han faktisk har skrevet lagres, og i
    /// måneden han skrev det i. Før ble det avrundede eller gamle tallet i feltet lagret når arket ble lukket: øre
    /// forsvant, og et hurtigvalg eller en flytting kunne bli satt tilbake (kontroll 2026-12-22-ko-budsjett-1).
    @State private var grunnTekst = ""
    @State private var grunnFordelt = 0.0
    @State private var tekstManed = ""
    private var skrevet: Bool { fordeltTekst != grunnTekst }

    private var k: BudsjettKategori? { store.alleKategorierIBudsjett.first { $0.id == kategoriId } }

    var body: some View {
        NavigationStack {
            if let k {
                Form {
                    Section {
                        LabeledContent("Tilgjengelig") {
                            Text(Fmt.belop(k.tilgjengelig)).monospacedDigit().fontWeight(.semibold)
                                .foregroundStyle(k.status == .null ? Color.primary : k.status.farge)
                        }
                        HStack {
                            Text("Fordelt i \(Fmt.manedNavn(store.maned).lowercased())")
                            Spacer()
                            TextField("0", text: $fordeltTekst)
                                .keyboardType(.numbersAndPunctuation)
                                .multilineTextAlignment(.trailing)
                                .monospacedDigit()
                                .focused($fokus)
                                .submitLabel(.done)
                                .onSubmit { fokus = false }
                                .frame(maxWidth: 140)
                        }
                        LabeledContent("Aktivitet", value: Fmt.belop(k.aktivitet))
                            .monospacedDigit()
                    } footer: {
                        Text("Skriv «+500» for å legge til 500 kr.")
                    }

                    let hurtig = hurtigvalg(k)
                    if !hurtig.isEmpty {
                        Section("Hurtigvalg") {
                            ForEach(hurtig) { h in
                                Button {
                                    // Arket lukkes med en gang; lagringen går i bakgrunnen (før hang arket til nettet svarte).
                                    let s = store
                                    lagret += 1
                                    oppdaterTekst()   // hurtigvalget gjelder, ikke noe halvskrevet i feltet
                                    dismiss()
                                    Task { await s.fordel(k.id, h.belop) }
                                } label: {
                                    LabeledContent(h.tittel, value: Fmt.belop(h.belop))
                                }
                            }
                        }
                    }

                    Section {
                        NavigationLink { FlyttPenger(kategori: k) } label: { Label("Flytt penger", systemImage: "arrow.left.arrow.right") }
                        if k.navn == "Diverse" {
                            NavigationLink { UndergrupperView() } label: { Label("Undergrupper i Diverse", systemImage: "square.stack.3d.down.right") }
                        }
                        if k.spesial == nil {
                            NavigationLink { MalEditor(kategoriId: k.id) } label: {
                                LabeledContent {
                                    Text(malTekst(k)).foregroundStyle(.secondary)
                                } label: { Label("Mål", systemImage: "target") }
                            }
                        }
                    }

                    if let notat = k.notat, !notat.isEmpty {
                        Section("Notat") { Text(notat).foregroundStyle(.secondary) }
                    }

                    Section("Denne måneden") {
                        if transaksjoner.isEmpty {
                            Text("Ingen transaksjoner").foregroundStyle(.secondary)
                        }
                        ForEach(transaksjoner.filter { !store.slettet.contains($0.id) }) { t in
                            Button { redigerer = t } label: { TransaksjonRad(t: t, visKonto: true) }
                                .buttonStyle(.plain)
                        }
                    }
                }
                .navigationTitle(k.navn)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Ferdig") { lagreHvisEndret(k); dismiss() }
                    }
                    ToolbarItemGroup(placement: .keyboard) {
                        Spacer()
                        Button("Lagre") { fokus = false }
                    }
                }
                .onAppear { if !skrevet { oppdaterTekst() } }
                // Fordelt endret av noe annet enn feltet (flytting, hurtigvalg, fordel automatisk, ferske tall)
                .onChange(of: k.fordelt) { if !skrevet { oppdaterTekst() } }
                // Måneden byttes mens panelet står åpent (indre skjerm): det skrevne lagres i måneden det ble skrevet i
                .onChange(of: store.manedIso) { lagreHvisEndret(k); oppdaterTekst() }
                // Autolagring: beløpet lagres når feltet mister fokus, når arket sveipes ned og ved appbytte (gk-budsjett-06)
                .onChange(of: fokus) { gammel, ny in if gammel && !ny { lagreHvisEndret(k) } }
                .lagreVedBortgang { lagreHvisEndret(k) }
                .task(id: store.manedIso) { await lastTransaksjoner() }
                .sheet(item: $redigerer, onDismiss: { Task { await store.last() } }) { t in
                    TransaksjonEditor(eksisterende: t, kontoId: t.konto_id).feilBannerIArk()
                }
                .sensoryFeedback(.success, trigger: lagret)
                .onChange(of: store.transaksjonerEndret) { Task { await lastTransaksjoner() } }
            } else {
                ProgressView()
            }
        }
    }

    private func oppdaterTekst() { if let k { visTekst(k.fordelt) } }

    private func visTekst(_ belop: Double) {
        fordeltTekst = abs(belop) < 0.005 ? "" : String(format: "%.0f", belop)
        grunnTekst = fordeltTekst
        grunnFordelt = belop
        tekstManed = store.manedIso
    }

    private func lagreHvisEndret(_ k: BudsjettKategori) {
        guard skrevet else { return }
        // «+500» regnes fra tallet som gjelder i måneden det ble skrevet i
        let maned = tekstManed, basis = maned == store.manedIso ? k.fordelt : grunnFordelt
        guard let v = tolkBelop(fordeltTekst, relativTil: basis) ?? (fordeltTekst.isEmpty ? 0 : nil), abs(v - basis) > 0.004 else {
            oppdaterTekst(); return
        }
        visTekst(v)   // så det samme ikke sendes to ganger (fokus borte, og så arket lukket)
        lagret += 1
        let s = store
        Task { await s.fordel(k.id, v, maned: maned); if !skrevet { oppdaterTekst() } }
    }

    private func lastTransaksjoner() async {
        // Feilet hentingen, beholdes forrige liste (feilen vises).
        if let l = await store.transaksjoner(["kategori_id": kategoriId, "maned": store.manedIso]) { transaksjoner = l }
    }

    struct Hurtig: Identifiable { let tittel: String; let belop: Double; var id: String { tittel } }
    private func hurtigvalg(_ k: BudsjettKategori) -> [Hurtig] {
        var v: [Hurtig] = []
        if let b = k.mal_behov, b > 0.5 { v.append(Hurtig(tittel: "Fyll målet", belop: k.fordelt + b)) }
        if let s = k.snitt12, s > 0.5, abs(s - k.fordelt) > 0.5 { v.append(Hurtig(tittel: "Snitt siste 12 mnd", belop: s)) }
        if k.tilgjengelig < -0.5 { v.append(Hurtig(tittel: "Dekk overforbruket", belop: k.fordelt - k.tilgjengelig)) }
        if k.aktivitet < -0.5 && abs(-k.aktivitet - k.fordelt) > 0.5 { v.append(Hurtig(tittel: "Brukt denne måneden", belop: -k.aktivitet)) }
        if abs(k.fordelt) > 0.5 { v.append(Hurtig(tittel: "Nullstill", belop: 0)) }
        return v
    }

    private func malTekst(_ k: BudsjettKategori) -> String {
        guard let t = k.mal_type, let b = k.mal_belop else { return "Ingen" }
        switch t {
        case "manedlig": return "\(Fmt.belop(b)) i måneden"
        case "saldo": return "Hold \(Fmt.belop(b))"
        case "innen_dato":
            if let d = k.mal_dato.flatMap(Fmt.dag) { return "\(Fmt.belop(b)) innen \(d.formatted(.dateTime.month(.abbreviated).year().locale(Locale(identifier: "nb_NO"))))" }
            return Fmt.belop(b)
        default: return "Ingen"
        }
    }
}

struct FlyttPenger: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    let kategori: BudsjettKategori
    @State var retningInn = true
    @State var annen: String = "klar"
    @State var belopTekst = ""
    @FocusState var fokus: Bool

    var body: some View {
        Form {
            Section {
                Picker("Retning", selection: $retningInn) {
                    Text("Hent penger hit").tag(true)
                    Text("Send penger herfra").tag(false)
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }
            Section {
                TextField("Beløp", text: $belopTekst)
                    .keyboardType(.decimalPad)
                    .focused($fokus)
                    .font(.title2.monospacedDigit())
                Picker(retningInn ? "Fra" : "Til", selection: $annen) {
                    Text("Klar til fordeling (\(Fmt.belop(store.oversikt?.klar_til_fordeling ?? 0)))").tag("klar")
                    ForEach(store.oversikt?.grupper ?? []) { g in
                        ForEach((g.kategorier ?? []).filter { $0.id != kategori.id }) { k in
                            Text("\(k.navn) (\(Fmt.belop(k.tilgjengelig)))").tag(k.id)
                        }
                    }
                }
                .pickerStyle(.navigationLink)
            }
            if retningInn, kategori.tilgjengelig < 0 {
                Section {
                    Button("Bruk overforbruket (\(Fmt.belop(-kategori.tilgjengelig)))") {
                        belopTekst = String(format: "%.0f", -kategori.tilgjengelig)
                    }
                }
            }
            Section {
                Button("Flytt") { flytt() }
                    .disabled(tolkBelop(belopTekst) == nil)
            }
        }
        .navigationTitle("Flytt penger")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { fokus = true }
    }

    /// Lukker med en gang og flytter i bakgrunnen (før hang skjermen til nettet svarte, og et nytt trykk kunne flytte to ganger).
    private func flytt() {
        guard let b = tolkBelop(belopTekst), b > 0 else { return }
        let andre: String? = annen == "klar" ? nil : annen
        let s = store, id = kategori.id, inn = retningInn
        dismiss()
        Task {
            if inn { await s.flytt(fra: andre, til: id, b) }
            else { await s.flytt(fra: id, til: andre, b) }
        }
    }
}

struct MalEditor: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    let kategoriId: String
    @State var type = "ingen"
    @State var belopTekst = ""
    @State var dato = Calendar.current.date(byAdding: .month, value: 6, to: Date())!
    /// Lagret allerede (Lagre-knappen), så tilbake-knappen ikke lagrer en gang til
    @State var lagretAlt = false
    @State var start: String?
    /// Beløpet slik det ble vist (avrundet): står det urørt, beholdes det lagrede beløpet med øre
    @State private var vistBelop: String?

    private var info: KategoriInfo? { store.kategorier.first { $0.id == kategoriId } }
    private var tilstand: String { "\(type)|\(belopTekst)|\(Fmt.iso(dato))" }

    var body: some View {
        Form {
            Section {
                Picker("Type", selection: $type) {
                    Text("Ingen mål").tag("ingen")
                    Text("Fast beløp hver måned").tag("manedlig")
                    Text("Spar opp innen en dato").tag("innen_dato")
                    Text("Hold en saldo").tag("saldo")
                }
                .pickerStyle(.inline)
                .labelsHidden()
            } footer: {
                switch type {
                case "manedlig": Text("For regninger og lommepenger: samme beløp hver måned.")
                case "innen_dato": Text("For sanne utgifter som jul, ferie og forsikring: appen regner ut hvor mye du må sette av hver måned.")
                case "saldo": Text("For buffer: hold alltid minst dette beløpet i kategorien.")
                default: EmptyView()
                }
            }
            if type != "ingen" {
                Section {
                    TextField("Beløp", text: $belopTekst).keyboardType(.decimalPad)
                    if type == "innen_dato" {
                        DatePicker("Innen", selection: $dato, displayedComponents: .date)
                    }
                }
            }
        }
        .navigationTitle("Mål")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) { Button("Lagre") { lagre() }.disabled(belopMangler) }
        }
        .onAppear {
            if let i = info, start == nil {
                type = i.mal_type ?? "ingen"
                if let b = i.mal_belop { belopTekst = String(format: "%.0f", b); vistBelop = belopTekst }
                if let d = i.mal_dato.flatMap(Fmt.dag) { dato = d }
            }
            if start == nil { start = tilstand }
        }
        // Tilbake uten Lagre lagret ingenting før (gk-budsjett-39): nå lagres endringen når skjermen lukkes
        .onDisappear { if !lagretAlt, tilstand != start, !belopMangler { lagre(lukk: false) } }
    }

    /// Valgt måltype uten gyldig beløp: Lagre er av (før ble målet slettet stille).
    private var belopMangler: Bool { type != "ingen" && tolkBelop(belopTekst) == nil }

    /// Lukker med en gang og lagrer i bakgrunnen (før hang skjermen til nettet svarte).
    private func lagre(lukk: Bool = true) {
        guard let i = info, !belopMangler else { return }
        lagretAlt = true
        var b: [String: Any] = ["id": i.id, "navn": i.navn, "gruppe_id": jsonVerdi(i.gruppe_id), "skjult": i.skjult,
                                "sortering": i.sortering ?? 0, "notat": jsonVerdi(i.notat)]
        if type == "ingen" {
            b["mal_type"] = NSNull(); b["mal_belop"] = NSNull(); b["mal_dato"] = NSNull()
        } else {
            b["mal_type"] = type
            b["mal_belop"] = (belopTekst == vistBelop ? i.mal_belop : nil) ?? tolkBelop(belopTekst) ?? 0
            b["mal_dato"] = jsonVerdi(type == "innen_dato" ? Fmt.iso(dato) : nil)
        }
        let s = store
        if lukk { dismiss() }
        // Gjennom køen, så målet ikke går tapt uten nett når skjermen alt er lukket (kontroll 2026-12-22-ko-budsjett-3)
        Task { if await s.skriv("kategori_lagre", b), s.ko.isEmpty { await s.last() } }
    }
}
