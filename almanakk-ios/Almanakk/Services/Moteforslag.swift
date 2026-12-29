import Foundation

/// Møteforslag som Doodle (Tor 2.12.2026).
///
/// Tor velger tider i Almanakk. Tidene holdes av i kalenderen hans («Holdt av: …»), og mottakerne svarer
/// Ja/Kanskje/Nei på nettsiden `almanakk/forslag/?t=<token>` uten innlogging (virker uansett om de bruker
/// Google, Outlook eller iCloud). Når Tor velger tiden, lages møtet i Google med invitasjon til alle som
/// har oppgitt e-post, holdene fjernes, og nettsiden viser den valgte tiden med «Legg til i kalender».
///
/// Data: Supabase-tabellene `mote_forslag`, `mote_forslag_tider` og `mote_forslag_svar` (RLS `owner_all`).
/// Mottakerne når bare funksjonene `mf_hent` og `mf_svar`, og bare med token fra lenken.
struct Moteforslag: Identifiable, Codable, Hashable {
    struct Tid: Identifiable, Codable, Hashable {
        let id: UUID
        var start: Date
        var slutt: Date
        var hold: String?
        var holdKalender: String?
        enum CodingKeys: String, CodingKey { case id, start, slutt, hold, holdKalender = "hold_kalender" }
    }
    struct Svar: Identifiable, Codable, Hashable {
        let id: UUID
        var navn: String
        var epost: String?
        var svar: [String: String]
        var kommentar: String?
        var oppdatert: Date
        /// Ny på lenken (ikke invitert): nil = venter på Tor, true = lagt til, false = avvist (skisse B, 21.12.2026)
        var godkjent: Bool?
    }
    struct Invitert: Codable, Hashable {
        var epost: String
        var navn: String?
    }

    let id: UUID
    var token: String
    var tittel: String
    var beskrivelse: String?
    var sted: String?
    var varighetMin: Int
    var arrangor: String?
    var kalender: String?
    var status: String
    var valgtTid: UUID?
    var hendelse: String?
    var frist: Date?
    var inviterte: [Invitert]
    var opprettet: Date
    var oppdatert: Date
    var tider: [Tid]
    var svar: [Svar]

    enum CodingKeys: String, CodingKey {
        case id, token, tittel, beskrivelse, sted, arrangor, kalender, status, hendelse, frist, inviterte, opprettet, oppdatert, tider, svar
        case varighetMin = "varighet_min", valgtTid = "valgt_tid"
    }

    static let nettside = "https://torsparhell.github.io/kal-pdabl66y/almanakk/forslag/"
    var lenke: URL { URL(string: Self.nettside + "?t=" + token)! }

    var åpen: Bool { status == "apen" }
    var avgjort: Bool { status == "avgjort" }
    var valgt: Tid? { tider.first { $0.id == valgtTid } }
    var sorterteTider: [Tid] { tider.sorted { $0.start < $1.start } }

    // MARK: Hvem får invitasjonen (Tor 21.12.2026, skisse B: åpen lenke, Tor godkjenner nye)

    func erInvitert(_ s: Svar) -> Bool {
        guard let e = s.epost?.lowercased(), !e.isEmpty else { return false }
        return inviterte.contains { $0.epost.lowercased() == e }
    }

    /// Har skrevet inn en e-post på svarsiden uten å være invitert, og Tor har ikke svart ennå
    func venterPåTor(_ s: Svar) -> Bool {
        guard let e = s.epost, !e.isEmpty else { return false }
        return !erInvitert(s) && s.godkjent == nil
    }

    var nyePåLenken: [Svar] { svar.filter(venterPåTor).sorted { $0.oppdatert < $1.oppdatert } }

