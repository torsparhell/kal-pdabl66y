import Foundation
import Felles

/// Reglene og de smarte filtrene deles mellom iPhone og Mac via tabellen brev_push_oppsett
/// (kolonnene regler – som push-serveren også bruker – og filtre).
/// Endret her siden sist synk → lastes opp. Ellers, nyere på serveren → hentes ned (Tor 2.12.2026).
enum RegelSynk {
    private struct Rad: Decodable { let regler: [MailRule]?; let filtre: [SmartFilter]?; let oppdatert: String? }
    private static let endretNøkkel = "brev.reglerEndret"
    private static let synketNøkkel = "brev.reglerSynket"

    private static func hent() async -> (regler: [MailRule], filtre: [SmartFilter], oppdatert: Date)? {
        guard let tilgang = await GjorelisteInnlogging.tilgang(),
              let url = URL(string: Secrets.supabaseURL + "/rest/v1/brev_push_oppsett?select=regler,filtre,oppdatert&limit=1") else { return nil }
        var r = URLRequest(url: url)
        r.timeoutInterval = 20
        r.setValue(Secrets.supabaseAnonKey, forHTTPHeaderField: "apikey")
        r.setValue("Bearer " + tilgang, forHTTPHeaderField: "Authorization")
        guard let (data, response) = try? await URLSession.shared.data(for: r),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let rad = (try? JSONDecoder().decode([Rad].self, from: data))?.first else { return nil }
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let tekst = (rad.oppdatert ?? "").replacingOccurrences(of: " ", with: "T")
        let dato = f.date(from: tekst) ?? f.date(from: tekst + ":00") ?? .distantPast
        return (rad.regler ?? [], rad.filtre ?? [], dato)
    }

    static func lastOpp(_ regler: [MailRule], _ filtre: [SmartFilter]) async {
        guard let r = try? JSONSerialization.jsonObject(with: JSONEncoder().encode(regler)),
              let f = try? JSONSerialization.jsonObject(with: JSONEncoder().encode(filtre)) else { return }
        // Tidspunktet fra før opplastingen: endres en regel mens den pågår, er den endringen nyere og lastes opp neste gang (feiljakt b09-09)
        let start = Date()
        let ok1 = (try? await PushAPI.rpc("brev_push_regler", ["p_regler": r])) != nil
        let ok2 = (try? await PushAPI.rpc("brev_push_filtre", ["p_filtre": f])) != nil
        if ok1 && ok2 {
            UserDefaults.standard.set(start, forKey: synketNøkkel)
            lagreGrunnlag(regler, filtre)
        }
    }

    // MARK: Fletting (feiljakt 2026-12-12-gk-brev-38)
    // Før ble hele den lokale lista lastet opp uten å hente serveren først, så en endring fra den andre
    // enheten kunne bli skrevet over. Nå hentes serveren alltid først. Har begge enhetene endret siden
    // sist, flettes listene regel for regel mot det som sist ble synket (grunnlaget): det bare den andre
    // enheten endret, tas inn; det som er endret her, beholdes.

    private static let reglerGrunnlagNøkkel = "brev.reglerGrunnlag"
    private static let filtreGrunnlagNøkkel = "brev.filtreGrunnlag"

    private static func lagreGrunnlag(_ regler: [MailRule], _ filtre: [SmartFilter]) {
        let d = UserDefaults.standard
        if let data = try? JSONEncoder().encode(regler) { d.set(data, forKey: reglerGrunnlagNøkkel) }
        if let data = try? JSONEncoder().encode(filtre) { d.set(data, forKey: filtreGrunnlagNøkkel) }
    }

