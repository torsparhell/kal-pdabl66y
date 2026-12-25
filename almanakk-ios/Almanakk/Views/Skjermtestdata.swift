import SwiftUI
import Felles

struct SkjermtestArk: Identifiable { let id = UUID(); let innhold: AnyView }

/// Oppdiktede data til skjermbilderunden 25.12.2026. Bare i grenen skjermbilder/almanakk.
@MainActor
enum Skjermtestdata {
    enum Handling { case ingen, kort(CalEvent), dag(Date), rull(Date), ny(EventDraft), sok, sett, innstillinger, ark(AnyView) }

    static let a = UUID(uuidString: "00000000-0000-0000-0000-0000000000A1")!
    static let b = UUID(uuidString: "00000000-0000-0000-0000-0000000000B2")!
    static var n: String { Skjermtest.navn }

    static func start() {
        if let id = Bundle.main.bundleIdentifier { UserDefaults.standard.removePersistentDomain(forName: id) }
        let mappe = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.removeItem(at: mappe)
        URLProtocol.registerClass(SkjermtestIngenNett.self)
        GoogleAuth.oppsett = GoogleOppsett(scopes: "", utgattTekst: "Google-innloggingen har gått ut.", refreshToken: { _ in nil })
        let d = UserDefaults.standard
        if n.hasPrefix("liste") { d.set(true, forKey: "almanakkListeKnapp"); d.set("liste", forKey: "almanakkVisning"); d.set(dag(0).timeIntervalSince1970, forKey: "almanakkListeDag") }
        if n == "maned-knapper" { d.set(true, forKey: "almanakkListeKnapp"); d.set(false, forKey: "almanakkFlytendeIDag") }
        if n == "maned-vaktslutt" { d.set("heleTeksten", forKey: "kalenderVaktslutt") }
        if n == "maned-kant-av" { d.set(false, forKey: "kalenderMaanedTilKanten") }
        if n.hasPrefix("dag-tidslinje") || n == "indre-tidslinje" { d.set(true, forKey: "dagTidslinje") }
    }

    nonisolated static func dag(_ i: Int) -> Date { CalendarMath.add(.day, i, to: CalendarMath.cal.startOfDay(for: Date())) }
    nonisolated static func kl(_ i: Int, _ t: Int, _ m: Int = 0) -> Date { CalendarMath.cal.date(bySettingHour: t, minute: m, second: 0, of: dag(i))! }
    /// Mandag denne uka som dagnummer
    static var man: Int { CalendarMath.cal.dateComponents([.day], from: dag(0), to: CalendarMath.monday(of: Date())).day! }

    static func k(_ konto: UUID, _ id: String) -> String { konto.uuidString + "|" + id }
    static let kalendere: [GCalendar] = [
        GCalendar(accountID: a, calendarID: "ola@example.com", name: "ola@example.com", colorHex: "#4285F4", writable: true, primary: true),
        GCalendar(accountID: a, calendarID: "jobb", name: "Tor jobbkalender", colorHex: "#F4511E", writable: true, primary: false),
        GCalendar(accountID: a, calendarID: "trening", name: "Trening", colorHex: "#0B8043", writable: true, primary: false),
        GCalendar(accountID: a, calendarID: "familie", name: "Familien Nordmann – felles planer, ferier og bursdager", colorHex: "#8E24AA", writable: true, primary: false),
        GCalendar(accountID: a, calendarID: "gul", name: "Hyttedugnad", colorHex: "#F6BF26", writable: true, primary: false),
        GCalendar(accountID: a, calendarID: "fri", name: "Helligdager i Norge", colorHex: "#616161", writable: false, primary: false),
        GCalendar(accountID: b, calendarID: "kasserer@example.com", name: "Kasserer", colorHex: "#D50000", writable: true, primary: true),
        GCalendar(accountID: b, calendarID: "rom1@example.com", name: "Møterom stort", colorHex: "#039BE5", writable: true, primary: false),
        GCalendar(accountID: b, calendarID: "rom2@example.com", name: "Møterom lite i andre etasje", colorHex: "#33B679", writable: true, primary: false),
        GCalendar(accountID: b, calendarID: "eksempel@oslo.lokmann.no", name: "Nestleder", colorHex: "#795548", writable: true, primary: false)
    ]
    static let P = k(a, "ola@example.com"), J = k(a, "jobb"), T = k(a, "trening"), F = k(a, "familie"), G = k(a, "gul"), H = k(a, "fri")
    static let K = k(b, "kasserer@example.com"), R1 = k(b, "rom1@example.com"), N = k(b, "eksempel@oslo.lokmann.no")

