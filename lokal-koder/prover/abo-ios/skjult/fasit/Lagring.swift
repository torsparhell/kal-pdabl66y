import Foundation

enum Lagring {
    private struct Rad: Codable { var id, navn: String; var pris: Int; var start: String; var hver, deles: Int; var stoppet: String? }
    static func skriv(_ alle: [Abonnement]) -> String { (try? JSONEncoder().encode(alle.map { Rad(id: $0.id, navn: $0.navn, pris: $0.prisOre, start: $0.start.description, hver: $0.hverMaaned, deles: $0.delesMed, stoppet: $0.stoppet?.description) })).flatMap { String(data: $0, encoding: .utf8) } ?? "" }
    static func les(_ tekst: String) -> [Abonnement] {
        if tekst.hasPrefix("[") { return ((try? JSONDecoder().decode([Rad].self, from: Data(tekst.utf8))) ?? []).compactMap { r in Dag(r.start).map { Abonnement(id: r.id, navn: r.navn, prisOre: r.pris, start: $0, hverMaaned: r.hver, delesMed: r.deles, stoppet: r.stoppet.flatMap { Dag($0) }) } } }
        return tekst.split(whereSeparator: \.isNewline).compactMap { l in let f = l.split(separator: ";", omittingEmptySubsequences: false).map(String.init); guard f.count == 4, let p = ore(f[2]), let d = Dag(f[3]) else { return nil }; return Abonnement(id: f[0], navn: f[1], prisOre: p, start: d) }
    }
    static func ore(_ t: String) -> Int? {
        let d = t.replacingOccurrences(of: " ", with: "").replacingOccurrences(of: ".", with: ",").split(separator: ",", omittingEmptySubsequences: false)
        guard (1...2).contains(d.count), !d[0].isEmpty, d.allSatisfy({ $0.allSatisfy { $0.isASCII && $0.isNumber } }), let k = Int(d[0]), k < 10_000_000 else { return nil }
        if d.count == 1 { return k * 100 }; guard (1...2).contains(d[1].count), let o = Int(d[1]) else { return nil }; return k * 100 + (d[1].count == 1 ? o * 10 : o)
    }
}
