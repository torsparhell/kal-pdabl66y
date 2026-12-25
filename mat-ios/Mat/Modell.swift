import Foundation

/// Næringsstoffene Mat kan telle. Navnene er de samme som i Edge-funksjonen «mat» og i databasen.
enum Naering: String, Codable, CaseIterable, Identifiable {
    case kcal, protein, fiber, karbo, fett, sukker, mettet, salt, jern
    var id: String { rawValue }

    var navn: String {
        switch self {
        case .kcal: "Kalorier"
        case .protein: "Protein"
        case .fiber: "Fiber"
        case .karbo: "Karbo"
        case .fett: "Fett"
        case .sukker: "Sukker"
        case .mettet: "Mettet fett"
        case .salt: "Salt"
        case .jern: "Jern"
        }
    }
    var enhet: String { self == .kcal ? "kcal" : self == .jern ? "mg" : "g" }
    /// Stegene på − og + når målet settes
    var steg: Double { self == .kcal ? 50 : self == .salt || self == .jern ? 1 : 5 }
    /// Et sted å begynne når målet legges til. Tor stiller det selv.
    var start: Double {
        switch self {
        case .kcal: 2200
        case .protein: 130
        case .fiber: 30
        case .karbo: 250
        case .fett: 75
        case .sukker: 50
        case .mettet: 25
        case .salt: 6
        case .jern: 9
        }
    }
    var minst: Double { self == .kcal ? 1500 : steg }
    /// «Minst» for det man vil ha nok av, «Helst under» for resten
    var retning: Maal.Retning { [.protein, .fiber, .jern].contains(self) ? .minst : .under }
}

struct Maal: Codable, Equatable, Identifiable {
    enum Retning: String, Codable { case minst, under }
    var naering: Naering
    var retning: Retning
    var verdi: Double
    var id: String { naering.rawValue }
    static func nytt(_ n: Naering) -> Maal { Maal(naering: n, retning: n.retning, verdi: n.start) }
}

struct Profil: Codable, Equatable {
    var maal: [Maal] = [.nytt(.protein), .nytt(.fiber), .nytt(.sukker)]
}

struct Porsjon: Codable, Equatable, Hashable { var navn: String; var gram: Double }

/// Én matvare i et måltid. `per100` er per 100 g eller ml.
struct Vare: Codable, Equatable, Identifiable {
    var id = UUID()
    var navn: String
    var gram: Double
    var mengde: String
    var per100: [String: Double]
    var kilde: String
    var kildeId: String?
    var kildeNavn: String?
    var porsjoner: [Porsjon] = []

    enum CodingKeys: String, CodingKey {
        case navn, gram, mengde, per100, kilde, porsjoner
        case kildeId = "kilde_id", kildeNavn = "kilde_navn"
    }

    init(navn: String, gram: Double, mengde: String, per100: [String: Double], kilde: String, porsjoner: [Porsjon] = []) {
        self.navn = navn; self.gram = gram; self.mengde = mengde; self.per100 = per100; self.kilde = kilde; self.porsjoner = porsjoner
    }

    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        navn = try c.decode(String.self, forKey: .navn)
        gram = try c.decode(Double.self, forKey: .gram)
        mengde = try c.decodeIfPresent(String.self, forKey: .mengde) ?? ""
        per100 = try c.decodeIfPresent([String: Double].self, forKey: .per100) ?? [:]
        kilde = try c.decodeIfPresent(String.self, forKey: .kilde) ?? "anslag"
        kildeId = try c.decodeIfPresent(String.self, forKey: .kildeId)
        kildeNavn = try c.decodeIfPresent(String.self, forKey: .kildeNavn)
        porsjoner = try c.decodeIfPresent([Porsjon].self, forKey: .porsjoner) ?? []
    }

    func verdi(_ n: Naering) -> Double { (per100[n.rawValue] ?? 0) * gram / 100 }

    /// Hvor tallene kommer fra, i vanlige ord
    var kildeTekst: String {
        switch kilde {
        case "matvaretabellen": "Matvaretabellen" + (kildeNavn.map { ": \($0)" } ?? "")
        case "kassalapp": "Kassalapp, varens næringstabell"
        case "openfoodfacts": "Open Food Facts, varens næringstabell"
        case "pakke": "Næringstabellen på pakka"
        default: "Claudes anslag"
        }
    }
}

struct Sporsmal: Codable, Equatable {
    struct Valg: Codable, Equatable, Identifiable {
        var tekst: String
        var varer: [Vare]
        var id: String { tekst }
    }
    var tekst: String
    var valg: [Valg]
}

struct Maltid: Codable, Equatable, Identifiable {
    var id = UUID()
    var tid = Date()
    var tittel = ""
    var varer: [Vare] = []
    var kilde = "tekst"

    // Bare på telefonen:
    /// Teksten som ikke er tolket ennå (tom tekst = bare bilde). nil = ferdig.
    var venter: String?
    /// Hvorfor tolkingen stoppet, når den gjorde det
    var stopp: String?
    var sporsmal: Sporsmal?
    var svar: String?
    /// Det Claude svarte sist, så det som rettes for hånd kan kjennes igjen når teksten tolkes på nytt
    var tolket: [Vare]?
    /// Hvor mange det var av hver vare før svaret på spørsmålet ble lagt til
    var forSvar: [String: Int]?

    func verdi(_ n: Naering) -> Double { varer.reduce(0) { $0 + $1.verdi(n) } }
    var harAnslag: Bool { varer.contains { $0.kilde == "anslag" } }
    /// Tittelen. Uten tittel: det han skrev, ellers navnene på varene.
    var visTittel: String {
        if !tittel.isEmpty { return tittel }
        if let venter, !venter.isEmpty { return venter }
        if !varer.isEmpty { return varer.map(\.navn).joined(separator: ", ") }
        return kilde == "bilde" ? "Bilde av maten" : "Måltid"
    }
}
