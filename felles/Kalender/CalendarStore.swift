// FELLES KALENDER (felles/Kalender, fra 3.12.2026) – se felles/README.md.
// Appens kroker (navn, feiltekst, widget) ligger i <app>/Services/KalenderApp.swift.
import Foundation
import Combine
import CryptoKit
import Network

/// Hvor mye av en gjentakende serie en endring eller sletting gjelder.
enum EditScope {
    case this, following, all
}

/// Kalenderdata for månedsvisningen og forslag fra e-post.
/// Det som vises oppå kalenderen: feilbanneret, «søket fant kanskje ikke alt» og angre-boblene
@MainActor
final class KalenderMelding: ObservableObject {
    @Published var error: String?
    @Published var feilTjeneste = "Google Kalender"
    @Published var feilkode: String?
    @Published var sokManglet: [String] = []
    @Published var sistSkjult: SkjultHendelse?
    @Published var sistSlettet: SlettetHendelse?
    @Published var sistFlyttet: FlyttetHendelse?
}

@MainActor
final class CalendarStore: ObservableObject {
    @Published private(set) var calendars: [GCalendar] = [] {
        didSet { dobbeltGyldig = false }   // dobbeltKalendere regnes ut på nytt bare når lista endres
    }
    /// Hendelser per dag (starten av dagen), alle kalendere – filtreres på kalendersett når de vises
    @Published private(set) var byDay: [Date: [CalEvent]] = [:] {
        didSet { dagVersjon &+= 1 }
    }
    /// Øker når `byDay` faktisk er byttet. `indeksVersjon` øker alt når et bakgrunnsbygg STARTER: en liste som ble regnet
    /// ut imens, ble lagret som ny og viste gamle vakter og folk etterpå (kontroll 22.12.2026)
    private(set) var dagVersjon = 0
    /// Kontoer der Brev må få tilgang til kalenderen (ny Google-innlogging)
    @Published private(set) var needsAccess: Set<UUID> = []
    /// Forslag fra Gjøreliste som vises midlertidig. Bare i minnet – lagres og synkes aldri (Gjoremalsforslag.swift).
    @Published var forslag: Gjoremalsforslag?
    /// Feil, søkemangler og angre-bobler ligger i en egen observerbar: bare banneret og boblen tegnes på nytt, ikke alle
    /// ukeradene (gk-felles-1-17). Visninger som viser noe av dette, må følge `melding`, ikke bare lageret.
    let melding = KalenderMelding()
    /// Feilen som vises i banneret øverst (designgjennomgang 20.12.2026: banner i stedet for popup).
    /// Settes den direkte, lagres den i feilloggen; `meldFeil` gir også tjeneste og feilkode.
    var error: String? {
        get { melding.error }
        set {
            let gammel = melding.error
            melding.error = newValue
            guard let tekst = newValue else { feilkode = nil; avvistOp = nil; return }
            if !iMeldFeil, tekst != gammel {
                feilTjeneste = KalenderApp.navn; feilkode = nil; avvistOp = nil
                KalenderFeil.logg("kalender", tekst)
            }
        }
    }
    /// Tjenesten som feilet og koden den svarte med, til banneret
    private(set) var feilTjeneste: String {
        get { melding.feilTjeneste }
        set { melding.feilTjeneste = newValue }
    }
    private(set) var feilkode: String? {
        get { melding.feilkode }
        set { melding.feilkode = newValue }
    }
    /// Endringen Google avviste, så «Prøv igjen» kan sende den på nytt
    private var avvistOp: KoOp?
    /// Kalenderne som ikke svarte i siste søk (vises øverst i søket med «Prøv igjen»)
    var sokManglet: [String] {
        get { melding.sokManglet }
        set { if melding.sokManglet != newValue { melding.sokManglet = newValue } }
    }
    private var iMeldFeil = false
    /// Ikke @Published: ingen visning leser den, og hver endring tegnet alle ukeradene på nytt (ytelse 22.12.2026)
    private(set) var isLoading = false
    /// Sist skjulte hendelse – viser angre-boblen (Skjul.swift, 3.12.2026)
    var sistSkjult: SkjultHendelse? {
        get { melding.sistSkjult }
        set { melding.sistSkjult = newValue }
    }
    /// Sist slettede hendelse – angre-boblen (designgjennomgang 20.12.2026). Google får slettingen først når boblen er borte.
    var sistSlettet: SlettetHendelse? {
        get { melding.sistSlettet }
        set { melding.sistSlettet = newValue }
    }
    /// Slettinger som venter på angre-boblen: køen sender dem ikke ennå
    private var holdtTilbake: Set<UUID> = []
    /// Det som er slettet og fortsatt kan angres, etter id-en til hendelsen (Hjemme har flere i lista «Nylig gjort»)
    private var kanAngres: [String: SlettetHendelse] = [:]

    let accounts: AccountStore
    let settings: SettingsStore

    /// Ikke private: appenes egne utvidelser (f.eks. Brevs invitasjoner) bruker dem
    var allEvents: [String: CalEvent] = [:]
    private var loadedMonths: Set<String> = []
    private var loadingMonths: Set<String> = []
    private var calendarsLoaded = false
    private var lastMonth = CalendarMath.startOfMonth(Date())
    /// Måneden kalenderskjermen viser nå (settes bare av skjermene, `ensureLoaded(…, vist: true)`). Brukes når
    /// appen kommer fram og etter endringer i en serie, så det er måneden Tor ser på som hentes – ikke månedene
    /// rundt i dag (ytelse 22.12.2026).
    private(set) var vistMaaned: Date?
    /// Siste vellykkede «hent alt» (når den startet, og for hvilken måned)
    private var sistFullHentet: (tid: Date, maaned: Date)?
    /// Når Google sist svarte på «hent alt» (klokka viser hvor fersk kalenderen er)
    var sistHentet: Date? { sistFullHentet?.tid }
    /// Sist Tor selv endret noe i kalenderen i appen
    private var sistEgenEndring: Date?
    /// Resten av hurtigbufferen leses i bakgrunnen etter oppstart; henting venter til den er ferdig
    private var startLesing: Task<Void, Never>?
    /// Måneder appen har et helt bilde av (hentet fra Google eller lest fra disk) – bare de lagres på disk
    private var kjenteMaaneder: Set<String> = []
    private var masterCache: [String: [String]] = [:]

    private var bag = Set<AnyCancellable>()

