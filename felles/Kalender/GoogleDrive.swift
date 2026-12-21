import Foundation

/// Google Disk for vedlegg og møtenotater (Tor 2.12.2026), som «Ta møtenotater» i Google Kalender.
/// Almanakk har bare tilgangen `drive.file`: den ser og endrer bare filer den selv lager eller laster opp.
/// Andre Disk-dokumenter legges ved som lenke (Google Kalender viser dem som vanlige vedlegg).
enum GoogleDrive {
    enum Feil: LocalizedError {
        case manglerTilgang, ikkeSlåttPå, server(Int, String), forStor
        var errorDescription: String? {
            switch self {
            case .manglerTilgang:
                return "Almanakk har ikke tilgang til Google Disk ennå. Logg inn med Google på nytt (Innstillinger → Kontoer → Gi tilgang)."
            case .ikkeSlåttPå:
                return "Google Disk er ikke slått på for kalenderappene i Google Cloud (Google Drive API)."
            case .server(let k, _):
                // Rå svartekst bare i feilloggen, ikke på skjermen (gjennomgang 21.12.2026)
                return "Google Disk svarte med en feil (HTTP \(k))."
            case .forStor:
                return "Filen er for stor (maks 100 MB)."
            }
        }
    }

    private struct Fil: Decodable {
        let id: String
        let name: String?
        let mimeType: String?
        let webViewLink: String?
        let iconLink: String?
    }

    private static let felt = "id,name,mimeType,webViewLink,iconLink"

    // MARK: Møtenotater

    /// Lager et Google-dokument med møtenotater for hendelsen og gir det tilbake som vedlegg.
    /// Deles med deltakerne (kan redigere) når `delMed` ikke er tom – uten e-post fra Google.
    /// `ikkeDelt` er adressene som ikke fikk tilgang (før feilet det stille – gjennomgang 21.12.2026).
    static func lagMøtenotater(tittel: String, start: Date, end: Date, allDay: Bool, sted: String?,
                               deltakere: [Attendee], konto: UUID, delMed: [String]) async throws -> (vedlegg: Vedlegg, ikkeDelt: [String]) {
        let f = DateFormatter()
        f.locale = Locale(identifier: "nb_NO")
        f.dateFormat = "d. MMM yyyy"
        let navn = "Møtenotater – \(tittel.isEmpty ? "Møte" : tittel) – \(f.string(from: start))"

        f.dateFormat = allDay ? "EEEE d. MMMM yyyy" : "EEEE d. MMMM yyyy 'kl.' HH:mm"
        let t = DateFormatter(); t.locale = f.locale; t.dateFormat = "HH:mm"
        let når = (f.string(from: start) + (allDay ? "" : "–" + t.string(from: end))).capitalizedFirst
        func e(_ s: String) -> String {
            s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;")
        }
        var html = "<html><body><h1>\(e(tittel.isEmpty ? "Møte" : tittel))</h1>"
        html += "<p><b>Når:</b> \(e(når))</p>"
        if let sted, !sted.isEmpty { html += "<p><b>Hvor:</b> \(e(sted))</p>" }
        if !deltakere.isEmpty {
            html += "<p><b>Deltakere:</b> " + deltakere.map { e($0.displayName) }.joined(separator: ", ") + "</p>"
        }
        html += "<h2>Saksliste</h2><ul><li></li></ul>"
        html += "<h2>Notater</h2><p></p>"
        html += "<h2>Vedtak</h2><ul><li></li></ul>"
        html += "<h2>Oppgaver</h2><ul><li>☐ </li></ul>"
        html += "</body></html>"

        let fil = try await lastOpp(navn: navn, data: Data(html.utf8), mimeType: "text/html",
                                    somType: "application/vnd.google-apps.document", konto: konto)
        // Deltakerne får tilgang samtidig, ikke én og én (ytelse 22.12.2026: ti deltakere var ti kall på rad)
        var ikkeDelt: [String] = []
        let filId = fil.id
        await withTaskGroup(of: String?.self) { gruppe in
            for epost in Set(delMed.map { $0.lowercased() }) {
                gruppe.addTask {
                    do { try await del(filId, med: epost, konto: konto); return nil } catch { return epost }
                }
            }
            for await feilet in gruppe { if let feilet { ikkeDelt.append(feilet) } }
        }
        ikkeDelt.sort()
        return (vedlegg(fil, standardNavn: navn), ikkeDelt)
    }

    // MARK: Laste opp en fil

