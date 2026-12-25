// FELLES KALENDER (felles/Kalender, fra 3.12.2026) – se felles/README.md.
import Foundation

enum CalendarAPIError: LocalizedError {
    case needsCalendarAccess
    case server(String)
    /// Google ber oss vente (for mange spørringer i minuttet). Vises ikke som feilmelding – det hentes igjen senere.
    case travel
    /// Google sa ja til endringen (HTTP 200), men svaret var ikke en hendelse appen kan vise. Endringen ER lagret:
    /// køen henter på nytt i stedet for å vise feil (Tor 14.12.2026: «Ser ut til at det ble lagret»).
    case lagretUlest(String)

    var errorDescription: String? {
        switch self {
        case .needsCalendarAccess:
            return "\(KalenderApp.navn) har ikke tilgang til Google-kalenderen ennå. Trykk «Gi tilgang til kalender»."
        case .server(let text):
            // Norsk tekst i stedet for rå JSON fra Google (den lagrede teksten er urørt – andre steder leser «HTTP 5»)
            if text.hasPrefix("HTTP 403") { return "Google Kalender: du har ikke lov til å endre denne hendelsen." }
            if text.hasPrefix("HTTP 404") || text.hasPrefix("HTTP 410") { return "Google Kalender: hendelsen finnes ikke lenger." }
            if text.hasPrefix("HTTP 5") { return "Google Kalender svarer ikke akkurat nå. Prøv igjen om litt." }
            if text.hasPrefix("HTTP ") { return "Google Kalender avviste endringen (\(text.prefix(8)))." }
            return "Google Kalender: \(text)"
        case .travel:
            return "Google Kalender har mye å gjøre akkurat nå. Prøver igjen om litt."
        case .lagretUlest:
            return "Google Kalender lagret endringen, men svaret kunne ikke leses."
        }
    }
}

/// Snakker med Google Calendar API med tilgangsnøkkelen fra Google-innloggingen.
/// Invitasjoner og oppdateringer sendes av Google fra kontoen kalenderen ligger på.
enum GoogleCalendarAPI {
    private static let base = "https://www.googleapis.com/calendar/v3"

    // MARK: Kalendere

    static func calendars(for accountID: UUID) async throws -> [GCalendar] {
        struct DTO: Decodable {
            let items: [Item]?
            struct Item: Decodable {
                let id: String
                let summary: String?
                let summaryOverride: String?
                let backgroundColor: String?
                let accessRole: String?
                let primary: Bool?
            }
        }
        let data = try await request(accountID, path: "/users/me/calendarList",
                                     query: [URLQueryItem(name: "maxResults", value: "250")])
        let dto = try JSONDecoder().decode(DTO.self, from: data)
        return (dto.items ?? []).map { item in
            GCalendar(accountID: accountID,
                      calendarID: item.id,
                      name: item.summaryOverride ?? item.summary ?? item.id,
                      colorHex: item.backgroundColor ?? "#4285F4",
                      writable: item.accessRole == "owner" || item.accessRole == "writer",
                      primary: item.primary ?? false,
                      eier: item.accessRole == "owner")
        }
        .sorted { ($0.primary ? 0 : 1, $0.name.lowercased()) < ($1.primary ? 0 : 1, $1.name.lowercased()) }
    }

    // MARK: Hendelser – lese

    private struct EventDTO: Decodable {
        let id: String
        let summary: String?
        let description: String?
        let recurringEventId: String?
        let recurrence: [String]?
        let location: String?
        let status: String?
        let start: TimeDTO?
        let end: TimeDTO?
        let attendees: [AttendeeDTO]?
        let reminders: RemindersDTO?
        let hangoutLink: String?
        let conferenceData: ConferenceDTO?
        let attachments: [AttachmentDTO]?
        /// Når Google sist endret hendelsen (for slettede: når den ble slettet) – til KalenderLogg
        let updated: String?
        let creator: CreatorDTO?
    }

    private struct CreatorDTO: Decodable { let email: String? }

    private struct AttachmentDTO: Decodable {
        let fileUrl: String?
        let title: String?
        let mimeType: String?
        let iconLink: String?
        let fileId: String?
    }

    private struct RemindersDTO: Decodable {
        struct Override: Decodable { let method: String?; let minutes: Int? }
        let useDefault: Bool?
        let overrides: [Override]?
    }

    private struct ConferenceDTO: Decodable {
        struct Entry: Decodable { let entryPointType: String?; let uri: String? }
        let entryPoints: [Entry]?
    }

