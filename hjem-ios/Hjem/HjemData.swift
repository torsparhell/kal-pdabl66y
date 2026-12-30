// Delt mellom Mac og iPhone fra 20.12.2026 (Tor sa ja): het hjem-mac/HjemMac/MacData.swift.
import Foundation
import SwiftUI
import EventKit
import Felles

// Data som bare Mac-appen henter i tillegg til den delte Store-en (lister, beskjeder, vær):
// gjøremål fra gjørelista, sparing, julegavearket, Home Assistant og kalenderen.
// Samme kilder som nettsiden, så alt er likt på alle enhetene.

struct Oppgave: Codable, Identifiable, Equatable {
    var id: String
    var t: String
    var p: String?
    var d: String?
    var dropped: Bool?
    var next: String?
    var snooze: String?

    /// De tre fontene-oppgavene står alltid øverst når de er forfalt, til de er krysset av (Tor 28.12.2026).
    /// Samme regel som i Gjøreliste (Store.fonteneNaa).
    var fonteneNaa: Bool {
        guard ["fontvann", "fontrens", "fontfilter"].contains(id) else { return false }
        return (next ?? d ?? "") <= Dato.idag && (snooze ?? "") <= Dato.idag
    }
    static func fontenenForst(_ l: [Oppgave]) -> [Oppgave] { l.filter(\.fonteneNaa) + l.filter { !$0.fonteneNaa } }
}

struct Festede: Codable, Equatable {
    var ids: [String] = []
    var hjem: Bool? = true
}

struct SparingData: Decodable, Equatable {
    struct Konto: Decodable, Identifiable, Equatable {
        var id: String
        var navn: String
        var saldo: Double
    }
    struct Punkt: Decodable, Identifiable, Equatable {
        var dato: String
        var sum: Double
        var kontoer: [String: Double]?
        var id: String { dato }
        var dag: Date { Dato.fraDag(dato) ?? Date() }
    }
    var kontoer: [Konto]
    var historikk: [Punkt]
    var total: Double { kontoer.reduce(0) { $0 + $1.saldo } }
}

struct Sparemal: Codable, Identifiable, Equatable {
    var id = UUID().uuidString.lowercased()
    var navn: String = ""
    /// Konto-id eller «alle»
    var konto: String = "alle"
    var belop: Double = 0
    /// «yyyy-MM-dd» eller nil
    var dato: String?
}

struct SparemalListe: Codable { var mal: [Sparemal] }

/// Sparemålet som nettopp ble slettet, og plassen det sto på – angre-boblen vises mens det står her.
struct SlettetSparemal: Equatable { var mal: Sparemal; var plass: Int }

struct JulegaveRad: Identifiable, Equatable {
    var gruppe: String
    var navn: String
    var gave: String
    var kjopt: Bool
    var rad: Int
    var kol: Int
    var id: String { "\(rad)-\(kol)" }
}

struct HAEntitet: Decodable, Identifiable, Equatable {
    var id: String
    var state: String
    var navn: String
    var attr: [String: JSONValue]?
    /// Rommet og etasjen fra Home Assistant, hva slags ting det er, og hva den kan styres med
    var rom: String?, etasje: String?, slag: String?
    var kan: [String]?

    var domene: String { String(id.split(separator: ".").first ?? "") }
    var utilgjengelig: Bool { state == "unavailable" || state == "unknown" }
    func tall(_ k: String) -> Double? { if case .n(let v)? = attr?[k] { return v }; return nil }
    func tekst(_ k: String) -> String? { if case .s(let v)? = attr?[k] { return v }; return nil }

    /// Slik enheten blir etter tjenesten, til huset har svart
    mutating func bruk(_ tjeneste: String, _ data: [String: Any]) {
        if tjeneste == "turn_off" { state = "off" }
        if tjeneste == "turn_on", ["light", "fan", "switch", "input_boolean"].contains(domene) { state = "on" }
        if tjeneste == "toggle" { state = state == "on" ? "off" : "on" }
        var a = attr ?? [:]
        if let v = data["brightness_pct"] as? Double { a["brightness"] = .n((v * 2.55).rounded()); if v == 0 { state = "off" } }
        if let v = data["rgb_color"] as? [Double] { a["rgb_color"] = .a(v.map { .n($0) }); a["color_temp_kelvin"] = nil }
        for k in ["color_temp_kelvin", "volume_level", "temperature", "percentage"] { if let v = data[k] as? Double { a[k] = .n(v) } }
        attr = a
    }
}

extension JSONValue: Equatable {
    static func == (a: JSONValue, b: JSONValue) -> Bool {
        switch (a, b) {
        case (.s(let x), .s(let y)): return x == y
        case (.n(let x), .n(let y)): return x == y
        case (.b(let x), .b(let y)): return x == y
        case (.null, .null): return true
        case (.a(let x), .a(let y)): return x == y
        case (.o(let x), .o(let y)): return x == y
        default: return false
        }
    }
}

struct HAStandard: Codable, Equatable {
    var lys: [String]?
    var musikk: String?
}

