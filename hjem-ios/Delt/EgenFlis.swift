import Foundation

// «Lag din egen flis» (Tor 28.12.2026) i widgetene og på Mac: den samme beskrivelsen og de samme svarene som på veggen.
// Fasiten er hjem-rn/egne/SKJEMA.md og regn.ts, og de to prøves mot de samme eksemplene (tester/Tester/Hjem). En flis er
// data, aldri kode, så en ny widget trenger ikke et nytt bygg. Bare Foundation: brukes av appen, widgeten og Mac-appen.

typealias JSONRad = [String: Any]

/// Det widgeten får av appen: beskrivelsen, tellerne og radene fra kildene. Post og penger er bare med når flisa sier «Vis alltid».
struct EgenFlisData: Codable, Equatable {
    var id: String
    var navn: String
    var json: String
    /// Trykk i widgeten som appen ikke har sendt ennå
    var trykk: [Trykk] = []
    struct Trykk: Codable, Equatable { var id: String; var t: String; var n: Double; var tid: Double }
}

struct EgenFlis {
    enum Tilstand: String { case klar, henter, mangler, feil, laast }
    enum Slag: String { case tall, tid, tekst, dager }
    struct Svar { var tilstand: Tilstand = .klar; var tall: Double?; var tekst: String?; var slag: Slag = .tall }

    let b: JSONRad
    var logg: [JSONRad]
    let eldre: JSONRad, kryss: JSONRad
    let data: [String: JSONRad]
    var nå: Date
    var kal: Calendar

    /// nil: en utgave eller en beskrivelse denne appen ikke kjenner
    init?(beskrivelse: JSONRad, valg: JSONRad = [:], data: [String: JSONRad] = [:], nå: Date = .now, kal: Calendar = .current) {
        guard (beskrivelse["v"] as? NSNumber)?.intValue == 1, beskrivelse["navn"] is String, let liten = beskrivelse["liten"] as? [JSONRad], !liten.isEmpty else { return nil }
        b = beskrivelse
        logg = (valg["logg"] as? [JSONRad] ?? []).filter { $0["t"] is String && $0["n"] is NSNumber && $0["tid"] is NSNumber }.sorted { Self.tall($0["tid"]) ?? 0 < Self.tall($1["tid"]) ?? 0 }
        eldre = valg["for"] as? JSONRad ?? [:]
        kryss = valg["kryss"] as? JSONRad ?? [:]
        self.data = data
        self.nå = nå
        self.kal = kal
    }
    init?(_ d: EgenFlisData, nå: Date) {
        guard let o = try? JSONSerialization.jsonObject(with: Data(d.json.utf8)) as? JSONRad, let b = o["beskrivelse"] as? JSONRad else { return nil }
        self.init(beskrivelse: b, valg: o, data: o["data"] as? [String: JSONRad] ?? [:], nå: nå)
        logg += d.trykk.map { ["id": $0.id, "t": $0.t, "n": $0.n, "tid": $0.tid] }
        logg.sort { Self.tall($0["tid"]) ?? 0 < Self.tall($1["tid"]) ?? 0 }
    }

    // MARK: Navn

