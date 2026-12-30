import Foundation

struct Abo: Identifiable, Codable {
    let id: String
    var navn: String
    var pris: Double
    var hverMaaned: Int
    var delesMed: Int
    var startdato: Date
    var stoppdato: Date?
}
