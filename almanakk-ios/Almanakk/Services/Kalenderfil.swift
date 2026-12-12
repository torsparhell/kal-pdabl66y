import Foundation

/// Kalenderfiler (.ics) åpnet fra Filer, Mail eller Finder (Tor 12.12.2026, skisse 11).
/// Leser den første hendelsen (VEVENT) i fila og gir et utkast til det vanlige skjemaet for ny hendelse,
/// så Tor ser tittel, tid, sted og kalender før noe lagres. Deltakere og varsler i fila tas ikke med:
/// ingen invitasjon sendes, og ingen påminnelse legges inn. Brukes av både iPhone og Mac.
enum Kalenderfil {
    static let feiltekst = "Fant ingen hendelse i kalenderfila."

    /// Leser fila og lager utkastet. nil når fila ikke kan leses eller ikke har noen hendelse.
    static func utkast(fra url: URL) -> EventDraft? {
        let tilgang = url.startAccessingSecurityScopedResource()
        defer { if tilgang { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url), data.count < 5_000_000 else { return nil }
        #if os(iOS)
        // iOS legger en kopi i appens egen innboks når fila åpnes fra en annen app: rydd kopien bort etter lesing.
        // Bare filer som ligger i appens egen mappe slettes – aldri originalen.
        let hjem = URL(fileURLWithPath: NSHomeDirectory()).resolvingSymlinksInPath().path
        let fil = url.resolvingSymlinksInPath()
        if fil.deletingLastPathComponent().lastPathComponent == "Inbox", fil.path.hasPrefix(hjem + "/") {
            try? FileManager.default.removeItem(at: url)
        }
        #endif
        guard let tekst = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else { return nil }
        return utkast(tekst: tekst)
    }

    /// Første VEVENT i kalenderteksten (RFC 5545)
    static func utkast(tekst: String) -> EventDraft? {
        // Linjer som starter med mellomrom eller tab er fortsettelse av linja over
        let samlet = tekst
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .replacingOccurrences(of: "\n ", with: "")
            .replacingOccurrences(of: "\n\t", with: "")
        var iHendelse = false
        /// Dybden i underdeler av hendelsen (VALARM har sin egen DESCRIPTION, som ikke er notatet)
        var under = 0
        var felt: [String: (param: [String: String], verdi: String)] = [:]
        for rå in samlet.components(separatedBy: "\n") {
            let linje = rå.trimmingCharacters(in: .whitespaces)
            let stor = linje.uppercased()
            if !iHendelse {
                if stor == "BEGIN:VEVENT" { iHendelse = true }
                continue
            }
            if stor.hasPrefix("BEGIN:") { under += 1; continue }
            if stor.hasPrefix("END:") {
                if under == 0 { break }
                under -= 1
                continue
            }
            guard under == 0, let kolon = verdiKolon(i: linje) else { continue }
            var deler = linje[..<kolon].split(separator: ";").map(String.init)
            guard !deler.isEmpty else { continue }
            let navn = deler.removeFirst().uppercased()
            var param: [String: String] = [:]
            for p in deler {
                let kv = p.split(separator: "=", maxSplits: 1).map(String.init)
                if kv.count == 2 { param[kv[0].uppercased()] = kv[1].trimmingCharacters(in: CharacterSet(charactersIn: "\"")) }
            }
            if felt[navn] == nil { felt[navn] = (param, String(linje[linje.index(after: kolon)...])) }
        }
        guard let startFelt = felt["DTSTART"], let start = dato(startFelt.verdi, param: startFelt.param) else { return nil }
        let heldags = startFelt.param["VALUE"]?.uppercased() == "DATE" || startFelt.verdi.count == 8

        var slutt = felt["DTEND"].flatMap { dato($0.verdi, param: $0.param) }
        if slutt == nil, let sek = felt["DURATION"].flatMap({ varighet($0.verdi) }) { slutt = start.addingTimeInterval(sek) }

        var ny: EventDraft
        if heldags {
            // I fila er sluttdagen dagen etter den siste; skjemaet viser den siste dagen
            let siste = slutt.map { CalendarMath.add(.day, -1, to: $0) } ?? start
            ny = EventDraft(start: start, end: max(start, siste), allDay: true)
        } else {
            let ferdig = slutt ?? start.addingTimeInterval(3600)
            ny = EventDraft(start: start, end: ferdig > start ? ferdig : start.addingTimeInterval(3600))
        }
        ny.title = felt["SUMMARY"].map { renTekst($0.verdi) } ?? ""
        ny.location = felt["LOCATION"].map { renTekst($0.verdi) } ?? ""
        ny.notes = felt["DESCRIPTION"].map { renTekst($0.verdi) } ?? ""
        // Ingen påminnelse legges inn (Tor: aldri påminnelser han ikke har bedt om). Kan endres i skjemaet.
        ny.alertMinutes = -1
        return ny
    }

    /// Kolonet som skiller navn og parametre fra verdien (ikke et kolon inne i en parameter i hermetegn)
    private static func verdiKolon(i linje: String) -> String.Index? {
        var iHermetegn = false
        for i in linje.indices {
            if linje[i] == "\"" { iHermetegn.toggle() }
            if linje[i] == ":" && !iHermetegn { return i }
        }
        return nil
    }

    private static func dato(_ verdi: String, param: [String: String]) -> Date? {
        let v = verdi.trimmingCharacters(in: .whitespaces)
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        if v.count == 8 {
            // Heldags: datoen gjelder der Tor er
            f.dateFormat = "yyyyMMdd"
            f.timeZone = CalendarMath.cal.timeZone
            return f.date(from: v)
        }
        if v.uppercased().hasSuffix("Z") {
            f.timeZone = TimeZone(identifier: "UTC")
            f.dateFormat = "yyyyMMdd'T'HHmmss"
            return f.date(from: String(v.dropLast()))
        }
        f.timeZone = param["TZID"].flatMap(tidssone(_:)) ?? CalendarMath.cal.timeZone
        f.dateFormat = "yyyyMMdd'T'HHmmss"
        return f.date(from: v)
    }

    /// Outlook bruker Windows-navn på tidssoner («W. Europe Standard Time»)
    private static func tidssone(_ navn: String) -> TimeZone? {
        if let tz = TimeZone(identifier: navn) { return tz }
        let windows = ["W. Europe Standard Time": "Europe/Oslo", "Romance Standard Time": "Europe/Paris",
                       "Central Europe Standard Time": "Europe/Budapest", "Central European Standard Time": "Europe/Warsaw",
                       "GMT Standard Time": "Europe/London", "FLE Standard Time": "Europe/Helsinki", "UTC": "UTC"]
        return windows[navn].flatMap { TimeZone(identifier: $0) }
    }

    /// «PT1H30M», «P1D», «P1W» til sekunder. nil når teksten ikke er en varighet.
    private static func varighet(_ verdi: String) -> TimeInterval? {
        let v = verdi.trimmingCharacters(in: .whitespaces).uppercased()
        guard v.hasPrefix("P") else { return nil }
        var sek: TimeInterval = 0
        var tall = ""
        var iTid = false
        for tegn in v.dropFirst() {
            if tegn == "T" { iTid = true; continue }
            if tegn.isNumber { tall.append(tegn); continue }
            guard let n = Double(tall) else { return nil }
            tall = ""
            switch tegn {
            case "W": sek += n * 7 * 86400
            case "D": sek += n * 86400
            case "H": sek += n * 3600
            case "M": if iTid { sek += n * 60 } else { return nil }
            case "S": sek += n
            default: return nil
            }
        }
        return sek > 0 ? sek : nil
    }

    /// Tar bort kalenderfilas skråstrek-koder: \n blir linjeskift, \, og \; blir tegnet selv
    private static func renTekst(_ s: String) -> String {
        var ut = ""
        var kode = false
        for tegn in s {
            if kode {
                ut.append(tegn == "n" || tegn == "N" ? "\n" : tegn)
                kode = false
            } else if tegn == "\\" {
                kode = true
            } else {
                ut.append(tegn)
            }
        }
        return ut.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
