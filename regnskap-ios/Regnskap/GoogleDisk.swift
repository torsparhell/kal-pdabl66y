import Foundation
import Security
import SwiftUI
import Felles

/// Google for kasserer-kontoen: leser kontingentarkene på den delte disken «Kontingentutbetaling»
/// og kursene i «Nettside Kalender». Innloggingen (felles GoogleAuth, bare lesetilgang) lagres i nøkkelringen.
@MainActor
final class GoogleDisk: ObservableObject {
    static let delt = GoogleDisk()
    /// Den delte disken «Kontingentutbetaling»
    static let kontingentDisk = "0AE4Iiwsvu6-qUk9PVA"
    static let kontoId = UUID(uuidString: "6f1c2b9e-5d0a-4c1e-9b7a-0c4e2f3a1d11")!

    @Published var epost: String? = UserDefaults.standard.string(forKey: "googleEpost")
    /// Når og hvorfor appen sist ble logget ut av Google (vises under «Logg inn med Google»)
    var utloggetGrunn: String? { UserDefaults.standard.string(forKey: "googleUtlogget") }
    var innlogget: Bool { epost != nil && Nokkelring.les(Self.kontoId.uuidString) != nil }
    /// Innloggingen gir også lov til å sende e-post («Kvittering ettersendes», Tor 15.12.2026). Innlogginger fra før
    /// 15.12.2026 har bare lesetilgang, så de må logge inn én gang til før appen kan sende.
    @Published private(set) var kanSendeEpost: Bool = UserDefaults.standard.bool(forKey: "googleEpostTilgang")
    var klarTilEpost: Bool { innlogget && kanSendeEpost }

    struct Feil: LocalizedError { let errorDescription: String? }

    static func start() {
        GoogleAuth.oppsett = GoogleOppsett(
            // https://mail.google.com/ = sende e-post fra kasserer-kontoen (SMTP, felles/Epost) – Kvittering ettersendes.
            // Gmail SMTP med XOAUTH2 krever hele dette omfanget (gmail.send gjelder bare Gmail-API-et), så det kan ikke snevres inn
            // uten å bytte sendemåte (gjennomgang 21.12.2026)
            scopes: "https://www.googleapis.com/auth/drive.readonly https://www.googleapis.com/auth/calendar.readonly https://mail.google.com/ openid email",
            utgattTekst: "Google-innloggingen har gått ut. Logg inn med kasserer-kontoen på nytt (Kontingent eller Kurs).",
            refreshToken: { Nokkelring.les($0.uuidString) })
        // Innlogginger lagret før 21.12.2026 hadde AfterFirstUnlock (kunne følge med sikkerhetskopi): lagres på nytt
        // som ThisDeviceOnly én gang
        if !UserDefaults.standard.bool(forKey: "googleNokkelDenneEnheten-v1") {
            if let t = Nokkelring.les(kontoId.uuidString) { Nokkelring.lagre(t, for: kontoId.uuidString) }
            UserDefaults.standard.set(true, forKey: "googleNokkelDenneEnheten-v1")
        }
    }

    /// Kontoen Regnskap skal logge inn med. Sendes til Google, så kasserer-kontoen er valgt på forhånd,
    /// og en annen konto blir avvist (Tor 16.12.2026)
    static let kassererKonto = "kasserer" + "@" + "oslo.lokmann.no"

    /// Feil konto valgt i Googles liste: vises som banner øverst med Prøv igjen (Tor 16.12.2026)
    @Published var kontoFeil: String?

