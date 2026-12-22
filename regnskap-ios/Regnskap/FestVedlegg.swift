import SwiftUI

// «Fest på ført kjøp» (0.49, Tor 8.12.2026: «de vedleggene som er i Innboks som bare er å huke av for å koble de til
// et eksisterende Kjøp burde ha en egen flise på forsiden»). Hvilket kjøp hvert bilag hører til står i
// regnskap_innboks_forklaring.fest_kjop_id. Festing = edge regnskap «vedlegg_kjop», så «slett_innboks».

/// Alle bilag som skal på samme kjøp (f.eks. tre filer fra én reiseregning)
struct FestGruppe: Identifiable, Hashable {
    let kjop: FestKjop
    let bilag: [Bilag]
    var id: Int { kjop.id }

    /// Forklaringen før tankestreken («Ørepropper Tommy 800 kr»), ellers filnavnet
    var tittel: String {
        let f = bilag.first?.forklaring?.components(separatedBy: " – ").first?
            .replacingOccurrences(of: "Ekstra vedlegg: ", with: "")
        let t = (f?.isEmpty == false ? f : nil) ?? bilag.first?.tittel ?? "Bilag"
        return bilag.count > 1 ? "\(t) · \(bilag.count) filer" : t
    }
    var kjopTekst: String {
        var d = ""
        if let dt = Tolker.dato(kjop.dato) { let c = Calendar.current.dateComponents([.day, .month], from: dt); d = "\(c.day ?? 0).\(c.month ?? 0) " }
        let t = (kjop.tekst ?? "").trimmingCharacters(in: .whitespaces)
        let hva = kjop.bilag == true ? "føringen" : "kjøpet"
        return "Festes på \(hva) \(d)«\(t.isEmpty ? "Føring \(kjop.id)" : t)»" + (kjop.belop.map { " · " + kr($0) } ?? "")
    }
}

/// Bilag som er festet på kjøpet. Huskes på telefonen, så et bilag aldri festes to ganger selv om slettingen fra
/// Fiken-innboksen feilet (Tor 11.12.2026: OnRail og NLF kom tilbake og ble festet tre ganger)
enum FestetLager {
    private static let nokkel = "fest-festet-v1"
    static var alle: Set<Int> { Set(UserDefaults.standard.array(forKey: nokkel) as? [Int] ?? []) }
    static func legg(_ id: Int) { UserDefaults.standard.set(Array(alle.union([id])), forKey: nokkel) }
    /// Kjøp som venter på angre-fristen – skjult også om siden lukkes og åpnes igjen før festingen er gjort
    @MainActor static var venter: Set<Int> = []
}

extension Store {
    var festGrupper: [FestGruppe] {
        let festet = FestetLager.alle
        let med = data.innboks.filter { $0.fest_kjop != nil && !festet.contains($0.document_id) }
        return Dictionary(grouping: med, by: { $0.fest_kjop!.id })
            .compactMap { _, b in b.first?.fest_kjop.map { FestGruppe(kjop: $0, bilag: b) } }
            .sorted { ($0.kjop.dato ?? "", $0.id) < ($1.kjop.dato ?? "", $1.id) }
    }
}