    static let farger = ["lilla": "#5E3AA8", "grønn": "#1F7A4D", "gul": "#8A6A00", "rust": "#A8432A", "blå": "#1C4E80", "rosa": "#8E2F63", "turkis": "#0F6E6E", "grå": "#3A3A3C"]
    static let symboler = [
        "dråpe": "drop.fill", "katt": "cat.fill", "hund": "dog.fill", "pote": "pawprint.fill", "blad": "leaf.fill", "tre": "tree.fill", "sol": "sun.max.fill", "måne": "moon.fill", "snø": "snowflake", "sky": "cloud.fill",
        "termometer": "thermometer.medium", "flamme": "flame.fill", "lyn": "bolt.fill", "hjerte": "heart.fill", "stjerne": "star.fill", "hake": "checkmark.circle.fill", "klokke": "clock.fill", "kalender": "calendar", "timeglass": "hourglass",
        "hus": "house.fill", "seng": "bed.double.fill", "dusj": "shower.fill", "vask": "sparkles", "kurv": "cart.fill", "kopp": "cup.and.saucer.fill", "bestikk": "fork.knife", "gave": "gift.fill", "fest": "party.popper.fill", "tog": "tram.fill", "bil": "car.fill",
        "fly": "airplane", "løper": "figure.run", "manual": "dumbbell.fill", "bok": "book.fill", "hodetelefoner": "headphones", "note": "music.note", "film": "film.fill", "spill": "gamecontroller.fill", "kamera": "camera.fill", "bilde": "photo.fill", "verktøy": "hammer.fill",
        "nøkkel": "key.fill", "konvolutt": "envelope.fill", "boble": "message.fill", "penger": "banknote.fill", "graf": "chart.bar.fill", "mål": "target", "nål": "pin.fill", "søppel": "trash.fill", "pille": "pills.fill", "to": "person.2.fill",
    ]
    struct Kort { let navn, fra, tittel: String; let tid: Set<String>; let tall: Set<String> }
    static let katalog: [String: Kort] = [
        "vakter": .init(navn: "Vaktene", fra: "vakter", tittel: "tittel", tid: ["start", "slutt"], tall: []),
        "kalender": .init(navn: "Kalender", fra: "kalender", tittel: "tittel", tid: ["start", "slutt"], tall: []),
        "gjoremal": .init(navn: "Gjøreliste", fra: "gjoremal", tittel: "tekst", tid: ["frist", "gjortTid"], tall: ["poeng", "minutter"]),
        "handleliste": .init(navn: "Handleliste", fra: "handleliste", tittel: "tekst", tid: [], tall: []),
        "huskeliste": .init(navn: "Huskeliste", fra: "huskeliste", tittel: "tekst", tid: ["frist"], tall: []),
        "vaer": .init(navn: "Været time for time", fra: "vaer", tittel: "tid", tid: ["tid"], tall: ["temp", "nedbor", "vind"]),
        "vaerdager": .init(navn: "Været dag for dag", fra: "vaer", tittel: "dato", tid: ["dato"], tall: ["min", "maks", "nedbor"]),
        "beskjeder": .init(navn: "Beskjeder", fra: "beskjeder", tittel: "tekst", tid: ["tid"], tall: []),
        "hus": .init(navn: "Huset", fra: "hus", tittel: "navn", tid: [], tall: ["batteri"]),
        "musikk": .init(navn: "Musikken", fra: "musikk", tittel: "navn", tid: [], tall: []),
        "moter": .init(navn: "Møter", fra: "moter", tittel: "navn", tid: ["start"], tall: ["saker"]),
        "penger": .init(navn: "Sparing og budsjett", fra: "penger", tittel: "navn", tid: [], tall: ["naa", "mal", "prosent"]),
        "post": .init(navn: "E-post", fra: "post", tittel: "emne", tid: ["tid"], tall: []),
    ]
    /// Kildene (navnene i data.ts) en beskrivelse trenger
    static func kilder(_ b: JSONRad) -> Set<String> {
        var ut: Set<String> = []
        func gå(_ v: Any) {
            if let l = v as? [Any] { l.forEach(gå) }
            if let o = v as? JSONRad { if let k = o["kilde"] as? String, let f = katalog[k]?.fra { ut.insert(f) }; o.values.forEach(gå) }
        }
        gå(b)
        return ut
    }

    // MARK: Tid

