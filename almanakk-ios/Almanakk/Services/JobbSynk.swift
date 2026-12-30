import Foundation
import Security

#if os(iOS)
// Bare iPhone: Jobb-appen finnes bare der. Mac-appen ser detaljene i notatene til hendelsen.

/// Lagrer detaljene om vaktene fra Jobb-appen i selve hendelsen i jobbkalenderen (Tor 7.12.2026).
/// Detaljene står i notatfeltet mellom to merkelinjer, under det som ellers står der. Bare den delen
/// endres, så egne notater blir stående. Er vakta endret i TPO og ikke merket «Sett» i Jobb, står det
/// øverst i den delen. Da ser du det også på Mac, i Brev og i Google Kalender.
/// Gratis og uten server: Jobb → delt nøkkelring på telefonen → Almanakk → din egen Google-kalender.
@MainActor
final class JobbSynk {
    static let shared = JobbSynk()

    static let startMerke = "––– Fra Jobb –––"
    static let sluttMerke = "––– slutt Jobb –––"

    /// Jobbkalenderen er kalenderen med «jobb» i navnet (samme regel som «Se i Jobb»)
    static func erJobb(_ navn: String) -> Bool { navn.range(of: "jobb", options: .caseInsensitive) != nil }

    /// Det som er skrevet (eller prøvd) i denne økta, så samme tekst ikke sendes om og om igjen
    private var sendt: [String: String] = [:]
    private var kjører = false

    /// `jobb` er detaljene WidgetBridge alt har lest fra nøkkelringen (leses ikke én gang til her)
    func kjør(_ store: CalendarStore, jobb: JobbDetaljer?) {
        brukSvarFraJobb(store)
        guard !kjører, let jobb else { return }
        let jobbKal = store.calendars.filter { Self.erJobb($0.name) && $0.writable && !$0.erAnnens }
        guard !jobbKal.isEmpty else { return }
        let keys = Set(jobbKal.map(\.id))

        let idag = CalendarMath.cal.startOfDay(for: Date())
        let fra = CalendarMath.add(.day, -1, to: idag)
        let til = CalendarMath.add(.day, 62, to: idag)
        var sett = Set<String>()
        var jobber: [(CalEvent, GCalendar, String, String?)] = []
        // Dagene Jobb har vakter for: bare der vet vi at en vakt er borte fra TPO
        let dekket = jobb.vakter.map(\.start).min().flatMap { a in
            jobb.vakter.map(\.slutt).max().map { b in CalendarMath.cal.startOfDay(for: a)..<CalendarMath.add(.day, 1, to: CalendarMath.cal.startOfDay(for: b)) }
        }
        // Endringer Tor har avvist på vakta (Godta/Avvis i hendelseskortet, Tor 18.12.2026). Merket står i
        // notatet, så det virker også fra Mac. Jobb får dem via nøkkelringen og regner dem som sett.
        var avvist: [String: Date] = [:]
        // Dagene i vinduet der jobbkalenderen har hendelser: bare der vet vi at et merke som mangler, er tatt bort
        var lesteDager = Set<String>()
        let dagF = DateFormatter(); dagF.dateFormat = "yyyy-MM-dd"; dagF.timeZone = TimeZone(identifier: "Europe/Oslo")
        for (dag, liste) in store.byDay where dag >= fra && dag < til {
            for e in liste where keys.contains(e.calendarKey) {
                lesteDager.insert(dagF.string(from: e.start))
                for a in JobbNotat.avvist(e.notes ?? "") { avvist[a.nokkel] = a.tid }
            }
        }
        JobbKvitteringLager.skriv(avvist, lesteDager: lesteDager)
        let avvistNokler = Set(avvist.keys)
        for (dag, liste) in store.byDay where dag >= fra && dag < til {
            for e in liste where keys.contains(e.calendarKey) && !e.allDay && sett.insert(e.id).inserted {
                guard let kal = store.calendar(e.calendarKey) else { continue }
                let ny: String
                var nyBlokk: String?   // nil = delen tas bort
                if let t = jobb.treff(start: e.start, end: e.end, avvist: avvistNokler) {
                    let forslag = jobb.forslag(start: e.start, end: e.end, avvist: avvistNokler)
                    let b = Self.blokk(t.linjer, t.avvik, forslag: forslag)
                    nyBlokk = b
                    ny = Self.flett(e.notes, blokk: b)
                } else if let dekket, dekket.contains(e.start), (e.notes ?? "").contains(Self.startMerke) {
                    // Vakta er borte fra TPO: ta bort «Fra Jobb»-delen, egne notater blir stående (gjennomgang 12.12.2026)
                    ny = Self.utenBlokk(e.notes)
                } else {
                    continue
                }
                guard ny != (e.notes ?? ""), sendt[e.id] != ny else { continue }
                jobber.append((e, kal, ny, nyBlokk))
            }
        }
        guard !jobber.isEmpty else { return }
        kjører = true
        Task {
            // Noen få om gangen, med pause mellom, så Google ikke stopper oss («Quota exceeded», Tor 7.12.2026).
            // Resten tas neste gang kalenderen oppdateres.
            for (e, kal, ny, blokk) in jobber.prefix(8) {
                do {
                    // Notatet leses fra Google rett før det skrives: kalenderen her kan være fra i går (oppstart fra disk),
                    // og da skrev vi over notater Tor nettopp hadde lagt inn på Mac (kontroll 22.12.2026)
                    let naa = try await GoogleCalendarAPI.get(e.eventID, in: kal).event.notes
                    let tekst = blokk.map { Self.flett(naa, blokk: $0) } ?? Self.utenBlokk(naa)
                    if tekst != (naa ?? "") {
                        _ = try await GoogleCalendarAPI.patch(e.eventID, in: kal, fields: ["description": tekst], send: false)
                    }
                    sendt[e.id] = ny
                } catch {
                    // Google ber oss vente, eller ingen nett: prøv igjen neste gang, ikke nå
                    if CalendarStore.erTravel(error) || error is URLError { break }
                    sendt[e.id] = ny   // annen feil: ikke prøv samme tekst om igjen i denne økta
                }
                try? await Task.sleep(for: .seconds(1.5))
            }
            kjører = false
        }
    }

