import Foundation

/// Ett sett i en øvelse. Ferdige sett er det Tor faktisk løftet; uferdige er planen.
struct Sett: Codable, Identifiable, Hashable {
    var id = UUID()
    var kg: Double
    var reps: Int
    var ferdig = false
    var tid: Date?
    var rekord = false
    /// Settype (designgjennomgangen 20.12.2026): nil = vanlig, ellers «oppvarming», «drop» eller «failure».
    var type: String? = nil
    /// Hvor tungt settet kjentes (RPE 6–10), valgfritt.
    var rpe: Double? = nil

    static let typer: [(kode: String?, navn: String, kort: String)] = [
        (nil, "Vanlig", ""), ("oppvarming", "Oppvarming", "O"), ("drop", "Dropsett", "D"), ("failure", "Til failure", "F"),
    ]
    var typeNavn: String { Self.typer.first { $0.kode == type }?.navn ?? "Vanlig" }
    /// «Oppvarming · RPE 8» o.l. – tom for vanlige sett uten RPE.
    var merknad: String {
        var d: [String] = []
        if type != nil { d.append(typeNavn) }
        if let rpe { d.append("RPE \(Format.kg(rpe))") }
        return d.joined(separator: " · ")
    }
}

struct Mal: Codable, Hashable {
    var sett: Int
    var reps: Int
    var kg: Double
    var hvileSek: Int
}

struct Ovelse: Codable, Identifiable, Hashable {
    var id = UUID()
    var navn: String
    var utstyr: String?
    var muskler: [String]
    var mal: Mal
    var sett: [Sett]
    var tips: String?
    /// Supersett: øvelser med samme bokstav tas annenhver gang uten hvile; hvilen kommer etter runden.
    var gruppe: String?
    /// Eget notat for øvelsen (sete, grep, innstilling på apparatet). Følger med når økta gjentas eller blir rutine.
    var notat: String? = nil

    var ferdigeSett: [Sett] { sett.filter(\.ferdig) }
    var nesteSett: Sett? { sett.first { !$0.ferdig } }
    var erFerdig: Bool { !sett.isEmpty && sett.allSatisfy(\.ferdig) }
}

/// Det coachen leser av humøret underveis (fra det Tor sier).
struct Humor: Codable, Hashable {
    var tid = Date()
    var energi: Int?
    var stemning: Int?
    var trygghet: Int?
    var ord: String?
}

struct Dagsform: Codable, Hashable {
    var energi = 3              // 1 tom … 5 topp
    var minutter = 45
    var lyst = "Pump"
    var kropp = "Fin"
    var senter = "Litt folk"
    var sagt = ""
    /// Det Apple Klokka/Helse sier om formen i dag (Apples readiness, valgt av Tor i arket): Hvil, Rolig, Klar, Kjør på.
    var apple: String?
    /// Hvordan PT-programmet skal brukes i dag: «Ta hensyn» (standard), «Følg det» eller «Ikke i dag».
    var pt: String?
}

/// En lagret rutine: øvelsene med sett, reps, kg og hvile fra økta den ble lagret fra.
struct Rutine: Codable, Identifiable, Hashable {
    var id = UUID()
    var navn: String
    var ovelser: [Ovelse]
    var lagret = Date()
}

struct Endring: Codable, Hashable {
    var tid = Date()
    var tekst: String
}

struct Okt: Codable, Identifiable, Hashable {
    var id = UUID()
    var start = Date()
    var slutt: Date?
    var navn: String
    var hvorfor: String?
    var ovelser: [Ovelse]
    var aktiv = 0
    var dagsform: Dagsform?
    var humor: [Humor] = []
    var endringer: [Endring] = []
    var oppsummering: String?
    var neste: String?
    var folelse: String?
    var delt = false

    var alleFerdigeSett: [Sett] { ovelser.flatMap(\.ferdigeSett) }
    var volum: Double { alleFerdigeSett.reduce(0) { $0 + $1.kg * Double($1.reps) } }
    var antallSett: Int { alleFerdigeSett.count }
    var rekorder: Int { alleFerdigeSett.filter(\.rekord).count }
    var minutter: Int { Int(((slutt ?? Date()).timeIntervalSince(start) / 60).rounded()) }
    var aktivOvelse: Ovelse? { ovelser.indices.contains(aktiv) ? ovelser[aktiv] : nil }

    /// Gjennomsnittlig hvile mellom sett, i sekunder (fra tidspunktene settene ble haket av).
    var snittHvile: Int? {
        let tider = alleFerdigeSett.compactMap(\.tid).sorted()
        guard tider.count > 2 else { return nil }
        let pauser = zip(tider, tider.dropFirst()).map { $1.timeIntervalSince($0) }.filter { $0 < 600 }
        guard !pauser.isEmpty else { return nil }
        return Int(pauser.reduce(0, +) / Double(pauser.count))
    }
}