    static func tall(_ v: Any?) -> Double? {
        guard let n = v as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID(), n.doubleValue.isFinite else { return nil }
        return n.doubleValue
    }
    static func ja(_ v: Any?) -> Bool { if let n = v as? NSNumber { return n.doubleValue != 0 }; if let s = v as? String { return !s.isEmpty }; return false }
    private var ms: Double { nå.timeIntervalSince1970 * 1000 }
    private static func dato(_ ms: Double) -> Date { Date(timeIntervalSince1970: ms / 1000) }
    private func dagstart(_ d: Date, _ pluss: Int = 0) -> Date { kal.date(byAdding: .day, value: pluss, to: kal.startOfDay(for: d)) ?? d }
    private func ukestart(_ d: Date, _ pluss: Int = 0) -> Date { dagstart(d, -((kal.component(.weekday, from: d) + 5) % 7) + pluss * 7) }
    private func start(_ periode: String) -> Date {
        switch periode {
        case "idag": return dagstart(nå)
        case "uke": return ukestart(nå)
        case "maaned": return kal.dateInterval(of: .month, for: nå)?.start ?? nå
        case "aar": return kal.dateInterval(of: .year, for: nå)?.start ?? nå
        default: return .distantPast
        }
    }
    func dagerMellom(_ fra: Date, _ til: Date) -> Int { Int((dagstart(til).timeIntervalSince(dagstart(fra)) / 86_400).rounded()) }
    func fraDato(_ s: Any?) -> Date? {
        guard let t = (s as? String)?.prefix(10), t.count == 10 else { return nil }
        let d = t.split(separator: "-").compactMap { Int($0) }
        guard d.count == 3 else { return nil }
        var c = DateComponents(); c.year = d[0]; c.month = d[1]; c.day = d[2]
        guard let x = kal.date(from: c), kal.component(.day, from: x) == d[2], kal.component(.month, from: x) == d[1] else { return nil }
        return x
    }

    // MARK: Radene

    private func radene(_ kort: String, _ raa: Any?) -> [JSONRad] {
        let alle = raa as? [JSONRad] ?? (raa as? JSONRad).map { [$0] } ?? []
        func t(_ d: Date?) -> Any? { d.map { $0.timeIntervalSince1970 * 1000 } }
        func ettertid(_ r: [JSONRad], _ f: String) -> [JSONRad] { r.sorted { Self.tall($0[f]) ?? 0 < Self.tall($1[f]) ?? 0 } }
        func med(_ x: JSONRad, _ endring: [String: Any?]) -> JSONRad { var u = x; for (k, v) in endring { u[k] = v }; return u.filter { !($0.value is NSNull) } }
        switch kort {
        case "vakter": return ettertid(alle.filter { Self.tall($0["slutt"]) ?? 0 > ms }, "start")
        case "kalender": return ettertid(alle.filter { Self.tall($0["slutt"]) ?? 0 > ms }.map { med($0, ["heldag": Self.ja($0["heldag"])]) }, "start")
        case "gjoremal": return alle.map { med($0, ["frist": t(fraDato($0["frist"])), "husarbeid": Self.ja($0["husarbeid"]), "gjort": Self.ja($0["gjort"]), "gjortTid": Self.ja($0["gjort"]) ? $0["gjort"] : nil]) }
        case "handleliste": return alle.map { med($0, ["ferdig": Self.ja($0["ferdig"])]) }
        case "huskeliste": return alle.map { med($0, ["ferdig": Self.ja($0["ferdig"]), "frist": t(fraDato($0["frist"]))]) }
        case "vaer":
            guard let s = alle.first else { return [] }
            let timer = [s["naa"] as? JSONRad].compactMap { $0 } + (s["timer"] as? [JSONRad] ?? []).filter { Self.tall($0["tid"]) ?? 0 > ms }
            return timer.map { med($0, ["temp": Self.tall($0["temp"]).map { Self.rund($0) }]) }
        case "vaerdager": return (alle.first?["dager"] as? [JSONRad] ?? []).map { med($0, ["dato": t(fraDato($0["dato"])), "min": Self.tall($0["min"]).map { Self.rund($0) }, "maks": Self.tall($0["maks"]).map { Self.rund($0) }]) }
        case "beskjeder": return alle.map { med($0, ["tekst": $0["tekst"] as? String ?? "Tegning", "sett": Self.ja($0["sett"])]) }.sorted { Self.tall($0["tid"]) ?? 0 > Self.tall($1["tid"]) ?? 0 }
        case "hus": return alle.map { x in let a = x["attr"] as? JSONRad; return med(x, ["batteri": Self.tall(a?["batteri"]) ?? Self.tall(a?["battery_level"])]) }
        case "musikk": return alle.map { med($0, ["spiller": Self.ja($0["spiller"])]) }
        case "moter": return ettertid(alle.map { med($0, ["saker": Double(($0["saker"] as? [Any])?.count ?? 0)]) }, "start")
        case "penger": return alle.map { x in let m = Self.tall(x["mal"]) ?? 0; return med(x, ["prosent": m != 0 ? Self.rund((Self.tall(x["naa"]) ?? 0) / m * 100) : nil]) }
        case "post": return alle
        default: return []
        }
    }
    /// Som Math.round: en halv rundes opp
    private static func rund(_ x: Double) -> Double { (x + 0.5).rounded(.down) }

