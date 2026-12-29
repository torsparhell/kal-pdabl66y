import Foundation
import Felles

/// Snakker med Supabase: RPC-en `regnskap_data`, Edge-funksjonen `regnskap` (Fiken-nøkkelen ligger bare der)
/// og gjøremålene i Gjøreliste. Ingen eksterne pakker, ingen hemmeligheter i koden.
enum API {
    /// Innloggingen i Supabase. Regnskap har sin egen; Brev setter sin (gjøreliste-innloggingen) ved oppstart,
    /// så føringssiden virker i Brev uten ny innlogging (felles/Regnskap, 7.12.2026).
    nonisolated(unsafe) static var innlogging = LagretInnlogging(tjeneste: "no.sparhell.regnskap", konto: "supabase")

    struct Feil: LocalizedError {
        let errorDescription: String?
        /// HTTP-koden fra Supabase/Edge-funksjonen, når feilen er et svar derfra (gjennomgang 12.12.2026)
        var kode: Int? = nil
        /// Dobbeltsjekken stoppet registreringen bare fordi nummeret er likt (avdrag, abonnement): kjøpet den ligner på.
        /// Sendes tilbake som `likevel_kjop` når Tor trykker «Registrer likevel» (22.12.2026)
        var likevelKjop: Int? = nil
    }

    /// Tor 16.12.2026 («hvorfor blir jeg logget ut av Regnskap jevnlig?»): ved oppstart spør ni kall samtidig etter
    /// tilgang. Var nøkkelen utløpt, fornyet alle ni med den samme fornyingsnøkkelen – Supabase ga én 200 og åtte 409,
    /// de åtte sendte den gamle nøkkelen, fikk 401, og 401 logget Tor ut. Nå fornyer bare ett kall om gangen, og de
    /// andre venter på svaret.
    private static let vakt = Tilgangsvakt()

    private static func tilgang(tvungen: Bool = false) async throws -> String {
        guard let t = await vakt.hent(innlogging, tvungen: tvungen) else { throw Feil(errorDescription: "Du er ikke logget inn.") }
        return t
    }

