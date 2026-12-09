import Foundation

// Står møtet alt i kalenderen din? Én sjekk for hele Brev (iPhone og Mac): uka under invitasjonen,
// invitasjonskortet og kalenderforslagene bruker denne (Tor 7.12.2026).

enum KalenderTreff {
    /// Hendelsen i dine egne kalendere som er samme møte – ordrett, eller lagt inn for hånd med et litt annet navn.
    /// Samme dag og tid som overlapper, og navnet likt, det ene inneholder det andre eller de deler de fleste ordene.
    /// Samme start og slutt regnes også som samme møte. Delte kalendere (f.eks. «Leder Foreningen») teller ikke.
    @MainActor
    static func finn(tittel: String, start: Date, slutt: Date, heleDagen: Bool, i calendar: CalendarStore) -> CalEvent? {
        let cal = CalendarMath.cal
        var day = cal.startOfDay(for: start)
        let last = cal.startOfDay(for: max(start, heleDagen ? slutt.addingTimeInterval(-1) : slutt))
        var best: (CalEvent, Int)?
        while day <= last {
            for e in calendar.events(on: day) where calendar.isOwn(e.calendarKey) {
                let overlaps = heleDagen || e.allDay ? cal.isDate(e.start, inSameDayAs: start) || (e.start < slutt && e.end > start)
                                                     : (e.start < slutt && e.end > start)
                guard overlaps else { continue }
                let score = likhet(tittel, e.title)
                    + (abs(e.start.timeIntervalSince(start)) < 60 && abs(e.end.timeIntervalSince(slutt)) < 60 ? 2 : 0)
                if score >= 2, score > (best?.1 ?? 0) { best = (e, score) }
            }
            day = cal.date(byAdding: .day, value: 1, to: day) ?? last.addingTimeInterval(1)
        }
        return best?.0
    }

    /// 3 = samme navn, 2 = det ene inneholder det andre eller de fleste ordene er like, 0 = ulike
    static func likhet(_ a: String, _ b: String) -> Int {
        // «VS: Møte …» fra en videresendt invitasjon er samme møte som «Møte …» (Tor 9.12.2026)
        func words(_ s: String) -> [String] {
            Emne.rent(s).lowercased().folding(options: .diacriticInsensitive, locale: Locale(identifier: "nb_NO"))
                .components(separatedBy: CharacterSet.alphanumerics.inverted).filter { $0.count > 1 }
        }
        let wa = words(a), wb = words(b)
        guard !wa.isEmpty, !wb.isEmpty else { return 0 }
        let ja = wa.joined(separator: " "), jb = wb.joined(separator: " ")
        if ja == jb { return 3 }
        if (ja.count >= 4 && jb.contains(ja)) || (jb.count >= 4 && ja.contains(jb)) { return 2 }
        let sa = Set(wa), sb = Set(wb)
        let common = Double(sa.intersection(sb).count)
        return common / Double(min(sa.count, sb.count)) >= 0.6 ? 2 : 0
    }
}

extension Invitation {
    /// Møtet slik det alt står i kalenderen din, om det gjør det
    @MainActor
    func iKalenderen(_ calendar: CalendarStore) -> CalEvent? {
        guard !isCancelled else { return nil }
        return KalenderTreff.finn(tittel: title, start: start, slutt: end, heleDagen: allDay, i: calendar)
    }

    /// Svaret ditt slik Google Kalender har det (du kan ha svart der, eller i en annen e-postapp)
    @MainActor
    func kalenderSvar(_ calendar: CalendarStore) -> Response? {
        guard let meg = iKalenderen(calendar)?.attendees.first(where: \.isSelf) else { return nil }
        switch meg.status {
        case "accepted": return .accepted
        case "tentative": return .tentative
        case "declined": return .declined
        default: return nil
        }
    }
}