    private static var teller = 0
    static func e(_ kal: String, _ t: String, _ s: Date, _ sl: Date, hel: Bool = false, sted: String? = nil, notat: String? = nil, id: String? = nil, serie: String? = nil) -> CalEvent {
        teller += 1
        let i = id ?? "t\(teller)"
        return CalEvent(id: kal + "|" + i, calendarKey: kal, eventID: i, title: t, start: s, end: sl, allDay: hel, location: sted, notes: notat, recurringEventID: serie)
    }
    static let lang = "Planleggingsmøte om vårens fagdager, budsjett og fordeling av oppgaver i arbeidsgruppa (digitalt)"

    static let invitasjon: CalEvent = {
        var x = e(P, lang, kl(1, 10), kl(1, 12, 30), sted: "Kulturhuset, store sal i tredje etasje, Eksempelgata 123, 0123 Storby",
                  notat: "Hei!<br>Vi går gjennom planen for våren, budsjettet og hvem som gjør hva. Ta gjerne med forslag til foredragsholdere.<br>Sakspapirene ligger her: <a href=\"https://www.example.com/dokumenter/moter/januar/sakspapirer\">Sakspapirer</a><br>Lunsj serveres kl. 11:30. Si fra om allergier til kjøkkenet i god tid.", id: "inv")
        x.attendees = [Attendee(email: "kari@example.com", name: "Kari Solbakken-Eksempelsen", status: "accepted", organizer: true),
                       Attendee(email: "ola@example.com", name: "Ola Nordmann", status: "needsAction", isSelf: true),
                       Attendee(email: "per.eksempel.med.lang.adresse@avdeling.example.com", status: "tentative"),
                       Attendee(email: "ida@example.com", name: "Ida Eksempel", status: "declined"),
                       Attendee(email: "nils@example.com", name: "Nils Eksempel"), Attendee(email: "eva@example.com", name: "Eva Eksempel")]
        x.vedlegg = [Vedlegg(tittel: "Sakspapirer til planleggingsmøtet i januar med alle vedleggene samlet.pdf", url: URL(string: "https://example.com/a")!, mimeType: "application/pdf"),
                     Vedlegg(tittel: "Budsjett", url: URL(string: "https://example.com/b")!, mimeType: "application/spreadsheet")]
        x.alertMinutes = 30
        return x
    }()
    static let video: CalEvent = {
        var x = e(K, "Styringsgruppe", kl(2, 9), kl(2, 10), id: "vid", serie: "vidserie")
        x.videoURL = URL(string: "https://teams.microsoft.com/l/eksempel")
        x.attendees = [Attendee(email: "kasserer@example.com", name: "Ola Nordmann", status: "accepted", organizer: true, isSelf: true), Attendee(email: "ida@example.com", name: "Ida Eksempel", status: "accepted")]
        return x
    }()
    static let vakt = e(J, "Kveld (hjelpelok)", kl(3, 15, 30), kl(3, 23, 10), notat: "Tur 12 15:30–23:10 · AAA → BBB → AAA · tog 12345, 12346\n\n––– Fra Jobb –––\n• Utt\n• 12345\n• Pass 1\n• 12346\n––– slutt Jobb –––", id: "vakt")
    static let tpo: CalEvent = {
        let nokkel = "2027-01-01|dagsverk 100 er byttet til 200 (06:15–14:20)"
        let tekst = "Dagsverk: dagsverk 100 er byttet til 200 (06:15–14:20)"
        let nn = "Tur 14 14:00–22:00 · AAA → CCC\n\n––– Fra Jobb –––\n⚠️ Endret i TPO\n\(tekst.replacingOccurrences(of: "Dagsverk: ", with: "Lør.: "))\nTPO-forslag: Tidlig|\(kl(4, 6, 15).timeIntervalSince1970)|\(kl(4, 14, 20).timeIntervalSince1970)|\(nokkel)\nTPO-nå: AAA → DDD → AAA\nTPO-nå: tog 23456, 23457, 23458, 23459\n\n• 12347\n––– slutt Jobb –––"
        return e(J, "Kveld (reserve)", kl(4, 14), kl(4, 22), notat: nn, id: "tpo")
    }()
    static let serie = e(T, "Svømmetrening", kl(5, 18), kl(5, 19, 30), sted: "Svømmehallen", id: "serie", serie: "s1")
    static let andres = e(N, "Forhandlingsmøte", kl(1, 13), kl(1, 14), sted: "Storby", id: "andres")
    static let andresInvitert: CalEvent = {
        var x = e(N, "Samarbeidsmøte", kl(2, 13), kl(2, 14), sted: "Storby", id: "andresinv")
        x.attendees = [Attendee(email: "kari@example.com", name: "Kari Eksempel", status: "accepted", organizer: true),
                       Attendee(email: "eksempel@oslo.lokmann.no", name: "Nestleder", status: "needsAction", isSelf: true)]
        return x
    }()
    static let natt = e(J, "Natt (reserve)", kl(6, 22), kl(7, 6, 30), notat: "Tur 20 22:00–06:30 · AAA → BBB", id: "natt")
    static let flerdag = e(G, "Dugnad på hytta med hele nabolaget", kl(9, 16), kl(11, 14), sted: "Eksempelvika", id: "fler")