    private struct TimeDTO: Decodable {
        let date: String?
        let dateTime: String?
    }

    private struct AttendeeDTO: Decodable {
        let email: String?
        let displayName: String?
        let responseStatus: String?
        let organizer: Bool?
        let isSelf: Bool?

        enum CodingKeys: String, CodingKey {
            case email, displayName, responseStatus, organizer
            case isSelf = "self"
        }
    }

    static func events(in calendar: GCalendar, from: Date, to: Date) async throws -> [CalEvent] {
        // Slettede hendelser tas med (status «cancelled»), så KalenderLogg ser når noe ble slettet (Tor 11.12.2026).
        // De vises aldri: event(_:in:) hopper over dem. Avviser Google spørringen, hentes det som før uten.
        do {
            return try await events(in: calendar, from: from, to: to, slettede: true)
        } catch CalendarAPIError.server(_) {
            return try await events(in: calendar, from: from, to: to, slettede: false)
        }
    }

    private static func events(in calendar: GCalendar, from: Date, to: Date, slettede: Bool) async throws -> [CalEvent] {
        struct Page: Decodable {
            let items: [EventDTO]?
            let nextPageToken: String?
        }
        var result: [CalEvent] = []
        var logg: [KalenderLogg.Rad] = []
        var pageToken: String?
        var pages = 0
        repeat {
            var query = [
                URLQueryItem(name: "timeMin", value: iso.string(from: from)),
                URLQueryItem(name: "timeMax", value: iso.string(from: to)),
                URLQueryItem(name: "singleEvents", value: "true"),
                URLQueryItem(name: "orderBy", value: "startTime"),
                URLQueryItem(name: "maxResults", value: "2500")
            ]
            if slettede { query.append(URLQueryItem(name: "showDeleted", value: "true")) }
            if let pageToken { query.append(URLQueryItem(name: "pageToken", value: pageToken)) }
            let data = try await request(calendar.accountID, path: eventsPath(calendar), query: query)
            let page = try JSONDecoder().decode(Page.self, from: data)
            for dto in page.items ?? [] {
                if let e = event(dto, in: calendar) { result.append(e) }
                logg.append(loggRad(dto))
            }
            pageToken = page.nextPageToken
            pages += 1
        } while pageToken != nil && pages < 10
        if pageToken == nil { KalenderLogg.synk(calendar, fra: from, til: to, rader: logg) }
        return result
    }

    private static func loggRad(_ dto: EventDTO) -> KalenderLogg.Rad {
        KalenderLogg.Rad(id: dto.id, status: dto.status, tittel: dto.summary,
                         start: dto.start.flatMap { $0.dateTime ?? $0.date },
                         slutt: dto.end.flatMap { $0.dateTime ?? $0.date },
                         oppdatert: dto.updated, laget_av: dto.creator?.email)
    }

    /// Logger det appen selv lagde eller endret (KalenderLogg)
    private static func loggEgen(_ data: Data, in calendar: GCalendar, handling: String) {
        guard let dto = try? JSONDecoder().decode(EventDTO.self, from: data) else { return }
        let r = loggRad(dto)
        KalenderLogg.egen(calendar, hendelse: dto.id, handling: handling, tittel: r.tittel, start: r.start, slutt: r.slutt)
    }

    /// Søk i én kalender. Google søker i tittel, beskrivelse, sted og deltakere.
    static func search(_ text: String, in calendar: GCalendar, from: Date, to: Date, limit: Int) async throws -> [CalEvent] {
        struct Page: Decodable { let items: [EventDTO]? }
        let query = [
            URLQueryItem(name: "q", value: text),
            URLQueryItem(name: "timeMin", value: iso.string(from: from)),
            URLQueryItem(name: "timeMax", value: iso.string(from: to)),
            URLQueryItem(name: "singleEvents", value: "true"),
            URLQueryItem(name: "orderBy", value: "startTime"),
            URLQueryItem(name: "maxResults", value: String(limit))
        ]
        let data = try await request(calendar.accountID, path: eventsPath(calendar), query: query)
        let page = try JSONDecoder().decode(Page.self, from: data)
        return (page.items ?? []).compactMap { event($0, in: calendar) }
    }