struct FestVedleggView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var systemLukk
    @Environment(\.lukkSide) private var lukkSide
    private func lukk() { if let lukkSide { lukkSide() } else { systemLukk() } }
    @State private var valgt: Set<Int> = []
    @State private var startet = false
    @State private var fester = false
    @State private var ferdig = 0
    @State private var vis: FestGruppe?
    /// Kjøp som venter på at angre-fristen går ut: tatt ut av lista, men ikke festet ennå (gjennomgang 21.12.2026)
    @State private var venter: Set<Int> = []

    private var grupper: [FestGruppe] { store.festGrupper.filter { !venter.contains($0.id) && !FestetLager.venter.contains($0.id) } }

    var body: some View {
        List {
            Section {
                ForEach(grupper) { g in rad(g) }
            } footer: {
                Text("Kjøpene er alt ført i Fiken. Huk av og trykk Fest – vedleggene legges på kjøpet og fjernes fra Fiken-innboksen. Trykk på en rad for å se bilaget.")
            }
            if grupper.isEmpty {
                ContentUnavailableView("Alt er festet", systemImage: "paperclip")
                    .listRowBackground(Color.clear)
            }
        }
        .navigationTitle("Fest på ført kjøp")
        // Dra ned henter innboksen på nytt (gjennomgang 21.12.2026)
        .oppdaterbar { await store.last() }
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button { Task { await fest() } } label: {
                    if fester { ProgressView() } else { Label("Fest \(valgt.count)", systemImage: "paperclip") }
                }
                .disabled(valgt.isEmpty || fester)
            }
        }
        .sheet(item: $vis) { g in FestForhandsvisning(gruppe: g).arkStorrelse() }
        .sensoryFeedback(.success, trigger: ferdig)
        .sensoryFeedback(.selection, trigger: valgt)
        .onAppear {
            // Alle er huket av fra start (Tor valgte skissen 8.12.2026)
            if !startet { valgt = Set(grupper.map(\.id)); startet = true }
        }
    }

    private func rad(_ g: FestGruppe) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Button {
                if valgt.contains(g.id) { valgt.remove(g.id) } else { valgt.insert(g.id) }
            } label: {
                Image(systemName: valgt.contains(g.id) ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(valgt.contains(g.id) ? Color.green : Color.secondary)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(valgt.contains(g.id) ? "Avhuket" : "Ikke avhuket")
            Button { vis = g } label: {
                // Felles bilagsrad (Tor 13.12.2026), med kjøpet det festes på under
                Group {
                    if let b = g.bilag.first {
                        BilagRad(b: BilagVis.fra(b)) {
                            if g.bilag.count > 1 {
                                Text("\(g.bilag.count) filer").font(.footnote).foregroundStyle(.secondary)
                            }
                            Label(g.kjopTekst, systemImage: "paperclip").font(.footnote).foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    } else {
                        Text(g.tittel)
                    }
                }
                .foregroundStyle(.primary)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .listRowInsets(EdgeInsets(top: 4, leading: 4, bottom: 4, trailing: 16))
    }

    /// Fest: radene forsvinner med en gang og angre-boblen vises. Selve festingen (og fjerningen fra Fiken-innboksen,
    /// som ikke kan angres) skjer først når fristen i boblen er ute – Angre legger radene tilbake (gjennomgang 21.12.2026)
    private func fest() async {
        let valgte = grupper.filter { valgt.contains($0.id) }
        guard !valgte.isEmpty else { return }
        let ider = Set(valgte.map(\.id))
        let antall = valgte.reduce(0) { $0 + $1.bilag.count }
        FestetLager.venter.formUnion(ider)
        withAnimation { venter.formUnion(ider); valgt.subtract(ider) }
        ferdig += 1
        store.vis(Store.Angre(tekst: antall == 1 ? "1 bilag festes på kjøpet" : "\(antall) bilag festes på kjøpene", handling: {
            await MainActor.run {
                FestetLager.venter.subtract(ider)
                withAnimation { venter.subtract(ider); valgt.formUnion(ider) }
            }
        }, utfor: {
            await utforFest(valgte)
        }))
        if grupper.isEmpty { lukk() }
    }

    private func utforFest(_ valgte: [FestGruppe]) async {
        fester = true
        defer { fester = false }
        var feilet: [String] = []
        for g in valgte {
            var ok = true
            for b in g.bilag where !FestetLager.alle.contains(b.document_id) {
                do {
                    // Innbetalinger og frie føringer festes på posteringen (bilag_id), kjøp på kjøpet (0.81)
                    let mål: [String: Any] = g.kjop.bilag == true ? ["bilag_id": g.kjop.id] : ["kjop_id": g.kjop.id]
                    _ = try await API.funksjon("vedlegg_kjop", mål.merging(["document_id": b.document_id]) { a, _ in a })
                    FestetLager.legg(b.document_id)
                } catch {
                    ok = false
                    feilet.append("Fikk ikke festet \(b.tittel): \(norskFeil(error))")
                    continue
                }
                // Festet. Feiler slettingen, sier vi fra – bilaget festes likevel ikke på nytt (11.12.2026)
                do { _ = try await API.funksjon("slett_innboks", ["document_id": b.document_id]) }
                catch {
                    feilet.append("\(b.tittel) er festet, men ble ikke fjernet fra Fiken-innboksen: \(norskFeil(error))")
                }
            }
            // Det som feilet kommer tilbake i lista, huket av, så Tor kan trykke Fest igjen (8.12.2026)
            if !ok { valgt.insert(g.id) }
        }
        await store.last()
        venter.subtract(valgte.map(\.id))
        FestetLager.venter.subtract(valgte.map(\.id))
        // Feilen som banner øverst (appens felles banner, lagres i app_feil) – siden kan være lukket nå
        if !feilet.isEmpty { store.feil = feilet.joined(separator: "\n") }
    }
}

/// Bilaget og kjøpet det festes på (én fil om gangen når det er flere)
private struct FestForhandsvisning: View {
    let gruppe: FestGruppe
    @Environment(\.dismiss) private var lukk
    @State private var fil = 0

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(gruppe.kjopTekst).font(.subheadline).foregroundStyle(.secondary)
                    if gruppe.bilag.count > 1 {
                        Picker("Fil", selection: $fil) {
                            ForEach(gruppe.bilag.indices, id: \.self) { i in Text("Fil \(i + 1)").tag(i) }
                        }
                        .pickerStyle(.segmented)
                    }
                }
                .padding()
                let b = gruppe.bilag[min(fil, gruppe.bilag.count - 1)]
                // Samme bilagsvisning med beløpsrammen som Innboks og banklinja (Tor 17.12.2026)
                InnboksBilagVisning(dokument: b.document_id, navn: b.tittel, visLukk: false).id(b.document_id)
            }
            .navigationTitle(gruppe.tittel)
            .tittelInline()
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Lukk") { lukk() } } }
        }
    }
}