    static var hendelser: [CalEvent] {
        if n == "maned-tom" || n == "dag-tom" || n == "velkommen" { return [] }
        var ut = [invitasjon, video, vakt, tpo, serie, andres, natt, flerdag,
                  e(R1, "Styringsgruppe – rombooking", kl(1, 9), kl(1, 12)), e(P, "Lunsj", kl(1, 11, 30), kl(1, 12)), e(P, "Tannlege", kl(1, 14), kl(1, 14, 45), sted: "Tannklinikken i Eksempelgata"),
                  e(F, "Foreldremøte", kl(1, 18), kl(1, 20)), e(T, "Løpetur", kl(1, 7), kl(1, 8)), e(F, "Middag hos besteforeldrene med søskenbarna", kl(1, 16, 30), kl(1, 18)),
                  e(H, "Romjulsdag i eksempelkalenderen", dag(1), dag(2), hel: true), e(F, "Kari Eksempel har bursdag", dag(1), dag(2), hel: true),
                  e(P, "Møte om kontrakten", kl(0, 9), kl(0, 10)), e(K, "Budsjettmøte", kl(0, 12), kl(0, 14)), e(P, "Årsmøte", kl(-20, 17), kl(-20, 20))]
        if n == "kort-andres-invitert" { ut.append(andresInvitert) }
        for u in -5...8 {
            let m = man + u * 7
            ut += [e(J, "Natt (tog)", kl(m, 22, 30), kl(m + 1, 6)), e(J, "Natt (tog)", kl(m + 1, 22, 30), kl(m + 2, 6)),
                   e(J, "Kveld (tog)", kl(m + 2, 17), kl(m + 3, 0, 40)), e(J, "Kristiansand", kl(m + 4, 8), kl(m + 5, 10)),
                   e(J, "Natt (tidlig)", kl(m + 7, 1, 10), kl(m + 7, 8)), e(J, "Kveld (tog)", kl(m + 6, 16), kl(m + 7, 0, 30)),
                   e(T, "Styrke", kl(m + 3, 18), kl(m + 3, 19)), e(P, "Handle inn", kl(m + 5, 12), kl(m + 5, 13)),
                   e(F, "Ferie på fjellet", dag(m + 2), dag(m + 5), hel: true), e(G, "Vaffelsteking", kl(m + 6, 12), kl(m + 6, 13))]
        }
        return ut
    }