    /// De som får invitasjonen når Tor velger tiden: de inviterte, og svarene han har lagt til som ikke sa nei.
    /// Nye som venter eller er avvist, får ingenting. `mine` er Tors egne adresser.
    func gjester(_ tid: Tid, mine: Set<String>) -> [Attendee] {
        var sett = Set<String>()
        var ut: [Attendee] = []
        for i in inviterte where !mine.contains(i.epost.lowercased()) && sett.insert(i.epost.lowercased()).inserted {
            ut.append(Attendee(email: i.epost, name: i.navn))
        }
        for s in svar where erInvitert(s) || s.godkjent == true {
            guard let e = s.epost, !e.isEmpty, !mine.contains(e.lowercased()), svar(s, på: tid) != "nei",
                  sett.insert(e.lowercased()).inserted else { continue }
            ut.append(Attendee(email: e, name: s.navn))
        }
        return ut
    }

    /// Kort om ett svar til lista «Svar»: tidene personen sa ja til, ellers «Kan ikke»
    func kortSvar(_ s: Svar) -> (tekst: String, ja: Bool) {
        let ja = sorterteTider.filter { svar(s, på: $0) == "ja" }
        if !ja.isEmpty { return (ja.map { MoteforslagTekst.kortDag($0.start) }.joined(separator: ", "), true) }
        let kanskje = sorterteTider.filter { svar(s, på: $0) == "kanskje" }
        if !kanskje.isEmpty { return ("Kanskje " + kanskje.map { MoteforslagTekst.kortDag($0.start) }.joined(separator: ", "), true) }
        return ("Kan ikke", false)
    }

    func telling(_ tid: Tid) -> (ja: Int, kanskje: Int, nei: Int) {
        var ja = 0, kanskje = 0, nei = 0
        for s in svar {
            switch s.svar[tid.id.uuidString.lowercased()] ?? s.svar[tid.id.uuidString] {
            case "ja": ja += 1
            case "kanskje": kanskje += 1
            case "nei": nei += 1
            default: break
            }
        }
        return (ja, kanskje, nei)
    }

    func svar(_ s: Svar, på tid: Tid) -> String? {
        s.svar[tid.id.uuidString.lowercased()] ?? s.svar[tid.id.uuidString]
    }

    /// Tiden med flest ja (kanskje teller en halv), nil når ingen har svart
    var beste: Tid? {
        let poeng = tider.map { t -> (Tid, Double) in let c = telling(t); return (t, Double(c.ja) + Double(c.kanskje) / 2) }
        guard let m = poeng.max(by: { $0.1 < $1.1 }), m.1 > 0 else { return nil }
        return m.0
    }

    var statusTekst: String {
        switch status {
        case "avgjort": return "Avgjort"
        case "avlyst": return "Avlyst"
        default: return svar.isEmpty ? "Venter på svar" : "\(svar.count) har svart"
        }
    }
}

/// Et nytt møteforslag fra skjemaet
struct NyttMoteforslag {
    var tittel = ""
    var beskrivelse = ""
    var sted = ""
    var varighetMin = 60
    var kalenderKey = ""
    var tider: [DateInterval] = []
    var inviterte: [Attendee] = []
    var frist: Date?
    var holdAv = true
}

@MainActor
final class MoteforslagStore: ObservableObject {
    static let shared = MoteforslagStore()

    @Published private(set) var forslag: [Moteforslag] = []
    @Published private(set) var laster = false
    @Published var feil: String?

    var åpne: [Moteforslag] { forslag.filter(\.åpen) }

    enum Feil: LocalizedError {
        case ikkeInnlogget, server(Int, String)
        var errorDescription: String? {
            switch self {
            case .ikkeInnlogget: return "Logg inn under Innstillinger → Synk for å bruke «Finn et tidspunkt» (samme konto som Gjøreliste)."
            case .server(let k, _) where k == 401 || k == 403:
                return "Innloggingen for «Finn et tidspunkt» har gått ut. Logg inn på nytt under Innstillinger → Synk."
            case .server(0, let t): return t.prefix(1).uppercased() + t.dropFirst()
            case .server(let k, _) where k >= 500:
                return "Tjenesten svarer ikke akkurat nå (feilkode \(k))."
            case .server(let k, _): return "Serveren avviste endringen (feilkode \(k))."
            }
        }
    }

    // MARK: Hente