    /// Henter én hendelse (brukes for «hovedhendelsen» i en gjentakende serie). Gir også gjentakelsesreglene.
    static func get(_ eventID: String, in calendar: GCalendar) async throws -> (event: CalEvent, recurrence: [String]) {
        let data = try await request(calendar.accountID, path: eventsPath(calendar) + "/" + encode(eventID))
        let dto = try JSONDecoder().decode(EventDTO.self, from: data)
        guard let e = event(dto, in: calendar) else {
            // Slettet hendelse (status «cancelled»): si det, ikke «ugyldig svar» (Tor 14.12.2026)
            if dto.status == "cancelled" { throw CalendarAPIError.server("HTTP 410 hendelsen er slettet") }
            throw CalendarAPIError.server("ugyldig svar")
        }
        return (e, dto.recurrence ?? [])
    }

    /// Hvor mange forekomster av serien som kommer før denne forekomsten (også slettede, siden COUNT i regelen
    /// teller dem). Brukes når «Denne og fremtidige» deler en serie med «etter antall ganger» (feiljakt gk-felles-14).
    static func forekomsterFor(_ forekomst: CalEvent, serie rid: String, in calendar: GCalendar) async throws -> Int {
        struct Inst: Decodable { let id: String; let originalStartTime: TimeDTO?; let start: TimeDTO? }
        struct Page: Decodable { let items: [Inst]?; let nextPageToken: String? }
        var alle: [Inst] = []
        var pageToken: String?
        var pages = 0
        repeat {
            var query = [URLQueryItem(name: "showDeleted", value: "true"),
                         URLQueryItem(name: "maxResults", value: "2500")]
            if let pageToken { query.append(URLQueryItem(name: "pageToken", value: pageToken)) }
            let data = try await request(calendar.accountID, path: eventsPath(calendar) + "/" + encode(rid) + "/instances",
                                         query: query)
            let page = try JSONDecoder().decode(Page.self, from: data)
            alle += page.items ?? []
            pageToken = page.nextPageToken
            pages += 1
        } while pageToken != nil && pages < 5
        func opprinnelig(_ i: Inst) -> Date? {
            if let t = i.originalStartTime, let d = parse(t) { return d }
            if let t = i.start { return parse(t) }
            return nil
        }
        let grense = alle.first { $0.id == forekomst.eventID }.flatMap { opprinnelig($0) } ?? forekomst.start
        return alle.filter { i in opprinnelig(i).map { $0 < grense } ?? false }.count
    }

    // MARK: Hendelser – endre

    /// Feltene for en hendelse, med valgfri start/slutt (brukes når hele serien flyttes)
    static func fields(for draft: EventDraft, start: Date, end: Date) -> [String: Any] {
        var body: [String: Any] = [
            // Digitale møter får 💻 i tittelen, så det synes for alle som ser kalenderen (Digitalt.swift)
            "summary": Digitalt.tittel(for: draft, tittel: draft.title.isEmpty ? "Ny hendelse" : draft.title),
            "location": draft.location,
            "description": draft.notes
        ]
        if draft.allDay {
            let first = CalendarMath.cal.startOfDay(for: start)
            let last = max(first, CalendarMath.cal.startOfDay(for: end))
            // PATCH slår sammen med det som ligger hos Google: tøm klokkeslettet eksplisitt,
            // ellers blir en hendelse med klokkeslett aldri gjort om til heldags (og omvendt)
            body["start"] = ["date": dateOnly.string(from: first), "dateTime": NSNull(), "timeZone": NSNull()]
            body["end"] = ["date": dateOnly.string(from: CalendarMath.add(.day, 1, to: last)),
                           "dateTime": NSNull(), "timeZone": NSNull()]
        } else {
            let realEnd = end > start ? end : start.addingTimeInterval(3600)
            body["start"] = ["dateTime": iso.string(from: start), "timeZone": TimeZone.current.identifier, "date": NSNull()]
            body["end"] = ["dateTime": iso.string(from: realEnd), "timeZone": TimeZone.current.identifier, "date": NSNull()]
        }
        // Varsel (0.9): standard, ingen eller et bestemt antall minutter før.
        // Er varselet ikke endret i skjemaet, sendes alle varslene hendelsen hadde, så en hendelse med flere
        // varsler ikke sitter igjen med ett etter en endring av noe annet (feiljakt gk-felles-16).
        if let e = draft.existing, draft.alertMinutes == e.alertMinutes, let alle = e.paaminnelser, !alle.isEmpty {
            body["reminders"] = ["useDefault": false,
                                 "overrides": alle.map { ["method": $0.metode, "minutes": $0.minutter] as [String: Any] }]
        } else {
        switch draft.alertMinutes {
        case nil: body["reminders"] = ["useDefault": true]
        case -1: body["reminders"] = ["useDefault": false, "overrides": [[String: Any]]()]
        case let m?: body["reminders"] = ["useDefault": false, "overrides": [["method": "popup", "minutes": m]]]
        }
        }
        body["attendees"] = deltakere(draft.attendees)
        // Vedlegg (2.12.2026): bare når skjemaet har dem, ellers røres de ikke
        if let vedlegg = draft.vedlegg {
            body["attachments"] = vedlegg.map { v -> [String: Any] in
                var a: [String: Any] = ["fileUrl": v.url.absoluteString, "title": v.tittel]
                if let m = v.mimeType { a["mimeType"] = m }
                if let i = v.ikon { a["iconLink"] = i.absoluteString }
                if let f = v.fileId { a["fileId"] = f }
                return a
            }
        }
        return body
    }