    private static func send(_ url: URL, _ body: [String: Any]?, timeout: TimeInterval = 60, igjen: Bool = false) async throws -> (Data, HTTPURLResponse) {
        let t = try await tilgang(tvungen: igjen)
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = timeout
        req.setValue(Supabase.nokkel, forHTTPHeaderField: "apikey")
        req.setValue("Bearer \(t)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: jsonRens(body ?? [:]))
        let (data, resp) = try await medNyeForsok(url) { try await URLSession.shared.data(for: req) }
        let http = resp as? HTTPURLResponse
        let kode = http?.statusCode ?? 0
        guard (200..<300).contains(kode), let http else {
            // 401: forny nøkkelen og prøv én gang til. Logg ut bare når Supabase sier at innloggingen ikke gjelder
            // lenger (det gjør vakta selv) – aldri på én 401 alene.
            // 403 med en økt som ikke er bekreftet: kontoen kan ha fått tofaktor, og fornyingen svarer på det (29.12.2026)
            if kode == 401 || (kode == 403 && innlogging.les()?.bekreftet == false), !igjen { return try await send(url, body, timeout: timeout, igjen: true) }
            throw Feil(errorDescription: feiltekst(data, kode, url), kode: kode, likevelKjop: likevelKjop(data, kode))
        }
        return (data, http)
    }

    /// Kall som trygt kan sendes på nytt: databaseoppslag (RPC) og Edge-handlinger som bare leser eller lagrer hele utkastet.
    /// Handlinger som lager eller sender noe i Fiken står ikke her – der kunne et nytt forsøk gi to like fakturaer.
    private static let trygtIgjen: Set<String> = ["dokumentasjon", "usendte", "kvittering_filer", "utkast_liste", "utkast_hent",
                                                  "utkast_lagre", "fil", "oppdater", "regnskap-epostindeks", "regnskap-utkast"]

    /// Tor 15.12.2026: «Mistet nettforbindelsen» kom bare av at han sveipet bort fra appen et øyeblikk – iOS kutter
    /// forbindelsen når appen går i bakgrunnen. Prøv tre ganger (opphold 1 og 2 s) før feilen vises. Var vi aldri på nett,
    /// gikk kallet ikke ut, og da er alle kall trygge; er forbindelsen brutt underveis, bare kallene i `trygtIgjen` og RPC.
    private static func medNyeForsok<T>(_ url: URL, _ kall: () async throws -> T) async throws -> T {
        let deler = url.path.split(separator: "/").map(String.init)
        let trygt = deler.contains("rpc") || trygtIgjen.contains(deler.last ?? "")
        var forsok = 0
        while true {
            do { return try await kall() } catch let e as URLError {
                forsok += 1
                let aldriSendt = [URLError.Code.notConnectedToInternet, .dataNotAllowed].contains(e.code)
                let brutt = e.code == .networkConnectionLost
                guard forsok < 3, aldriSendt || (brutt && trygt) else { throw e }
                try await Task.sleep(for: .seconds(Double(forsok)))
            }
        }
    }

    /// Lagrer en feil Tor fikk se i `app_feil`, så Claude finner den igjen (Tor 8.12 og 13.12.2026). Feiler stille.
    /// Går via den felles feilloggen (felles/Sources/Felles/Feillogg.swift, 17.12.2026), som også tar vare på feil uten nett.
    static func loggFeil(_ melding: String, sted: String = "regnskap") {
        Feillogg.logg(sted, melding)
    }

    static func likevelKjop(_ data: Data, _ kode: Int) -> Int? {
        guard kode == 409, let j = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return (j["likevel_kjop"] as? NSNumber)?.intValue
    }

    /// Feilen fra serveren som norsk tekst. Appens egne Edge-funksjoner svarer med norsk «feil»; alt annet
    /// (Supabases egne engelske meldinger, HTML-sider) blir en kort norsk tekst per statuskode (feiljakt gj-b32-02).
    private static func feiltekst(_ data: Data, _ kode: Int, _ url: URL? = nil) -> String {
        // Tor 13.12.2026: «Feil på serveren (feil 500). Sjekk i Fiken» kom fra databasen, ikke Fiken – si hvem som feilet
        let hvem = tjenesteNavn(url)
        let rpc = url?.path.contains("/rpc/") == true
        if let j = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            if let m = j["feil"] as? String, !m.isEmpty { return m }
            // RPC-ene våre melder egne feil med «raise exception» (kode P0001) – de er skrevet på norsk
            if j["code"] as? String == "P0001", let m = j["message"] as? String, !m.isEmpty { return m }
            // Databasen stoppet spørringen fordi den tok for lang tid (alt rulles tilbake)
            if j["code"] as? String == "57014" { return "\(hvem) brukte for lang tid og ga opp (feilkode 57014). Ingenting ble endret." }
        }
        if rpc, (500..<600).contains(kode) { return "\(hvem) svarte med feil \(kode). Ingenting ble endret." }
        switch kode {
        case 401: return "Du er logget ut. Logg inn på nytt."
        case 403: return "Ikke tilgang."
        case 404: return "Fant ikke det appen spurte etter."
        case 408, 504, 546: return "Det tok for lang tid å få svar. Sjekk i Fiken før du prøver igjen."
        case 409: return "Avvist fordi det alt er gjort (feil 409)."
        case 429: return "For mange forespørsler. Vent litt og prøv igjen."
        case 400..<500: return "Forespørselen ble avvist (feil \(kode))."
        case 500..<600: return "\(hvem) svarte med feil \(kode). Sjekk i Fiken før du prøver igjen."
        default: return "Uventet svar (feil \(kode))."
        }
    }

    /// RPC-ene er korte databasekall (databasen stopper selv spørringer etter noen sekunder), så 20 s holder.
    /// Før var det 60 s, og knapper som ventet på et oppslag virket døde i opptil et minutt (feiljakt gj-b32-03).
    /// Tor 13.12.2026: svarer databasen med 5xx (f.eks. tidsavbrudd – da er alt rullet tilbake), prøves kallet
    /// én gang til etter et lite opphold før Tor ser en feil.
    static func rpc(_ navn: String, _ body: [String: Any] = [:]) async throws -> Data {
        let url = Supabase.url.appendingPathComponent("rest/v1/rpc/\(navn)")
        do {
            return try await iKo(navn, url, body)
        } catch let f as Feil where [500, 503].contains(f.kode ?? 0) {
            // Bare 500/503 (databasen svarte, alt rullet tilbake). 502/504/546 kommer fra porten, og da kan kallet
            // være utført – et nytt forsøk kunne gi f.eks. to like regninger (feiljakt 13.12.2026)
            try await Task.sleep(for: .seconds(2))
            return try await iKo(navn, url, body)
        }
    }

    /// Tor 17.12.2026 (feilkode 57014 kl. 18:18): ved oppstart sendte appen rundt 50 databaseoppslag på tre sekunder
    /// (16 vedtakssøk, 8 banklinjelagringer, forslag, kurs …) samtidig som Brev og Almanakk våknet. Databasen er liten,
    /// alt ble tregt, og regnskap_data og regnskap_kurs nådde grensen på 8 s. Nå går høyst fire oppslag om gangen, og
    /// det Tor ser på skjermen (regnskap_data, regnskap_kurs) går foran i køen. Ventetid i køen teller ikke mot grensen.
    private static let rpcKo = RpcKo(maks: 4)
    private static let viktigeRpc: Set<String> = ["regnskap_data", "regnskap_kurs"]

