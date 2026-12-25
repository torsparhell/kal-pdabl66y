import Foundation

/// Brevs del av forslagene om å oppdatere en hendelse (felles/Kalender/Endringsforslag.swift, Tor 7.12.2026):
/// finner hendelsen e-posten handler om i dine egne kalendere, og det e-posten sier som ikke står der ennå.
/// Brukes av leseren på iPhone og Mac.
extension CalendarStore {
    /// nil = hendelsen står ikke i kalenderen, eller e-posten har ikke noe nytt om den
    func endringsforslag(_ s: EventSuggestion, item: MailItem, tekst: String) -> (forslag: Endringsforslag, hendelse: CalEvent)? {
        guard let e = samme(som: s), kanEndres(e), let kal = calendar(e.calendarKey) else { return nil }
        let endringer = Endringer.finn(i: e, forslagTittel: s.title, start: s.start, slutt: s.end, heleDagen: s.allDay,
                                       sted: s.location, tekst: tekst, emne: item.subject, fra: item.senderName)
        guard !endringer.isEmpty else { return nil }
        let f = Endringsforslag(eventID: e.eventID, kalenderID: kal.calendarID, hendelseTittel: e.title, start: e.start,
                                endringer: endringer, emne: item.subject, fra: item.senderName, itemID: item.id,
                                messageID: item.info.messageId?.description)
        return (f, e)
    }
}

extension Endringsforslag {
    /// Når kortet vises: er forslaget alt besvart (i Almanakk eller på den andre enheten)? Ellers lagres det, så
    /// Almanakk kan vise det. Gir true når det er besvart og kortet skal bort.
    static func sjekkOgLagre(_ f: Endringsforslag) async -> Bool {
        if await EndringsforslagLager.besvart(f) { return true }
        await EndringsforslagLager.lagre(f)
        return false
    }
}

extension NotificationManager {
    /// brev://epost?id=…&mid=… («Åpne e-posten» i Almanakk, Tor 7.12.2026): åpnes som et trykk på et varsel,
    /// så e-posten finnes også når den ikke er i lista ennå (og via Message-ID på den andre enheten).
    @MainActor @discardableResult
    func apne(_ url: URL) -> Bool {
        guard url.scheme == "brev", url.host() == "epost",
              let q = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems else { return false }
        let id = q.first { $0.name == "id" }?.value ?? ""
        let mid = q.first { $0.name == "mid" }?.value ?? ""
        guard !id.isEmpty || !mid.isEmpty else { return true }
        openMessageID = mid.isEmpty ? nil : mid
        openItemID = id.isEmpty ? mid : id
        return true
    }
}
