import Foundation

/// Regnestykkene. Signaturene kan ikke endres.
enum Regler {
    static func forfall(_ o: Oppgave, iDag: Dag, ferier: [Ferie] = []) -> Dag? {
        if o.pauset || o.slettet { return nil }
        var forfall = o.sistGjort.map { $0.pluss(o.intervallDager) } ?? iDag
        // Ferie: tell hver feriedag én gang, etter sistGjort og til og med forfallet.
        // Skyving inn i flere feriedager teller også, derfor gjentas beregningen.
        while true {
            let feriedager = Set(ferier.flatMap { f in f.til >= f.fra ? (0...f.fra.dager(til: f.til)).map { f.fra.pluss($0) } : [] }.filter { d in
                if let s = o.sistGjort { return d > s && d <= forfall }
                return d >= iDag && d <= forfall
            })
            guard !feriedager.isEmpty else { break }
            let ny = (o.sistGjort.map { $0.pluss(o.intervallDager) } ?? iDag).pluss(feriedager.count)
            if ny <= forfall { break }
            forfall = ny
        }
        // Sesong
        if !o.maaneder.isEmpty && !o.maaneder.contains(forfall.maaned) {
            if forfall < iDag && !o.maaneder.contains(iDag.maaned) {
                forfall = nesteMaanedEtter(iDag, o.maaneder)
            } else {
                forfall = nesteMaanedEtter(forfall, o.maaneder)
            }
        }
        return forfall
    }

    private static func nesteMaanedEtter(_ fra: Dag, _ maaneder: Set<Int>) -> Dag {
        var aar = fra.aar, maaned = fra.maaned
        repeat {
            maaned += 1
            if maaned > 12 { maaned = 1; aar += 1 }
        } while !maaneder.contains(maaned)
        return Dag(aar, maaned, 1)
    }

    static func dagerIgjen(_ o: Oppgave, iDag: Dag, ferier: [Ferie] = []) -> Int? {
        guard let f = forfall(o, iDag: iDag, ferier: ferier) else { return nil }
        return iDag.dager(til: f)
    }

    static func statusTekst(_ o: Oppgave, iDag: Dag, ferier: [Ferie] = []) -> String {
        if o.pauset || o.slettet { return "På pause" }
        guard let f = forfall(o, iDag: iDag, ferier: ferier) else { return "På pause" }
        if o.sistGjort == nil && f == iDag { return "Aldri gjort" }
        let d = iDag.dager(til: f)
        if d == 0 { return "I dag" }
        if d == 1 { return "I morgen" }
        if d > 1 { return "Om \(d) dager" }
        if d == -1 { return "1 dag over" }
        return "\(abs(d)) dager over"
    }

    static func aaGjore(_ oppgaver: [Oppgave], iDag: Dag, bare: Person? = nil, ferier: [Ferie] = []) -> [Oppgave] {
        let due = oppgaver.filter { o in
            guard let d = dagerIgjen(o, iDag: iDag, ferier: ferier), d <= 0 else { return false }
            guard let bare else { return true }
            switch o.hvem {
            case .begge: return true
            case .annenhver: return o.tur == bare
            case .anna: return bare == .anna
            case .bjorn: return bare == .bjorn
            }
        }
        return due.sorted { a, b in
            let da = dagerIgjen(a, iDag: iDag, ferier: ferier) ?? 0
            let db = dagerIgjen(b, iDag: iDag, ferier: ferier) ?? 0
            if da != db { return da < db }
            return norskSammenlikn(a.navn, b.navn)
        }
    }

    private static func norskSammenlikn(_ a: String, _ b: String) -> Bool {
        let alfabet: [Character] = ["a", "b", "c", "d", "e", "f", "g", "h", "i", "j", "k", "l", "m", "n", "o", "p", "q", "r", "s", "t", "u", "v", "w", "x", "y", "z", "æ", "ø", "å"]
        func rang(_ c: Character) -> Int {
            let lav = c.lowercased().first ?? c
            if let i = alfabet.firstIndex(of: lav) { return i }
            return 100 + Int(lav.unicodeScalars.first?.value ?? 0)
        }
        let aa = Array(a), bb = Array(b)
        for i in 0..<min(aa.count, bb.count) {
            let ra = rang(aa[i]), rb = rang(bb[i])
            if ra != rb { return ra < rb }
        }
        return aa.count < bb.count
    }

    static func perDag(_ gjort: [Gjort], aar: Int, maaned: Int) -> [DagSum] {
        (1...Dag.antall(aar, maaned)).map { dag in
            let gs = gjort.filter { $0.dato.aar == aar && $0.dato.maaned == maaned && $0.dato.dag == dag }
            return DagSum(dag: dag, anna: gs.filter { $0.person == .anna }.count, bjorn: gs.filter { $0.person == .bjorn }.count)
        }
    }

    static func samlet(_ gjort: [Gjort], aar: Int, maaned: Int) -> [DagSum] {
        var a = 0, b = 0
        return perDag(gjort, aar: aar, maaned: maaned).map { s in
            a += s.anna; b += s.bjorn
            return DagSum(dag: s.dag, anna: a, bjorn: b)
        }
    }
}
