import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Finner møter, avtaler og datoer i e-post. Claude Haiku (Edge-funksjonen brev-hendelse) avgjør fra 21.12.2026;
/// Apples innebygde språkmodell og vanlig datogjenkjenning brukes bare når Claude ikke er tilgjengelig.
enum EventDetector {
    /// Sjekker om et forslag alt står i kalenderen (samme dag og omtrent samme tid, eller samme navn). Settes av appen.
    @MainActor static var finnesIKalender: ((EventSuggestion) async -> String?)?

    static func detect(subject: String, body: String, sender: String, received: Date, vedlegg: String = "") async -> EventSuggestion? {
        // Svarlinjene («lør. 12. des. 2026 kl. 20:20 skrev Cato Berg:», «Sendt: …») tas ut før modellen leser:
        // de er når noen sendte e-post, aldri møtet (Tor 17.12.2026: «Kan vi låne lokal lørdag 23/1» ble
        // foreslått som søndag 12. desember – datoen fra svarlinja)
        let body = utenSvarlinjer(body)
        guard var funnet = await finn(subject: subject, body: body, sender: sender, received: received, vedlegg: vedlegg) else { return nil }
        // Datoen må stå i teksten (eller være «i morgen», «lørdag» o.l.). Gjør den ikke det, har modellen
        // funnet på den: bruk vanlig datogjenkjenning i stedet, som leser «23/1 fra 12:00-17:00» riktig.
        if !datoenStår(funnet.start, i: subject + "\n" + body + "\n" + vedlegg) {
            guard let reserve = detectWithDataDetector(subject: subject, body: body) else { return nil }
            funnet = EventSuggestion(title: funnet.title, start: reserve.start, end: reserve.end,
                                     allDay: reserve.allDay, location: funnet.location, iKalenderen: nil)
        }
        // Sendetidspunktet er aldri møtetiden: et forslag med klokkeslett innen en halvtime fra når e-posten
        // ble sendt, er nesten alltid tiden fra en videresendt e-post eller en svarlinje («Kari · 8. des. 13:34»).
        // (Tor 8.12.2026: en skannet regning ble foreslått som «Konferanse» kl. 13:34.)
        if !funnet.allDay, abs(funnet.start.timeIntervalSince(received)) < 30 * 60 { return nil }
        return funnet
    }