    private static func grunnlag<T: Decodable>(_ nøkkel: String, som: T.Type) -> T? {
        guard let data = UserDefaults.standard.data(forKey: nøkkel) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    /// Tre-veis fletting per id. Endret her → vår versjon. Bare endret der → deres. Slettet på én side og
    /// uendret på den andre → slettet. Nye på serveren legges til sist.
    static func flett<T: Identifiable & Equatable>(lokal: [T], server: [T], grunnlag: [T]) -> [T] {
        let serverPerID = Dictionary(server.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let grunnPerID = Dictionary(grunnlag.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let lokaleIDer = Set(lokal.map(\.id))
        var ut: [T] = []
        for l in lokal {
            let g = grunnPerID[l.id]
            if let s = serverPerID[l.id] {
                ut.append(g != nil && g == l ? s : l)
            } else if g == nil || g != l {
                ut.append(l)   // ny her, eller endret her etter at den andre slettet den
            }
            // ellers: slettet på den andre enheten og ikke endret her
        }
        for s in server where !lokaleIDer.contains(s.id) {
            let g = grunnPerID[s.id]
            if g == nil || g != s { ut.append(s) }   // ny der, eller endret der etter at den ble slettet her
        }
        return ut
    }

    /// Én synk om gangen: synk kalles fra mange steder samtidig (Regler, filtre, oppstart)
    @MainActor private static var pågår = false
    @MainActor private static var igjen = false

    @MainActor
    static func synk(_ settings: SettingsStore) async {
        if pågår { igjen = true; return }
        pågår = true
        defer { pågår = false }
        repeat {
            igjen = false
            await synkEnGang(settings)
        } while igjen
    }

    @MainActor
    private static func synkEnGang(_ settings: SettingsStore) async {
        // Ble ikke serverens regler hentet (nettfeil), lastes ingenting opp nå – ellers ville den gamle lokale lista
        // skrive over nyere regler fra den andre enheten (gjennomgang 12.12.2026)
        guard await synkRegler(settings) else { return }
        // Nye regelpakker fra Supabase (f.eks. de gamle Gmail-filtrene) legges til etter at serverens regler
        // er hentet, og lastes så opp, så den andre enheten får dem (Tor 7.12.2026)
        if await RegelPakkeImport.hent(settings) { await lastOpp(settings.rules, settings.filters) }
    }

    @MainActor
    private static func synkRegler(_ settings: SettingsStore) async -> Bool {
        let d = UserDefaults.standard
        let synket = d.object(forKey: synketNøkkel) as? Date ?? .distantPast
        let endret = d.object(forKey: endretNøkkel) as? Date ?? .distantPast
        // Serveren hentes alltid først, også når noe er endret her (gk-brev-38)
        guard let server = await hent() else { return false }
        if endret > synket {
            // Har den andre enheten endret siden sist, flettes endringene inn før opplastingen.
            // Uten grunnlag (første gang etter denne versjonen) lastes den lokale lista opp som før.
            if server.oppdatert > synket,
               let grunnRegler = grunnlag(reglerGrunnlagNøkkel, som: [MailRule].self) {
                let regler = flett(lokal: settings.rules, server: server.regler, grunnlag: grunnRegler)
                if regler != settings.rules { settings.rules = regler }
                if !server.filtre.isEmpty, let grunnFiltre = grunnlag(filtreGrunnlagNøkkel, som: [SmartFilter].self) {
                    let filtre = flett(lokal: settings.filters, server: server.filtre, grunnlag: grunnFiltre)
                    if filtre != settings.filters { settings.filters = filtre }
                }
            }
            await lastOpp(settings.rules, settings.filters)
            return true
        }
        // Filtrene ligger bare her og ikke på serveren ennå: last dem opp (første gang etter 0.49)
        if server.filtre.isEmpty, !settings.filters.isEmpty {
            await lastOpp(server.oppdatert > synket ? server.regler : settings.rules, settings.filters)
            if server.oppdatert > synket, server.regler != settings.rules { settings.rules = server.regler }
            d.set(Date(), forKey: synketNøkkel)
            return true
        }
        guard server.oppdatert > synket else { return true }
        if server.regler != settings.rules { settings.rules = server.regler }
        // Filtre fra serveren bare når den har noen (eldre versjoner lastet ikke opp filtre)
        if !server.filtre.isEmpty, server.filtre != settings.filters { settings.filters = server.filtre }
        d.set(Date(), forKey: synketNøkkel)
        lagreGrunnlag(settings.rules, settings.filters)
        return true
    }
}

/// Regelen «Videresend» kjører både på iPhone og Mac. Før sending legges Message-ID + mottaker i tabellen
/// brev_videresendt; bare enheten som fikk lagt inn raden, sender (feiljakt 2026-12-12-gk-brev-36).
enum RegelVideresendt {
    enum Svar { case min, alleredeSendt, ukjent, ikkeInnlogget }

    static func krev(messageID: String, til: String) async -> Svar {
        guard let tilgang = await GjorelisteInnlogging.tilgang() else { return .ikkeInnlogget }
        guard let url = URL(string: Secrets.supabaseURL + "/rest/v1/brev_videresendt") else { return .ukjent }
        var r = URLRequest(url: url)
        r.httpMethod = "POST"
        r.timeoutInterval = 20
        r.setValue(Secrets.supabaseAnonKey, forHTTPHeaderField: "apikey")
        r.setValue("Bearer " + tilgang, forHTTPHeaderField: "Authorization")
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        // Finnes raden fra før, legges ingenting inn og svaret er en tom liste
        r.setValue("resolution=ignore-duplicates,return=representation", forHTTPHeaderField: "Prefer")
        r.httpBody = try? JSONSerialization.data(withJSONObject: [["message_id": messageID, "til": til.lowercased(),
                                                                    "enhet": enhet, "sendt": false]])
        guard let (data, response) = try? await URLSession.shared.data(for: r) else { return .ukjent }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            Feillogg.logg("videresend-regel", "HTTP \(status)", detaljer: ["svar": String((String(data: data, encoding: .utf8) ?? "").prefix(300))])
            return .ukjent
        }
        guard let rader = try? JSONSerialization.jsonObject(with: data) as? [Any] else { return .ukjent }
        if !rader.isEmpty { return .min }
        // Raden fantes. Var det vår egen, som fikk tidsavbrudd før e-posten kom i utboksen? Da sender vi den nå
        // (feiljakt 2026-12-13-brev-videresend-tapt: før ble den regnet som «alt sendt» og gikk aldri ut).
        var c = URLComponents(string: Secrets.supabaseURL + "/rest/v1/brev_videresendt")
        c?.queryItems = [URLQueryItem(name: "message_id", value: "eq." + messageID),
                         URLQueryItem(name: "til", value: "eq." + til.lowercased()),
                         URLQueryItem(name: "select", value: "enhet,sendt")]
        let spørring = (c?.percentEncodedQuery ?? "").replacingOccurrences(of: "+", with: "%2B")
        guard let u = URL(string: Secrets.supabaseURL + "/rest/v1/brev_videresendt?" + spørring) else { return .ukjent }
        var g = URLRequest(url: u)
        g.timeoutInterval = 20
        g.setValue(Secrets.supabaseAnonKey, forHTTPHeaderField: "apikey")
        g.setValue("Bearer " + tilgang, forHTTPHeaderField: "Authorization")
        guard let (gd, gr) = try? await URLSession.shared.data(for: g),
              (200..<300).contains((gr as? HTTPURLResponse)?.statusCode ?? 0),
              let rad = (try? JSONSerialization.jsonObject(with: gd) as? [[String: Any]])?.first else { return .ukjent }
        return (rad["enhet"] as? String) == enhet && (rad["sendt"] as? Bool) == false ? .min : .alleredeSendt
    }

    /// E-posten ligger i utboksen her: andre forsøk skal ikke legge den inn igjen
    static func ferdig(messageID: String, til: String) async {
        guard let tilgang = await GjorelisteInnlogging.tilgang() else { return }
        var c = URLComponents(string: Secrets.supabaseURL + "/rest/v1/brev_videresendt")
        c?.queryItems = [URLQueryItem(name: "message_id", value: "eq." + messageID),
                         URLQueryItem(name: "til", value: "eq." + til.lowercased())]
        let spørring = (c?.percentEncodedQuery ?? "").replacingOccurrences(of: "+", with: "%2B")
        guard let u = URL(string: Secrets.supabaseURL + "/rest/v1/brev_videresendt?" + spørring) else { return }
        var r = URLRequest(url: u)
        r.httpMethod = "PATCH"
        r.timeoutInterval = 20
        r.setValue(Secrets.supabaseAnonKey, forHTTPHeaderField: "apikey")
        r.setValue("Bearer " + tilgang, forHTTPHeaderField: "Authorization")
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.httpBody = try? JSONSerialization.data(withJSONObject: ["sendt": true])
        // Tre forsøk: når ikke «ferdig» fram, kan en annen enhet tro at den ikke er sendt (gk-brev-1-16)
        for forsøk in 0..<3 {
            if let (_, svar) = try? await URLSession.shared.data(for: r),
               (200..<300).contains((svar as? HTTPURLResponse)?.statusCode ?? 0) { return }
            try? await Task.sleep(for: .seconds(forsøk == 0 ? 2 : 6))
        }
        Feillogg.logg("videresend-regel", "Fikk ikke merket videresendingen som ferdig", detaljer: ["message_id": messageID])
    }

    /// Fast id for denne enheten (iPhone eller Mac)
    private static var enhet: String {
        let nøkkel = "brev.videresend.enhet"
        if let e = UserDefaults.standard.string(forKey: nøkkel) { return e }
        let ny = UUID().uuidString
        UserDefaults.standard.set(ny, forKey: nøkkel)
        return ny
    }
}
