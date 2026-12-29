import Foundation

/// Regnestykkene. Signaturene kan ikke endres.
enum Regler {
    static func nesteTrekk(_ a: Abonnement, iDag: Dag) -> Dag? { fatalError("TODO") }
    static func minAndel(_ a: Abonnement) -> Int { fatalError("TODO") }
    static func iMaaned(_ alle: [Abonnement], aar: Int, maaned: Int) -> [Trekk] { fatalError("TODO") }
    static func perAar(_ a: Abonnement) -> Int { fatalError("TODO") }
    static func beloep(_ ore: Int) -> String { fatalError("TODO") }
}
