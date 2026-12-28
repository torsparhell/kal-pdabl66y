import CoreLocation
import Foundation

/// Mens Tor kjører et tog (Tor 7.12.2026): Smart Stack på klokka viser «5732 – Jessheim +5».
/// Siste stasjon toget har vært ved, avviket der (rødt når forsinket, grønt i rute eller før ruta),
/// og avgangstiden når toget står på en stasjon (avviket er da det toget hadde da det kom dit).
///
/// Starter av seg selv når en «Kjør»-oppgave i dagsverket begynner om under 90 min, og henter toget fra TOPAS
/// hvert minutt til oppgaven er ferdig. Går toget før tiden i dagsverket, vises det på klokka med en gang TOPAS melder
/// avgangen, også når oppgaven før ikke er ferdig (Tor 28.12.2026). Som «Varsle når toget går herfra» holder posisjonen i bakgrunnen
/// appen våken imens, så live-aktiviteten (og klokka) oppdateres uten at Jobb er åpen. Ingen server, ingen KI.
@MainActor
final class Kjoring: NSObject, CLLocationManagerDelegate {
    static let shared = Kjoring()

    private struct Oppgave: Equatable {
        let tog: String
        let start: Date
        var slutt: Date
        var fra: String
        var til: String
        func samme(_ o: Oppgave?) -> Bool { o?.tog == tog && o?.start == start }
    }

    private static let origin = "https://tog.personell.vy.no"
    private var oppgave: Oppgave?
    private let lm = CLLocationManager()
    private var timer: Timer?
    private var henter = false
    /// Lokparkering leses hit fra WebStore (Tor 7.12.2026: varsel når parkeringen for loket endrer seg mens han kjører)
    var lokparkering: ((String) async -> Void)?
    private var sisteLok: Date?
    private var leserLok = false
    /// Når toget er ventet der du går av (TOPAS), og om det er framme. Et forsinket tog følges forbi planlagt slutt.
    private var ventet: Date?
    private var framme = false
    private var sistSvar: Date?

    override init() {
        super.init()
        lm.delegate = self
        lm.desiredAccuracy = kCLLocationAccuracyThreeKilometers
        lm.distanceFilter = 500
        lm.pausesLocationUpdatesAutomatically = false
    }

    /// Kalles av live-aktiviteten hver gang den regner ut økta. nil: ingen kjøring nå eller snart.
    func sett(_ okt: JobbWidgetOkt?, tog: [JobbWidgetTog]) {
        let naa = Date()
        // Mellom to tog i samme økt holdes Jobb våken selv om det er over 90 min til neste: stopper den i bakgrunnen,
        // kan ingenting starte den igjen før appen åpnes, og neste tog ble aldri fulgt (Tor 23.12.2026)
        let vaaken = timer != nil
        let neste = okt?.oppg.first { o in
            !o.tog.isEmpty && o.tittel.hasPrefix("Kjør") && o.slutt > naa && (vaaken || o.start.addingTimeInterval(-90 * 60) <= naa)
        }
        let ny = neste.map { o in
            let t = tog.first { $0.id == o.tog && $0.start == o.start } ?? tog.first { $0.id == o.tog }
            return Oppgave(tog: o.tog, start: o.start, slutt: o.slutt, fra: t?.fra ?? "", til: t?.til ?? "")
        }
        guard ny != oppgave else { return }
        if var ny, let forrige = oppgave, ny.samme(forrige) {
            // Samme kjøring, bare ny slutt: fortsett uten å begynne på nytt
            if ny.fra.isEmpty { ny.fra = forrige.fra }
            if ny.til.isEmpty { ny.til = forrige.til }
            oppgave = ny
            return
        }
        let forrige = oppgave
        oppgave = ny
        ventet = nil; framme = false; sistSvar = nil
        if ny?.tog != forrige?.tog { LiveAktivitet.kjorer = nil }   // ikke vis forrige tog
        if ny == nil { stopp() } else { start() }
    }

    /// Økta slik den faktisk blir: er toget du kjører forsinket, slutter oppgaven når det er ventet framme.
    /// Er den tiden passert uten at TOPAS har meldt det framme, ventes det i høyst 15 min til.
    func medForsinkelse(_ okt: JobbWidgetOkt, _ naa: Date) -> JobbWidgetOkt {
        guard let o = oppgave, let ventet, !framme,
              let i = okt.oppg.firstIndex(where: { $0.tog == o.tog && $0.start == o.start }) else { return okt }
        let slutt = max(okt.oppg[i].slutt, ventet, min(naa.addingTimeInterval(60), ventet.addingTimeInterval(15 * 60)))
        var ny = okt
        ny.oppg[i].slutt = slutt
        ny.slutt = max(okt.slutt, slutt)
        return ny
    }