    static func fyll(_ kontoer: AccountStore, _ s: SettingsStore, _ c: CalendarStore, _ v: WeatherStore) {
        s.weatherPlace = WeatherPlace(name: "Storby, Eksempelfylke", latitude: 60, longitude: 10)
        if n == "velkommen" { return }
        kontoer.upsert(Account(id: a, displayName: "Ola Nordmann", label: "Privat", email: "ola@example.com"))
        kontoer.upsert(Account(id: b, displayName: "Ola Nordmann", label: "Kasserer", email: "kasserer@example.com", colorIndex: 1))
        var sett = [CalendarSet(name: "Jobb", calendarKeys: [J, K], ikon: "tram"), CalendarSet(name: "Privat", calendarKeys: [P, T, F], ikon: "person"),
                    CalendarSet(name: "Alt som gjelder familien, hytta og ferier", calendarKeys: [F, G])]
        if n == "maned-knapper" { sett[2].ikon = "house"; sett.append(CalendarSet(name: "Trening", calendarKeys: [T], ikon: "heart")) }
        s.calendarSets = sett
        if n == "maned-sett" { s.activeCalendarSet = sett[1].id }
        if n.hasPrefix("kalendere") { s.hiddenEvents = ["x", "y"]; s.activeCalendarSet = sett[0].id }
        if n == "varsler" { s.eventAlerts = true }
        c.settTestdata(kalendere, hendelser, mangler: n == "maned-tilgang" || n == "innstillinger-tilgang" ? [b] : [])
        if n == "maned-feil" { c.settTestfeil("Google godtok ikke endringen av «\(lang)». Hendelsen står som før.", tjeneste: "Google Kalender", kode: "HTTP 403") }
        if n == "maned-skjult" { c.sistSkjult = SkjultHendelse(tittel: lang, nøkkel: "x") }
        if n == "maned-slettet" { c.sistSlettet = SlettetHendelse(tittel: lang, opId: UUID(), fjernet: []) }
        let sym = ["clearsky_day", "partlycloudy_day", "rain", "snow", "cloudy", "lightrainshowers_day", "fog", "heavyrain", "sleet"]
        v.settTest(Dictionary(uniqueKeysWithValues: (0..<9).map { (dag($0), DayWeather(symbol: sym[$0], high: Double(3 - $0 * 2), low: Double(-4 - $0 * 2))) }))
        AlmanakkSynk.shared.settTest(n == "synk-ute" || n == "kalendere-ute" ? nil : "ola@example.com")
        MoteforslagStore.shared.settTest(n == "finn-tom" ? [] : forslag)
        if n.hasPrefix("kort-invitasjon") {
            EndringsforslagListe.shared.settTest([Endringsforslag(eventID: "inv", kalenderID: "ola@example.com", hendelseTittel: lang, start: invitasjon.start,
                endringer: [Hendelsesendring(felt: .sted, gammel: "Kulturhuset", ny: "Biblioteket, møterom i kjelleren"), Hendelsesendring(felt: .tid, gammel: "10:00–12:30", ny: "11:00–13:30")],
                emne: "Nytt sted og ny tid for planleggingsmøtet", fra: "Kari Solbakken-Eksempelsen", itemID: "x", messageID: "x@example.com")])
            OpprinneligEpostListe.shared.settTest([invitasjon.id: .funnet(OpprinneligEpost(fraNavn: "Kari Solbakken-Eksempelsen", fraAdresse: "kari@example.com", til: "Ola Nordmann", dato: kl(-3, 14, 5), emne: lang,
                tekst: String(repeating: "Dette er en oppdiktet e-post som bare brukes i testen. Linjene er lange nok til å brytes.\n", count: 9), vedlegg: ["Sakspapirer.pdf", "Program for dagen.docx"], messageID: "x@example.com"))])
        }
        if n == "kort-video" { OpprinneligEpostListe.shared.settTest([video.id: .manglerTilgang(kontoer.accounts[1])]) }
        if n.hasPrefix("dag-forslag") { c.forslag = Gjoremalsforslag(URL(string: "almanakk://forslag?dato=\(KalFmt.nb("yyyy-MM-dd").string(from: dag(1)))&kl=15:00&tittel=Ringe%20verkstedet%20og%20bestille%20time%20til%20service&id=1")!) }
    }