/// Tilstand for noe som hentes gjennom Edge-funksjonen (Home Assistant, julegavearket)
enum Kobling<T: Equatable>: Equatable {
    case henter
    case ikkeOppsatt
    case feil(String)
    case klar(T)
}

/// Kalenderlageret lånt ut til lesingen i bakgrunnen (EventKit tåler å bli lest fra en annen tråd)
private struct KalenderLan: @unchecked Sendable { let kilde: EKEventStore; let kalendere: [EKCalendar] }

struct Hendelse: Identifiable, Equatable {
    var id: String
    var tittel: String
    var start: Date
    var slutt: Date
    var heldag: Bool
    var farge: Color
    var kalender: String

    /// Alt som overlapper dagen, ikke bare det som starter den dagen: en ferie over flere dager står på alle dagene.
    func gjelder(_ dag: Date, kalender k: Calendar = .current) -> Bool {
        let fra = k.startOfDay(for: dag)
        let til = k.date(byAdding: .day, value: 1, to: fra) ?? fra
        return start < til && (slutt > fra || start >= fra)
    }
    /// Startet før denne dagen
    func starterFor(_ dag: Date) -> Bool { start < Calendar.current.startOfDay(for: dag) }
    /// Nattevakt på dag to som allerede står på dagen den starter (Tor 27.12.2026)
    func nattRest(_ dag: Date) -> Bool {
        starterFor(dag) && start >= Calendar.current.startOfDay(for: Date()) && slutt.timeIntervalSince(start) < 86_400
    }
    /// Heldagshendelse, eller en avtale som dekker hele denne dagen
    func heleDagen(_ dag: Date) -> Bool {
        let fra = Calendar.current.startOfDay(for: dag)
        let til = Calendar.current.date(byAdding: .day, value: 1, to: fra) ?? fra
        return heldag || (start <= fra && slutt >= til)
    }
}

@MainActor
final class MacData: ObservableObject {
    static let shared = MacData()

    /// Ved utlogging: sparesaldo, julegaver, gjøremål og lys skal ikke bli stående på skjermen
    /// `beholdKo`: innloggingen gikk ut av seg selv. Avkryssingene som ikke er sendt, venter til han er inne igjen (29.12.2026).
    func tom(beholdKo: Bool = false) { angreOppgave = nil; if !beholdKo { ventendeFullfor = [] }; oppgaver = []; sparing = .henter; jul = .henter; ha = .henter; sparemal = []; sparemalLest = false; festede = Festede() }

    @Published var oppgaver: [Oppgave] = []
    /// iPad-veggen viser alle gjøremål med frist i dag eller før, ikke bare prosjektet hjem (Tor 27.12.2026)
    var alleIDag: Bool { alleIDagTeller > 0 }
    /// Så mange visninger som trenger det nå
    var alleIDagTeller = 0
    @Published var festede = Festede()
    @Published var sparing: Kobling<SparingData> = .henter
    @Published var sparemal: [Sparemal] = []
    @Published var jul: Kobling<[JulegaveRad]> = .henter
    @Published var ha: Kobling<[HAEntitet]> = .henter
    @Published var haStandard = HAStandard()
    @Published var hendelser: [Hendelse] = []
    @Published var kalenderTilgang: Bool?
    @Published var melding: String?

    private let es = EKEventStore()
    private var kalenderNr = 0

    // MARK: Henting

    /// `alt`: Mac og iPad-veggen henter alt. iPhone henter bare innstillinger og gjøremål (antallet står i lista);
    /// sparing, julegaver, Huset og kalenderen hentes når siden åpnes (kodegjennomgang 21.12.2026, gk-hjem-23).
    /// Julegavearket (Google) og sparingen hentes høyst hvert 5. minutt, Home Assistant hvert gang (gk-hjem-07).
    /// `trykk`: Tor trykket selv på Oppdater – da hentes Home Assistant alltid (kontroll 22.12.2026).
    func lastAlt(alt: Bool = true, trykk: Bool = false) async {
        guard API.shared.isLoggedIn else { return }
        await lastInnstillinger()
        guard alt else { await lastOppgaver(); return }
        let tregt = Date().timeIntervalSince(sistTreg) > 300
        if tregt { sistTreg = Date() }
        async let a: Void = lastOppgaver()
        async let b: Void = lastTreg(tregt)
        // Home Assistant høyst hvert minutt i de faste rundene (før hvert 20. sekund på Mac, yt-hjem-2). Etter et trykk
        // på en bryter henter visningene status selv.
        let haNa = trykk || Date().timeIntervalSince(sistHA) >= 55
        if haNa { sistHA = Date() }
        async let c: Void = lastHAHvis(haNa)
        async let e: Void = lastKalender()
        _ = await (a, b, c, e)
    }
    private var sistTreg = Date.distantPast
    private var sistHA = Date.distantPast
    private func lastHAHvis(_ ja: Bool) async { if ja { await lastHA() } }
    private func lastTreg(_ ja: Bool) async {
        guard ja else { return }
        await lastSparing()
        await lastJul()
    }

