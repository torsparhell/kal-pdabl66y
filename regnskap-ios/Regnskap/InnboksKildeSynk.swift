import Foundation

// Hvor bilagene i Fiken-innboksen kom fra (Tor 12.12.2026: «Jeg må se kilde. Altså hvor og når kom den til meg»).
// Fiken-API-et sier ikke hvordan et bilag kom inn, men fiken.no gjør det (innkommende-bilag/dokumenter/paginering):
// kilde EPOST/WEB/APP/API, når, av hvem og e-postavsenderen. Appen henter lista med Tors Fiken-innlogging og lagrer den
// i Supabase (regnskap_innboks_kilde_lagre), så regnskap_data gir hvert bilag kilde_info – også med e-posten filen
// opprinnelig kom med, funnet på filnavnet i alle postkassene i e-postindeksen.
enum InnboksKildeSynk {
    @MainActor private static var forsokt: Set<Int> = []
    @MainActor private static var sistForsok: Date?

    /// Lagrer kilden for bilag som mangler den. Svarer true når noe nytt ble lagret (da hentes dataene på nytt).
    @MainActor static func synk(web: FikenWeb, store: Store) async -> Bool {
        guard web.innlogget == true else { return false }
        let mangler = Set(store.data.innboks.filter { $0.kilde_info == nil }.map(\.document_id))
        guard !mangler.isEmpty else { return false }
        // Bilag Fikens liste ikke hadde sist, spørres det ikke om igjen etter hver henting (ytelse 2026-12-22-yt-regnskap-23:
        // 109 av 159 bilag manglet kilde, så hele Fikens innboksliste ble hentet på nytt hver gang). Nye bilag uten kilde
        // gir et nytt forsøk med en gang; de gamle prøves høyst én gang i timen.
        if mangler.isSubset(of: forsokt), let s = sistForsok, Date().timeIntervalSince(s) < 3600 { return false }
        // Alle sidene, ikke bare de 200 første (gjennomgang 21.12.2026): stopper når alle som mangler er funnet,
        // en side er kortere enn 200, eller en side ikke gir nye bilag (sidetallet ble ikke forstått). Høyst 10 sider.
        // Sidetallet sendes både som page og pageNumber – Fikens nettsidekall bruker begge navnene andre steder.
        var nye: [[String: Any]] = []
        var sett = Set<Int>()
        var hentetAlt = false
        do {
            for side in 0..<10 {
                let svar = try await web.get("innkommende-bilag/dokumenter/paginering?kunKanBrukesSomBilag=false&size=200&sok=&status=ubrukt&type=&page=\(side)&pageNumber=\(side)")
                guard let liste = svar["data"].v as? [[String: Any]] else { break }
                var nyeHer = 0
                for d in liste {
                    guard let id = (d["id"] as? NSNumber)?.intValue, sett.insert(id).inserted else { continue }
                    nyeHer += 1
                    if mangler.contains(id) { nye.append(d) }
                }
                if liste.count < 200 || nyeHer == 0 || mangler.isSubset(of: sett) { break }
            }
            hentetAlt = true
        } catch {
            // Bakgrunnsarbeid Tor ikke venter på: logges, så Claude finner det (før svelget med try?)
            API.loggFeil("Fiken (innkommende-bilag) svarte ikke for kilden til innboksbilagene: \(norskFeil(error))", sted: "regnskap-innboks-kilde")
        }
        // Bare et forsøk som gikk uten feil, huskes – feilet Fiken, prøves det igjen neste gang
        if hentetAlt { forsokt = mangler; sistForsok = Date() }
        guard !nye.isEmpty else { return false }
        do {
            _ = try await API.rpc("regnskap_innboks_kilde_lagre", ["p": nye])
            return true
        } catch {
            API.loggFeil("Supabase regnskap_innboks_kilde_lagre feilet: \(norskFeil(error))", sted: "regnskap-innboks-kilde")
            return false
        }
    }
}
