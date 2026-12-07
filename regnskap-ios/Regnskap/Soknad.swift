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

/// En e-post Brev har sendt til Fiken som søknad (RPC `regnskap_soknader`)
struct Soknad: Codable, Identifiable, Hashable {
    var message_id: String
    var epost_id: String?
    var emne: String?
    var person: String?
    var filnavn: [String]
    var sendt_at: String?
    var dato: String?
    var belop: Double?
    var id: String { message_id }
    var tittel: String { person?.isEmpty == false ? person! : (emne ?? "Søknad") }
}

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

private struct SoknadSvar: Decodable { let ok: Bool?; let kjop_id: Int?; let antall_vedlegg: Int?; let ryddet: Int?; let feil: String? }

extension Store {
    /// Filer i Fiken-innboksen som hører til en søknad (vises inne i søknaden, ikke som egne bilag)
    func iSoknad(_ b: Bilag) -> Bool {
        let navn = Set(soknader.flatMap(\.filnavn).map { $0.lowercased() })
        return [b.filnavn, b.navn].compactMap { $0?.lowercased() }.contains { navn.contains($0) }
    }
    func iSoknad(epost: Epost) -> Bool { soknader.contains { $0.epost_id == epost.id } }

    func hentSoknader() async {
        guard let d = try? await API.rpc("regnskap_soknader"),
              let s = try? JSONDecoder().decode([Soknad].self, from: d) else { return }
        soknader = s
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
    @State private var feil: String?
    @State private var registrerer = false
    @State private var bekreft = false
    @State private var visFil: SoknadForslag.Fil?

    private var sum: Int { linjer.reduce(0) { $0 + $1.belop } }
    private func kroner(_ ore: Int) -> String { kr(Double(ore) / 100) }

    var body: some View {
        List {
            if let f = forslag {
                innhold(f)
            } else if let feil {
                Section {
                    Label(feil, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    Button("Prøv igjen") { Task { await hent() } }
                }
            } else {
                Section { HStack { ProgressView(); Text("Leser skjemaet og kvitteringene …").foregroundStyle(.secondary) } }
            }
        }
        .navigationTitle("Søknad om utgiftsdekning")
        .navigationBarTitleDisplayMode(.inline)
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
            Text("\(linjer.count) linjer på \(konto) \(forslag?.kontoer.first { $0.kode == konto }?.navn ?? ""), alle \(forslag?.vedlegg.count ?? 0) vedleggene. Kjøpet blir liggende ubetalt til du betaler det – én utbetaling.")
        }
        .sheet(item: $visFil) { fil in
            NavigationStack {
                FilVisning(vedlegg: fil.id, navn: fil.navn)
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Lukk") { visFil = nil } } }
            }
        }
        .sensoryFeedback(.error, trigger: feil)
        .task { await hent() }
    }

    @ViewBuilder
    private func innhold(_ f: SoknadForslag) -> some View {
        if let r = f.registrert, r.kjop_id != nil {
            Section {
                Label("Registrert i Fiken som ett kjøp på \(kr(r.belop))", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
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
            Picker("Konto", selection: $konto) {
                ForEach(f.kontoer, id: \.kode) { k in Text("\(k.kode) \(k.navn)").tag(k.kode) }
            }
        } footer: {
            Text("Alle linjene føres på samme konto.")
        }
        // Én linje per utgift, med kvitteringen som hører til
        Section {
            ForEach(linjer.indices, id: \.self) { i in linjeRad(i) }
            HStack {
                Text("Sum").bold()
                Spacer()
                Text(kroner(sum)).bold().monospacedDigit()
            }
            if let total = f.total, total != sum {
                LabeledContent("Skjemaet sier") { Text(kroner(total)).foregroundStyle(.orange).monospacedDigit() }
            }
        } header: {
            Text("Linjer (\(linjer.count))")
        } footer: {
            Text("Trykk på beskrivelsen eller beløpet for å rette. Trykk på kvitteringen for å se den.")
        }
        if !f.advarsler.isEmpty {
            Section("Sjekk") {
                ForEach(f.advarsler, id: \.self) { a in
                    Label(a, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
                }
            }
        }
        Section {
            if let s = f.skjema {
                Button { visFil = s } label: { Label(s.navn, systemImage: "doc.text") }
            }
            ForEach(f.vedlegg.filter { $0.id != f.skjema?.id }, id: \.id) { v in
                Button { visFil = v } label: { Label(v.navn, systemImage: "paperclip") }
            }
        } header: {
            Text("Vedlegg (\(f.vedlegg.count))")
        } footer: {
            Text("Alle legges på kjøpet, nummerert: 1 søknaden, så kvitteringene i samme rekkefølge som linjene. De løse kopiene i Fiken-innboksen fjernes etterpå.")
        }
        if registrerer {
            Section { HStack { ProgressView(); Text("Lager kjøpet og laster opp vedleggene …").foregroundStyle(.secondary) } }
        }
        if let feil {
            Section { Label(feil, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red) }
        }
    }

    private func linjeRad(_ i: Int) -> some View {
        let l = linjer[i]
        return VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                TextField("Beskrivelse", text: $linjer[i].tekst)
                TextField("0,00", text: Binding(
                    get: { belopTekst(Double(linjer[i].belop) / 100) },
                    set: { if let v = tolkBelop($0) { linjer[i].belop = Int((v * 100).rounded()) } }))
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .monospacedDigit()
                    .frame(maxWidth: 110)
            }
            HStack(spacing: 6) {
                if let d = l.dato { Text(d) }
                if let id = l.vedlegg_id, let navn = l.vedlegg_navn {
                    Button { visFil = .init(id: id, navn: navn) } label: {
                        Label(navn, systemImage: "paperclip").lineLimit(1)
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
            linjer = f.linjer
            konto = f.konto
        } catch {
            feil = error.localizedDescription
        }
    }

    private func registrer() async {
        guard let f = forslag else { return }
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
            guard s.ok == true else { feil = s.feil ?? "Fiken tok ikke imot søknaden."; return }
            store.melding = "Registrert som ett kjøp på \(kroner(sum)) – betal det i Fiken."
            store.soknader.removeAll { $0.id == soknad.id }
            await store.last()
            dismiss()
        } catch {
            feil = error.localizedDescription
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
            ikon: "doc.on.doc")
    }
}