    /// Deltakerne slik Google vil ha dem
    static func deltakere(_ liste: [Attendee]) -> [[String: Any]] {
        liste.map { a in
            var item: [String: Any] = ["email": a.email]
            if let name = a.name, !name.isEmpty { item["displayName"] = name }
            if let status = a.status { item["responseStatus"] = status }
            return item
        }
    }

    /// En UUID uten bindestreker, små bokstaver – passer Googles regel for egne id-er (a–v og 0–9)
    static func klientId(_ u: UUID) -> String { u.uuidString.replacingOccurrences(of: "-", with: "").lowercased() }

    /// Ny hendelse. Med `id` (fra appen) gir et nytt forsøk etter tidsavbrudd ikke en hendelse til:
    /// Google svarer 409, og hendelsen som alt finnes, hentes (gjennomgang 12.12.2026). Brev kaller uten id.
    static func create(_ fields: [String: Any], in calendar: GCalendar, send: Bool, id: String? = nil) async throws -> CalEvent {
        // Tomme felt (NSNull) trengs bare ved endring; ta dem bort for nye hendelser
        var fields = fields
        for key in ["start", "end"] {
            if let time = fields[key] as? [String: Any] { fields[key] = time.filter { !($0.value is NSNull) } }
        }
        if let id { fields["id"] = id }
        do {
            let data = try await request(calendar.accountID, path: eventsPath(calendar),
                                         query: [sendUpdates(send), URLQueryItem(name: "supportsAttachments", value: "true")],
                                         method: "POST", body: try JSONSerialization.data(withJSONObject: fields))
            loggEgen(data, in: calendar, handling: "ny")
            return try decodeEvent(data, in: calendar)
        } catch CalendarAPIError.server(let t) where t.hasPrefix("HTTP 409") {
            // Forrige forsøk kom fram selv om appen ikke fikk svaret. Ingen ny invitasjon sendes.
            guard let id else { throw CalendarAPIError.server(t) }
            return try await get(id, in: calendar).event
        }
    }

    static func patch(_ eventID: String, in calendar: GCalendar, fields: [String: Any], send: Bool) async throws -> CalEvent {
        let data = try await request(calendar.accountID, path: eventsPath(calendar) + "/" + encode(eventID),
                                     query: [sendUpdates(send), URLQueryItem(name: "supportsAttachments", value: "true")],
                                     method: "PATCH", body: try JSONSerialization.data(withJSONObject: fields))
        loggEgen(data, in: calendar, handling: "endret")
        return try decodeEvent(data, in: calendar)
    }

    static func delete(_ eventID: String, in calendar: GCalendar, send: Bool) async throws {
        do {
            _ = try await request(calendar.accountID, path: eventsPath(calendar) + "/" + encode(eventID),
                                  query: [sendUpdates(send)], method: "DELETE")
        } catch CalendarAPIError.server(let t) where t.hasPrefix("HTTP 410") || t.hasPrefix("HTTP 404") {
            return   // alt slettet (forrige forsøk kom fram, eller slettet et annet sted) – ikke en feil (gjennomgang 12.12.2026)
        }
        KalenderLogg.egen(calendar, hendelse: eventID, handling: "slettet")
    }

    /// Flytt til en annen kalender på samme Google-konto
    static func move(_ eventID: String, from source: GCalendar, to target: GCalendar, send: Bool) async throws -> CalEvent {
        let data = try await request(source.accountID,
                                     path: eventsPath(source) + "/" + encode(eventID) + "/move",
                                     query: [URLQueryItem(name: "destination", value: target.calendarID), sendUpdates(send)],
                                     method: "POST")
        KalenderLogg.egen(source, hendelse: eventID, handling: "slettet")
        loggEgen(data, in: target, handling: "ny")
        return try decodeEvent(data, in: target)
    }

