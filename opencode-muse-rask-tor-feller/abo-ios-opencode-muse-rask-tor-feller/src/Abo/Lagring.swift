import Foundation

/// Lista som tekst. Signaturene kan ikke endres.
enum Lagring {
    private struct Lagret: Codable {
        enum CodingKeys: String, CodingKey { case id, navn, prisOre, start, hverMaaned, delesMed, stoppet }
        var id: String
        var navn: String
        var prisOre: Int
        var start: Dag
        var hverMaaned: Int
        var delesMed: Int
        var stoppet: Dag?

        init(_ a: Abonnement) {
            id = a.id; navn = a.navn; prisOre = a.prisOre; start = a.start
            hverMaaned = a.hverMaaned; delesMed = a.delesMed; stoppet = a.stoppet
        }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            id = try c.decode(String.self, forKey: .id)
            navn = try c.decode(String.self, forKey: .navn)
            prisOre = try c.decode(Int.self, forKey: .prisOre)
            start = try c.decode(Dag.self, forKey: .start)
            hverMaaned = try c.decodeIfPresent(Int.self, forKey: .hverMaaned) ?? 1
            delesMed = try c.decodeIfPresent(Int.self, forKey: .delesMed) ?? 1
            stoppet = try c.decodeIfPresent(Dag.self, forKey: .stoppet)
        }
        func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(id, forKey: .id); try c.encode(navn, forKey: .navn)
            try c.encode(prisOre, forKey: .prisOre); try c.encode(start, forKey: .start)
            try c.encode(hverMaaned, forKey: .hverMaaned); try c.encode(delesMed, forKey: .delesMed)
            try c.encodeIfPresent(stoppet, forKey: .stoppet)
        }
        func tilAbonnement() -> Abonnement {
            Abonnement(id: id, navn: navn, prisOre: prisOre, start: start, hverMaaned: hverMaaned, delesMed: delesMed, stoppet: stoppet)
        }
    }

    static func skriv(_ alle: [Abonnement]) -> String {
        let data = try? JSONEncoder().encode(alle.map(Lagret.init))
        return String(data: data ?? Data("[]".utf8), encoding: .utf8) ?? "[]"
    }

    static func les(_ tekst: String) -> [Abonnement] {
        let trimmet = tekst.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmet.isEmpty else { return [] }
        if trimmet.hasPrefix("[") {
            if let lagret = try? JSONDecoder().decode([Lagret].self, from: Data(trimmet.utf8)) {
                return lagret.map { $0.tilAbonnement() }
            }
            return []
        }
        var resultat: [Abonnement] = []
        for linje in tekst.split(separator: "\n", omittingEmptySubsequences: true) {
            let deler = linje.split(separator: ";", omittingEmptySubsequences: false)
            guard deler.count == 4, !deler[0].isEmpty, !deler[1].isEmpty else { continue }
            guard let ore = prisTilOre(String(deler[2])), let start = Dag(String(deler[3])) else { continue }
            resultat.append(Abonnement(id: String(deler[0]), navn: String(deler[1]), prisOre: ore, start: start))
        }
        return resultat
    }

    private static func prisTilOre(_ tekst: String) -> Int? {
        let normalisert = tekst.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard let verdi = Double(normalisert), verdi >= 0 else { return nil }
        return Int((verdi * 100).rounded())
    }
}