    init(accounts: AccountStore, settings: SettingsStore) {
        self.accounts = accounts
        self.settings = settings
        // Visningen tegnes på nytt når innstillingene endres (f.eks. skjul bursdager)
        settings.objectWillChange
            .sink { [weak self] _ in
                // Kalendersettet kan være endret: dobbeltKalendere regnes ut på nytt. objectWillChange kommer FØR
                // endringen, så bufferen nullstilles også rett etterpå (ellers kunne den blitt fylt med det gamle)
                self?.dobbeltGyldig = false
                Task { @MainActor [weak self] in self?.dobbeltGyldig = false }
                self?.objectWillChange.send()
                KalenderApp.oppdatert()
            }
            .store(in: &bag)
        KalenderApp.koble(self)
        // Midnatt mens appen står åpen: «i dag» flytter seg i måneds-, uke- og dagsvisningen. Bare markeringen tegnes
        // på nytt – dagen og måneden Tor står i, blir stående (kontroll 22.12.2026)
        NotificationCenter.default.publisher(for: .NSCalendarDayChanged)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &bag)
        // Vis det som sist ble hentet med en gang, også uten nett (fra 30.11.2026).
        // Bare månedene rundt i dag leses ved oppstart; eldre og nyere leses når du ruller dit (7.12.2026).
        let iDag = CalendarMath.startOfMonth(Date())
        let naer = (-6...18).map { CalendarMath.monthKey(CalendarMath.add(.month, $0, to: iDag)) }
        if let gammel = Self.lesGammelCache() {
            // Første oppstart etter byttet: den gamle store fila flyttes over i månedsfiler
            calendars = gammel.calendars
            for e in gammel.events { allEvents[e.id] = e }
            kjenteMaaneder = Set(naer)
        } else {
            calendars = Maanedslager.lesKalendere() ?? []
            // Ytelse 22.12.2026: før ble alle 25 månedsfilene lest og hele indeksen bygget på hovedtråden før
            // første skjerm. Nå leses bare det første skjermbildet trenger (måneden før, denne og de to neste;
            // i Brev ingenting, kalenderen er ikke første skjerm der). Resten leses i bakgrunnen rett etter.
            var straks: [String] = []
            for m in KalenderApp.startMaaneder() {
                let start = CalendarMath.startOfMonth(m)
                for n in -1...2 {
                    let k = CalendarMath.monthKey(CalendarMath.add(.month, n, to: start))
                    if !straks.contains(k) { straks.append(k) }
                }
            }
            if !straks.isEmpty {
                let lest = Maanedslager.les(straks)
                for e in lest.hendelser { allEvents[e.id] = e }
                kjenteMaaneder = lest.funnet
                Task { await Maanedslager.shared.husk(lest.summer) }
            }
            let resten = naer.filter { !straks.contains($0) }
            let ingenLest = straks.isEmpty
            startLesing = Task { [weak self] in
                let lest = await Task.detached(priority: .userInitiated) { Maanedslager.les(resten) }.value
                await self?.flettInnFraDisk(lest, byggUansett: ingenLest)
                self?.startLesing = nil
            }
        }
        // Leses ingenting før første skjerm (Brev), bygges indeksen når bakgrunnslesingen er ferdig
        if !allEvents.isEmpty || (!calendars.isEmpty && startLesing == nil) { rebuild() }
        if !ko.isEmpty { startNettvakt() }
    }

    /// Legger inn månedene som ble lest fra disk i bakgrunnen etter oppstart. Det som alt vises, røres ikke:
    /// bare hendelser appen ikke har fra før legges til, så ingenting blinker eller flytter seg.
    private func flettInnFraDisk(_ lest: Maanedslager.Lest, byggUansett: Bool) async {
        await Maanedslager.shared.husk(lest.summer)
        guard !lest.funnet.isEmpty else {
            if byggUansett, !calendars.isEmpty { rebuild() }
            return
        }
        let finnes = Set(calendars.map(\.id))
        let slettet = slettedeIds()
        for e in lest.hendelser where allEvents[e.id] == nil && !slettet.contains(e.id)
            && (finnes.isEmpty || finnes.contains(e.calendarKey)) {
            // En måned som alt er hentet fersk fra Google, skal ikke få tilbake noe som er slettet der
            if !loadedMonths.isEmpty, Maanedslager.maaneder(for: e).contains(where: { loadedMonths.contains($0) }) { continue }
            allEvents[e.id] = e
        }
        kjenteMaaneder.formUnion(lest.funnet)
        await rebuildIBakgrunnen(from: .distantPast, to: .distantFuture)
    }

    // MARK: Kø uten nett (01.12.2026)
    // Nye, endrede og slettede hendelser uten nett vises med en gang og legges i en kø på telefonen
    // (`almanakk-ko.json`). Køen sendes til Google når nettet er tilbake, når appen åpnes og ved oppdatering.

    struct KoOp: Codable, Identifiable {
        var id = UUID()
        var slett = false
        var title = "", start = Date(), end = Date(), allDay = false, location = "", notes = ""
        var existing: CalEvent?
        var recurrence: RecurrenceRule?
        var attendees: [Attendee] = []
        var alertMinutes: Int?
        var targetKey = ""
        var scope = "this"
        var send = false
        var tempId: String?
        var event: CalEvent?
        var vedlegg: [Vedlegg]?
        /// Id-en Google får for en ny hendelse (laget i appen), så et nytt forsøk etter tidsavbrudd ikke lager
        /// hendelsen to ganger (gjennomgang 12.12.2026). Valgfri: eldre køfiler leses fortsatt.
        var klientId: String?
        /// Gjentakelsen var hentet i skjemaet, så recurrence == nil betyr «Aldri» (feiljakt gk-felles-14). Valgfri.
        var gjentakelseHentet: Bool?
        /// En ny hendelse Google kan ha fått uten at svaret kom fram, og om den er endret her etterpå (kontroll 22.12.2026)
        var forsokt: Bool?
        var endretEtterForsok: Bool?

        var draft: EventDraft {
            var d = EventDraft(title: title, start: start, end: end, allDay: allDay, location: location, notes: notes,
                               existing: existing, recurrence: recurrence, attendees: attendees, alertMinutes: alertMinutes)
            d.sourceItemID = nil
            d.vedlegg = vedlegg
            d.gjentakelseHentet = gjentakelseHentet ?? false
            return d
        }
        var editScope: EditScope { scope == "all" ? .all : scope == "following" ? .following : .this }
        static func navn(_ s: EditScope) -> String { switch s { case .all: "all"; case .following: "following"; case .this: "this" } }
    }

    /// Ikke @Published: ingen visning leser køen – hendelsene den gjelder, ligger i byDay (gk-felles-1-17)
    private(set) var ko: [KoOp] = CalendarStore.lesKo()
    private var sender = false

    /// Hendelser som nettopp er slettet (Tor 10.12.2026: måtte slette to ganger). En henting fra Google som
    /// startet før slettingen kom fram, har dem fortsatt med – de skal ikke legges tilbake.
    private var nyligSlettet: [String: Date] = [:]
    private func merkSlettet(_ ids: [String]) {
        let naa = Date()
        sistEgenEndring = naa
        for id in ids { nyligSlettet[id] = naa }
    }
    /// Slettet de siste to minuttene, eller ligger i køen og venter på å bli slettet hos Google
    private func slettedeIds() -> Set<String> {
        let grense = Date().addingTimeInterval(-120)
        nyligSlettet = nyligSlettet.filter { $0.value > grense }
        return Set(nyligSlettet.keys).union(ko.compactMap { $0.slett ? $0.event?.id : nil })
    }
    private var nett: NWPathMonitor?

    nonisolated private static var koURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("almanakk-ko.json")   // navnet beholdes (ligger i hver apps egen mappe)
    }
    nonisolated private static func lesKo() -> [KoOp] {
        guard let d = try? Data(contentsOf: koURL) else { return [] }
        return (try? JSONDecoder().decode([KoOp].self, from: d)) ?? []
    }
    private func lagreKo() {
        if let d = try? JSONEncoder().encode(ko) { try? d.write(to: Self.koURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]) }
    }

    nonisolated static func erTravel(_ e: Error) -> Bool {
        if case CalendarAPIError.travel = e { return true }
        return false
    }

    static func erNettfeil(_ e: Error) -> Bool {
        if erTravel(e) { return true }
        if e is URLError { return true }
        if e is CancellationError { return true }   // oppgaven ble avbrutt mens den ventet: endringen blir i køen
        // Utløpt Google-innlogging: endringen blir liggende i køen til Tor har logget inn igjen (gjennomgang 12.12.2026)
        if case CalendarAPIError.needsCalendarAccess = e { return true }
        // Google nede et øyeblikk (5xx/408): behold endringen i køen og prøv igjen (gjennomgangen 7.12.2026)
        if case CalendarAPIError.server(let t) = e, t.hasPrefix("HTTP 5") || t.hasPrefix("HTTP 408") { return true }
        let n = e as NSError
        return n.domain == NSURLErrorDomain
    }

    /// Forespørselen kom aldri ut av enheten, så Google kan ikke ha gjort noe
    nonisolated private static func aldriSendt(_ e: Error) -> Bool {
        guard let u = e as? URLError else { return false }
        return [.notConnectedToInternet, .dataNotAllowed, .internationalRoamingOff, .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed].contains(u.code)
    }

    /// Lagrer en hendelse. Uten nett legges den i køen og vises med en gang.
    func save(_ draft: EventDraft, in target: GCalendar, scope: EditScope, send: Bool) async throws -> String? {
        await sendKo()
        do {
            guard ko.isEmpty else { throw URLError(.notConnectedToInternet) }   // eldre endringer må først
            // Samme id i det direkte forsøket og i køen etterpå (draft.id er stabil), så det ikke blir to hendelser
            return try await saveNett(draft, in: target, scope: scope, send: send, klientId: GoogleCalendarAPI.klientId(draft.id))
        } catch let error where Self.erNettfeil(error) {
            let id = leggIKo(draft, in: target, scope: scope, send: send)
            if !Self.aldriSendt(error), let i = ko.firstIndex(where: { $0.tempId == id }) { ko[i].forsokt = true; lagreKo() }
            startNettvakt()
            return id
        } catch CalendarAPIError.lagretUlest where draft.existing == nil {
            // Hendelsen ER laget. Feil her fikk Tor til å trykke en gang til, og gjestene fikk to invitasjoner (kontroll 22.12.2026)
            await reloadEvents()
            return target.id + "|" + GoogleCalendarAPI.klientId(draft.id)
        }
    }

    /// Lagrer uten å vente (Tor 2.12.2026): endringen vises med en gang, skjemaet kan lukkes,
    /// og den sendes til Google i bakgrunnen gjennom køen (som tåler at appen lukkes og at nettet er borte).
    /// Feiler Google, vises det som feilmelding (`error`).
    @discardableResult
    func lagreIBakgrunnen(_ draft: EventDraft, in target: GCalendar, scope: EditScope, send: Bool) -> String {
        // Nye møter i en møteromskalender lagres i kasserer-kalenderen med rommet som gjest (Tor 15.12.2026)
        var draft = draft
        let target = calendar(moteromTilKasserer(&draft, key: target.id)) ?? target
        // Booket møterom svarer alltid «Ja» (Tor 15.12.2026)
        let romIDer = Set(moterom.map { $0.calendarID.lowercased() })
        // Bare når rommet ikke har svart: et rom som har sagt nei (dobbeltbooket) skal ikke bli «Ja» ved neste endring
        // (feiljakt 2026-12-16)
        for i in draft.attendees.indices where romIDer.contains(draft.attendees[i].email.lowercased())
            && (draft.attendees[i].status == nil || draft.attendees[i].status == "needsAction") {
            draft.attendees[i].status = "accepted"
        }
        if let e = draft.existing { Reisevarsel.flyttet(e.id, nyStart: draft.start) }
        let id = leggIKo(draft, in: target, scope: scope, send: send)
        Task {
            await sendKo()
            if !ko.isEmpty { startNettvakt() }
        }
        return id
    }

    /// Legger endringen i køen og viser den med en gang
    private func leggIKo(_ draft: EventDraft, in target: GCalendar, scope: EditScope, send: Bool) -> String {
        // Endring av en hendelse som er laget uten nett og ikke sendt ennå: skrives inn i «ny»-operasjonen,
        // ellers prøvde køen å endre en id Google ikke kjenner (HTTP 404, gjennomgang 12.12.2026).
        // Ikke den som sendes akkurat nå – den får endringen som egen operasjon etterpå.
        let usendt: Int? = draft.existing.flatMap { e -> Int? in
            guard e.id.hasPrefix("lokal-"), let i = ko.firstIndex(where: { $0.tempId == e.id }) else { return nil }
            return (sender && i == 0) ? nil : i
        }
        var op = KoOp(title: draft.title, start: draft.start, end: draft.end, allDay: draft.allDay, location: draft.location,
                      notes: draft.notes, existing: usendt == nil ? draft.existing : nil, recurrence: draft.recurrence,
                      attendees: draft.attendees, alertMinutes: draft.alertMinutes, targetKey: target.id,
                      scope: KoOp.navn(usendt == nil ? scope : .this), send: send)
        op.vedlegg = draft.vedlegg
        op.klientId = GoogleCalendarAPI.klientId(draft.id)
        op.gjentakelseHentet = draft.gjentakelseHentet
        let id = draft.existing?.id ?? "lokal-" + op.id.uuidString
        if draft.existing == nil || usendt != nil { op.tempId = id }
        // Valgte Tor «Lagre og send invitasjon» da hendelsen ble laget, gjelder det fortsatt når den rettes før den er sendt.
        // Før tok en ny lagring uten sending over, og gjestene fikk aldri invitasjonen (kontroll 22.12.2026)
        if let i = usendt {
            op.id = ko[i].id; op.klientId = ko[i].klientId
            op.send = send || ko[i].send
            op.forsokt = ko[i].forsokt
            op.endretEtterForsok = ko[i].forsokt == true ? true : nil
        }
        // Samme hendelse endret én gang til før den første endringen er sendt: slås sammen til én. Hver for seg ga
        // «denne og fremtidige» uten nett to nye serier oppå hverandre (kontroll 22.12.2026)
        let slaasSammen: Int? = usendt == nil ? sisteUsendteEndring(av: draft.existing, scope: scope) : nil
        if let i = slaasSammen {
            op.id = ko[i].id
            op.klientId = ko[i].klientId
            op.existing = ko[i].existing
            op.send = send || ko[i].send
            if draft.recurrence == nil, !draft.gjentakelseHentet {
                op.recurrence = ko[i].recurrence
                op.gjentakelseHentet = ko[i].gjentakelseHentet
            }
        }
        var vist = CalEvent(id: id, calendarKey: target.id, eventID: draft.existing?.eventID ?? id, title: draft.title,
                            start: draft.start, end: draft.allDay ? CalendarMath.add(.day, 1, to: CalendarMath.cal.startOfDay(for: draft.end)) : draft.end,
                            allDay: draft.allDay, location: draft.location.isEmpty ? nil : draft.location,
                            notes: draft.notes.isEmpty ? nil : draft.notes, recurringEventID: draft.existing?.recurringEventID,
                            attendees: draft.attendees, alertMinutes: draft.alertMinutes,
                            videoURL: CalEvent.videoLenke([draft.location, draft.notes]))
        vist.vedlegg = draft.vedlegg ?? draft.existing?.vedlegg
        if draft.alertMinutes == draft.existing?.alertMinutes { vist.paaminnelser = draft.existing?.paaminnelser }
        // Flyttet til en annen kalender: den gamle forsvinner med en gang
        if let gammel = draft.existing, gammel.calendarKey != target.id { allEvents[gammel.id] = nil }
        allEvents[id] = vist
        if let i = usendt ?? slaasSammen { ko[i] = op } else { ko.append(op) }
        sistEgenEndring = Date()
        lagreKo(); rebuild()
        return id
    }

    /// Plassen i køen til en endring av samme hendelse som ikke er sendt, og som ingenting senere i køen bygger på
    private func sisteUsendteEndring(av e: CalEvent?, scope: EditScope) -> Int? {
        guard let e, let i = ko.lastIndex(where: { !$0.slett && $0.tempId == nil && $0.existing?.id == e.id }),
              !(sender && i == 0), ko[i].scope == KoOp.navn(scope) else { return nil }
        let senere = ko[(i + 1)...].contains { op in
            guard let annen = op.existing ?? op.event else { return false }
            return annen.id == e.id || (e.recurringEventID != nil && annen.recurringEventID == e.recurringEventID)
        }
        return senere ? nil : i
    }

    /// Slettingen senere i køen som gjør denne endringen overflødig (hendelsen er endret og så slettet før noe ble sendt)
    private func slettingSomDekker(_ op: KoOp) -> KoOp? {
        guard !op.slett, let e = op.existing else { return nil }
        return ko.first { s in
            guard s.slett, s.event?.id == e.id else { return false }
            if e.recurringEventID == nil || s.editScope == .all { return true }
            return s.scope == op.scope || (s.editScope == .following && op.editScope == .this)
        }
    }

    /// Sletter en hendelse. Uten nett forsvinner den med en gang og slettes hos Google når nettet er tilbake.
    func delete(_ event: CalEvent, scope: EditScope, send: Bool) async throws {
        if event.id.hasPrefix("lokal-") {
            // Laget uten nett og aldri sendt: fjern den fra køen – FØR køen sendes, ellers ble den laget hos Google
            // i samme øyeblikk og sto igjen der («Holdt av» som ingen visste om, kontroll 22.12.2026)
            fjernLokal(event, send: send); return
        }
        await sendKo()
        do {
            guard ko.isEmpty else { throw URLError(.notConnectedToInternet) }
            try await deleteNett(event, scope: scope, send: send)
        } catch let error where Self.erNettfeil(error) {
            ko.append(KoOp(slett: true, scope: KoOp.navn(scope), send: send, event: event)); lagreKo()
            merkSlettet([event.id])
            allEvents[event.id] = nil; rebuild(); startNettvakt()
        }
    }

    /// En hendelse som er laget i appen og ikke bekreftet av Google ennå, slettes. Sendes den akkurat nå,
    /// slettes den hos Google rett etterpå – før kom den tilbake (gjennomgang 12.12.2026).
    /// `send`: gjestene får avlysning, men bare når invitasjonen ble sendt. Før gikk slettingen alltid stille, også når
    /// knappen sa «Slett og send avlysning» (kontroll 22.12.2026).
    private func fjernLokal(_ event: CalEvent, send: Bool) {
        if sender, let op = ko.first, op.tempId == event.id {
            ko.append(KoOp(slett: true, send: send && op.send, event: event))
            merkSlettet([event.id])
        } else {
            let usikker = ko.first { $0.tempId == event.id && $0.forsokt == true }
            ko.removeAll { $0.tempId == event.id || $0.existing?.id == event.id }
            // Google kan ha laget den uten at svaret kom fram: slett den der også (finnes den ikke, er det ingen feil).
            // Før ble den stående hos Google, og gjestene beholdt invitasjonen (kontroll 22.12.2026)
            if let op = usikker {
                let gid = op.klientId ?? GoogleCalendarAPI.klientId(op.id)
                let e = CalEvent(id: op.targetKey + "|" + gid, calendarKey: op.targetKey, eventID: gid, title: op.title,
                                 start: op.start, end: op.end, allDay: op.allDay)
                ko.append(KoOp(slett: true, send: send && op.send, event: e))
                merkSlettet([e.id])
                Task {
                    await sendKo()
                    if !ko.isEmpty { startNettvakt() }
                }
            }
        }
        lagreKo()
        allEvents[event.id] = nil
        fjernFraVisning([event.id])
    }

    /// Sletter uten å vente (Tor 4.12.2026, samme som «Lagre» 2.12): hendelsen forsvinner og kortet kan lukkes
    /// med en gang, og slettingen sendes til Google i bakgrunnen gjennom køen (tåler at nettet er borte).
    /// Feiler Google, vises det som feilmelding og hendelsen hentes tilbake.
    /// `angretid`: så lenge Google venter på slettingen. Svaret sier om den kan angres.
    @discardableResult
    func slettIBakgrunnen(_ event: CalEvent, scope: EditScope, send: Bool, angretid: Double = 6.5) -> Bool {
        if event.id.hasPrefix("lokal-") {
            fjernLokal(event, send: send); return false
        }
        // Dobbelttrykk på Slett: den andre slettingen ble liggende i køen, så Angre fjernet bare den ene og
        // hendelsen ble slettet likevel (gjennomgang 21.12.2026). Én sletting per hendelse.
        if ko.contains(where: { $0.slett && $0.event?.id == event.id }) { return kanAngres[event.id] != nil }
        // Også fra hurtigtasten på Mac: en kollegas vakt eller en kalender han bare kan lese, slettes aldri herfra (feiljakt 25.12.2026)
        guard kanEndres(event) else {
            meldFeil("«\(event.title)» ligger i en kalender du ikke kan endre herfra.")
            return false
        }
        melding.sistFlyttet = nil
        let op = KoOp(slett: true, scope: KoOp.navn(scope), send: send, event: event)
        ko.append(op); lagreKo()
        var fjernet = [event.id]
        var borte = [allEvents[event.id] ?? event]
        allEvents[event.id] = nil
        // Serier: fjern også de andre forekomstene som blir borte, så kalenderen ser riktig ut med en gang
        if let rid = event.recurringEventID, scope != .this {
            for (id, e) in allEvents where e.recurringEventID == rid && (scope == .all || e.start >= event.start) {
                allEvents[id] = nil
                fjernet.append(id)
                borte.append(e)
            }
        }
        // Samme kalender fra flere kontoer: fjern også kopien i den skjulte kalenderen. Ellers mistet den
        // tvillingen sin og dukket opp i stedet for den slettede til neste henting (Tor 18.12.2026:
        // «når jeg først sletter den første så popper en ny opp»). Google får bare én sletting.
        // (Serier med «denne og senere»/«alle» er dekket over, siden serie-id-en er lik på alle kontoene.)
        let nøkkel = Self.tvillingNøkkel(event)
        for (id, e) in allEvents where Self.tvillingNøkkel(e) == nøkkel {
            allEvents[id] = nil
            fjernet.append(id)
            borte.append(e)
        }
        merkSlettet(fjernet)
        fjernFraVisning(Set(fjernet))
        for id in fjernet { Reisevarsel.fjern(id) }
        // Slettes med en gang på skjermen, med angre-boble (designgjennomgang 20.12.2026). Google får slettingen
        // når boblen er borte; lukkes appen før det, ligger den i køen og sendes neste gang.
        holdtTilbake.insert(op.id)
        let slettet = SlettetHendelse(tittel: event.title, opId: op.id, fjernet: borte)
        sistSlettet = slettet
        kanAngres[event.id] = slettet
        Task {
            try? await Task.sleep(for: .seconds(angretid))
            holdtTilbake.remove(op.id)
            if kanAngres[event.id]?.opId == op.id { kanAngres[event.id] = nil }
            if sistSlettet?.opId == op.id { sistSlettet = nil }
            await sendKo()
            if !ko.isEmpty { startNettvakt() }
        }
        return true
    }

    /// Angrer siste sletting, så lenge Google ikke har fått den ennå
    func angreSlett() {
        guard let s = sistSlettet else { return }
        angre(s)
    }
    /// Angrer slettingen av akkurat denne hendelsen. false: for sent.
    func angreSlett(_ id: String) -> Bool { kanAngres[id].map(angre) ?? false }
    @discardableResult
    private func angre(_ s: SlettetHendelse) -> Bool {
        if sistSlettet?.opId == s.opId { sistSlettet = nil }
        kanAngres = kanAngres.filter { $0.value.opId != s.opId }
        guard holdtTilbake.contains(s.opId), let i = ko.firstIndex(where: { $0.id == s.opId }) else { return false }
        holdtTilbake.remove(s.opId)
        ko.remove(at: i); lagreKo()
        for e in s.fjernet {
            allEvents[e.id] = e
            nyligSlettet[e.id] = nil
        }
        sistEgenEndring = Date()
        rebuild()
        Task { await sendKo() }
        return true
    }

    /// Sender køen i rekkefølge. Stopper ved nettfeil; andre feil hoppes over (vises som feilmelding).
    func sendKo() async {
        guard !sender, !ko.isEmpty else { return }
        sender = true
        defer { sender = false }
        while let op = ko.first {
            if holdtTilbake.contains(op.id) { return }   // venter på angre-boblen; sendes når den er borte
            // Endret og så slettet før noe ble sendt: bare slettingen går, og på hendelsen slik Google har den. Ellers ga
            // «denne og fremtidige» en ny serie som sto igjen etter slettingen (kontroll 22.12.2026)
            if let s = slettingSomDekker(op) {
                if holdtTilbake.contains(s.id) { return }   // kan angres ennå, og da skal endringen med
                if let i = ko.firstIndex(where: { $0.id == s.id }) { ko[i].event = op.existing }
                ko.removeAll { $0.id == op.id }; lagreKo()
                continue
            }
            do {
                if op.slett, let e = op.event, calendar(e.calendarKey) == nil, !calendarsLoaded || !needsAccess.isEmpty {
                    return   // kalenderen kan komme tilbake etter innlogging: behold slettingen
                }
                if op.slett, let e = op.event {
                    try await deleteNett(e, scope: op.editScope, send: op.send)
                } else if let target = calendar(op.targetKey) {
                    let klientId = op.klientId ?? GoogleCalendarAPI.klientId(op.id)
                    if op.tempId != nil, op.forsokt != true { settForsokt(op.id, true) }
                    let nyId: String?
                    do {
                        nyId = try await saveNett(op.draft, in: target, scope: op.editScope, send: op.send, klientId: klientId)
                    } catch let feil where op.tempId != nil && op.forsokt != true && Self.aldriSendt(feil) {
                        settForsokt(op.id, nil)
                        throw feil
                    }
                    // Kom et tidligere forsøk fram, svarte Google med hendelsen slik den var da: legg inn det som er endret siden
                    // (før gikk endringen tapt uten beskjed, kontroll 22.12.2026)
                    if op.endretEtterForsok == true { try await etterslep(op, nyId, klientId: klientId, in: target) }
                    // Den midlertidige hendelsen fjernes først når Google har lagret (før forsvant den ved nettfeil)
                    if let t = op.tempId { await byttLokal(t, med: nyId, sendt: op.id) }
                } else if !calendarsLoaded || !needsAccess.isEmpty {
                    return   // kalenderlista er ikke hentet ennå, eller kommer tilbake etter innlogging: behold endringen
                } else {
                    // Vises som feil i stedet for at endringen forsvinner stille (gjennomgang 12.12.2026)
                    throw CalendarAPIError.server("fant ikke kalenderen endringen skulle til")
                }
                ko.removeAll { $0.id == op.id }; lagreKo()
            } catch let error where Self.erNettfeil(error) {
                return
            } catch CalendarAPIError.lagretUlest {
                // Google lagret endringen; bare svaret var uleselig. Ingen feilmelding – hent det som faktisk ligger der
                // (Tor 14.12.2026: feilboks selv om endringen var lagret)
                ko.removeAll { $0.id == op.id }; lagreKo()
                if let t = op.tempId { allEvents[t] = nil; rebuild() }
                await reloadEvents()
                // Senere endring/sletting i køen av den samme nye hendelsen skal peke på den ekte, ikke «lokal-…»
                // (før ble de fjernet fra køen og hendelsen kom tilbake – feiljakt 2026-12-16)
                if let t = op.tempId { await byttLokal(t, med: ekteId(for: op), sendt: op.id) }
            } catch {
                ko.removeAll { $0.id == op.id }; lagreKo()
                meldFeil("En endring i kalenderen kunne ikke lagres: " + KalenderApp.beskriv(error), feil: error,
                         sted: "kalender-ko",
                         detaljer: ["slett": op.slett ? "ja" : "nei",
                                    "til": op.targetKey, "fra": op.existing?.calendarKey ?? op.event?.calendarKey ?? "-",
                                    "tittel": op.title])
                avvistOp = op
                // Det som ble vist med en gang, stemmer ikke: hent fra Google på nytt
                if let t = op.tempId { allEvents[t] = nil; rebuild() }
                // En sletting Google avviste: hendelsen finnes fortsatt og skal vises igjen med en gang
                if op.slett { nyligSlettet.removeAll() }
                await reloadEvents()
            }
        }
        rebuild()
    }

    private func settForsokt(_ id: UUID, _ verdi: Bool?) {
        guard let i = ko.firstIndex(where: { $0.id == id }) else { return }
        ko[i].forsokt = verdi; lagreKo()
    }

    /// Endringene i en ny hendelse som Google alt hadde fått i et tidligere forsøk
    private func etterslep(_ op: KoOp, _ nyId: String?, klientId: String, in target: GCalendar) async throws {
        guard op.recurrence == nil, let e = nyId.flatMap({ allEvents[$0] }) else { return }
        let d = op.draft
        let felt = GoogleCalendarAPI.fields(for: d, start: d.start, end: d.end)
        let slutt = d.allDay ? CalendarMath.add(.day, 1, to: CalendarMath.cal.startOfDay(for: d.end))
            : (d.end > d.start ? d.end : d.start.addingTimeInterval(3600))
        let gjester = Set(e.attendees.map { $0.email.lowercased() })
        let likt = e.title == felt["summary"] as? String && e.allDay == d.allDay
            && abs(e.start.timeIntervalSince(d.start)) < 60 && abs(e.end.timeIntervalSince(slutt)) < 60
            && (e.location ?? "") == d.location && (e.notes ?? "") == d.notes
            && gjester == Set(d.attendees.map { $0.email.lowercased() })
        guard !likt else { return }
        settLagret(try await GoogleCalendarAPI.patch(klientId, in: target, fields: felt, send: op.send))
    }

    /// Id-en til hendelsen Google faktisk lagret for en ny hendelse fra køen (når svaret var uleselig), etter
    /// `reloadEvents()`: først Googles id (appens klientId), ellers samme kalender, tittel og start.
    /// Serier gis som «kalendernøkkel|serie-id», som byttLokal slår opp som serie.
    private func ekteId(for op: KoOp) -> String? {
        let kid = op.klientId ?? GoogleCalendarAPI.klientId(op.id)
        let nokkel = op.targetKey + "|" + kid
        if allEvents[nokkel] != nil { return nokkel }
        if allEvents.values.contains(where: { $0.calendarKey == op.targetKey && $0.recurringEventID == kid }) { return nokkel }
        let cal = CalendarMath.cal
        let treff = allEvents.values.filter { e in
            !e.id.hasPrefix("lokal-") && e.calendarKey == op.targetKey && e.title == op.title && e.allDay == op.allDay
                && (op.allDay ? cal.isDate(e.start, inSameDayAs: op.start) : abs(e.start.timeIntervalSince(op.start)) < 60)
        }
        guard treff.count == 1, let e = treff.first else { return nil }   // flere like: gjett ikke
        return e.recurringEventID.map { op.targetKey + "|" + $0 } ?? e.id
    }

    /// Senere operasjoner i køen på en hendelse som nettopp ble laget hos Google, får den ekte hendelsen
    private func byttLokal(_ t: String, med nyId: String?, sendt: UUID) async {
        allEvents[t] = nil
        // Ny gjentakende hendelse: Google svarer med seriens id, mens kalenderen har forekomstene. Finn første
        // forekomst (hent på nytt om den ikke er lastet ennå) – før ble senere endring/sletting fjernet stille
        // fra køen, og serien kom tilbake (feiljakt 2026-12-13-almanakk-gjentakende-ko).
        var serie = false
        var ekte = nyId.flatMap { allEvents[$0] }
        if ekte == nil, let nyId, ko.contains(where: { $0.id != sendt && ($0.existing?.id == t || ($0.slett && $0.event?.id == t)) }) {
            // nyId er «kalendernøkkel|googleid», recurringEventID er Googles rå id
            func første() -> CalEvent? { allEvents.values.filter { $0.calendarKey + "|" + ($0.recurringEventID ?? "") == nyId }.min { $0.start < $1.start } }
            ekte = første()
            if ekte == nil { await reloadEvents(); ekte = første() }
            serie = ekte != nil
        }
        if let ekte {
            for i in ko.indices where ko[i].id != sendt {
                if ko[i].existing?.id == t { ko[i].existing = ekte }
                if ko[i].slett, ko[i].event?.id == t {
                    ko[i].event = ekte
                    if serie { ko[i].scope = KoOp.navn(.all) }   // hele den nye serien skulle bort
                    if serie { for (id, e) in allEvents where e.recurringEventID == ekte.recurringEventID { allEvents[id] = nil; merkSlettet([id]) } }
                    allEvents[ekte.id] = nil
                    merkSlettet([ekte.id])
                }
            }
        } else {
            ko.removeAll { $0.id != sendt && ($0.existing?.id == t || ($0.slett && $0.event?.id == t)) }
        }
        lagreKo()
    }

    private func startNettvakt() {
        guard nett == nil else { return }
        let m = NWPathMonitor()
        m.pathUpdateHandler = { [weak self] p in
            guard p.status == .satisfied else { return }
            Task { @MainActor in await self?.sendKo() }
        }
        m.start(queue: DispatchQueue(label: "almanakk.nett"))
        nett = m
    }

    // MARK: Hurtigbuffer på disk

    // Fra 7.12.2026: én fil per måned (Maanedslager.swift). Den gamle store fila leses bare én gang ved byttet.
    private struct GammelCache: Codable, Sendable { var calendars: [GCalendar]; var events: [CalEvent]; var saved: Date }

    nonisolated private static func lesGammelCache() -> GammelCache? {
        guard let d = try? Data(contentsOf: Maanedslager.gammelFil) else { return nil }
        return try? JSONDecoder().decode(GammelCache.self, from: d)
    }

    /// Hendelser som er endret uten nett og ikke må overskrives når kalenderen hentes på nytt
    private var ventendeIds: Set<String> {
        var s = Set(ko.compactMap { $0.slett ? nil : ($0.existing?.id ?? $0.tempId) })
        if let id = serieHentesFor { s.remove(id) }
        return s
    }
    /// saveNett henter serien på nytt selv – denne hendelsen skal ikke vernes mot Googles svar
    private var serieHentesFor: String?

    /// Hendelser appen selv har lagret hos Google, og når Google svarte (gjennomgang 12.12.2026): en henting som
    /// startet før lagringen, skal ikke skrive det gamle bildet over det nye
    private var nyligLagret: [String: Date] = [:]
    /// Legger Googles svar inn og husker at det er ferskere enn hentinger som alt er underveis
    func settLagret(_ e: CalEvent) { allEvents[e.id] = e; nyligLagret[e.id] = Date(); sistEgenEndring = Date() }
    /// Husker at en hendelse nettopp er lagret (når appens egne utvidelser legger inn svaret selv)
    func merkLagret(_ id: String) { nyligLagret[id] = Date(); sistEgenEndring = Date() }
    /// Lagret etter at hentingen startet (5 s slakk); ryddes etter to minutter
    private func lagretEtter(_ start: Date) -> Set<String> {
        let grense = Date().addingTimeInterval(-120)
        nyligLagret = nyligLagret.filter { $0.value > grense }
        return Set(nyligLagret.filter { $0.value >= start.addingTimeInterval(-5) }.keys)
    }

    /// Tiden rundt i dag: widget og varsler oppdateres bare når noe her endres
    private static var cacheVindu: (Date, Date) {
        let now = Date()
        return (CalendarMath.add(.month, -6, to: now), CalendarMath.add(.month, 18, to: now))
    }

    private var lagreOppgave: Task<Void, Never>?
    private func lagreCache() {
        lagreOppgave?.cancel()
        // Én fil per måned; bare månedene som er endret skrives, utenfor hovedtråden (7.12.2026)
        let hendelser = Array(allEvents.values)
        let maaneder = kjenteMaaneder
        let kalendere = calendars
        lagreOppgave = Task.detached(priority: .utility) {
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            await Maanedslager.shared.skriv(hendelser: hendelser, maaneder: maaneder, kalendere: kalendere)
        }
    }

    var googleAccounts: [Account] { accounts.accounts.filter(\.usesGoogleLogin) }

    func calendar(_ key: String) -> GCalendar? { calendars.first { $0.id == key } }

    /// Kalenderne en ny hendelse kan lages i. De andres kan bare leses (Tor 30.12.2026).
    var writableCalendars: [GCalendar] { calendars.filter { $0.writable && !$0.erAnnens } }

    var defaultCalendar: GCalendar? {
        if let key = settings.defaultCalendar, let c = calendar(key), c.writable, !c.erAnnens { return c }
        return writableCalendars.first(where: \.primary) ?? writableCalendars.first
    }

    // MARK: Hurtigvalg i skjemaet (Tor 7.12.2026)

    /// Kontoen der privatkalenderen ligger, som avtrykk (SHA-256 av navnet foran @): repoet er offentlig, så selve
    /// adressen står ikke her (gk-felles-1-21). Flytter Tor kalenderen til en ny konto, legges avtrykket av den til
    /// (`printf %s navnet | shasum -a 256`) – ikke før han sier fra.
    static let privatKontoer: Set<String> = ["c4bff184bb2d8392f159abb44f0c0d87bb12dc4dd1bbaa27e8dd512d970e7462"]
    private static var privatSvar: [String: Bool] = [:]
    static func erPrivatKonto(_ epost: String) -> Bool {
        if let s = privatSvar[epost] { return s }
        let navn = epost.lowercased().split(separator: "@", omittingEmptySubsequences: false).first.map(String.init) ?? ""
        let s = privatKontoer.contains(SHA256.hash(data: Data(navn.utf8)).map { String(format: "%02x", $0) }.joined())
        privatSvar[epost] = s
        return s
    }

    func epost(for c: GCalendar) -> String {
        googleAccounts.first { $0.id == c.accountID }?.email.lowercased() ?? ""
    }

    private func erJobb(_ c: GCalendar) -> Bool { c.name.lowercased().contains("jobb") }

    /// Privatkalenderen (hovedkalenderen på privatkontoen)
    var privatKalender: GCalendar? {
        writableCalendars.first { $0.primary && Self.erPrivatKonto(epost(for: $0)) }
            ?? writableCalendars.first { $0.primary && !erJobb($0) }
    }

    /// Jobbkalenderen («Tor jobbkalender»)
    var jobbKalender: GCalendar? {
        writableCalendars.first { erJobb($0) && Self.erPrivatKonto(epost(for: $0)) }
            ?? writableCalendars.first(where: erJobb)
    }

    /// Kasserer-kalenderen («Tor Sparhell Kasserer», Tor 10.12.2026)
    var kassererKalender: GCalendar? {
        writableCalendars.first { $0.name.lowercased().contains("kasserer") }
            ?? writableCalendars.first { $0.primary && epost(for: $0).contains("kasserer") }
    }

    /// Hurtigvalgene øverst i skjemaet: privat, jobb og kasserer (Tor 10.12.2026)
    var hurtigKalendere: [GCalendar] {
        var sett = Set<String>()
        return [privatKalender, jobbKalender, kassererKalender].compactMap { $0 }.filter { sett.insert($0.id).inserted }
    }

    /// Resten av de skrivbare kalenderne: privatkontoens (trening osv.) først, så de andre kontoene
    var andreKalendere: [GCalendar] {
        let hurtig = Set(hurtigKalendere.map(\.id))
        return writableCalendars
            .filter { !hurtig.contains($0.id) }
            .enumerated()
            .sorted { a, b in
                let pa = Self.erPrivatKonto(epost(for: a.element)) ? 0 : 1
                let pb = Self.erPrivatKonto(epost(for: b.element)) ? 0 : 1
                return pa != pb ? pa < pb : a.offset < b.offset
            }
            .map(\.element)
    }

    /// Kort navn i hurtigvalget: hovedkalenderen heter e-postadressen hos Google, så den kalles «Privat»
    func hurtigNavn(_ c: GCalendar) -> String {
        if c.id == jobbKalender?.id { return "Jobb" }
        if c.id == kassererKalender?.id { return "Kasserer" }
        return c.primary ? "Privat" : c.name
    }

    // MARK: Kalendersett

    var activeSet: CalendarSet? {
        settings.calendarSets.first { $0.id == settings.activeCalendarSet }
    }

    var activeSetName: String { activeSet?.name ?? "Alle kalendere" }

    func events(on day: Date) -> [CalEvent] {
        (byDay[CalendarMath.cal.startOfDay(for: day)] ?? []).filter(isVisible)
    }

    /// Om en hendelse vises: kalendersettet og «Skjul bursdager» gjelder
    func isVisible(_ event: CalEvent) -> Bool {
        if settings.hideBirthdays && event.isBirthday { return false }
        if erSkjult(event) { return false }
        var key = event.calendarKey
        if dobbeltKalendere.contains(key) {
            // En hendelse som bare finnes i den skjulte kopien (nettopp laget der, også uten nett, og ikke hentet
            // i den synlige ennå), vises som om den lå i den synlige kopien – ellers dukket den først opp etter neste
            // henting (Tor 15.12.2026: «Den må vises øyeblikkelig også uten nettdekning»)
            guard !tvillinger.contains(Self.tvillingNøkkel(event)), let synlig = synligKopi[Self.googleID(key)] else { return false }
            key = synlig
        }
        guard let set = activeSet else { return true }
        return set.calendarKeys.contains(key)
    }

    /// Google-kalenderens id fra nøkkelen («konto|kalender-id»)
    nonisolated private static func googleID(_ key: String) -> String {
        guard let i = key.firstIndex(of: "|") else { return key.lowercased() }
        return key[key.index(after: i)...].lowercased()
    }
    nonisolated private static func tvillingNøkkel(_ e: CalEvent) -> String { googleID(e.calendarKey) + "#" + e.eventID }

    /// Hendelser som finnes i mer enn én kopi av samme Google-kalender (bygges sammen med dagsindeksen)
    private var tvillinger: Set<String> = []

    nonisolated private static func finnTvillinger(_ events: [CalEvent]) -> Set<String> {
        var sett: [String: String] = [:]
        var ut = Set<String>()
        for e in events {
            let n = tvillingNøkkel(e)
            if let k = sett[n] { if k != e.calendarKey { ut.insert(n) } } else { sett[n] = e.calendarKey }
        }
        return ut
    }

    /// Kopien som vises for hver Google-kalender som finnes på flere kontoer
    private var synligKopi: [String: String] {
        _ = dobbeltKalendere
        return dobbeltBuffer.synlig
    }

    // MARK: Samme kalender fra flere kontoer (Tor 15.12.2026)

    private var dobbeltBuffer: (skjult: Set<String>, synlig: [String: String]) = ([], [:])
    /// Nullstilles når `calendars` eller innstillingene (kalendersettet) endres. Før ble en nøkkel av alle
    /// kalender-id-ene bygget og sortert for hver hendelse ved hver opptegning (feiljakt 2026-12-16).
    private var dobbeltGyldig = false

    /// Er samme Google-kalender abonnert fra flere kontoer (f.eks. Møterom stort både på kasserer og privat),
    /// vises bare én kopi – de andre skjules, ikke slås sammen. Den som er med i kalendersettet som vises,
    /// vinner, deretter en kalender du kan skrive i, deretter kontorekkefølgen.
    var dobbeltKalendere: Set<String> {
        if dobbeltGyldig { return dobbeltBuffer.skjult }
        let settNøkler = activeSet.map { Set($0.calendarKeys) }
        func rang(_ c: GCalendar) -> Int {
            ((settNøkler?.contains(c.id) ?? true) ? 0 : 2) + (c.writable ? 0 : 1)
        }
        var beste: [String: GCalendar] = [:]
        for c in calendars {
            if let b = beste[c.calendarID], rang(b) <= rang(c) { continue }
            beste[c.calendarID] = c
        }
        let skjult = Set(calendars.filter { beste[$0.calendarID]?.id != $0.id }.map(\.id))
        var synlig: [String: String] = [:]
        for c in calendars where skjult.contains(c.id) { if let b = beste[c.calendarID] { synlig[c.calendarID.lowercased()] = b.id } }
        dobbeltBuffer = (skjult, synlig)
        dobbeltGyldig = true
        return skjult
    }

    // MARK: Søk

    /// Treff blant hendelsene som allerede er hentet (vises med en gang mens du skriver)
    func localMatches(_ text: String) -> [CalEvent] {
        let words = Self.words(text)
        guard !words.isEmpty else { return [] }
        return allEvents.values.filter { isVisible($0) && Self.matches($0, words) }
    }

    /// Som `localMatches`, men selve tekstsøket (tittel, sted og hele notatet for hver hendelse) gjøres utenfor
    /// hovedtråden, så bokstavene ikke henger etter mens Tor skriver (ytelse 22.12.2026). Søkefeltene bruker denne.
    func lokaleTreff(_ text: String) async -> [CalEvent] {
        let words = Self.words(text)
        guard !words.isEmpty else { return [] }
        let synlige = allEvents.values.filter(isVisible)
        return await Task.detached(priority: .userInitiated) { synlige.filter { Self.matches($0, words) } }.value
    }

    /// Søker hos Google i alle kalenderne som vises: fem år tilbake og to år fram.
    /// Treffene legges i hurtiglageret, så hendelseskortet kan åpne dem.
    func search(_ text: String) async throws -> [CalEvent] {
        let words = Self.words(text)
        guard !words.isEmpty else { return [] }
        await loadCalendarsIfNeeded()
        let now = Date()
        let past = CalendarMath.add(.year, -5, to: now)
        let future = CalendarMath.add(.year, 2, to: now)
        // De skjulte dobbeltkopiene (samme Google-kalender fra flere kontoer) spørres ikke: treffene deres vises
        // ikke uansett, og hver kalender koster to spørringer (ytelse 22.12.2026)
        let dobbelt = dobbeltKalendere
        let list = calendars.filter { cal in !dobbelt.contains(cal.id) && (activeSet.map { $0.calendarKeys.contains(cal.id) } ?? true) }
        var found: [CalEvent] = []
        var mangler: [String] = []
        await withTaskGroup(of: (String, [CalEvent]?).self) { group in
            for c in list {
                group.addTask {
                    // Fram i tid og bakover hver for seg, så en ukentlig serie ikke fyller opp alle plassene
                    async let ahead = GoogleCalendarAPI.search(text, in: c, from: now, to: future, limit: 250)
                    async let behind = GoogleCalendarAPI.search(text, in: c, from: past, to: now, limit: 2500)
                    guard let a = try? await ahead, let b = try? await behind else { return (c.name, nil) }
                    return (c.name, a + b.suffix(250))
                }
            }
            for await (navn, events) in group {
                if let events { found += events } else { mangler.append(navn) }
            }
        }
        // Feiler bare noen av kalenderne, skal søket si det – ellers tror Tor at hendelsen ikke finnes
        // (gjennomgang 21.12.2026)
        sokManglet = mangler.sorted()
        if !mangler.isEmpty && mangler.count == list.count { throw CalendarAPIError.server("søket feilet") }
        // Google søker også i deltakere; behold bare treff der alle ordene finnes et sted
        let hits = found.filter { isVisible($0) && Self.matches($0, words, includeAttendees: true) }
        var added = false
        let slettet = slettedeIds()
        for e in hits where allEvents[e.id] == nil && !slettet.contains(e.id) {
            allEvents[e.id] = e
            added = true
        }
        if added { rebuild() }
        // Appens utgave av treffet: nettopp slettede er borte, og en endring som ikke er sendt ennå, vises (feiljakt 25.12.2026)
        return hits.compactMap { allEvents[$0.id] }
    }

    nonisolated private static func words(_ text: String) -> [String] {
        text.split(whereSeparator: \.isWhitespace).map(String.init)
    }

    nonisolated private static func matches(_ e: CalEvent, _ words: [String], includeAttendees: Bool = false) -> Bool {
        var fields = [e.title, e.location ?? "", e.notes ?? ""]
        if includeAttendees { fields += e.attendees.flatMap { [$0.email, $0.name ?? ""] } }
        let haystack = fields.joined(separator: " ")
        return words.allSatisfy { haystack.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
    }

    func event(_ id: String) -> CalEvent? { allEvents[id] }

    /// Søketreffene slik de er nå: endret tittel og tid følger med, og slettede og skjulte er borte
    func ferske(_ treff: [CalEvent]) -> [CalEvent] { treff.compactMap { allEvents[$0.id] }.filter(isVisible) }

    /// Forrige og neste hendelse som starter samme dag, blant det som vises (kalendersett og bursdagsvalg gjelder).
    /// Kortet viser bare naboer fra samme dag, så bare den dagen sorteres – før ble alle hentede hendelser
    /// sortert hver gang kortet ble tegnet (feiljakt gk-felles-1-17).
    func neighbors(of event: CalEvent) -> (previous: CalEvent?, next: CalEvent?) {
        let cal = CalendarMath.cal
        var list = events(on: event.start).filter { cal.isDate($0.start, inSameDayAs: event.start) }
        list.sort { ($0.start, $0.allDay ? 0 : 1, $0.title) < ($1.start, $1.allDay ? 0 : 1, $1.title) }
        guard let i = list.firstIndex(where: { $0.id == event.id }) else { return (nil, nil) }
        return (i > 0 ? list[i - 1] : nil, i + 1 < list.count ? list[i + 1] : nil)
    }

    // MARK: Hente

    func loadCalendarsIfNeeded() async {
        if !calendarsLoaded { await loadCalendars() }
    }

    func loadCalendars() async {
        var result: [GCalendar] = []
        var allOK = true
        for account in googleAccounts {
            do {
                result += try await GoogleCalendarAPI.calendars(for: account.id)
                needsAccess.remove(account.id)
            } catch CalendarAPIError.needsCalendarAccess {
                needsAccess.insert(account.id)
                // Behold kalenderne (og dermed hendelsene og køen) til Tor har logget inn igjen – ellers ble
                // endringer som ventet, kastet uten beskjed (gjennomgang 12.12.2026)
                result += calendars.filter { $0.accountID == account.id }
            } catch {
                // Uten nett: behold kalenderne vi hadde for denne kontoen
                result += calendars.filter { $0.accountID == account.id }
                allOK = false
                // Uten nett eller når Google ber oss vente: ingen feilmelding, det hentes igjen senere
                if !(error is URLError), !KalenderFeil.avbrutt(error), !Self.erTravel(error) { meldFeil(KalenderApp.beskriv(error), feil: error, sted: "kalender-henting") }
            }
        }
        calendars = result
        calendarsLoaded = allOK
        if allOK {
            // Hendelser fra kalendere som ikke finnes lenger (konto fjernet), fjernes fra hurtigbufferen
            let keys = Set(result.map(\.id))
            allEvents = allEvents.filter { keys.contains($0.value.calendarKey) }
        }
    }

    /// Sørger for at månedene rundt er hentet – tre måneder i den retningen du ruller, så du sjelden ser tomme uker.
    /// Måneder som ligger på telefonen vises med en gang, og Google oppdaterer dem i bakgrunnen (7.12.2026).
    /// `vist: true` bare fra kalenderskjermene: da huskes måneden som den Tor ser på.
    func ensureLoaded(around month: Date, vist: Bool = false) async {
        if vist { vistMaaned = CalendarMath.startOfMonth(month) }
        // Hurtigbufferen fra disk skal være inne før Google spørres, så svaret aldri blandes med eldre filer
        if let lesing = startLesing { await lesing.value }
        if !ko.isEmpty { await sendKo() }
        let start = CalendarMath.startOfMonth(month)
        let bakover = start < lastMonth
        lastMonth = start
        let months = (bakover ? -3...1 : -1...3).map { CalendarMath.add(.month, $0, to: start) }
        let missing = months.filter {
            let key = CalendarMath.monthKey($0)
            return !loadedMonths.contains(key) && !loadingMonths.contains(key)
        }
        guard let first = missing.min(), let last = missing.max() else { return }
        let keys = missing.map(CalendarMath.monthKey)
        keys.forEach { loadingMonths.insert($0) }
        let runde = hentRunde

        // Først det som ligger på telefonen (vises med en gang, også uten nett)
        let ukjente = keys.filter { !kjenteMaaneder.contains($0) }
        if !ukjente.isEmpty {
            let lest = await Task.detached(priority: .userInitiated) { Maanedslager.les(ukjente) }.value
            if !lest.funnet.isEmpty {
                await Maanedslager.shared.husk(lest.summer)
                let finnes = Set(calendars.map(\.id))
                let slettet = slettedeIds()
                for e in lest.hendelser where allEvents[e.id] == nil && !slettet.contains(e.id) && (finnes.isEmpty || finnes.contains(e.calendarKey)) {
                    allEvents[e.id] = e
                }
                kjenteMaaneder.formUnion(lest.funnet)
                await rebuildIBakgrunnen(from: first, to: CalendarMath.add(.month, 1, to: last))
            }
        }

        await loadCalendarsIfNeeded()
        isLoading = true
        defer { isLoading = false }

        let from = first
        let to = CalendarMath.add(.month, 1, to: last)
        let list = calendars
        // Ingen kalendere ennå (f.eks. uten nett): ikke marker månedene som hentet (feiljakt b16-08)
        var failed = list.isEmpty
        // Alt hentes først og flettes inn i ett løp etterpå (ikke én gjennomgang av alle hendelser per kalender)
        var hentet: [String: [CalEvent]] = [:]
        let hentStart = Date()
        await withTaskGroup(of: (String, [CalEvent]?).self) { group in
            for c in list {
                group.addTask { (c.id, try? await GoogleCalendarAPI.events(in: c, from: from, to: to)) }
            }
            for await (key, events) in group {
                if let events { hentet[key] = events } else { failed = true }
            }
        }
        // En nyere henting (etter en lagring) har tatt over: dette bildet er gammelt (gjennomgang 12.12.2026)
        guard runde == hentRunde else { return }
        if !hentet.isEmpty {
            let venter = ventendeIds
            let ferske = lagretEtter(hentStart)
            // Erstatt det som lå lagret for disse kalenderne i perioden (fjerner slettede hendelser).
            // Endringer som venter i køen eller nettopp er lagret, skrives ikke over med Googles eldre bilde.
            allEvents = allEvents.filter { hentet[$0.value.calendarKey] == nil || $0.value.end <= from || $0.value.start >= to
                || $0.key.hasPrefix("lokal-") || venter.contains($0.key) || ferske.contains($0.key) }
            let slettet = slettedeIds()
            for events in hentet.values {
                for e in events where !slettet.contains(e.id) && !venter.contains(e.id) && !ferske.contains(e.id) { allEvents[e.id] = e }
            }
        }
        keys.forEach {
            loadingMonths.remove($0)
            if !failed { loadedMonths.insert($0); kjenteMaaneder.insert($0) }
        }
        await rebuildIBakgrunnen(from: from, to: to)
        // Digitale møter laget andre steder får 💻 i tittelen (Tor 7.12.2026, Digitalt.swift)
        if !hentet.isEmpty { Task { await merkDigitaleMoter() } }
    }

    /// Hent alt på nytt (dra ned for å oppdatere)
    func reload(around month: Date) async {
        // Det som vises, blir stående til det nye er hentet (og hvis det er uten nett)
        let startet = Date()
        loadedMonths = []
        masterCache = [:]
        calendarsLoaded = false
        await ensureLoaded(around: month)
        let maaned = CalendarMath.startOfMonth(month)
        if loadedMonths.contains(CalendarMath.monthKey(maaned)) { sistFullHentet = (startet, maaned) }
    }

    /// Appen kommer fram: hent måneden som VISES (ikke månedene rundt i dag), og hopp over når forrige vellykkede
    /// henting av samme måned er under to minutter gammel – men aldri når Tor selv har endret noe etter den
    /// (ytelse 22.12.2026). Dra ned for å oppdatere henter alltid (`reload`).
    func hentVedForgrunn(around month: Date? = nil) async {
        let maaned = CalendarMath.startOfMonth(month ?? vistMaaned ?? Date())
        if let s = sistFullHentet, s.maaned == maaned, Date().timeIntervalSince(s.tid) < 120,
           sistEgenEndring.map({ $0 < s.tid }) ?? true {
            if !ko.isEmpty { await sendKo() }
            return
        }
        await reload(around: maaned)
    }

    /// Telles opp ved hver ny henting etter en endring, så hentinger som startet før, forkastes
    private var hentRunde = 0

    /// Hent på nytt etter endringer i en serie (forekomstene kan ha endret seg)
    func reloadEvents() async {
        hentRunde += 1          // hentinger som er underveis, er nå utdaterte
        loadedMonths = []
        loadingMonths = []
        masterCache = [:]
        // Måneden Tor ser på først. Før ble månedene rundt siste henting hentet, og etter en endring i en serie
        // i en annen måned ble forekomsten borte fra skjermen til han rullet (ytelse 22.12.2026).
        let sist = lastMonth
        await ensureLoaded(around: vistMaaned ?? sist)
        // Gjaldt siste henting en annen måned (f.eks. Brev som sjekket et forslag), hentes den også
        if !loadedMonths.contains(CalendarMath.monthKey(sist)), !loadingMonths.contains(CalendarMath.monthKey(sist)) {
            await ensureLoaded(around: sist)
        }
    }

    // MARK: Gjentakelse

    /// Gjentakelsesregelen for serien en hendelse tilhører
    func recurrence(for event: CalEvent) async -> RecurrenceRule? {
        guard let rid = event.recurringEventID, let cal = calendar(event.calendarKey) else { return nil }
        let key = cal.id + "|" + rid
        if let lines = masterCache[key] { return Self.rule(from: lines) }
        guard let master = try? await GoogleCalendarAPI.get(rid, in: cal) else { return nil }
        masterCache[key] = master.recurrence
        return Self.rule(from: master.recurrence)
    }

    private static func rule(from lines: [String]) -> RecurrenceRule? {
        lines.first { $0.uppercased().hasPrefix("RRULE") }.flatMap { RecurrenceRule(rrule: $0) }
    }

    // MARK: Lagre

    /// Lagrer en ny eller endret hendelse. Returnerer hendelsens id, eller nil når serien er hentet på nytt.
    private func saveNett(_ draft: EventDraft, in target: GCalendar, scope: EditScope, send: Bool, klientId: String) async throws -> String? {
        // «Slutter på dato» gjelder hele dagen: uten dette falt siste forekomst bort når hendelsen startet
        // senere på dagen enn klokka var da regelen ble satt
        var regel = draft.recurrence
        if !draft.allDay, let u = regel?.until {
            regel?.until = CalendarMath.cal.date(bySettingHour: 23, minute: 59, second: 59, of: u) ?? u
        }
        let ruleLines = regel.map { [$0.rrule(allDay: draft.allDay)] }
        var fields = GoogleCalendarAPI.fields(for: draft, start: draft.start, end: draft.end)

        // Ny hendelse
        guard let existing = draft.existing else {
            if let ruleLines { fields["recurrence"] = ruleLines }
            let created = try await GoogleCalendarAPI.create(fields, in: target, send: send, id: klientId)
            // Seriens id («kalender|googleid»), så køen finner forekomstene (feiljakt 2026-12-16: returnerte nil, så
            // byttLokal aldri fant den nye serien)
            if ruleLines != nil { await reloadEvents(); return created.id }
            settLagret(created)
            rebuild()
            return created.id
        }
        guard let source = calendar(existing.calendarKey) else { throw CalendarAPIError.server("fant ikke kalenderen") }

        // Enkelt hendelse (ikke del av en serie)
        guard let rid = existing.recurringEventID else {
            if let ruleLines { fields["recurrence"] = ruleLines }
            var cal = source
            if source.id != target.id {
                if source.accountID == target.accountID {
                    do {
                        _ = try await GoogleCalendarAPI.move(existing.eventID, from: source, to: target, send: false)
                    } catch CalendarAPIError.server(let t) where t.hasPrefix("HTTP 404") || t.hasPrefix("HTTP 410") {
                        // Flyttet alt i et forsøk som fikk tidsavbrudd? Finnes den ikke i målkalenderen, kastes feilen
                        _ = try await GoogleCalendarAPI.get(existing.eventID, in: target)
                    }
                    cal = target
                } else {
                    let created = try await GoogleCalendarAPI.create(fields, in: target, send: send, id: klientId)
                    try await GoogleCalendarAPI.delete(existing.eventID, in: source, send: false)
                    allEvents[existing.id] = nil
                    settLagret(created)
                    rebuild()
                    return created.id
                }
            }
            let endret = try await bareEndret(fields, draft, existing, in: cal)
            let updated = try await GoogleCalendarAPI.patch(existing.eventID, in: cal, fields: endret, send: send)
            allEvents[existing.id] = nil
            if ruleLines != nil { await reloadEvents(); return nil }
            settLagret(updated)
            rebuild()
            return updated.id
        }

        // Del av en serie
        switch scope {
        case .this:
            let endret = try await bareEndret(fields, draft, existing, in: source)
            let updated = try await GoogleCalendarAPI.patch(existing.eventID, in: source, fields: endret, send: send)
            allEvents[existing.id] = nil
            settLagret(updated)
            rebuild()
            // Google kan ikke flytte én forekomst i en serie til en annen kalender. Resten av endringen er lagret;
            // si fra i stedet for at kalenderen hopper tilbake uten beskjed (feiljakt gk-felles-16).
            if source.id != target.id {
                meldFeil("Google Kalender kan ikke flytte én hendelse i en serie til en annen kalender. "
                    + "Resten av endringen er lagret. Velg «Endre hele serien» for å flytte alle.", sted: "kalender-flytt")
            }
            return updated.id

        case .all, .following:
            let (master, alleredeFlyttet) = try await serien(rid, i: source, eller: target)
            let opprinnelig = existing.opprinneligStart
            let isFirst = abs(opprinnelig.timeIntervalSince(master.event.start)) < 60
            // Flyttes serien til en annen dag, følger ukedagen i regelen med – men bare når Tor ikke selv valgte dager
            let gammelRegel = Self.rule(from: master.recurrence)
            func medDag(_ r: RecurrenceRule?) -> RecurrenceRule? {
                guard let r, r.byDay == gammelRegel?.byDay, r.frequency == gammelRegel?.frequency else { return r }
                return r.flyttet(fra: existing.start, til: draft.start)
            }
            // «Gjentas: Aldri» valgt i skjemaet (bare når regelen faktisk var hentet) – feiljakt gk-felles-14
            let aldri = draft.gjentakelseHentet && draft.recurrence == nil
            if scope == .all || isFirst {
                var cal = source
                if source.id != target.id && source.accountID == target.accountID {
                    if !alleredeFlyttet { _ = try await GoogleCalendarAPI.move(rid, from: source, to: target, send: false) }
                    cal = target
                }
                // Flytt hele serien like mye som denne forekomsten ble flyttet.
                // «Aldri»: serien blir én hendelse, den som ble endret (tiden fra skjemaet).
                // Regnes i dager og klokkeslett, ikke sekunder: over sommertid ble serien ellers en time (eller en hel
                // dag for heldags) feil (kontroll 22.12.2026).
                let newStart = aldri ? draft.start : Self.flyttSerie(master.event.start, fra: existing.start, til: draft.start)
                let newEnd = draft.allDay
                    ? CalendarMath.add(.day, Self.dager(draft.start, draft.end), to: newStart)
                    : newStart.addingTimeInterval(draft.end.timeIntervalSince(draft.start))
                var seriesFields = GoogleCalendarAPI.fields(for: draft, start: newStart, end: newEnd)
                seriesFields["attendees"] = GoogleCalendarAPI.deltakere(
                    Self.flettDeltakere(draft.attendees, fra: existing.attendees, ferske: master.event.attendees))
                let flyttetRegel = medDag(regel ?? gammelRegel)
                if aldri {
                    seriesFields["recurrence"] = [String]()
                } else if let flyttetRegel, regel != nil || flyttetRegel != gammelRegel {
                    // Unntakene i serien (EXDATE) beholdes, ellers kom dager som var tatt bort, tilbake
                    let andre = master.recurrence.filter { !$0.uppercased().hasPrefix("RRULE") }
                    seriesFields["recurrence"] = [flyttetRegel.rrule(allDay: draft.allDay)] + andre
                } else {
                    seriesFields["recurrence"] = master.recurrence
                }
                _ = try await GoogleCalendarAPI.patch(rid, in: cal, fields: seriesFields, send: send)
                if source.accountID != target.accountID {
                    // Før ble serien stående uten at noe ble sagt (kontroll 22.12.2026)
                    meldFeil("Google Kalender kan ikke flytte en serie til en kalender på en annen konto. "
                        + "Resten av endringen er lagret.", sted: "kalender-flytt")
                }
            } else {
                // Den gamle serien avsluttes rett før denne forekomsten …
                guard var old = Self.rule(from: master.recurrence) else {
                    throw CalendarAPIError.server("fant ikke gjentakelsen")
                }
                let hadCount = old.count != nil
                // Forekomstene før denne telles før den gamle serien kortes av (feiljakt gk-felles-14)
                var foer = 0
                if hadCount { foer = try await GoogleCalendarAPI.forekomsterFor(existing, serie: rid, in: source) }
                old.count = nil
                old.until = existing.allDay
                    ? CalendarMath.add(.day, -1, to: CalendarMath.cal.startOfDay(for: opprinnelig))
                    : opprinnelig.addingTimeInterval(-1)
                let otherLines = master.recurrence.filter { !$0.uppercased().hasPrefix("RRULE") }
                // … og en ny serie starter herfra med endringene. «Etter antall ganger» gjelder hele serien
                // (skjemaet viser seriens antall): den nye delen får det som er igjen, så 10 delt ved nr. 6
                // blir 5 + 5, ikke 5 + 10. «Aldri»: bare denne ene hendelsen.
                var newRule = aldri ? nil : medDag(regel ?? gammelRegel)
                if hadCount, newRule?.until == nil, let antall = newRule?.count {
                    newRule?.count = max(1, antall - foer)
                }
                if let newRule { fields["recurrence"] = [newRule.rrule(allDay: draft.allDay)] }
                // Den nye lages FØR den gamle kortes av. Falt nettet imellom, sto Tor før uten resten av serien, og neste
                // forsøk leste den avkortede regelen. Nytt forsøk er trygt: samme id gir ikke en serie til (kontroll 22.12.2026)
                _ = try await GoogleCalendarAPI.create(fields, in: target, send: send, id: klientId)
                _ = try await GoogleCalendarAPI.patch(rid, in: source,
                                                      fields: ["recurrence": [old.rrule(allDay: existing.allDay)] + otherLines],
                                                      send: send)
            }
            // Google gir forekomstene nye id-er: det midlertidige bildet skal ikke vernes mot svaret (gjennomgang 12.12.2026)
            serieHentesFor = existing.id
            defer { serieHentesFor = nil }
            allEvents[existing.id] = nil
            await reloadEvents()
            return nil
        }
    }

    /// Serien selv. Ble den flyttet til den andre kalenderen i et forsøk som mistet nettet etterpå, ligger den der nå –
    /// før sa Brev og Almanakk at hendelsen ikke finnes, og resten av endringen gikk tapt (kontroll 22.12.2026)
    private func serien(_ rid: String, i source: GCalendar, eller target: GCalendar) async throws
        -> (master: (event: CalEvent, recurrence: [String]), flyttet: Bool) {
        do {
            return (try await GoogleCalendarAPI.get(rid, in: source), false)
        } catch CalendarAPIError.server(let t) where (t.hasPrefix("HTTP 404") || t.hasPrefix("HTTP 410"))
            && source.id != target.id && source.accountID == target.accountID {
            return (try await GoogleCalendarAPI.get(rid, in: target), true)
        }
    }

    /// Bare feltene som er endret i skjemaet. Før ble alt sendt, også det som sto der fra appens lagrede kopi: hadde den
    /// andre enheten (eller en gjest) endret tittel, notat eller svar i mellomtiden, ble det skrevet tilbake (kontroll 22.12.2026)
    private func bareEndret(_ felt: [String: Any], _ d: EventDraft, _ e: CalEvent, in cal: GCalendar) async throws -> [String: Any] {
        var f = felt
        let foer = EventDraft.editing(e)
        if (f["summary"] as? String) == e.title { f["summary"] = nil }
        if d.location == foer.location { f["location"] = nil }
        if d.notes == foer.notes { f["description"] = nil }
        if d.allDay == foer.allDay, d.start == foer.start, d.end == foer.end { f["start"] = nil; f["end"] = nil }
        if d.alertMinutes == foer.alertMinutes { f["reminders"] = nil }
        if d.vedlegg == foer.vedlegg { f["attachments"] = nil }
        if d.attendees == foer.attendees {
            f["attendees"] = nil
        } else {
            do {
                let ferske = try await GoogleCalendarAPI.get(e.eventID, in: cal).event.attendees
                f["attendees"] = GoogleCalendarAPI.deltakere(Self.flettDeltakere(d.attendees, fra: e.attendees, ferske: ferske))
            } catch let feil where Self.erNettfeil(feil) {
                throw feil
            } catch {}   // kunne ikke leses: lista fra skjemaet sendes som før
        }
        return f
    }

    /// Lista fra skjemaet, med svarene gjestene har gitt siden den ble hentet, og gjester som er lagt til et annet sted
    nonisolated private static func flettDeltakere(_ valgt: [Attendee], fra foer: [Attendee], ferske: [Attendee]) -> [Attendee] {
        let gamle = Dictionary(foer.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let nye = Dictionary(ferske.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var ut = valgt.map { a -> Attendee in
            guard let g = gamle[a.id], g.status == a.status, let n = nye[a.id] else { return a }
            var b = a
            b.status = n.status
            return b
        }
        let med = Set(valgt.map(\.id))
        ut += ferske.filter { !med.contains($0.id) && gamle[$0.id] == nil }
        return ut
    }

    /// Hele dager fra `a` til `b` (døgnene klokka stilles har 23 eller 25 timer)
    nonisolated private static func dager(_ a: Date, _ b: Date) -> Int {
        let cal = CalendarMath.cal
        return cal.dateComponents([.day], from: cal.startOfDay(for: a), to: cal.startOfDay(for: b)).day ?? 0
    }

    /// Seriens første start flyttet like mange dager og like mye på klokka som forekomsten ble flyttet
    nonisolated private static func flyttSerie(_ start: Date, fra: Date, til: Date) -> Date {
        let cal = CalendarMath.cal
        func minutt(_ d: Date) -> Int { cal.component(.hour, from: d) * 60 + cal.component(.minute, from: d) }
        let dag = CalendarMath.add(.day, dager(fra, til), to: cal.startOfDay(for: start))
        let m = minutt(start) + minutt(til) - minutt(fra)
        guard (0..<1440).contains(m) else { return start.addingTimeInterval(til.timeIntervalSince(fra)) }
        return CalendarMath.klokkeslett(m, på: dag)
    }

    // MARK: Slette

    private func deleteNett(_ event: CalEvent, scope: EditScope, send: Bool) async throws {
        guard let source = calendar(event.calendarKey) else { throw CalendarAPIError.server("fant ikke kalenderen") }
        guard let rid = event.recurringEventID, scope != .this else {
            try await GoogleCalendarAPI.delete(event.eventID, in: source, send: send)
            merkSlettet([event.id])   // to minutter regnes fra da Google bekreftet
            allEvents[event.id] = nil
            rebuild()
            return
        }
        let master: (event: CalEvent, recurrence: [String])
        do {
            master = try await GoogleCalendarAPI.get(rid, in: source)
        } catch CalendarAPIError.server(let t) where t.hasPrefix("HTTP 404") || t.hasPrefix("HTTP 410") {
            // Serien er alt slettet (forrige forsøk kom fram): ikke en feil, som for enkelthendelser (kontroll 22.12.2026)
            await reloadEvents()
            return
        }
        let opprinnelig = event.opprinneligStart
        let isFirst = abs(opprinnelig.timeIntervalSince(master.event.start)) < 60
        if scope == .all || isFirst {
            try await GoogleCalendarAPI.delete(rid, in: source, send: send)
        } else {
            guard var rule = Self.rule(from: master.recurrence) else { throw CalendarAPIError.server("fant ikke gjentakelsen") }
            rule.count = nil
            rule.until = event.allDay
                ? CalendarMath.add(.day, -1, to: CalendarMath.cal.startOfDay(for: opprinnelig))
                : opprinnelig.addingTimeInterval(-1)
            let otherLines = master.recurrence.filter { !$0.uppercased().hasPrefix("RRULE") }
            _ = try await GoogleCalendarAPI.patch(rid, in: source,
                                                  fields: ["recurrence": [rule.rrule(allDay: event.allDay)] + otherLines],
                                                  send: send)
        }
        await reloadEvents()
    }

    /// Ny Google-innlogging som også gir tilgang til kalenderen
    func grantAccess(_ account: Account) async {
        do {
            let result = try await GoogleAuth.signIn(hint: account.email)
            Keychain.setPassword(result.refreshToken, for: account.id)
            await GoogleAuth.shared.remember(result, for: account.id)
            needsAccess.remove(account.id)
            loadedMonths = []
            await loadCalendars()
        } catch GoogleAuthError.cancelled {
        } catch {
            meldFeil(KalenderApp.beskriv(error), feil: error, tjeneste: "Google-innlogging", sted: "kalender-tilgang")
        }
    }

    // MARK: Feilbanneret (designgjennomgang 20.12.2026)

    /// Viser feilen i banneret med tjeneste og feilkode, og lagrer den i feilloggen (`app_feil`).
    func meldFeil(_ tekst: String, feil: Error? = nil, tjeneste: String = "Google Kalender", sted: String = "kalender",
                  detaljer: [String: String] = [:]) {
        iMeldFeil = true
        defer { iMeldFeil = false }
        let kode = feil.flatMap(Self.feilkode)
        var d = detaljer
        if let feil { d["feil"] = String(describing: feil) }
        if let kode { d["kode"] = kode }
        KalenderFeil.logg(sted, tekst, detaljer: d)
        error = tekst
        avvistOp = nil
        feilTjeneste = tjeneste
        feilkode = kode
    }

    /// «Prøv igjen» i banneret: sender endringen Google avviste på nytt, ellers hentes kalenderen på nytt.
    func provIgjen() async {
        let op = avvistOp
        error = nil
        if var op {
            op.id = UUID()
            ko.append(op); lagreKo()
            await sendKo()
            if !ko.isEmpty { startNettvakt() }
        } else {
            await loadCalendars()
            await reloadEvents()
        }
    }

    /// Koden tjenesten svarte med, kort: «HTTP 403», «URL -1001», ellers domene og nummer.
    static func feilkode(_ error: Error) -> String? {
        if let u = error as? URLError { return "URL \(u.code.rawValue)" }
        if let k = error as? CalendarAPIError {
            if case .server(let t) = k, t.hasPrefix("HTTP ") { return String(t.prefix(8)).trimmingCharacters(in: .whitespaces) }
            return nil
        }
        let n = error as NSError
        return "\(n.domain) \(n.code)"
    }

    // MARK: Indeks per dag

    /// Teller opp hver gang indeksen bygges, så et bakgrunnsbygg som er blitt utdatert forkastes
    private var indeksVersjon = 0
    /// Lister som bare endres når hendelsene endres, regnet ut én gang per indeks i stedet for ved hver tegning og
    /// hvert tastetrykk (ytelse 22.12.2026): forslag til deltakere og vaktene som venter på Godta/Avvis.
    var folkBuffer: (versjon: Int, liste: [Person])?
    var tpoBuffer: (versjon: Int, tid: Date, liste: [CalEvent])?

    nonisolated private static func indeks(_ events: [CalEvent]) -> [Date: [CalEvent]] {
        let cal = CalendarMath.cal
        var map: [Date: [CalEvent]] = [:]
        for event in events {
            let firstDay = cal.startOfDay(for: event.start)
            let endDay = cal.startOfDay(for: event.end)
            var lastDay = (event.allDay || event.end == endDay) ? CalendarMath.add(.day, -1, to: endDay) : endDay
            if lastDay < firstDay { lastDay = firstDay }
            var day = firstDay
            var count = 0
            while day <= lastDay && count < 800 {   // var 62: lange perioder (permisjon) forsvant etter to måneder
                map[day, default: []].append(event)
                day = CalendarMath.add(.day, 1, to: day)
                count += 1
            }
        }
        for key in map.keys {
            map[key]?.sort { ($0.allDay ? 0 : 1, $0.start) < ($1.allDay ? 0 : 1, $1.start) }
        }
        return map
    }

    /// Tar slettede hendelser ut av visningen med en gang (Tor 17.12.2026: det tok flere sekunder før en
    /// slettet hendelse forsvant). Full `rebuild()` regner hele indeksen for alle hentede måneder på
    /// hovedtråden; her fjernes bare id-ene fra dagene, og resten regnes ut i bakgrunnen.
    private func fjernFraVisning(_ ids: Set<String>) {
        indeksVersjon += 1
        byDay = byDay.mapValues { dag in dag.contains { ids.contains($0.id) } ? dag.filter { !ids.contains($0.id) } : dag }
        Task { await rebuildIBakgrunnen(from: .distantPast, to: .distantFuture) }
    }

    func rebuild() {
        indeksVersjon += 1
        let alle = Array(allEvents.values)
        tvillinger = Self.finnTvillinger(alle)
        byDay = Self.indeks(alle)
        lagreCache()
        KalenderApp.oppdatert()
        planleggVarsler()
    }

    /// Som `rebuild()`, men regner ut indeksen utenfor hovedtråden, så rullingen ikke hakker mens
    /// eldre eller nyere måneder hentes (Tor 7.12.2026). Widget og varsler røres bare når det
    /// som ble hentet ligger i tiden rundt i dag.
    private func rebuildIBakgrunnen(from: Date, to: Date) async {
        indeksVersjon += 1
        let versjon = indeksVersjon
        let events = Array(allEvents.values)
        let (map, tvill) = await Task.detached(priority: .userInitiated) { (Self.indeks(events), Self.finnTvillinger(events)) }.value
        // Endret noe seg imens (lagring, sletting, nytt hent), bygger den nyeste selv
        guard versjon == indeksVersjon else { return }
        tvillinger = tvill
        byDay = map
        lagreCache()
        let (fra, til) = Self.cacheVindu
        guard to > fra && from < til else { return }
        KalenderApp.oppdatert()
        planleggVarsler()
    }

    private var varselOppgave: Task<Void, Never>?
    /// Det varslene sist ble planlagt ut fra (hendelsene de neste sju dagene, minutter før, tillatelse)
    private var varselBilde: Int?

    /// Samler varselplanleggingen (ytelse 22.12.2026): før ble alle ventende varsler fjernet og lagt inn på nytt
    /// etter hver lagring, sletting, henting og månedsbytte, og flere runder kunne gå samtidig. Nå ventes det til
    /// det har vært stille i to sekunder, og ingenting gjøres når de neste sju dagene er uendret.
    private func planleggVarsler() {
        guard settings.eventAlerts else { return }
        varselOppgave?.cancel()
        varselOppgave = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            await self?.scheduleAlerts(bareVedEndring: true)
        }
    }

    /// Planlegger kalendervarsler for kalenderne i settet som vises. Kalt direkte (innstillingene, Skjul)
    /// planlegges alltid; `bareVedEndring` hopper over når ingenting varslene bygger på er endret.
    func scheduleAlerts(bareVedEndring: Bool = false) async {
        let visible = activeSet.map { Set($0.calendarKeys) }
        let dobbelt = dobbeltKalendere
        let kopi = synligKopi
        let tvill = tvillinger
        let events = allEvents.values.filter { e in
            var key = e.calendarKey
            if dobbelt.contains(key) {
                guard !tvill.contains(Self.tvillingNøkkel(e)), let s = kopi[Self.googleID(key)] else { return false }
                key = s
            }
            return (visible?.contains(key) ?? true) && !erSkjult(e)
        }
        let naa = Date()
        let grense = naa.addingTimeInterval(7 * 86400)
        var h = Hasher()
        h.combine(settings.eventAlerts); h.combine(settings.eventAlertMinutes)
        h.combine(NotificationManager.shared.authorized)
        // Hendelser lenger fram med varsel dager før er med når selve varselet kommer innen sju dager (som i scheduleEventAlerts)
        for e in events.filter({ $0.end > naa && $0.start.addingTimeInterval(-Double(max(0, $0.alertMinutes ?? 0)) * 60) < grense }).sorted(by: { ($0.start, $0.id) < ($1.start, $1.id) }) {
            h.combine(e.id); h.combine(e.title); h.combine(e.start); h.combine(e.end)
            h.combine(e.allDay); h.combine(e.location); h.combine(e.alertMinutes)
        }
        let bilde = h.finalize()
        if bareVedEndring, bilde == varselBilde { return }
        varselBilde = bilde
        await NotificationManager.shared.scheduleEventAlerts(Array(events),
                                                             minutesBefore: settings.eventAlertMinutes,
                                                             enabled: settings.eventAlerts)
    }
}