    /// Hentingen som pågår, og når lista sist kom inn (ytelse 22.12.2026)
    private var henting: Task<Void, Never>?
    private var sistHentet: Date?

    /// Når en skjerm åpnes: rad, liste og detalj har hver sin `.task`, og før hentet alle tre hele lista. Nå deler
    /// de én henting, og den hoppes over når lista er under ti sekunder gammel. Dra ned, «Oppdater» og alt som
    /// endrer noe, henter alltid (`hent()`).
    func hentVedVisning() async {
        if let h = henting { await h.value; return }
        if let s = sistHentet, Date().timeIntervalSince(s) < 10 { return }
        await hent()
    }

    func hent() async {
        // En henting som alt pågår, kan ha startet før endringen: vent på den og hent så på nytt
        if let h = henting { await h.value }
        let t = Task { await self.hentNaa() }
        henting = t
        await t.value
        if henting == t { henting = nil }
    }

    private func hentNaa() async {
        guard AlmanakkSynk.shared.innloggetSom != nil else { forslag = []; return }
        laster = true
        defer { laster = false }
        do {
            let data = try await request("mote_forslag?select=*,tider:mote_forslag_tider(*),svar:mote_forslag_svar(id,navn,epost,svar,kommentar,oppdatert,godkjent)&order=opprettet.desc&limit=200")
            forslag = try Self.decoder.decode([Moteforslag].self, from: data)
            feil = nil
            sistHentet = Date()
        } catch where KalenderFeil.avbrutt(error) {   // Tor gikk videre: ikke en feil
        } catch {
            feil = ErrorText.describe(error)
        }
    }

    // MARK: Opprette

