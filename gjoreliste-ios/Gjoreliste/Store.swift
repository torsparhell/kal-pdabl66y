import Felles
import Foundation
import SwiftUI
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif
import WidgetKit
import UserNotifications

// MARK: - Modeller (samme kolonner som i Supabase)

/// Haptikk på iPhone, styreflaten på Mac. Delt mellom iPhone- og Mac-appen.
enum Haptikk {
    static func valg() {
        #if os(iOS)
        UISelectionFeedbackGenerator().selectionChanged()
        #else
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        #endif
    }
    static func suksess() {
        #if os(iOS)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        #else
        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
        #endif
    }
}

struct Src: Codable, Hashable {
    var k: String?; var at: String?; var who: String?; var q: String?; var t: String?; var url: String?
    /// Message-ID-en til e-posten kilden kom fra (lagres av Brev og epost-live), så den kan åpnes i Brev
    var mid: String? = nil

    /// Lenka som åpner e-posten i Brev (brev://epost?mid=…). Eldre kilder har bare Gmail-lenka med Message-ID-en i
    /// søket – den leses derfra («en vanlig dag» 22.12.2026, fl-gjoreliste-01).
    var brevLenke: URL? {
        var m = mid
        if m == nil, let u = url?.removingPercentEncoding, let r = u.range(of: "rfc822msgid:") { m = String(u[r.upperBound...]) }
        guard let id = m?.trimmingCharacters(in: CharacterSet(charactersIn: "<> ")), !id.isEmpty else { return nil }
        var c = URLComponents(); c.scheme = "brev"; c.host = "epost"
        c.queryItems = [URLQueryItem(name: "mid", value: "<" + id + ">")]
        return c.url
    }
}
struct Doc: Codable, Hashable { var t: String?; var url: String? }

/// Mini-ukekalender som kontekst for et forslag (kolonnen tasks.weeks).
struct WeekItem: Codable, Hashable { var t: String; var k: String? }
struct WeekDay: Codable, Hashable { var d: String; var mark: Bool?; var items: [WeekItem]? }
struct WeekProp: Codable, Hashable { var title: String?; var note: String?; var days: [WeekDay]? }

/// Det Tor har begynt på i «Ny oppgave» når arket sveipes ned eller systemet rydder bort appen. «Avbryt» tømmer den
/// (Tor 12.12.2026: Avbryt lagrer ikke kladd).
enum NyKladd {
    private static let nokkel = "gjoreliste.nyKladd"
    static func les() -> String { UserDefaults.standard.string(forKey: nokkel) ?? "" }
    static func lagre(_ tekst: String) {
        if tekst.isEmpty { tom() } else { UserDefaults.standard.set(tekst, forKey: nokkel) }
    }
    static func tom() { UserDefaults.standard.removeObject(forKey: nokkel) }
}

/// Teksten Tor skrev i «Si noe om denne» da sendingen feilet, og feilmeldingen (Store.siFeil).
struct SiUtkast: Equatable {
    var tekst: String
    var feil: String
}

/// Leser én rad om gangen: kan ikke raden leses, blir verdien nil i stedet for at hele svaret feiler.
struct TaalRad<T: Decodable>: Decodable {
    let verdi: T?
    init(from decoder: Decoder) throws { verdi = try? T(from: decoder) }
}

/// En oppgave slik databasen sendte den, med tidsstempelet raden har der (tasks.updated_at settes av databasen ved hver endring).
struct HentetOppgave: Decodable {
    let rad: TaskRow?
    let stempel: String?
    private enum K: String, CodingKey { case updated_at }
    init(from decoder: Decoder) throws {
        rad = try? TaskRow(from: decoder)
        stempel = try? decoder.container(keyedBy: K.self).decodeIfPresent(String.self, forKey: .updated_at)
    }
}
struct OppgaveStempel: Decodable { let id: String; let updated_at: String? }

struct TaskRow: Codable, Identifiable, Hashable {
    var id: String
    var t: String
    var w: String?
    var ringtittel: String?   // kort navn på anropsskjermen når den ringer (Tor 23.12.2026)
    var p: String?
    var c: String?
    var m: Int?
    var i: Int?
    var d: String?
    var s: String?
    var e: Int?
    var mt: String?
    var after: String?
    var docs: [Doc]?
    var src: [Src]?
    var done: Bool?
    var done_at: String?
    var dropped: Bool?
    var snooze: String?
    var star: Int?
    var deleg: String?
    var deleg_at: String?    // dagen oppgaven ble gitt bort («Gi til», Tor 13.12.2026)
    var deleg_purr: String?  // når du skal sjekke med personen
    var log: [String]?
    var next: String?
    var needs_triage: Bool?
    var sorteres: Bool?      // venter på sorteringsrunden (Tor 3.12.2026)
    var reminder_id: String?
    var created_at: String?
    var weeks: [WeekProp]?
    var kl: String?          // "HH:MM": vises ikke før dette klokkeslettet den dagen den skal gjøres
    var origin: String?
    var imp: Int?            // Tors viktighet 1–5 (5 viktigst). nil = standard for kilden
    var frist: String?       // ekte frist (ikke planlagt dag)
    var score_juster: [String: Double]?   // Tors justering av scoredelene: 1, 0.5 eller 0
    var hast: Int?           // Claudes vurdering av hast 0–20
    var sted: Sted?          // steds-påminnelse: varsler i Påminnelser når Tor kommer fram (Tor 1.12.2026)
    var hjelp: Hjelp?        // trinnvis hjelp fra Claude (Tor 7.12.2026, Tellere.swift)
    var gjort_av: String?    // «regnskap» når serveren krysset av fordi fakturaen er sendt (Tor 12.12.2026)
    var vedlegg: [Vedlegg]?
    var stryk_grunn: String? // hvorfor strøket: uviktig, feil, ikke_flere (Tor 15.12.2026)
    var lang_bort: String?   // dagen den ble lagt bort i noen uker / på ubestemt tid – unna i ajour den dagen
    var snooze_grunn: String? // hvorfor den er lagt bort, skrevet av kjøringene (Tor 17.12.2026) – vises i «Lagt bort»
    var kjede_id: String?    // Del opp (Tor 18.12.2026): id-en til oppgaven steget er delt ut fra
    var steg: Int?           // stegnummer (1, 2, 3 …) – bare det laveste åpne steget vises
    var steg_av: Int?        // antall steg
    var hast_maks: Int?      // høyeste hast oppgaven har hatt mens den lå – poengene synker aldri (Tor 18.12.2026)
    var forslag: [Forslag]?  // Claudes forslag til neste steg (tasks.forslag, Tor 3.12 / kortet «Klar til å trykke» 18.12.2026)
    var avtale: Avtale?      // avtale eller kollisjon: ukevisningen fra kalenderen og valgene (Tor 19.12.2026, Spill.swift)
    var ikke_naa_forslag: IkkeNaaForslag? // gjennomgangens forslag øverst i «Ikke nå»-menyen (Tor 21.12.2026)
    var ring: Bool?          // «Ring meg når jeg drar hjemmefra» (Tor 23.12.2026, Ring.swift)
    var lang_til: String?    // dagen den kommer tilbake (9999-12-31 = ubestemt) – ny i ajour den dagen  // bilder og PDF-er i Storage-bøtta «gjoreliste» (Tor 12.12.2026, Tellere.swift)
}
/// «Etter FU-møtet» → 2027-01-08: et logisk tidspunkt gjennomgangen av gjøremålene har foreslått (Tor 21.12.2026)
struct IkkeNaaForslag: Codable, Hashable { var tekst: String?; var til: String? }

/// Et vedlegg på en oppgave: navnet som vises, stien i bøtta «gjoreliste» og «pdf» eller «bilde».
struct Vedlegg: Codable, Hashable {
    var n: String
    var sti: String
    var type: String?
    var erPdf: Bool { type == "pdf" || sti.lowercased().hasSuffix(".pdf") }
    var json: [String: Any] { ["n": n, "sti": sti, "type": erPdf ? "pdf" : "bilde"] }
}
struct Sted: Codable, Hashable { var navn: String?; var lat: Double; var lon: Double; var radius: Double? }
/// Noe du venter på fra andre (tabellen waiting), samme felt som nettsidens Venter-fane (Tor 13.12.2026).
struct WaitRow: Codable, Identifiable, Equatable {
    var id: String
    var log: [String]?
    var who: String?
    var what: String?
    var purr: String?
    var answered: Bool?
    var answered_at: String?
    var dropped: Bool?
    var snooze: String?
    var purred: String?
}
struct Win: Codable, Identifiable, Equatable { var id: String; var d: String; var pts: Int?; var t: String? = nil; var src: String? = nil; var at: String? = nil }
struct Meeting: Codable, Identifiable, Equatable { var id: String; var d: String; var time: String?; var end: String?; var brief: Bool? }
struct Project: Codable { var k: String; var n: String }

struct ChoreEntry: Codable, Identifiable, Hashable {
    var id: String
    var chore: String
    var at: String
    var task_id: String?
    var log_day: String
    var run: String? = nil      // runde i en kjede (oppvask, klesvask, søppel)
    var kind: String? = nil     // done, clean (var allerede ren), elisabeth, na (ikke aktuelt), bonus
    var pts: Int? = nil
    var label: String? = nil
}

struct Laert: Codable, Identifiable, Hashable { var id: String; var tekst: String; var dato: String? }

struct UndoItem: Identifiable {
    let id = UUID()
    let text: String
    let prev: TaskRow?
    var choreId: String? = nil
    /// Bonuspoeng fra spillet (gull, kombo) som skal fjernes hvis Tor angrer.
    var bonusWin: String? = nil
    /// Tidspunktet avkryssingen fikk i kombo-rekken, så et angre ikke teller mot komboen (feiljakt 2026-12-12-gk-gjore-12).
    var kombo: Date? = nil
    /// Raden avkryssingen fikk i Historikk. Angres den i boblen, var den aldri gjort, og raden tas bort igjen.
    var hendelse: String? = nil
    /// Egen angre-handling for ting som ikke bare er en endret oppgave (for eksempel en ny oppgave).
    var action: (@MainActor () async -> Void)? = nil
}

// MARK: - Datoer (som "YYYY-MM-DD", lokal tid)

enum Day {
    private static let f: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()
    static func iso(_ d: Date) -> String { f.string(from: d) }
    // Hurtigminne (Tor 4.12.2026: lista hang ved rulling). Sorteringen spør om «i dag» og tolker de samme
    // datoene titusener av ganger per opptegning; DateFormatter er treg, så svarene gjenbrukes.
    private static let las = NSLock()
    private static var tolket: [String: Date] = [:]
    private static var idag: (dag: String, til: Date)?

    static func parse(_ s: String) -> Date {
        let k = String(s.prefix(10))
        las.lock(); defer { las.unlock() }
        if let d = tolket[k] { return d }
        guard let d = f.date(from: k) else { return Date() }   // ugyldig: som før, ikke husket
        if tolket.count > 5000 { tolket.removeAll() }
        tolket[k] = d
        return d
    }
    static var today: String {
        let na = Date()
        las.lock(); defer { las.unlock() }
        if let t = idag, na < t.til { return t.dag }
        let dag = f.string(from: na)
        let midnatt = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: na)) ?? na
        idag = (dag, midnatt)
        return dag
    }
    /// Som iso(), men husker svaret (lokalDag spør om de samme tidspunktene om og om igjen).
    private static var isoMinne: [Date: String] = [:]
    static func isoHusket(_ d: Date) -> String {
        las.lock(); defer { las.unlock() }
        if let s = isoMinne[d] { return s }
        let s = f.string(from: d)
        if isoMinne.count > 20000 { isoMinne.removeAll() }
        isoMinne[d] = s
        return s
    }
    private static var addMinne: [String: String] = [:]
    static func add(_ s: String, _ n: Int) -> String {
        let k = String(s.prefix(10)) + "|" + String(n)
        las.lock()
        if let r = addMinne[k] { las.unlock(); return r }
        las.unlock()
        let r = iso(Calendar.current.date(byAdding: .day, value: n, to: parse(s)) ?? Date())
        las.lock(); if addMinne.count > 5000 { addMinne.removeAll() }; addMinne[k] = r; las.unlock()
        return r
    }
    static func diff(_ a: String, _ b: String) -> Int {
        Calendar.current.dateComponents([.day], from: parse(b), to: parse(a)).day ?? 0
    }
    static func label(_ s: String, today: String) -> String {
        let k = diff(s, today)
        if k <= 0 { return "i dag" }
        if k == 1 { return "i morgen" }
        let d = parse(s)
        let wd = ["søn", "man", "tir", "ons", "tor", "fre", "lør"][Calendar.current.component(.weekday, from: d) - 1]
        return "\(wd) \(Calendar.current.component(.day, from: d)).\(Calendar.current.component(.month, from: d))"
    }
    static func nowISO() -> String { ISO8601DateFormatter().string(from: Date()) }
}

private func nn<T>(_ x: T?) -> Any {
    if let x { return x }
    return NSNull()
}

// MARK: - Lokal kopi (vises med en gang når appen åpnes)

struct CacheFile: Codable {
    var tasks: [TaskRow]
    var waiting: [WaitRow]
    var wins: [Win]
    var meetings: [Meeting]
    var projects: [String: String]
    var chores: [ChoreEntry]
    var pending: [String]          // eldre: oppgaver med endringer som ikke har nådd databasen
    var savedAt: String
    var ko: [VentendeOp]?          // fra 30.11.2026: alle endringer som venter på nett, i rekkefølge
}

enum LocalCache {
    static var url: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("gjoreliste-cache.json")
    }
    static func read() -> CacheFile? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        if let c = try? JSONDecoder().decode(CacheFile.self, from: data) { return c }
        // Fila finnes, men lar seg ikke lese (f.eks. et nytt felt etter en oppdatering): køen med endringer som
        // ikke er sendt, reddes for seg og føres i feilloggen – før ble den kastet stille (ff-felles-1). Lista
        // hentes på nytt fra databasen.
        guard let ko = Lagringsko.reddKo(fra: data, nokkel: "ko", app: "Gjøreliste"), !ko.isEmpty else { return nil }
        return CacheFile(tasks: [], waiting: [], wins: [], meetings: [], projects: [:], chores: [], pending: [],
                         savedAt: Day.nowISO(), ko: ko)
    }
    /// Skrives i rekkefølge i bakgrunnen, så avkryssing og rulling aldri venter på disken (Tor 5.12.2026).
    private static let ko = DispatchQueue(label: "no.sparhell.gjoreliste.cache", qos: .utility)
    static func write(_ c: CacheFile) {
        ko.async {
            if let data = try? JSONEncoder().encode(c) { try? data.write(to: url, options: .atomic) }
        }
    }
    /// Venter til alt som er sendt til skriving er på disken.
    static func flush() { ko.sync {} }
    static func clear() { ko.sync { try? FileManager.default.removeItem(at: url) } }

    /// Lista og køen til en konto som må logge inn igjen, lagt til side mens en annen konto brukes (29.12.2026)
    private static func sideUrl(_ konto: String) -> URL {
        let navn = Data(konto.lowercased().utf8).map { String(format: "%02x", $0) }.joined()
        return url.deletingLastPathComponent().appendingPathComponent("gjoreliste-cache-\(navn).json")
    }
    static func leggTilSide(_ konto: String) {
        ko.sync {
            try? FileManager.default.removeItem(at: sideUrl(konto))
            try? FileManager.default.moveItem(at: url, to: sideUrl(konto))
        }
    }
    /// Tar fram det som ble lagt til side. nil: ingenting der.
    static func hentTilbake(_ konto: String) -> CacheFile? {
        let fantes = ko.sync { () -> Bool in
            guard FileManager.default.fileExists(atPath: sideUrl(konto).path) else { return false }
            try? FileManager.default.removeItem(at: url)
            return (try? FileManager.default.moveItem(at: sideUrl(konto), to: url)) != nil
        }
        return fantes ? read() : nil
    }
}

// MARK: - Store