    /// Laster opp en fil fra Macen/iPhonen til mappen «Almanakk-vedlegg» i Disk og gir den tilbake som vedlegg
    static func lastOpp(fil url: URL, konto: UUID) async throws -> Vedlegg {
        let tilgang = url.startAccessingSecurityScopedResource()
        defer { if tilgang { url.stopAccessingSecurityScopedResource() } }
        // Størrelsen sjekkes før fila leses inn, så en stor video ikke får appen til å bli drept (gjennomgang 7.12.2026)
        if let str = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, str > 100_000_000 { throw Feil.forStor }
        let data = try Data(contentsOf: url)
        guard data.count <= 100_000_000 else { throw Feil.forStor }
        let mime = mimeType(for: url.pathExtension)
        let mappe = try? await vedleggsmappe(konto: konto)
        let f = try await lastOpp(navn: url.lastPathComponent, data: data, mimeType: mime, somType: nil, foreldre: mappe, konto: konto)
        return vedlegg(f, standardNavn: url.lastPathComponent)
    }

    // MARK: Lenke fra Disk

    /// Gjør en Disk-lenke (docs.google.com/…/d/<id>, drive.google.com/file/d/<id>, …?id=<id>) om til et vedlegg.
    /// Almanakk kan ikke lese navnet på filer den ikke har laget, så tittelen kommer fra deg.
    static func vedlegg(fraLenke tekst: String, tittel: String) -> Vedlegg? {
        let t = tekst.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: t), let vert = url.host?.lowercased(), vert.hasSuffix("google.com") || vert.hasSuffix("googleusercontent.com") else {
            guard let url = URL(string: t), url.scheme?.hasPrefix("http") == true else { return nil }
            return Vedlegg(tittel: tittel.isEmpty ? (url.host ?? "Lenke") : tittel, url: url, mimeType: nil, ikon: nil, fileId: nil)
        }
        var id: String?
        if let r = t.range(of: #"/d/([A-Za-z0-9_-]{10,})"#, options: .regularExpression) {
            id = String(t[r]).replacingOccurrences(of: "/d/", with: "")
        } else if let q = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "id" })?.value {
            id = q
        }
        var mime: String?
        if t.contains("/document/") { mime = "application/vnd.google-apps.document" }
        else if t.contains("/spreadsheets/") { mime = "application/vnd.google-apps.spreadsheet" }
        else if t.contains("/presentation/") { mime = "application/vnd.google-apps.presentation" }
        let standard: String = {
            switch mime {
            case "application/vnd.google-apps.document": return "Google-dokument"
            case "application/vnd.google-apps.spreadsheet": return "Google-regneark"
            case "application/vnd.google-apps.presentation": return "Google-presentasjon"
            default: return "Fil fra Google Disk"
            }
        }()
        return Vedlegg(tittel: tittel.isEmpty ? standard : tittel, url: url, mimeType: mime, ikon: nil, fileId: id)
    }

    // MARK: Hjelpere

    private static func vedlegg(_ f: Fil, standardNavn: String) -> Vedlegg {
        let url = f.webViewLink.flatMap(URL.init(string:)) ?? URL(string: "https://drive.google.com/file/d/\(f.id)/view")!
        return Vedlegg(tittel: f.name ?? standardNavn, url: url, mimeType: f.mimeType,
                       ikon: f.iconLink.flatMap(URL.init(string:)), fileId: f.id)
    }

    /// Mappen «Almanakk-vedlegg» (lages første gang)
    private static func vedleggsmappe(konto: UUID) async throws -> String {
        let nøkkel = "almanakk.vedleggsmappe." + konto.uuidString
        if let id = UserDefaults.standard.string(forKey: nøkkel) { return id }
        let body = try JSONSerialization.data(withJSONObject: ["name": "Almanakk-vedlegg", "mimeType": "application/vnd.google-apps.folder"])
        let data = try await kall(konto, url: "https://www.googleapis.com/drive/v3/files?fields=id", method: "POST",
                                  body: body, type: "application/json")
        let f = try JSONDecoder().decode(Fil.self, from: data)
        UserDefaults.standard.set(f.id, forKey: nøkkel)
        return f.id
    }

    /// Opplasting i to steg (resumable), så også store filer går
    private static func lastOpp(navn: String, data: Data, mimeType: String, somType: String?, foreldre: String? = nil,
                                konto: UUID) async throws -> Fil {
        var meta: [String: Any] = ["name": navn]
        if let somType { meta["mimeType"] = somType }
        if let foreldre { meta["parents"] = [foreldre] }
        let start = "https://www.googleapis.com/upload/drive/v3/files?uploadType=resumable&fields=" + felt
        let token = try await GoogleAuth.shared.accessToken(for: konto)
        var r = URLRequest(url: URL(string: start)!)
        r.timeoutInterval = 20   // nettkall skal ha tidsgrense (FEILJAKT.md) – før sto knappene med hjul i opptil et minutt
        r.httpMethod = "POST"
        r.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        r.setValue("application/json; charset=UTF-8", forHTTPHeaderField: "Content-Type")
        r.setValue(mimeType, forHTTPHeaderField: "X-Upload-Content-Type")
        r.setValue(String(data.count), forHTTPHeaderField: "X-Upload-Content-Length")
        r.httpBody = try JSONSerialization.data(withJSONObject: meta)
        let (svar1, resp1) = try await URLSession.shared.data(for: r)
        try sjekk(resp1, svar1)
        guard let sted = (resp1 as? HTTPURLResponse)?.value(forHTTPHeaderField: "Location"), let opp = URL(string: sted) else {
            throw Feil.server(0, "fikk ikke opplastingsadresse")
        }
        var r2 = URLRequest(url: opp)
        r2.timeoutInterval = 120   // selve fila
        r2.httpMethod = "PUT"
        r2.setValue(mimeType, forHTTPHeaderField: "Content-Type")
        let (svar2, resp2) = try await URLSession.shared.upload(for: r2, from: data)
        try sjekk(resp2, svar2)
        return try JSONDecoder().decode(Fil.self, from: svar2)
    }

    /// Gir en deltaker skrivetilgang til et dokument Almanakk har laget (uten e-post fra Google)
    private static func del(_ id: String, med epost: String, konto: UUID) async throws {
        let body = try JSONSerialization.data(withJSONObject: ["role": "writer", "type": "user", "emailAddress": epost])
        _ = try await kall(konto, url: "https://www.googleapis.com/drive/v3/files/\(id)/permissions?sendNotificationEmail=false",
                           method: "POST", body: body, type: "application/json")
    }

    private static func kall(_ konto: UUID, url: String, method: String, body: Data?, type: String?) async throws -> Data {
        let token = try await GoogleAuth.shared.accessToken(for: konto)
        var r = URLRequest(url: URL(string: url)!)
        r.timeoutInterval = 20
        r.httpMethod = method
        r.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        if let type { r.setValue(type, forHTTPHeaderField: "Content-Type") }
        r.httpBody = body
        let (data, resp) = try await URLSession.shared.data(for: r)
        try sjekk(resp, data)
        return data
    }

    private static func sjekk(_ resp: URLResponse, _ data: Data) throws {
        let kode = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard !(200..<300).contains(kode) else { return }
        let tekst = String(data: data, encoding: .utf8) ?? ""
        if tekst.contains("accessNotConfigured") || tekst.contains("SERVICE_DISABLED") || tekst.contains("has not been used") {
            throw Feil.ikkeSlåttPå
        }
        if kode == 401 || (kode == 403 && (tekst.contains("insufficient") || tekst.contains("ACCESS_TOKEN_SCOPE"))) {
            throw Feil.manglerTilgang
        }
        throw Feil.server(kode, tekst)
    }

    static func mimeType(for ext: String) -> String {
        switch ext.lowercased() {
        case "pdf": return "application/pdf"
        case "png": return "image/png"
        case "jpg", "jpeg": return "image/jpeg"
        case "heic": return "image/heic"
        case "gif": return "image/gif"
        case "txt": return "text/plain"
        case "md": return "text/markdown"
        case "csv": return "text/csv"
        case "doc": return "application/msword"
        case "docx": return "application/vnd.openxmlformats-officedocument.wordprocessingml.document"
        case "xls": return "application/vnd.ms-excel"
        case "xlsx": return "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"
        case "ppt": return "application/vnd.ms-powerpoint"
        case "pptx": return "application/vnd.openxmlformats-officedocument.presentationml.presentation"
        case "key": return "application/vnd.apple.keynote"
        case "pages": return "application/vnd.apple.pages"
        case "numbers": return "application/vnd.apple.numbers"
        case "zip": return "application/zip"
        case "mp4", "m4v": return "video/mp4"
        case "mov": return "video/quicktime"
        case "m4a": return "audio/mp4"
        case "mp3": return "audio/mpeg"
        default: return "application/octet-stream"
        }
    }
}

/// Lagrer nye eller fjernede vedlegg på en hendelse som finnes (bare denne forekomsten i en serie)
/// Felles for iPhone og Mac (flyttet fra MacVedlegg.swift 21.12.2026, da iPhone fikk vedlegg i kortet)
enum VedleggLagring {
    @MainActor
    static func sett(_ vedlegg: [Vedlegg], på e: CalEvent, calendar: CalendarStore) {
        guard let cal = calendar.calendar(e.calendarKey) else {
            calendar.meldFeil("Fant ikke kalenderen vedlegget skulle lagres i.", sted: "vedlegg")
            return
        }
        var d = EventDraft.editing(e)
        d.vedlegg = vedlegg
        // I bakgrunnen, som skjemaet (gjennomgang 21.12.2026); avviser Google, kommer feilbanneret
        calendar.lagreIBakgrunnen(d, in: cal, scope: .this, send: false)
    }
}