    /// Lager forslaget, holder av tidene i kalenderen og gir forslaget tilbake (med lenken)
    func opprett(_ ny: NyttMoteforslag, calendar: CalendarStore) async throws -> Moteforslag {
        let synk = AlmanakkSynk.shared
        let arrangør = calendar.calendar(ny.kalenderKey).flatMap { cal in calendar.googleAccounts.first { $0.id == cal.accountID } }
        var rad: [String: Any] = [
            "tittel": ny.tittel.trimmingCharacters(in: .whitespaces),
            "beskrivelse": ny.beskrivelse,
            "sted": ny.sted,
            "varighet_min": ny.varighetMin,
            "arrangor": arrangør.map { $0.displayName.isEmpty ? "Tor Sparhell" : $0.displayName } ?? "Tor Sparhell",
            "inviterte": ny.inviterte.map { a -> [String: Any] in
                var d: [String: Any] = ["epost": a.email]
                if let n = a.name, !n.isEmpty { d["navn"] = n }
                return d
            }
        ]
        if let k = synk.serverNøkkel(ny.kalenderKey) { rad["kalender"] = k }
        if let frist = ny.frist { rad["frist"] = Self.iso.string(from: frist) }
        let data = try await request("mote_forslag", method: "POST", body: rad, prefer: "return=representation")
        guard let laget = (try JSONSerialization.jsonObject(with: data) as? [[String: Any]])?.first,
              let id = laget["id"] as? String, let token = laget["token"] as? String else {
            throw Feil.server(0, "fikk ikke forslaget tilbake")
        }
        let lenke = Moteforslag.nettside + "?t=" + token

        // Hold av tidene i kalenderen, så de ikke blir tatt mens folk svarer
        var tider: [[String: Any]] = []
        var lagdeHold: [CalEvent] = []
        var ikkeHoldt = 0
        let mål = calendar.calendar(ny.kalenderKey) ?? calendar.defaultCalendar
        let sortert = ny.tider.sorted(by: { $0.start < $1.start })
        // «Holdt av»-tidene lages samtidig, ikke én og én (ytelse 22.12.2026: siden sto låst mens seks tider
        // ble laget etter hverandre). Rekkefølgen på tidene beholdes.
        var hold: [Int: CalEvent] = [:]
        if ny.holdAv, let mål {
            let tittel = ny.tittel, sted = ny.sted
            await withTaskGroup(of: (Int, CalEvent?).self) { gruppe in
                for (i, t) in sortert.enumerated() {
                    gruppe.addTask { @MainActor in
                        var utkast = EventDraft(title: "Holdt av: " + tittel, start: t.start, end: t.end, allDay: false,
                                                location: sted,
                                                notes: "Foreslått tid i en spørreundersøkelse. Fjernes når tiden er bestemt.\n\nSvar: " + lenke)
                        // Aldri påminnelser Tor ikke har bedt om (fast regel 7.12.2026): uten dette fikk holdene kalenderens standardvarsel
                        utkast.alertMinutes = -1
                        // Et hold som ikke ble laget, eller bare ligger i køen uten nett (og da aldri kunne fjernes igjen),
                        // telles og sies fra om i stedet for å feile stille (gjennomgang 7.12.2026)
                        guard let lagetID = try? await calendar.save(utkast, in: mål, scope: .all, send: false),
                              let hendelse = calendar.event(lagetID) else { return (i, nil) }
                        if lagetID.hasPrefix("lokal-") {
                            try? await calendar.delete(hendelse, scope: .this, send: false)
                            return (i, nil)
                        }
                        return (i, hendelse)
                    }
                }
                for await (i, hendelse) in gruppe {
                    if let hendelse { hold[i] = hendelse } else { ikkeHoldt += 1 }
                }
            }
        }
        for (i, t) in sortert.enumerated() {
            // Alle radene må ha de samme feltene (PostgREST), også når de er tomme
            var tid: [String: Any] = ["forslag": id, "start": Self.iso.string(from: t.start), "slutt": Self.iso.string(from: t.end),
                                      "hold": NSNull(), "hold_kalender": NSNull()]
            if let hendelse = hold[i], let mål {
                tid["hold"] = hendelse.eventID
                if let k = synk.serverNøkkel(mål.id) { tid["hold_kalender"] = k }
                lagdeHold.append(hendelse)
            }
            tider.append(tid)
        }
        if !tider.isEmpty {
            do {
                _ = try await request("mote_forslag_tider", method: "POST", body: tider)
            } catch {
                // Tidene kom ikke inn: rydd bort holdene og forslaget, så det ikke står igjen et forslag
                // uten tider og «Holdt av»-hendelser uten kobling (gjennomgang 7.12.2026)
                for h in lagdeHold { try? await calendar.delete(h, scope: .this, send: false) }
                _ = try? await request("mote_forslag?id=eq." + id, method: "DELETE")
                throw error
            }
        }
        await hent()
        // Forslaget ER laget. Kom ikke lista (nettet glapp), prøves hentingen to ganger til før det gis opp – og da
        // sier meldingen at det finnes, så Tor ikke lager det en gang til (feiljakt 13.12.2026)
        var f0 = forslag.first(where: { $0.id.uuidString.lowercased() == id.lowercased() })
        for _ in 0..<2 where f0 == nil {
            try? await Task.sleep(for: .seconds(1.5))
            await hent()
            f0 = forslag.first(where: { $0.id.uuidString.lowercased() == id.lowercased() })
        }
        guard let f = f0 else {
            throw Feil.server(0, "Forslaget er laget, men lista kunne ikke hentes. Lag det ikke på nytt – oppdater lista.")
        }
        if ikkeHoldt > 0 {
            feil = ikkeHoldt == 1
                ? "Én av tidene ble ikke holdt av i kalenderen. Forslaget er laget og lenken virker."
                : "\(ikkeHoldt) av tidene ble ikke holdt av i kalenderen. Forslaget er laget og lenken virker."
        }
        return f
    }

    // MARK: Avgjøre, avlyse, slette