@MainActor
final class Store: ObservableObject {
    /// Én felles Store for appen og Siri/Snarveier (så de ikke skriver over hverandres lokale kø).
    static let shared = Store()
    @Published var tasks: [TaskRow] = [] { didSet { rekkeMinne = nil; gjortMinne = nil; nettoMinne = nil; plassMinne = nil } }
    @Published var waiting: [WaitRow] = [] { didSet { rekkeMinne = nil; gjortMinne = nil } }
    @Published var wins: [Win] = [] { didSet { rekkeMinne = nil; gjortMinne = nil; nettoMinne = nil } }
    /// Farten ajour-datoen regnes av (nettoPerDag i Spill.swift), husket til oppgavene, poengene eller husarbeidet
    /// endres, dagen skifter eller dagsmålet nås. Toppen spurte om den ved hver tegning: 8 dager × 5 runder gjennom
    /// alle oppgavene (ytelsesgjennomgang 22.12.2026). Tallene og toppen er uendret.
    var nettoMinne: (dag: String, nadd: [String: String], verdi: Double)?
    /// Siden «Gjort», husket til lista endres eller dagen skifter. Før ble hele historikken (stats per dag × alle
    /// oppgaver) regnet ut ved hver opptegning (feiljakt 2026-12-13-gjoreliste-gjort-tungt).
    private var gjortMinne: (dag: String, data: GjortData)?
    /// Hvor hver oppgave ligger i lista, så radene i «Gjort» ikke må lete gjennom alle oppgavene (yt-gjoreliste-8)
    private var plassMinne: [String: Int]?
    func oppgave(_ id: String) -> TaskRow? {
        if plassMinne == nil { plassMinne = Dictionary(tasks.indices.map { (tasks[$0].id, $0) }, uniquingKeysWith: { a, _ in a }) }
        return plassMinne?[id].map { tasks[$0] }
    }
    /// Dager på rad og beste dag siste uke, husket til lista endres eller dagen skifter. Toppen spør om dem ved hver
    /// opptegning, og hver utregning går gjennom alle oppgavene for opptil 365 dager (feiljakt 2026-12-12-gk-gjore-12).
    private var rekkeMinne: (dag: String, streak: Int?, best: Int?)?
    /// Innbokser som teller ned av seg selv (Tor 7.12.2026, Tellere.swift)
    @Published var tellere: [Teller] = []
    /// Poeng som kom fra andre apper og enheter mens appen var lukket (Spill.swift, Tor 7.12.2026)
    @Published var sidenSist: SidenSist?
    /// Oppgaver som ble krysset av fordi påminnelsen ble krysset av (for kilden i «siden sist»-radene)
    var fraPaaminnelser = Set<String>()
    /// Når Tor sist krysset av noe selv. Toppen viser «+N» bare rett etter dette, ikke når data lastes inn.
    var lastAction = Date.distantPast
    @Published var now = Date()
    @Published var meetings: [Meeting] = []
    @Published var projects: [String: String] = [:]
    @Published var loggedIn = API.shared.isLoggedIn
    @Published var error: String? { didSet { errorProv = nil; errorUtenProv = false; errorBlir = false; errorKnapp = nil } }
    /// Det «Prøv igjen» i feilbanneret skal gjøre for akkurat denne feilen. nil = send køen og hent lista (fe-gjoreliste-15).
    var errorProv: (@MainActor () async -> Void)?
    /// Feil der det ikke finnes noe å prøve igjen (endringen ble avvist, oppgaven er borte): banneret viser ingen «Prøv igjen».
    var errorUtenProv = false
    /// Knappen i banneret når den gjør noe annet enn «Prøv igjen» (tekst og symbol)
    var errorKnapp: (tekst: String, symbol: String)?
    /// Feil som ikke kom fra hentingen av lista: en vellykket henting skal ikke ta dem bort, bare Tor eller «Prøv igjen».
    var errorBlir = false
    /// Viser en feil i banneret øverst. Sett alltid feil slik når den ikke gjelder hentingen av lista.
    func visFeil(_ tekst: String, kode: String, knapp: (tekst: String, symbol: String)? = nil, prov: (@MainActor () async -> Void)? = nil) {
        error = tekst; errorKode = kode
        errorProv = prov; errorUtenProv = prov == nil; errorBlir = true; errorKnapp = knapp
    }
    /// Tjenesten og koden til `error`, vist i feilbanneret øverst (gk-gjoreliste-1-04, 2-09)
    @Published var errorKode: String?
    /// Rader Tor nettopp har endret selv: Live-signalet tilbake fra dem gir ingen full henting (gk-gjoreliste-1-06)
    var egneEndringer: [String: Date] = [:]
    /// Hva lista viste ved forrige tikk: dagen og de åpne oppgavene
    var tickSignatur = ""
    @Published var undoItem: UndoItem?
    /// Spill og eksperimenter (Spill.swift)
    @Published var spillLogg: [SpillHendelse] = []
    /// Dagens plan for dagsmålet, regnet ut i Supabase (config «dagsmal-plan», Tor 4.12.2026).
    @Published var dagsmalPlan: DagsmalPlan? = DagsmalPlan.lagret()
    /// «Si noe om denne» (Tor 18.12.2026): rundene som ikke er lukket, hvilke bokser som er åpne, og et teller-puls
    /// per oppgave som starter den lille ristingen når valgene blir klare.
    @Published var siRader: [SiRad] = []
    @Published var siApen: Set<String> = []
    /// Kalenderen sier at Tor er i et møte eller på kontoret nå (Mac legger da «Dagens hjemmeting» sammen, Tor 21.12.2026)
    @Published var borteNa = false
    /// Dagens kalender slik den sist ble hentet for `borteNa` (Spill.swift oppdaterBorte)
    var borteUke: (dag: String, hendelser: [UkeHendelse])?
    /// Ukevisningen fra kalenderen, husket per mandag (Spill.swift hentUke)
    var ukeMinne: [String: (hentet: Date, hendelser: [UkeHendelse])] = [:]
    /// «Legg bort til en dato» i ⋯-menyen (Tor 21.12.2026): oppgaven arket med datovelgeren gjelder
    @Published var leggBortDatoId: String?
    @Published var siPuls: [String: Int] = [:]
    var siPoll: Task<Void, Never>?
    /// Oppgaver som blir stående i lista mens «Claude foreslår»-boksen er åpen, også når et valg la dem bort,
    /// strøk dem eller krysset dem av – så Tor kan ta flere valg. Ferdig tar dem ut (Tor 19.12.2026).
    @Published var siHold: Set<String> = []
    /// Runder som alt har glidd inn én gang: boksen animeres ikke på nytt når raden rulles forbi (Tor 19.12.2026).
    var siVist: Set<String> = []
    /// Oppgaven der «Si noe»-feltet er åpent i lista (bare én om gangen). Feltet er skjult ellers (Tor 19.12.2026).
    @Published var siSkriv: String?
    /// «Klar til å trykke»-kortene Tor har åpnet. Ett trykk åpner alt i kortet, neste lukker alt (Tor 22.12.2026).
    @Published var klarApen: Set<String> = []
    /// Sendingen som feilet, per oppgave: teksten og feilmeldingen. Feltet er ute av skjermen mens «Claude jobber»
    /// vises, så feilen må ligge her til feltet er tilbake (feiljakt 20.12.2026: teksten forsvant uten melding).
    @Published var siFeil: [String: SiUtkast] = [:]
    /// Oppgaver som var kort i «Klar til å trykke» da Tor tok et valg: bare de står som kort til Ferdig.
    var siHoldKort: Set<String> = []
    /// Rekkefølgen på «Klar til å trykke»-kortene sist lista ble tegnet, så et kort som venter på Ferdig ikke flytter seg
    var sisteKlar: [String] = []
    /// Historikk: valgene i «Claude foreslår» (tabellen gjoreliste_hendelser, Tor 19.12.2026).
    @Published var hendelser: [Hendelse] = []
    /// Hvor langt «Vis N andre» har bladd i «Dagens hjemmeting» (nullstilles ikke – lista roterer)
    @Published var hjemmeForskyv = 0
    /// «Dagens hjemmeting» står til dette tidspunktet etter at ringen ble full (Tor 27.12.2026)
    @Published var hjemmeHoldTil: Date?
    /// Mål for husarbeid per dag (config «hjemme-mal», Tor 18.12.2026)
    @Published var hjemmeMalCfg: HjemmeMal? = (UserDefaults.standard.data(forKey: "hjemmeMal")).flatMap { try? JSONDecoder().decode(HjemmeMal.self, from: $0) }
    /// Når dagsmålet ble nådd, per dag (config «dagsmal-nadd», Tor 17.12.2026). Nye oppgaver etter det teller som morgendagens.
    /// Ikke @Published: appen fyller inn selv når den ser målet nådd, også midt i tegningen av skjermen.
    var naddKart: [String: String] = (UserDefaults.standard.dictionary(forKey: "dagsmalNadd") as? [String: String]) ?? [:]
    @Published var sporsmal: Sporsmal?
    var lukketTider: [Date] = []
    @Published var openTaskId: String?
    /// Navnene i «Gi til …» (config «gjoreliste-personer», hentes etter innlogging som på nettsiden)
    /// «Det Claude har lært» (config «gjoreliste-laert», Tor 15.12.2026): snevre regler fra «Ikke lag flere sånne»
    @Published var laert: [Laert] = []
    @Published var personer: [String] = UserDefaults.standard.stringArray(forKey: "gjorelistePersoner") ?? []
    /// «Gjort» sorterer husarbeid etter klokkeslettet i chore_log, så den regnes på nytt også når bare det er nytt –
    /// ellers ble et knappetrykk stående nederst i dagen (kontroll 22.12.2026).
    @Published var chores: [ChoreEntry] = [] { didSet { nettoMinne = nil; gjortMinne = nil } }
    /// true mens appen henter nytt fra databasen i bakgrunnen.
    @Published var syncing = false
    /// Innstillingene for lista, felles med nettsiden.
    @Published var settings: ListSettings = {
        if let d = UserDefaults.standard.data(forKey: "listSettings"), let s = try? JSONDecoder().decode(ListSettings.self, from: d) { return s }
        return ListSettings()
    }()
    /// Rekkefølgen holdes litt etter at du har endret viktighet, før lista stokkes om.
    @Published var frozenOrder: [String]?
    private var unfreezeTask: Task<Void, Never>?
    /// Endringer som ikke har nådd databasen ennå (uten nett), i rekkefølge. Lagres på disk og sendes når nettet er tilbake.
    @Published var ko: [VentendeOp] = []
    var sender = false
    /// Endringer som ble sendt og tatt ut av køen mens lista ble hentet (feiljakt gj-b19-02). De legges oppå
    /// svaret sammen med køen, så en avkrysning rett etter åpning ikke dukker opp igjen som ugjort.
    var sendtUnderLasting: [VentendeOp]?

    init() {
        if let c = LocalCache.read() {
            tasks = c.tasks; waiting = c.waiting; wins = c.wins; meetings = c.meetings
            projects = c.projects; chores = c.chores; ko = c.ko ?? []
            // Eldre versjoner husket bare hvilke oppgaver som var endret: send hele tilstanden én gang
            for id in c.pending { if let t = tasks.first(where: { $0.id == id }) { ko.append(.oppdater("tasks", id, stateFields(t))) } }
        }
    }

