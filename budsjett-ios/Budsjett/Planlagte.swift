import SwiftUI

// FORSLAG (grenen forslag/budsjett-planlagte, 20.12.2026 – ikke slått sammen før Tor sier ja):
// Planlagte og gjentakende transaksjoner som i YNAB («Scheduled»). Lagres foreløpig på telefonen
// (UserDefaults). Når datoen kommer, lages en vanlig transaksjon gjennom «transaksjon_lagre» – samme vei
// som når Tor skriver en selv – og neste dato flyttes frem. Ikke synket til Mac eller serveren ennå:
// sier Tor ja, bør listen flyttes til budsjett-funksjonen (egen tabell) så Mac får den samme.

enum Gjentakelse: String, Codable, CaseIterable, Identifiable {
    case aldri, ukentlig, annenhver, manedlig, kvartal, arlig
    var id: String { rawValue }
    var navn: String {
        switch self {
        case .aldri: return "Én gang"
        case .ukentlig: return "Hver uke"
        case .annenhver: return "Annenhver uke"
        case .manedlig: return "Hver måned"
        case .kvartal: return "Hvert kvartal"
        case .arlig: return "Hvert år"
        }
    }
    func neste(etter d: Date) -> Date? {
        let c = Calendar(identifier: .gregorian)
        switch self {
        case .aldri: return nil
        case .ukentlig: return c.date(byAdding: .day, value: 7, to: d)
        case .annenhver: return c.date(byAdding: .day, value: 14, to: d)
        case .manedlig: return c.date(byAdding: .month, value: 1, to: d)
        case .kvartal: return c.date(byAdding: .month, value: 3, to: d)
        case .arlig: return c.date(byAdding: .year, value: 1, to: d)
        }
    }
}

struct Planlagt: Codable, Identifiable, Hashable {
    var id = UUID().uuidString.lowercased()
    var kontoId: String
    var belop: Double
    var motpart: String
    var kategoriId: String?
    var notat: String = ""
    var neste: Date
    var gjentakelse: Gjentakelse = .manedlig
}

@MainActor
final class PlanlagteLager: ObservableObject {
    static let shared = PlanlagteLager()
    private static let nokkel = "budsjett.planlagte"
    @Published var alle: [Planlagt] = [] { didSet { skriv() } }
    @Published var nyligSlettet: Planlagt?

    init() {
        if let d = UserDefaults.standard.data(forKey: Self.nokkel),
           let liste = try? JSONDecoder().decode([Planlagt].self, from: d) { alle = liste }
    }
    private func skriv() {
        if let d = try? JSONEncoder().encode(alle) { UserDefaults.standard.set(d, forKey: Self.nokkel) }
    }

    var sortert: [Planlagt] { alle.sorted { $0.neste < $1.neste } }

    func lagre(_ p: Planlagt) {
        if let i = alle.firstIndex(where: { $0.id == p.id }) { alle[i] = p } else { alle.append(p) }
    }

    func slett(_ p: Planlagt) {
        alle.removeAll { $0.id == p.id }
        withAnimation { nyligSlettet = p }
        Task {
            try? await Task.sleep(for: .seconds(6))
            if nyligSlettet?.id == p.id { withAnimation { nyligSlettet = nil } }
        }
    }

    func angre() {
        guard let p = nyligSlettet else { return }
        lagre(p)
        withAnimation { nyligSlettet = nil }
    }

    /// Lager transaksjonene som har forfalt (også flere ganger, om appen ikke er åpnet på en stund).
    /// Datoen flyttes bare frem når serveren har tatt imot, så ingenting går tapt uten nett.
    func kjorForfalte(_ store: Store) async {
        let idag = Calendar(identifier: .gregorian).startOfDay(for: Date())
        var laget = false
        for p in alle where p.neste <= idag {
            var gjeldende: Planlagt? = p
            var runder = 0
            while var q = gjeldende, q.neste <= idag, runder < 24 {
                runder += 1
                let f: [String: Any] = [
                    "konto_id": q.kontoId, "dato": Fmt.iso(q.neste), "belop": q.belop,
                    "motpart": jsonVerdi(q.motpart.isEmpty ? nil : q.motpart),
                    "notat": jsonVerdi(q.notat.isEmpty ? nil : q.notat),
                    "tekst": NSNull(),
                    "kategori_id": jsonVerdi(q.kategoriId), "overforing_konto_id": NSNull(),
                    "deler": [[String: Any]](),
                ]
                guard await store.lagre(f) else { return }
                laget = true
                if let n = q.gjentakelse.neste(etter: q.neste) {
                    q.neste = n
                    lagre(q)
                    gjeldende = q
                } else {
                    alle.removeAll { $0.id == q.id }
                    gjeldende = nil
                }
            }
        }
        if laget { await store.last() }
    }
}

/// Lista over planlagte transaksjoner (Innstillinger → Planlagte)
struct PlanlagteView: View {
    @EnvironmentObject var store: Store
    @ObservedObject private var lager = PlanlagteLager.shared
    @State private var redigerer: Planlagt?