    /// Godta eller Avvis trykket i Jobb (Tor 20.12.2026): Jobb kan ikke skrive i kalenderen, så den legger svaret i den
    /// delte nøkkelringen, og Almanakk gjør det samme som knappene i hendelseskortet. Hvert svar brukes én gang.
    private func brukSvarFraJobb(_ store: CalendarStore) {
        let svar = JobbSvarLager.les()
        guard !svar.isEmpty else { return }
        let bruktKey = "jobb.svar.brukt"
        var brukt = UserDefaults.standard.stringArray(forKey: bruktKey) ?? []
        for s in svar where !brukt.contains(s.id) {
            var funnet = false
            for liste in store.byDay.values {
                for e in liste {
                    guard let f = JobbNotat.forslag(e.notes ?? "").first(where: { $0.nokkel == s.nokkel }) else { continue }
                    if s.handling == "godta" { TPOSvar.godta(e, f, store) } else { TPOSvar.avvis(e, f, store) }
                    funnet = true
                    break
                }
                if funnet { break }
            }
            // Finnes ikke vakta med forslaget (allerede gjort her, eller borte), og svaret er over en uke gammelt: glem det
            if funnet || s.tid < Date().addingTimeInterval(-7 * 86400) { brukt.append(s.id) }
        }
        UserDefaults.standard.set(Array(brukt.suffix(300)), forKey: bruktKey)
    }

    static func blokk(_ linjer: [String], _ avvik: [String], forslag: [String] = []) -> String {
        var ut = [startMerke]
        if !avvik.isEmpty {
            ut.append("⚠️ ENDRET I TPO – ikke kvittert i Jobb")
            ut.append(contentsOf: avvik)
            ut.append(contentsOf: forslag)
            ut.append("")
        }
        ut.append(contentsOf: linjer)
        ut.append(sluttMerke)
        return ut.joined(separator: "\n")
    }

    /// Bytter ut Jobb-delen i notatene (eller legger den til nederst). Resten av notatene røres ikke.
    static func flett(_ notater: String?, blokk: String) -> String {
        let egne = utenBlokk(notater)
        return egne.isEmpty ? blokk : egne + "\n\n" + blokk
    }