    private static func iKo(_ navn: String, _ url: URL, _ body: [String: Any]) async throws -> Data {
        await rpcKo.inn(viktig: viktigeRpc.contains(navn))
        do {
            let d = try await send(url, body, timeout: 20).0
            await rpcKo.ut()
            return d
        } catch {
            await rpcKo.ut()
            throw error
        }
    }

    /// Kaller en handling i Edge-funksjonen `regnskap`
    @discardableResult
    static func funksjon(_ handling: String, _ body: [String: Any] = [:], timeout: TimeInterval = 90) async throws -> (Data, HTTPURLResponse) {
        try await send(Supabase.url.appendingPathComponent("functions/v1/regnskap/\(handling)"), body, timeout: timeout)
    }

    /// Bilag som er funnet i meldinger/e-post av den daglige gjennomgangen (Edge-funksjonen `regnskap-mottak`)
    @discardableResult
    static func mottak(_ handling: String, _ body: [String: Any]) async throws -> (Data, HTTPURLResponse) {
        try await send(Supabase.url.appendingPathComponent("functions/v1/regnskap-mottak/\(handling)"), body, timeout: 120)
    }

    /// E-postindeksen (Edge-funksjonen `regnskap-epostindeks`, Tor 10.12.2026): leser nye e-postvedlegg én gang og
    /// samkjører alle banklinjene i Supabase. Svarer { lest, igjen, forslag }.
    static func epostindeks() async throws -> Data {
        try await send(Supabase.url.appendingPathComponent("functions/v1/regnskap-epostindeks"), [:], timeout: 120).0
    }

    /// KI-sjekken av kontoene (Edge-funksjonen `regnskap-kikonto`, Tor 11.12.2026): Claude foreslår konto og beskrivelse
    /// for alle åpne banklinjer og lagrer dem i regnskap_ki_konto. Tar 30–60 s.
    static func kikonto() async throws -> Data {
        try await send(Supabase.url.appendingPathComponent("functions/v1/regnskap-kikonto"), ["kilde": "app"], timeout: 170).0
    }

    /// Hvor innboksbilagene kom fra – e-posten de ble sendt med (Edge-funksjonen `regnskap-kilde`, 0.20)
    static func kilde(_ body: [String: Any]) async throws -> Data {
        try await send(Supabase.url.appendingPathComponent("functions/v1/regnskap-kilde"), body, timeout: 90).0
    }

    /// Søknad om utgiftsdekning → ett kjøp (Edge-funksjonen `regnskap-soknad`, 0.25): forslag / registrer
    static func soknad(_ handling: String, _ body: [String: Any], timeout: TimeInterval = 60) async throws -> Data {
        try await send(Supabase.url.appendingPathComponent("functions/v1/regnskap-soknad/\(handling)"), body, timeout: timeout).0
    }

    /// Sende faktura med dokumentasjonen (Edge-funksjonen `regnskap-faktura`, 0.27):
    /// dokumentasjon / opprett_fra_utkast / legg_ved / send / usendte
    @discardableResult
    static func faktura(_ handling: String, _ body: [String: Any] = [:], timeout: TimeInterval = 90) async throws -> J {
        let data = try await send(Supabase.url.appendingPathComponent("functions/v1/regnskap-faktura/\(handling)"), body, timeout: timeout).0
        return J(try JSONSerialization.jsonObject(with: data))
    }

    /// Selve fila bak et vedlegg på et kjøp i Fiken (downloadUrl fra API-et), via regnskap-faktura/fil (Tor 11.12.2026)
    static func fikenFil(url: String) async throws -> (Data, String) {
        let (data, resp) = try await send(Supabase.url.appendingPathComponent("functions/v1/regnskap-faktura/fil"), ["url": url], timeout: 60)
        return (data, resp.value(forHTTPHeaderField: "Content-Type") ?? "")
    }

    /// Påbegynte utkast i Fiken med samme beløp (Edge-funksjonen `regnskap-utkast`)
    /// `maksAlder`: sekunder siden appen sist førte noe eller endret et utkast. Serveren husker utkastlista i 60 sekunder, men
    /// bruker aldri en liste som er hentet før den endringen (yt-regnskap-07).
    static func utkast(belop: Double, maksAlder: TimeInterval? = nil) async throws -> Data {
        var inn: [String: Any] = ["belop": belop]
        if let maksAlder { inn["maks_alder"] = maksAlder }
        return try await send(Supabase.url.appendingPathComponent("functions/v1/regnskap-utkast"), inn, timeout: 60).0
    }