    /// Lager møtet i Google på den valgte tiden, inviterer alle med e-post og fjerner holdene
    func avgjør(_ f: Moteforslag, tid: Moteforslag.Tid, calendar: CalendarStore, send: Bool) async throws -> String? {
        let mål = f.kalender.flatMap { AlmanakkSynk.shared.lokalNøkkel($0) }.flatMap { calendar.calendar($0) }
            ?? calendar.defaultCalendar
        guard let mål else { throw Feil.server(0, "fant ingen kalender å lage møtet i") }
        let mine = Set(calendar.googleAccounts.map { $0.email.lowercased() })
        // Bare inviterte og de Tor har lagt til (skisse B, 21.12.2026): før fikk alle med lenken invitasjonen
        let gjester = f.gjester(tid, mine: mine)
        // To enheter (kontroll 22.12.2026): lista her kan være gammel. Er tiden alt valgt på den andre enheten, ville et
        // «Velg» her laget et møte til og sendt en ny invitasjon. Spør serveren først; uten nett lages ingenting.
        let husker = { (t: UUID) in "almanakk.moteforslag.laget." + f.id.uuidString + "." + t.uuidString }
        let svar = try await request("mote_forslag?select=status&id=eq." + f.id.uuidString)
        let status = (try JSONSerialization.jsonObject(with: svar) as? [[String: Any]])?.first?["status"] as? String
        if status != "apen", !(status == "avgjort" && UserDefaults.standard.string(forKey: husker(tid.id)) != nil) {
            await hent()
            throw Feil.server(0, status == nil ? "Undersøkelsen er slettet på en annen enhet."
                              : status == "avgjort" ? "Tiden er alt valgt på en annen enhet. Ingenting ble laget eller sendt."
                              : "Undersøkelsen er avlyst på en annen enhet. Ingenting ble laget eller sendt.")
        }
        // Møtet ble laget på en annen av tidene, men lagringen etterpå feilet: ikke lag et møte til
        if let annen = f.tider.first(where: { $0.id != tid.id && UserDefaults.standard.string(forKey: husker($0.id)).flatMap { calendar.event($0) } != nil }) {
            throw Feil.server(0, "Møtet er alt laget " + MoteforslagTekst.dag(annen.start) + ". Velg den tiden, eller slett møtet i kalenderen først.")
        }
        // Rekkefølgen (gjennomgang 7.12.2026): møtet først, så status, og holdene til slutt. Feiler noe underveis,
        // står holdene og forslaget som før. Er møtet alt laget (PATCH feilet sist), lages det ikke på nytt,
        // så et nytt trykk på Velg ikke gir to møter og to invitasjoner.
        let husk = "almanakk.moteforslag.laget." + f.id.uuidString + "." + tid.id.uuidString
        let id: String?
        if let lagret = UserDefaults.standard.string(forKey: husk) {
            // Alt laget – kanskje via køen uten nett, og da har den midlertidige id-en fått Googles id. Lag aldri
            // møtet på nytt, ellers får gjestene to invitasjoner (feiljakt 13.12.2026)
            id = calendar.event(lagret) != nil ? lagret : nil
        } else {
            var utkast = EventDraft(title: f.tittel, start: tid.start, end: tid.slutt, allDay: false,
                                    location: f.sted ?? "", notes: f.beskrivelse ?? "", attendees: gjester)
            // Ingen påminnelse lagt inn av appen (fast regel 7.12.2026) – Tor setter varsel selv i hendelsen hvis han vil ha det
            utkast.alertMinutes = -1
            id = try await calendar.save(utkast, in: mål, scope: .all, send: send && !gjester.isEmpty)
            if let id { UserDefaults.standard.set(id, forKey: husk) }
        }
        var rad: [String: Any] = ["status": "avgjort", "valgt_tid": tid.id.uuidString, "oppdatert": Self.iso.string(from: Date())]
        if let id, let e = calendar.event(id), !e.id.hasPrefix("lokal-") { rad["hendelse"] = e.eventID }
        _ = try await request("mote_forslag?id=eq." + f.id.uuidString, method: "PATCH", body: rad)
        UserDefaults.standard.removeObject(forKey: husk)
        let ikkeFjernet = await fjernHold(f, calendar: calendar)
        endreLokalt(f.id) { $0.status = "avgjort"; $0.valgtTid = tid.id; if let h = rad["hendelse"] as? String { $0.hendelse = h } }
        siFra(ikkeFjernet)
        return id
    }

