import SwiftUI

// Søknad om utgiftsdekning (0.25, Tor 7.12.2026).
//
// Tor: «Dette er å regne som en søknad om utgiftsdekning med alle disse linjene og hvert sitt vedlegg og alt henger
// sammen som en søknad, ett Kjøp, 1 sak til jernbanekonferanse-gruppa, 1 utbetaling.» – og: «i Brev skal det bare stå
// at det skal sendes til Fiken. Mens i Regnskap som mottar den må den da forstå det som ett kjøp.»
//
// Brev sender e-posten (skjema + kvitteringer) til Fiken som før og merker den i `regnskap_soknad`. Her vises filene
// som ÉN søknad i Innboks (de løse filene skjules), og «Registrer» lager ett ubetalt kjøp med alle linjene og alle
// vedleggene (Edge-funksjonen `regnskap-soknad`), så det betales som én utbetaling. De løse kopiene i
// Fiken-innboksen fjernes etterpå.

/// Forslaget fra `regnskap-soknad/forslag`
struct SoknadForslag: Decodable {
    struct Konto: Decodable, Hashable { let kode: String; let navn: String }
    struct Kontakt: Decodable { let id: Int; let navn: String; let kontonr: String? }
    struct Registrert: Decodable { let kjop_id: Int?; let belop: Double }
    struct Linje: Decodable, Hashable {
        var tekst: String
        let dato: String?
        var belop: Int          // øre
        let vedlegg_id: Int?
        let vedlegg_navn: String?
    }
    struct Fil: Decodable, Hashable, Identifiable { let id: Int; let navn: String }
    let navn: String
    let kontonr: String?
    let kontakt: Kontakt?
    let konto: String
    let kontoer: [Konto]
    let dato: String
    let skjema: Fil?
    var linjer: [Linje]
    let total: Int?
    let advarsler: [String]
    let vedlegg: [Fil]
    let registrert: Registrert?
}

private struct SoknadSvar: Decodable { let ok: Bool?; let kjop_id: Int?; let antall_vedlegg: Int?; let ryddet: Int?; let feil: String?; let uvisst: Bool? }

extension Store {
    /// Filer i Fiken-innboksen som hører til en søknad (vises inne i søknaden, ikke som egne bilag)
    func iSoknad(_ b: Bilag) -> Bool {
        let navn = Set(soknader.flatMap(\.filnavn).map { $0.lowercased() })
        return [b.filnavn, b.navn].compactMap { $0?.lowercased() }.contains { navn.contains($0) }
    }
    func iSoknad(epost: Epost) -> Bool { soknader.contains { $0.epost_id == epost.id } }

    func hentSoknader() async {
        // Feilen vises i banneret øverst (Prøv igjen laster på nytt) – før så Tor bare ingen søknader (gk-regnskap-3-20)
        do {
            soknader = try JSONDecoder().decode([Soknad].self, from: try await API.rpc("regnskap_soknader"))
        } catch where erAvbrutt(error) {
        } catch {
            feil = "Søknadene (regnskap_soknader) ble ikke hentet: \(norskFeil(error))"
        }
    }
}

/// Søknaden: hvem som får pengene, kontoen, én linje per utgift med kvitteringen, og «Registrer»
struct SoknadView: View {
    let soknad: Soknad
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss

    @State private var forslag: SoknadForslag?
    @State private var linjer: [SoknadForslag.Linje] = []
    @State private var konto = ""
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var feil: String?
    @State private var registrerer = false
    @State private var bekreft = false
    /// Vedlegget som er åpnet (indeks i `filer`)
    @State private var apen: ApentVedlegg?
    /// Beløpene appen fant i hvert vedlegg (vedlegg-id) og det Tor har bekreftet eller rettet (0.51)
    @State private var lesninger: [Int: BelopLesing] = [:]
    @State private var valg: [Int: BelopValg] = [:]
    /// Kjøpet er registrert: Fikens side for kjøpet åpnes i appen, så det kan legges til utbetaling (Tor 9.12.2026:
    /// «det burde ha åpnet Fiken i intern nettleser og gått rett dit») – samme side som Betal i Fiken i Brev og Kjøp
    @State private var betalSide: BetalKjop?
    @State private var ventendeMelding: String?
    /// Feil som skal vises når Fiken-arket er lukket (arket ville ellers dekket banneret)
    @State private var ventendeFeil: String?
    /// Autolagring (gk-regnskap-3-01): linjene og kontoen Tor retter overlever Tilbake. Lagrer ikke før skjemaet er lest
    /// og et eventuelt utkast er hentet inn.
    @State private var autolagrer = false

