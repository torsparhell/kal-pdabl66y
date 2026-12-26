import Foundation

/// Klokkeslett og dato på norsk, alltid 24 timer. Skrevet uten systemets formater: de følger 12/24-timersvalget på enheten,
/// også når språket er satt til norsk, og ga «10:49 pm».
enum Klokke {
    private static let dager = ["søn.", "man.", "tir.", "ons.", "tor.", "fre.", "lør."]
    private static let maaneder = ["jan.", "feb.", "mars", "april", "mai", "juni", "juli", "aug.", "sep.", "okt.", "nov.", "des."]
    private static func deler(_ d: Date, _ sone: TimeZone) -> DateComponents {
        var k = Calendar(identifier: .gregorian)
        k.timeZone = sone
        return k.dateComponents([.month, .day, .weekday, .hour, .minute], from: d)
    }
    /// «22.49», «04.15»
    static func tid(_ d: Date, sone: TimeZone = .current) -> String {
        let c = deler(d, sone), m = c.minute ?? 0
        let t = c.hour ?? 0
        return "\(t < 10 ? "0" : "")\(t).\(m < 10 ? "0" : "")\(m)"
    }
    /// «26. des. 22.49»
    static func datoTid(_ d: Date, sone: TimeZone = .current) -> String {
        let c = deler(d, sone)
        return "\(c.day ?? 1). \(maaneder[(c.month ?? 1) - 1]) \(tid(d, sone: sone))"
    }
    /// «lør. 22.49»
    static func ukedagTid(_ d: Date, sone: TimeZone = .current) -> String {
        "\(dager[(deler(d, sone).weekday ?? 1) - 1]) \(tid(d, sone: sone))"
    }
}