    /// Endringen vises med en gang, og lista hentes i bakgrunnen uten at siden står låst med hjul (ytelse 22.12.2026:
    /// før ventet «Velg», «Avlys», «Slett», «Legg til» og «Avvis» på at alle undersøkelsene ble hentet på nytt)
    private func endreLokalt(_ id: UUID, _ endring: (inout Moteforslag) -> Void) {
        if let i = forslag.firstIndex(where: { $0.id == id }) { endring(&forslag[i]) }
        Task { await hent() }
    }

    /// «Legg til» eller «Avvis» for en som er ny på lenken (skisse B, 21.12.2026)
    func godkjenn(_ s: Moteforslag.Svar, _ ja: Bool) async throws {
        _ = try await request("mote_forslag_svar?id=eq." + s.id.uuidString, method: "PATCH", body: ["godkjent": ja])
        if let f = forslag.first(where: { $0.svar.contains { $0.id == s.id } }) {
            endreLokalt(f.id) { f in
                if let i = f.svar.firstIndex(where: { $0.id == s.id }) { f.svar[i].godkjent = ja }
            }
        } else {
            await hent()
        }
    }

    func avlys(_ f: Moteforslag, calendar: CalendarStore) async throws {
        let ikkeFjernet = await fjernHold(f, calendar: calendar)
        _ = try await request("mote_forslag?id=eq." + f.id.uuidString, method: "PATCH",
                              body: ["status": "avlyst", "oppdatert": Self.iso.string(from: Date())])
        endreLokalt(f.id) { $0.status = "avlyst" }
        siFra(ikkeFjernet)
    }

    func slett(_ f: Moteforslag, calendar: CalendarStore) async throws {
        let ikkeFjernet = f.åpen ? await fjernHold(f, calendar: calendar) : 0
        _ = try await request("mote_forslag?id=eq." + f.id.uuidString, method: "DELETE")
        forslag.removeAll { $0.id == f.id }
        Task { await hent() }
        siFra(ikkeFjernet)
    }

    /// Fjerner «Holdt av»-hendelsene fra kalenderen (de som alt er slettet for hånd, hoppes over).
    /// Bare holdene som ble slettet (eller ligger i køen og slettes når nettet er tilbake), tømmes i databasen –
    /// før ble alle tømt også når slettingen feilet, og hendelsene ble stående for alltid (gjennomgang 7.12.2026).
    /// Gir tilbake hvor mange som ikke kunne fjernes.
    private func fjernHold(_ f: Moteforslag, calendar: CalendarStore) async -> Int {
        var feilet = 0
        var skalBort: [(tid: UUID, hendelse: CalEvent)] = []
        for t in f.tider {
            guard let hold = t.hold else { continue }
            // Holdet ligger i en kalender denne enheten ikke har: la det stå i databasen (en enhet med kontoen kan
            // fjerne det) og si fra. Før ble feltet tømt etter et forsøk i feil kalender, og «Holdt av» ble stående.
            if let k = t.holdKalender, AlmanakkSynk.shared.lokalNøkkel(k) == nil { feilet += 1; continue }
            guard let key = t.holdKalender.flatMap({ AlmanakkSynk.shared.lokalNøkkel($0) }) ?? calendar.defaultCalendar?.id else { continue }
            let e = calendar.event(key + "|" + hold) ?? CalEvent(id: key + "|" + hold, calendarKey: key, eventID: hold, title: "",
                                                                 start: t.start, end: t.slutt, allDay: false)
            skalBort.append((t.id, e))
        }
        // Holdene fjernes samtidig, og databasen får ett kall for alle som ble borte (ytelse 22.12.2026: før ett
        // kall til Google og ett til databasen per tid, etter hverandre, mens siden sto låst)
        var borte: [UUID] = []
        await withTaskGroup(of: (UUID, Bool).self) { gruppe in
            for (tid, hendelse) in skalBort {
                gruppe.addTask { @MainActor in
                    do { try await calendar.delete(hendelse, scope: .this, send: false); return (tid, true) }
                    catch { return (tid, false) }
                }
            }
            for await (tid, ok) in gruppe {
                if ok { borte.append(tid) } else { feilet += 1 }
            }
        }
        // Holdene er borte: tøm feltene så de ikke prøves slettet igjen
        if !borte.isEmpty {
            let ider = borte.map(\.uuidString).joined(separator: ",")
            _ = try? await request("mote_forslag_tider?id=in.(" + ider + ")", method: "PATCH", body: ["hold": NSNull()])
        }
        return feilet
    }

