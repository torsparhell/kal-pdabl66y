import Foundation
import Security

/// Detaljer om vaktene fra Jobb-appen (Tor 7.12.2026).
/// Jobb legger det den har hentet fra TPO i den delte nøkkelringen på telefonen. Almanakk leser det,
/// viser det på vaktene i jobbkalenderen (også på klokka) og lagrer det i selve kalenderhendelsen.
/// Ingenting går via en server: Jobb → nøkkelringen → Almanakk → Tors egen Google-kalender.
struct JobbDetaljer: Codable {
    struct Vakt: Codable, Hashable {
        var dato: String
        var id: String
        var start: Date
        var slutt: Date
        var fra: String
        var til: String
        var varighet: String
        var oppgaver: [String]
        /// Oppgavene med klokkeslett fra TPO (Jobb 0.3.3+, 7.12.2026). Mangler i eldre Jobb.
        var oppgaveTider: [Oppgave]? = nil
    }
    struct Oppgave: Codable, Hashable {
        var start: Date?
        var tekst: String
        var til: String
        var type: String
        /// true = Tor kjører toget, false = pass. Fra TOPAS via Jobb (7.12.2026), nil = ukjent.
        var kjorer: Bool? = nil
    }
    /// Endring i TPO som ikke stemmer med jobbkalenderen, og som ikke er merket «Sett» i Jobb
    struct Avvik: Codable, Hashable {
        var dato: String
        var tekst: String
    }

    var oppdatert: Date
    var vakter: [Vakt]
    var avvik: [Avvik]

    static func load() -> JobbDetaljer? {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrService as String: "no.sparhell.almanakk",
                                kSecAttrAccount as String: "jobb-detaljer",
                                kSecAttrAccessGroup as String: WidgetSnapshot.accessGroup,
                                kSecReturnData as String: true,
                                kSecMatchLimit as String: kSecMatchLimitOne]
        var result: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
        let d = JSONDecoder()
        d.dateDecodingStrategy = .secondsSince1970
        return try? d.decode(JobbDetaljer.self, from: data)
    }

    private static let oslo = TimeZone(identifier: "Europe/Oslo") ?? .current

    private static let tid: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "nb_NO")
        f.timeZone = oslo
        f.dateFormat = "HH:mm"
        return f
    }()

    private static func ymd(_ d: Date) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = oslo
        let c = cal.dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// Det Jobb vet om en vakt i jobbkalenderen: dagsverkene som overlapper hendelsen, og endringer
    /// som ikke er merket «Sett». nil når Jobb ikke har noe for hendelsen.
    func treff(start: Date, end: Date) -> (linjer: [String], avvik: [String])? {
        let mine = vakter.filter { $0.start < end && $0.slutt > start }.sorted { $0.start < $1.start }
        var datoer = Set(mine.map(\.dato))
        datoer.insert(Self.ymd(start))
        var settTekst = Set<String>()
        let usett = avvik.filter { datoer.contains($0.dato) && settTekst.insert($0.tekst).inserted }.map(\.tekst)
        guard !mine.isEmpty || !usett.isEmpty else { return nil }

        var linjer: [String] = []
        for v in mine {
            linjer.append("Dagsverk \(v.id)")
            linjer.append("\(Self.tid.string(from: v.start)) \(v.fra) – \(Self.tid.string(from: v.slutt)) \(v.til)")
            if !v.varighet.isEmpty { linjer.append("Varighet \(v.varighet)") }
            linjer.append(contentsOf: v.oppgaver.map { "• " + $0 })
        }
        return (linjer, usett)
    }

    /// Vakta som tidslinje for klokka (Tor 7.12.2026, skisse B): bare TPO-tidene, oppgavene med
    /// klokkeslett («Pass 222 → LLS», «Kjør 5732 → ALB») og slutt til slutt. Uten gangtid,
    /// dagsverknummer, varighet og kode for startstedet.
    func tidslinje(start: Date, end: Date) -> [WidgetSnapshot.JobbPunkt]? {
        let mine = vakter.filter { $0.start < end && $0.slutt > start }.sorted { $0.start < $1.start }
        guard !mine.isEmpty else { return nil }
        var ut: [WidgetSnapshot.JobbPunkt] = []
        for v in mine {
            if let tider = v.oppgaveTider, !tider.isEmpty {
                for o in tider where !Self.erGangtid(o.tekst, o.type) {
                    ut.append(Self.punkt(o.tekst, type: o.type, til: o.til, tid: o.start, kjorer: o.kjorer))
                }
            } else {
                // Eldre Jobb uten klokkeslett per oppgave: oppgavene uten tid
                for t in v.oppgaver where !Self.erGangtid(t, "") {
                    ut.append(Self.punkt(t, type: "", til: "", tid: nil))
                }
            }
            ut.append(.init(tid: v.slutt, tekst: "Slutt", kjøring: false, slutt: true))
        }
        return ut
    }

    static func erGangtid(_ tekst: String, _ type: String) -> Bool {
        (tekst + " " + type).range(of: "gangtid|\\bgang\\b|walk", options: [.caseInsensitive, .regularExpression]) != nil
    }

    /// «Pass 222 → LLS» eller «Kjør 5732 → ALB». Kjenner vi ikke igjen oppgaven, vises teksten fra TPO.
    /// TPO skiller ikke kjøring og pass (begge er bare tognummeret), så Jobb henter svaret fra TOPAS
    /// (`kjorer`). Uten det sier vi «Kjør» bare når TPO-teksten selv sier det – aldri gjett (Tor 7.12.2026).
    static func punkt(_ tekst: String, type: String, til: String, tid: Date?, kjorer: Bool? = nil) -> WidgetSnapshot.JobbPunkt {
        let alt = tekst + " " + type
        let tog = tekst.range(of: "\\b\\d{2,5}\\b", options: .regularExpression).map { String(tekst[$0]) }
        let pass = kjorer.map { !$0 } ?? (alt.range(of: "pass|deadhead|passenger", options: [.caseInsensitive, .regularExpression]) != nil)
        let kjør = kjorer ?? (!pass && alt.range(of: "driv|kjør", options: [.caseInsensitive, .regularExpression]) != nil)
        let mål = til.isEmpty ? "" : " → " + til
        if let tog, pass { return .init(tid: tid, tekst: "Pass \(tog)" + mål, kjøring: false, slutt: false) }
        if let tog, kjør { return .init(tid: tid, tekst: "Kjør \(tog)" + mål, kjøring: true, slutt: false) }
        return .init(tid: tid, tekst: tekst + mål, kjøring: kjør, slutt: false)
    }
}
