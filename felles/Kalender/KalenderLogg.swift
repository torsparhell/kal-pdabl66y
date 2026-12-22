// FELLES KALENDER (felles/Kalender) – se felles/README.md.
// Historisk logg over hendelsene i Google-kalenderne (Tor 11.12.2026: «Lag en historisk logg … så kan du se at den lå
// der og kanskje se hvem slettet den»). Google sier ikke hvem som slettet noe i private kontoer, så appene melder fra
// selv: alt Almanakk og Brev lager, endrer og sletter logges med appens navn som kilde (Claude logger med «claude»).
// Det som endres andre steder (andre med tilgang, Google-appen, iPhone-kalenderen) oppdages ved neste henting og får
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

    /// Samme bilde sendes ikke på nytt før det er endret (ytelse 22.12.2026). Før lå sperren bare i minnet og slapp
    /// alt gjennom etter et kvarter og etter hver omstart: 1167 kall på ti timer, det tyngste app-kallet i databasen.
    /// Nå lagres en sjekksum per kalender og måned på enheten (`kalender-logg-summer.json` i appens mappe).
    /// Sikkerhetsnett: et uendret bilde sendes likevel én gang i døgnet, i tilfelle en annen enhet har meldt noe
    /// imellom som siden er endret tilbake.
    private static let sist = Sist()
    private actor Sist {
        struct Sendt: Codable { var sum: UInt64; var tid: Double }
        private var sendt: [String: Sendt] = [:]
        private var lest = false
        private var lagring: Task<Void, Never>?
        private static let etDogn: Double = 24 * 3600

        private static var fil: URL {
            let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            return dir.appendingPathComponent("kalender-logg-summer.json")
        }

        private func les() {
            guard !lest else { return }
            lest = true
            guard let d = try? Data(contentsOf: Self.fil),
                  let alt = try? JSONDecoder().decode([String: Sendt].self, from: d) else { return }
            // Måneder Tor ikke har sett på to måneder, ryddes bort så fila ikke vokser
            let grense = Date().timeIntervalSince1970 - 60 * Self.etDogn
            sendt = alt.filter { $0.value.tid > grense }
        }

        /// Sant når minst én av sjekksummene er ny, endret eller eldre enn et døgn
        func maaSendes(_ summer: [String: UInt64]) -> Bool {
            les()
            let naa = Date().timeIntervalSince1970
            return summer.contains { nokkel, sum in
                guard let s = sendt[nokkel] else { return true }
                return s.sum != sum || naa - s.tid > Self.etDogn
            }
        }

        /// Databasen tok imot bildet: husk det, også til neste gang appen starter
        func husk(_ summer: [String: UInt64]) {
            les()
            let naa = Date().timeIntervalSince1970
            for (nokkel, sum) in summer { sendt[nokkel] = Sendt(sum: sum, tid: naa) }
            lagring?.cancel()
            lagring = Task {
                try? await Task.sleep(for: .seconds(3))   // en henting gir ett kall per kalender: skriv fila én gang
                guard !Task.isCancelled else { return }
                self.skriv()
            }
        }

        private func skriv() {
            guard let d = try? JSONEncoder().encode(sendt) else { return }
            try? d.write(to: Self.fil, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        }
    }

    /// Sjekksum som er lik fra gang til gang (Swifts Hasher får nytt frø ved hver oppstart)
    private static func fnv(_ deler: [String?]) -> UInt64 {
        var h: UInt64 = 14695981039346656037
        for d in deler {
            for b in (d ?? "\u{1}").utf8 { h = (h ^ UInt64(b)) &* 1099511628211 }
            h = (h ^ 0xFF) &* 1099511628211
        }
        return h
    }

    /// Én sjekksum per måned i tidsrommet (etter måneden i starttiden), pluss én for det som starter utenfor
    /// (flerdagshendelser som går inn i tidsrommet). Rekkefølgen på radene spiller ingen rolle.
    private static func summer(_ kalender: GCalendar, fra: Date, til: Date, rader: [Rad]) -> [String: UInt64] {
        let cal = Calendar(identifier: .gregorian)
        var maaneder: [String] = []
        var m = fra
        while m < til && maaneder.count < 36 {
            let k = cal.dateComponents([.year, .month], from: m)
            maaneder.append(String(format: "%04d-%02d", k.year ?? 0, k.month ?? 0))
            m = cal.date(byAdding: .month, value: 1, to: m) ?? til
        }
        let utenfor = "utenfor-" + (maaneder.first ?? "") + "-" + (maaneder.last ?? "")
        var ut: [String: UInt64] = [:]
        for k in maaneder + [utenfor] { ut[kalender.id + "|" + k] = 0 }
        for r in rader {
            let maaned = String((r.start ?? "").prefix(7))
            let nokkel = kalender.id + "|" + (maaneder.contains(maaned) ? maaned : utenfor)
            ut[nokkel] = (ut[nokkel] ?? 0) &+ fnv([r.id, r.status, r.tittel, r.start, r.slutt])
        }
        return ut
    }

    /// Det appen fikk fra Google for én kalender og ett tidsrom
    static func synk(_ kalender: GCalendar, fra: Date, til: Date, rader: [Rad]) {
        Task.detached(priority: .background) {
            let nye = summer(kalender, fra: fra, til: til, rader: rader)
            guard await sist.maaSendes(nye) else { return }
            let iso = ISO8601DateFormatter()
            let ok = await kall("kalender_logg_synk", [
                "p_kalender": kalender.calendarID, "p_navn": kalender.name,
                "p_fra": iso.string(from: fra), "p_til": iso.string(from: til), "p_hendelser": rader
            ] as [String: any Encodable])
            if ok { await sist.husk(nye) }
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