    /// Sier fra når noen «Holdt av»-hendelser ble stående (vises der møteforslagene vises)
    private func siFra(_ ikkeFjernet: Int) {
        guard ikkeFjernet > 0 else { return }
        feil = ikkeFjernet == 1
            ? "Én «Holdt av»-hendelse kunne ikke fjernes fra kalenderen. Slett den i kalenderen."
            : "\(ikkeFjernet) «Holdt av»-hendelser kunne ikke fjernes fra kalenderen. Slett dem i kalenderen."
    }

    // MARK: Ledige tider

    /// Foreslår ledige tider de neste dagene innenfor arbeidstiden, unna hendelsene i kalenderne som vises.
    /// Heldagshendelser (reiser, bursdager) teller ikke som opptatt; nattevakter og andre tider gjør det.
    static func ledigeTider(varighetMin: Int, fra: Date = Date(), dager: Int = 14, fraKl: Int = 8, tilKl: Int = 16,
                            hverdager: Bool = true, antall: Int = 6, calendar: CalendarStore) -> [DateInterval] {
        let cal = CalendarMath.cal
        let lengde = TimeInterval(varighetMin * 60)
        var ut: [DateInterval] = []
        var dag = cal.startOfDay(for: CalendarMath.add(.day, 1, to: fra))
        for _ in 0..<dager {
            defer { dag = CalendarMath.add(.day, 1, to: dag) }
            let ukedag = cal.component(.weekday, from: dag)
            if hverdager && (ukedag == 1 || ukedag == 7) { continue }
            let opptatt = calendar.events(on: dag).filter { !$0.allDay }.map { DateInterval(start: $0.start, end: max($0.end, $0.start)) }
            var funnet: [DateInterval] = []
            var t = cal.date(bySettingHour: fraKl, minute: 0, second: 0, of: dag) ?? dag
            let grense = cal.date(bySettingHour: tilKl, minute: 0, second: 0, of: dag) ?? dag
            while t.addingTimeInterval(lengde) <= grense {
                let forslag = DateInterval(start: t, duration: lengde)
                let ledig = !opptatt.contains { $0.start < forslag.end && $0.end > forslag.start }
                // Høyst to forslag per dag, ett før og ett etter lunsj
                if ledig, funnet.isEmpty || (cal.component(.hour, from: t) >= 12 && cal.component(.hour, from: funnet[0].start) < 12) {
                    funnet.append(forslag)
                    if funnet.count == 2 { break }
                    t = max(t.addingTimeInterval(lengde), cal.date(bySettingHour: 12, minute: 0, second: 0, of: dag) ?? t)
                    continue
                }
                t = t.addingTimeInterval(1800)
            }
            ut += funnet
            if ut.count >= antall { break }
        }
        return Array(ut.prefix(antall))
    }

    // MARK: Nettverk

