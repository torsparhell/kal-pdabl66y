// FELLES KALENDER (felles/Kalender) – se felles/README.md.
import SwiftUI
import Felles

/// Det Tor har skrevet i hendelsesskjemaet, lagret mens han skriver (feiljakt gk-felles-1-5). Drepes appen, eller lukkes
/// skjemaet uten at han valgte det (en lenke fra widgeten, et krasj), kommer teksten tilbake neste gang han åpner en ny
/// hendelse eller redigerer den samme. «Avbryt» forkaster (Tor 12.12.2026), og «Lagre» rydder. Én kladd om gangen.
struct Hendelseskladd: Codable, Equatable {
    var nokkel: String
    var lagret: Date
    /// Slik hendelsen var da skjemaet ble åpnet. Er den endret et annet sted siden, brukes ikke kladden.
    var grunnlag: Felt?
    var felt: Felt
    var kalender: String

    struct Felt: Codable, Equatable {
        var title: String, location: String, notes: String
        var start: Date, end: Date
        var allDay: Bool
        var recurrence: RecurrenceRule?
        var attendees: [Attendee]
        var alertMinutes: Int?
        var vedlegg: [Vedlegg]?

        init(_ d: EventDraft) {
            title = d.title; location = d.location; notes = d.notes
            start = d.start; end = d.end; allDay = d.allDay
            // Regelen til en serie hentes fra Google etter at skjemaet er åpnet, og er derfor ikke med for en serie
            recurrence = d.existing?.recurring == true ? nil : d.recurrence
            attendees = d.attendees; alertMinutes = d.alertMinutes; vedlegg = d.vedlegg
        }
    }

    static func nokkel(for d: EventDraft) -> String { d.existing?.id ?? "ny" }

    /// Noe er skrevet eller endret. `apnet` er skjemaet slik det var da det ble åpnet.
    static func erEndret(_ d: EventDraft, fra apnet: EventDraft) -> Bool {
        if d.existing != nil { return Felt(d) != Felt(apnet) }
        func tomt(_ s: String) -> Bool { s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        return !(tomt(d.title) && tomt(d.location) && tomt(d.notes) && d.attendees.isEmpty)
    }

    /// Utkastet med kladden lagt inn, eller nil når kladden ikke hører til dette skjemaet
    func brukt(i d: EventDraft, naa: Date = Date()) -> EventDraft? {
        guard nokkel == Self.nokkel(for: d), naa.timeIntervalSince(lagret) < 24 * 3600 else { return nil }
        if d.existing == nil {
            // Bare et tomt skjema fylles: et forslag fra en e-post eller en kopi av en hendelse har sin egen tekst
            guard !Self.erEndret(d, fra: d) else { return nil }
        } else {
            guard grunnlag == Felt(d) else { return nil }
        }
        var ut = d
        ut.title = felt.title; ut.location = felt.location; ut.notes = felt.notes
        ut.start = felt.start; ut.end = felt.end; ut.allDay = felt.allDay
        if d.existing?.recurring != true { ut.recurrence = felt.recurrence }
        ut.attendees = felt.attendees; ut.alertMinutes = felt.alertMinutes; ut.vedlegg = felt.vedlegg
        return ut
    }
}

/// Kladden på disk (lest én gang) og i minnet
@MainActor
enum Hendelseskladder {
    private static var lest = false
    private static var sist: Hendelseskladd?

    private static var fil: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("hendelseskladd.json")
    }

    static func hent(for d: EventDraft) -> (draft: EventDraft, kalender: String)? {
        if !lest {
            lest = true
            sist = (try? Data(contentsOf: fil)).flatMap { try? JSONDecoder().decode(Hendelseskladd.self, from: $0) }
        }
        guard let k = sist, let ut = k.brukt(i: d) else { return nil }
        return (ut, k.kalender)
    }

    static func lagre(_ k: Hendelseskladd) {
        lest = true
        if let s = sist, s.nokkel == k.nokkel, s.felt == k.felt, s.kalender == k.kalender { return }
        sist = k
        guard let data = try? JSONEncoder().encode(k) else { return }
        #if os(iOS)
        try? data.write(to: fil, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        #else
        try? data.write(to: fil, options: .atomic)
        #endif
    }

    static func glem(_ nokkel: String) {
        guard sist?.nokkel == nokkel else { return }
        sist = nil
        try? FileManager.default.removeItem(at: fil)
    }
}

/// Holder styr på kladden for ett åpent skjema. En klasse, så «ferdig» gjelder også for lagringen når arket lukkes.
@MainActor
final class Kladdvakt {
    private var ferdig = false
    private let vent = UtsattLagring(sekunder: 0.7)

    func endret(_ d: EventDraft, apnet: EventDraft, kalender: String) {
        guard !ferdig else { return }
        vent.snart("kladd") { [weak self] in self?.lagre(d, apnet: apnet, kalender: kalender) }
    }

    func lagre(_ d: EventDraft, apnet: EventDraft, kalender: String) {
        guard !ferdig else { return }
        vent.avbryt("kladd")
        let n = Hendelseskladd.nokkel(for: d)
        guard Hendelseskladd.erEndret(d, fra: apnet) else { Hendelseskladder.glem(n); return }
        Hendelseskladder.lagre(Hendelseskladd(nokkel: n, lagret: Date(), grunnlag: d.existing == nil ? nil : .init(apnet),
                                             felt: .init(d), kalender: kalender))
    }

    /// Tor trykket Lagre eller Avbryt
    func slutt(_ d: EventDraft) {
        ferdig = true
        vent.avbryt("kladd")
        Hendelseskladder.glem(Hendelseskladd.nokkel(for: d))
    }
}

extension View {
    /// Autolagring i hendelsesskjemaet (iPhone og Mac)
    func hendelseskladd(_ d: EventDraft, apnet: EventDraft, kalender: String, vakt: Kladdvakt, paa: Bool = true) -> some View {
        onChange(of: Hendelseskladd.Felt(d)) { _, _ in if paa { vakt.endret(d, apnet: apnet, kalender: kalender) } }
            .onChange(of: kalender) { _, ny in if paa { vakt.endret(d, apnet: apnet, kalender: ny) } }
            .lagreVedBortgang { if paa { vakt.lagre(d, apnet: apnet, kalender: kalender) } }
    }
}
