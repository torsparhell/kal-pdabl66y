import Foundation

/// Hvor lenge fingeren holder e-posten og pengene åpne. Ren regning, prøvd i tester/Tester/Hjem.
enum FingerTid {
    /// Valget «Til jeg låser selv»
    static let tilJegLåser = 0
    static let valg = [1, 2, 5, 10, 15, 30, 60, tilJegLåser]

    static func standard(telefon: Bool) -> Int { telefon ? 15 : 2 }

    static func til(minutter: Int, standard: Int, fra: Date) -> Date {
        if minutter == tilJegLåser { return .distantFuture }
        return fra.addingTimeInterval(TimeInterval((minutter > 0 ? minutter : standard) * 60))
    }
}