    /// Notatene uten Jobb-delen
    static func utenBlokk(_ notater: String?) -> String {
        var egne = notater ?? ""
        if let s = egne.range(of: startMerke) {
            let slutt = egne.range(of: sluttMerke, range: s.upperBound..<egne.endIndex)?.upperBound ?? egne.endIndex
            egne.removeSubrange(s.lowerBound..<slutt)
        }
        return egne.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
/// Svarene Tor har gitt i Jobb (Godta/Avvis), lagt i den delte nøkkelringen av Jobb (Tor 20.12.2026).
/// Samme format som JobbSvar i jobb-ios/Jobb/TPO.swift – endres det, endre begge.
enum JobbSvarLager {
    struct Svar: Codable { var nokkel: String; var handling: String; var tid: Date
        var id: String { nokkel + "|" + handling + "|" + String(Int(tid.timeIntervalSince1970)) }
    }
    static func les() -> [Svar] {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrService as String: "no.sparhell.almanakk",
                                kSecAttrAccount as String: "jobb-svar",
                                kSecAttrAccessGroup as String: WidgetSnapshot.accessGroup,
                                kSecReturnData as String: true,
                                kSecMatchLimit as String: kSecMatchLimitOne]
        var result: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return [] }
        let d = JSONDecoder()
        d.dateDecodingStrategy = .secondsSince1970
        return (try? d.decode([Svar].self, from: data)) ?? []
    }
}

/// Legger svarene på TPO-endringene i den delte nøkkelringen, så Jobb ser dem (Tor 18.12.2026).
/// Samme format som JobbKvittering i jobb-ios/Jobb/JobbEksport.swift – endres det, endre begge.
@MainActor
enum JobbKvitteringLager {
    private struct Svar: Codable { var nokkel: String; var handling: String; var tid: Date }
    private static var sist: [String: Date] = [:]

    private static var sisteDager = Set<String>()
    /// Svar eldre enn dette ryddes bort (Jobb viser dem til Tor trykker «Tøm»)
    private static let levetid: TimeInterval = 60 * 86400

    private static var sok: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "no.sparhell.almanakk",
         kSecAttrAccount as String: "jobb-kvittering",
         kSecAttrAccessGroup as String: WidgetSnapshot.accessGroup]
    }

    private static func les() -> [Svar] {
        var q = sok
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return [] }
        let d = JSONDecoder()
        d.dateDecodingStrategy = .secondsSince1970
        return (try? d.decode([Svar].self, from: data)) ?? []
    }

    /// `avvist` er merkene i kalenderen fra i går og 62 dager frem; `lesteDager` er dagene der (yyyy-MM-dd) som har
    /// jobbhendelser. Tidligere svar beholdes (feiljakt 20.12.2026: før ble lista skrevet på nytt bare ut fra
    /// vinduet, så en avvist endring forsvant fra «Avvist – til planavdelingen» i Jobb to dager etter vakta uten
    /// at Tor hadde trykket «Tøm»). Et gammelt svar tas bare bort når det er eldre enn 60 dager, eller når dagen
    /// er lest nå og merket ikke lenger står i notatet.
    static func skriv(_ avvist: [String: Date], lesteDager: Set<String>) {
        guard avvist != sist || lesteDager != sisteDager else { return }
        sist = avvist
        sisteDager = lesteDager
        let grense = Date().addingTimeInterval(-levetid)
        var alle: [String: Svar] = [:]
        for s in les() where s.tid > grense {
            // Nøkkelen er «2027-01-08|dagsverk …»
            let dag = String(s.nokkel.prefix { $0 != "|" })
            if s.handling == "avvist", lesteDager.contains(dag), avvist[s.nokkel] == nil { continue }
            alle[s.nokkel] = s
        }
        for (nokkel, tid) in avvist { alle[nokkel] = Svar(nokkel: nokkel, handling: "avvist", tid: tid) }
        let svar = alle.values.sorted { $0.tid < $1.tid }
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .secondsSince1970
        guard let data = try? enc.encode(svar) else { return }
        let q = sok
        let oppdater: [String: Any] = [kSecValueData as String: data,
                                       kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        if SecItemUpdate(q as CFDictionary, oppdater as CFDictionary) == errSecItemNotFound {
            var ny = q
            ny.merge(oppdater) { $1 }
            SecItemAdd(ny as CFDictionary, nil)
        }
    }
}
#endif
