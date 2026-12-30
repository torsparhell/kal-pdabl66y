import Foundation

struct Regler {
    static let calendar = Calendar.current

    static func nesteTrekk(abo: Abo, fra dato: Date = Date()) -> Date? {
        guard let stopp = abo.stoppdato else {
            return finnNesteTrekk(abo: abo, startDate: dato)
        }
        guard let neste = finnNesteTrekk(abo: abo, startDate: dato) else {
            return nil
        }
        if neste <= stopp {
            return nil
        }
        return neste
    }

    private static func finnNesteTrekk(abo: Abo, startDate: Date) -> Date? {
        var k = 0
        while k < 1200 {
            let trekkDato = beregnTrekkDato(abo: abo, k: k)
            if trekkDato >= startDate {
                return trekkDato
            }
            k += 1
        }
        return nil
    }

    private static func beregnTrekkDato(abo: Abo, k: Int) -> Date {
        let startComponents = calendar.dateComponents([.year, .month, .day], from: abo.startdato)
        var newComponents = startComponents
        newComponents.month = (newComponents.month ?? 0) + k * abo.hverMaaned
        
        guard let baseDate = calendar.date(from: newComponents) else {
            return abo.startdato
        }
        
        let day = calendar.component(.day, from: abo.startdato)
        let year = calendar.component(.year, from: baseDate)
        let month = calendar.component(.month, from: baseDate)
        
        if let date = calendar.date(from: DateComponents(year: year, month: month, day: day)) {
            if calendar.component(.month, from: date) == month {
                return date
            }
        }
        
        var lastDayComponents = DateComponents(year: year, month: month, day: 1)
        lastDayComponents.day = -1
        return calendar.date(from: lastDayComponents)!
    }

    static func minAndel(abo: Abo) -> Double {
        let andel = abo.pris / Double(abo.delesMed)
        return ceil(andel * 100) / 100
    }

    static func iMaaned(abos: [Abo], iMaanedDato: Date) -> [(Date, String)] {
        var trekk = [(Date, String)]()
        for abo in abos {
            if let neste = Regler.nesteTrekk(abo: abo, fra: iMaanedDato) {
                let month = calendar.component(.month, from: neste)
                let year = calendar.component(.year, from: neste)
                let targetMonth = calendar.component(.month, from: iMaanedDato)
                let targetYear = calendar.component(.year, from: iMaanedDato)
                
                if month == targetMonth && year == targetYear {
                    trekk.append((neste, abo.navn))
                }
            }
        }
        
        return trekk.sorted { (a, b) in
            if a.0 != b.0 {
                return a.0 < b.0
            }
            return a.1 < b.1
        }
    }

    static func perAar(abo: Abo) -> Double {
        let andel = minAndel(abo: abo)
        return round((andel * 12 / Double(abo.hverMaaned)) * 100) / 100
    }

    static func beloep(_ amount: Double) -> String {
        let integerPart = Int(floor(amount))
        let fractionalPart = amount - Double(integerPart)
        
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 2
        formatter.groupingSeparator = " "
        formatter.decimalSeparator = ","
        
        let formattedInteger = formatter.string(from: NSNumber(value: Double(integerPart))) ?? ""
        
        if fractionalPart == 0 {
            return "\(formattedInteger) kr"
        } else {
            let formattedFraction = String(format: "%.2f", fractionalPart).replacingOccurrences(of: ".", with: ",")
            return "\(formattedInteger) \(formattedFraction) kr"
        }
    }
}