    // MARK: Møterom (Tor 11.12.2026)

    /// Opptatt-tidene til en kalender (møterommet) i perioden, lest via kontoen som ser rommet.
    static func opptatt(_ kalenderID: String, via accountID: UUID, fra: Date, til: Date) async throws -> [DateInterval] {
        if Skjermtest.på { return kalenderID.hasPrefix("rom2") ? [DateInterval(start: fra, end: fra.addingTimeInterval(1800)), DateInterval(start: fra.addingTimeInterval(2700), end: til)] : [] }
        let body: [String: Any] = [
            "timeMin": iso.string(from: fra),
            "timeMax": iso.string(from: til),
            "timeZone": TimeZone.current.identifier,
            "items": [["id": kalenderID]],
        ]
        let data = try await request(accountID, path: "/freeBusy", method: "POST",
                                     body: try JSONSerialization.data(withJSONObject: body))
        struct Svar: Decodable {
            struct Kal: Decodable {
                struct Tid: Decodable { let start: String; let end: String }
                struct Feil: Decodable { let reason: String? }
                let busy: [Tid]?
                let errors: [Feil]?
            }
            let calendars: [String: Kal]
        }
        let svar = try JSONDecoder().decode(Svar.self, from: data)
        // Uten tilgang til rommets kalender svarer Google med «errors» og tom «busy» – det er ikke det samme som ledig
        // (gjennomgang 12.12.2026)
        guard let kal = svar.calendars[kalenderID], (kal.errors ?? []).isEmpty else {
            throw CalendarAPIError.server("Fikk ikke lest kalenderen til rommet.")
        }
        let lesIso = ISO8601DateFormatter()
        return (kal.busy ?? []).compactMap { t in
            guard let s = lesIso.date(from: t.start), let e = lesIso.date(from: t.end), e > s else { return nil }
            return DateInterval(start: s, end: e)
        }
    }

    // MARK: Hjelpere

    private static func sendUpdates(_ send: Bool) -> URLQueryItem {
        URLQueryItem(name: "sendUpdates", value: send ? "all" : "none")
    }

    private static func eventsPath(_ calendar: GCalendar) -> String {
        "/calendars/\(encode(calendar.calendarID))/events"
    }

    private static func decodeEvent(_ data: Data, in calendar: GCalendar) throws -> CalEvent {
        let dto = try JSONDecoder().decode(EventDTO.self, from: data)
        guard let event = event(dto, in: calendar) else {
            // Skrivingen er alt godtatt av Google. Lagre hva svaret inneholdt, så vi ser hvorfor (Tor 14.12.2026)
            let hva = "status \(dto.status ?? "-"), start \(dto.start == nil ? "mangler" : "finnes"), "
                + "slutt \(dto.end == nil ? "mangler" : "finnes")"
            KalenderFeil.logg("kalender-svar", "Google lagret, men svaret kunne ikke leses",
                              detaljer: ["kalender": calendar.name, "hendelse": dto.id, "svar": hva])
            throw CalendarAPIError.lagretUlest(hva)
        }
        return event
    }

    private static func event(_ dto: EventDTO, in calendar: GCalendar) -> CalEvent? {
        guard dto.status != "cancelled", let s = dto.start, let e = dto.end else { return nil }
        let allDay = s.dateTime == nil
        guard let start = parse(s), let end = parse(e) else { return nil }
        let attendees = (dto.attendees ?? []).compactMap { a -> Attendee? in
            guard let email = a.email else { return nil }
            return Attendee(email: email, name: a.displayName, status: a.responseStatus,
                            organizer: a.organizer ?? false, isSelf: a.isSelf ?? false)
        }
        var varsel: Int? = nil
        var paaminnelser: [Paaminnelse]? = nil
        if let r = dto.reminders, r.useDefault == false {
            varsel = (r.overrides ?? []).compactMap(\.minutes).min() ?? -1
            paaminnelser = (r.overrides ?? []).compactMap { o in
                o.minutes.map { Paaminnelse(metode: o.method ?? "popup", minutter: $0) }
            }
        }
        let video = dto.conferenceData?.entryPoints?.first { $0.entryPointType == "video" }?.uri.flatMap(Notattekst.trygg)
            ?? dto.hangoutLink.flatMap(Notattekst.trygg)
            ?? CalEvent.videoLenke([dto.location, dto.description])
        return CalEvent(id: calendar.id + "|" + dto.id,
                        calendarKey: calendar.id,
                        eventID: dto.id,
                        title: dto.summary ?? "(Uten tittel)",
                        start: start, end: end, allDay: allDay,
                        location: dto.location,
                        notes: dto.description,
                        recurringEventID: dto.recurringEventId,
                        attendees: attendees,
                        alertMinutes: varsel,
                        videoURL: video,
                        vedlegg: dto.attachments.map { liste in
                            liste.compactMap { a -> Vedlegg? in
                                guard let u = a.fileUrl.flatMap(Notattekst.trygg) else { return nil }
                                return Vedlegg(tittel: a.title ?? u.lastPathComponent, url: u, mimeType: a.mimeType,
                                               ikon: a.iconLink.flatMap(URL.init(string:)), fileId: a.fileId)
                            }
                        },
                        paaminnelser: paaminnelser)
    }

