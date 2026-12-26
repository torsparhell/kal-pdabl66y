import Felles
import Foundation

/// Hvorfor appen ikke får kontakt. Bare `.pcSvarerIkke` kan løses ved å vekke PC-en.
enum Borte: Equatable, Sendable { case utenNett, tailscaleAv, pcSvarerIkke, tjenestenNede, ikkeTilgang(String)

    static func av(_ e: URLError) -> Borte {
        switch e.code {
        case .notConnectedToInternet, .dataNotAllowed, .internationalRoamingOff: .utenNett
        // Navn på *.ts.net finnes bare mens Tailscale er på
        case .cannotFindHost, .dnsLookupFailed: .tailscaleAv
        default: .pcSvarerIkke
        }
    }
    var tekst: String {
        switch self {
        case .utenNett: "Telefonen er uten nett."
        case .tailscaleAv: "Tailscale er av på denne enheten."
        case .pcSvarerIkke: "PC-en svarer ikke."
        case .tjenestenNede: "PC-en er på, men Lokal KI kjører ikke der."
        case .ikkeTilgang: "PC-en slipper ikke inn denne enheten."
        }
    }
    var kode: String {
        switch self {
        case .utenNett: "UTEN_NETT"
        case .tailscaleAv: "TAILSCALE_AV"
        case .pcSvarerIkke: "INGEN_KONTAKT"
        case .tjenestenNede: "TJENESTEN_NEDE"
        case .ikkeTilgang(let k): k
        }
    }
}

struct Motorfeil: Error, Equatable, Sendable {
    var tjeneste: String
    var kode: String
    var tekst: String
    var bytt: [String] = []
    var borte: Borte?

    static func kontakt(_ b: Borte) -> Motorfeil { Motorfeil(tjeneste: "Lokal KI", kode: b.kode, tekst: b.tekst, borte: b) }
    static let brudd = Motorfeil(tjeneste: "Lokal KI", kode: "BRUDD", tekst: "Forbindelsen ble brutt midt i svaret.", borte: .pcSvarerIkke)
    static let bakgrunn = Motorfeil(tjeneste: "Lokal KI", kode: "BAKGRUNN", tekst: "Svaret stoppet da appen ble lagt bort.")
    static let forstodIkke = Motorfeil(tjeneste: "Lokal KI", kode: "UGYLDIG_SVAR", tekst: "Forstod ikke svaret fra PC-en.")

    static func av(_ e: Error) -> Motorfeil {
        if let m = e as? Motorfeil { return m }
        if let u = e as? URLError { return .kontakt(Borte.av(u)) }
        if e is DecodingError { return .forstodIkke }
        return Motorfeil(tjeneste: "Lokal KI", kode: "UKJENT", tekst: "Noe stoppet i appen.")
    }

    private static let sperret: Set<String> = ["FEIL_VERT", "FEIL_KONTO", "FUNNEL", "IKKE_TAILSCALE", "FALSK_LOKAL", "FEIL_OPPHAV"]
    static func svar(_ status: Int, _ data: Data) -> Motorfeil {
        struct Konvolutt: Decodable { var feil: Tjenestefeil }
        if let f = try? JSONDecoder().decode(Konvolutt.self, from: data).feil {
            if status == 403, sperret.contains(f.kode) { return .kontakt(.ikkeTilgang(f.kode)) }
            return Motorfeil(tjeneste: f.tjeneste, kode: f.kode, tekst: f.tekst, bytt: f.bytt)
        }
        // Tailscale på PC-en svarer selv når tjenesten bak ikke kjører
        if [502, 503, 504].contains(status) { return .kontakt(.tjenestenNede) }
        return Motorfeil(tjeneste: "Lokal KI", kode: "HTTP \(status)", tekst: "PC-en svarte med en feil.")
    }

    /// Lagres i app_feil så Claude finner den. ALDRI teksten fra tjenesten, for den kan ha med innhold, filnavn eller
    /// programnavn, og aldri selve Swift-feilen, for den har med adressen til PC-en. Manglende kontakt er ikke en feil i appen.
    func logg(_ sted: Feilsted) {
        guard borte == nil, kode != "BAKGRUNN", kode != "LOGG_INN" else { return }
        let l = loggtekst
        Feillogg.logg(sted.rawValue, l.melding, detaljer: ["tjeneste": l.tjeneste, "kode": l.kode])
    }
    var loggtekst: (melding: String, tjeneste: String, kode: String) {
        let k = kode.wholeMatch(of: #/[A-Z0-9_ ]{1,40}/#) != nil ? kode : "UKJENT"
        let t = ["Lokal KI", "Språkmotoren", "Tale til tekst", "Nedlasting", "Køen", "Programmer", "Modellserveren", "Vekking", "Inkognito"].contains(tjeneste) ? tjeneste : "Annet"
        return ("\(t): \(k)", t, k)
    }
}
/// Hvor i appen feilen kom. Faste ord, så ingenting fra samtalene kan havne her.
enum Feilsted: String { case modeller, chat, samtaler, tale, vedlegg, program, vekking, innstillinger, inkognito }
