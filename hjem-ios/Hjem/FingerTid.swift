import Foundation

/// Hvor lenge fingeren holder e-posten og pengene åpne. Ren regning, prøvd i tester/Tester/Hjem.
enum FingerTid {
    /// Valget «Til jeg låser selv». Finnes bare på telefonen; veggskjermen henger der andre går forbi.
    static let tilJegLåser = 0

    static func standard(telefon: Bool) -> Int { telefon ? 15 : 2 }
    static func valg(telefon: Bool) -> [Int] { telefon ? [2, 5, 15, 30, tilJegLåser] : [1, 2, 5, 10, 30] }

    static func til(minutter: Int, telefon: Bool, fra: Date) -> Date {
        if minutter == tilJegLåser, telefon { return .distantFuture }
        return fra.addingTimeInterval(TimeInterval((minutter > 0 ? minutter : standard(telefon: telefon)) * 60))
    }
}