    var body: some View {
        List {
            if lager.alle.isEmpty {
                ContentUnavailableView("Ingen planlagte", systemImage: "calendar.badge.clock",
                                       description: Text("Husleie, strøm og lønn kan legges inn her. De føres av seg selv på datoen."))
            }
            ForEach(lager.sortert) { p in
                Button { redigerer = p } label: { rad(p) }
                    .buttonStyle(.plain)
                    .swipeActions { Button("Slett", role: .destructive) { lager.slett(p) } }
                    .contextMenu {
                        Button { redigerer = p } label: { Label("Endre", systemImage: "pencil") }
                        Button(role: .destructive) { lager.slett(p) } label: { Label("Slett", systemImage: "trash") }
                    }
            }
        }
        .navigationTitle("Planlagte")
        .toolbar {
            ToolbarItem(placement: .bottomBar) {
                Button {
                    let konto = store.oversikt?.kontoer.first { $0.pa_budsjett }?.id ?? ""
                    redigerer = Planlagt(kontoId: konto, belop: 0, motpart: "", neste: Date())
                } label: { Label("Ny planlagt", systemImage: "plus") }
                .buttonStyle(.borderedProminent)
            }
        }
        .overlay(alignment: .bottom) {
            if let p = lager.nyligSlettet {
                HStack(spacing: 12) {
                    Text("\(p.motpart.isEmpty ? "Planlagt" : p.motpart) slettet").font(.subheadline)
                    Button("Angre") { lager.angre() }.font(.subheadline.bold()).frame(minHeight: 44)
                }
                .padding(.horizontal, 18)
                .glassEffect(.regular.interactive(), in: .capsule)
                .padding(.bottom, 8)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .sheet(item: $redigerer) { p in PlanlagtEditor(planlagt: p) }
    }

    private func rad(_ p: Planlagt) -> some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(p.motpart.isEmpty ? "Uten navn" : p.motpart).font(.body.weight(.medium))
                Text(store.kategoriNavn(p.kategoriId) ?? "Uten kategori")
                    .font(.subheadline).foregroundStyle(.secondary)
                Text("\(Fmt.kortDato(Fmt.iso(p.neste))) · \(p.gjentakelse.navn)")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Text(Fmt.belop(p.belop, presis: true))
                .monospacedDigit()
                .foregroundStyle(p.belop < 0 ? Color.primary : Color.green)
        }
        .contentShape(Rectangle())
    }
}

/// Ny eller endret planlagt transaksjon. Eksisterende autolagres; ny lagres med «Legg til» (Avbryt forkaster).
struct PlanlagtEditor: View {
    @EnvironmentObject var store: Store
    @ObservedObject private var lager = PlanlagteLager.shared
    @Environment(\.dismiss) private var dismiss
    @State var planlagt: Planlagt
    @State private var ut = true
    @State private var belopTekst = ""
    @State private var valg: KategoriValg = .ingen

    private var erNy: Bool { !lager.alle.contains { $0.id == planlagt.id } }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Retning", selection: $ut) {
                        Text("Utgift").tag(true)
                        Text("Inntekt").tag(false)
                    }
                    .pickerStyle(.segmented)
                    TextField("Beløp", text: $belopTekst)
                        .keyboardType(.decimalPad)
                        .font(.title2.monospacedDigit())
                    TextField("Betalt til / fra", text: $planlagt.motpart)
                }
                Section {
                    Picker("Konto", selection: $planlagt.kontoId) {
                        ForEach(store.oversikt?.kontoer ?? []) { k in Text(k.navn).tag(k.id) }
                    }
                    NavigationLink {
                        KategoriVelger(valg: $valg, kontoId: planlagt.kontoId)
                    } label: {
                        LabeledContent("Kategori") { Text(valg.tekst(store)).foregroundStyle(.secondary) }
                    }
                }
                Section {
                    DatePicker("Neste gang", selection: $planlagt.neste, displayedComponents: .date)
                    Picker("Gjentas", selection: $planlagt.gjentakelse) {
                        ForEach(Gjentakelse.allCases) { g in Text(g.navn).tag(g) }
                    }
                }
                Section { TextField("Notat", text: $planlagt.notat, axis: .vertical) }
                if !erNy {
                    Section {
                        Button("Slett planlagt transaksjon", role: .destructive) {
                            lager.slett(planlagt)
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle(erNy ? "Ny planlagt" : "Planlagt")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if erNy {
                    ToolbarItem(placement: .cancellationAction) { Button("Avbryt") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Legg til") { oppdater(); lager.lagre(planlagt); dismiss() }
                            .disabled(tolkBelop(belopTekst) == nil || planlagt.kontoId.isEmpty)
                    }
                }
            }
            .onAppear {
                ut = planlagt.belop <= 0
                belopTekst = planlagt.belop == 0 ? "" : String(format: "%.2f", abs(planlagt.belop))
                    .replacingOccurrences(of: ".", with: ",")
                if let k = planlagt.kategoriId { valg = .kategori(k) }
            }
            // Autolagring for eksisterende (regel 7.12.2026: ingenting går tapt om du lukker arket)
            .onDisappear { if !erNy { oppdater(); lager.lagre(planlagt) } }
        }
    }

    private func oppdater() {
        if let b = tolkBelop(belopTekst) { planlagt.belop = ut ? -abs(b) : abs(b) }
        if case .kategori(let id) = valg { planlagt.kategoriId = id } else { planlagt.kategoriId = nil }
    }
}