    /// Tekst uten linjene som sier hvem som skrev når (svar og videresendinger). Selve teksten i den
    /// siterte e-posten står igjen, så datoen fra den første e-posten i samtalen fortsatt kan brukes.
    static func utenSvarlinjer(_ tekst: String) -> String {
        let hode = try? NSRegularExpression(pattern:
            #"^\s*>*\s*(fra|from|sendt|sent|dato|date|til|to|kopi|cc|emne|subject)\s*:"#, options: [.caseInsensitive])
        let skrev = try? NSRegularExpression(pattern: #"(skrev|wrote|schrieb|a écrit)[^\n]{0,120}:\s*$"#, options: [.caseInsensitive])
        let brevLinje = try? NSRegularExpression(pattern: #"·\s*\d{1,2}\.\s*[a-zæøå]{3,}\.?\s+\d{1,2}[:.]\d{2}\s*$"#, options: [.caseInsensitive])
        // Hodelinjer fjernes bare når de står i et hode som starter med Fra:/Sendt:. «Dato: torsdag 14. januar»
        // på egen linje i en innkalling er selve datoen og skal stå (feiljakt 20.12.2026).
        let start = try? NSRegularExpression(pattern: #"^\s*>*\s*\**(fra|from|sendt|sent)\**\s*:"#, options: [.caseInsensitive])
        var iHode = false
        var ut: [String] = []
        for linje in tekst.components(separatedBy: "\n") {
            let r = NSRange(linje.startIndex..., in: linje)
            if start?.firstMatch(in: linje, range: r) != nil { iHode = true; continue }
            if iHode, hode?.firstMatch(in: linje, range: r) != nil { continue }
            iHode = false
            if skrev?.firstMatch(in: linje, range: r) != nil || brevLinje?.firstMatch(in: linje, range: r) != nil { continue }
            ut.append(linje)
        }
        return ut.joined(separator: "\n")
    }

    /// Står dagen i teksten? «23/1», «23.1», «23. januar», «23 jan», «2027-01-23», eller et ord som peker
    /// på en dag uten dato («i morgen», «lørdag», «neste uke») – da kan modellen ha regnet den ut.
    static func datoenStår(_ dato: Date, i tekst: String) -> Bool {
        let t = tekst.lowercased()
        let relative = ["i dag", "i morgen", "i overmorgen", "neste uke", "denne uken", "mandag", "tirsdag", "onsdag",
                        "torsdag", "fredag", "lørdag", "søndag", "today", "tomorrow", "monday", "tuesday", "wednesday",
                        "thursday", "friday", "saturday", "sunday", "next week"]
        let k = CalendarMath.cal.dateComponents([.year, .month, .day], from: dato)
        guard let d = k.day, let m = k.month, let y = k.year else { return true }
        let måneder = ["januar", "februar", "mars", "april", "mai", "juni", "juli", "august", "september", "oktober", "november", "desember"]
        let engelsk = ["january", "february", "march", "april", "may", "june", "july", "august", "september", "october", "november", "december"]
        let mnd = måneder[m - 1], eng = engelsk[m - 1]
        let dd = String(format: "%02d", d), mm = String(format: "%02d", m)
        let mønstre = [
            #"(?<!\d)0?\#(d)\s*[./-]\s*0?\#(m)(?!\d)"#,                         // 23/1, 23.01, 23-1
            #"(?<!\d)0?\#(d)\.?\s+(\#(mnd.prefix(3))|\#(eng.prefix(3)))"#,         // 23. jan, 23 januar
            #"(\#(eng.prefix(3)))[a-z]*\.?\s+0?\#(d)(?!\d)"#,                    // January 23
            #"\#(y)-\#(mm)-\#(dd)"#,
        ]
        if mønstre.contains(where: { t.range(of: $0, options: .regularExpression) != nil }) { return true }
        // Uten dato i teksten: godta bare når teksten selv peker på en dag med ord
        let harDato = t.range(of: #"(?<!\d)\d{1,2}\s*[./]\s*\d{1,2}(?!\d)|(?<!\d)\d{1,2}\.?\s+(jan|feb|mar|apr|mai|may|jun|jul|aug|sep|okt|oct|nov|des|dec)"#,
                              options: .regularExpression) != nil
        return !harDato && relative.contains(where: t.contains)
    }

    /// Kan e-posten handle om et møte? Gratis sjekk på enheten før Claude får den: står det en dato
    /// («5. januar», «23/1», «2027-01-23») eller en dag med ord («tirsdag», «i morgen»), eller har den PDF-vedlegg?
    /// Uten noe av dette sendes den ikke til Claude.
    static func kanHaMote(subject: String, body: String, vedlegg: String) -> Bool {
        if !vedlegg.isEmpty { return true }
        let t = (subject + "\n" + utenSvarlinjer(body)).lowercased()
        let dato = #"(?<!\d)\d{1,2}\s*[./]\s*\d{1,2}(?!\d)|(?<!\d)\d{1,2}\.?\s+(jan|feb|mar|apr|mai|may|jun|jul|aug|sep|okt|oct|nov|des|dec)|(january|february|march|april|may|june|july|august|september|october|november|december)\s+\d{1,2}|\d{4}-\d{2}-\d{2}"#
        if t.range(of: dato, options: .regularExpression) != nil { return true }
        let dager = ["i dag", "i morgen", "i overmorgen", "neste uke", "denne uken", "mandag", "tirsdag", "onsdag",
                     "torsdag", "fredag", "lørdag", "søndag", "today", "tomorrow", "monday", "tuesday", "wednesday",
                     "thursday", "friday", "saturday", "sunday", "next week"]
        return dager.contains(where: t.contains)
    }

    private static func finn(subject: String, body: String, sender: String, received: Date, vedlegg: String) async -> EventSuggestion? {
        // Claude Haiku avgjør om e-posten foreslår et møte (Tor 21.12.2026). Apples språkmodell på enheten fant
        // «Møte med Odin Ihlen 5. januar kl. 12:00, Oslo Kongressenter» i «… ikke kommer tilbake før 5. januar» –
        // klokkeslett og sted var kopiert fra eksempelet i instruksen. Den gratis sjekken over bestemmer bare om
        // Claude får e-posten. Er Claude ikke tilgjengelig (ingen innlogging, nett eller kvote), brukes enheten som før.
        guard kanHaMote(subject: subject, body: body, vedlegg: vedlegg) else { return nil }
        let (funnet, tilgjengelig) = await HendelseAI.finn(subject: subject, body: body, vedlegg: vedlegg,
                                                         sender: sender, received: received)
        if tilgjengelig { return funnet }
        let text = String((body + (vedlegg.isEmpty ? "" : "\n\nVedlegg:\n" + vedlegg)).prefix(3500))
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            if case .available = SystemLanguageModel.default.availability {
                return await detectWithModel(subject: subject, body: text, sender: sender, received: received)
            }
        }
        #endif
        return detectWithDataDetector(subject: subject, body: text)
    }

    // MARK: Apple Intelligence

    #if canImport(FoundationModels)
    @available(iOS 26.0, *)
    private static func detectWithModel(subject: String, body: String, sender: String, received: Date) async -> EventSuggestion? {
        let day = DateFormatter()
        day.locale = Locale(identifier: "nb_NO")
        day.dateFormat = "EEEE d. MMMM yyyy (yyyy-MM-dd)"

        let instructions = """
        Du leser e-poster for en person og finner ut om e-posten foreslår, avtaler eller inviterer til \
        et konkret møte, en avtale eller en hendelse på en bestemt dag. Det gjelder også konferanser, \
        forum, seminarer, kurs, samlinger og arrangementer som e-posten inviterer til eller kunngjør med \
        dato, selv om e-posten ser ut som en invitasjon fra en arrangør eller en e-postliste \
        (f.eks. «Jernbaneforum arrangeres på Oslo Kongressenter 3. mars 2027» → found = true, hele dagen). \
        Svar found = false for ren reklame for varer, salg og tilbud, kvitteringer, fakturaer, \
        forfallsdatoer, påmeldingsfrister alene og datoer som allerede har vært. \
        Sendedatoen er aldri møtedatoen i seg selv – bruk bare en dato som står i teksten. \
        Tidspunkter i videresendte e-poster og svarlinjer («Fra: …», «Sendt: …», «Kari · 8. des. 13:34») er når noen sendte e-post, aldri et møte, \
        og adresser i signaturer er aldri et møtested. Regn ut riktig dato ut fra når e-posten ble sendt (f.eks. «tirsdag» = førstkommende tirsdag etter sendedatoen). \
        Gjett aldri et klokkeslett: står det ikke i teksten, la time være tom. \
        Er e-posten et svar, gjelder datoen og tiden fra den opprinnelige forespørselen lenger ned i teksten \
        («Kan vi låne lokalet lørdag 23/1 fra 12:00-17:00?» besvart med «Ja, det er booket» → 23. januar kl. 12:00, 5 timer), \
        med mindre svaret tydelig flytter avtalen til en annen dag.
        """
        let prompt = """
        E-posten ble sendt \(day.string(from: received)).
        Fra: \(sender)
        Emne: \(subject)

        \(body)
        """
        do {
            let session = LanguageModelSession(instructions: instructions)
            let response = try await session.respond(to: prompt, generating: DetectedEvent.self)
            return convert(response.content, subject: subject)
        } catch {
            return detectWithDataDetector(subject: subject, body: body)
        }
    }

    @available(iOS 26.0, *)
    private static func convert(_ e: DetectedEvent, subject: String) -> EventSuggestion? {
        guard e.found else { return nil }
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.timeZone = .current
        df.dateFormat = "yyyy-MM-dd"
        guard let day = df.date(from: e.date.trimmingCharacters(in: .whitespaces)) else { return nil }

        var start = day
        var allDay = true
        let parts = e.time.trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: ".", with: ":")
            .split(separator: ":").compactMap { Int($0) }
        if let hour = parts.first, (0..<24).contains(hour) {
            let minute = parts.count > 1 ? min(max(parts[1], 0), 59) : 0
            start = CalendarMath.cal.date(bySettingHour: hour, minute: minute, second: 0, of: day) ?? day
            allDay = false
        }
        let minutes = (15...(12 * 60)).contains(e.durationMinutes) ? e.durationMinutes : 60
        let end = allDay ? start : start.addingTimeInterval(Double(minutes) * 60)

        // Ikke foreslå ting som allerede har vært
        let finished = allDay ? CalendarMath.add(.day, 1, to: start) : end
        guard finished > Date() else { return nil }

        let title = e.title.trimmingCharacters(in: .whitespacesAndNewlines)
        return EventSuggestion(title: title.isEmpty ? subject : title,
                               start: start, end: end, allDay: allDay,
                               location: e.location.trimmingCharacters(in: .whitespacesAndNewlines))
    }
    #endif

    // MARK: Reserve: vanlig datogjenkjenning

    private static func detectWithDataDetector(subject: String, body: String) -> EventSuggestion? {
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue) else { return nil }
        let text = subject + "\n" + body
        let ns = text as NSString
        let now = Date()
        for match in detector.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            guard let date = match.date, date > now, date < now.addingTimeInterval(365 * 86400) else { continue }
            // Bare treff som har et klokkeslett – ellers blir det for mange falske forslag (forfallsdatoer o.l.)
            let found = ns.substring(with: match.range).lowercased()
            if found.contains(":") || found.contains("kl") {
                let duration = match.duration > 0 ? match.duration : 3600
                return EventSuggestion(title: subject, start: date, end: date.addingTimeInterval(duration),
                                       allDay: false, location: "")
            }
            // Uten klokkeslett: bare når teksten rundt handler om et arrangement (konferanse, forum, seminar …)
            let rundt = ns.substring(with: NSRange(location: max(0, match.range.location - 200),
                                                   length: min(ns.length - max(0, match.range.location - 200), match.range.length + 400))).lowercased()
            let arrangement = ["konferanse", "forum", "seminar", "arrangeres", "samling", "landsmøte", "årsmøte", "kurs ", "festival", "jubileum"]
            if arrangement.contains(where: rundt.contains) {
                let dag = CalendarMath.cal.startOfDay(for: date)
                return EventSuggestion(title: subject, start: dag, end: dag, allDay: true, location: "")
            }
        }
        return nil
    }
}

#if canImport(FoundationModels)
@available(iOS 26.0, *)
@Generable
struct DetectedEvent {
    @Guide(description: "true hvis e-posten foreslår, avtaler, inviterer til eller kunngjør et konkret møte, en avtale, en konferanse eller et arrangement på en bestemt dag")
    var found: Bool
    @Guide(description: "Kort tittel til kalenderen på norsk, f.eks. «Møte med Kari Hansen»")
    var title: String
    @Guide(description: "Datoen i formatet yyyy-MM-dd")
    var date: String
    @Guide(description: "Starttid i formatet HH:mm, eller tom tekst hvis det gjelder hele dagen eller klokkeslett ikke er nevnt")
    var time: String
    @Guide(description: "Varighet i minutter, 60 hvis ukjent")
    var durationMinutes: Int
    @Guide(description: "Sted eller møterom, eller tom tekst")
    var location: String
}
#endif