struct Utstyr: Codable, Identifiable, Hashable {
    var id = UUID()
    var senter: String
    var navn: String
    var merke: String?
    var type: String?
    var ovelser: [String]
    var bruk: String?
}

/// Det appen husker om Tor: senteret, når det er fullt (lært av det han selv sier), og coachens notater.
struct Profil: Codable, Hashable {
    var senter = "Mitt senter"
    /// "ukedag-time" → rapporter (0 tomt, 1 litt folk, 2 fullt)
    var travelhet: [String: [Int]] = [:]
    var notater: [String] = []
    /// Programmet PT-en har foreslått (Tor 15.12.2026): et alternativ coachen tar hensyn til, ikke noe han må følge.
    var pt: String?
    /// Lagrede rutiner (designgjennomgangen 20.12.2026, som i Hevy). Synkes med resten av profilen.
    var rutiner: [Rutine]? = nil
}

/// Svaret fra coachen når den lager dagens økt (loft-coach, handling lag_okt).
struct Plan: Decodable {
    struct PlanOvelse: Decodable {
        var navn: String
        var utstyr: String?
        var muskler: [String]
        var sett: Int
        var reps: Int
        var kg: Double
        var hvileSek: Int
        var tips: String?
        var gruppe: String?
    }
    var navn: String
    var minutter: Int
    var hvorfor: String
    var ovelser: [PlanOvelse]
    var apning: String
}

extension Plan.PlanOvelse {
    var somOvelse: Ovelse {
        let mal = Mal(sett: max(1, sett), reps: max(1, reps), kg: max(0, kg), hvileSek: max(30, hvileSek))
        return Ovelse(navn: navn, utstyr: utstyr, muskler: muskler, mal: mal,
                      sett: (0..<mal.sett).map { _ in Sett(kg: mal.kg, reps: mal.reps) }, tips: tips, gruppe: gruppe)
    }
}

/// Svaret fra coachen på det Tor sa (handling prat).
struct CoachSvar: Decodable {
    struct Logg: Decodable { var ovelse: String?; var kg: Double?; var reps: Int }
    struct CoachEndring: Decodable {
        var type: String
        var ovelse: String?
        var verdi: Double?
        var ny: Plan.PlanOvelse?
        var med: String?
        var hvorfor: String?
    }
    struct CoachHumor: Decodable { var energi: Int?; var stemning: Int?; var trygghet: Int?; var ord: String? }
    var si: String
    var tilMeg: Bool
    var humor: CoachHumor?
    var logg: [Logg]?
    var endringer: [CoachEndring]?
}

struct Apparat: Decodable {
    var gjenkjent: Bool
    var navn: String
    var merke: String?
    var type: String
    var ovelser: [String]
    var bruk: String?
}

struct Oppsummering: Decodable {
    var tekst: String
    var neste: String?
}

/// En økt noen har delt (trening_delte_okter). Bare sammendraget, aldri rådata.
struct DeltOkt: Codable, Identifiable, Hashable {
    struct Sammendrag: Codable, Hashable {
        var navn: String?
        var minutter: Int?
        var kg: Double?
        var sett: Int?
        var rekorder: Int?
    }
    var id: UUID
    var eier: UUID
    var app: String
    var tid: Date
    var sammendrag: Sammendrag
}

enum Format {
    static func kg(_ v: Double) -> String {
        v == v.rounded() ? String(Int(v)) : String(format: "%.1f", v).replacingOccurrences(of: ".", with: ",")
    }
    static func tonn(_ v: Double) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.locale = Locale(identifier: "nb_NO")
        f.maximumFractionDigits = 0
        return (f.string(from: NSNumber(value: v)) ?? "\(Int(v))") + " kg"
    }
    /// «1 rekord», «2 rekorder».
    static func antall(_ n: Int, _ en: String, _ flere: String) -> String { "\(n) \(n == 1 ? en : flere)" }
    static func tid(_ sek: Int) -> String { String(format: "%d:%02d", sek / 60, sek % 60) }

    /// «= en voksen elefant»: noe å sammenligne volumet med.
    static func dyr(_ kg: Double) -> String {
        let liste: [(Double, String)] = [(6000, "en voksen elefant"), (3500, "et neshorn"), (1500, "en bil"),
                                          (700, "en hest"), (300, "et flygel"), (100, "en panda"), (0, "en hund")]
        return liste.first { kg >= $0.0 }?.1 ?? "en hund"
    }
}