    func loggInn() async throws {
        let r: GoogleAuth.SignInResult
        do {
            r = try await GoogleAuth.signIn(hint: Self.kassererKonto)
            kontoFeil = nil
        } catch let f as GoogleAuthError {
            if case .feilKonto = f { kontoFeil = f.errorDescription; API.loggFeil(f.errorDescription ?? "Feil Google-konto") }
            throw f
        }
        Nokkelring.lagre(r.refreshToken, for: Self.kontoId.uuidString)
        await GoogleAuth.shared.remember(r, for: Self.kontoId)
        UserDefaults.standard.set(r.email, forKey: "googleEpost")
        UserDefaults.standard.removeObject(forKey: "googleUtlogget")
        UserDefaults.standard.set(true, forKey: "googleEpostTilgang")
        kanSendeEpost = true
        epost = r.email
    }

    /// Sender e-post fra kontoen Tor er logget inn med (kasserer), med den felles senderen (felles/Epost)
    func epostsender() throws -> Epostsender {
        guard let fra = epost, klarTilEpost else {
            throw Feil(errorDescription: "Logg inn med Google (kasserer-kontoen) for å sende e-post fra appen.")
        }
        let id = Self.kontoId
        return Epostsender.gmail(epost: fra, token: { try await GoogleAuth.shared.accessToken(for: id) })
    }

    private func token() async throws -> String {
        do { return try await GoogleAuth.shared.accessToken(for: Self.kontoId) }
        catch GoogleAuthError.needsSignIn {
            // Husk hvorfor appen logget ut, så neste gang kan vi se det i stedet for å gjette (Tor 11.12.2026:
            // Kurs sto uten kalender fordi Google-innloggingen var borte, og ingen visste når eller hvorfor)
            let harNokkel = Nokkelring.les(Self.kontoId.uuidString) != nil
            let f = Date.FormatStyle().day().month(.abbreviated).hour().minute().locale(Locale(identifier: "nb_NO"))
            UserDefaults.standard.set("Logget ut \(Date().formatted(f)): " + (harNokkel
                ? "Google godtok ikke innloggingen lenger (utløpt eller trukket tilbake)."
                : "innloggingen manglet på telefonen."), forKey: "googleUtlogget")
            epost = nil
            UserDefaults.standard.removeObject(forKey: "googleEpost")
            throw Feil(errorDescription: "Logg inn med Google (kasserer-kontoen) for å lese Disk og kalenderen.")
        } catch {
            // Nettfeil o.l. logger ikke ut lenger – før ble Tor bedt om å logge inn på nytt hver gang nettet hikket
            // (Tor 10.12.2026: «Logg inn med Google» sto øverst på Kurs selv om han var logget inn)
            throw Feil(errorDescription: "Fikk ikke kontakt med Google: \(norskFeil(error))")
        }
    }