    private func sil(_ r: JSONRad, _ s: JSONRad) -> Bool {
        let v = r[s["felt"] as? String ?? ""], m = s["verdi"]
        func lik() -> Bool {
            if let a = v as? String, let c = m as? String { return a.lowercased() == c.lowercased() }
            guard let a = v as? NSNumber, let c = m as? NSNumber else { return false }
            return a == c && (CFGetTypeID(a) == CFBooleanGetTypeID()) == (CFGetTypeID(c) == CFBooleanGetTypeID())
        }
        switch s["er"] as? String {
        case "lik": return lik()
        case "ikke": return !lik()
        case "over": return Self.tall(v).map { $0 > Self.tall(m) ?? .infinity } ?? false
        case "under": return Self.tall(v).map { $0 < Self.tall(m) ?? -.infinity } ?? false
        case "inneholder": return (v as? String)?.lowercased().contains((m as? String ?? "").lowercased()) ?? false
        case let e?:
            guard let t = Self.tall(v).map(Self.dato) else { return false }
            switch e {
            case "fremover": return t >= nå
            case "idag": return t >= dagstart(nå) && t < dagstart(nå, 1)
            case "imorgen": return t >= dagstart(nå, 1) && t < dagstart(nå, 2)
            default: return t >= ukestart(nå) && t < ukestart(nå, 1)
            }
        case nil: return false
        }
    }

    func rader(_ kort: String, _ hvor: Any?) -> (tilstand: Tilstand, rader: [JSONRad]) {
        guard let k = Self.katalog[kort], let d = data[k.fra] else { return (.mangler, []) }
        let status = Tilstand(rawValue: d["status"] as? String ?? "") ?? .mangler, innhold = d["data"]
        if innhold == nil || innhold is NSNull { return (status == .klar ? .henter : status, []) }
        if status == .laast || status == .mangler { return (status, []) }
        let siler = hvor as? [JSONRad] ?? []
        return (.klar, radene(kort, innhold).filter { r in siler.allSatisfy { sil(r, $0) } })
    }

    // MARK: Verdier

    func regn(_ v: JSONRad) -> Svar {
        switch v["slag"] as? String {
        case "fast": return Svar(tall: Self.tall(v["tall"]))
        case "dato":
            guard let d = fraDato(v["dato"]) else { return Svar(tilstand: .feil) }
            return Svar(tall: Double(v["hva"] as? String == "til" ? dagerMellom(nå, d) : dagerMellom(d, nå)), slag: .dager)
        case "teller":
            let navn = v["teller"] as? String ?? "", mine = logg.filter { $0["t"] as? String == navn }
            if v["hva"] as? String == "dagerSiden" { return Svar(tall: mine.last.flatMap { Self.tall($0["tid"]) }.map { Double(max(0, dagerMellom(Self.dato($0), nå))) }, slag: .dager) }
            let p = v["periode"] as? String ?? "alt", fra = start(p)
            return Svar(tall: mine.filter { Self.dato(Self.tall($0["tid"]) ?? 0) >= fra }.reduce(0) { $0 + (Self.tall($1["n"]) ?? 0) } + (p == "alt" ? Self.tall(eldre[navn]) ?? 0 : 0))
        case "kilde":
            guard let kort = v["kilde"] as? String, let k = Self.katalog[kort] else { return Svar(tilstand: .feil) }
            let (tilstand, r) = rader(kort, v["hvor"]), hva = v["hva"] as? String ?? "", felt = v["felt"] as? String ?? ""
            guard tilstand == .klar else { return Svar(tilstand: tilstand) }
            if hva == "antall" { return Svar(tall: Double(r.count)) }
            if hva == "forste" {
                let x = r.lazy.compactMap { $0[felt] }.first
                if let n = x as? NSNumber, CFGetTypeID(n) == CFBooleanGetTypeID() { return Svar(tekst: n.boolValue ? "Ja" : "Nei", slag: .tekst) }
                return Svar(tall: Self.tall(x), tekst: x as? String, slag: k.tid.contains(felt) ? .tid : k.tall.contains(felt) ? .tall : .tekst)
            }
            let t = r.compactMap { Self.tall($0[felt]) }
            guard !t.isEmpty else { return Svar(tall: hva == "sum" ? 0 : nil) }
            let sum = t.reduce(0, +)
            return Svar(tall: hva == "sum" ? sum : hva == "snitt" ? sum / Double(t.count) : hva == "minst" ? t.min() : t.max())
        default: return Svar(tilstand: .feil)
        }
    }