    struct BetalKjop: Identifiable { let id: Int; var regning: String? }
    struct ApentVedlegg: Identifiable { let indeks: Int; var id: Int { indeks } }

    private var sum: Int { linjer.reduce(0) { $0 + $1.belop } }
    private func kroner(_ ore: Int) -> String { kr(Double(ore) / 100) }

    var body: some View {
        List {
            if let f = forslag {
                innhold(f)
            } else if feil != nil {
                Section { Text("Søknaden er ikke lest.").foregroundStyle(.secondary) }
            } else {
                Section { HStack { ProgressView(); Text("Leser skjemaet og kvitteringene").foregroundStyle(.secondary) } }
            }
        }
        .navigationTitle("Søknad om utgiftsdekning")
        .tittelInline()
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button { bekreft = true } label: { Label("Registrer", systemImage: "checkmark") }
                    .disabled(forslag == nil || registrerer || sum <= 0 || konto.isEmpty || forslag?.registrert?.kjop_id != nil)
            }
        }
        .confirmationDialog("Registrere \(kroner(sum)) til \(forslag?.kontakt?.navn ?? forslag?.navn ?? "")?",
                            isPresented: $bekreft, titleVisibility: .visible) {
            Button("Registrer ett kjøp i Fiken") { Task { await registrer() } }
            Button("Avbryt", role: .cancel) {}
        } message: {
            Text("\(medTall(linjer.count, "linje", "linjer")) på \(konto) \(forslag?.kontoer.first { $0.kode == konto }?.navn ?? ""), \(vedleggTekst). Kjøpet blir liggende ubetalt til du betaler det – én utbetaling.")
        }
        .sheet(item: $apen) { a in
            NavigationStack {
                BelopVisning(filer: filer, indeks: a.indeks, tittel: tittel, forventet: forventet,
                             lesninger: $lesninger, valg: $valg) { id, ore in
                    for i in linjer.indices where linjer[i].vedlegg_id == id { linjer[i].belop = ore; break }
                }
            }
            .arkStorrelse()
        }
        .sheet(item: $betalSide, onDismiss: {
            if let m = ventendeMelding { store.melding = m; ventendeMelding = nil }
            if let f = ventendeFeil { store.feil = f; ventendeFeil = nil }
            store.soknader.removeAll { $0.id == soknad.id }
            Task { await store.last() }
            dismiss()
        }) { k in
            NavigationStack {
                FikenBetalingsside(kjopId: k.id, regningId: k.regning, registrertNa: true, app: "regnskap") {}
            }
        }
        .onChange(of: valg) { _, v in BelopFinner.lagre(v, soknad: soknad.message_id) }
        .onChange(of: linjer) { _, _ in autolagre() }
        .onChange(of: konto) { _, _ in autolagre() }
        // Prøv igjen leser søknaden på nytt (aldri en ny registrering – den kan ha gått gjennom). Står søknaden som
        // registrert i Fiken, viser forslaget det.
        .feilBanner($feil, sted: "regnskap søknad") { Task { await hent() } }
        .sensoryFeedback(.error, trigger: feil)
        .task { await hent() }
    }

    @ViewBuilder
    private func innhold(_ f: SoknadForslag) -> some View {
        if let r = f.registrert, r.kjop_id != nil {
            Section {
                Label("Registrert i Fiken som ett kjøp på \(kr(r.belop))", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                if let id = r.kjop_id {
                    Button("Legg til utbetaling i Fiken") { betalSide = BetalKjop(id: id, regning: nil) }
                }
            }
        }
        // Hvem som får pengene
        Section("Til") {
            LabeledContent("Navn", value: f.kontakt?.navn ?? f.navn)
            if let nr = f.kontakt?.kontonr ?? f.kontonr {
                LabeledContent("Kontonummer", value: kontonummer(nr))
            } else {
                LabeledContent("Kontonummer") { Text("Mangler").foregroundStyle(.orange) }
            }
            LabeledContent("I Fiken", value: f.kontakt == nil ? "Blir ny leverandør" : "Finnes fra før")
        }
        // Kontoen alle linjene føres på (6863 Jernbanekonferansen = «jernbanekonferanse-gruppa»)
        Section {
            if dynamicTypeSize.isAccessibilitySize {
                // Med størst skrift kuttet menyraden kontonavnet midt i: samme valg, men hele navnet synes
                Menu {
                    kontoValg(f)
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Konto").foregroundStyle(.primary)
                        Text("\(konto) \(f.kontoer.first { $0.kode == konto }?.navn ?? "")")
                            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                kontoValg(f)
            }
        } footer: {
            Text("Alle linjene føres på samme konto.")
        }
        // Én linje per utgift, med kvitteringen som hører til
        Section {
            ForEach(linjer.indices, id: \.self) { i in linjeRad(i) }
        } header: {
            Text("Linjer (\(linjer.count))")
        } footer: {
            Text("Trykk på beskrivelsen eller beløpet for å rette. Trykk på kvitteringen for å se den.")
        }
        if !advarsler(f).isEmpty {
            Section("Sjekk") {
                ForEach(advarsler(f), id: \.self) { a in
                    Label(a, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
                }
            }
        }
        Section {
            ForEach(filer.indices, id: \.self) { i in vedleggRad(i, f) }
        } header: {
            Text("Vedlegg (\(filer.count)) · \(filer.filter { valg[$0.id]?.sjekket == true }.count) av \(filer.count) sjekket")
        } footer: {
            Text("Trykk på et vedlegg for å sjekke beløpet.\nAlle legges på kjøpet, de løse kopiene i innboksen fjernes.")
        }
        sumSeksjon(f)
        if registrerer {
            Section { HStack { ProgressView(); Text("Lager kjøpet og laster opp vedleggene").foregroundStyle(.secondary) } }
        }
    }

    /// Serverens advarsler, pluss kontonummer i skjemaet som ikke er det leverandøren har i Fiken (pengene går til
    /// Fikens nummer – før ble avviket ikke vist, feiljakt 13.12.2026)
    private func advarsler(_ f: SoknadForslag) -> [String] {
        var a = f.advarsler
        let tall = { (t: String?) in (t ?? "").filter(\.isNumber) }
        let skjema = tall(f.kontonr), fiken = tall(f.kontakt?.kontonr)
        if !skjema.isEmpty, !fiken.isEmpty, skjema != fiken {
            a.append("Skjemaet har kontonummer \(kontonummer(skjema)), men leverandøren i Fiken har \(kontonummer(fiken)). Fikens nummer brukes.")
        }
        return a
    }

    private func kontoValg(_ f: SoknadForslag) -> some View {
        Picker("Konto", selection: $konto) {
            ForEach(f.kontoer, id: \.kode) { k in Text("\(k.kode) \(k.navn)").tag(k.kode) }
        }
    }

    private var vedleggTekst: String {
        switch forslag?.vedlegg.count ?? 0 {
        case 0: return "uten vedlegg"
        case 1: return "med vedlegget"
        case let n: return "alle \(n) vedleggene"
        }
    }

    private func linjeRad(_ i: Int) -> some View {
        let l = linjer[i]
        return VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                BrytendeFelt(navn: "Beskrivelse", tekst: $linjer[i].tekst)
                SoknadBelopFelt(ore: $linjer[i].belop)
            }
            HStack(spacing: 6) {
                if let d = l.dato { Text(d) }
                if let id = l.vedlegg_id, let navn = l.vedlegg_navn {
                    Button { apne(id) } label: {
                        Label(navn, systemImage: "paperclip")
                    }
                    .buttonStyle(.borderless)
                } else {
                    Label("Ingen kvittering", systemImage: "exclamationmark.circle").foregroundStyle(.orange)
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .disabled(registrerer)
    }

    // MARK: Beløpet i hvert vedlegg (0.51)

    /// Skjemaet først, så kvitteringene (samme rekkefølge som på kjøpet)
    private var filer: [SoknadForslag.Fil] {
        guard let f = forslag else { return [] }
        return (f.skjema.map { [$0] } ?? []) + f.vedlegg.filter { $0.id != f.skjema?.id }
    }

    private func erSkjema(_ fil: SoknadForslag.Fil) -> Bool { fil.id == forslag?.skjema?.id }

    /// Hva vedlegget gjelder: linja det hører til, ellers filnavnet uten endelse
    private func tittel(_ fil: SoknadForslag.Fil) -> String {
        if erSkjema(fil) { return "Skjemaet" }
        if let l = linjer.first(where: { $0.vedlegg_id == fil.id }), !l.tekst.isEmpty { return l.tekst }
        return (fil.navn as NSString).deletingPathExtension
    }

    /// Beløpet vedlegget burde vise: linja (eller linjene) det hører til, eller summen for skjemaet
    private func forventet(_ fil: SoknadForslag.Fil) -> Int? {
        if erSkjema(fil) { return forslag?.total ?? sum }
        let l = linjer.filter { $0.vedlegg_id == fil.id }
        return l.isEmpty ? nil : l.reduce(0) { $0 + $1.belop }
    }

    /// Beløpet i vedlegget: det Tor har bekreftet eller rettet, ellers det appen tror
    private func belop(_ fil: SoknadForslag.Fil) -> Int? {
        if let o = valg[fil.id]?.ore { return o }
        return lesninger[fil.id].flatMap { BelopFinner.gjett($0, forventet: forventet(fil)) }?.ore
    }

    private func apne(_ vedlegg: Int) {
        if let i = filer.firstIndex(where: { $0.id == vedlegg }) { apen = .init(indeks: i) }
    }

    private func vedleggRad(_ i: Int, _ f: SoknadForslag) -> some View {
        let fil = filer[i]
        let b = belop(fil)
        let fv = forventet(fil)
        let avvik = !erSkjema(fil) && b != nil && fv != nil && b != fv
        let sjekket = valg[fil.id]?.sjekket == true
        let bilde = ["jpg", "jpeg", "png", "heic"].contains((fil.navn as NSString).pathExtension.lowercased())
        return VStack(alignment: .leading, spacing: 4) {
            Button { apen = .init(indeks: i) } label: {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: erSkjema(fil) ? "doc.text" : bilde ? "photo" : "paperclip")
                        .foregroundStyle(.tint)
                        .frame(width: 24)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(tittel(fil)).foregroundStyle(.primary)
                        Text(erSkjema(fil) ? "Sum i skjemaet · \(fil.navn)" : fil.navn)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            
                        if avvik, let fv {
                            Text("Linja sier \(belopTekst(Double(fv) / 100))").font(.caption).foregroundStyle(.orange)
                        }
                    }
                    Spacer(minLength: 8)
                    VStack(alignment: .trailing, spacing: 2) {
                        if let b {
                            Text(belopTekst(Double(b) / 100))
                                .monospacedDigit()
                                .foregroundStyle(avvik ? Color.orange : Color.primary)
                        } else if lesninger[fil.id] == nil {
                            ProgressView().controlSize(.small)
                        } else {
                            Text("Fant ikke beløpet").font(.caption).foregroundStyle(.orange)
                        }
                        if sjekket {
                            Label("Sjekket", systemImage: "checkmark.circle.fill").font(.caption).foregroundStyle(.green)
                        } else {
                            Label("Ikke sjekket", systemImage: "circle").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            if avvik, let b {
                Button("Bruk \(belopTekst(Double(b) / 100)) på linja") {
                    for j in linjer.indices where linjer[j].vedlegg_id == fil.id { linjer[j].belop = b; break }
                }
                .font(.caption)
                .buttonStyle(.borderless)
                .padding(.leading, 36)
            }
        }
        .disabled(registrerer)
    }

    @ViewBuilder
    private func sumSeksjon(_ f: SoknadForslag) -> some View {
        let kvitteringer = filer.filter { !erSkjema($0) }
        let medBelop = kvitteringer.compactMap { belop($0) }
        let kvSum = medBelop.reduce(0, +)
        let mangler = kvitteringer.count - medBelop.count
        let skjema = f.skjema.flatMap { belop($0) } ?? f.total
        Section {
            LabeledContent("Kvitteringene til sammen") { Text(kroner(kvSum)).monospacedDigit() }
            LabeledContent("Linjene") { Text(kroner(sum)).monospacedDigit() }
            if let skjema {
                LabeledContent("Skjemaet sier") {
                    Text(kroner(skjema)).monospacedDigit().foregroundStyle(skjema == sum ? Color.primary : Color.orange)
                }
            }
            if mangler == 0, !kvitteringer.isEmpty {
                if kvSum != sum {
                    let diff = kvSum - sum
                    let hvem = kvitteringer.first { belop($0) != nil && forventet($0) != nil && belop($0) != forventet($0) }
                    LabeledContent {
                        if let hvem { Text(tittel(hvem)).font(.caption).foregroundStyle(.orange) }
                    } label: {
                        Label("Kvitteringene er \(kroner(abs(diff))) \(diff < 0 ? "lavere" : "høyere")",
                              systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
                    }
                } else if skjema == nil || skjema == sum {
                    Label("Kvitteringene, linjene og skjemaet stemmer", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                }
            }
        } header: {
            Text("Sum")
        } footer: {
            if mangler > 0 {
                Text("\(mangler) vedlegg uten beløp er ikke med i summen av kvitteringene.")
            }
        }
    }

    /// Leser beløpene i vedleggene på telefonen, to om gangen (gratis, huskes til neste gang)
    private func lesBelop() async {
        for fil in filer where lesninger[fil.id] == nil {
            if let l = BelopFinner.lagret(vedlegg: fil.id) { lesninger[fil.id] = l }
        }
        let ko = filer.filter { lesninger[$0.id] == nil }
        var i = 0
        while i < ko.count, !Task.isCancelled {
            let del = Array(ko[i..<min(i + 2, ko.count)])
            i += del.count
            await withTaskGroup(of: (Int, BelopLesing).self) { g in
                for fil in del {
                    g.addTask { @MainActor in
                        guard let data = try? await FilHenter.hent(bilag: nil, vedlegg: fil.id, navn: fil.navn) else {
                            return (fil.id, BelopLesing(funn: []))
                        }
                        let sider = await BelopFinner.sider(await data.lesData(), type: data.type)
                        let l = await BelopFinner.les(sider)
                        if !sider.isEmpty { BelopFinner.lagre(l, vedlegg: fil.id) }
                        return (fil.id, l)
                    }
                }
                for await (id, l) in g where lesninger[id] == nil { lesninger[id] = l }
            }
        }
    }

    // MARK: Autolagring (gk-regnskap-3-01) – samme lager som føringssiden (Autolagring)

    private var autolagringId: String { "soknad-v1:\(soknad.message_id)" }

    /// Linjene lagres per plass (tekst og beløp) sammen med antallet, så et utkast bare brukes på samme søknad
    private func autolagre() {
        guard autolagrer, let f = forslag else { return }
        // Likt det serveren foreslo: ingen retting å ta vare på (ellers kunne et gammelt forslag vinne over et bedre senere)
        guard linjer != f.linjer || konto != f.konto else { Autolagring.slett(autolagringId); return }
        var felt = ["konto": konto, "antall": String(linjer.count)]
        for (i, l) in linjer.enumerated() { felt["t\(i)"] = l.tekst; felt["b\(i)"] = String(l.belop) }
        Autolagring.lagre(autolagringId, felt)
    }

    private func hentAutolagret() {
        guard let f = Autolagring.hent(autolagringId) else { return }
        if let k = f["konto"], !k.isEmpty, forslag?.kontoer.contains(where: { $0.kode == k }) == true { konto = k }
        guard f["antall"].flatMap(Int.init) == linjer.count else { return }
        for i in linjer.indices {
            if let t = f["t\(i)"] { linjer[i].tekst = t }
            if let b = f["b\(i)"].flatMap(Int.init) { linjer[i].belop = b }
        }
    }

    private func kontonummer(_ s: String) -> String {
        let d = s.filter(\.isNumber)
        guard d.count == 11 else { return s }
        return "\(d.prefix(4)) \(d.dropFirst(4).prefix(2)) \(d.suffix(5))"
    }

    private func hent() async {
        feil = nil
        do {
            let f = try JSONDecoder().decode(SoknadForslag.self, from: try await API.soknad("forslag", ["message_id": soknad.message_id]))
            forslag = f
            autolagrer = false
            linjer = f.linjer
            konto = f.konto
            if f.registrert?.kjop_id == nil { hentAutolagret() } else { Autolagring.slett(autolagringId) }
            valg = BelopFinner.valg(soknad: soknad.message_id)
            // Først når onChange for innlastingen er kjørt, så det serveren foreslo ikke lagres som Tors retting
            Task { autolagrer = true }
            Task { await lesBelop() }
        } catch {
            feil = norskFeil(error)
        }
    }

    private func registrer() async {
        guard let f = forslag, !registrerer else { return }
        feil = nil
        registrerer = true
        defer { registrerer = false }
        var body: [String: Any] = [
            "message_id": soknad.message_id, "konto": konto, "dato": f.dato,
            "navn": f.kontakt?.navn ?? f.navn, "kontonr": f.kontakt?.kontonr ?? f.kontonr ?? "",
            "linjer": linjer.map { ["tekst": $0.tekst, "belop": $0.belop, "vedlegg_id": $0.vedlegg_id.map { $0 as Any } ?? NSNull()] },
        ]
        if let k = f.kontakt { body["kontakt_id"] = k.id }
        do {
            let s = try JSONDecoder().decode(SoknadSvar.self, from: try await API.soknad("registrer", body, timeout: 180))
            guard s.ok == true else { feil = "Fiken (regnskap-soknad) tok ikke imot søknaden: \(s.feil ?? "ingen forklaring")"; return }
            Autolagring.slett(autolagringId)
            let melding = "Registrert som ett kjøp på \(kroner(sum))."
            guard let id = s.kjop_id else {
                store.melding = melding
                store.soknader.removeAll { $0.id == soknad.id }
                await store.last()
                dismiss()
                return
            }
            // Husk regningen, så Regnskap ser hva som venter på godkjenning, og åpne Fikens side for kjøpet.
            // Melding og omlasting venter til arket lukkes – ellers lukker varselet arket (som i Kjøp).
            var regning: String?
            do {
                let d = try await API.rpc("regnskap_regning_ny", [
                    "p_kjop_id": id, "p_message_id": "", "p_emne": "Søknad om utgiftsdekning",
                    "p_leverandor": f.kontakt?.navn ?? f.navn, "p_belop": Double(sum) / 100,
                    "p_forfall": f.dato, "p_filnavn": "Søknad (\(f.vedlegg.count) vedlegg)"])
                regning = (try? JSONSerialization.jsonObject(with: d, options: [.fragmentsAllowed])) as? String
            } catch {
                // Kjøpet er registrert, men regningen kom ikke i «Regninger å betale» – si det i banneret (gk-regnskap-3-20)
                ventendeFeil = "Kjøpet er registrert i Fiken, men databasen (regnskap_regning_ny) la det ikke i «Regninger å betale»: \(norskFeil(error))"
            }
            ventendeMelding = melding
            betalSide = BetalKjop(id: id, regning: regning)
        } catch {
            // Tidsavbrudd eller serverfeil: Fiken kan ha registrert kjøpet – aldri be om et nytt trykk uten sjekk (feiljakt 12.12, funn 7)
            feil = FikenWeb.uklart(error) ? "Uvisst om søknaden ble registrert. Sjekk Kjøp i Fiken før du prøver igjen." : norskFeil(error)
        }
    }
}

/// Raden i Innboks
struct SoknadRad: View {
    let soknad: Soknad
    var body: some View {
        Rad(tittel: soknad.tittel,
            under: "Søknad om utgiftsdekning · \(soknad.filnavn.count) vedlegg" + (soknad.emne.map { " · \($0)" } ?? ""),
            dato: datoTekst(soknad.dato ?? soknad.sendt_at),
            ikon: "doc.on.doc",
            underLinjer: nil)
    }
}


/// Beløpsfeltet på en søknadslinje. Teksten er feltets egen mens Tor skriver – før ble den formatert på nytt for hvert
/// tastetrykk («12,» ble «12,00»), så det gikk ikke an å skrive normalt (feiljakt 13.12.2026). Samme utseende som før.
private struct SoknadBelopFelt: View {
    @Binding var ore: Int
    @State private var tekst = ""
    @FocusState private var skriver: Bool

    var body: some View {
        TextField("", text: $tekst, prompt: Text("0,00"))
            .tastatur(.desimal)
            .multilineTextAlignment(.trailing)
            .monospacedDigit()
            .frame(maxWidth: 110)
            .focused($skriver)
            .onAppear { tekst = belopTekst(Double(ore) / 100) }
            .onChange(of: tekst) { _, ny in
                if skriver, let v = tolkBelop(ny) { ore = Int((v * 100).rounded()) }
            }
            .onChange(of: skriver) { _, na in if !na { tekst = belopTekst(Double(ore) / 100) } }
            .onChange(of: ore) { _, _ in if !skriver { tekst = belopTekst(Double(ore) / 100) } }
    }
}