    /// Sparemålene er lest fra serveren minst én gang (tom liste betyr da at det ikke finnes noen)
    @Published private(set) var sparemalLest = false

    func lastInnstillinger() async {
        do { try await hentInnstillinger() } catch {
            if !erAvbrutt(error), !(error is URLError) { Feillogg.logg("innstillinger.hent", hjemFeilkode(error), feil: error) }
        }
    }

    private func hentInnstillinger() async throws {
        let rader = try await API.shared.hent([Innstilling].self, "hjem_innstillinger", query: [
            URLQueryItem(name: "select", value: "*"),
            URLQueryItem(name: "id", value: "in.(festede_oppgaver,ha-standard,sparemal)"),
        ])
        var lest = true
        for r in rader {
            switch r.id {
            case "festede_oppgaver": if let f = r.data.som(Festede.self), f != festede { festede = f }
            case "ha-standard": if let s = r.data.som(HAStandard.self), s != haStandard { haStandard = s }
            case "sparemal":
                if let m = r.data.som(SparemalListe.self) {
                    lastetSparemal = m.mal
                    if m.mal != sparemal { sparemal = m.mal }
                } else { lest = false }
            default: break
            }
        }
        // Raden finnes, men er i en form denne versjonen ikke kjenner: da skal den ikke skrives over
        if sparemalLest != lest { sparemalLest = lest }
    }

    /// Feilkoden som alt er vist for gjøremålene. nil når siste henting gikk bra.
    private var oppgaverFeil: String?