    private func stemmer(_ v: JSONRad) -> Bool {
        if let d = v["dager"] as? [NSNumber] { return d.map(\.intValue).contains((kal.component(.weekday, from: nå) + 5) % 7 + 1) }
        if let k = v["klokka"] as? JSONRad {
            func m(_ s: Any?) -> Int { let d = (s as? String ?? "").split(separator: ":").compactMap { Int($0) }; return d.count == 2 ? d[0] * 60 + d[1] : 0 }
            let f = m(k["fra"]), t = m(k["til"]), n = kal.component(.hour, from: nå) * 60 + kal.component(.minute, from: nå)
            return f <= t ? n >= f && n < t : n >= f || n < t
        }
        guard let verdi = v["verdi"] as? JSONRad, let x = regn(verdi).tall, let t = Self.tall(v["tall"]) else { return false }
        switch v["er"] as? String { case "over": return x > t; case "under": return x < t; case "minst": return x >= t; case "hoyst": return x <= t; default: return x == t }
    }

    /// Fargen, symbolet og navnet etter reglene. Den siste som stemmer, vinner.
    var utseende: (farge: String, symbol: String, tekst: String?) {
        var u = (farge: b["farge"] as? String ?? "grå", symbol: b["symbol"] as? String ?? "stjerne", tekst: String?.none)
        for r in b["regler"] as? [JSONRad] ?? [] where (r["naar"] as? [JSONRad] ?? []).allSatisfy(stemmer) {
            u = (r["farge"] as? String ?? u.farge, r["symbol"] as? String ?? u.symbol, r["tekst"] as? String ?? u.tekst)
        }
        return u
    }
    var navn: String { utseende.tekst ?? b["navn"] as? String ?? "" }
    /// En widget kan ikke bli borte: da dempes den
    var vises: Bool { (b["vis"] as? [JSONRad] ?? []).allSatisfy { v in (v["verdi"] as? JSONRad).map { regn($0).tilstand != .klar } == true || stemmer(v) } }

    // MARK: Tekst

