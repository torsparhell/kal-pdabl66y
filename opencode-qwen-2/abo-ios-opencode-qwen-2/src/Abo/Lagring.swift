import Foundation

/// Lista som tekst. Signaturene kan ikke endres.
enum Lagring {

    static func skriv(_ alle: [Abonnement]) -> String {
        let rader = alle.map { Rad(id: $0.id, navn: $0.navn, prisOre: $0.prisOre, start: $0.start.description, hverMaaned: $0.hverMaaned, delesMed: $0.delesMed, stoppet: $0.stoppet?.description) }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(rader), let tekst = String(data: data, encoding: .utf8) else { return "[]" }
        return tekst
    }

    static func les(_ tekst: String) -> [Abonnement] {
        let trimmet = tekst.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmet.isEmpty else { return [] }
        guard trimmet.hasPrefix("["), let data = trimmet.data(using: .utf8) else { return gammal(trimmet) }
        if let rader = try? JSONDecoder().decode([Rad].self, from: data) { return gyldige(rader) }
        guard let rader = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return [] }
        return gyldige(rader.map {
            let pris = ($0["prisOre"] as? Int) ?? ($0["prisOre"] as? Double).map { Int($0) }
            return Rad(id: $0["id"] as? String, navn: $0["navn"] as? String, prisOre: pris, start: $0["start"] as? String, hverMaaned: $0["hverMaaned"] as? Int, delesMed: $0["delesMed"] as? Int, stoppet: $0["stoppet"] as? String)
        })
    }

    /// «1299», «1299,50», «1.299,50», «1299.50» og «1.299» blir til øre. nil når teksten ikke er et beløp.
    static func prisOre(_ tekst: String) -> Int? {
        let t = tekst.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, !t.hasPrefix("-"), !t.hasPrefix("+"), !t.hasSuffix("-"),
              t.components(separatedBy: ",").count <= 2, t.components(separatedBy: ".").count <= 2 else { return nil }
        var s = t
        if s.contains("."), s.contains(",") {
            let sistPunkt = s.lastIndex(of: ".")!, sistKomma = s.lastIndex(of: ",")!
            s = sistKomma > sistPunkt ? s.replacingOccurrences(of: ".", with: "") : s.replacingOccurrences(of: ",", with: "")
        }
        if s.contains(",") {
            s = s.replacingOccurrences(of: ",", with: ".")
        } else if s.contains(".") {
            let hel = s.components(separatedBy: ".")
            if hel[1].count == 3 && hel[0].count <= 3 { s = s.replacingOccurrences(of: ".", with: "") }
        }
        let deler = s.components(separatedBy: ".")
        guard deler.count <= 2 else { return nil }
        let hele = deler[0]
        guard !hele.isEmpty, hele.allSatisfy({ $0.isNumber }), let kroner = Int(hele) else { return nil }
        var desimaler = ""
        if deler.count == 2 {
            guard deler[1].count <= 2, deler[1].allSatisfy({ $0.isNumber }) else { return nil }
            desimaler = deler[1]
        }
        while desimaler.count < 2 { desimaler += "0" }
        guard let extra = Int(desimaler) else { return nil }
        return kroner * 100 + extra
    }

    private static func gyldige(_ rader: [Rad]) -> [Abonnement] {
        rader.compactMap { rad in
            guard let id = rad.id?.trimmingCharacters(in: .whitespacesAndNewlines), !id.isEmpty,
                  let navn = rad.navn,
                  let prisOre = rad.prisOre, prisOre >= 0,
                  let start = rad.start.flatMap({ Dag($0) }) else { return nil }
            return Abonnement(id: id, navn: navn, prisOre: prisOre, start: start, hverMaaned: max(1, rad.hverMaaned ?? 1), delesMed: max(1, rad.delesMed ?? 1), stoppet: rad.stoppet.flatMap { Dag($0) })
        }
    }

    private static func gammal(_ tekst: String) -> [Abonnement] {
        var alle: [Abonnement] = []
        for line in tekst.split(separator: "\n", omittingEmptySubsequences: true) {
            let felter = line.trimmingCharacters(in: .whitespaces).components(separatedBy: ";")
            guard felter.count >= 4 else { continue }
            let id = felter[0].trimmingCharacters(in: .whitespaces)
            let start = felter[felter.count - 1].trimmingCharacters(in: .whitespaces)
            let pris = felter[felter.count - 2].trimmingCharacters(in: .whitespaces)
            let navn = felter.dropFirst().dropLast(2).joined(separator: ";").trimmingCharacters(in: .whitespaces)
            guard !id.isEmpty, let prisOre = prisOre(pris), prisOre >= 0, let dato = Dag(start) else { continue }
            alle.append(Abonnement(id: id, navn: navn, prisOre: prisOre, start: dato))
        }
        return alle
    }

    private struct Rad: Codable {
        var id: String?, navn: String?, prisOre: Int?, start: String?, hverMaaned: Int?, delesMed: Int?, stoppet: String?
    }
}