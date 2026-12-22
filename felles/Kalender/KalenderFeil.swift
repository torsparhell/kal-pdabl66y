// FELLES KALENDER (felles/Kalender) – se felles/README.md.
// Feil Tor får se i kalenderen lagres i `app_feil`, så Claude finner dem igjen (Tor 8.12.2026: «se der først»).
// Går via den felles feilloggen (felles/Sources/Felles/Feillogg.swift, 17.12.2026), som også tar vare på feil uten nett.
import Foundation
import Felles

enum KalenderFeil {
    static func logg(_ sted: String, _ melding: String, detaljer: [String: String] = [:]) {
        Feillogg.logg(sted, melding, detaljer: detaljer)
    }

    /// Kallet ble avbrutt fordi Tor gikk videre. Ved HENTING er det aldri en feil (ikke banner, ikke logg); blir en lagring
    /// eller sending avbrutt, skal han fortsatt få vite det (Tor 22.12.2026). Som `erAvbrutt` i Regnskap.
    static func avbrutt(_ e: Error) -> Bool {
        if e is CancellationError { return true }
        let n = e as NSError
        return n.domain == NSURLErrorDomain && n.code == NSURLErrorCancelled
    }
}