    // MARK: Finn et tidspunkt

    static let forslag: [Moteforslag] = {
        let t = (0..<3).map { Moteforslag.Tid(id: UUID(), start: kl(10 + $0, 9 + $0 * 2), slutt: kl(10 + $0, 11 + $0 * 2), hold: nil, holdKalender: nil) }
        func sv(_ navn: String, _ ep: String?, _ s: [String], _ kom: String? = nil, ok: Bool? = nil) -> Moteforslag.Svar {
            .init(id: UUID(), navn: navn, epost: ep, svar: Dictionary(uniqueKeysWithValues: zip(t.map { $0.id.uuidString.lowercased() }, s)), kommentar: kom, oppdatert: dag(0), godkjent: ok)
        }
        func f(_ tittel: String, _ status: String, _ svar: [Moteforslag.Svar], valgt: UUID? = nil) -> Moteforslag {
            Moteforslag(id: UUID(), token: "test", tittel: tittel, beskrivelse: nil, sted: "Kulturhuset", varighetMin: 120, arrangor: "Ola Nordmann", kalender: nil, status: status, valgtTid: valgt, hendelse: nil,
                        frist: kl(6, 12), inviterte: [.init(epost: "kari@example.com", navn: "Kari Solbakken-Eksempelsen"), .init(epost: "ida@example.com", navn: "Ida Eksempel"), .init(epost: "per.eksempel.med.lang.adresse@avdeling.example.com", navn: nil)],
                        opprettet: dag(-2), oppdatert: dag(0), tider: t, svar: svar)
        }
        return [f(lang, "apen", [sv("Kari Solbakken-Eksempelsen", "kari@example.com", ["ja", "ja", "ja"], "Helst tidlig på dagen, jeg må hente i barnehagen."), sv("Ida Eksempel", "ida@example.com", ["nei", "nei", "nei"]),
                                 sv("Nils Eksempel", "nils.eksempel@example.com", ["ja", "kanskje", "nei"])]),
                f("Sommerfest", "avgjort", [sv("Kari Eksempel", "kari@example.com", ["ja", "nei", "nei"])], valgt: t[0].id), f("Bokklubb", "avlyst", [])]
    }()
    static var nyttForslag: NyttMoteforslag {
        var x = NyttMoteforslag()
        if n.hasPrefix("finn-n") || n.hasPrefix("finn-hvem") { x.tittel = lang; x.sted = "Kulturhuset, Eksempelgata 123" }
        if n.hasPrefix("finn-hvem") { x.inviterte = [Attendee(email: "per.eksempel.med.lang.adresse@avdeling.example.com"), Attendee(email: "ida@example.com", name: "Ida Eksempel")]; x.kalenderKey = F }
        return x
    }
    static var forslagSteg: [Int] { n.hasPrefix("finn-nar") ? [1] : n.hasPrefix("finn-hvem") ? [1, 2] : [] }
    static var forslagStarter: [Date] { n.hasPrefix("finn-nar") || n.hasPrefix("finn-hvem") ? [kl(10, 9), kl(11, 13), kl(12, 10, 30)] : [] }

    // MARK: Hva som åpnes

    static func side<V: View>(_ v: V) -> Handling { .ark(AnyView(NavigationStack { v }.presentationDetents([.large]))) }

