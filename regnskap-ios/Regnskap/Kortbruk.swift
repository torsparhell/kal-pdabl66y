import SwiftUI

/// Hvilket kort på foreningens kortkonto som ble brukt, og hvem som hadde det (Tor 10.12.2026).
/// Bankteksten har de fire siste sifrene («VISA VARE *3668 …»). Kortholderne står i tabellen regnskap_kort med
/// historikk: bytter Tor navn på en kortholder senere, gjelder det fra den dagen; retter han innen 30 dager etter
/// at navnet ble satt, gjelder rettingen bakover (regelen ligger i rpc regnskap_kort_sett).
/// Hentes én gang og huskes (Caches/kort-eiere-v2.json) – aldri slått opp per linje.
@MainActor
final class Kortbruk: ObservableObject {
    static let delt = Kortbruk()

    struct Periode: Codable, Hashable {
        let navn: String
        /// nil = fra starten
        let fra: String?
    }

    @Published private(set) var historikk: [String: [Periode]] = [:]
    private var hentet = false
    private let fil = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("kort-eiere-v2.json")

    private init() {
        if let d = try? Data(contentsOf: fil), let h = try? JSONDecoder().decode([String: [Periode]].self, from: d) { historikk = h }
        Task { await hent() }
    }

    func hent() async {
        guard !hentet, let d = try? await API.rpc("regnskap_kort_navn") else { return }
        hentet = true
        bruk(d)
    }

    /// Hvem som hadde kortet på datoen (ÅÅÅÅ-MM-DD)
    func eier(_ kort: String, dato: String) -> String? {
        let d = String(dato.prefix(10))
        return historikk[kort]?.last { ($0.fra ?? "") <= d }?.navn
    }

    /// Lagrer kortholderen. Tom tekst fjerner et navn som er satt de siste 30 dagene.
    func sett(_ kort: String, navn: String) async throws {
        let d = try await API.rpc("regnskap_kort_sett", ["p_siste4": kort, "p_navn": navn])
        bruk(d)
    }

    private func bruk(_ d: Data) {
        guard let h = try? JSONDecoder().decode([String: [Periode]].self, from: d) else { return }
        historikk = h
        try? d.write(to: fil, options: .atomic)
    }

    /// «3668» fra «VISA VARE *3668 09.04 …»
    nonisolated static func kort(i tekst: String) -> String? {
        guard let r = tekst.range(of: #"\*(\d{4})\b"#, options: .regularExpression) else { return nil }
        return String(tekst[r].dropFirst())
    }
}

/// Feltet i Føring-steget: hvem som hadde kortet. Lagres av seg selv mens Tor skriver (autolagring).
struct KortholderFelt: View {
    let kort: String
    let dato: String
    @ObservedObject private var k = Kortbruk.delt
    @State private var tekst = ""
    @State private var lastet = false
    @State private var feil: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label("Kortholder – kort *\(kort)", systemImage: "creditcard").font(.caption).foregroundStyle(.secondary)
            TextField("Hvem har dette kortet?", text: $tekst)
                .foregroundStyle(.tint)
                .textContentType(.name)
                .submitLabel(.done)
            if let feil { Text(feil).font(.footnote).foregroundStyle(.red) }
        }
        .padding(.vertical, 2)
        .onAppear {
            guard !lastet else { return }
            tekst = k.eier(kort, dato: dato) ?? ""
            lastet = true
        }
        .onChange(of: k.historikk) { _, _ in
            // Navnet kom fra Supabase etter at feltet ble vist – fyll ut så lenge Tor ikke har skrevet noe
            if tekst.isEmpty { tekst = k.eier(kort, dato: dato) ?? "" }
        }
        // Autolagring: lagres når Tor har sluttet å skrive
        .task(id: tekst) {
            guard lastet else { return }
            let navn = tekst.trimmingCharacters(in: .whitespaces)
            guard navn != (k.eier(kort, dato: dato) ?? "") else { return }
            try? await Task.sleep(for: .milliseconds(900))
            guard !Task.isCancelled else { return }
            do { try await k.sett(kort, navn: navn); feil = nil }
            catch { feil = "Fikk ikke lagret kortholderen: \(norskFeil(error))" }
        }
        // Går Tor ut før ventetiden er over, lagres navnet likevel (gjennomgang 12.12.2026)
        .onDisappear {
            guard lastet else { return }
            let navn = tekst.trimmingCharacters(in: .whitespaces)
            // Tomt felt lagres ikke herfra: raden kan forsvinne før navnet er hentet, og da ville navnet blitt slettet
            guard !navn.isEmpty, navn != (k.eier(kort, dato: dato) ?? "") else { return }
            let kortet = kort, modell = k
            Task { try? await modell.sett(kortet, navn: navn) }
        }
    }
}