    private static func parse(_ t: TimeDTO) -> Date? {
        if let dt = t.dateTime {
            return iso.date(from: dt) ?? isoFraction.date(from: dt)
        }
        if let d = t.date { return dateOnly.date(from: d) }
        return nil
    }

    private static let iso: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    private static let isoFraction: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private static let dateOnly: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private static func encode(_ id: String) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return id.addingPercentEncoding(withAllowedCharacters: allowed) ?? id
    }

    /// Google tillater bare et visst antall spørringer per minutt per bruker. Rask rulling og synk fra Jobb
    /// ga «Quota exceeded … Queries per minute per user» (Tor 7.12.2026). Derfor: høyst fire spørringer
    /// samtidig, og ved «vent litt» fra Google prøves det på nytt etter 1, 2, 4 og 8 sekunder, som Google anbefaler.
    private static let port = GooglePort(plasser: 4)

    private static func request(_ accountID: UUID, path: String, query: [URLQueryItem] = [],
                                method: String = "GET", body: Data? = nil) async throws -> Data {
        var ventetid: UInt64 = 1
        while true {
            await port.inn()
            do {
                let svar = try await enSporring(accountID, path: path, query: query, method: method, body: body)
                await port.ut()
                return svar
            } catch CalendarAPIError.travel {
                await port.ut()
                guard ventetid <= 8 else { throw CalendarAPIError.travel }
                try await Task.sleep(nanoseconds: ventetid * 1_000_000_000 + UInt64.random(in: 0...500_000_000))
                ventetid *= 2
                continue
            } catch {
                await port.ut()
                throw error
            }
        }
    }

    private static func enSporring(_ accountID: UUID, path: String, query: [URLQueryItem],
                                   method: String, body: Data?) async throws -> Data {
        guard var components = URLComponents(string: base + path) else { throw CalendarAPIError.server("ugyldig adresse") }
        if !query.isEmpty { components.queryItems = query }
        guard let url = components.url else { throw CalendarAPIError.server("ugyldig adresse") }
        var request = URLRequest(url: url)
        request.httpMethod = method
        // Dårlig mobilnett skal ikke la kalenderen stå og vente et helt minutt (standard er 60 s)
        request.timeoutInterval = 20
        let token: String
        do {
            token = try await GoogleAuth.shared.accessToken(for: accountID)
        } catch GoogleAuthError.needsSignIn {
            throw CalendarAPIError.needsCalendarAccess
        }
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if let body {
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if (200..<300).contains(status) { return data }
        let text = String(data: data, encoding: .utf8) ?? ""
        if status == 401 || (status == 403 && (text.contains("insufficient") || text.contains("SCOPE"))) {
            throw CalendarAPIError.needsCalendarAccess
        }
        if status == 429 || (status == 403 && (text.contains("rateLimitExceeded") || text.contains("Quota exceeded")
                                                || text.contains("userRateLimitExceeded") || text.contains("RATE_LIMIT"))) {
            throw CalendarAPIError.travel
        }
        throw CalendarAPIError.server("HTTP \(status) " + String(text.prefix(160)))
    }
}

/// Slipper bare et visst antall spørringer til Google samtidig; resten venter i kø
actor GooglePort {
    private let plasser: Int
    private var iBruk = 0
    private var venter: [CheckedContinuation<Void, Never>] = []

    init(plasser: Int) { self.plasser = plasser }

    func inn() async {
        if iBruk < plasser { iBruk += 1; return }
        await withCheckedContinuation { venter.append($0) }
    }

    func ut() {
        if venter.isEmpty { iBruk -= 1 } else { venter.removeFirst().resume() }
    }
}