    /// Lagrer lista lokalt, så den kan vises med en gang neste gang appen åpnes.
    func saveCache() {
        cacheVenter?.cancel(); cacheVenter = nil
        // Det som ble ferdig for over 60 dager siden, hentes fra databasen like etter start og trenger ikke leses fra disken
        // før første skjerm vises (yt-gjoreliste-13). Gjentakende oppgaver og alt åpent er alltid med.
        let grense = Day.add(today, -60)
        let nye = tasks.filter { ($0.done != true && $0.dropped != true) || $0.e != nil || ($0.done_at ?? "9") >= grense }
        LocalCache.write(CacheFile(tasks: nye, waiting: waiting, wins: wins, meetings: meetings,
                                   projects: projects, chores: chores, pending: [],
                                   savedAt: Day.nowISO(), ko: ko))
    }
    /// Skriver kopien et halvt sekund etter siste endring, så én avkryssing gir én skriving i stedet for tre–fire
    /// (ytelsesgjennomgang 22.12.2026). En ny endring i køen skrives fortsatt med en gang (iKo), så ingenting Tor
    /// gjør kan gå tapt. Går appen i bakgrunnen, skrives det som venter straks (skrivCacheNa).
    private var cacheVenter: Task<Void, Never>?
    func saveCacheSnart() {
        cacheVenter?.cancel()
        cacheVenter = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            self?.saveCache()
        }
    }
    func skrivCacheNa() { if cacheVenter != nil { saveCache() } }

    /// Hurtigknappene og Tody-oppgaven hver av dem krysser av.
    static let choreTask = ["oppvask": "tody-kitchen-do-the-dishes", "soppel": "tody-kitchen-take-out-garbage"]
    /// Ikon, navn i historikken og tekst etter trykk for hver hurtigknapp.
    static let choreInfo: [String: (symbol: String, name: String, done: String)] = [
        "oppvask": ("fork.knife", "Oppvask", "Oppvasken er tatt."),
        "soppel": ("trash.fill", "Søpla ut", "Søpla er ute."),
        "vask": ("washer.fill", "Klesvask satt på", "Klesvasken er satt på."),
        "tork": ("wind", "Hengt til tørk / tørketrommel", "Klærne er til tørk."),
        "brett": ("tshirt.fill", "Brettet og lagt på plass", "Klærne er brettet og lagt på plass."),
    ]
    @Published var syncReminders: Bool = (UserDefaults.standard.object(forKey: "syncReminders") as? Bool) ?? true {
        didSet {
            UserDefaults.standard.set(syncReminders, forKey: "syncReminders")
            if syncReminders { scheduleSync() }
        }
    }

    let goal = 100
    var today: String { Day.today }
    private var syncTask: Task<Void, Never>?
    /// Sendingen av køen som går i bakgrunnen (se Ko.swift)
    var koTask: Task<Void, Never>?
    private let praise = ["Én mindre.", "Unnagjort.", "Bra jobba.", "Det var den.", "Godt. Neste?", "Ferdig med den.", "Sånn ja."]

    // MARK: Lasting

    /// Lastingen som pågår nå. Kommer et nytt kall mens den går (f.eks. dra-for-å-oppdatere rett etter at appen
    /// ble aktiv), venter det på den i stedet for å gi opp, så hjulet viser når lista faktisk er oppdatert.
    /// Den går i en egen Task, så SwiftUI ikke avbryter nettkallene når dra-hjulet forsvinner.
    private static var lasting: Task<Void, Never>?

    func load() async {
        if let pagar = Store.lasting { await pagar.value; return }
        let jobb = Task { [weak self] () -> Void in await self?.lastInnhold() }
        Store.lasting = jobb
        await jobb.value
        Store.lasting = nil
        // Ting lista ikke trenger for å vises, gjøres etterpå, uten at dra-hjulet venter (Tor 4.12.2026: refresh hang)
        Task { [weak self] in await self?.etterLasting() }
        // Handlelista til raden «Handle N ting» hentes her (ved oppstart, forgrunn og dra-for-å-oppdatere) – raden selv
        // er tom når lista er tom og kan ikke hente (funn 2026-12-22-yt-handle-1).
        if loggedIn { Task { await HandleLager.felles.last() } }
    }

    /// Når appen kommer fram igjen, er nettet ofte ikke klart i første sekund, og første henting feiler stille –
    /// lista ble stående gammel til Tor dro for å oppdatere (17.12.2026). Nettfeil prøves derfor to ganger til.
    private func lastInnhold() async {
        for forsok in 0..<3 {
            await lastInnholdEnGang()
            guard nettfeil, forsok < 2, loggedIn, !Store.ettForsok else { return }
            try? await Task.sleep(for: .seconds(forsok == 0 ? 1.5 : 4))
        }
    }

    private var nettfeil = false
    /// Satt mens iOS har vekket appen i bakgrunnen: da er tiden knapp, og hentingen prøver bare én gang (fe-gjoreliste-05)
    static var ettForsok = false
    /// Rader fra sanntid som kom mens lista ble hentet – legges til igjen hvis hentingen var et øyeblikk for tidlig ute
    private var liveWins: [Win] = []
    private var liveChores: [ChoreEntry] = []
    private var liveTasks: [String: [String: Any]] = [:]

    /// Raden vi har med de mottatte feltene lagt oppå (felt som ikke er med i signalet, beholdes)
    private func medLive(_ i: Int, _ rad: [String: Any]) -> TaskRow? {
        guard let gammel = try? JSONEncoder().encode(tasks[i]),
              var obj = try? JSONSerialization.jsonObject(with: gammel) as? [String: Any] else { return nil }
        obj.merge(rad) { _, ny in ny }
        guard let d = try? JSONSerialization.data(withJSONObject: obj), let ny = try? JSONDecoder().decode(TaskRow.self, from: d) else { return nil }
        return medEget(ny, i)
    }
    /// Tors egne endringer på raden som ikke er sendt ennå (dårlig nett), ligger fortsatt øverst – ellers viste
    /// raden fra serveren den gamle tilstanden til neste henting (fe-gjoreliste-09)
    private func medEget(_ rad: TaskRow, _ i: Int) -> TaskRow {
        var ny = medKo([rad]).first ?? rad
        if ny.reminder_id == nil { ny.reminder_id = tasks[i].reminder_id }
        return ny
    }
    @discardableResult
    private func leggPaLive(_ id: String, _ rad: [String: Any]) -> Bool {
        guard let i = tasks.firstIndex(where: { $0.id == id }), let ny = medLive(i, rad) else { return false }
        if ny != tasks[i] { tasks[i] = ny }
        return true
    }

    /// Et signal på en rad Tor selv endret for mindre enn 15 sekunder siden, er nesten alltid svaret på hans egen endring.
    /// Er raden i signalet likevel en annen enn den vi viser, kan noen andre ha endret den samtidig (knappen på kjøkkenet,
    /// Claude): da leses akkurat den raden én gang til om et øyeblikk. Før ble signalet kastet, og neste avkryssing her
    /// skrev over det andre hadde ført (kontroll 22.12.2026).
    private var egenSjekk = Set<String>()
    private var egenJobb: Task<Void, Never>?
    func sjekkEgenRad(_ id: String, _ rad: [String: Any]) {
        guard let i = tasks.firstIndex(where: { $0.id == id }), let ny = medLive(i, rad), ny != tasks[i] else { return }
        egenSjekk.insert(id)
        planleggEgenSjekk()
    }
    private func planleggEgenSjekk() {
        egenJobb?.cancel()
        egenJobb = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled, let self, self.loggedIn else { return }
            await self.ventPaKo()
            guard !Task.isCancelled else { return }
            let ider = self.egenSjekk, start = Date()
            self.egenSjekk = []
            guard let svar: [HentetOppgave] = try? await API.shared.select("tasks", [URLQueryItem(name: "id", value: Self.idListe(Array(ider)))]) else {
                // Avbrutt av et nytt signal eller uten nett: radene står fortsatt for tur (kontroll 22.12.2026)
                self.egenSjekk.formUnion(ider)
                return
            }
            var igjen = false
            for r in svar.compactMap(\.rad) {
                // Endret Tor raden igjen mens den ble hentet, er svaret for gammelt: les den på nytt etterpå
                if let e = self.egneEndringer[r.id], e > start { self.egenSjekk.insert(r.id); igjen = true; continue }
                guard let i = self.tasks.firstIndex(where: { $0.id == r.id }) else { continue }
                let ny = self.medEget(r, i)
                if ny != self.tasks[i] { self.tasks[i] = ny }
            }
            self.publishWidget()
            if igjen { self.planleggEgenSjekk() }
        }
    }
    static func idListe(_ ider: [String]) -> String {
        "in.(" + ider.map { "\"" + $0.replacingOccurrences(of: "\"", with: "") + "\"" }.joined(separator: ",") + ")"
    }

    // Radene slik databasen sist sendte dem, og tidsstempelet hver av dem hadde. Bare hentingen under skriver her –
    // aldri Tors egne endringer eller Live – så en rad som er endret noe sted, alltid har et annet stempel i databasen.
    private var serverRader: [String: TaskRow] = [:]
    private var serverStempel: [String: String] = [:]
    private var sistHeltHentet = Date.distantPast
    private func glemServerRader() { serverRader = [:]; serverStempel = [:]; sistHeltHentet = .distantPast }

    /// Alle oppgavene fra databasen. Første gang etter oppstart og hver sjette time hentes hele tabellen (1,1 MB). Ellers
    /// hentes bare id og tidsstempel for alle, og så hele raden for dem som er nye eller endret – da er også slettede
    /// rader borte (yt-gjoreliste-1). Lista blir den samme som ved full henting.
    private func hentOppgaver() async throws -> [TaskRow] {
        if serverRader.isEmpty || Date().timeIntervalSince(sistHeltHentet) > 6 * 3600 { return try await hentAlleOppgaver() }
        let stempler: [OppgaveStempel] = try await API.shared.selectAlle("tasks", side: 1000, felt: "id,updated_at")
        let nye = stempler.filter { $0.updated_at == nil || serverStempel[$0.id] != $0.updated_at }.map(\.id)
        if nye.count > 100 { return try await hentAlleOppgaver() }
        if !nye.isEmpty {
            let svar: [HentetOppgave] = try await API.shared.select("tasks", [URLQueryItem(name: "id", value: Self.idListe(nye))])
            // Det som ikke kom med (slettet i mellomtiden, eller kan ikke leses), skal ikke stå igjen som gammel rad
            for id in nye { serverRader[id] = nil; serverStempel[id] = nil }
            taImot(svar)
        }
        // Uten stempel her: raden kunne ikke leses (feil form) og hoppes over, som ved full henting
        return stempler.compactMap { serverRader[$0.id] }
    }
    private func hentAlleOppgaver() async throws -> [TaskRow] {
        let svar: [HentetOppgave] = try await API.shared.selectAlle("tasks")
        glemServerRader()
        taImot(svar)
        sistHeltHentet = Date()
        return svar.compactMap(\.rad)
    }
    private func taImot(_ svar: [HentetOppgave]) {
        // Én rad med feil form skal aldri stoppe hele lista (Tor 13.12.2026: lista sto fast fra 9.12)
        let uleste = svar.filter { $0.rad == nil }.count
        if uleste > 0 { print("Gjøreliste: \(uleste) oppgaver kunne ikke leses og ble hoppet over") }
        for r in svar {
            guard let rad = r.rad else { continue }
            serverRader[rad.id] = rad
            serverStempel[rad.id] = r.stempel
        }
    }

    /// Et knappetrykk hjemme (Home Assistant) skal synes med en gang, også når flere kommer rett etter hverandre.
    /// Svarer true når raden er lagt helt på plass, så hele lista (1,1 MB) ikke må hentes for én endring – før ga hver
    /// Live-hendelse en full henting, ca. 140 runder på 10 timer (yt-gjoreliste-1). Pågår en henting, svares false:
    /// da hentes det én gang til etterpå, som før.
    @discardableResult
    func visMedEnGang(_ tabell: String, type: String, rad: [String: Any]?, slettet id: String?) -> Bool {
        if type == "DELETE" {
            liveWins.removeAll { $0.id == id }
            liveChores.removeAll { $0.id == id }
            guard !syncing, let id else { return false }
            switch tabell {
            case "tasks" where tasks.contains(where: { $0.id == id }): tasks.removeAll { $0.id == id }
            case "wins" where wins.contains(where: { $0.id == id }): wins.removeAll { $0.id == id }
            case "chore_log" where chores.contains(where: { $0.id == id }): chores.removeAll { $0.id == id }
            default: return false
            }
            return true
        }
        // Husarbeid med egen oppgave gir poeng gjennom oppgavens logg, så raden må også oppdateres med en gang
        if type == "UPDATE", tabell == "tasks", let id, let rad {
            liveTasks[id] = rad
            let lagtInn = leggPaLive(id, rad)
            return lagtInn && !syncing
        }
        guard type == "INSERT", let rad, let d = try? JSONSerialization.data(withJSONObject: rad) else { return false }
        if tabell == "tasks" {
            guard !syncing, let t = try? JSONDecoder().decode(TaskRow.self, from: d) else { return false }
            if !tasks.contains(where: { $0.id == t.id }) { tasks.append(t) }
            return true
        }
        if tabell == "wins", let w = try? JSONDecoder().decode(Win.self, from: d), !wins.contains(where: { $0.id == w.id }) {
            liveWins.append(w)
            wins.append(w)
            return !syncing
        } else if tabell == "chore_log", let c = try? JSONDecoder().decode(ChoreEntry.self, from: d), !chores.contains(where: { $0.id == c.id }) {
            liveChores.append(c)
            chores.insert(c, at: 0)
            return !syncing
        }
        return false
    }

    /// Etter en Live-endring som er lagt rett inn: widgetene, dagsmålplanen og Påminnelser følger med, samlet når det
    /// har vært ro i ett sekund – uten å hente hele lista.
    private var etterLiveJobb: Task<Void, Never>?
    func etterLive() {
        etterLiveJobb?.cancel()
        etterLiveJobb = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled, let self, self.loggedIn else { return }
            await self.loadSettings()
            await self.ryddKjedevarsler()
            self.publishWidget()
            self.scheduleSync()
        }
    }

    /// Kjedevarsler («Neste steg») for steg som er tatt på en annen enhet eller med en knapp hjemme, ryddes bort
    private func ryddKjedevarsler() async {
        let ventende = await UNUserNotificationCenter.current().pendingNotificationRequests().map(\.identifier)
        // Leses etter ventingen, så et steg som ble lagt til imens, ikke mister varselet sitt
        let apne = Set(tasks.filter { $0.done != true && $0.dropped != true }.map(\.id))
        let foreldet = ventende.filter { $0.hasPrefix("kjede-") && !apne.contains($0) }
        if !foreldet.isEmpty { UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: foreldet) }
    }

    private func lastInnholdEnGang() async {
        nettfeil = false
        if !syncing { syncing = true }
        defer { if syncing { syncing = false } }
        // Endringer gjort uten nett sendes før vi henter nytt
        await ventPaKo()
        await sendKo()
        if !loggedIn { return }
        sendtUnderLasting = []
        defer { sendtUnderLasting = nil }
        liveWins = []; liveChores = []; liveTasks = [:]
        do {
            async let t: [TaskRow] = hentOppgaver()
            async let w: [TaalRad<WaitRow>] = API.shared.select("waiting")
            // Alle ekstrapoengene, ikke bare siste uke: «Gjort» viser hele historikken med poeng per dag, som nettsiden (Tor 13.12.2026)
            async let wi: [Win] = API.shared.selectAlle("wins")
            async let m: [Meeting] = API.shared.select("meetings")
            async let p: [Project] = API.shared.select("projects")
            async let ch: [ChoreEntry] = API.shared.select("chore_log", [URLQueryItem(name: "order", value: "at.desc"),
                                                                        URLQueryItem(name: "limit", value: "500")])
            async let innst: Void = loadSettings()
            let (tt, ww, wiwi, mm, pp, chch) = try await (t, w, wi, m, p, ch)
            _ = await innst
            // Behold koblinger til påminnelser som ennå ikke har nådd databasen
            let localLinks = Dictionary(tasks.compactMap { t in t.reminder_id.map { (t.id, $0) } }, uniquingKeysWith: { a, _ in a })
            // Bare det som faktisk er nytt settes: hver setting tegner hele lista på nytt (ytelsesgjennomgang 22.12.2026)
            let nyeTasks = medKo(tt.map { r in
                var r = r
                if r.reminder_id == nil, let rid = localLinks[r.id] { r.reminder_id = rid }
                return r
            })
            if nyeTasks != tasks { tasks = nyeTasks }
            await ryddKjedevarsler()
            let nyVent = medKoWaiting(ww.compactMap(\.verdi))
            if nyVent != waiting { waiting = nyVent }
            var nyeWins = medKoWins(wiwi)
            for w in liveWins where !nyeWins.contains(where: { $0.id == w.id }) { nyeWins.append(w) }
            if nyeWins != wins { wins = nyeWins }
            if mm != meetings { meetings = mm }
            var nyeChores = medKoChores(chch)
            for c in liveChores where !nyeChores.contains(where: { $0.id == c.id }) { nyeChores.insert(c, at: 0) }
            if nyeChores != chores { chores = nyeChores }
            for (id, rad) in liveTasks { leggPaLive(id, rad) }
            let nyeProsjekter = Dictionary(pp.map { ($0.k, $0.n) }, uniquingKeysWith: { a, _ in a })
            if nyeProsjekter != projects { projects = nyeProsjekter }
            if error != nil, !errorBlir { error = nil; errorKode = nil }
            // Avkrysninger fra widgeten tas med FØR widgeten skrives på nytt fra databasen – ellers spratt oppgaven
            // tilbake som ugjort i widgeten når appen ble vekket i bakgrunnen (fe-gjoreliste-02)
            await taWidgetKryss()
            publishWidget()
        } catch APIError.notLoggedIn {
            loggedIn = false
        } catch where erAvbrutt(error) {
            // Avbrutt henting: ikke noe banner. Lista på skjermen er like riktig som før, og neste henting tar resten.
            nettfeil = true
        } catch let u as URLError {
            nettfeil = true
            self.error = "Uten nett – viser sist lagrede liste. Endringer sendes når appen får kontakt."
            self.errorKode = Self.feilKode(u)
        } catch {
            self.error = norskFeil(error)
            self.errorKode = Self.feilKode(error)
        }
    }

    /// Det som kan vente til lista er vist: kontonavnet, avkrysninger fra widgeten, spill-loggen og Påminnelser.
    private func etterLasting() async {
        guard loggedIn else { return }
        await lastTellere()
        await API.shared.syncEmail()
        if account != API.shared.email { account = API.shared.email }
        // Avkrysninger gjort i en widget mens appen var lukket (også her, for når lista ikke kunne hentes)
        await taWidgetKryss()
        await hentDelte()
        if Date().timeIntervalSince(spillHentet) > 300, let sl: [SpillHendelse] = try? await API.shared.selectAlle("spill_logg", [URLQueryItem(name: "dag", value: "gte.\(Day.add(today, -30))")]) {
            spillHentet = Date()
            if sl != spillLogg { spillLogg = sl }
        }
        // Påminnelser synkes etter en henting bare når oppgavene er endret siden sist, ellers høyst hvert 5. minutt.
        // Endringer gjort i Påminnelser selv kommer som før med en gang (EKEventStoreChanged → scheduleSync).
        if syncReminders {
            if let s = sistSynket, s.tasks == tasks, Date().timeIntervalSince(s.tid) < 300 { return }
            await RemindersSync.shared.run(store: self)
            sistSynket = (tasks, Date())
        }
    }

    /// Avkrysninger gjort i en widget mens appen var lukket.
    /// Avkrysningen tas ut av widget-køen først når den er lagt i appens egen kø (feiljakt gj-b20-01).
    private func taWidgetKryss() async {
        for id in Shared.pending() {
            if let t = tasks.first(where: { $0.id == id }) {
                // Poengene på dagen avkryssingen ble gjort, ikke dagen appen åpnes (feiljakt 2026-12-12-gk-gjore-12)
                if isOpen(t) { await complete(t, fromReminders: true, nar: Shared.pendingTid(id)); widgetAngre.append(t) }
                Shared.removePending(id)
            } else if error == nil, !tasks.isEmpty {
                // Lista er hentet og oppgaven finnes ikke lenger
                Shared.removePending(id)
            }
            // Ellers: lista kunne ikke hentes og oppgaven er ukjent – behold avkrysningen til neste gang
        }
        visWidgetAngre()
    }

    /// Oppgaver krysset av i widgeten som Tor ikke har fått angre-boblen for ennå
    private var widgetAngre: [TaskRow] = []
    /// Angre-boble for det som ble krysset av i widgeten (Tor 21.12.2026, gk-gjoreliste-2-17). Vises bare når appen er
    /// framme, og går bort etter tre sekunder som de andre boblene – før ble den stående til neste boble (fe-gjoreliste-03).
    func visWidgetAngre() {
        guard !widgetAngre.isEmpty, Self.appenErFramme else { return }
        let forrige = widgetAngre
        widgetAngre = []
        let tekst = forrige.count == 1 ? "«\(forrige[0].t)» krysset av i widgeten" : "\(forrige.count) krysset av i widgeten"
        showUndo(tekst, nil, action: { [weak self] in
            guard let self else { return }
            for p in forrige { await self.apply(p, undoText: nil, prev: p) }
        })
    }
    static var appenErFramme: Bool {
        #if os(iOS)
        return UIApplication.shared.applicationState == .active
        #else
        return true
        #endif
    }

    @Published var account: String? = API.shared.email

    private struct ConfigRow: Decodable { var id: String; var tekst: String? }
    func loadSettings() async {
        Task { await lastSi() }
        guard let rows: [ConfigRow] = try? await API.shared.select("config", [URLQueryItem(name: "id", value: "in.(gjoreliste-innstillinger,dagsmal-plan,gjoreliste-personer,gjoreliste-laert,dagsmal-nadd,hjemme-mal)")]) else { return }
        if let lt = rows.first(where: { $0.id == "gjoreliste-laert" })?.tekst, let ld = lt.data(using: .utf8),
           !egenConfig("gjoreliste-laert"), let l = try? JSONDecoder().decode([Laert].self, from: ld), l != laert { laert = l }
        // Navnene du kan gi oppgaver til («Gi til», Tor 13.12.2026): fra databasen, ikke koden – repoet er offentlig
        if let pt = rows.first(where: { $0.id == "gjoreliste-personer" })?.tekst, let pd = pt.data(using: .utf8),
           let liste = try? JSONDecoder().decode([String].self, from: pd) {
            let navn = liste.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            if navn != personer { personer = navn }
            UserDefaults.standard.set(navn, forKey: "gjorelistePersoner")
        }
        if let nt = rows.first(where: { $0.id == "dagsmal-nadd" })?.tekst, let nd = nt.data(using: .utf8),
           let k = try? JSONDecoder().decode([String: String].self, from: nd) {
            // Serverens tid vinner, men en tidligere tid appen selv så (før serveren rakk det) beholdes
            var ny = k
            for (d, t) in naddKart {
                if let gammel = ny[d], let a = ISO8601DateFormatter.flex(t), let b = ISO8601DateFormatter.flex(gammel), a >= b { continue }
                ny[d] = t
            }
            naddKart = ny.filter { $0.key >= Day.add(today, -14) }
            UserDefaults.standard.set(naddKart, forKey: "dagsmalNadd")
        }
        if let ht = rows.first(where: { $0.id == "hjemme-mal" })?.tekst, let hd = ht.data(using: .utf8),
           let hm = try? JSONDecoder().decode(HjemmeMal.self, from: hd) {
            if hm != hjemmeMalCfg { hjemmeMalCfg = hm }
            UserDefaults.standard.set(hd, forKey: "hjemmeMal")
        }
        if let pt = rows.first(where: { $0.id == "dagsmal-plan" })?.tekst, let pd = pt.data(using: .utf8),
           let plan = try? JSONDecoder().decode(DagsmalPlan.self, from: pd) {
            if plan != dagsmalPlan { dagsmalPlan = plan }
            UserDefaults.standard.set(pd, forKey: "dagsmalPlan")
        }
        guard !egenConfig("gjoreliste-innstillinger"), let txt = rows.first(where: { $0.id == "gjoreliste-innstillinger" })?.tekst, let data = txt.data(using: .utf8),
              let s = try? JSONDecoder().decode(ListSettings.self, from: data) else { return }
        if s != settings { settings = s }
        UserDefaults.standard.set(data, forKey: "listSettings")
    }
    /// Endret Tor innstillingen mens den ble hentet, er svaret eldre enn endringen. Da brukes det ikke – ellers sprang
    /// bryteren tilbake, og neste endring lagret den gamle verdien (kontroll 22.12.2026).
    private func egenConfig(_ id: String) -> Bool {
        erEgenEndring(id) || ko.contains { $0.tabell == "config" && $0.radId == id }
    }
    func saveSettings(_ s: ListSettings) {
        settings = s
        guard let data = try? JSONEncoder().encode(s), let txt = String(data: data, encoding: .utf8) else { return }
        UserDefaults.standard.set(data, forKey: "listSettings")
        publishWidget()
        Task { await iKo(.oppdater("config", "gjoreliste-innstillinger", ["tekst": txt, "oppdatert": Day.nowISO()], stempel: false)) }
    }

    /// Holder rekkefølgen i 1,2 sekunder, så stokkes lista om med en animasjon.
    private func freezeOrder() {
        if frozenOrder == nil {
            frozenOrder = todoList().map(\.id) + choreList().map(\.id)
        }
        unfreezeTask?.cancel()
        unfreezeTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            if Task.isCancelled { return }
            self?.frozenOrder = nil
        }
    }
    func setImp(_ t: TaskRow, _ v: Int) async {
        guard let cur = tasks.first(where: { $0.id == t.id }), imp(cur) != v else { return }
        freezeOrder()
        var n = cur; n.imp = v
        Haptikk.valg()
        await apply(n, undoText: "Viktighet \(v).", prev: cur)
    }
    /// Prioritet fra valgknappen Dempet / Normal / Hevet (Tor 21.12.2026). «Viktig for meg» og «Kan vente» er slått
    /// sammen med den, så et gammelt stjernemerke tas bort samtidig.
    func settPrioritet(_ t: TaskRow, _ p: Prioritet) async {
        guard let cur = tasks.first(where: { $0.id == t.id }), prioritet(cur) != p || cur.star != nil else { return }
        freezeOrder()
        var n = cur; n.imp = p.rawValue; n.star = nil
        Haptikk.valg()
        await apply(n, undoText: "Prioritet: \(p.navn.lowercased()).", prev: cur)
    }
    /// Full (1), halv (0.5) eller av (0) for en del av scoren på denne oppgaven.
    func setAdjust(_ t: TaskRow, _ key: String, _ v: Double) async {
        guard let cur = tasks.first(where: { $0.id == t.id }) else { return }
        freezeOrder()
        var n = cur
        var a = cur.score_juster ?? [:]
        if v == 1 { a.removeValue(forKey: key) } else { a[key] = v }
        n.score_juster = a.isEmpty ? nil : a
        let name = ListSettings.deler.first { $0.key == key }?.name ?? key
        await apply(n, undoText: "\(name): " + (v == 1 ? "full." : v == 0 ? "av." : "halv."), prev: cur)
    }

    /// Bytter konto: tømmer den lagrede lista og henter på nytt for den nye kontoen.
    /// Endringer som ikke kom frem, kastes bare når Tor har valgt det (`forkast`); ellers byttes det ikke,
    /// og svaret er false (før forsvant de stille uten nett, gk-gjoreliste-1-01).
    @discardableResult
    func switchAccount(_ email: String, forkast: Bool = false) async -> Bool {
        // Endringer som venter på nett sendes for den gamle kontoen før lista tømmes (funksjonsgjennomgang 12.12.2026)
        await ventPaKo()
        await sendKo()
        let handleSendt = await HandleLager.felles.sendForUtlogging()
        if (!ko.isEmpty || !handleSendt) && !forkast { return false }
        API.shared.switchTo(email)
        account = API.shared.email
        loggedIn = API.shared.isLoggedIn   // sendingen over kan ha meldt den gamle kontoen som utlogget
        resetLocal()
        taFram(account)
        await load()
        return true
    }
    /// Kalles etter at en ny konto er logget inn. `forkast`: han la til en konto fra Innstillinger, og har alt valgt hva som
    /// skal skje med det som ikke er sendt. Logger en annen konto inn mens den forrige må logge inn igjen, legges
    /// lista og køen til den forrige til side, og kommer tilbake når den er inne (29.12.2026).
    func accountAdded(forkast: Bool = false) async {
        // Samme konto som før (kastet ut fordi innloggingen utløp): behold køen med endringer som venter.
        // Før ble de slettet stille her; load() sender dem først.
        let samme = account != nil && account == API.shared.email
        if !samme, !forkast, harVentende, let forrige = account {
            saveCache()
            LocalCache.leggTilSide(forrige)
            HandleLager.felles.leggTilSide(forrige)
        }
        account = API.shared.email
        loggedIn = true
        if !samme { resetLocal(); taFram(account) }
        await load()
    }
    /// Sender endringene som venter på nett, og sier om køen ble tom. Brukes av valgboksen før «Logg ut» og
    /// «Legg til konto», som begge tømmer køen (Tor 12.12.2026).
    func sendVentende() async -> Bool {
        await ventPaKo()
        await sendKo()
        let handleSendt = await HandleLager.felles.sendForUtlogging()
        return ko.isEmpty && handleSendt
    }
    /// Endringer som ikke er sendt, også i handlelista (den tømmes også ved utlogging, kontroll 22.12.2026)
    private var antallVentende: Int { ko.count + HandleLager.felles.antallVenter }
    var harVentende: Bool { antallVentende > 0 }
    /// «1 endring» / «3 endringer» – til knappene i valgboksen
    var ventendeTekst: String { antallVentende == 1 ? "1 endring" : "\(antallVentende) endringer" }
    /// Lista og køen kontoen la igjen da den måtte logge inn på nytt
    private func taFram(_ konto: String?) {
        guard let konto else { return }
        if let c = LocalCache.hentTilbake(konto) {
            tasks = c.tasks; waiting = c.waiting; wins = c.wins; meetings = c.meetings
            projects = c.projects; chores = c.chores; ko = c.ko ?? []
        }
        HandleLager.felles.taFram(konto)
    }
    private func resetLocal() {
        tasks = []; waiting = []; wins = []; meetings = []; chores = []; ko = []
        SiKladd.tom(); NyKladd.tom()
        glemServerRader()
        HandleLager.felles.tomAlt()   // handlelista hører til kontoen, som resten av lista
        LocalCache.clear()
    }

    func logout() {
        // Push-tokenet slettes først, mens innloggingen finnes, så morgenhilsen og stille push ikke når en
        // utlogget telefon (gk-gjoreliste-1-16). Høyst 3 sekunder; uten nett logges det ut likevel.
        #if os(iOS) && !FLIS
        Task { @MainActor in
            await withTaskGroup(of: Void.self) { g in
                g.addTask { await PushVarsler.shared.fjernEnhet(); await Klokke.shared.fjernNokkelPaServer() }
                g.addTask { try? await Task.sleep(for: .seconds(3)) }
                await g.next(); g.cancelAll()
            }
            self.loggUtNa()
        }
        #else
        loggUtNa()
        #endif
    }

    private func loggUtNa() {
        API.shared.signOut()
        account = API.shared.email
        if API.shared.isLoggedIn {
            resetLocal()
            Task { await load() }
            return
        }
        loggedIn = false
        tasks = []
        ko = []
        SiKladd.tom(); NyKladd.tom()   // det han hadde begynt å skrive, hører til kontoen
        glemServerRader()
        HandleLager.felles.tomAlt()   // ellers lå handlelista igjen, og køen dens ble sendt med neste konto
        personer = []
        UserDefaults.standard.removeObject(forKey: "gjorelistePersoner")
        LocalCache.clear()
        Shared.saveSnapshot(.empty)
        WidgetCenter.shared.reloadAllTimelines()
        #if os(iOS) && !FLIS
        Klokke.shared.koblFra()
        #endif
    }

    private var harPublisert = false
    /// Oppgavene slik de var sist Påminnelser ble synket etter en henting, og når
    private var sistSynket: (tasks: [TaskRow], tid: Date)?
    /// Spill-loggen for 30 dager hentes høyst hvert 5. minutt (yt-gjoreliste-1)
    private var spillHentet = Date.distantPast

    // MARK: Plakaten (Tor 24.12.2026)
    var plakat: Plakat? { loggedIn ? settings.plakat.oppe(today) : nil }
    /// Dagens plakat når den er tatt ned, så den kan settes opp igjen.
    var plakatTattNed: Plakat? { loggedIn && settings.plakat.nede == today ? settings.plakat.dagen(today) : nil }
    /// «Ring meg»-oppgavene synes gjennom plakaten.
    var plakatOppgaver: [TaskRow] { openList(ignoringTime: true).filter { $0.ring == true } }
    func settPlakat(nede: Bool) {
        var s = settings
        s.plakat.nede = nede ? today : ""
        saveSettings(s)
    }

    /// Skriver toppen av lista til widgetene.
    func publishWidget() {
        lagreAjour()
        saveCacheSnart()
        // Med oppgaver som venter på klokkeslettet sitt, så widgeten kan vise dem når tiden er inne.
        let all = openList(ignoringTime: true)
        let order = settings.tody_samlet ? ranked(all) : ranked(all.filter { !isChore($0) }) + ranked(all.filter(isChore))
        let items = order.prefix(12).map { t in
            WidgetItem(id: t.id, t: t.t, dueDate: dueOf(t), star: t.star == 1,
                       minutes: t.m ?? 0, context: t.c ?? "", pts: pts(t), kl: t.kl)
        }
        let st = todayStats()
        let dm = aktiv(.dagsmal)
        let snap = WidgetSnapshot(points: st.p, goal: goal, doneToday: st.n,
                                  urgentLeft: urgentCount(all), items: Array(items),
                                  day: today, loggedIn: true,
                                  lukket: dm ? lukket(on: today) : nil, mal: dm ? dagsmal : nil,
                                  ajour: aktiv(.ajour) ? ajourTekst() : nil,
                                  plakat: settings.plakat,
                                  spesial: plakatOppgaver.prefix(6).map { t in
                                      WidgetItem(id: t.id, t: t.t, dueDate: dueOf(t), star: false,
                                                 minutes: t.m ?? 0, context: t.c ?? "", pts: pts(t), kl: t.kl)
                                  })
        oppdaterMerke()
        // Likt det som alt ligger der (en henting uten endringer): ikke be widgetene tegne seg på nytt og ikke last opp
        // til klokka. iOS gir appen et begrenset antall widget-oppdateringer i døgnet (ytelsesgjennomgang 22.12.2026).
        // Første gang etter oppstart sendes det alltid, så klokka får bildet selv om den gikk glipp av det forrige.
        if harPublisert, let ny = try? JSONEncoder().encode(snap), ny == Shared.lagretSnapshotData() { return }
        harPublisert = true
        Shared.saveSnapshot(snap)
        WidgetCenter.shared.reloadAllTimelines()
        // Klokka (4.12.2026): samme øyeblikksbilde til Supabase og rett til klokka.
        if let d = try? JSONEncoder().encode(Shared.loadSnapshot()) {
            #if !FLIS
            API.shared.lastOppKlokke(d)   // flisa skriver aldri klokkebildet
            #endif
            #if os(iOS) && !FLIS
            Klokke.shared.send(d)
            #endif
        }
    }

    /// gjoreliste://task/<id> åpner oppgaven, gjoreliste://open bare appen.
    func handle(_ url: URL) {
        guard url.scheme == "gjoreliste" else { return }
        if url.host == "task", let id = url.pathComponents.dropFirst().first {
            openTaskId = id
        }
    }

    func scheduleSync() {
        guard syncReminders, loggedIn else { return }
        syncTask?.cancel()
        syncTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            if Task.isCancelled { return }
            guard let self else { return }
            await RemindersSync.shared.run(store: self)
        }
    }

    // MARK: Regler (samme som nettsiden)

    func isHist(_ t: TaskRow) -> Bool {
        (t.done == true || t.dropped == true) && t.d == nil && t.c == nil && t.needs_triage != true
    }
    private func meeting(_ id: String) -> Meeting? { meetings.first { $0.id == id } }
    private func meetOver(_ m: Meeting) -> Bool {
        let hm = (m.end ?? m.time ?? "23:59").split(separator: ":").compactMap { Int($0) }
        var c = Calendar.current.dateComponents([.year, .month, .day], from: Day.parse(m.d))
        c.hour = hm.first ?? 23
        c.minute = hm.count > 1 ? hm[1] : 59
        return Date() > (Calendar.current.date(from: c) ?? Date())
    }
    /// Når oppgaven tidligst skal vises i dag, hvis den har et klokkeslett som ikke er nådd ennå.
    func notBefore(_ t: TaskRow) -> Date? {
        guard let kl = t.kl, dueOf(t) == today else { return nil }
        let hm = kl.split(separator: ":").compactMap { Int($0) }
        guard hm.count == 2 else { return nil }
        let d = Calendar.current.date(bySettingHour: hm[0], minute: hm[1], second: 0, of: Date())
        return d.flatMap { $0 > Date() ? $0 : nil }
    }
    func isOpen(_ t: TaskRow) -> Bool {
        isOpenIgnoringTime(t) && notBefore(t) == nil
    }
    /// Oppgaver som er klare i dag, men venter på klokkeslettet sitt.
    func laterToday() -> [TaskRow] {
        tasks.filter { isOpenIgnoringTime($0) && notBefore($0) != nil }
            .sorted { (notBefore($0) ?? .distantFuture) < (notBefore($1) ?? .distantFuture) }
    }
    func isOpenIgnoringTime(_ t: TaskRow) -> Bool {
        if isHist(t) || t.done == true || t.dropped == true { return false }
        if let dl = t.deleg, !dl.isEmpty { return false }
        if let mt = t.mt, let m = meeting(mt), m.brief == true || !meetOver(m) { return false }
        if let a = t.after, let m = meeting(a), !meetOver(m) { return false }
        // Steg i en oppdelt oppgave: vises først når stegene før er gjort (Tor 18.12.2026)
        if let k = t.kjede_id, let n = t.steg, n > 1,
           tasks.contains(where: { $0.kjede_id == k && ($0.steg ?? 0) < n && $0.done != true && $0.dropped != true }) { return false }
        if let s = t.s, s > today { return false }
        if let z = t.snooze, z > today { return false }
        return true
    }
    func dueOf(_ t: TaskRow) -> String {
        var d: String? = (t.e != nil && t.next != nil) ? t.next : t.d
        if let z = t.snooze, d == nil || z > d! { d = z }
        return d ?? String((t.s ?? t.created_at ?? today).prefix(10))
    }
    func bucket(_ t: TaskRow) -> Int {
        let d = dueOf(t)
        if t.star == -1 { return 6 }
        if d <= today { return 0 }
        if t.star == 1 { return 1 }
        if Day.diff(d, today) <= 2 { return 2 }
        if t.i == 2 { return 3 }
        return 4
    }
    func openList(ignoringTime: Bool = false) -> [TaskRow] {
        // Bøtte og forfallsdag regnes ut én gang per oppgave, ikke i hver sammenligning (4.12.2026)
        fontenenForst(tasks.filter(ignoringTime ? isOpenIgnoringTime : isOpen)
            .map { (t: $0, b: bucket($0), d: dueOf($0)) }
            .sorted { x, y in
                if x.b != y.b { return x.b < y.b }
                if x.d != y.d { return x.d < y.d }
                let a = x.t, b = y.t
                if (a.i ?? 0) != (b.i ?? 0) { return (a.i ?? 0) > (b.i ?? 0) }
                return (a.m ?? 0) < (b.m ?? 0)
            }
            .map(\.t))
    }
    func urgentCount(_ list: [TaskRow]) -> Int { list.filter { bucket($0) == 0 }.count }
    func topCount(_ list: [TaskRow]) -> Int { min(list.count, max(5, min(urgentCount(list), 7))) }
    func topList() -> [TaskRow] { let l = openList(); return Array(l.prefix(topCount(l))) }

    func pts(_ t: TaskRow) -> Int {
        if isHist(t) { return 10 }
        // Dagen poengene regnes for: avkryssingsdagen for det som er gjort, ellers i dag
        let dag = t.done == true ? (lokalDag(t.done_at) ?? today) : today
        if dag < Self.nyePoengFra {
            let base = [0: 10, 1: 20, 2: 30][t.i ?? 0] ?? 10
            return base + min(30, Int((Double(t.m ?? 0) / 3).rounded()))
        }
        return poengDeler(t, dag: dag).reduce(0) { $0 + $1.poeng }
    }
    /// Nye poeng (Tor 18.12.2026): poengene en oppgave gir = halve scoren (prioritet, frist, hast) + 1 poeng annenhver dag
    /// den har ligget, uten tak. Hast regnes som den høyeste den har hatt, så poengene synker aldri mens den ligger.
    /// Husarbeid: like mye som en vanlig oppgave. Eldre dager regnes som før, så historikken står.
    static let nyePoengFra = "2026-12-18"
    struct PoengDel: Identifiable { let key: String; let tittel: String; let poeng: Int; var id: String { key } }
    func poengDeler(_ t: TaskRow, dag: String? = nil) -> [PoengDel] {
        let d = dag ?? today
        if isChore(t) {
            return [PoengDel(key: "hjemme", tittel: "Husarbeid", poeng: 15 + min(10, Int((Double(t.m ?? 0) / 3).rounded())))]
        }
        var deler: [PoengDel] = []
        for p in scoreParts(t, dag: d) where p.key != "venting" {
            var v = Double(p.points)
            if p.key == "hast", let hm = t.hast_maks, hm > (t.hast ?? 0) {
                v = (Double(min(20, hm)) * p.weight * p.adjust).rounded()
            }
            let tittel = p.key == "viktighet" ? p.title : (p.key == "hast" ? "Claudes vurdering" : p.title)
            deler.append(PoengDel(key: p.key, tittel: tittel, poeng: Int((v / 2).rounded())))
        }
        let start = String((t.created_at ?? d).prefix(10))
        let dager = max(0, Day.diff(d, start))
        if dager >= 2 { deler.append(PoengDel(key: "ligget", tittel: "Ligget \(dager) dager", poeng: dager / 2)) }
        return deler
    }
    func todayStats() -> (n: Int, p: Int) { stats(on: today) }

    /// Antall gjort og poeng en gitt dag (yyyy-MM-dd).
    func stats(on day: String) -> (n: Int, p: Int) {
        var n = 0, p = 0
        // done_at står i UTC, dagen er lokal: det som gjøres rett etter midnatt skal telle på den nye dagen
        // (funksjonsgjennomgang 12.12.2026). Bare tidspunkt rundt dagen tolkes, så tellingen er like rask som før.
        let naboer = [day, Day.add(day, -1), Day.add(day, 1)]
        for t in tasks {
            let log = t.log ?? []
            var k = log.filter { $0 == day }.count
            if t.done == true, let da = t.done_at, naboer.contains(where: { da.hasPrefix($0) }),
               lokalDag(da) == day, !log.contains(day) { k += 1 }
            if k > 0 { n += k; p += k * pts(t) }
        }
        for w in waiting { let k = (w.log ?? []).filter { $0 == day }.count; n += k; p += k * 10 }
        for w in wins where w.d == day { if !Self.bareBonus(w.id) { n += 1 }; p += w.pts ?? 15 }
        return (n, p)
    }

    /// «Andre ting» gjort en dag: alt fra de andre appene (svar i Brev, arkiverte e-poster, føringer i Regnskap,
    /// vedlegg fra Fiken) som ikke er gjøremål. Telles ved siden av, aldri som oppgaver i lista (Tor 16.12.2026).
    /// antall = hvor mange ting («Arkiverte 41 e-poster» teller 41), rader = hvor mange av dem stats(on:) alt teller som gjort.
    func andreTing(on day: String) -> (antall: Int, rader: Int) {
        var antall = 0, rader = 0
        for w in wins where w.d == day {
            if w.id.hasPrefix("spill-") || w.id.hasPrefix("utsatt-") || w.id.hasPrefix("chore-") || w.id.hasPrefix("brev-tom-") || w.id.hasPrefix("hjemme-") { continue }
            var k = 1
            if w.id.hasPrefix("brev-arkiv-") || w.id.hasPrefix("teller-"),
               let r = (w.t ?? "").range(of: "[0-9]+", options: .regularExpression), let tall = Int((w.t ?? "")[r]) { k = max(1, tall) }
            antall += k
            if !Self.bareBonus(w.id) { rader += 1 }
        }
        return (antall, rader)
    }

    /// «40 gjøremål gjort og 49 andre ting» (Tor 16.12.2026, erstatter dager på rad og ukerekord i den grønne boksen)
    func gjortLinje(_ st: (n: Int, p: Int), on day: String) -> String {
        let a = andreTing(on: day)
        let g = max(0, st.n - a.rader)
        return a.antall > 0 ? "\(g) gjøremål gjort og \(a.antall) andre ting" : "\(g) gjøremål gjort"
    }

    /// Dager på rad med noe gjort. Teller i dag med når noe er gjort i dag, ellers fra i går (så rekken ikke «brytes» om morgenen).
    func streak() -> Int {
        let dag = today
        if let m = rekkeMinne, m.dag == dag, let s = m.streak { return s }
        var d = stats(on: dag).n > 0 ? dag : Day.add(dag, -1)
        var k = 0
        while k < 365, stats(on: d).n > 0 { k += 1; d = Day.add(d, -1) }
        rekkeMinne = (dag, k, rekkeMinne?.dag == dag ? rekkeMinne?.best : nil)
        return k
    }

    /// Beste dag de siste sju dagene før i dag (poeng).
    func weekBest() -> Int {
        let dag = today
        if let m = rekkeMinne, m.dag == dag, let b = m.best { return b }
        let b = (1...7).map { stats(on: Day.add(dag, -$0)).p }.max() ?? 0
        rekkeMinne = (dag, rekkeMinne?.dag == dag ? rekkeMinne?.streak : nil, b)
        return b
    }

    // MARK: Handlinger

    func stateFields(_ t: TaskRow) -> [String: Any] {
        ["done": t.done ?? false, "done_at": nn(t.done_at), "dropped": t.dropped ?? false,
         "snooze": nn(t.snooze), "star": nn(t.star), "log": t.log ?? [], "next": nn(t.next), "kl": nn(t.kl),
         "imp": nn(t.imp), "score_juster": nn(t.score_juster), "p": nn(t.p),
         "t": t.t, "w": nn(t.w), "sorteres": t.sorteres ?? false,
         "vedlegg": nn(t.vedlegg.map { $0.map(\.json) }),
         "deleg": nn(t.deleg), "deleg_at": nn(t.deleg_at), "deleg_purr": nn(t.deleg_purr),
         "stryk_grunn": nn(t.stryk_grunn), "lang_bort": nn(t.lang_bort), "lang_til": nn(t.lang_til)]
    }
    /// Legger ved et bilde eller en PDF (Tor 12.12.2026): filen lastes opp først, så kommer den i oppgaven.
    /// Kaster feilen, så visningen kan si fra.
    func leggVed(_ t: TaskRow, data: Data, navn: String, pdf: Bool) async throws {
        let sti = "\(t.id)/\(UUID().uuidString.lowercased()).\(pdf ? "pdf" : "jpg")"
        try await API.shared.lastOpp("gjoreliste", sti: sti, data: data, type: pdf ? "application/pdf" : "image/jpeg")
        guard let cur = tasks.first(where: { $0.id == t.id }) else { return }
        var n = cur
        n.vedlegg = (cur.vedlegg ?? []) + [Vedlegg(n: navn, sti: sti, type: pdf ? "pdf" : "bilde")]
        await apply(n, undoText: "Lagt ved.", prev: cur)
    }
    /// Tar et vedlegg bort fra oppgaven (filen blir liggende i bøtta, så «Angre» får det tilbake).
    func fjernVedlegg(_ t: TaskRow, _ v: Vedlegg) async {
        guard let cur = tasks.first(where: { $0.id == t.id }) else { return }
        var n = cur
        let rest = (cur.vedlegg ?? []).filter { $0.sti != v.sti }
        n.vedlegg = rest.isEmpty ? nil : rest
        await apply(n, undoText: "Vedlegget er fjernet.", prev: cur)
    }
    /// Endrer teksten på en oppgave: tittel og notat (2.12.2026, likt på nettsiden). Kan angres.
    /// Bare feltet som er endret, byttes: skjermene sender inn oppgavens egen tekst for det Tor ikke har rørt.
    /// `angre: false` når teksten lagres idet arket lukkes av en annen handling (Gjort, Stryk) – ellers byttet
    /// «Teksten er endret» ut angre-boblen for selve handlingen.
    /// «Ring meg når jeg drar hjemmefra» (Tor 23.12.2026). Samtalen kommer på iPhonen.
    func settRing(_ taskId: String, _ paa: Bool) async {
        guard let idx = tasks.firstIndex(where: { $0.id == taskId }), (tasks[idx].ring ?? false) != paa else { return }
        tasks[idx].ring = paa
        await iKo(.oppdater("tasks", taskId, ["ring": paa]))
    }

    func endreTekst(_ t: TaskRow, tittel: String, notat: String, angre: Bool = true) async {
        guard let cur = tasks.first(where: { $0.id == t.id }) else { return }
        let ny = tittel.trimmingCharacters(in: .whitespacesAndNewlines)
        let w = notat.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !ny.isEmpty, ny != cur.t || w != (cur.w ?? "") else { return }
        var n = cur; n.t = ny; n.w = w.isEmpty ? nil : w
        await apply(n, undoText: angre ? "Teksten er endret." : nil, prev: cur)
    }
    /// Som `endreTekst`, men ferdig når den svarer: teksten står i lista, endringen ligger i køen, og køen er skrevet til disk.
    /// Brukes når Mac-appen avsluttes (⌘Q) mens Tor skriver i tittelen eller notatet: en `Task` rekker aldri å kjøre da,
    /// så det han skrev ble borte (kontroll 26.12.2026, tekst-1; samme mønster som Budsjett, ff-budsjett-1).
    /// Endringen sendes ved neste start, som alt annet i køen. Ingen angre-boble – appen lukkes.
    func endreTekstStraks(_ t: TaskRow, tittel: String, notat: String) {
        guard let idx = tasks.firstIndex(where: { $0.id == t.id }) else { return }
        let cur = tasks[idx]
        let ny = tittel.trimmingCharacters(in: .whitespacesAndNewlines)
        let w = notat.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !ny.isEmpty, ny != cur.t || w != (cur.w ?? "") else { return }
        var n = cur; n.t = ny; n.w = w.isEmpty ? nil : w
        tasks[idx] = n
        let nyeFelt = stateFields(n), gamle = stateFields(cur)
        let endret = nyeFelt.filter { k, v in !Self.lik(v, gamle[k]) }
        if !endret.isEmpty {
            egneEndringer[n.id] = Date()
            Lagringsko.leggTil(.oppdater("tasks", n.id, endret), i: &ko, sender: sender)
        }
        skrivForAvslutning()
    }
    /// Appen avsluttes: lista og køen skrives til disk, og vi venter til det er gjort. Ellers skrives kopien i bakgrunnen,
    /// og det aller siste Tor gjorde før ⌘Q kunne mangle i køen neste gang (kontroll 26.12.2026, tekst-1).
    func skrivForAvslutning() { saveCache(); LocalCache.flush() }
    /// Søk i alle oppgavene (tittel og notat): åpne først, så gjort og stroket (2.12.2026, likt på nettsiden)
    func sok(_ q: String) -> [TaskRow] {
        let q = q.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return [] }
        return tasks.filter { ($0.t + " " + ($0.w ?? "")).localizedCaseInsensitiveContains(q) }
            .sorted {
                let a = ($0.done ?? false) || ($0.dropped ?? false), b = ($1.done ?? false) || ($1.dropped ?? false)
                return a != b ? !a : ($0.created_at ?? "") > ($1.created_at ?? "")
            }
            .prefix(60).map { $0 }
    }
    /// Flytter oppgaven til et annet prosjekt (dra og slipp på den indre skjermen).
    func setProject(_ t: TaskRow, _ k: String) async {
        guard let cur = tasks.first(where: { $0.id == t.id }), cur.p != k else { return }
        var n = cur; n.p = k
        await apply(n, undoText: "Flyttet til \(projects[k] ?? k).", prev: cur)
    }
    /// Henter en utsatt oppgave tilbake til lista nå.
    func bringBack(_ t: TaskRow) async {
        guard let cur = tasks.first(where: { $0.id == t.id }), cur.snooze != nil else { return }
        var n = cur; n.snooze = nil
        // Lagt bort lenge og hentet tidlig: teller som ny i dag (Tor 15.12.2026)
        if erLangtBort(cur) { n.lang_til = today }
        await apply(n, undoText: "Tilbake i lista.", prev: cur)
    }
    /// «Sett tilbake» (Tor 12.12.2026, skisse 5): en gjort eller stroket oppgave blir åpen igjen. Poengene og rekken
    /// regnes ut fra oppgavene, så de går tilbake av seg selv. Gjentakende oppgaver blir aldri «gjort» (de får ny dato).
    func settTilbake(_ t: TaskRow) async {
        guard let cur = tasks.first(where: { $0.id == t.id }), cur.e == nil,
              cur.done == true || cur.dropped == true else { return }
        var n = cur; n.done = false; n.dropped = false; n.done_at = nil
        Haptikk.valg()
        await apply(n, undoText: "Tilbake i lista.", prev: cur)
    }
    func apply(_ n: TaskRow, undoText: String?, prev: TaskRow) async {
        guard let idx = tasks.firstIndex(where: { $0.id == n.id }) else { return }
        let for_ = tasks[idx]
        tasks[idx] = n
        if let undoText { showUndo(undoText, prev) }
        // Bare feltene som faktisk er endret sendes, så endringer Claude har gjort i andre felt ikke overskrives.
        let ny = stateFields(n), gammel = stateFields(for_)
        let endret = ny.filter { k, v in !Self.lik(v, gammel[k]) }
        if !endret.isEmpty { await iKo(.oppdater("tasks", n.id, endret)) }
        publishWidget()
        scheduleSync()
    }
    /// Angre-boblen nederst. Den står i tre sekunder, som i e-postappene.
    func showUndo(_ text: String, _ prev: TaskRow?, choreId: String? = nil,
                          action: (@MainActor () async -> Void)? = nil) {
        let item = UndoItem(text: text, prev: prev, choreId: choreId, action: action)
        undoItem = item
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            if self?.undoItem?.id == item.id { self?.undoItem = nil }
        }
    }

    /// Setter eller fjerner klokkeslettet oppgaven tidligst skal vises.
    func setTime(_ t: TaskRow, _ kl: String?) async {
        guard let cur = tasks.first(where: { $0.id == t.id }) else { return }
        var n = cur
        n.kl = kl
        await apply(n, undoText: kl.map { "Vises fra kl. \($0)." } ?? "Klokkeslettet er fjernet.", prev: cur)
    }

    /// Gjentakelse satt i appen selv (forslag 20.12.2026): antall dager mellom hver gang, eller nil for aldri.
    /// Bruker det samme feltet (`e`) som gjentakende oppgaver fra Påminnelser, så «Gjort» flytter den frem som før.
    func setRepeat(_ t: TaskRow, _ dager: Int?) async {
        guard let cur = tasks.first(where: { $0.id == t.id }) else { return }
        var n = cur
        n.e = dager
        await apply(n, undoText: dager.map { "Gjentas \(Gjentas.navn($0).lowercased())." } ?? "Gjentas ikke lenger.", prev: cur)
    }

    /// Kalles hvert minutt, så oppgaver dukker opp når klokkeslettet deres er nådd.
    /// Hvert 30. sekund: tegner lista på nytt bare når noe faktisk har endret seg (et klokkeslett er nådd, et møte
    /// er over eller dagen er ny). Før ble hele hovedlista regnet ut og tegnet på nytt hvert 30. sekund (gk-gjoreliste-1-07).
    func tick() {
        let sig = "\(today)|" + tasks.lazy.filter { self.isOpen($0) }.map(\.id).joined(separator: ",")
        guard sig != tickSignatur else { return }
        tickSignatur = sig
        now = Date()
    }

    /// Oppgaver som nettopp er krysset av: sperre mot dobbeltklikk (nettsiden har samme sperre, LUKKER).
    /// Uten den ga to trykk på «Gjort» på en gjentakende oppgave to avkryssinger og doble poeng.
    private var lukker: Set<String> = []

    /// `nar`: når avkryssingen ble gjort, hvis det var tidligere (fra widgeten). Da føres den på den dagen.
    /// `historikk`: false når den som kaller selv fører avkryssingen i Historikk («Claude foreslår»).
    func complete(_ t: TaskRow, fromReminders: Bool = false, nar: Date? = nil, historikk: Bool = true) async {
        guard !lukker.contains(t.id) else { return }
        lukker.insert(t.id)
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            self?.lukker.remove(t.id)
        }
        if !fromReminders { lastAction = Date() } else { fraPaaminnelser.insert(t.id) }
        if let sid = Chains.stepId(fromTask: t.id) { await logStep(sid, oppgave: t.id); return }
        guard let cur = tasks.first(where: { $0.id == t.id }) else { return }
        if cur.done == true || cur.dropped == true { return }   // alt lukket (meny/dra på en rad i «Lagt bort»)
        let ringFor = hjemmeStatus()
        var n = cur
        let tid = nar.flatMap { $0 < Date() ? $0 : nil }
        let dag = tid.map { Day.iso($0) } ?? today
        if let e = n.e {
            let nx = Day.add(dag, e)
            n.next = nx; n.snooze = nx; n.log = (n.log ?? []) + [dag]
        } else {
            n.done = true; n.done_at = tid.map { ISO8601DateFormatter().string(from: $0) } ?? Day.nowISO()
        }
        if !fromReminders { Haptikk.suksess() }
        let left = openList().filter { $0.id != t.id && bucket($0) == 0 }.count
        let msg = (left == 0 && bucket(cur) == 0) ? "Alt som hastet i dag er gjort." : (praise.randomElement() ?? "Bra.")
        var spill: (bonus: Int, tekst: String?, winId: String?) = (0, nil, nil)
        if !fromReminders { spill = await spillVedLukk(cur, gjort: true) }
        let kombo = fromReminders ? nil : lukketTider.last
        let tekst = spill.tekst.map { "\($0)! +\(pts(cur)) poeng" } ?? "\(msg) +\(pts(cur)) poeng"
        await apply(n, undoText: fromReminders ? nil : tekst, prev: cur)
        if let w = spill.winId, undoItem != nil { undoItem?.bonusWin = w }
        if undoItem != nil { undoItem?.kombo = kombo }
        // Husarbeid som gjentas, blir aldri «gjort», så avkryssingen føres i Historikk med oppgaven slik den var (Tor 28.12.2026)
        if historikk, cur.e != nil, isChore(cur) || Self.fonteneOppgaver.contains(cur.id) {
            let h = await loggHendelse(Self.todyTittel(cur.t).0, symbol: Self.husarbeidSymbol, taskId: cur.id,
                                       angre: HendelseAngre(forrige: cur, ny_id: nil), tid: tid)
            if !fromReminders, undoItem?.prev?.id == cur.id { undoItem?.hendelse = h }
        }
        // Dette krysset fylte Hjemme-ringen: «Dagens hjemmeting» blir stående litt, så lista ikke forsvinner
        // idet du krysser av (Tor 27.12.2026)
        if !fromReminders, ringFor.gjort < ringFor.mal, hjemmeStatus().gjort >= ringFor.mal { holdHjemmeting() }
    }
    func snooze(_ t: TaskRow, to: String) async {
        guard let cur = tasks.first(where: { $0.id == t.id }) else { return }
        var n = cur; n.snooze = to; n.sorteres = false   // lagt bort = sortert, som i «Ikke nå»-menyen
        await apply(n, undoText: "Lagt bort.", prev: cur)
        if let w = await utsattPoeng(cur, til: to), undoItem != nil { undoItem?.bonusWin = w }
    }
    /// «Ikke nå» (Tor 12.12.2026): legger oppgaven bort, og appen henter den tilbake selv (se `ikkeNaaDato`).
    func ikkeNaa(_ t: TaskRow) async {
        guard let cur = tasks.first(where: { $0.id == t.id }) else { return }
        // Lagt bort = sortert, som i «Ikke nå»-menyen: før kom den igjen som kort i sorteringsrunden (kontroll 22.12.2026)
        var n = cur; n.snooze = ikkeNaaDato(); n.sorteres = false
        // Boblen sier valget (sveip, dra og varselknappen gir «Noen dager»), som menyen gjør (fe-gjoreliste-07)
        await apply(n, undoText: "Lagt bort: noen dager.", prev: cur)
        if let w = await utsattPoeng(cur, til: n.snooze ?? today), undoItem != nil { undoItem?.bonusWin = w }
    }
    /// Lagt bort til en bestemt dag (svar i «Ring meg»-samtalen: «i morgen», «på lørdag»). Samme som å legge den bort i
    /// appen: poeng og dagsmål når den legges bort minst to dager. Før var dette en kopi uten poengene (kontroll 26.12.2026).
    func utsett(_ t: TaskRow, til: String) async { await snooze(t, to: til) }
    /// Lagt bort i noen uker eller på ubestemt tid (Tor 15.12.2026, skisse B): Tors måte å sortere på. Teller som unna i
    /// ajour-datoen den dagen og som ny den dagen den kommer tilbake. Holdes utenfor åpne oppgaver mens den er borte.
    static let ubestemt = "9999-12-31"
    func erLangtBort(_ t: TaskRow) -> Bool {
        guard t.lang_bort != nil, let til = t.lang_til, t.done != true, t.dropped != true else { return false }
        return t.snooze == til && til > today
    }
    func leggBortLenge(_ t: TaskRow, ubestemt: Bool) async {
        guard let cur = tasks.first(where: { $0.id == t.id }) else { return }
        let til = ubestemt ? Self.ubestemt : Day.add(today, 28)
        var n = cur; n.snooze = til; n.lang_bort = today; n.lang_til = til; n.sorteres = false
        lastAction = Date()
        Haptikk.valg()
        await apply(n, undoText: ubestemt ? "Lagt bort på ubestemt tid." : "Lagt bort i fire uker.", prev: cur)
        if let w = await utsattPoeng(cur, til: til), undoItem != nil { undoItem?.bonusWin = w }
    }
    /// «Ikke nå»-menyen (Tor 21.12.2026: «det er litt stressende at jeg ikke vet hvor lenge den blir lagt bort»):
    /// vage valg der appen finner dagen selv. Angre-boblen sier valget, ikke datoen.
    struct IkkeNaaValg: Identifiable { let id: String; let navn: String; let symbol: String; let til: String; let claude: Bool }
    func ikkeNaaValg(_ t: TaskRow) -> [IkkeNaaValg] {
        var v: [IkkeNaaValg] = []
        if let f = t.ikke_naa_forslag, let til = f.til, til > today, let navn = f.tekst, !navn.isEmpty {
            v.append(IkkeNaaValg(id: "claude", navn: navn, symbol: "sparkles", til: til, claude: true))
        }
        v.append(IkkeNaaValg(id: "dager", navn: "Noen dager", symbol: "sun.max", til: ikkeNaaDato(), claude: false))
        v.append(IkkeNaaValg(id: "uke", navn: "En ukes tid", symbol: "calendar", til: Day.add(today, 7), claude: false))
        if let s = sesongValg(), s.1 > Day.add(today, 7) {
            v.append(IkkeNaaValg(id: "sesong", navn: s.0, symbol: "sparkle", til: s.1, claude: false))
        }
        return v
    }
    /// «Etter jul», «Etter nyttår», «Etter påske» eller «Etter ferien» når det passer med årstida.
    func sesongValg() -> (String, String)? {
        let d = Day.parse(today), c = Calendar.current
        let ar = c.component(.year, from: d), mnd = c.component(.month, from: d), dag = c.component(.day, from: d)
        func iso(_ y: Int, _ m: Int, _ dd: Int) -> String { String(format: "%04d-%02d-%02d", y, m, dd) }
        if mnd == 12 && dag <= 23 { return ("Etter jul", iso(ar, 12, 27)) }
        if mnd == 12 { return ("Etter nyttår", iso(ar + 1, 1, 4)) }
        if mnd == 1 && dag <= 2 { return ("Etter nyttår", iso(ar, 1, 4)) }
        // Påskedag (gaussisk formel) – «Etter påske» de tre siste ukene før
        let a = ar % 19, b = ar / 100, cc = ar % 100, dd = b / 4, e = b % 4, f = (b + 8) / 25, g = (b - f + 1) / 3
        let h = (19 * a + b - dd - g + 15) % 30, i = cc / 4, k = cc % 4, l = (32 + 2 * e + 2 * i - h - k) % 7
        let m = (a + 11 * h + 22 * l) / 451, pm = (h + l - 7 * m + 114) / 31, pd = ((h + l - 7 * m + 114) % 31) + 1
        let paske = iso(ar, pm, pd)
        if today < paske && today >= Day.add(paske, -21) { return ("Etter påske", Day.add(paske, 2)) }
        if mnd == 6 || (mnd == 7 && dag <= 10) { return ("Etter ferien", iso(ar, 8, 11)) }
        return nil
    }
    func leggBort(_ t: TaskRow, _ valg: IkkeNaaValg) async {
        guard let cur = tasks.first(where: { $0.id == t.id }) else { return }
        var n = cur; n.snooze = valg.til; n.sorteres = false
        lastAction = Date()
        Haptikk.valg()
        await apply(n, undoText: "Lagt bort: \(valg.navn.prefix(1).lowercased() + valg.navn.dropFirst()).", prev: cur)
        if let w = await utsattPoeng(cur, til: valg.til), undoItem != nil { undoItem?.bonusWin = w }
    }

    /// «Stryk fordi» (Tor 15.12.2026): grunnen lagres, så Claude lærer. «Ikke lag flere sånne» tolkes snevert av Claude
    /// og havner i «Det Claude har lært» i Innstillinger.
    func drop(_ t: TaskRow, grunn: String? = nil) async {
        if let sid = Chains.stepId(fromTask: t.id) { await logStep(sid, kind: "na", oppgave: t.id); return }
        guard let cur = tasks.first(where: { $0.id == t.id }) else { return }
        var n = cur; n.dropped = true; n.done_at = Day.nowISO(); n.sorteres = false; n.stryk_grunn = grunn
        lastAction = Date()
        let spill = await spillVedLukk(cur, gjort: false)
        let kombo = lukketTider.last
        let grunnTekst = grunn == "ikke_flere" ? " Lager ikke flere sånne." : ""
        await apply(n, undoText: (spill.tekst.map { "Strøket. \($0)!" } ?? "Strøket.") + grunnTekst, prev: cur)
        if let w = spill.winId, undoItem != nil { undoItem?.bonusWin = w }
        if undoItem != nil { undoItem?.kombo = kombo }
    }
    /// Glemmer en regel i «Det Claude har lært», med angre i boblen.
    func glemLaert(_ l: Laert) async {
        let for_ = laert
        laert.removeAll { $0.id == l.id }
        await lagreLaert()
        showUndo("Glemt.", nil, action: { [weak self] in self?.laert = for_; await self?.lagreLaert() })
    }
    private func lagreLaert() async {
        guard let d = try? JSONEncoder().encode(laert), let txt = String(data: d, encoding: .utf8) else { return }
        await iKo(.oppdater("config", "gjoreliste-laert", ["tekst": txt, "oppdatert": Day.nowISO()], stempel: false))
    }
    func star(_ t: TaskRow, _ v: Int) async {
        guard let cur = tasks.first(where: { $0.id == t.id }) else { return }
        var n = cur; n.star = (cur.star == v) ? nil : v
        let text = n.star == 1 ? "Merket som viktig." : (n.star == -1 ? "Merket som kan vente." : "Merkingen er fjernet.")
        await apply(n, undoText: text, prev: cur)
    }
    func undo(_ item: UndoItem) async {
        undoItem = nil
        Haptikk.valg()
        if let k = item.kombo, let i = lukketTider.lastIndex(of: k) { lukketTider.remove(at: i) }
        if let w = item.bonusWin {
            wins.removeAll { $0.id == w }
            await iKo(.slett("wins", w))
        }
        if let h = item.hendelse {
            hendelser.removeAll { $0.id == h }
            await iKo(.slett("gjoreliste_hendelser", h))
        }
        if let a = item.action { await a(); return }
        if let cid = item.choreId { await removeChore(cid); return }
        if let prev = item.prev { await apply(prev, undoText: nil, prev: prev) }
    }

    // MARK: Hurtigknapper

    func choreCount(_ chore: String) -> Int { chores.filter { $0.chore == chore }.count }
    func choreToday(_ chore: String) -> Int { chores.filter { $0.chore == chore && $0.log_day == today }.count }

    func logChore(_ chore: String) async {
        lastAction = Date()
        let id = UUID().uuidString.lowercased()
        let taskId = Self.choreTask[chore]
        chores.insert(ChoreEntry(id: id, chore: chore, at: Day.nowISO(), task_id: taskId, log_day: today), at: 0)
        Haptikk.suksess()
        await iKo(.settInn("chore_log", id, ["id": id, "chore": chore, "task_id": nn(taskId), "log_day": today]))
        merkEgneHusarbeid(id)
        let text = Self.choreInfo[chore]?.done ?? "Registrert."
        if let tid = taskId, let t = tasks.first(where: { $0.id == tid }) {
            var n = t
            if let e = n.e { let nx = Day.add(today, e); n.next = nx; n.snooze = nx }
            n.log = (n.log ?? []) + [today]
            await apply(n, undoText: nil, prev: t)
            showUndo("\(text) +\(pts(t)) poeng", nil, choreId: id)
        } else {
            // Databasen gjør trykket om til et husarbeid til 18 poeng (wins-raden «chore-<id>»), like mye som i Tody (Tor 18.12.2026).
            wins.append(Win(id: "chore-" + id, d: today, pts: 18, at: Day.nowISO()))
            publishWidget()
            showUndo("\(text) +18 poeng", nil, choreId: id)
        }
    }

    /// Databasen gjør et husarbeid-trykk om til poengraden «chore-<id>», som appen alt har lagt inn selv.
    /// Signalet for den er svar på Tors eget trykk og skal ikke gi full henting av lista (fe-gjoreliste-10).
    /// Hjemme-bonusen («hjemme-<dag>») lager databasen alene, så den hentes som før.
    func merkEgneHusarbeid(_ id: String) {
        egneEndringer["chore-" + id] = Date()
    }

    /// Fjerner et feiltrykk: sletter raden og tar bort dagen fra Tody-oppgavens logg.
    /// `entry` gis når raden alt er tatt ut av `chores` (sveip-slett i lista må fjerne raden med en gang).
    func removeChore(_ id: String, entry gitt: ChoreEntry? = nil) async {
        guard let entry = gitt ?? chores.first(where: { $0.id == id }) else { return }
        chores.removeAll { $0.id == id }
        await iKo(.slett("chore_log", id))
        wins.removeAll { $0.id == "chore-" + id }
        if let run = entry.run, entry.kind != "bonus" {
            // Kjeden er ikke lenger fullført: fjern bonusen og legg tilbake påminnelsen om neste steg
            for b in chores where b.run == run && b.kind == "bonus" {
                chores.removeAll { $0.id == b.id }
                wins.removeAll { $0.id == "chore-" + b.id }
                await iKo(.slett("chore_log", b.id))
            }
            if let c = Chains.chain(of: entry.chore) {
                if chores.contains(where: { $0.run == run }) {
                    // Bare når runden er i gang eller trykket er nytt (Angre). Et gammelt feiltrykk fjernet i Historikk la ellers
                    // resten av den gamle runden inn som oppgaver med varsel (kontroll 22.12.2026).
                    let nytt = Self.isoDate(entry.at).map { Date().timeIntervalSince($0) < 18 * 3600 } ?? false
                    if nytt || apneRunder(c).contains(run) { await scheduleFollowUp(c, run: run) }
                }
                else { await clearFollowUps(run: run) }
            }
        }
        guard let tid = entry.task_id, let t = tasks.first(where: { $0.id == tid }) else { publishWidget(); return }
        var n = t
        var log = n.log ?? []
        if let i = log.lastIndex(of: entry.log_day) { log.remove(at: i) }
        n.log = log
        if let e = n.e {
            let next = log.max().map { Day.add($0, e) } ?? today
            n.next = next
            n.snooze = next > today ? next : nil
        } else if n.done == true, lokalDag(n.done_at) == entry.log_day {
            n.done = false; n.done_at = nil
        }
        await apply(n, undoText: nil, prev: t)
    }

    /// Legger til og huker av med en gang (noe du allerede har gjort).
    func addDone(_ text: String) async {
        // Står oppgaven alt åpen med samme tekst, er det den som er gjort. Databasen avviser en ny rad med samme tekst,
        // så avkryssingen og poengene ble borte og den gamle sto igjen (kontroll 22.12.2026).
        let navn = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let t = tasks.first(where: { $0.done != true && $0.dropped != true && $0.t.trimmingCharacters(in: .whitespaces).lowercased() == navn }) {
            await complete(t)
            return
        }
        guard let id = await add(text, undo: false), let t = tasks.first(where: { $0.id == id }) else { return }
        await complete(t)
        // Angre fjerner også bonusen og kombo-tellingen fra avkryssingen (feiljakt 2026-12-12-gk-gjore-12)
        if let u = undoItem {
            showUndo(u.text, nil) { [weak self] in await self?.removeTask(id) }
            undoItem?.bonusWin = u.bonusWin
            undoItem?.kombo = u.kombo
        }
    }

    /// Fjerner en oppgave helt (brukes når du angrer en ny oppgave).
    func removeTask(_ id: String) async {
        tasks.removeAll { $0.id == id }
        await iKo(.slett("tasks", id))
        publishWidget()
    }

    @discardableResult
    func add(_ text: String, undo: Bool = true) async -> String? {
        let id = "i" + String(Int(Date().timeIntervalSince1970 * 1000), radix: 36)
        let row: [String: Any] = ["id": id, "t": text, "p": "inn", "i": 1, "m": 0, "needs_triage": true, "origin": "ios"]
        // Vises med en gang og lagres på telefonen; sendes når det er nett
        tasks.append(TaskRow(id: id, t: text, p: "inn", i: 1, done: false, dropped: false, log: [],
                             needs_triage: true, created_at: Day.nowISO()))
        await iKo(.settInn("tasks", id, row))
        publishWidget()
        scheduleSync()
        if undo { showUndo("Lagt til.", nil) { [weak self] in await self?.removeTask(id) } }
        return id
    }

    /// Oppgaver fra «Del til Gjøreliste» (skisse 8, Tor 12.12.2026): del-utvidelsen la dem i app-gruppa,
    /// her blir de vanlige oppgaver gjennom køen. Lenken blir første kilde under «Hvor kommer dette fra».
    func hentDelte() async {
        // Leses uten å tømmes; fjernes først når de ligger i appens kø (gk-gjoreliste-1-17)
        let delte = Shared.delte()
        guard !delte.isEmpty else { return }
        defer { Shared.fjernDelte(Set(delte.map(\.id))) }
        for d in delte where !tasks.contains(where: { $0.id == d.id }) {
            var row: [String: Any] = ["id": d.id, "t": d.t, "p": "inn", "i": 1, "m": 0, "needs_triage": true, "origin": "ios"]
            var src: [Src]? = nil
            if let u = d.url {
                src = [Src(k: "delt", at: d.at, t: d.domene, url: u)]
                var kilde: [String: Any] = ["k": "delt", "url": u]
                if let at = d.at { kilde["at"] = at }
                if let dom = d.domene { kilde["t"] = dom }
                row["src"] = [kilde]
            }
            if let n = d.notat { row["w"] = n }
            tasks.append(TaskRow(id: d.id, t: d.t, w: d.notat, p: "inn", i: 1, src: src, done: false, dropped: false,
                                 log: [], needs_triage: true, created_at: Day.nowISO()))
            await iKo(.settInn("tasks", d.id, row))
        }
        publishWidget()
        scheduleSync()
    }

    /// En påminnelse som er laget direkte i Påminnelser-appen blir en ny oppgave Claude sorterer.
    /// Sier teksten at noe allerede er gjort? «Minn meg på at jeg har kjøpt tannbørste» → «Kjøpt tannbørste».
    /// «Minn meg på å kjøpe tannbørste» → nil (en vanlig oppgave). Tor 1.12.2026.
    static func alleredeGjort(_ title: String) -> String? {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = t.lowercased()
        // «Gjort: …» / «Ferdig med …»
        for p in ["gjort:", "gjort -", "ferdig:", "ferdig med "] where lower.hasPrefix(p) {
            let rest = t.dropFirst(p.count).trimmingCharacters(in: .whitespaces)
            return rest.isEmpty ? nil : Self.storForbokstav(rest)
        }
        // «(at) (jeg) har/hadde (nettopp/allerede/endelig) <perfektum partisipp> …»
        let pattern = #"^(?:at\s+)?(?:jeg\s+)?(?:har|hadde)\s+(?:nettopp\s+|allerede\s+|endelig\s+|nå\s+)?(\p{L}+)(.*)$"#
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let m = re.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)),
              let r1 = Range(m.range(at: 1), in: t), let r2 = Range(m.range(at: 2), in: t) else {
            // Siri kan korte ned til bare «Kjøpt tannbørste». Godta det når første ord er et vanlig «har gjort»-ord.
            let first = lower.split(separator: " ").first.map(String.init) ?? ""
            return Self.vanligePartisipp.contains(first) && lower.contains(" ") ? Self.storForbokstav(t) : nil
        }
        let ord = t[r1].lowercased()
        let ikkePartisipp: Set<String> = ["lyst", "rett", "tid", "møte", "time", "vakt", "fri", "plass", "behov", "ansvar", "glemt"]
        guard !ikkePartisipp.contains(ord), ord.hasSuffix("t") || ord.hasSuffix("dd") else { return nil }
        return Self.storForbokstav(String(t[r1]) + String(t[r2]))
    }
    private static let vanligePartisipp: Set<String> = [
        "kjøpt", "sendt", "betalt", "ringt", "gjort", "levert", "tømt", "hengt", "lagt", "fått", "ordnet", "vasket",
        "ryddet", "brettet", "fikset", "handlet", "svart", "skrevet", "booket", "bestilt", "avlyst", "signert",
        "godkjent", "bokført", "fakturert", "kastet", "hentet", "tatt", "spist", "trent", "løpt", "gått", "sjekket",
        "lest", "meldt", "møtt", "overført", "sagt", "støvsugd", "støvsuget", "byttet", "fulgt", "avtalt", "purret",
    ]
    private static func storForbokstav(_ s: String) -> String {
        guard let f = s.first else { return s }
        return f.uppercased() + s.dropFirst()
    }

    func addFromReminder(title: String, reminderId: String, due: DateComponents?, sted: Sted? = nil) async {
        // Noe du allerede har gjort (sagt til Siri på klokka): legges inn og krysses av med vanlige poeng.
        if let gjort = Self.alleredeGjort(title) {
            let id = "r" + String(Int(Date().timeIntervalSince1970 * 1000), radix: 36) + String(Int.random(in: 0..<1296), radix: 36)
            let row: [String: Any] = ["id": id, "t": gjort, "p": "inn", "i": 1, "m": 0,
                                      "needs_triage": false, "origin": "paaminnelser", "reminder_id": reminderId]
            let t = TaskRow(id: id, t: gjort, p: "inn", i: 1, d: today, done: false, dropped: false,
                            log: [], needs_triage: false, reminder_id: reminderId, created_at: Day.nowISO())
            tasks.append(t)
            await iKo(.settInn("tasks", id, row))
            await complete(t)
            return
        }
        let id = "r" + String(Int(Date().timeIntervalSince1970 * 1000), radix: 36) + String(Int.random(in: 0..<1296), radix: 36)
        var row: [String: Any] = ["id": id, "t": title.isEmpty ? "(uten tittel)" : title, "p": "inn", "i": 1, "m": 0,
                                  "needs_triage": true, "origin": "paaminnelser", "reminder_id": reminderId]
        var d: String?
        if let due, let date = Calendar.current.date(from: due) { d = Day.iso(date); row["d"] = d }
        if let sted {
            var j: [String: Any] = ["lat": sted.lat, "lon": sted.lon]
            if let n = sted.navn { j["navn"] = n }
            if let r = sted.radius { j["radius"] = r }
            row["sted"] = j
        }
        var ny = TaskRow(id: id, t: row["t"] as? String ?? title, p: "inn", i: 1, d: d, done: false, dropped: false,
                         log: [], needs_triage: true, reminder_id: reminderId, created_at: Day.nowISO())
        ny.sted = sted
        tasks.append(ny)
        await iKo(.settInn("tasks", id, row))
    }

    /// En påminnelse med sted koblet til en åpen oppgave uten sted: stedet og koblingen lagres på oppgaven (feiljakt gj-b18-04).
    func setStedFraPaaminnelse(_ taskId: String, _ sted: Sted, reminderId: String) async {
        guard let idx = tasks.firstIndex(where: { $0.id == taskId }) else { return }
        tasks[idx].sted = sted
        tasks[idx].reminder_id = reminderId
        var j: [String: Any] = ["lat": sted.lat, "lon": sted.lon]
        if let n = sted.navn { j["navn"] = n }
        if let r = sted.radius { j["radius"] = r }
        await iKo(.oppdater("tasks", taskId, ["sted": j, "reminder_id": reminderId]))
    }

    /// Koblet påminnelse (paaminnelse_kobling): neste gang følger datoen i Apples Påminnelser.
    func settNesteFraPaaminnelse(_ taskId: String, _ dag: String) async {
        guard let idx = tasks.firstIndex(where: { $0.id == taskId }), tasks[idx].next != dag else { return }
        tasks[idx].next = dag
        tasks[idx].snooze = dag
        await iKo(.oppdater("tasks", taskId, ["next": dag, "snooze": dag]))
    }

    func setReminderId(_ taskId: String, _ rid: String?) async {
        guard let idx = tasks.firstIndex(where: { $0.id == taskId }), tasks[idx].reminder_id != rid else { return }
        tasks[idx].reminder_id = rid
        await iKo(.oppdater("tasks", taskId, ["reminder_id": nn(rid)]))
    }
}