    static func tallTekst(_ n: Double) -> String {
        let r = abs(n) >= 100 ? rund(n) : rund(n * 10) / 10, hel = abs(r)
        let deler = String(format: hel == hel.rounded() ? "%.0f" : "%.1f", hel).split(separator: ".")
        var s = "", siffer = Array(deler[0])
        while siffer.count > 3 { s = "\u{00A0}" + String(siffer.suffix(3)) + s; siffer.removeLast(3) }
        return (r < 0 ? "−" : "") + String(siffer) + s + (deler.count > 1 ? "," + deler[1] : "")
    }
    func naarTekst(_ m: Double, klokke: Bool = true) -> String {
        let d = Self.dato(m), n = dagerMellom(nå, d), k = String(format: "%02d:%02d", kal.component(.hour, from: d), kal.component(.minute, from: d))
        let uke = ["Søndag", "Mandag", "Tirsdag", "Onsdag", "Torsdag", "Fredag", "Lørdag"], mnd = ["jan", "feb", "mars", "april", "mai", "juni", "juli", "aug", "sep", "okt", "nov", "des"]
        let år = kal.component(.year, from: d)
        let dag = n == 0 ? "I dag" : n == 1 ? "I morgen" : n == -1 ? "I går" : n > 1 && n < 7 ? uke[kal.component(.weekday, from: d) - 1]
            : "\(kal.component(.day, from: d)). \(mnd[kal.component(.month, from: d) - 1])" + (år == kal.component(.year, from: nå) ? "" : " \(år)")
        return klokke && k != "00:00" ? "\(dag) \(k)" : dag
    }
    /// Det store tallet og enheten
    func tekst(_ v: JSONRad, enhet: String? = nil) -> (stor: String, enhet: String) {
        let s = regn(v)
        guard s.tilstand == .klar else { return ("", Self.hvorfor(s.tilstand)) }
        guard let t = s.tall else { return s.tekst.map { ($0, enhet ?? "") } ?? (s.slag == .dager ? ("", "Ikke gjort ennå") : ("", "Ingenting nå")) }
        switch s.slag {
        case .tid: return (naarTekst(t), "")
        case .dager:
            if t == 0 { return ("I dag", "") }
            let dager = abs(t) == 1 ? "dag" : "dager", siden = v["slag"] as? String == "teller" || v["hva"] as? String == "siden"
            return (Self.tallTekst(abs(t)), dager + ((siden && t > 0) || (!siden && t < 0) ? " siden" : " igjen"))
        default: return (Self.tallTekst(t), enhet ?? "")
        }
    }
    static func hvorfor(_ t: Tilstand) -> String {
        switch t { case .klar: ""; case .henter: "Henter"; case .laast: "Vises på veggen når den er åpen"; case .mangler: "Åpne Hjemme for å koble til"; case .feil: "Fikk ikke hentet" }
    }
    func celle(_ kort: String, _ felt: String, _ r: JSONRad) -> String {
        guard let v = r[felt] else { return "" }
        if let s = v as? String { return s }
        if let n = v as? NSNumber, CFGetTypeID(n) == CFBooleanGetTypeID() { return n.boolValue ? "Ja" : "Nei" }
        guard let t = Self.tall(v) else { return "" }
        if Self.katalog[kort]?.tid.contains(felt) == true { return naarTekst(t, klokke: !Self.ja(r["heldag"])) }
        return Self.tallTekst(t) + ((kort == "vaer" && felt == "temp") || (kort == "vaerdager" && felt != "nedbor") ? "°" : "")
    }

    // MARK: Til en widget

