// FELLES KALENDER (felles/Kalender) – se felles/README.md.
// Historisk logg over hendelsene i Google-kalenderne (Tor 11.12.2026: «Lag en historisk logg … så kan du se at den lå
// der og kanskje se hvem slettet den»). Google sier ikke hvem som slettet noe i private kontoer, så appene melder fra
// selv: alt Almanakk og Brev lager, endrer og sletter logges med appens navn som kilde (Claude logger med «claude»).
// Det som endres andre steder (Elisabeth, Google-appen, iPhone-kalenderen) oppdages ved neste henting og får
// kilde «utenfor appene». Tabellene er kalender_logg og kalender_kjente i Supabase; logikken ligger i
// SQL-funksjonene kalender_logg_synk og kalender_logg_egen. Alt her er stille: feil vises aldri for Tor.
import Foundation

enum KalenderLogg {
    /// Én hendelse slik Google sendte den (også slettede, status «cancelled»)
    struct Rad: Encodable, Sendable {
        let id: String
        let status: String?
        let tittel: String?
        let start: String?
        let slutt: String?
        let oppdatert: String?
        let laget_av: String?
    }

    /// Samme bilde sendes ikke på nytt før det er endret, eller det er gått et kvarter
    private static let sist = Sist()
    private actor Sist {
        var sendt: [String: (hash: Int, tid: Date)] = [:]
        func skalSende(_ nokkel: String, _ hash: Int) -> Bool {
            if let s = sendt[nokkel], s.hash == hash, Date().timeIntervalSince(s.tid) < 15 * 60 { return false }
            sendt[nokkel] = (hash, Date())
            return true
        }
        func glem(_ nokkel: String) { sendt[nokkel] = nil }
    }

    /// Det appen fikk fra Google for én kalender og ett tidsrom
    static func synk(_ kalender: GCalendar, fra: Date, til: Date, rader: [Rad]) {
        Task.detached(priority: .background) {
            let nokkel = kalender.id + "|" + String(fra.timeIntervalSince1970)
            var h = Hasher()
            for r in rader { h.combine(r.id); h.combine(r.status); h.combine(r.tittel); h.combine(r.start); h.combine(r.slutt) }
            guard await sist.skalSende(nokkel, h.finalize()) else { return }
            let iso = ISO8601DateFormatter()
            let ok = await kall("kalender_logg_synk", [
                "p_kalender": kalender.calendarID, "p_navn": kalender.name,
                "p_fra": iso.string(from: fra), "p_til": iso.string(from: til), "p_hendelser": rader
            ] as [String: any Encodable])
            if !ok { await sist.glem(nokkel) }
        }
    }

    /// Noe appen selv har gjort (ny, endret, slettet). Tittel og tider kan mangle – da brukes det som er kjent.
    static func egen(_ kalender: GCalendar, hendelse: String, handling: String,
                     tittel: String? = nil, start: String? = nil, slutt: String? = nil) {
        Task.detached(priority: .background) {
            let kilde = await KalenderApp.navn.lowercased()
            _ = await kall("kalender_logg_egen", [
                "p_kalender": kalender.calendarID, "p_navn": kalender.name, "p_hendelse": hendelse,
                "p_handling": handling, "p_kilde": kilde,
                "p_tittel": tittel, "p_start": start, "p_slutt": slutt
            ] as [String: any Encodable])
        }
    }

    private struct Kropp: Encodable {
        let felt: [String: any Encodable]
        struct Nokkel: CodingKey {
            var stringValue: String; var intValue: Int? { nil }
            init(stringValue: String) { self.stringValue = stringValue }
            init?(intValue: Int) { nil }
        }
        func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: Nokkel.self)
            for (k, v) in felt { try c.encode(v, forKey: Nokkel(stringValue: k)) }
        }
    }

    private static func kall(_ funksjon: String, _ felt: [String: any Encodable]) async -> Bool {
        guard let tilgang = await KalenderApp.supabaseTilgang(),
              let url = URL(string: Supabase.url.absoluteString + "/rest/v1/rpc/" + funksjon),
              let kropp = try? JSONEncoder().encode(Kropp(felt: felt)) else { return false }
        var r = URLRequest(url: url, timeoutInterval: 30)
        r.httpMethod = "POST"
        r.setValue(Supabase.nokkel, forHTTPHeaderField: "apikey")
        r.setValue("Bearer " + tilgang, forHTTPHeaderField: "Authorization")
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.httpBody = kropp
        guard let (_, svar) = try? await URLSession.shared.data(for: r),
              let http = svar as? HTTPURLResponse else { return false }
        return (200..<300).contains(http.statusCode)
    }
}
