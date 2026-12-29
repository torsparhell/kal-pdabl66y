import Foundation

/// Regnestykkene. Signaturene kan ikke endres.
enum Regler {
    private static func trekkDato(_ start: Dag, _ k: Int, _ hver: Int) -> Dag {
        let intervall = hver >= 1 ? hver : 1
        let total = start.aar * 12 + (start.maaned - 1) + k * intervall
        let aar = total / 12
        let maaned = total % 12 + 1
        let dag = min(start.dag, Dag.antall(aar, maaned))
        return Dag(aar, maaned, dag)
    }

    private static func norskRank(_ s: String) -> [Int] {
        s.lowercased().unicodeScalars.map { scalar in
            switch scalar.value {
            case 97...122: return Int(scalar.value - 96) // a...z: 1...26
            case 230: return 27 // æ
            case 248: return 28 // ø
            case 229: return 29 // å
            default: return 1000 + Int(scalar.value)
            }
        }
    }

    private static func norskMindre(_ a: String, _ b: String) -> Bool {
        let ra = norskRank(a)
        let rb = norskRank(b)
        for i in 0..<min(ra.count, rb.count) {
            if ra[i] != rb[i] { return ra[i] < rb[i] }
        }
        return ra.count < rb.count
    }

    static func nesteTrekk(_ a: Abonnement, iDag: Dag) -> Dag? {
        var k = 0
        while true {
            let dato = trekkDato(a.start, k, a.hverMaaned)
            if let stoppet = a.stoppet, dato >= stoppet { return nil }
            if dato >= iDag { return dato }
            k += 1
        }
    }

    static func minAndel(_ a: Abonnement) -> Int {
        let deles = a.delesMed >= 1 ? a.delesMed : 1
        if a.prisOre >= 0 {
            return (a.prisOre + deles - 1) / deles
        }
        return a.prisOre / deles // avkutt mot null er opprunde for negative tall
    }

    static func iMaaned(_ alle: [Abonnement], aar: Int, maaned: Int) -> [Trekk] {
        var resultat: [Trekk] = []
        for a in alle {
            var k = 0
            while true {
                let dato = trekkDato(a.start, k, a.hverMaaned)
                if dato.aar > aar { break }
                if let stoppet = a.stoppet, dato >= stoppet { break }
                if dato.aar == aar && dato.maaned == maaned {
                    resultat.append(Trekk(abonnementId: a.id, navn: a.navn, dato: dato, ore: minAndel(a)))
                }
                k += 1
            }
        }
        return resultat.sorted { x, y in
            if x.dato != y.dato { return x.dato < y.dato }
            return norskMindre(x.navn, y.navn)
        }
    }

    static func perAar(_ a: Abonnement) -> Int {
        let hver = a.hverMaaned >= 1 ? a.hverMaaned : 1
        let teljer = minAndel(a) * 12
        let nevner = 2 * hver
        var q = (teljer * 2 + hver) / nevner
        if (teljer * 2 + hver) % nevner != 0 && (teljer * 2 + hver) < 0 { q -= 1 }
        return q
    }

    static func beloep(_ ore: Int) -> String {
        let tegn = ore < 0 ? "-" : ""
        let belopp = abs(ore)
        let kroner = belopp / 100
        let rest = belopp % 100
        let tekst = String(String(kroner)).chunked(by: 3).joined(separator: " ")
        if rest == 0 {
            return "\(tegn)\(tekst) kr"
        }
        return "\(tegn)\(tekst),\(String(format: "%02d", rest)) kr"
    }
}

private extension String {
    func chunked(by n: Int) -> [String] {
        let tegn = Array(self)
        var deler: [String] = []
        var i = tegn.count
        while i > 0 {
            let start = max(0, i - n)
            deler.insert(String(tegn[start..<i]), at: 0)
            i = start
        }
        return deler
    }
}
