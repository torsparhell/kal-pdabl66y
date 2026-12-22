// FELLES KALENDER (felles/Kalender) – se felles/README.md.
import Foundation

/// Valgene under «Gjentas» i hendelsesskjemaet. Samme regler på iPhone og Mac (før hadde hver sin kopi, gk-felles-1-20).
enum GjentakelseValg: String, CaseIterable, Identifiable {
    case none, daily, weekly, biweekly, monthly, yearly, custom
    var id: String { rawValue }
    var title: String {
        switch self {
        case .none: return "Aldri"
        case .daily: return "Hver dag"
        case .weekly: return "Hver uke"
        case .biweekly: return "Annenhver uke"
        case .monthly: return "Hver måned"
        case .yearly: return "Hvert år"
        case .custom: return "Egendefinert"
        }
    }

    /// Ukedagene i rekkefølge: koden i regelen og bokstaven på knappen
    static let dager: [(String, String)] = [("MO", "M"), ("TU", "T"), ("WE", "O"), ("TH", "T"), ("FR", "F"), ("SA", "L"), ("SU", "S")]

    /// Valget som passer til regelen. `egendefinert`: Tor har valgt «Egendefinert» selv.
    static func finn(_ regel: RecurrenceRule?, egendefinert: Bool) -> GjentakelseValg {
        guard let r = regel else { return .none }
        if egendefinert { return .custom }
        let enkelUke = r.byDay.count <= 1 && r.extra.isEmpty
        switch (r.frequency, r.interval) {
        case (.daily, 1) where r.extra.isEmpty: return .daily
        case (.weekly, 1) where enkelUke: return .weekly
        case (.weekly, 2) where enkelUke: return .biweekly
        case (.monthly, 1) where r.extra.isEmpty && r.byDay.isEmpty: return .monthly
        case (.yearly, 1) where r.extra.isEmpty: return .yearly
        default: return .custom
        }
    }

    /// Regelen når dette valget gjøres. Slutten (dato eller antall) beholdes.
    func regel(fra gammel: RecurrenceRule?) -> RecurrenceRule? {
        var ny: RecurrenceRule?
        switch self {
        case .none: ny = nil
        case .daily: ny = RecurrenceRule(frequency: .daily)
        case .weekly: ny = RecurrenceRule(frequency: .weekly)
        case .biweekly: ny = RecurrenceRule(frequency: .weekly, interval: 2)
        case .monthly: ny = RecurrenceRule(frequency: .monthly)
        case .yearly: ny = RecurrenceRule(frequency: .yearly)
        case .custom: ny = gammel ?? RecurrenceRule(frequency: .weekly, interval: 2)
        }
        ny?.until = gammel?.until
        ny?.count = gammel?.until == nil ? gammel?.count : nil
        return ny
    }
}

extension RecurrenceRule {
    /// Hvordan serien slutter: 0 aldri, 1 på dato, 2 etter antall ganger
    var sluttvalg: Int {
        get { until != nil ? 1 : (count != nil ? 2 : 0) }
        set {
            switch newValue {
            case 1: count = nil; until = CalendarMath.add(.month, 3, to: Date())
            case 2: until = nil; count = 10
            default: until = nil; count = nil
            }
        }
    }

    /// Slår en ukedag av eller på, i riktig rekkefølge
    mutating func veksle(dag: String) {
        var d = Set(byDay)
        if d.remove(dag) == nil { d.insert(dag) }
        byDay = GjentakelseValg.dager.map(\.0).filter { d.contains($0) }
    }
}