// MARK: - Kjeder (oppvask, klesvask, søppel, fontene)

struct ChainStep {
    let id: String
    let title: String
    let task: String          // teksten på påminnelsen hvis steget blir liggende
    let symbol: String
    let pts: Int
    let delay: Int            // minutter etter forrige steg før påminnelsen dukker opp
    var tody: String? = nil   // Tody-oppgaven steget krysser av
    var canBeClean = false
}
struct Chain { let id: String; let group: String; let steps: [ChainStep]; let bonus: Int }
struct ChainGroup { let id: String; let name: String; let symbol: String }

enum Chains {
    static let groups = [
        ChainGroup(id: "oppvask", name: "Oppvask", symbol: "fork.knife"),
        ChainGroup(id: "klesvask", name: "Klesvask", symbol: "washer.fill"),
        ChainGroup(id: "soppel", name: "Søppel", symbol: "trash.fill"),
        ChainGroup(id: "fontene", name: "Fontene", symbol: "drop.fill"),
    ]
    static let all: [Chain] = [
        Chain(id: "oppvask", group: "oppvask", steps: [
            ChainStep(id: "oppvask-ut", title: "Ta ut", task: "Ta ut av oppvaskmaskinen", symbol: "tray.and.arrow.up.fill", pts: 18, delay: 0),
            ChainStep(id: "oppvask-inn", title: "Sett inn", task: "Sett inn i oppvaskmaskinen", symbol: "tray.and.arrow.down.fill", pts: 18, delay: 15, tody: "tody-kitchen-do-the-dishes"),
            ChainStep(id: "oppvask-benk", title: "Benken", task: "Tørk av kjøkkenbenken", symbol: "sparkles", pts: 15, delay: 10, tody: "tody-kitchen-wipe-counters", canBeClean: true),
            ChainStep(id: "oppvask-vask", title: "Vasken", task: "Rengjør kjøkkenvasken", symbol: "drop.fill", pts: 15, delay: 10, canBeClean: true),
        ], bonus: 15),
        Chain(id: "klesvask", group: "klesvask", steps: [
            ChainStep(id: "vask-pa", title: "Vask på", task: "Sett på en klesvask", symbol: "washer.fill", pts: 18, delay: 0),
            ChainStep(id: "vask-tork", title: "Til tørk", task: "Heng klesvasken til tørk eller legg den i tørketrommelen", symbol: "wind", pts: 18, delay: 60),
            ChainStep(id: "vask-brett", title: "Brettet", task: "Brett klærne og legg dem på plass", symbol: "tshirt.fill", pts: 20, delay: 120),
        ], bonus: 15),
        Chain(id: "rest", group: "soppel", steps: [
            ChainStep(id: "rest-ut", title: "Restavfall", task: "Ta ut restavfallet", symbol: "trash.fill", pts: 18, delay: 0, tody: "tody-kitchen-take-out-garbage"),
            ChainStep(id: "rest-pose", title: "Ny pose", task: "Sett ny pose i restavfallet", symbol: "bag.fill", pts: 15, delay: 5),
        ], bonus: 5),
        Chain(id: "mat", group: "soppel", steps: [
            ChainStep(id: "mat-ut", title: "Matavfall", task: "Ta ut matavfallet", symbol: "leaf.fill", pts: 18, delay: 0),
        ], bonus: 0),
        Chain(id: "papp", group: "soppel", steps: [
            ChainStep(id: "papp-ut", title: "Papp", task: "Ta ut pappen", symbol: "shippingbox.fill", pts: 18, delay: 0),
        ], bonus: 0),
        // Fontenen (Tor 25.12.2026): tre uavhengige knapper. Hver krysser av den vanlige gjentakende oppgaven sin
        // (feltet `tody` = oppgaven steget krysser av), så Påminnelser følger med som når den krysses av i lista.
        Chain(id: "font-vann", group: "fontene", steps: [
            ChainStep(id: "font-vann", title: "Bytt vann", task: "Skift vann i fontenen", symbol: "drop.fill", pts: 18, delay: 0, tody: "fontvann"),
        ], bonus: 0),
        Chain(id: "font-rens", group: "fontene", steps: [
            ChainStep(id: "font-rens", title: "Rengjør", task: "Rengjør fontenen", symbol: "sparkles", pts: 18, delay: 0, tody: "fontrens"),
        ], bonus: 0),
        Chain(id: "font-filter", group: "fontene", steps: [
            ChainStep(id: "font-filter", title: "Nytt filter", task: "Bytt filter i fontenen", symbol: "line.3.horizontal.decrease.circle.fill", pts: 18, delay: 0, tody: "fontfilter"),
        ], bonus: 0),
    ]
    static let kindLabel = ["clean": "var allerede ren", "elisabeth": "Elisabeth tok den", "na": "ikke aktuelt"]
    static func chain(of step: String) -> Chain? { all.first { c in c.steps.contains { $0.id == step } } }
    static func step(_ id: String) -> ChainStep? { all.flatMap { $0.steps }.first { $0.id == id } }
    static func chains(in group: String) -> [Chain] { all.filter { $0.group == group } }
    /// Påminnelsene heter «kjede-<runde>-<steg>».
    static func taskId(run: String, step: String) -> String { "kjede-\(run.prefix(8))-\(step)" }
    static func stepId(fromTask id: String) -> String? {
        guard id.hasPrefix("kjede-") else { return nil }
        let rest = id.dropFirst(6)
        guard rest.count > 9 else { return nil }
        let sid = String(rest.dropFirst(9))
        return step(sid) == nil ? nil : sid
    }
}