    enum Del {
        case tall(stor: String, enhet: String, under: String?)
        case tekst(String, stor: Bool)
        case symbol(String)
        case ring(andel: Double, tekst: String, enhet: String, stolpe: Bool)
        case liste([(String, String)], tom: String)
        case knapp(tekst: String, symbol: String?, teller: String?, antall: Double, app: String?)
    }
    /// Hvordan en kloss vises i en widget. nil: hoppes over.
    func del(_ k: JSONRad) -> Del? {
        let verdi = k["verdi"] as? JSONRad
        switch k["kloss"] as? String {
        case "tall": guard let verdi else { return nil }; let t = tekst(verdi, enhet: k["enhet"] as? String); return .tall(stor: t.stor, enhet: t.enhet, under: k["under"] as? String)
        case "tekst":
            let v = verdi.map { x -> String in let t = tekst(x); return [t.stor, t.enhet].filter { !$0.isEmpty }.joined(separator: " ") }
            return .tekst([k["tekst"] as? String, v].compactMap { $0 }.joined(separator: " "), stor: k["str"] as? String == "stor")
        case "symbol": return .symbol(Self.symboler[k["symbol"] as? String ?? ""] ?? "star.fill")
        case "ring", "framdrift":
            guard let verdi, let mal = Self.tall(k["mal"]), mal > 0 else { return nil }
            let s = regn(verdi)
            guard s.tilstand == .klar, let t = s.tall else { return .tall(stor: "", enhet: tekst(verdi).enhet, under: nil) }
            return .ring(andel: min(1, max(0, t / mal)), tekst: "\(Self.tallTekst(t)) av \(Self.tallTekst(mal))", enhet: k["enhet"] as? String ?? "", stolpe: k["kloss"] as? String == "framdrift")
        case "liste":
            guard let kort = k["kilde"] as? String, let kk = Self.katalog[kort] else { return nil }
            let (t, r) = rader(kort, k["hvor"])
            if t != .klar { return .liste([], tom: Self.hvorfor(t)) }
            let under = k["under"] as? String
            return .liste(r.prefix(Int(Self.tall(k["maks"]) ?? 50)).map { rad in (celle(kort, kk.tittel, rad), under.map { celle(kort, $0, rad) } ?? "") }, tom: "Ingenting nå")
        case "avkryssing":
            let p = k["punkter"] as? [JSONRad] ?? [], fra = k["nullstill"] as? String == "dag" ? dagstart(nå) : k["nullstill"] as? String == "uke" ? ukestart(nå) : .distantPast
            let n = p.filter { q in (q["id"] as? String).flatMap { Self.tall(kryss[$0]) }.map { $0 > 0 && Self.dato($0) >= fra } ?? false }.count
            return .ring(andel: p.isEmpty ? 0 : Double(n) / Double(p.count), tekst: "\(n) av \(p.count)", enhet: "", stolpe: true)
        case "graf":
            if let t = k["teller"] as? String {
                let per = k["per"] as? String ?? "dag"
                return .tall(stor: tekst(["slag": "teller", "teller": t, "hva": "antall", "periode": per == "dag" ? "idag" : per]).stor, enhet: per == "dag" ? "i dag" : per == "uke" ? "denne uka" : "denne måneden", under: nil)
            }
            guard let kort = k["kilde"] as? String, let f = k["felt"] as? String else { return nil }
            let t = tekst(["slag": "kilde", "kilde": kort, "hva": "forste", "felt": f, "hvor": k["hvor"] ?? [JSONRad]()])
            return .tall(stor: t.stor, enhet: t.enhet, under: nil)
        case "historikk":
            let sist = logg.last { $0["t"] as? String == k["teller"] as? String }.flatMap { Self.tall($0["tid"]) }
            return .tekst(sist.map { "Sist " + naarTekst($0) } ?? "Ikke gjort ennå", stor: false)
        case "knapp":
            let h = k["handling"] as? JSONRad ?? [:], gjor = h["gjor"] as? String
            return .knapp(tekst: k["tekst"] as? String ?? "", symbol: (k["symbol"] as? String).flatMap { Self.symboler[$0] }, teller: gjor == "tell" ? h["teller"] as? String : nil, antall: Self.tall(h["antall"]) ?? 1, app: gjor == "aapne" ? h["app"] as? String : nil)
        default: return nil
        }
    }

    enum Størrelse { case liten, middels, stor }
    /// Klossene som får være med, etter reglene i SKJEMA.md
    func deler(_ s: Størrelse) -> (vis: [Del], knapper: [Del]) {
        let liten = b["liten"] as? [JSONRad] ?? [], stor = b["stor"] as? [JSONRad] ?? []
        func erKnapp(_ k: JSONRad) -> Bool { k["kloss"] as? String == "knapp" }
        var valgt = liten
        if s == .stor { for k in stor where !valgt.contains(where: { ($0 as NSDictionary).isEqual(to: k) }) { valgt.append(k) } }
        let vis = valgt.filter { !erKnapp($0) }.compactMap(del), knapper = valgt.filter(erKnapp).compactMap(del)
        return (Array(vis.prefix(s == .liten ? 1 : s == .middels ? 3 : 7)), Array(knapper.prefix(s == .liten ? 1 : 2)))
    }
    /// Til menylinja og de runde widgetene: symbolet og den første verdien
    var kort: String? {
        for k in b["liten"] as? [JSONRad] ?? [] {
            switch del(k) {
            case .tall(let s, _, _)?: return s.isEmpty ? nil : s
            case .ring(_, let t, _, _)?: return t.components(separatedBy: " av ").first
            default: continue
            }
        }
        return nil
    }
}