    private func request(_ sti: String, method: String = "GET", body: Any? = nil, prefer: String? = nil,
                         nyttForsøk: Bool = true) async throws -> Data {
        guard let tilgang = await AlmanakkSynk.shared.tilgang() else { throw Feil.ikkeInnlogget }
        var r = URLRequest(url: URL(string: AlmanakkSynk.supabaseURL + "/rest/v1/" + sti)!)
        r.httpMethod = method
        r.timeoutInterval = 20
        r.setValue(AlmanakkSynk.nokkel, forHTTPHeaderField: "apikey")
        r.setValue("Bearer " + tilgang, forHTTPHeaderField: "Authorization")
        if let body {
            r.setValue("application/json", forHTTPHeaderField: "Content-Type")
            r.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        if let prefer { r.setValue(prefer, forHTTPHeaderField: "Prefer") }
        let (data, svar) = try await URLSession.shared.data(for: r)
        let kode = (svar as? HTTPURLResponse)?.statusCode ?? 0
        // Utløpt nøkkel fordi fornyingen feilet et øyeblikk (nettet ikke oppe da Mac-en våknet, app_feil 23.12.2026):
        // kallet ble ikke utført, så det er trygt å fornye og prøve én gang til før Tor får beskjed – som i Brev
        if kode == 401, nyttForsøk, Self.erUtloptNokkel(data) {
            try await Task.sleep(nanoseconds: 2_000_000_000)
            return try await request(sti, method: method, body: body, prefer: prefer, nyttForsøk: false)
        }
        if kode == 401, nyttForsøk, await AlmanakkSynk.Innlogging.etterAvslag(tilgang) != nil {
            return try await request(sti, method: method, body: body, prefer: prefer, nyttForsøk: false)
        }
        guard (200..<300).contains(kode) else { throw Feil.server(kode, String(data: data, encoding: .utf8) ?? "") }
        return data
    }

    /// Supabase svarer 401 «JWT expired» (PGRST303) når appen sendte en nøkkel som alt var utløpt
    static func erUtloptNokkel(_ data: Data) -> Bool {
        let tekst = String(decoding: data.prefix(500), as: UTF8.self)
        return tekst.contains("PGRST303") || tekst.contains("JWT expired")
    }

    static let iso: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    /// Supabase gir tider med mikrosekunder («2026-12-03T11:46:04.232762+00:00»)
    static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .custom { dec in
            let s = try dec.singleValueContainer().decode(String.self)
            var t = s.replacingOccurrences(of: " ", with: "T")
            if let punktum = t.firstIndex(of: "."),
               let slutt = t[punktum...].firstIndex(where: { $0 == "+" || $0 == "-" || $0 == "Z" }) {
                t.removeSubrange(punktum..<slutt)
            }
            // Uten regex og uten ny formatter per dato (ytelse 22.12.2026): «+00» på slutten blir «+00:00»
            let hale = Array(t.suffix(3))
            if hale.count == 3, hale[0] == "+" || hale[0] == "-", hale[1].isNumber, hale[2].isNumber { t += ":00" }
            if let dato = try? Date(t, strategy: .iso8601) { return dato }
            throw DecodingError.dataCorrupted(.init(codingPath: dec.codingPath, debugDescription: "Ugyldig tid: \(s)"))
        }
        return d
    }()
}

/// Datotekster for Finn et tidspunkt, felles for iPhone og Mac (lå før som to kopier – gjennomgang 21.12.2026)
enum MoteforslagTekst {
    /// «tir. 12.»
    static func kortDag(_ d: Date) -> String {
        KalFmt.nb("EEE d.").string(from: d)
    }
    /// «Tirsdag 12. januar»
    static func dag(_ d: Date) -> String {
        KalFmt.nb("EEEE d. MMMM").string(from: d).capitalizedFirst
    }
    /// «45 min», «1 t», «1,5 t» (valgene er hele og halve timer)
    static func varighet(_ m: Int) -> String {
        m < 60 ? "\(m) min" : m % 60 == 0 ? "\(m / 60) t" : "\(m / 60),5 t"
    }
    /// Utkast i e-postprogrammet til de inviterte (Tor sender selv)
    static func epostUtkast(_ f: Moteforslag) -> URL {
        var c = URLComponents()
        c.scheme = "mailto"
        c.path = f.inviterte.map(\.epost).joined(separator: ",")
        let tekst = "Hei!\n\nJeg prøver å finne en tid for «\(f.tittel)». Kryss av for tidene som passer deg her:\n\(f.lenke.absoluteString)\n\nDet tar under ett minutt og krever ingen innlogging.\n\nHilsen Tor"
        c.queryItems = [URLQueryItem(name: "subject", value: "Når passer det? " + f.tittel),
                        URLQueryItem(name: "body", value: tekst)]
        return c.url ?? f.lenke
    }
}