extension Store {
    static func isoDate(_ s: String) -> Date? {
        // Felles tolker med hurtigminne – før ble et regex kjørt for hver rad hver gang (yt-gjoreliste-7)
        if let d = ISO8601DateFormatter.flex(s) { return d }
        let clean = s.replacingOccurrences(of: #"\.\d+"#, with: "", options: .regularExpression)
        return isoInn.date(from: clean)
    }
    private static let isoInn = ISO8601DateFormatter()   // lages én gang (4.12.2026)
    static func hm(_ d: Date) -> String {
        let c = Calendar.current.dateComponents([.hour, .minute], from: d)
        return String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
    }

    func stepKind(_ step: String, run: String?) -> String? {
        guard let run else { return nil }
        return chores.first { $0.run == run && $0.chore == step }.map { $0.kind ?? "done" }
    }
    func isRunClosed(_ c: Chain, _ run: String) -> Bool {
        c.steps.allSatisfy { stepKind($0.id, run: run) != nil }
    }
    /// Runden som vises: en åpen runde fra siste 18 timer, eller en fullført runde fra siste halvtime.
    func displayRun(_ c: Chain) -> String? {
        // Flere runder samtidig (Tor 15.12.2026: trykk 4× Ta ut, 3× Sett inn …): vis den eldste som ikke er fylt
        if let r = apneRunder(c).first { return r }
        let ids = Set(c.steps.map { $0.id })
        guard let last = chores.first(where: { ids.contains($0.chore) && $0.run != nil }), let run = last.run,
              let d = Self.isoDate(last.at) else { return nil }
        let age = Date().timeIntervalSince(d)
        return isRunClosed(c, run) ? (age < 30 * 60 ? run : nil) : (age < 18 * 3600 ? run : nil)
    }
    /// Åpne runder fra siste 18 timer, eldste først.
    func apneRunder(_ c: Chain) -> [String] {
        let ids = Set(c.steps.map { $0.id })
        var runder: [String] = []
        for e in chores where ids.contains(e.chore) {
            guard let r = e.run, let d = Self.isoDate(e.at), Date().timeIntervalSince(d) < 18 * 3600 else { continue }
            if !runder.contains(r) { runder.append(r) }
        }
        return runder.reversed().filter { !isRunClosed(c, $0) }
    }
    /// Runden et nytt trykk på steget skal i: den eldste åpne runden som mangler steget.
    /// Finnes ingen, starter trykket en ny runde. Slik gir hver fulle linje sin egen bonus:
    /// 4× Ta ut, 3× Sett inn, 3× Benken og 2× Vasken = 2 bonuser (Tor 15.12.2026).
    func rundeFor(_ c: Chain, steg: String) -> String? {
        apneRunder(c).first { stepKind(steg, run: $0) == nil }
    }
    /// Runden en «neste steg»-oppgave («kjede-<runde>-<steg>») hører til, når steget ikke alt er ført der
    private func egenRunde(_ oppgave: String, steg: String) -> String? {
        let start = String(oppgave.dropFirst(6).prefix(8))
        guard start.count == 8, let r = chores.first(where: { $0.run?.hasPrefix(start) == true })?.run,
              stepKind(steg, run: r) == nil else { return nil }
        return r
    }
    func openRun(_ c: Chain) -> String? {
        guard let r = displayRun(c), !isRunClosed(c, r) else { return nil }
        return r
    }
    func groupHasOpenRun(_ g: String) -> Bool {
        Chains.chains(in: g).contains { c in
            guard let r = openRun(c) else { return false }
            return c.steps.count > 1 && chores.contains { $0.run == r }
        }
    }
    /// Antall steg i gruppen gjort i dag (tallet på knappen i sidemenyen).
    func groupStepsToday(_ g: String) -> Int {
        let ids = Set(Chains.chains(in: g).flatMap { $0.steps.map { $0.id } })
        return chores.filter { ids.contains($0.chore) && $0.log_day == today && ($0.kind == "done" || $0.kind == "clean") }.count
    }
    func bonusEarned(_ c: Chain, run: String?) -> Bool {
        guard let run else { return false }
        return chores.contains { $0.run == run && $0.kind == "bonus" }
    }
    /// Tody-oppgaven steget krysser av, hvis den finnes og kan krysses av nå.
    private func todyTask(_ step: ChainStep) -> TaskRow? {
        guard let tid = step.tody, let t = tasks.first(where: { $0.id == tid }) else { return nil }
        return (t.e != nil || isOpenIgnoringTime(t)) ? t : nil
    }
    func stepPoints(_ step: ChainStep) -> Int { todyTask(step).map { pts($0) } ?? step.pts }

    /// Registrerer et steg i en kjede. kind: done, clean, elisabeth eller na.
    /// `oppgave`: «neste steg»-oppgaven steget ble krysset av på. Da føres det i runden oppgaven hører til, også når den er
    /// eldre enn 18 timer, og oppgaven tas alltid ut av lista. Før startet en oppgave fra i går en ny runde (steg som alt var
    /// gjort, kom tilbake), eller den ble stående og kunne gi poeng en gang til (kontroll 22.12.2026).
    func logStep(_ stepId: String, kind: String = "done", oppgave: String? = nil) async {
        guard let c = Chains.chain(of: stepId), let step = Chains.step(stepId) else { return }
        // Ingen sperre: hvert trykk teller, så Tor kan trykke så mange ganger han har gjort steget (Tor 15.12.2026:
        // «la meg spamme knappen om jeg vil» – sperren på 1,5 s ga forsinkelse). Angre-boblen tar bort et feiltrykk.
        let run = oppgave.flatMap { egenRunde($0, steg: stepId) } ?? rundeFor(c, steg: stepId)
        if run == nil && apneRunder(c).isEmpty { await clearOldFollowUps(c) }   // ingen runder i gang: rydd gamle påminnelser
        let runId = run ?? UUID().uuidString.lowercased()
        let tody = kind == "done" ? todyTask(step) : nil
        let p = tody != nil ? 0 : (kind == "done" ? step.pts : (kind == "clean" ? max(1, step.pts - 2) : 0))
        let id = UUID().uuidString.lowercased()
        let entry = ChoreEntry(id: id, chore: stepId, at: Day.nowISO(), task_id: tody?.id, log_day: today,
                               run: runId, kind: kind, pts: p, label: step.task + (kind == "clean" ? " (var allerede ren)" : ""))
        guard await saveChore(entry) else { return }
        if kind == "done" || kind == "clean" { Haptikk.suksess() }
        var gained = p
        if let t = tody {
            var n = t
            if let e = n.e { let nx = Day.add(today, e); n.next = nx; n.snooze = nx; n.log = (n.log ?? []) + [today] }
            else { n.done = true; n.done_at = Day.nowISO() }
            await apply(n, undoText: nil, prev: t)
            gained += pts(t)
        }
        var text: String
        switch kind {
        case "elisabeth": text = "\(step.title): Elisabeth tok den."
        case "na": text = "\(step.title): ikke aktuelt."
        default: text = "\(step.title) ✓ +\(gained) poeng"
        }
        if isRunClosed(c, runId) {
            await clearFollowUps(run: runId)
            let mine = c.steps.allSatisfy { ["done", "clean"].contains(stepKind($0.id, run: runId) ?? "") }
            if c.bonus > 0 && mine {
                let b = ChoreEntry(id: UUID().uuidString.lowercased(), chore: c.id + "-bonus", at: Day.nowISO(), task_id: nil,
                                   log_day: today, run: runId, kind: "bonus", pts: c.bonus,
                                   label: Self.kjedeBonusTekst + (Chains.groups.first { $0.id == c.group }?.name ?? c.id).lowercased())
                if await saveChore(b) { text += " · Kjeden fullført! +\(c.bonus) bonus" }
            }
            // Neste runde som er i gang, får påminnelsene for stegene sine
            if let neste = apneRunder(c).first { await scheduleFollowUp(c, run: neste) }
        } else if apneRunder(c).first == runId {
            // Bare den eldste åpne runden har påminnelser i lista – ellers kom «Sett inn» opp én gang per trykk
            await scheduleFollowUp(c, run: runId)
        }
        if let oppgave, tasks.contains(where: { $0.id == oppgave }) { await removeFollowUps([oppgave]) }
        publishWidget()
        showUndo(text, nil, choreId: id)
    }

    /// Lagrer en rad i chore_log. Databasen gjør poengene om til en wins-rad («chore-<id>»).
    private func saveChore(_ e: ChoreEntry) async -> Bool {
        chores.insert(e, at: 0)
        await iKo(.settInn("chore_log", e.id, ["id": e.id, "chore": e.chore, "task_id": nn(e.task_id),
                                               "log_day": e.log_day, "run": nn(e.run), "kind": e.kind ?? "done",
                                               "pts": e.pts ?? 0, "label": nn(e.label)]))
        merkEgneHusarbeid(e.id)
        if e.task_id == nil, let p = e.pts, p > 0 { wins.append(Win(id: "chore-" + e.id, d: e.log_day, pts: p, at: e.at)) }
        return true
    }

    /// Legger inn resten av kjeden som oppgaver, hver synlig etter sin ventetid (lagt sammen).
    /// Oppgaver for steg som alt er gjort, fjernes. Tor krysser av eller stryker dem i lista.
    func scheduleFollowUp(_ c: Chain, run: String) async {
        let closed = c.steps.filter { stepKind($0.id, run: run) != nil }.map { Chains.taskId(run: run, step: $0.id) }
        await removeFollowUps(tasks.filter { closed.contains($0.id) }.map { $0.id })
        var at = Date()
        for step in c.steps where stepKind(step.id, run: run) == nil {
            at = at.addingTimeInterval(TimeInterval(max(step.delay, 1) * 60))
            let tid = Chains.taskId(run: run, step: step.id)
            if tasks.contains(where: { $0.id == tid }) { continue }
            let day = Day.iso(at), kl = Self.hm(at)
            let fields: [String: Any] = ["id": tid, "t": step.task, "w": "Del av kjeden. Gjør du hele kjeden, får du bonus.",
                                         "p": "hjem", "c": "Hjemme", "m": 5, "i": 1, "d": day, "kl": kl,
                                         "origin": "kjede", "needs_triage": false]
            tasks.append(TaskRow(id: tid, t: step.task, p: "hjem", c: "Hjemme", m: 5, i: 1, d: day,
                                 done: false, dropped: false, log: [], needs_triage: false,
                                 created_at: Day.nowISO(), kl: kl))
            await iKo(.settInn("tasks", tid, fields))
            if settings.plakat.oppe(day) != nil { continue }   // plakaten: ingen varsler
            let content = UNMutableNotificationContent()
            content.title = step.task
            content.body = "Neste steg i kjeden."
            content.sound = .default
            #if !FLIS
            content.categoryIdentifier = VarselKnapper.oppgave
            #endif
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(60, at.timeIntervalSinceNow), repeats: false)
            #if !FLIS
            try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: tid, content: content, trigger: trigger))
            #endif
        }
    }

    /// Fjerner påminnelsene for en runde (oppgavene og varslene).
    func clearFollowUps(run: String) async {
        let prefix = "kjede-\(run.prefix(8))-"
        let ids = tasks.filter { $0.id.hasPrefix(prefix) }.map { $0.id }
        await removeFollowUps(ids)
    }
    /// Når en ny runde starter, fjernes påminnelser fra tidligere runder av samme kjede.
    private func clearOldFollowUps(_ c: Chain) async {
        let ids = tasks.filter { t in
            guard let sid = Chains.stepId(fromTask: t.id) else { return false }
            return c.steps.contains { $0.id == sid } && t.done != true && t.dropped != true
        }.map { $0.id }
        await removeFollowUps(ids)
    }
    private func removeFollowUps(_ ids: [String]) async {
        guard !ids.isEmpty else { return }
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ids)
        tasks.removeAll { ids.contains($0.id) }
        for id in ids { await iKo(.slett("tasks", id)) }
    }
}