    /// `paaNytt`: «Prøv igjen» i banneret. Feiler det igjen, vises banneret igjen.
    func lastOppgaver(paaNytt: Bool = false) async {
        if paaNytt { oppgaverFeil = nil }
        var deler: [String] = []
        if !festede.ids.isEmpty {
            deler.append("id.in.(" + festede.ids.map { "\"\($0.replacingOccurrences(of: "\"", with: ""))\"" }.joined(separator: ",") + ")")
        }
        if alleIDag {
            deler.append("and(d.lte.\(Dato.idag),or(e.is.null,next.is.null,next.lte.\(Dato.idag)))")
        } else if festede.hjem != false {
            // Et gjentakende gjøremål står ferdig til neste dato (`next`), som i Gjøreliste. Uten den sjekken kom det tilbake
            // ved neste henting etter avkryssing og kunne føres to ganger (kontroll 22.12.2026)
            deler.append("and(p.eq.hjem,d.lte.\(Dato.idag),or(e.is.null,next.is.null,next.lte.\(Dato.idag)))")
        }
        // Avkryssinger som ikke rakk fram før appen ble lukket eller mistet nettet, sendes først (fl-hjem-01)
        for id in ventendeFullfor where id != angreOppgave?.id { await sendFullforing(id: id, tittel: nil) }
        guard !deler.isEmpty else { oppgaver = []; return }
        do {
            let hentet = try await API.shared.hent([Oppgave].self, "tasks", query: [
                URLQueryItem(name: "select", value: "id,t,p,d,dropped,next,snooze"),
                URLQueryItem(name: "done", value: "eq.false"),
                URLQueryItem(name: "or", value: "(" + deler.joined(separator: ",") + ")"),
                URLQueryItem(name: "order", value: "d.asc.nullslast"),
            ])
            // Leses ETTER hentingen: krysset han av mens den gikk, kom raden tilbake på skjermen (kontroll 22.12.2026)
            let skjult = Set(ventendeFullfor)
            let o = Oppgave.fontenenForst(hentet.filter { $0.dropped != true && !skjult.contains($0.id) })   // det som står i angre-vinduet, kommer ikke tilbake
            if o != oppgaver { withAnimation(.snappy) { oppgaver = o } }
            oppgaverFeil = nil
        } catch {
            // Uten nett står det alt øverst på skjermen. Andre feil vises én gang, ikke ved hver henting.
            if erAvbrutt(error) || error is URLError { return }
            if case APIError.notLoggedIn = error { return }
            let kode = hjemFeilkode(error)
            guard kode != oppgaverFeil else { return }
            oppgaverFeil = kode
            feil("Gjøremål", error, sted: "gjoremal.hent") { await MacData.shared.lastOppgaver(paaNytt: true) }
        }
    }

    /// Alle åpne oppgaver i gjørelista (for å feste dem på huben)
    func alleApneOppgaver() async throws -> [Oppgave] {
        Oppgave.fontenenForst(try await API.shared.hent([Oppgave].self, "tasks", query: [
            URLQueryItem(name: "select", value: "id,t,p,d,dropped,next,snooze"),
            URLQueryItem(name: "done", value: "eq.false"),
            URLQueryItem(name: "dropped", value: "is.false"),
            URLQueryItem(name: "order", value: "d.asc.nullslast"),
            URLQueryItem(name: "limit", value: "500"),
        ]))
    }

    /// Teksten på en feilside: hva som skjedde og feilkoden. Lagres i app_feil, så Claude finner den igjen.
    private func henteFeil(_ tjeneste: String, _ error: Error, sted: String) -> String {
        let tekst = "\(hjemFeiltekst(error)) (\(hjemFeilkode(error)))"
        Feillogg.logg(sted, "\(tjeneste): \(tekst)", feil: error)
        return tekst
    }

    func lastSparing() async {
        do {
            let d = try await API.shared.rest("POST", "rpc/hjem_sparing", body: try JSONSerialization.data(withJSONObject: ["uker": 52]))
            let s = try JSONDecoder().decode(SparingData.self, from: d)
            if sparing != .klar(s) { sparing = .klar(s) }
        } catch {
            if case .klar = sparing { return }   // behold siste kjente tall uten nett
            if erAvbrutt(error) { sistTreg = .distantPast; return }   // avbrutt: hentes ved neste runde, ingen feil
            sparing = .feil(henteFeil("Sparing", error, sted: "sparing.hent"))
        }
    }

    func lastHA() async {
        do {
            let d = try await API.shared.funksjon("ha-status")
            struct Svar: Decodable { var entiteter: [HAEntitet]?; var ikkeOppsatt: Bool?; var bil: Bilenheter? }
            let s = try JSONDecoder().decode(Svar.self, from: d)
            if s.ikkeOppsatt == true { ha = .ikkeOppsatt; return }
            if s.bil != bilenheter { bilenheter = s.bil }
            let ny = Kobling.klar(s.entiteter ?? [])
            if ny != ha { ha = ny }
        } catch {
            if case .klar = ha { return }
            if erAvbrutt(error) { sistHA = .distantPast; return }   // avbrutt: hentes ved neste runde, ingen feil
            ha = .feil(henteFeil("Home Assistant", error, sted: "ha.hent"))
        }
    }

    func lastJul() async {
        do {
            let d = try await API.shared.funksjon("julegaver")
            struct Svar: Decodable { var verdier: [[String]]?; var ikkeOppsatt: Bool?; var feil: String? }
            let s = try JSONDecoder().decode(Svar.self, from: d)
            if s.ikkeOppsatt == true { jul = .ikkeOppsatt; return }
            if let f = s.feil {
                if case .klar = jul { return }
                jul = .feil(henteFeil("Julegavearket", APIError.http(0, f), sted: "julegaver.hent")); return
            }
            let ny = Kobling.klar(Self.tolkJul(s.verdier ?? []))
            if ny != jul { jul = ny }
        } catch {
            if case .klar = jul { return }
            if erAvbrutt(error) { sistTreg = .distantPast; return }   // avbrutt: hentes ved neste runde, ingen feil
            jul = .feil(henteFeil("Julegavearket", error, sted: "julegaver.hent"))
        }
    }

    /// Arket har én gruppe per tre kolonner: navn, gave, kjøpt (samme tolkning som nettsiden)
    static func tolkJul(_ v: [[String]]) -> [JulegaveRad] {
        guard let hode = v.first else { return [] }
        var ut: [JulegaveRad] = []
        for g in stride(from: 0, to: hode.count, by: 3) {
            let gruppe = hode[g]
            guard !gruppe.isEmpty else { continue }
            for r in 1..<max(1, v.count) {
                let rad = v[r]
                let celle = { (i: Int) -> String in i < rad.count ? rad[i] : "" }
                let navn = celle(g)
                guard !navn.isEmpty else { continue }
                ut.append(JulegaveRad(gruppe: gruppe, navn: navn, gave: celle(g + 1),
                                      kjopt: !celle(g + 2).trimmingCharacters(in: .whitespaces).isEmpty, rad: r + 1, kol: g + 3))
            }
        }
        return ut
    }

    func lastKalender() async {
        if EKEventStore.authorizationStatus(for: .event) == .notDetermined {
            _ = try? await es.requestFullAccessToEvents()
        }
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else { kalenderTilgang = false; return }
        kalenderTilgang = true
        let start = Calendar.current.startOfDay(for: Date())
        let slutt = Calendar.current.date(byAdding: .day, value: 7, to: start)!
        let skjult = Set(UserDefaults.standard.stringArray(forKey: "skjulteKalendere") ?? [])
        let valgt = es.calendars(for: .event).filter { !skjult.contains($0.calendarIdentifier) }
        guard !valgt.isEmpty else { kalenderNr += 1; hendelser = []; return }
        // Selve lesingen går utenfor hovedtråden, så veggen og Mac-vinduet ikke stopper opp mens kalenderen leses (yt-hjem-3).
        // Kommer to hentinger tett på hverandre, brukes bare den siste.
        kalenderNr += 1
        let nr = kalenderNr
        let lan = KalenderLan(kilde: es, kalendere: valgt)
        let ny = await Task.detached(priority: .userInitiated) { () -> [Hendelse] in
            let pred = lan.kilde.predicateForEvents(withStart: start, end: slutt, calendars: lan.kalendere)
            return lan.kilde.events(matching: pred)
                .filter { $0.endDate > Date() || $0.isAllDay }
                .sorted { ($0.startDate, $0.isAllDay ? 0 : 1) < ($1.startDate, $1.isAllDay ? 0 : 1) }
                .map { Hendelse(id: ($0.eventIdentifier ?? UUID().uuidString) + $0.startDate.description, tittel: $0.title ?? "",
                                start: $0.startDate, slutt: $0.endDate, heldag: $0.isAllDay,
                                farge: Color(cgColor: $0.calendar.cgColor), kalender: $0.calendar.title) }
        }.value
        guard nr == kalenderNr else { return }
        if ny != hendelser { hendelser = ny }
    }

    var kalendere: [EKCalendar] {
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else { return [] }
        return es.calendars(for: .event).sorted { $0.title < $1.title }
    }

    // MARK: Gjøremål

    /// Krysser av som i Gjøreliste (rpc hjem_fullfor_oppgave): et gjentakende gjøremål flyttes til neste dato og får
    /// dagen i loggen (poengene telles av den), andre settes ferdig. Før ble alt satt done, og gjentakende gjøremål
    /// ble borte for alltid (kodegjennomgang 21.12.2026, gk-hjem-01).
    ///
    /// Angre i boblen nederst (Tor: handle direkte, angre i boblen – «en vanlig dag» 22.12.2026, fl-hjem-01): raden tas
    /// bort med en gang, og avkryssingen sendes først når boblen har stått i 6 sekunder, når en ny avkryssing tar over,
    /// eller når appen går i bakgrunnen. Angre legger raden tilbake uten nettkall – så datoen på et gjentakende
    /// gjøremål er aldri flyttet. Lukkes appen i mellomtiden, sendes avkryssingen ved neste start (huskes på enheten).
    func fullfor(_ o: Oppgave) async {
        let forrige = angreOppgave
        withAnimation(.snappy) { oppgaver.removeAll { $0.id == o.id }; angreOppgave = o }
        if !ventendeFullfor.contains(o.id) {
            ventendeFullfor.append(o.id)
            fullforNokler[o.id] = UUID().uuidString.lowercased() + "|" + Dato.iso()
        }
        if let forrige, forrige.id != o.id { Task { await sendFullforing(forrige) } }
        try? await Task.sleep(for: .seconds(6))
        guard angreOppgave?.id == o.id else { return }   // angret, eller en ny avkryssing har tatt over
        await sendFullforing(o)
    }

    /// Gjøremålet som nettopp ble krysset av; angre-boblen vises mens det står her.
    @Published var angreOppgave: Oppgave?
    /// Avkryssinger som ikke har nådd databasen ennå (den i angre-boblen er med), husket på enheten
    private var ventendeFullfor: [String] {
        get { UserDefaults.standard.stringArray(forKey: "hjem.ventendeFullforinger") ?? [] }
        set {
            UserDefaults.standard.set(newValue, forKey: "hjem.ventendeFullforinger")
            fullforNokler = fullforNokler.filter { newValue.contains($0.key) }
        }
    }
    /// «nøkkel|tidspunkt» for hver avkryssing. Kom den fram uten at svaret kom tilbake (appen gikk i bakgrunnen), kjenner
    /// databasen igjen nøkkelen når den sendes på nytt, og dagen er den han krysset av på (kontroll 22.12.2026).
    private var fullforNokler: [String: String] {
        get { UserDefaults.standard.dictionary(forKey: "hjem.fullforNokler") as? [String: String] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: "hjem.fullforNokler") }
    }
    /// Avkryssinger som ikke er sendt – til valgboksen før utlogging
    var antallVenter: Int { ventendeFullfor.count }
    /// Sender alle avkryssingene som venter, også den i angre-boblen, og sier om alle kom fram. Brukes før utlogging.
    func sendForUtlogging() async -> Bool {
        while !fullforSendes.isEmpty { try? await Task.sleep(for: .milliseconds(100)) }   // en sending som alt pågår
        await fullforVentende()
        for id in ventendeFullfor { await sendFullforing(id: id, tittel: nil) }
        return ventendeFullfor.isEmpty
    }
    /// Avkryssinger som sendes akkurat nå: samme gjøremål sendes aldri to ganger samtidig (et gjentakende ville fått
    /// dagen to ganger i loggen)
    private var fullforSendes = Set<String>()

    func angreFullfor() {
        guard let o = angreOppgave else { return }
        ventendeFullfor.removeAll { $0 == o.id }
        withAnimation(.snappy) {
            angreOppgave = nil
            if !oppgaver.contains(where: { $0.id == o.id }) {
                oppgaver.append(o)
                oppgaver.sort { ($0.d ?? "9") < ($1.d ?? "9") }
            }
        }
    }

    /// Sender avkryssingen som står i angre-vinduet nå (appen går i bakgrunnen eller avsluttes).
    func fullforVentende() async {
        if let o = angreOppgave { await sendFullforing(o) }
    }

    private func sendFullforing(_ o: Oppgave) async {
        if angreOppgave?.id == o.id { withAnimation(.snappy) { angreOppgave = nil } }
        await sendFullforing(id: o.id, tittel: o.t)
    }

    private func sendFullforing(id: String, tittel: String?, nokkel: String? = nil) async {
        guard fullforSendes.insert(id).inserted else { return }
        defer { fullforSendes.remove(id) }
        let merke = nokkel ?? fullforNokler[id]
        do {
            var felter = ["p_id": id]
            if let d = merke?.split(separator: "|"), d.count == 2 { felter["p_nokkel"] = String(d[0]); felter["p_tid"] = String(d[1]) }
            let body = try JSONSerialization.data(withJSONObject: felter)
            _ = try await API.shared.rest("POST", "rpc/hjem_fullfor_oppgave", body: body)
            ventendeFullfor.removeAll { $0 == id }
            if let tittel { melding = "«\(tittel)» er krysset av i gjørelista." }
        } catch is CancellationError {
            // Avbrutt: avkryssingen står igjen på enheten og sendes ved neste henting
        } catch is URLError {
            // Uten nett: avkryssingen står igjen på enheten og sendes ved neste henting
        } catch {
            // Serveren nede et øyeblikk (408, 429, 5xx) eller innloggingen utløpt: behold avkryssingen på enheten og
            // prøv igjen, i stedet for å la gjøremålet komme tilbake som åpent (feiljakt 23.12.2026)
            var behold = false
            if case APIError.notLoggedIn = error { behold = true }
            if case APIError.http(let kode, _) = error, kode == 401 || kode == 408 || kode == 429 || kode >= 500 { behold = true }
            if !behold { ventendeFullfor.removeAll { $0 == id } }
            feil("Gjørelista", error, sted: "gjoremal.fullfor") { await MacData.shared.sendFullforing(id: id, tittel: tittel, nokkel: merke) }
            if !behold { await lastOppgaver() }
        }
    }

    /// Feil vises i banneret øverst (iPhone og Mac) med «Prøv igjen», og lagres i app_feil (gk-hjem-02: før sto de
    /// bare i en grå linje på Mac, og ikke i det hele tatt på iPhone).
    func feil(_ tjeneste: String, _ error: Error, sted: String, prov: (@MainActor () async -> Void)? = nil) {
        Store.shared.visFeil(tjeneste, hjemFeiltekst(error), error, sted: sted, prov: prov)
    }

    /// Leser det som ligger på serveren rett før lagring, så en endring fra en annen enhet (eller Elisabeth) ikke
    /// skrives over av en gammel kopi (kodegjennomgang 21.12.2026, gk-hjem-06).
    func fest(_ id: String, _ pa: Bool) async {
        await lastInnstillinger()
        var f = festede
        if pa { if !f.ids.contains(id) { f.ids.append(id) } } else { f.ids.removeAll { $0 == id } }
        festede = f
        await lagreInnstilling("festede_oppgaver", try? JSONEncoder().encode(f))
        await lastOppgaver()
    }

    func visHjemOppgaver(_ pa: Bool) async {
        await lastInnstillinger()
        festede.hjem = pa
        await lagreInnstilling("festede_oppgaver", try? JSONEncoder().encode(festede))
        await lastOppgaver()
    }

    // MARK: Sparing

    /// Det som sist ble lest fra serveren – grunnlaget for å se hva denne enheten har endret.
    private var lastetSparemal: [Sparemal] = []

    /// Lagrer bare det denne enheten har endret (nye, endrede og slettede mål), lagt oppå det som ligger på
    /// serveren nå. Før ble hele den lokale lista skrevet, og andres endringer forsvant (gk-hjem-06).
    func lagreSparemal(_ m: [Sparemal]) async {
        // Aldri lest fra serveren: da ville det nye målet blitt skrevet over alle de andre
        if !sparemalLest {
            do { try await hentInnstillinger() } catch {
                feil("Sparing", error, sted: "sparemal.les") { await MacData.shared.lagreSparemal(m) }
                return
            }
            guard sparemalLest else { feil("Sparing", APIError.http(0, "Sparemålene lot seg ikke lese. Oppdater Hjemme."), sted: "sparemal.les"); return }
            let har = Set(m.map(\.id))
            await lagreSparemal(lastetSparemal.filter { !har.contains($0.id) } + m)
            return
        }
        let grunnlag = lastetSparemal
        sparemal = m
        await lastInnstillinger()
        let slettet = Set(grunnlag.map(\.id)).subtracting(m.map(\.id))
        let endret = m.filter { ny in grunnlag.first { $0.id == ny.id } != ny }
        var ut = sparemal.filter { !slettet.contains($0.id) }
        for e in endret {
            if let i = ut.firstIndex(where: { $0.id == e.id }) { ut[i] = e }
            else if let plass = m.firstIndex(where: { $0.id == e.id }) { ut.insert(e, at: min(plass, ut.count)) }
        }
        sparemal = ut
        lastetSparemal = ut
        await lagreInnstilling("sparemal", try? JSONEncoder().encode(SparemalListe(mal: ut)))
    }

    /// Satt i seks sekunder etter at et sparemål er slettet (angre-boble, Tor 1.12.2026).
    @Published var angreSparemal: SlettetSparemal?

    /// Sletter med en gang og viser angre-boblen; «Angre» legger målet tilbake på samme plass (designgjennomgangen 20.12.2026).
    func slettSparemal(_ m: Sparemal) async {
        guard let i = sparemal.firstIndex(where: { $0.id == m.id }) else { return }
        var l = sparemal
        l.remove(at: i)
        withAnimation(.snappy) { angreSparemal = SlettetSparemal(mal: m, plass: i) }
        await lagreSparemal(l)
        try? await Task.sleep(for: .seconds(6))
        if angreSparemal?.mal.id == m.id { withAnimation(.snappy) { angreSparemal = nil } }
    }

    func angreSlettSparemal() async {
        guard let a = angreSparemal else { return }
        withAnimation(.snappy) { angreSparemal = nil }
        var l = sparemal
        guard !l.contains(where: { $0.id == a.mal.id }) else { return }
        l.insert(a.mal, at: min(a.plass, l.count))
        await lagreSparemal(l)
    }

    /// Hvor mye kontoen (eller alle) har økt per måned de siste ca. tre månedene
    func trend(_ konto: String) -> Double {
        guard case .klar(let s) = sparing, s.historikk.count >= 2 else { return 0 }
        let h = s.historikk
        let siste = h[h.count - 1], tidl = h[max(0, h.count - 14)]
        let verdi = { (p: SparingData.Punkt) in konto == "alle" ? p.sum : (p.kontoer?[konto] ?? 0) }
        let dager = max(1, siste.dag.timeIntervalSince(tidl.dag) / 86400)
        return (verdi(siste) - verdi(tidl)) / dager * 30.44
    }

    func saldo(_ konto: String) -> Double {
        guard case .klar(let s) = sparing else { return 0 }
        return konto == "alle" ? s.total : (s.kontoer.first { $0.id == konto }?.saldo ?? 0)
    }

    // MARK: Julegaver

    /// Sender navnet med, så serveren sjekker at raden fortsatt er den samme før den skriver (gk-hjem-03: arket kan
    /// ha endret seg siden det ble lastet, og avkrysningen havnet på feil gave).
    func julKjopt(_ r: JulegaveRad, _ kjopt: Bool) async {
        if case .klar(var l) = jul, let i = l.firstIndex(of: r) {
            l[i].kjopt = kjopt
            withAnimation(.snappy) { jul = .klar(l) }
        }
        do {
            let d = try await API.shared.funksjon("julegave-kjopt", ["rad": r.rad, "kol": r.kol, "kjopt": kjopt, "navn": r.navn])
            struct Svar: Decodable { var endret: Bool?; var feil: String? }
            let svar = try? JSONDecoder().decode(Svar.self, from: d)
            // Arket kan svare med en feil selv om kallet gikk bra: før sto krysset der som om det var lagret (kontroll 22.12.2026)
            if let f = svar?.feil { throw APIError.http(0, f) }
            if svar?.endret == true {
                await lastJul()
                Store.shared.visFeil("Julegavearket", "Arket har endret seg. Lista er lastet på nytt – kryss av igjen.",
                                     NSError(domain: "Julegavearket", code: 409), sted: "julegaver.endret")
            }
        } catch {
            feil("Julegavearket", error, sted: "julegaver.kjopt") { await MacData.shared.julKjopt(r, kjopt) }
            await lastJul()
        }
    }

    // MARK: Home Assistant

    func e(_ id: String?) -> HAEntitet? {
        guard let id, case .klar(let l) = ha else { return nil }
        return l.first { $0.id == id }
    }

    var alle: [HAEntitet] { if case .klar(let l) = ha { return l }; return [] }

    var lys: [HAEntitet] {
        let std = haStandard.lys ?? []
        if !std.isEmpty { return std.compactMap { e($0) } }
        return alle.filter { $0.domene == "light" && !$0.utilgjengelig }
    }
    var stovsuger: HAEntitet? { alle.first { $0.domene == "vacuum" } }
    /// Bilen slik serveren har satt den opp (hjem_server). Appen gjetter aldri: Home Assistant har flere climate for bilen, og bare
    /// én kan slås på (app_feil 28.12.2026)
    struct Bilenheter: Decodable, Equatable { var klima: String; var batteri: String? }
    @Published private(set) var bilenheter: Bilenheter?
    var tesla: HAEntitet? { e(bilenheter?.klima) }
    var teslaBatteri: HAEntitet? { e(bilenheter?.batteri) }

    /// Varmen i bilen. En skjerm som er meldt inn, signerer kommandoen; de andre går den gamle veien til den stenges.
    /// Feiler den signerte, prøves aldri den gamle etterpå.
    func varmBilen(_ på: Bool) async {
        guard let t = tesla else { return }
        if Bilnøkkel.shared.godkjent {
            func si(_ tekst: String) { Store.shared.visFeil("Bilen", tekst, NSError(domain: "Bilen", code: 0, userInfo: [NSLocalizedDescriptionKey: tekst]), sted: "bil.varme") }
            do {
                let svar = try await Bilnøkkel.shared.kall(på ? "klimaPaa" : "klimaAv", flis: true)
                if let s = svar["tilstand"] as? String { settLokalt(t.id, state: s) } else if svar["svar"] as? String == "Svarer ikke" { si("Bilen svarer ikke") }
            } catch let f as RNHandlinger.Feil { si(f.tekst) } catch let f as RNHandlinger.Ukjent { si(f.tekst) } catch { si(hjemFeiltekst(error)) }
            try? await Task.sleep(for: .seconds(3))
            await lastHA()
            return
        }
        await haKall("climate", på ? "turn_on" : "turn_off", ["entity_id": t.id], oppdaterEtter: 3)
    }
    var musikk: HAEntitet? { e(haStandard.musikk) ?? alle.first { $0.domene == "media_player" && !$0.utilgjengelig } }
    var hoyttalere: [HAEntitet] { alle.filter { $0.domene == "media_player" && !$0.utilgjengelig } }
    var lydbok: HAEntitet? { e("script.lydbok") }

    func haKall(_ domene: String, _ tjeneste: String, _ data: [String: Any], oppdaterEtter: Double = 1.2) async {
        do {
            try await API.shared.funksjon("ha-tjeneste", ["domene": domene, "tjeneste": tjeneste, "data": data])
            try? await Task.sleep(for: .seconds(oppdaterEtter))
            await lastHA()
        } catch {
            feil("Home Assistant", error, sted: "ha.\(domene).\(tjeneste)") {
                await MacData.shared.haKall(domene, tjeneste, data, oppdaterEtter: oppdaterEtter)
            }
            await lastHA()   // tilbake til det Home Assistant faktisk står i – før ble den lokale endringen stående
        }
    }

    /// Viser endringen med en gang, før Home Assistant har svart
    func settLokalt(_ id: String, state: String) {
        guard case .klar(var l) = ha, let i = l.firstIndex(where: { $0.id == id }) else { return }
        l[i].state = state
        ha = .klar(l)
    }

    /// Det en skyvebryter gjør, vises med en gang

    private func settLys(_ id: String, på: Bool) async {
        settLokalt(id, state: på ? "on" : "off")
        await haKall("light", på ? "turn_on" : "turn_off", ["entity_id": id], oppdaterEtter: 0.8)
    }
    func veksleLys(_ x: HAEntitet) async {
        // Sier hva lyset skal bli, ikke «veksle»: var tilstanden på skjermen gammel, gikk lyset motsatt vei
        let av = x.state == "on"
        #if os(iOS)
        SwiftGjort.shared.meld("hus.lys", av ? "Lyset er slått av" : "Lyset er tent") { [weak self] in Task { await self?.settLys(x.id, på: av) } }
        #endif
        await settLys(x.id, på: !av)
    }

    func alleLysAv() async {
        let pa = lys.filter { $0.state == "on" }
        for x in pa { settLokalt(x.id, state: "off") }
        guard !pa.isEmpty else { return }
        #if os(iOS)
        SwiftGjort.shared.meld("hus.lysAv", "Alle lysene er slått av") { [weak self] in Task { for x in pa { await self?.settLys(x.id, på: true) } } }
        #endif
        await haKall("light", "turn_off", ["entity_id": pa.map(\.id)])
    }

    func lydbok(_ handling: String) async {
        await haKall("script", "turn_on", ["entity_id": "script.lydbok", "variables": ["handling": handling]], oppdaterEtter: 2)
    }

    // MARK: Felles

    func lagreInnstilling(_ id: String, _ data: Data?) async {
        guard let data, let obj = try? JSONSerialization.jsonObject(with: data) else { return }
        do {
            let body = try JSONSerialization.data(withJSONObject: ["id": id, "data": obj, "updated_at": Dato.iso()])
            try await API.shared.rest("POST", "hjem_innstillinger", query: [URLQueryItem(name: "on_conflict", value: "id")],
                                      body: body, prefer: "resolution=merge-duplicates,return=minimal")
        } catch {
            feil("Lagring", error, sted: "innstilling.\(id)") { await MacData.shared.lagreInnstilling(id, data) }
        }
    }
}

enum Penger {
    static func kr(_ v: Double) -> String { v.formatted(.number.precision(.fractionLength(0)).locale(Dato.norsk)) + " kr" }
    static func kort(_ v: Double) -> String {
        abs(v) >= 1_000_000 ? (v / 1_000_000).formatted(.number.precision(.fractionLength(1)).locale(Dato.norsk)) + " mill"
            : abs(v) >= 10_000 ? "\(Int((v / 1000).rounded()))k" : v.formatted(.number.precision(.fractionLength(0)).locale(Dato.norsk))
    }
}