    private func start() {
        if lm.authorizationStatus == .notDetermined { lm.requestWhenInUseAuthorization() }
        lm.allowsBackgroundLocationUpdates = true
        lm.showsBackgroundLocationIndicator = true
        lm.startUpdatingLocation()
        if timer == nil {
            timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { _ in Task { @MainActor in await Kjoring.shared.sjekk() } }
        }
        Task { await sjekk() }
    }

    private func stopp() {
        timer?.invalidate(); timer = nil
        lm.stopUpdatingLocation()
        lm.allowsBackgroundLocationUpdates = false
        LiveAktivitet.kjorer = nil
    }

    // MARK: - Hvert minutt

    private func sjekk() async {
        // Regn ut økta på nytt, så neste «Kjør» tar over når denne er ferdig
        LiveAktivitet.oppdater(JobbWidgetData.les())
        // Fra 90 min før: følg med på om toget går tidlig. Mellom to tog kan oppgaven ligge lenger fram enn det.
        guard let o = oppgave, o.start.addingTimeInterval(-90 * 60) <= Date() else { LiveAktivitet.kjorer = nil; return }
        guard !henter else { return }
        henter = true; defer { henter = false }
        // TOPAS bruker togets ruteDato; et tog som startet før midnatt har gårsdagens. Samme tognummer kan finnes
        // begge dagene (feiljakt 2026-12-12-gk-jobb-11): velg avgangen som går fra stasjonen din på tiden i dagsverket.
        var stops: [[String: Any]]? = nil
        for d in [o.start, o.start.addingTimeInterval(-86400)] {
            guard let s = await TogVarsel.hent(origin: Self.origin, trainId: o.tog, date: Self.isoDag(d)), !s.isEmpty else { continue }
            if Self.gaarFra(o, s) { stops = s; break }
            // Ingen bekreftet avgang: helst den dagen toget er underveis når oppgaven starter, ellers den første som svarte
            if stops == nil || (Self.dekker(o, s) && !Self.dekker(o, stops ?? [])) { stops = s }
        }
        guard o.samme(oppgave) else { return }
        // Før tiden i dagsverket vises toget bare når det faktisk har gått fra stasjonen din. Uten svar (tunnel)
        // beholdes det som står, som ellers under kjøringen.
        if o.start > Date() {
            if let stops, !Self.harGaatt(o, stops) { LiveAktivitet.kjorer = nil; return }
            if stops == nil, LiveAktivitet.kjorer == nil { return }
        }
        if let stops {
            sistSvar = Date()
            (ventet, framme) = Self.ankomst(o, stops)
            LiveAktivitet.kjorer = Self.tolk(o, stops)
        } else if Date().timeIntervalSince(sistSvar ?? .distantPast) > 10 * 60 {
            LiveAktivitet.kjorer = nil   // ti minutter uten svar: vis oppgaven, ikke en gammel posisjon som om den var fersk
        }   // kortere uten svar (tunnel): behold det som står
        // Lokparkering hvert 2. minutt mens toget kjøres. For seg selv: den kan bruke over ett minutt når siden ikke svarer,
        // og da sto posisjonen til toget stille imens (Tor 23.12.2026)
        if !leserLok, Date().timeIntervalSince(sisteLok ?? .distantPast) >= 110, let lokparkering {
            sisteLok = Date()
            leserLok = true
            Task { await lokparkering(o.tog); leserLok = false }
        }
    }

    /// Når toget er (ventet) der du går av, og om det er framme. Finnes ikke stasjonen ved navn, gjelder togets siste bare
    /// når planen sier at du er med dit – ellers ble kjøringen holdt i gang til endestasjonen etter at du hadde gått av.
    private static func ankomst(_ o: Oppgave, _ stops: [[String: Any]]) -> (Date?, Bool) {
        let navngitt = stops.lastIndex { TogVarsel.navn($0).localizedCaseInsensitiveCompare(o.til) == .orderedSame }
        let ende = stops.last.flatMap { TogVarsel.tid($0, ["scheduledArrivalTime", "scheduledDepartureTime"]) }
        let tilEnde = ende.map { $0 <= o.slutt.addingTimeInterval(15 * 60) } ?? false
        guard let i = navngitt ?? (tilEnde ? stops.count - 1 : nil) else { return (nil, false) }
        let framme = stops[i...].contains { $0["actualArrivalTime"] is String || $0["actualDepartureTime"] is String }
        return (TogVarsel.tid(stops[i], ["actualArrivalTime", "estimatedArrivalTime", "estimatedDepartureTime", "scheduledArrivalTime", "scheduledDepartureTime"]), framme)
    }

