import CoreLocation
import Foundation

/// Mens Tor kjører et tog (Tor 7.12.2026): Smart Stack på klokka viser «5732 – Jessheim +5».
/// Siste stasjon toget har vært ved, avviket der (rødt når forsinket, grønt i rute eller før ruta),
/// og avgangstiden når toget står på en stasjon (avviket er da det toget hadde da det kom dit).
///
/// Starter av seg selv når en «Kjør»-oppgave i dagsverket begynner om under 90 min, og henter toget fra TOPAS
/// hvert minutt til oppgaven er ferdig. Som «Varsle når toget går herfra» holder posisjonen i bakgrunnen
/// appen våken imens, så live-aktiviteten (og klokka) oppdateres uten at Jobb er åpen. Ingen server, ingen KI.
@MainActor
final class Kjoring: NSObject, CLLocationManagerDelegate {
    static let shared = Kjoring()

    private struct Oppgave: Equatable {
        let tog: String
        let start: Date
        let slutt: Date
        let fra: String
    }

    private static let origin = "https://tog.personell.vy.no"
    private var oppgave: Oppgave?
    private let lm = CLLocationManager()
    private var timer: Timer?
    private var henter = false
    /// Lokparkering leses hit fra WebStore (Tor 7.12.2026: varsel når parkeringen for loket endrer seg mens han kjører)
    var lokparkering: ((String) async -> Void)?
    private var sisteLok: Date?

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
        let neste = okt?.oppg.first { o in
            !o.tog.isEmpty && o.tittel.hasPrefix("Kjør") && o.slutt > naa && o.start.addingTimeInterval(-90 * 60) <= naa
        }
        let ny = neste.map { o in Oppgave(tog: o.tog, start: o.start, slutt: o.slutt, fra: tog.first { $0.id == o.tog }?.fra ?? "") }
        guard ny != oppgave else { return }
        let forrige = oppgave
        oppgave = ny
        if ny?.tog != forrige?.tog { LiveAktivitet.kjorer = nil }   // ikke vis forrige tog
        if ny == nil { stopp() } else { start() }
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
        guard let o = oppgave, o.start <= Date(), !henter else {
            if oppgave?.start ?? .distantFuture > Date() { LiveAktivitet.kjorer = nil }
            return
        }
        henter = true; defer { henter = false }
        // TOPAS bruker togets ruteDato; et tog som startet før midnatt har gårsdagens. Samme tognummer kan finnes
        // begge dagene (feiljakt 2026-12-12-gk-jobb-11): velg avgangen som går fra stasjonen din på tiden i dagsverket.
        var stops: [[String: Any]]? = nil
        for d in [o.start, o.start.addingTimeInterval(-86400)] {
            guard let s = await TogVarsel.hent(origin: Self.origin, trainId: o.tog, date: Self.isoDag(d)), !s.isEmpty else { continue }
            if Self.gaarFra(o, s) { stops = s; break }
            if stops == nil { stops = s }   // ingen bekreftet avgang: den første som svarte, som før
        }
        if let stops, oppgave == o { LiveAktivitet.kjorer = Self.tolk(o, stops) }   // ingen svar: behold det som står
        // Lokparkering hvert 2. minutt mens toget kjøres
        if oppgave == o, Date().timeIntervalSince(sisteLok ?? .distantPast) >= 110, let lokparkering {
            sisteLok = Date()
            await lokparkering(o.tog)
        }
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