// MARK: - Venter, «Gi til» og Gjort (Tor 13.12.2026, skisse 2026-12-12-fg-gjoreliste-07)
// Samme tabeller, felt og regler som nettsidens Venter- og Gjort-fane (gjoreliste/index.html: vVent, vGjort, Gi til).
// Alt går gjennom køen, så det virker uten nett som de andre endringene.

/// En rad i «Venter»: noe du venter på fra andre (waiting), eller en oppgave du har gitt bort (tasks.deleg).
struct VenterRad: Identifiable, Hashable {
    let id: String
    let hvem: String
    let hva: String
    /// Dagen du skal purre (yyyy-MM-dd)
    let purr: String
    /// true: en oppgave du har gitt bort («Ferdig» / «Tilbake til meg»). false: waiting («Har svart» / «Purr senere»).
    let gitt: Bool
}

/// En rad i «Gjort» (hele historikken): gjort eller stroket, svar du har fått, gjentakelser og ekstrapoeng.
struct GjortRad: Identifiable, Hashable {
    let id: String
    /// Oppgaven eller waiting-raden «Angre» setter tilbake (nil for gjentakelser og ekstrapoeng)
    let angreId: String?
    let tekst: String
    let dag: String
    let stroket: Bool
    let poeng: Int
    /// «ekstra · kilde» for ekstrapoeng (wins)
    let ekstra: String?
    /// Når det ble gjort (UTC), så det nyeste står øverst i dagen. nil når bare dagen er kjent (f.eks. fra Tody).
    var tid: String? = nil
    /// Oppgaven raden viser, når den er en gjort eller stroket oppgave (id «t:<oppgave>»), så den kan åpnes
    var oppgaveId: String? { id.hasPrefix("t:") ? String(id.dropFirst(2)) : nil }
}

