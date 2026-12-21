import Foundation

/// Feilmeldinger i klartekst.
enum ErrorText {
    static func describe(_ error: Error) -> String {
        // Nettfeil på norsk i stedet for «Error Domain=NSURLErrorDomain …» (gjennomgang 7.12.2026)
        if let u = error as? URLError { return nett(u.code) }
        let n = error as NSError
        if n.domain == NSURLErrorDomain { return nett(URLError.Code(rawValue: n.code)) }
        if let local = error as? LocalizedError, let text = local.errorDescription { return text }
        // Ukjent feil: en hel norsk setning, og koden kort (domenet står i feilloggen) – gjennomgang 21.12.2026
        if !n.localizedDescription.isEmpty, !n.localizedDescription.contains("operation couldn")
            && !n.localizedDescription.contains("Error Domain") {
            return n.localizedDescription
        }
        return "Det gikk ikke, og tjenesten forklarte ikke hvorfor (feilkode \(n.code))."
    }

    private static func nett(_ kode: URLError.Code) -> String {
        switch kode {
        case .notConnectedToInternet, .dataNotAllowed:
            return "Ingen nettforbindelse. Prøv igjen når du er på nett."
        case .timedOut:
            return "Det tok for lang tid å få svar. Prøv igjen om litt."
        case .networkConnectionLost:
            return "Forbindelsen ble brutt underveis. Prøv igjen."
        case .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed:
            return "Fikk ikke kontakt med tjenesten. Prøv igjen om litt."
        case .cancelled:
            return "Avbrutt."
        default:
            return "Nettfeil (kode \(kode.rawValue)). Prøv igjen."
        }
    }
}