    static func handling(_ c: CalendarStore) -> Handling {
        let navn = n.replacingOccurrences(of: "-bunn", with: "")
        let kort: [String: CalEvent] = ["kort-invitasjon": invitasjon, "kort-video": video, "kort-vakt": vakt, "kort-tpo": tpo, "kort-serie": serie, "kort-andres": andres, "kort-andres-invitert": andresInvitert, "kort-natt": natt, "kort-fler": flerdag]
        if let x = kort[navn] { return Skjermtest.bunn || n == "kort-video" ? side(EventDetailView(eventID: x.id)) : .kort(x) }
        switch navn {
        case "indre-maned", "indre-tidslinje": return .dag(dag(1))
        case "maned-borte": return .rull(dag(200))
        case "maned-vaktslutt": return .rull(dag(-7))
        case "dag", "dag-tidslinje", "dag-tom": return .dag(dag(1))
        case "ny": return .ny(EventDraft.at(dag(1)))
        case "ny-halv":
            var d = EventDraft.at(dag(1)); d.title = "Kaffe"
            return .ny(d)
        case "ny-kasserer":
            var d = EventDraft.at(dag(1)); d.title = "Budsjettmøte"; d.location = "Møterom stort"; d.alertMinutes = 10
            c.settings.defaultCalendar = K
            return .ny(d)
        case "ny-lang":
            var d = EventDraft.at(dag(1)); d.title = lang; d.location = "Kulturhuset, store sal i tredje etasje, Eksempelgata 123"; d.end = kl(3, 15)
            c.settings.defaultCalendar = F
            return .ny(d)
        case "rediger": return .ark(AnyView(EventEditorView(draft: .editing(invitasjon), focus: .notes)))
        case "rediger-serie": return .ark(AnyView(EventEditorView(draft: .editing(serie, recurrence: { var r = RecurrenceRule(rrule: "FREQ=WEEKLY;INTERVAL=3;BYDAY=MO,WE,FR")!; r.count = 12; return r }()), focus: .repeatRule)))
        case "endre-tid": return .ark(AnyView(EventEditorView(draft: .editing(invitasjon), focus: .time, bareTid: true)))
        case "endre-tid-heldag": return .ark(AnyView(EventEditorView(draft: .editing(flerdag), focus: .time, bareTid: true)))
        case "dupliser": return .ark(AnyView(DupliserArk(event: invitasjon)))
        case "slett-serie": return .ark(AnyView(SkjermtestSlett(e: video)))
        case "sok-tom", "sok-treff", "sok-ingen": return .sok
        case "kalendere", "kalendere-ute": return .sett
        case "sett-endre": return side(SkjermtestSett())
        case "innstillinger", "innstillinger-tilgang": return .innstillinger
        case "vaer": return side(WeatherSettingsView())
        case "varsler": return side(AlertSettingsView())
        case "synk", "synk-ute": return side(AlmanakkSynkView())
        case "finn-liste", "finn-tom": return side(MoteforslagListe())
        case "finn-detalj": return side(MoteforslagDetalj(id: forslag[0].id))
        case "finn-avgjort": return side(MoteforslagDetalj(id: forslag[1].id))
        case "finn-ny", "finn-nar", "finn-hvem": return .ark(AnyView(NyttMoteforslagArk { _ in }))
        default: return .ingen
        }
    }
}

private struct SkjermtestSlett: View {
    let e: CalEvent
    @State private var vis = false
    var body: some View {
        Text(e.title).slettValg(e, vises: $vis, slett: { _, _ in }, skjul: { _, _ in })
            .task { try? await Task.sleep(for: .milliseconds(700)); vis = true }
    }
}
private struct SkjermtestSett: View {
    @EnvironmentObject var c: CalendarStore
    var body: some View { SettBinding(s: c.settings) }
    private struct SettBinding: View {
        @ObservedObject var s: SettingsStore
        var body: some View { CalendarSetEditor(set: $s.calendarSets[2]) }
    }
}

/// Tilnærmet indre skjerm (669 × 951 pt, bred) skalert ned, siden simctl ikke kan brette ut Duo
struct SkjermtestIndre: ViewModifier {
    func body(content: Content) -> some View {
        if Skjermtest.navn.hasPrefix("indre") {
            content.environment(\.horizontalSizeClass, .regular).frame(width: 669, height: 951).scaleEffect(0.6).frame(width: 402, height: 571).border(.red)
        } else { content }
    }
}