extension WaitRow {
    /// Feltene appen endrer, i databasens navn (bare de som er endret sendes)
    var felter: [String: Any] {
        ["answered": answered ?? false, "answered_at": nn(answered_at), "dropped": dropped ?? false,
         "snooze": nn(snooze), "purred": nn(purred), "log": log ?? []]
    }
}

extension Day {
    private static let ukedag = ["søn", "man", "tir", "ons", "tor", "fre", "lør"]
    /// «man 16.12» (med år når det ikke er i år), som fmt() på nettsiden
    static func kort(_ s: String) -> String {
        let d = parse(s), c = Calendar.current
        let ar = c.component(.year, from: d) != c.component(.year, from: Date()) ? ".\(c.component(.year, from: d))" : ""
        return "\(ukedag[c.component(.weekday, from: d) - 1]) \(c.component(.day, from: d)).\(c.component(.month, from: d))\(ar)"
    }
}

extension Store {
    /// Når du skal purre: en senere «Purr senere»-dato vinner over den opprinnelige (purrDate på nettsiden)
    func purrDato(_ w: WaitRow) -> String {
        let p = String((w.purr ?? today).prefix(10))
        if let z = w.snooze, String(z.prefix(10)) > p { return String(z.prefix(10)) }
        return p
    }
    /// Oppgaver du har gitt bort som ikke er ferdige (delegItems på nettsiden)
    func gittBort() -> [TaskRow] {
        tasks.filter { !($0.deleg ?? "").isEmpty && $0.done != true && $0.dropped != true }
    }
    /// Venter-lista: det du venter på og det du har gitt bort, den som skal purres først øverst
    func venterListe() -> [VenterRad] {
        var r: [VenterRad] = []
        for w in waiting where w.answered != true && w.dropped != true {
            r.append(VenterRad(id: w.id, hvem: w.who ?? "", hva: w.what ?? "", purr: purrDato(w), gitt: false))
        }
        for t in gittBort() {
            let p = t.deleg_purr.map { String($0.prefix(10)) } ?? Day.add(t.deleg_at ?? today, 3)
            r.append(VenterRad(id: t.id, hvem: t.deleg ?? "", hva: t.t, purr: p, gitt: true))
        }
        return r.sorted { $0.purr < $1.purr }
    }
    /// Tallene i sidepanelet: hvor mange du venter på, og hvor mange som skal purres i dag
    func venterTall() -> (alle: Int, purrIDag: Int) {
        let l = venterListe()
        return (l.count, l.filter { $0.purr <= today }.count)
    }
    /// «purr nå» eller «purr man 16.12»
    func purrTekst(_ r: VenterRad) -> String { r.purr <= today ? "purr nå" : "purr " + Day.kort(r.purr) }

    /// Endrer en waiting-rad, sender bare feltene som er endret, og gir Angre i boblen.
    private func endreVent(_ id: String, angre: String?, _ endre: (inout WaitRow) -> Void) async {
        guard let i = waiting.firstIndex(where: { $0.id == id }) else { return }
        let forrige = waiting[i]
        var n = forrige
        endre(&n)
        waiting[i] = n
        let ny = n.felter, gammel = forrige.felter
        let endret = ny.filter { k, v in !Self.lik(v, gammel[k]) }
        if !endret.isEmpty { await iKo(.oppdater("waiting", id, endret)) }
        if let angre {
            showUndo(angre, nil) { [weak self] in await self?.endreVent(id, angre: nil) { $0 = forrige } }
        }
        publishWidget()
    }

