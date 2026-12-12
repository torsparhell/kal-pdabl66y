import Foundation
import CoreTransferable
import UniformTypeIdentifiers

/// «Del» på en hendelse sender en ekte kalenderfil (Tor 12.12.2026, designvalg fra feiljakten):
/// «Styremøte.ics» med tittel, start, slutt, sted og notat, som mottakeren kan trykke på for å legge
/// hendelsen i sin kalender – ikke bare tekst. Fila lages først når noe faktisk deles.
/// Deltakere og varsler tas ikke med (ingen invitasjon). Brukes på iPhone og Mac, i Almanakk og Brevs kalender.
struct Kalenderdeling: Transferable, Sendable {
    let event: CalEvent

    /// Filnavnet etter tittelen, uten tegn som ikke kan stå i et filnavn
    var filnavn: String {
        let ulovlig = CharacterSet(charactersIn: "/\\:*?\"<>|\n\r\t")
        let renset = event.title.components(separatedBy: ulovlig).joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let navn = renset.isEmpty ? "Hendelse" : String(renset.prefix(80))
        return navn + ".ics"
    }

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .calendarEvent) { deling in
            SentTransferredFile(try deling.lagFil())
        }
        .suggestedFileName { $0.filnavn }
    }

    /// Skriver fila i en egen midlertidig mappe, så navnet blir nøyaktig tittelen
    func lagFil() throws -> URL {
        let mappe = FileManager.default.temporaryDirectory
            .appendingPathComponent("Kalenderfiler", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: mappe, withIntermediateDirectories: true)
        let fil = mappe.appendingPathComponent(filnavn)
        try Data(Self.ics(for: event).utf8).write(to: fil, options: .atomic)
        return fil
    }

    /// Kalenderteksten (RFC 5545): én VEVENT med tittel, tid, sted og notat
    static func ics(for e: CalEvent) -> String {
        var linjer = [
            "BEGIN:VCALENDAR",
            "VERSION:2.0",
            "PRODID:-//Sparhell//Almanakk//NO",
            "CALSCALE:GREGORIAN",
            "METHOD:PUBLISH",
            "BEGIN:VEVENT",
            "UID:\(e.eventID)-delt@sparhell.no",
            "DTSTAMP:\(utc(Date()))",
        ]
        if e.allDay {
            // Sluttdagen i fila er dagen etter den siste, slik den også er hos Google
            let slutt = e.end > e.start ? e.end : CalendarMath.add(.day, 1, to: e.start)
            linjer.append("DTSTART;VALUE=DATE:\(dag(e.start))")
            linjer.append("DTEND;VALUE=DATE:\(dag(slutt))")
        } else {
            linjer.append("DTSTART:\(utc(e.start))")
            linjer.append("DTEND:\(utc(e.end > e.start ? e.end : e.start.addingTimeInterval(3600)))")
        }
        linjer.append("SUMMARY:\(tekst(e.title))")
        if let sted = e.location, !sted.isEmpty { linjer.append("LOCATION:\(tekst(sted))") }
        if let notat = e.notes, !notat.isEmpty { linjer.append("DESCRIPTION:\(tekst(notat))") }
        linjer.append("END:VEVENT")
        linjer.append("END:VCALENDAR")
        return linjer.map(brett).joined(separator: "\r\n") + "\r\n"
    }

    /// Tidspunkt i UTC: 20261212T170000Z
    private static func utc(_ d: Date) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC") ?? .current
        let c = cal.dateComponents([.year, .month, .day, .hour, .minute, .second], from: d)
        return String(format: "%04d%02d%02dT%02d%02d%02dZ", c.year ?? 0, c.month ?? 0, c.day ?? 0,
                      c.hour ?? 0, c.minute ?? 0, c.second ?? 0)
    }

    /// Dato for heldagshendelser, i kalenderens egen tidssone: 20261212
    private static func dag(_ d: Date) -> String {
        let c = CalendarMath.cal.dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d%02d%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// Tekstverdier: \ ; , og linjeskift må skrives om
    private static func tekst(_ s: String) -> String {
        s.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: ";", with: "\\;")
            .replacingOccurrences(of: ",", with: "\\,")
            .replacingOccurrences(of: "\r\n", with: "\\n")
            .replacingOccurrences(of: "\n", with: "\\n")
            .replacingOccurrences(of: "\r", with: "\\n")
    }

    /// Lange linjer brettes etter 75 byte; fortsettelsen starter med et mellomrom
    private static func brett(_ linje: String) -> String {
        var ut = ""
        var bytes = 0
        for tegn in linje {
            let n = String(tegn).utf8.count
            if bytes + n > 75 {
                ut += "\r\n "
                bytes = 1
            }
            ut.append(tegn)
            bytes += n
        }
        return ut
    }
}
