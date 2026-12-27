import SwiftUI
import UIKit

// Det Gjøreliste-koden ellers får fra selve appen (Views.swift og RemindersSync.swift), og broen til Hjems innlogging.

let accent = Color(UIColor { $0.userInterfaceStyle == .dark
    ? UIColor(red: 0.18, green: 0.59, blue: 0.45, alpha: 1) : UIColor(red: 0.12, green: 0.42, blue: 0.33, alpha: 1) })
let accentFyll = Color(red: 0.12, green: 0.42, blue: 0.33)

/// Flisa skal aldri røre Påminnelser
@MainActor final class RemindersSync {
    static let shared = RemindersSync()
    func run(store: Store) async {}
}

/// Hjem eier innloggingen. Gjøreliste-koden får bare en gyldig nøkkel derfra og fornyer aldri selv –
/// to som fornyer samme nøkkel, logger ut hverandre.
public struct HjemOkt: Sendable {
    public let tilgang: String
    public let utloper: Double
    public let epost: String?
    public init(tilgang: String, utloper: Double, epost: String?) {
        self.tilgang = tilgang; self.utloper = utloper; self.epost = epost
    }
}
