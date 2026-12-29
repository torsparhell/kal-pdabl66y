import Foundation

/// Regnestykkene. Signaturene kan ikke endres.
enum Regler {
    static func nesteTrekk(_ a: Abonnement, iDag: Dag) -> Dag? {
        guard a.hverMaaned > 0 else { return nil }
        let startAbs = a.start.aar * 12 + (a.start.maaned - 1)
        var k = 0
        while true {
            let abs = startAbs + k * a.hverMaaned
            let aar = abs / 12
            let maaned = abs % 12 + 1
            let dato = Dag(aar, maaned, min(a.start.dag, Dag.antall(aar, maaned)))
            if let stoppet = a.stoppet, dato >= stoppet { return nil }
            if dato >= iDag { return dato }
            k += 1
        }
    }
    static func minAndel(_ a: Abonnement) -> Int {
        let d = max(1, a.delesMed)
        if a.prisOre >= 0 { return (a.prisOre + d - 1) / d }
        return a.prisOre / d
    }
    static func iMaaned(_ alle: [Abonnement], aar: Int, maaned: Int) -> [Trekk] {
        var trekk: [Trekk] = []
        for a in alle {
            guard a.hverMaaned > 0 else { continue }
            let startAbs = a.start.aar * 12 + (a.start.maaned - 1)
            let abs = aar * 12 + (maaned - 1)
            let diff = abs - startAbs
            guard diff >= 0, diff % a.hverMaaned == 0 else { continue }
            let dato = Dag(aar, maaned, min(a.start.dag, Dag.antall(aar, maaned)))
            if let stoppet = a.stoppet, dato >= stoppet { continue }
            trekk.append(Trekk(abonnementId: a.id, navn: a.navn, dato: dato, ore: minAndel(a)))
        }
        trekk.sort { x, y in
            if x.dato != y.dato { return x.dato < y.dato }
            return norskMindre(x.navn, y.navn)
        }
        return trekk
    }
    static func perAar(_ a: Abonnement) -> Int {
        let d = max(1, a.hverMaaned)
        let tall = minAndel(a) * 12
        if tall >= 0 {
            let q = tall / d, r = tall % d
            return 2 * r >= d ? q + 1 : q
        }
        let q = tall / d, r = tall % d
        return 2 * r <= -d ? q - 1 : q
    }
    static func beloep(_ ore: Int) -> String {
        let tegn = ore < 0 ? "-" : ""
        let absOre = abs(ore)
        let kroner = absOre / 100, rest = absOre % 100
        if rest == 0 { return "\(tegn)\(tusen(kroner)) kr" }
        return "\(tegn)\(tusen(kroner)),\(String(format: "%02d", rest)) kr"
    }
    private static func tusen(_ tall: Int) -> String {
        let s = String(tall)
        var ut: [String] = []
        var i = s.count
        while i > 0 {
            let start = max(0, i - 3)
            ut.append(String(s[s.index(s.startIndex, offsetBy: start)..<s.index(s.startIndex, offsetBy: i)]))
            i = start
        }
        return ut.reversed().joined(separator: " ")
    }
    private static func norskRanker(_ s: String) -> [Int] {
        s.lowercased().map { c in
            guard let scalar = c.unicodeScalars.first else { return 1000 }
            switch scalar.value {
            case 97...122: return Int(scalar.value - 96)
            case 230: return 27
            case 248: return 28
            case 229: return 29
            case 48...57: return Int(scalar.value - 48)
            default: return 1000 + Int(scalar.value)
            }
        }
    }
    private static func norskMindre(_ a: String, _ b: String) -> Bool {
        let ra = norskRanker(a), rb = norskRanker(b)
        for i in 0..<min(ra.count, rb.count) {
            if ra[i] != rb[i] { return ra[i] < rb[i] }
        }
        if ra.count != rb.count { return ra.count < rb.count }
        return a < b
    }
}