    /// «Har svart»: fjernes fra Venter (og står i Gjort som «… – svarte»)
    func harSvart(_ r: VenterRad) async {
        Haptikk.suksess()
        let dag = today
        await endreVent(r.id, angre: "Fint. Fjernet fra Venter.") { $0.answered = true; $0.answered_at = dag }
    }
    /// «Purr senere»: tre dager etter purredagen (eller i dag, hvis den er passert)
    func purrSenere(_ r: VenterRad) async {
        Haptikk.valg()
        let ny = Day.add(r.purr > today ? r.purr : today, 3)
        await endreVent(r.id, angre: "Purres \(Day.kort(ny)).") { $0.snooze = ny }
    }
    /// «Ferdig» på en oppgave du har gitt bort
    func gittBortFerdig(_ r: VenterRad) async {
        guard let cur = tasks.first(where: { $0.id == r.id }) else { return }
        var n = cur; n.done = true; n.done_at = Day.nowISO()
        Haptikk.suksess()
        await apply(n, undoText: "Ferdig. +\(pts(cur)) poeng", prev: cur)
    }
    /// «Tilbake til meg»: oppgaven er din igjen og kommer tilbake i lista
    func tilbakeTilMeg(_ r: VenterRad) async {
        guard let cur = tasks.first(where: { $0.id == r.id }) else { return }
        var n = cur; n.deleg = nil; n.deleg_at = nil; n.deleg_purr = nil
        Haptikk.valg()
        await apply(n, undoText: "Tilbake i lista.", prev: cur)
    }
    /// «Gi til» (Tor 21.12.2026): Claude skriver en e-post til personen i bakgrunnen og legger den som utkast i Brev
    /// (samme kø som «Lag utkastet»: tasks.hjelp.status = bestilt → epost-live). Brev åpnes ikke. Oppgaven blir
    /// stående som «Send utkastet til X: …», og når e-posten er sendt, krysser databasen den av og legger saken
    /// under Venter (gjoreliste_gi_til_sendt på innsamling.epost).
    func giTil(_ t: TaskRow, _ person: String) async {
        guard let cur = tasks.first(where: { $0.id == t.id }) else { return }
        var n = cur
        n.t = "Send utkastet til \(person): \(cur.t)"
        let oppgave = [cur.t, cur.w].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: "\n")
        n.hjelp = Hjelp(status: "bestilt", knapp: "Lag utkastet", steg: [
            HjelpSteg(id: "gi_til", tittel: "Gi oppgaven til \(person)",
                      tekst: "Skriv en kort e-post til \(person) som ber hen ta denne oppgaven. Si hva det gjelder, hvorfor og eventuell frist. Korte avsnitt eller punkter – ingen tekstvegg. Finn adressen i tidligere e-poster.",
                      pa: true, fast: true, valg: [HjelpValg(id: "person", tittel: person, valgt: true)]),
            HjelpSteg(id: "oppgaven", tittel: "Oppgaven", tekst: oppgave, pa: true, fast: true),
        ], resultat: nil, bestilt: Day.nowISO(), gi_til: person, opprinnelig: cur.t)
        Haptikk.valg()
        await apply(n, undoText: nil, prev: cur)
        await sendHjelp(t.id, n.hjelp)
        showUndo("Claude skriver e-posten til \(person) og legger den i Brev.", nil) { [weak self] in
            guard let self, let i = self.tasks.firstIndex(where: { $0.id == t.id }) else { return }
            var tilbake = self.tasks[i]
            tilbake.t = cur.t; tilbake.hjelp = cur.hjelp
            self.tasks[i] = tilbake
            await self.iKo(.oppdater("tasks", t.id, ["t": cur.t]))
            await self.sendHjelp(t.id, cur.hjelp)
            self.publishWidget()
        }
    }
    private func sendHjelp(_ id: String, _ h: Hjelp?) async {
        let obj: Any = h.flatMap { try? JSONEncoder().encode($0) }.flatMap { try? JSONSerialization.jsonObject(with: $0) } ?? NSNull()
        await iKo(.oppdater("tasks", id, ["hjelp": obj]))
        scheduleSync()
    }
    /// «Ikke purr» (Tor 21.12.2026: «muligheten til å drite i å purre»): ut av Venter uten at noen har svart.
    /// En oppgave du har gitt bort, strykes.
    func ikkePurr(_ r: VenterRad) async {
        Haptikk.valg()
        if r.gitt {
            guard let cur = tasks.first(where: { $0.id == r.id }) else { return }
            var n = cur; n.dropped = true; n.done_at = Day.nowISO()
            await apply(n, undoText: "Purres ikke. Fjernet fra Venter.", prev: cur)
        } else {
            await endreVent(r.id, angre: "Purres ikke. Fjernet fra Venter.") { $0.dropped = true }
        }
    }
    /// Teksten i en Venter-rad delt opp (Tor 21.12.2026: «helt latterlig grå wall of text»): den første setningen
    /// som kort linje, resten som punkter – «NYTT 26.11:» blir et eget punkt som starter med datoen.
    /// Bygges én gang, ikke per Venter-rad per tegning (yt-gjoreliste-7)
    private static let venterSkille = try? NSRegularExpression(pattern: #"(?<!\bkl)(?<!\bca)(?<!\bnr)(?<!\beks)(?<!\binkl)(?<!\bevt)(?<!\bdvs)[.!?]\s+(?=[A-ZÆØÅ0-9«])"#)
    /// Husket per tekst: før ble tre mønstersøk bygget for hver Venter-rad hver gang den ble tegnet (yt-gjoreliste-7)
    private static var venterMinne: [String: (kort: String, punkter: [String])] = [:]
    static func venterDeler(_ s: String) -> (kort: String, punkter: [String]) {
        if let m = venterMinne[s] { return m }
        let r = venterDelerNa(s)
        if venterMinne.count > 300 { venterMinne.removeAll() }
        venterMinne[s] = r
        return r
    }
    private static func venterDelerNa(_ s: String) -> (kort: String, punkter: [String]) {
        var t = s.replacingOccurrences(of: #"\s*NYTT\s+"#, with: ". ", options: .regularExpression)
        t = t.replacingOccurrences(of: #"\.\s*\.\s"#, with: ". ", options: .regularExpression)
        var deler: [String] = []
        let ns = t as NSString
        var fra = 0
        let skille = Self.venterSkille
        for m in skille?.matches(in: t, range: NSRange(location: 0, length: ns.length)) ?? [] {
            deler.append(ns.substring(with: NSRange(location: fra, length: m.range.location + 1 - fra)))
            fra = m.range.location + m.range.length
        }
        if fra < ns.length { deler.append(ns.substring(from: fra)) }
        deler = deler.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty && $0 != "." }
        guard var kort = deler.first else { return (s, []) }
        var punkter = Array(deler.dropFirst())
        // En lang første setning kortes ved tankestreken; resten blir første punkt
        if kort.count > 90, let r = kort.range(of: " – ") {
            punkter.insert(String(kort[r.upperBound...]), at: 0)
            kort = String(kort[..<r.lowerBound])
        }
        if kort.hasSuffix(".") { kort.removeLast() }
        return (kort, punkter)
    }

    /// Hele historikken, nyeste dag først (vGjort på nettsiden)
    func gjortHistorikk() -> [GjortRad] {
        var r: [GjortRad] = []
        // Tidspunktet for gjentatt husarbeid (f.eks. fra knappen på kjøkkenet) står i chore_log, ikke i oppgavens logg
        var tider: [String: [String]] = [:]
        for c in chores { if let id = c.task_id { tider["\(id)|\(c.log_day)", default: []].append(c.at) } }
        for t in tasks {
            if t.done == true || t.dropped == true {
                let stroket = t.dropped == true
                r.append(GjortRad(id: "t:\(t.id)", angreId: t.e == nil ? t.id : nil, tekst: t.t, dag: lokalDag(t.done_at) ?? "",
                                  stroket: stroket, poeng: stroket ? 0 : pts(t), ekstra: nil, tid: t.done_at))
            }
            for (i, d) in (t.log ?? []).enumerated() {
                let tid = tider["\(t.id)|\(d)"]?.popLast()
                r.append(GjortRad(id: "l:\(t.id):\(i)", angreId: nil, tekst: t.t, dag: d, stroket: false, poeng: pts(t), ekstra: nil, tid: tid))
            }
        }
        for w in waiting {
            let tekst = (w.who ?? "") + ": " + (w.what ?? "")
            if w.dropped == true {
                r.append(GjortRad(id: "v:\(w.id)", angreId: w.id, tekst: tekst, dag: "", stroket: true, poeng: 0, ekstra: nil))
            } else if w.answered == true {
                r.append(GjortRad(id: "v:\(w.id)", angreId: w.id, tekst: tekst + " – svarte",
                                  dag: w.answered_at.map { String($0.prefix(10)) } ?? "", stroket: false, poeng: 10, ekstra: nil))
            }
            for (i, d) in (w.log ?? []).enumerated() {
                r.append(GjortRad(id: "vl:\(w.id):\(i)", angreId: nil, tekst: tekst, dag: d, stroket: false, poeng: 10, ekstra: nil))
            }
        }
        for w in wins {
            r.append(GjortRad(id: "w:\(w.id)", angreId: nil, tekst: w.t ?? "Ekstra", dag: w.d, stroket: false, poeng: w.pts ?? 15,
                              ekstra: "ekstra" + (w.src.map { " · \($0)" } ?? ""), tid: w.at))
        }
        // Nyeste øverst også innenfor dagen (Tor 21.12.2026: et knappetrykk forsvant nede i lista)
        return r.sorted { ($0.dag, $0.tid ?? "") > ($1.dag, $1.tid ?? "") }
    }
    /// Historikken delt i dager: (dag, poeng den dagen, radene)
    struct GjortData {
        var dager: [(dag: String, poeng: Int, rader: [GjortRad])]
        var iDag: (n: Int, p: Int)
        var uke: Int
        var best: Int
    }

    /// Alt siden «Gjort» viser, regnet én gang per endring
    /// Poengene per dag i én runde gjennom oppgavene – samme regning som stats(on:), som gikk gjennom alle oppgavene én
    /// gang per dag i historikken (yt-gjoreliste-8)
    private func poengPerDag() -> [String: Int] {
        var p: [String: Int] = [:]
        for t in tasks {
            let log = t.log ?? []
            let gjort = t.done == true ? t.done_at.flatMap { lokalDag($0) } : nil
            guard !log.isEmpty || gjort != nil else { continue }
            let verdi = pts(t)
            for d in log { p[d, default: 0] += verdi }
            if let gjort, !log.contains(gjort) { p[gjort, default: 0] += verdi }
        }
        for w in waiting { for d in w.log ?? [] { p[d, default: 0] += 10 } }
        for w in wins { p[w.d, default: 0] += w.pts ?? 15 }
        return p
    }

    func gjortData() -> GjortData {
        let dag = today
        if let m = gjortMinne, m.dag == dag { return m.data }
        let perDag = poengPerDag()
        let d = GjortData(dager: gjortDager(perDag), iDag: stats(on: dag),
                          uke: (0..<7).reduce(0) { $0 + (perDag[Day.add(dag, -$1)] ?? 0) },
                          best: (1..<60).map { perDag[Day.add(dag, -$0)] ?? 0 }.max() ?? 0)
        gjortMinne = (dag, d)
        return d
    }

    private func gjortDager(_ perDag: [String: Int]) -> [(dag: String, poeng: Int, rader: [GjortRad])] {
        var ut: [(dag: String, poeng: Int, rader: [GjortRad])] = []
        for rad in gjortHistorikk() {
            if let i = ut.indices.last, ut[i].dag == rad.dag { ut[i].rader.append(rad) }
            else { ut.append((dag: rad.dag, poeng: rad.dag.isEmpty ? 0 : perDag[rad.dag] ?? 0, rader: [rad])) }
        }
        return ut
    }
    /// «Angre» i Gjort: gjort, stroket eller «har svart» blir åpent igjen (settTilbake på nettsiden)
    func angreGjort(_ rad: GjortRad) async {
        guard let id = rad.angreId else { return }
        if let t = tasks.first(where: { $0.id == id }) { await settTilbake(t); return }
        guard waiting.contains(where: { $0.id == id }) else { return }
        Haptikk.valg()
        await endreVent(id, angre: "Tilbake i Venter.") { $0.answered = false; $0.answered_at = nil; $0.dropped = false }
    }
}

// MARK: - Live (Tor 13.12.2026: «push-live»)

/// Supabase Realtime skyver beskjed hit med en gang gjøremål, ventelista, seire, møter, husarbeid eller tellere
/// endres – fra telefonen, Macen, nettsiden eller Claude. Appen henter da lista på nytt (samme `load()` som
/// dra-for-å-oppdatere), så streken og lista følger med uten at du må bytte til appen.
/// Samme oppskrift som Live i Møter (mote-ios/Mote/Live.swift); ligger her så iPhone og Mac deler den.
@MainActor
final class GjoreLive {
    static let shared = GjoreLive()

    private weak var store: Store?
    private var ws: URLSessionWebSocketTask?
    private var ref = 0
    private var aktiv = false
    private var kobler = false
    private var harVaertKoblet = false
    private var forsok = 0
    private var hjerte: Task<Void, Never>?
    private var nyNokkel: Task<Void, Never>?
    private var samle: Task<Void, Never>?
    private var samleTellere: Task<Void, Never>?
    private var nyHenting = false
    private var nyeTellere = false
    private static let topic = "realtime:gjoreliste"

    /// Forbindelsen står og har fått svar: endringer i tellerne kommer da av seg selv
    var tilkoblet: Bool { aktiv && harVaertKoblet && ws != nil && forsok == 0 }

    /// Kobler til (gjør ingenting hvis forbindelsen allerede står)
    func start(_ store: Store) {
        self.store = store
        aktiv = true
        kobleTil()
    }

    /// iPhone i bakgrunnen eller utlogget: steng. Den åpnes igjen, og alt hentes på nytt, når appen blir aktiv.
    func stopp() {
        aktiv = false
        steng()
    }

    private func steng() {
        hjerte?.cancel(); nyNokkel?.cancel()
        ws?.cancel(with: .goingAway, reason: nil)
        ws = nil
    }

    private func kobleTil() {
        guard aktiv, ws == nil, !kobler else { return }
        kobler = true
        Task {
            defer { kobler = false }
            guard let token = try? await API.shared.token(),
                  var c = URLComponents(url: Config.url, resolvingAgainstBaseURL: false) else { nyttForsok(); return }
            c.scheme = "wss"
            c.path = "/realtime/v1/websocket"
            c.queryItems = [URLQueryItem(name: "apikey", value: Config.key), URLQueryItem(name: "vsn", value: "1.0.0")]
            guard aktiv, let url = c.url else { return }
            let t = URLSession.shared.webSocketTask(with: url)
            ws = t
            t.resume()
            lytt(t)
            let tabeller = ["tasks", "waiting", "wins", "meetings", "chore_log", "tellere"]
            let config: [String: Any] = ["broadcast": ["self": false], "presence": ["key": ""],
                                         "postgres_changes": tabeller.map { ["event": "*", "schema": "public", "table": $0] }]
            send(["topic": Self.topic, "event": "phx_join", "payload": ["config": config, "access_token": token]])
            hjerte = Task { [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(25))
                    self?.send(["topic": "phoenix", "event": "heartbeat", "payload": [String: Any]()])
                }
            }
            // Innloggingsnøkkelen varer en time – gi Realtime en ny før den går ut
            nyNokkel = Task { [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(15 * 60))
                    if let tk = try? await API.shared.token() {
                        self?.send(["topic": Self.topic, "event": "access_token", "payload": ["access_token": tk]])
                    }
                }
            }
        }
    }

    private func send(_ melding: [String: Any]) {
        guard let ws else { return }
        ref += 1
        var m = melding
        m["ref"] = String(ref)
        if m["topic"] as? String == Self.topic { m["join_ref"] = "1" }
        guard let d = try? JSONSerialization.data(withJSONObject: m), let s = String(data: d, encoding: .utf8) else { return }
        ws.send(.string(s)) { _ in }
    }

    private func lytt(_ t: URLSessionWebSocketTask) {
        t.receive { [weak self] r in
            Task { @MainActor in
                guard let self, self.ws === t else { return }
                switch r {
                case .failure:
                    self.brudd()
                case .success(let m):
                    switch m {
                    case .string(let s): self.behandle(s)
                    case .data(let d): self.behandle(String(decoding: d, as: UTF8.self))
                    @unknown default: break
                    }
                    self.lytt(t)
                }
            }
        }
    }

    private func brudd() {
        steng()
        nyttForsok()
    }

    /// Prøver igjen etter 2, 4, 8 … sekunder (høyst 30)
    private func nyttForsok() {
        guard aktiv else { return }
        forsok += 1
        let vent = min(30, 1 << min(forsok, 5))
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(vent))
            self?.kobleTil()
        }
    }

    private func behandle(_ tekst: String) {
        guard let d = tekst.data(using: .utf8),
              let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
              let event = o["event"] as? String else { return }
        let payload = o["payload"] as? [String: Any] ?? [:]
        switch event {
        case "phx_reply" where o["topic"] as? String == Self.topic:
            if payload["status"] as? String == "ok" {
                forsok = 0
                // Tilbake etter et brudd: vi kan ha gått glipp av endringer – hent alt på nytt
                if harVaertKoblet { endret() }
                harVaertKoblet = true
            } else {
                brudd()
            }
        case "phx_error", "phx_close":
            brudd()
        case "system" where payload["status"] as? String == "error":
            brudd()
        case "postgres_changes":
            let data = payload["data"] as? [String: Any]
            let tabell = data?["table"] as? String
            // Signalet fra en endring Tor nettopp gjorde selv, gir ingen ny henting av alt (gk-gjoreliste-1-06)
            let rad = (data?["record"] as? [String: Any])?["id"] as? String ?? (data?["old_record"] as? [String: Any])?["id"] as? String
            if let rad, store?.erEgenEndring(rad) == true {
                if tabell == "tasks", data?["type"] as? String == "UPDATE", let ny = data?["record"] as? [String: Any] { store?.sjekkEgenRad(rad, ny) }
                break
            }
            // Poeng og husarbeid vises i det øyeblikket de kommer, ett og ett trykk (Tor 21.12.2026). Hentingen etterpå retter opp resten.
            var lagtInn = false
            if let type = data?["type"] as? String {
                lagtInn = store?.visMedEnGang(tabell ?? "", type: type, rad: data?["record"] as? [String: Any], slettet: rad) ?? false
                // Var raden for stor til å sendes hel, må den hentes
                if let feil = data?["errors"] as? [Any], !feil.isEmpty { lagtInn = false }
            }
            if tabell == "chore_log", data?["type"] as? String == "INSERT", let ny = data?["record"] as? [String: Any] { Feiring.shared.vis(rad: ny) }
            if tabell == "tellere" { tellereEndret() } else if lagtInn { store?.etterLive() } else { endret() }
        default:
            break
        }
    }

    /// Hentingen starter med en gang endringen kommer – ingen pause først (Tor 21.12.2026: «ingen fake delay»).
    /// Kommer det flere endringer mens lista hentes, hentes den én gang til rett etterpå, så ingenting mangler.
    private func endret() {
        guard samle == nil else { nyHenting = true; return }
        samle = Task { [weak self] in
            repeat {
                self?.nyHenting = false
                guard let store = self?.store, store.loggedIn else { break }
                await store.load()
            } while self?.nyHenting == true
            self?.samle = nil
        }
    }

    private func tellereEndret() {
        guard samleTellere == nil else { nyeTellere = true; return }
        samleTellere = Task { [weak self] in
            repeat {
                self?.nyeTellere = false
                guard let store = self?.store, store.loggedIn else { break }
                await store.lastTellere()
            } while self?.nyeTellere == true
            self?.samleTellere = nil
        }
    }
}


/// Valgene for gjentakelse (forslag 20.12.2026). Like på iPhone, Mac og nettsiden (gjoreliste/index.html GJENTAS).
enum Gjentas {
    static let valg: [(dager: Int, navn: String)] = [
        (1, "Hver dag"), (2, "Annenhver dag"), (7, "Hver uke"), (14, "Annenhver uke"), (30, "Hver måned"), (91, "Hvert kvartal"), (365, "Hvert år"),
    ]
    static func navn(_ dager: Int) -> String {
        valg.first { $0.dager == dager }?.navn ?? "Hver \(dager). dag"
    }
}