    private func hent(_ url: URL) async throws -> Data {
        var req = URLRequest(url: url, timeoutInterval: 20)
        req.setValue("Bearer \(try await token())", forHTTPHeaderField: "Authorization")
        let (data, resp) = try await URLSession.shared.data(for: req)
        let kode = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(kode) else {
            let tekst = String(data: data, encoding: .utf8) ?? ""
            let tjeneste = url.host?.contains("calendar") == true || url.path.contains("calendar") ? "Google Calendar" : "Google Disk"
            // Tjenesten er ikke slått på i Google Cloud-prosjektet til innloggingen: gi Tor lenken som slår den på
            if kode == 403, tekst.contains("SERVICE_DISABLED") || tekst.contains("has not been used") {
                let api = tjeneste == "Google Disk" ? "drive.googleapis.com" : "calendar-json.googleapis.com"
                let prosjekt = tekst.range(of: #"project (\d+)"#, options: .regularExpression)
                    .map { String(tekst[$0].dropFirst(8)) } ?? ""
                let lenke = "https://console.cloud.google.com/apis/library/\(api)?project=\(prosjekt)"
                throw Feil(errorDescription: "\(tjeneste) er ikke slått på for appen ennå. [Slå på \(tjeneste)-tilgang](\(lenke)) (trykk «Aktiver»), vent et par minutter og prøv igjen.")
            }
            // Norsk tekst med tjeneste og feilkode, ikke Googles rå engelske JSON (gjennomgang 21.12.2026)
            throw Feil(errorDescription: "\(tjeneste) svarte med feilkode \(kode): \(Self.googleFeil(kode))")
        }
        return data
    }

    /// Hva en feilkode fra Google betyr, på norsk
    private static func googleFeil(_ kode: Int) -> String {
        switch kode {
        case 401: "innloggingen godtas ikke lenger. Logg inn med Google på nytt."
        case 403: "appen har ikke tilgang. Sjekk at du er logget inn med kasserer-kontoen."
        case 404: "fant ikke disken eller kalenderen."
        case 429: "for mange forespørsler. Vent litt og prøv igjen."
        case 500...599: "feil hos Google. Prøv igjen om litt."
        default: "uventet svar."
        }
    }

    struct Ark: Identifiable, Hashable {
        let id: String
        let navn: String
        let laget: Date
    }

    /// Kontingentarkene (Google Regneark) på den delte disken, nyeste først
    func kontingentark() async throws -> [Ark] {
        var c = URLComponents(string: "https://www.googleapis.com/drive/v3/files")!
        c.queryItems = [
            URLQueryItem(name: "q", value: "mimeType = 'application/vnd.google-apps.spreadsheet' and trashed = false and name contains 'Kontingentutbetaling'"),
            URLQueryItem(name: "corpora", value: "drive"),
            URLQueryItem(name: "driveId", value: Self.kontingentDisk),
            URLQueryItem(name: "includeItemsFromAllDrives", value: "true"),
            URLQueryItem(name: "supportsAllDrives", value: "true"),
            URLQueryItem(name: "orderBy", value: "createdTime desc"),
            URLQueryItem(name: "pageSize", value: "100"),
            URLQueryItem(name: "fields", value: "nextPageToken,files(id,name,createdTime)"),
        ]
        // Alle sidene (feiljakt gj-b33-07: før bare de 60 første, uten melding)
        var filer: [J] = []
        var side: String?
        var runder = 0
        repeat {
            var u = c
            if let side { u.queryItems = (u.queryItems ?? []) + [URLQueryItem(name: "pageToken", value: side)] }
            let j = J(try JSONSerialization.jsonObject(with: try await hent(u.url!)))
            filer += j["files"].a
            side = j["nextPageToken"].s
            runder += 1
        } while side != nil && runder < 20
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return filer.compactMap { f in
            guard let id = f["id"].s, let navn = f["name"].s, let t = f["createdTime"].s, let d = iso.date(from: t) else { return nil }
            return Ark(id: id, navn: navn, laget: d)
        }
    }

    /// Arket som CSV (første fane) og som PDF (til bilag)
    func csv(_ id: String) async throws -> String {
        let url = URL(string: "https://www.googleapis.com/drive/v3/files/\(id)/export?mimeType=text/csv&supportsAllDrives=true")!
        return String(data: try await hent(url), encoding: .utf8) ?? ""
    }

    /// Nettside Kalender (foreningens offentlige kalender), der kursene legges ut
    static let nettsideKalender = "oslo.lokmann.no_7u8rqea1ptlk0dptauqukqss1g" + "\u{40}group.calendar.google.com"

    struct Hendelse: Identifiable, Hashable, Codable {
        let id: String
        let tittel: String
        let start: Date
        /// Siste dag (inklusiv)
        let slutt: Date
        let beskrivelse: String
        /// Den som la inn hendelsen (f.eks. «Ola Nordmann …» fra studieutvalget)
        var skaper: String = ""
        /// Organet når hendelsen er et av foreningens egne interne møter (fra Møter, ikke Nettside Kalender)
        var internt: String? = nil
        var erKurs: Bool { internt == nil && tittel.lowercased().contains("kurs") }
        var erInterntMote: Bool { internt != nil }
    }

    /// Hendelser i Nettside Kalender med «kurs» i tittelen
    func kurs(fra: Date, til: Date) async throws -> [Hendelse] {
        try await hendelser(fra: fra, til: til).filter(\.erKurs)
    }

    /// Alle hendelser i Nettside Kalender (kurs, curling, årsfest …)
    func hendelser(fra: Date, til: Date) async throws -> [Hendelse] {
        let iso = ISO8601DateFormatter()
        var c = URLComponents(string: "https://www.googleapis.com/calendar/v3/calendars/\(Self.nettsideKalender.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? "")/events")!
        c.queryItems = [
            URLQueryItem(name: "timeMin", value: iso.string(from: fra)),
            URLQueryItem(name: "timeMax", value: iso.string(from: til)),
            URLQueryItem(name: "singleEvents", value: "true"),
            URLQueryItem(name: "orderBy", value: "startTime"),
            URLQueryItem(name: "maxResults", value: "250"),
        ]
        // Alle sidene (feiljakt gj-b33-07: med over 250 hendelser forsvant de seneste stille)
        var items: [J] = []
        var side: String?
        var runder = 0
        repeat {
            var u = c
            if let side { u.queryItems = (u.queryItems ?? []) + [URLQueryItem(name: "pageToken", value: side)] }
            let j = J(try JSONSerialization.jsonObject(with: try await hent(u.url!)))
            items += j["items"].a
            side = j["nextPageToken"].s
            runder += 1
        } while side != nil && runder < 20
        let tid = ISO8601DateFormatter()
        return items.compactMap { e in
            guard let id = e["id"].s, let tittel = e["summary"].s,
                  e["status"].s != "cancelled" else { return nil }
            let start = e["start"]["date"].s.flatMap { dag($0) } ?? e["start"]["dateTime"].s.flatMap { tid.date(from: $0) }
            var slutt = e["end"]["dateTime"].s.flatMap { tid.date(from: $0) }
            if let d = e["end"]["date"].s.flatMap({ dag($0) }) { slutt = Calendar.current.date(byAdding: .day, value: -1, to: d) }
            guard let start else { return nil }
            return Hendelse(id: id, tittel: tittel.trimmingCharacters(in: .whitespaces), start: start,
                            slutt: max(start, slutt ?? start), beskrivelse: e["description"].s ?? "",
                            skaper: e["creator"]["displayName"].s ?? "")
        }
    }

    func pdf(_ id: String) async throws -> Data {
        try await hent(URL(string: "https://www.googleapis.com/drive/v3/files/\(id)/export?mimeType=application/pdf&supportsAllDrives=true")!)
    }
}

/// Enkel nøkkelring for Google-innloggingen
enum Nokkelring {
    private static let tjeneste = "no.sparhell.regnskap.google"

    static func lagre(_ verdi: String, for konto: String) {
        if ProcessInfo.processInfo.arguments.contains("-skjermbilde") { return }
        let sok: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                  kSecAttrService as String: tjeneste, kSecAttrAccount as String: konto]
        SecItemDelete(sok as CFDictionary)
        var ny = sok
        ny[kSecValueData as String] = Data(verdi.utf8)
        // Bare på denne enheten (følger ikke med sikkerhetskopi), som Aritma-innloggingen (gjennomgang 21.12.2026)
        ny[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(ny as CFDictionary, nil)
    }

    static func les(_ konto: String) -> String? {
        if ProcessInfo.processInfo.arguments.contains("-skjermbilde") { return "test" }
        let sok: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: tjeneste,
                                  kSecAttrAccount as String: konto, kSecReturnData as String: true,
                                  kSecMatchLimit as String: kSecMatchLimitOne]
        var ut: AnyObject?
        guard SecItemCopyMatching(sok as CFDictionary, &ut) == errSecSuccess, let d = ut as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }
}

/// Feiltekst som kan ha en lenke (markdown), f.eks. til å slå på Google-tjenesten
func feilTekst(_ s: String) -> Text {
    Text((try? AttributedString(markdown: s)) ?? AttributedString(s))
}
