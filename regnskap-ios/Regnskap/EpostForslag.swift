import SwiftUI

/// Bilag fra e-posten, funnet for ALLE banklinjene på én gang (Tor 10.12.2026: «se gjennom alle bilagene først og så
/// grupper de korrekt med en gang. Cache resultatet, ikke søk det opp linje for linje»).
/// Edge `regnskap-epostindeks` leser hver e-post med vedlegg én gang og lagrer beløp og fil-hash; SQL-funksjonen
/// `regnskap_bilag_finn` samkjører alle linjene med alle vedleggene: bare eksakt beløp, e-post 60 dager før til 20 dager
/// etter linja, ikke vedlegg som alt ligger på et kjøp eller i innboksen i Fiken, og ikke beløp der et kjøp alt er
/// registrert. Bildevedlegg leses her på telefonen (Vision, gratis). Svaret lagres i Caches/epost-forslag-v1.json.
@MainActor
final class EpostForslag: ObservableObject {
    static let delt = EpostForslag()

    struct Forslag: Codable, Identifiable, Hashable {
        let linje_id: Int
        let uid: Int
        let indekser: [Int]
        let filnavn: [String?]?
        let fra: String?
        let fra_navn: String?
        let emne: String?
        let epost_dato: String?
        let belop: Double
        let navn_treff: Bool?
        var id: Int { linje_id }
        var navn: [String] { indekser.enumerated().map { i, x in (filnavn?[safe: i] ?? nil) ?? "vedlegg-\(x + 1)" } }
        var avsender: String { (fra_navn?.isEmpty == false ? fra_navn : fra) ?? "ukjent avsender" }
        var dato: String { String((epost_dato ?? "").prefix(10)) }
    }

    @Published private(set) var forslag: [Int: Forslag] = [:]
    @Published private(set) var jobber = false
    /// Nedtellingen (Tor 10.12.2026): e-poster lest, igjen, og bilder som venter på telefonen. Lagret i Supabase,
    /// så den fortsetter der den slapp når appen åpnes igjen (og timeskjøringen leser videre i bakgrunnen).
    /// bilder_lest: bilder telefonen alt har lest – teller med i den grønne linja, så den ikke er full mens bilder venter (Tor 10.12.2026)
    struct Status: Codable, Equatable { var lest: Int; var igjen: Int?; var bilder: Int; var bilder_lest: Int? }
    @Published private(set) var status: Status?
    private let fil = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("epost-forslag-v1.json")

    private init() {
        if let d = try? Data(contentsOf: fil), let f = try? JSONDecoder().decode([Int: Forslag].self, from: d) { forslag = f }
    }

    /// Leser nye e-poster (flere runder til alt er lest), så bildene på telefonen, så henter forslagene
    func oppdater() async {
        guard !jobber else { return }
        jobber = true
        defer { jobber = false }
        await hentForslag()
        await hentStatus()
        for _ in 0..<15 {
            guard let d = try? await API.epostindeks(),
                  let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { break }
            let igjen = (j["igjen"] as? Int) ?? 0
            await hentForslag()
            await hentStatus()
            if igjen <= 0 { break }
        }
        if await lesBilder() > 0 { _ = try? await API.rpc("regnskap_epost_bilder_ferdig") }
        await hentForslag()
        await hentStatus()
    }

    func hentStatus() async {
        guard let d = try? await API.rpc("regnskap_epost_status"),
              let s = try? JSONDecoder().decode(Status.self, from: d) else { return }
        status = s
    }

    func hentForslag() async {
        guard let d = try? await API.rpc("regnskap_bilag_forslag_alle"),
              let liste = try? JSONDecoder().decode([Forslag].self, from: d) else { return }
        forslag = Dictionary(liste.map { ($0.linje_id, $0) }, uniquingKeysWith: { a, _ in a })
        if let ut = try? JSONEncoder().encode(forslag) { try? ut.write(to: fil, options: .atomic) }
    }

    /// «Ikke dette bilaget»: huskes for linja, så det ikke foreslås igjen
    func avvis(_ f: Forslag) async {
        forslag[f.linje_id] = nil
        _ = try? await API.rpc("regnskap_bilag_avvis", ["p_linje": f.linje_id, "p_uid": f.uid])
        if let ut = try? JSONEncoder().encode(forslag) { try? ut.write(to: fil, options: .atomic) }
    }

    /// Bildevedlegg (kvitteringer tatt med mobilen): leses med Apples tekstgjenkjenning og beløpene sendes tilbake
    private func lesBilder() async -> Int {
        guard let d = try? await API.rpc("regnskap_epost_bilder_ulest", ["p_antall": 25]),
              let liste = try? JSONSerialization.jsonObject(with: d) as? [[String: Any]] else { return 0 }
        var n = 0
        for b in liste {
            guard let uid = b["uid"] as? Int, let indeks = b["indeks"] as? Int else { continue }
            var belop: [Double] = []
            if let (data, _) = try? await API.mottak("epost-fil", ["uid": uid, "indeks": indeks]) {
                let navn = (b["filnavn"] as? String) ?? "bilde.jpg"
                let ext = (navn as NSString).pathExtension.lowercased()
                let tekst = await Tolker.tekst(fra: data, type: ext.isEmpty ? "jpg" : ext, qos: .utility)
                belop = Array(BilagLeser.tolk(tekst).belop.sorted(by: >).prefix(6))
            }
            _ = try? await API.rpc("regnskap_epost_vedlegg_belop", ["p_uid": uid, "p_indeks": indeks, "p_belop": belop])
            n += 1
            if var st = status, st.bilder > 0 { st.bilder -= 1; st.bilder_lest = (st.bilder_lest ?? 0) + 1; status = st }
        }
        return n
    }
}

private extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}

/// Nedtellingen øverst i Superføring (Tor 10.12.2026, valgte skissen): hvor langt gjennomgangen av e-posten har kommet.
/// Vises bare mens det er noe igjen.
struct EpostNedtelling: View {
    @ObservedObject private var ef = EpostForslag.delt

    var body: some View {
        if let s = ef.status, (s.igjen ?? 0) > 0 || s.bilder > 0 {
            let totalt = s.lest + (s.igjen ?? 0)
            // Linja og prosenten teller både e-poster og bilder, og når aldri 100 % mens noe gjenstår (Tor 10.12.2026)
            let ferdig = s.lest + (s.bilder_lest ?? 0)
            let alt = ferdig + (s.igjen ?? 0) + s.bilder
            let andel = alt > 0 ? min(Double(ferdig) / Double(alt), 0.99) : 1
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 10) {
                        Image(systemName: "envelope.badge").foregroundStyle(.tint).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Leter etter glemte bilag i e-posten")
                            Text("\(s.lest) av \(totalt) e-poster lest\(s.bilder > 0 ? " · \(s.bilder) bilder venter" : "")")
                                .font(.footnote).foregroundStyle(.secondary).monospacedDigit()
                        }
                        Spacer()
                        if ef.jobber { ProgressView() } else {
                            Text("\(Int((andel * 100).rounded(.down))) %").font(.footnote).foregroundStyle(.secondary).monospacedDigit()
                        }
                    }
                    ProgressView(value: andel).tint(.accentColor)
                }
                .padding(.vertical, 4)
                .accessibilityElement(children: .combine)
            } footer: {
                Text("Fremgangen lagres. Lukker du appen, fortsetter den neste gang du åpner den, og hver time i bakgrunnen.")
            }
        }
    }
}
