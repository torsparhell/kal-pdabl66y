import Foundation

enum Hjelp {
    static let maaneder = ["januar", "februar", "mars", "april", "mai", "juni", "juli", "august", "september", "oktober", "november", "desember"]
    static func dato(_ d: Dag) -> String { "\(d.dag). \(maaneder[d.maaned - 1]) \(d.aar)" }
}