import Foundation

/// To skjermer kan ha endret det samme samtidig. Prøvd i tester/Tester/Hjem.
enum Fletting {
    /// Slår sammen to utgaver av det samme innholdet. `b` er det begge startet med, `m` er endret her, `t` på den andre skjermen.
    /// Punktene i en liste slås sammen hver for seg. Er det samme feltet endret begge steder, vinner det som er endret her.
    /// Slettet ett sted og endret det andre: punktet blir stående.
    static func flett(_ b: [String: Any]?, _ m: [String: Any], _ t: [String: Any]) -> [String: Any] {
        var ut = t
        for k in Set(m.keys).union(b?.keys.map { $0 } ?? []).union(t.keys) {
            guard let v = flettVerdi(b?[k], m[k], t[k], utenGrunn: b == nil) else { ut[k] = nil; continue }
            ut[k] = v
        }
        return ut
    }

    private static func ulikt(_ x: Any?, _ y: Any?) -> Bool {
        let x = x is NSNull ? nil : x, y = y is NSNull ? nil : y
        guard let x, let y else { return x != nil || y != nil }
        return !(x as AnyObject).isEqual(y)
    }
    /// Lister der alt har «id» (punkter, trykk på en teller), slås sammen punkt for punkt. Objekter (avkryssinger) felt for
    /// felt. Alt annet: det som er endret her, vinner.
    private static func flettVerdi(_ b: Any?, _ m: Any?, _ t: Any?, utenGrunn: Bool) -> Any? {
        if let mo = m as? [String: Any], let to = t as? [String: Any] { return flett(b as? [String: Any], mo, to) }
        func punkter(_ v: Any?) -> [[String: Any]]? { v == nil ? [] : (v as? [[String: Any]]).flatMap { l in l.allSatisfy { $0["id"] is String } ? l : nil } }
        if m is [Any] || t is [Any], let mine = punkter(m), let deres = punkter(t), !(mine.isEmpty && deres.isEmpty) { return flettListe(punkter(b) ?? [], mine, deres) }
        if utenGrunn { return m ?? t }
        return ulikt(m, b) ? m : t
    }
    private static func flettListe(_ grunn: [[String: Any]], _ mine: [[String: Any]], _ deres: [[String: Any]]) -> [[String: Any]] {
        func id(_ p: [String: Any]) -> String { p["id"] as? String ?? "" }
        let før = Dictionary(grunn.map { (id($0), $0) }, uniquingKeysWith: { a, _ in a })
        let her = Dictionary(mine.map { (id($0), $0) }, uniquingKeysWith: { a, _ in a })
        let der = Set(deres.map(id))
        var rader: [[String: Any]] = []
        for p in deres {
            if let mitt = her[id(p)] { rader.append(flett(før[id(p)], mitt, p)) }
            else if før[id(p)] == nil || ulikt(p, før[id(p)]) { rader.append(p) }   // nytt der, eller slettet her og endret der
        }
        // Det som bare finnes her: nytt, eller slettet der og endret her. Settes etter det punktet det sto etter.
        for (i, p) in mine.enumerated() where !der.contains(id(p)) && (før[id(p)] == nil || ulikt(p, før[id(p)])) {
            let foran = mine[..<i].reversed().compactMap { q in rader.firstIndex { id($0) == id(q) } }.first
            rader.insert(p, at: foran.map { $0 + 1 } ?? (i == 0 ? 0 : rader.count))
        }
        return rader
    }

    /// Flisene på en vegg, endret på to skjermer samtidig: hver flis for seg, etter id. Plassen følger flisa som ett: enten den
    /// herfra eller den derfra, aldri litt av hver. Havner to oppå hverandre, flytter den som kom derfra til et ledig sted, eller
    /// blir mindre. Ingen flis går tapt.
    static func flettVegg(_ b: [[String: Any]]?, _ m: [[String: Any]], _ t: [[String: Any]], kol: Int = 3, rad: Int = 4) -> [[String: Any]] {
        func medId(_ l: [[String: Any]]) -> [[String: Any]] { l.map { f in f["id"] is String ? f : f.merging(["id": f["type"] as? String ?? ""]) { a, _ in a } } }
        func kart(_ l: [[String: Any]]) -> [String: [String: Any]] { Dictionary(l.map { ($0["id"] as? String ?? "", $0) }, uniquingKeysWith: { a, _ in a }) }
        func plass(_ f: [String: Any]?) -> [Int]? { f.map { f in ["x", "y", "b", "h"].map { (f[$0] as? NSNumber)?.intValue ?? 0 } } }
        let b = medId(b ?? []), m = medId(m), t = medId(t), før = kart(b), her = kart(m), der = kart(t)
        var derfra: Set<String> = []
        var ut = flettListe(b, m, t).map { f -> [String: Any] in
            let id = f["id"] as? String ?? ""
            var f = f
            let flyttetHer = her[id] != nil && plass(her[id]) != plass(før[id])
            let kilde = flyttetHer ? her[id] : der[id] ?? her[id]
            if !flyttetHer, der[id] != nil, plass(der[id]) != plass(før[id]) { derfra.insert(id) }
            for n in ["x", "y", "b", "h"] { f[n] = kilde?[n] }
            return f
        }
        func over(_ a: [Int], _ c: [Int]) -> Bool { a[0] < c[0] + c[2] && c[0] < a[0] + a[2] && a[1] < c[1] + c[3] && c[1] < a[1] + a[3] }
        func krasj(_ i: Int) -> Bool { ut.indices.contains { $0 != i && over(plass(ut[$0])!, plass(ut[i])!) } }
        // De som kom derfra, viker først
        for i in ut.indices.sorted(by: { derfra.contains(ut[$0]["id"] as? String ?? "") && !derfra.contains(ut[$1]["id"] as? String ?? "") }) where krasj(i) {
            let p = plass(ut[i])!, andre = ut.indices.filter { $0 != i }.compactMap { plass(ut[$0]) }
            let mål = [(p[2], p[3]), (p[2], 1), (1, p[3]), (1, 1)].filter { $0.0 <= p[2] && $0.1 <= p[3] && $0.0 > 0 && $0.1 > 0 }
            let ledig = mål.lazy.compactMap { bb, hh -> [Int]? in
                for y in 0..<max(1, rad - hh + 1) { for x in 0..<max(1, kol - bb + 1) where !andre.contains(where: { over($0, [x, y, bb, hh]) }) { return [x, y, bb, hh] } }
                return nil
            }.first
            if let l = ledig { for (n, v) in zip(["x", "y", "b", "h"], l) { ut[i][n] = v } }
        }
        return ut
    }
}