    static func hentData() async throws -> RegnskapData {
        do {
            return try JSONDecoder().decode(RegnskapData.self, from: try await rpc("regnskap_data"))
        } catch where "\(error)".localizedCaseInsensitiveContains("statement timeout") || "\(error)".contains("57014") {
            // feiltekst() skriver 57014 om til norsk uten «statement timeout», så sjekken så aldri feilen før
            // (gjennomgang 21.12.2026, gk-felles-3-13)
            // Databasen var travel et øyeblikk (Tor 11.12.2026 fikk «canceling statement due to statement timeout»
            // midt i en økt – spørringen tar vanligvis under et halvt sekund): prøv én gang til i det stille
            try await Task.sleep(for: .seconds(2))
            return try JSONDecoder().decode(RegnskapData.self, from: try await rpc("regnskap_data"))
        }
    }

    /// Bilaget i Fiken-innboksen, eller et e-postvedlegg
    static func fil(bilag: Int? = nil, vedlegg: Int? = nil) async throws -> (Data, String) {
        let data: Data, resp: HTTPURLResponse
        if let bilag {
            (data, resp) = try await funksjon("dokument", ["document_id": bilag])
        } else {
            (data, resp) = try await funksjon("vedlegg", ["id": vedlegg ?? 0])
        }
        return (data, resp.value(forHTTPHeaderField: "Content-Type") ?? "")
    }

    /// Svar fra handlingene som endrer noe i Fiken
    struct Svar: Decodable {
        var ok: Bool?
        var kjop_id: String?
        var faktura_id: String?
        var vedlagt: Bool?
        var merknad: String?
        /// omfor: Vipps-bilagene som ble lagt ved, og de som feilet
        var bilag: [String]?
        var bilag_feil: [String]?
    }

    static func handling(_ navn: String, _ body: [String: Any]) async throws -> Svar {
        let (data, _) = try await funksjon(navn, body, timeout: 120)
        return (try? JSONDecoder().decode(Svar.self, from: data)) ?? Svar(ok: true)
    }

    /// Merker et e-postvedlegg som ferdig uten å sende det til Fiken (eller angrer det)
    static func ignorer(vedlegg: Int, angre: Bool = false) async throws {
        let t = try await tilgang()
        var c = URLComponents(url: Supabase.url.appendingPathComponent("rest/v1/regnskap_sendt"), resolvingAgainstBaseURL: false)!
        if angre { c.queryItems = [URLQueryItem(name: "vedlegg_id", value: "eq.\(vedlegg)")] }
        var req = URLRequest(url: c.url!)
        req.timeoutInterval = 20
        req.httpMethod = angre ? "DELETE" : "POST"
        req.setValue(Supabase.nokkel, forHTTPHeaderField: "apikey")
        req.setValue("Bearer \(t)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("resolution=merge-duplicates", forHTTPHeaderField: "Prefer")
        if !angre { req.httpBody = try JSONSerialization.data(withJSONObject: ["vedlegg_id": vedlegg, "svar": "ignorert"]) }
        let (data, resp) = try await URLSession.shared.data(for: req)
        let kode = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(kode) else { throw Feil(errorDescription: feiltekst(data, kode)) }
    }

}

/// Slipper bare et fast antall databaseoppslag ut samtidig; resten venter i kø, de viktige først (17.12.2026).
actor RpcKo {
    private let maks: Int
    private var iGang = 0
    private var venter: [(viktig: Bool, fortsett: CheckedContinuation<Void, Never>)] = []

    init(maks: Int) { self.maks = maks }

    func inn(viktig: Bool) async {
        if iGang < maks { iGang += 1; return }
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
            if viktig {
                let plass = venter.firstIndex { !$0.viktig } ?? venter.count
                venter.insert((true, c), at: plass)
            } else {
                venter.append((false, c))
            }
        }
    }

    /// Plassen går rett videre til den neste i køen (iGang er uendret), ellers frigjøres den
    func ut() {
        if venter.isEmpty { iGang = max(0, iGang - 1) } else { venter.removeFirst().fortsett.resume() }
    }
}

/// Sørger for at bare én fornying av Supabase-nøkkelen går om gangen; de andre kallene venter på den samme.
actor Tilgangsvakt {
    private var pagaende: Task<String?, Never>?

    func hent(_ innlogging: LagretInnlogging, tvungen: Bool = false) async -> String? {
        if let p = pagaende { return await p.value }
        let jobb = Task { () -> String? in
            guard tvungen, let o = innlogging.les() else { return await innlogging.tilgang() }
            // nil fra `les()` etterpå: innloggingen gjelder ikke lenger, eller koden må skrives. Uten nett står den gamle.
            return await innlogging.etterAvslag(o.access_token) ?? innlogging.les()?.access_token
        }
        pagaende = jobb
        let svar = await jobb.value
        pagaende = nil
        return svar
    }
}
