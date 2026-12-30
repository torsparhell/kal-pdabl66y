import Foundation

/// Regnestykkene. Signaturene kan ikke endres.
enum Regler {
    static func forfall(_ o: Oppgave, iDag: Dag, ferier: [Ferie] = []) -> Dag? {
        if o.pauset || o.slettet { return nil }
        var base: Dag
        if let sist = o.sistGjort {
            base = sist.pluss(o.intervallDager)
        } else {
            base = iDag
        }
        var f = base
        if let sist = o.sistGjort {
            var feriedager = Set<Dag>()
            for ferie in ferier {
                var d = ferie.fra
                while d <= ferie.til {
                    feriedager.insert(d)
                    d = d.pluss(1)
                }
            }
            while true {
                let antall = feriedager.filter { $0 > sist && $0 <= f }.count
                let ny = base.pluss(antall)
                if ny == f { break }
                f = ny
            }
        }
        if !o.maaneder.isEmpty {
            if f < iDag && !o.maaneder.contains(iDag.maaned) {
                return nesteSesongStart(etter: iDag, maaneder: o.maaneder)
            }
            if !o.maaneder.contains(f.maaned) {
                return nesteSesongStart(etter: f, maaneder: o.maaneder)
            }
        }
        return f
    }

    static func dagerIgjen(_ o: Oppgave, iDag: Dag, ferier: [Ferie] = []) -> Int? {
        guard let f = forfall(o, iDag: iDag, ferier: ferier) else { return nil }
        return iDag.dager(til: f)
    }

    static func statusTekst(_ o: Oppgave, iDag: Dag, ferier: [Ferie] = []) -> String {
        if o.pauset { return "På pause" }
        guard let d = dagerIgjen(o, iDag: iDag, ferier: ferier) else { return "På pause" }
        if o.sistGjort == nil && d == 0 { return "Aldri gjort" }
        if d == 0 { return "I dag" }
        if d == 1 { return "I morgen" }
        if d > 1 { return "Om \(d) dager" }
        if d == -1 { return "1 dag over" }
        return "\(-d) dager over"
    }

    static func aaGjore(_ oppgaver: [Oppgave], iDag: Dag, bare: Person? = nil, ferier: [Ferie] = []) -> [Oppgave] {
        var medDager: [(index: Int, oppgave: Oppgave, dager: Int)] = []
        for (i, o) in oppgaver.enumerated() {
            guard let d = dagerIgjen(o, iDag: iDag, ferier: ferier), d <= 0 else { continue }
            if let bare {
                switch o.hvem {
                case .begge: break
                case .anna: if bare != .anna { continue }
                case .bjorn: if bare != .bjorn { continue }
                case .annenhver: if o.tur != bare { continue }
                }
            }
            medDager.append((i, o, d))
        }
        medDager.sort { a, b in
            if a.dager != b.dager { return a.dager < b.dager }
            if norskMindre(a.oppgave.navn, b.oppgave.navn) { return true }
            if norskMindre(b.oppgave.navn, a.oppgave.navn) { return false }
            return a.index < b.index
        }
        return medDager.map { $0.oppgave }
    }

    static func perDag(_ gjort: [Gjort], aar: Int, maaned: Int) -> [DagSum] {
        let antall = Dag.antall(aar, maaned)
        return (1...antall).map { dag in
            let gs = gjort.filter { $0.dato.aar == aar && $0.dato.maaned == maaned && $0.dato.dag == dag }
            return DagSum(dag: dag, anna: gs.filter { $0.person == .anna }.count, bjorn: gs.filter { $0.person == .bjorn }.count)
        }
    }

    static func samlet(_ gjort: [Gjort], aar: Int, maaned: Int) -> [DagSum] {
        var anna = 0, bjorn = 0
        return perDag(gjort, aar: aar, maaned: maaned).map { s in
            anna += s.anna; bjorn += s.bjorn
            return DagSum(dag: s.dag, anna: anna, bjorn: bjorn)
        }
    }

    private static func nesteSesongStart(etter: Dag, maaneder: Set<Int>) -> Dag {
        var aar = etter.aar, maaned = etter.maaned + 1
        if maaned > 12 { maaned = 1; aar += 1 }
        while !maaneder.contains(maaned) {
            maaned += 1
            if maaned > 12 { maaned = 1; aar += 1 }
        }
        return Dag(aar, maaned, 1)
    }

    private static func norskMindre(_ a: String, _ b: String) -> Bool {
        let aa = Array(a.lowercased()), bb = Array(b.lowercased())
        for i in 0..<(min(aa.count, bb.count)) {
            let ra = norskRang(aa[i]), rb = norskRang(bb[i])
            if ra != rb { return ra < rb }
            if aa[i] != bb[i] { return aa[i].unicodeScalars.first!.value < bb[i].unicodeScalars.first!.value }
        }
        return aa.count < bb.count
    }

    private static func norskRang(_ c: Character) -> Int {
        switch c {
        case "a": return 1
        case "b": return 2
        case "c": return 3
        case "d": return 4
        case "e": return 5
        case "f": return 6
        case "g": return 7
        case "h": return 8
        case "i": return 9
        case "j": return 10
        case "k": return 11
        case "l": return 12
        case "m": return 13
        case "n": return 14
        case "o": return 15
        case "p": return 16
        case "q": return 17
        case "r": return 18
        case "s": return 19
        case "t": return 20
        case "u": return 21
        case "v": return 22
        case "w": return 23
        case "x": return 24
        case "y": return 25
        case "z": return 26
        case "æ": return 27
        case "ø": return 28
        case "å": return 29
        default: return 0
        }
    }
}