    private static func tolk(_ o: Oppgave, _ stops: [[String: Any]]) -> JobbKjoring {
        let pos = stops.indices.last { stops[$0]["actualDepartureTime"] is String || stops[$0]["actualArrivalTime"] is String }
        guard let pos else {
            // Toget har ikke startet: stasjonen Tor kjører fra, med avgangstiden
            let fra = stops.first { TogVarsel.navn($0).localizedCaseInsensitiveCompare(o.fra) == .orderedSame } ?? stops[0]
            return JobbKjoring(tog: o.tog, stasjon: TogVarsel.navn(fra), avvik: nil,
                               avgang: TogVarsel.tid(fra, ["estimatedDepartureTime", "scheduledDepartureTime"]))
        }
        let s = stops[pos]
        let star = !(s["actualDepartureTime"] is String) && s["justPassingThrough"] as? Bool != true && pos < stops.count - 1
        if star {
            return JobbKjoring(tog: o.tog, stasjon: TogVarsel.navn(s), avvik: (s["arrivalDelay"] as? Int) ?? (s["departureDelay"] as? Int),
                               avgang: TogVarsel.tid(s, ["estimatedDepartureTime", "scheduledDepartureTime"]))
        }
        return JobbKjoring(tog: o.tog, stasjon: TogVarsel.navn(s), avvik: (s["departureDelay"] as? Int) ?? (s["arrivalDelay"] as? Int), avgang: nil)
    }

    /// Går denne avgangen fra stasjonen i oppgaven, innen halvannen time fra tiden i dagsverket?
    private static func gaarFra(_ o: Oppgave, _ stops: [[String: Any]]) -> Bool {
        guard !o.fra.isEmpty else { return false }
        return stops.contains { s in
            guard TogVarsel.navn(s).localizedCaseInsensitiveCompare(o.fra) == .orderedSame,
                  let plan = TogVarsel.tid(s, ["scheduledDepartureTime", "scheduledArrivalTime"]) else { return false }
            return abs(plan.timeIntervalSince(o.start)) < 90 * 60
        }
    }

    /// Har toget gått fra stasjonen du kjører fra? Avgangen må være planlagt nær tiden i dagsverket, så gårsdagens tog med
    /// samme nummer aldri teller. Kjører en annen toget fram til deg, teller det først når det går fra stasjonen din.
    private static func harGaatt(_ o: Oppgave, _ stops: [[String: Any]]) -> Bool {
        func avstand(_ s: [String: Any]) -> TimeInterval {
            guard let plan = TogVarsel.tid(s, ["scheduledDepartureTime"]) else { return .infinity }
            return abs(plan.timeIntervalSince(o.start))
        }
        let navngitt = o.fra.isEmpty ? nil : stops.firstIndex {
            TogVarsel.navn($0).localizedCaseInsensitiveCompare(o.fra) == .orderedSame && avstand($0) < 90 * 60
        }
        // Skrives stasjonen ulikt i dagsverket og TOPAS: den som har avgang på samme tid
        guard let i = navngitt ?? stops.firstIndex(where: { avstand($0) <= 3 * 60 }) else { return false }
        return stops[i]["actualDepartureTime"] is String
            || stops[(i + 1)...].contains { $0["actualArrivalTime"] is String || $0["actualDepartureTime"] is String }
    }

    /// Går toget denne dagen i tidsrommet oppgaven starter? Brukes når stasjonsnavnet ikke er likt i dagsverket og TOPAS.
    private static func dekker(_ o: Oppgave, _ stops: [[String: Any]]) -> Bool {
        let plan = stops.compactMap { TogVarsel.tid($0, ["scheduledDepartureTime", "scheduledArrivalTime"]) }
        guard let a = plan.min(), let b = plan.max() else { return false }
        return a.addingTimeInterval(-15 * 60) <= o.start && o.start <= b
    }

    private static func isoDag(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: d)
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        // Posisjonen brukes ikke – den holder bare appen våken mens toget kjøres
    }
}
