import Foundation

/// Regler som før lå fast i koden, lest fra raden «hjem.tillatt» (`regler`) på serveren (Tor 28.12.2026: «den typen jeg kom til å
/// ønske å kunne endre uten nye bygg»). Standarden er som før, og bare verdier innenfor grensene brukes.
enum HjemRegel: String, CaseIterable {
    /// Uten signal så lenge (s): lås igjen. «Lås nå» holder Bluetooth ute så lenge (s).
    case naerGlem, naerSperre
    /// Så mye sterkere må den ene være (dB) når begge står der, og grensen for «i rommet» (dBm)
    case naerForskjell, naerRommet
    var standard: Double {
        switch self {
        case .naerGlem: 12
        case .naerSperre: 60
        case .naerForskjell: 6
        case .naerRommet: -75
        }
    }
    var lov: ClosedRange<Double> {
        switch self {
        case .naerGlem: 3...300
        case .naerSperre: 0...3600
        case .naerForskjell: 0...40
        case .naerRommet: -100 ... -30
        }
    }
    static let nøkkel = "hjem.regler"
    var verdi: Double { Self.tall(UserDefaults.standard.dictionary(forKey: Self.nøkkel)?[rawValue], standard, lov) }
    static func tall(_ v: Any?, _ standard: Double, _ lov: ClosedRange<Double>) -> Double {
        guard let t = v as? Double, t.isFinite else { return standard }
        return min(lov.upperBound, max(lov.lowerBound, t))
    }
}

/// Hvordan låsen virker på en enhet. Leses fra raden «hjem.tillatt» (`laas`: {"iphone": {…}, "ipad": {…}}), som koden over nett
/// ikke kan skrive, så neste endring i låsen ikke trenger et bygg.
struct LåsRegel: Codable, Equatable {
    /// Spør om fingeren når den åpnes
    var finger: Bool
    /// Står som han valgte til han velger noe annet: ingen tid, og det samme når appen startes igjen
    var husk: Bool

    /// iPhone: en vanlig bryter (Tor 28.12.2026: «Jeg orker ikke måtte bruke tommelen»). iPaden på veggen: som før.
    static func standard(telefon: Bool) -> LåsRegel { telefon ? LåsRegel(finger: false, husk: true) : LåsRegel(finger: true, husk: false) }
    struct Rad: Codable, Equatable { var finger: Bool?; var husk: Bool? }
    static func les(_ rad: Rad?, telefon: Bool) -> LåsRegel {
        let s = standard(telefon: telefon)
        return LåsRegel(finger: rad?.finger ?? s.finger, husk: rad?.husk ?? s.husk)
    }
}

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
