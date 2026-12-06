import SwiftUI

// Hvor et bilag i Fiken-innboksen kom fra (0.20, Tor 6.12.2026: «alltid vis kontekst om du kan og du tror det er nødvendig»).
// Bilaget LIVINGSTEAM.pdf sa ingenting om hva det var. E-posten det kom med gjorde det: Lars Erik Stigen,
// «Utlegg El18» – «Utlegg Lokomotiv, Svein Bjerkenås». Appen finner e-posten i kasserer-postkassen på filnavnet
// (Edge-funksjonen regnskap-kilde, kilde i supabase/kilde/index.ts) og viser avsender, emne og de første linjene ved bilaget.
// Svaret huskes på telefonen per bilag (også «fant ingen»), så hvert bilag slås bare opp én gang.

struct BilagKilde: Codable, Equatable {
    var fraNavn: String?
    var emne: String?
    var dato: String?
    var utdrag: String?
    /// E-posten er skrevet av Tor selv (ikke en videresending med en annen avsender)
    var fraDeg: Bool

    /// «E-post fra Lars Erik Stigen 16.9: Utlegg El18»
    var tittel: String {
        let hvem = fraDeg ? "Din e-post" : "E-post fra \(fraNavn ?? "ukjent")"
        let naar = dato.flatMap { iso in dag(String(iso.prefix(10))) }.map { " \(kortDato(isoTekst($0)))" } ?? ""
        let om = emne.map { ": \($0.replacingOccurrences(of: #"^((re|sv|vs|fw|fwd)\s*:\s*)+"#, with: "", options: [.regularExpression, .caseInsensitive]))" } ?? ""
        return hvem + naar + om
    }

    /// Kort til bilagskortene: «Stigen: Utlegg Lokomotiv, Svein Bjerkenås»
    var kort: String? {
        let hva = utdrag ?? emne
        guard let hva, !hva.isEmpty else { return nil }
        let hvem = fraDeg ? nil : fraNavn?.split(separator: " ").last.map(String.init)
        return [hvem, hva].compactMap { $0 }.joined(separator: ": ")
    }
}

@MainActor
final class BilagKildeLeser: ObservableObject {
    static let felles = BilagKildeLeser()

    /// Dokument-id → kilde (nil i verdien = slått opp, fant ingen e-post)
    @Published private(set) var kilder: [Int: BilagKilde?] = [:]
    private var henter: Set<Int> = []
    private let fil: URL

    private init() {
        fil = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("bilagkilde-v1.json")
        if let data = try? Data(contentsOf: fil), let lagret = try? JSONDecoder().decode([Int: BilagKilde?].self, from: data) {
            kilder = lagret
        }
    }

    func kilde(_ id: Int?) -> BilagKilde? { id.flatMap { kilder[$0] ?? nil } }

    /// Slår opp bilagene som ikke er slått opp før (maks 5 per kall; de mest lovende først)
    func hent(_ dokumenter: [J], dato: String) async {
        let nye = dokumenter.compactMap { d -> (Int, String)? in
            guard let id = d["id"].i, kilder[id] == nil, !henter.contains(id),
                  let navn = d["fil"]["name"].s ?? d["navn"].s, navn.count >= 4 else { return nil }
            return (id, navn)
        }
        guard !nye.isEmpty else { return }
        for start in stride(from: 0, to: min(nye.count, 10), by: 5) {
            let del = Array(nye[start..<min(start + 5, nye.count, 10)])
            for (id, _) in del { henter.insert(id) }
            defer { for (id, _) in del { henter.remove(id) } }
            guard let svar = try? await API.kilde(["bilag": del.map { ["id": $0.0, "filnavn": $0.1] }, "dato": dato]),
                  let rot = try? JSONSerialization.jsonObject(with: svar) else { return }
            let k = J(rot)["kilder"]
            for (id, _) in del {
                let r = k[String(id)]
                let verdi: BilagKilde? = r.finnes
                    ? BilagKilde(fraNavn: r["fra_navn"].s, emne: r["emne"].s, dato: r["dato"].s, utdrag: r["utdrag"].s, fraDeg: r["fra_deg"].b)
                    : nil
                kilder[id] = .some(verdi)
            }
            lagre()
        }
    }

    private func lagre() {
        if let data = try? JSONEncoder().encode(kilder) { try? data.write(to: fil) }
    }
}
