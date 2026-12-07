import CoreLocation
import UIKit
import UserNotifications
import WebKit

/// Følg et tog fra stasjonsraden i Tog (Tor 7.12.2026, bare telefonen, ingen server, ingen alarmer):
/// - «Varsle når toget går herfra»: varsel når stasjonen har faktisk avgang. Følger så toget til neste stoppestasjon.
/// - «Varsle før toget kommer hit»: varsel N minutter før TOPAS regner med at toget er på stasjonen (f.eks. natta
///   før på utestasjon). Varselet legges inn i iOS på forhånd og flyttes hvert minutt etter beregningen, men aldri
///   senere enn den tidligste tiden Jobb har sett – så det kommer selv om Jobb skulle bli stoppet i løpet av natta.
/// Jobb bruker posisjonen i bakgrunnen mens det står på – slik kartapper gjør – så iOS lar appen leve og hente
/// toget fra TOPAS hvert minutt med innloggingen i appen. Live-aktiviteten viser toget imens.
@MainActor
final class TogVarsel: NSObject, CLLocationManagerDelegate {
    static let shared = TogVarsel()

    struct Valg: Codable, Equatable {
        let origin: String, trainId: String, date: String, stopId: String, navn: String, tog: String
        /// nil = varsle ved avgang; ellers minutter før toget er ventet på stasjonen
        var forMin: Int? = nil
        var startet = Date()
        var nokkel: String { "\(trainId)|\(date)|\(stopId)" }
    }

    private struct Tilstand: Codable {
        var valg: Valg
        var varslet = false
        /// Tidligste varseltid sett så langt (bare «før toget kommer»)
        var tidligste: Date?
    }

    private var t: Tilstand? { didSet { lagre() } }
    var aktiv: Valg? { t?.valg }
    private let lm = CLLocationManager()
    private var timer: Timer?
    private var henter = false
    private var feil = 0
    /// Kalles når følgingen starter eller stopper, så skallet kan vise klokka på stasjonsraden
    var endret: ((String?) -> Void)?
    private static let lagerNokkel = "togvarsel.tilstand"
    private static let forId = "togvarsel-for"

    override init() {
        super.init()
        lm.delegate = self
        lm.desiredAccuracy = kCLLocationAccuracyThreeKilometers
        lm.distanceFilter = 500
        lm.pausesLocationUpdatesAutomatically = false
    }

    /// Ved oppstart: fortsett å følge toget hvis Jobb ble stoppet midt i (varselet i iOS står uansett)
    func gjenoppta() {
        guard t == nil, let d = UserDefaults.standard.data(forKey: Self.lagerNokkel),
              let lagret = try? JSONDecoder().decode(Tilstand.self, from: d) else { return }
        if Date().timeIntervalSince(lagret.valg.startet) < maks(lagret.valg) { t = lagret; kjor() }
        else { UserDefaults.standard.removeObject(forKey: Self.lagerNokkel) }
    }

    /// Avgang: noen timer holder. Før toget kommer: kan være natta før.
    private func maks(_ v: Valg) -> TimeInterval { v.forMin == nil ? 4 * 3600 : 18 * 3600 }

    // MARK: - Valgarket

    /// Tor trykket på en stasjon i Tog: vis systemets valgark
    func velg(_ d: [String: Any]) {
        guard let origin = d["origin"] as? String, let trainId = d["trainId"] as? String, let date = d["date"] as? String,
              let stopId = d["stopId"] as? String, let navn = d["navn"] as? String else { return }
        let tog = d["tog"] as? String ?? trainId
        let siste = d["siste"] as? Bool ?? false
        let valg = Valg(origin: origin, trainId: trainId, date: date, stopId: stopId, navn: navn, tog: tog)
        let ark = UIAlertController(title: "\(tog) · \(navn)", message: nil, preferredStyle: .actionSheet)
        if aktiv?.nokkel == valg.nokkel {
            ark.addAction(UIAlertAction(title: "Slutt å følge toget", style: .destructive) { _ in self.stopp() })
        } else {
            if !siste {
                ark.addAction(UIAlertAction(title: "Varsle når toget går herfra", style: .default) { _ in self.start(valg) })
            }
            ark.addAction(UIAlertAction(title: "Varsle før toget kommer hit …", style: .default) { _ in self.velgMinutter(valg) })
        }
        ark.addAction(UIAlertAction(title: "Avbryt", style: .cancel))
        vis(ark)
    }

    private func velgMinutter(_ valg: Valg) {
        let ark = UIAlertController(title: "Varsle før \(valg.tog) er ventet på \(valg.navn)", message: "Flyttes hvis toget kommer tidligere.", preferredStyle: .actionSheet)
        for m in [20, 30, 45, 60] {
            ark.addAction(UIAlertAction(title: "\(m) min før", style: .default) { _ in var v = valg; v.forMin = m; self.start(v) })
        }
        ark.addAction(UIAlertAction(title: "Avbryt", style: .cancel))
        vis(ark)
    }

    private func vis(_ ark: UIAlertController) {
        guard let vindu = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).flatMap(\.windows).first(where: \.isKeyWindow),
              var top = vindu.rootViewController else { return }
        while let p = top.presentedViewController { top = p }
        if let pop = ark.popoverPresentationController { pop.sourceView = top.view; pop.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.midY, width: 1, height: 1) }
        top.present(ark, animated: true)
    }

    // MARK: - Start og stopp

    func start(_ valg: Valg) {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [Self.forId])
        t = Tilstand(valg: valg)
        feil = 0
        kjor()
    }

    private func kjor() {
        if lm.authorizationStatus == .notDetermined { lm.requestWhenInUseAuthorization() }
        lm.allowsBackgroundLocationUpdates = true
        lm.showsBackgroundLocationIndicator = true
        lm.startUpdatingLocation()
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { _ in Task { @MainActor in await TogVarsel.shared.sjekk() } }
        endret?(aktiv?.nokkel)
        Task { await sjekk() }
    }

    func stopp(fjernVarsel: Bool = true) {
        if fjernVarsel { UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [Self.forId]) }
        t = nil
        LiveAktivitet.folg = nil
        timer?.invalidate(); timer = nil
        lm.stopUpdatingLocation()
        lm.allowsBackgroundLocationUpdates = false
        endret?(nil)
    }

    private func lagre() {
        if let t, let d = try? JSONEncoder().encode(t) { UserDefaults.standard.set(d, forKey: Self.lagerNokkel) }
        else { UserDefaults.standard.removeObject(forKey: Self.lagerNokkel) }
    }

    // MARK: - Hvert minutt

    private func sjekk() async {
        guard let v = aktiv, !henter else { return }
        if Date().timeIntervalSince(v.startet) > maks(v) {
            if t?.varslet != true, v.forMin == nil { varsle(tittel: "Sluttet å følge \(v.tog)", tekst: "Fikk ikke avgang fra \(v.navn).") }
            stopp(fjernVarsel: false); return
        }
        henter = true; defer { henter = false }
        guard let stops = await hent(v) else {
            feil += 1
            // 15 minutter uten svar: si fra én gang (varselet som står i iOS kommer uansett)
            if feil == 15 {
                let naar = t?.tidligste.map { " Varselet står på \(JobbTekst.kl($0))." } ?? ""
                varsle(tittel: "Jobb får ikke kontakt med TOPAS", tekst: "Åpne Jobb og sjekk at du er logget inn.\(naar)")
            }
            return
        }
        feil = 0
        guard aktiv?.nokkel == v.nokkel, let ti = stops.firstIndex(where: { "\($0["stopId"] ?? "")" == v.stopId }) else { return }
        let s = stops[ti]
        // Siste stasjon toget faktisk har vært ved
        let pos = stops.indices.last { stops[$0]["actualDepartureTime"] is String || stops[$0]["actualArrivalTime"] is String } ?? -1
        if v.forMin != nil { forKommer(v, stops, ti, s, pos) } else { forAvgang(v, stops, ti, s, pos) }
    }

    /// «Varsle før toget kommer hit»
    private func forKommer(_ v: Valg, _ stops: [[String: Any]], _ ti: Int, _ s: [String: Any], _ pos: Int) {
        let minutter = v.forMin ?? 30
        if let kom = tid(s, ["actualArrivalTime", "actualDepartureTime"]) {
            UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [Self.forId])
            varsle(tittel: "\(v.tog) er på \(v.navn)", tekst: ["Kom \(JobbTekst.kl(kom))", avvik(s)].filter { !$0.isEmpty }.joined(separator: " · "))
            stopp(fjernVarsel: false); return
        }
        let ventet = tid(s, ["estimatedArrivalTime", "scheduledArrivalTime", "estimatedDepartureTime", "scheduledDepartureTime"])
        if let ventet {
            let ny = ventet.addingTimeInterval(Double(-minutter * 60))
            let tidligste = min(t?.tidligste ?? ny, ny)
            if t?.tidligste != tidligste, t?.varslet != true { planlegg(v, tidligste, ventet, minutter) }
            t?.tidligste = tidligste
            if tidligste <= Date() { t?.varslet = true }
        }
        let status = pos == ti ? "På \(v.navn)" : pos >= 0 ? "Ved \(navn(stops[pos]))" : "Ikke startet"
        let info = [pos >= 0 ? avvik(stops[pos]) : "", t?.tidligste.map { "varsel \(JobbTekst.kl($0))" } ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
        LiveAktivitet.folg = JobbFolgTog(tog: v.tog, status: status, info: info, kl: ventet, fra: navn(stops[0]), til: v.navn,
                                         andel: ti > 0 ? Double(max(pos, 0)) / Double(ti) : 0)
    }

    /// Legger varselet inn i iOS på forhånd, så det kommer selv om Jobb ikke kjører da.
    /// Samme id hver gang, så et nytt erstatter det gamle.
    private func planlegg(_ v: Valg, _ naar: Date, _ ventet: Date, _ minutter: Int) {
        let c = UNMutableNotificationContent()
        c.title = "\(v.tog) er ventet på \(v.navn) \(JobbTekst.kl(ventet))"
        c.body = "Om ca. \(max(Int(ventet.timeIntervalSince(naar) / 60), 0)) min. Trykk for å se toget i Jobb."
        c.sound = .default
        c.interruptionLevel = .timeSensitive
        let om = naar.timeIntervalSinceNow
        let trigger: UNNotificationTrigger? = om > 1 ? UNTimeIntervalNotificationTrigger(timeInterval: om, repeats: false) : nil
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: Self.forId, content: c, trigger: trigger))
    }

    /// «Varsle når toget går herfra»
    private func forAvgang(_ v: Valg, _ stops: [[String: Any]], _ ti: Int, _ s: [String: Any], _ pos: Int) {
        // Neste stasjon toget stopper på etter stasjonen Tor venter på (der han typisk tar over)
        let ni = stops.indices.first { $0 > ti && stops[$0]["justPassingThrough"] as? Bool != true } ?? min(ti + 1, stops.count - 1)
        let neste = stops[ni]
        let gikk = tid(s, ["actualDepartureTime"]) ?? (s["justPassingThrough"] as? Bool == true ? tid(s, ["actualArrivalTime"]) : nil)
        let nesteKl = tid(neste, ["actualArrivalTime", "estimatedArrivalTime", "scheduledArrivalTime", "scheduledDepartureTime"])
        let status: String, info: String, kl: Date?
        if let gikk {
            status = pos >= ni ? "Ved \(navn(neste))" : "Gått fra \(v.navn)"
            info = ["Gikk \(JobbTekst.kl(gikk))", avvik(s), "ved \(navn(neste)) ca. \(nesteKl.map(JobbTekst.kl) ?? "")"].filter { !$0.isEmpty }.joined(separator: " · ")
            kl = nesteKl
        } else {
            status = pos == ti ? "Står på \(v.navn)" : pos >= 0 ? "Ved \(navn(stops[pos]))" : "Ikke startet"
            info = [pos >= 0 ? avvik(stops[pos]) : "", "ved \(navn(neste)) \(nesteKl.map(JobbTekst.kl) ?? "")"].filter { !$0.isEmpty }.joined(separator: " · ")
            kl = tid(s, ["estimatedDepartureTime", "scheduledDepartureTime", "scheduledArrivalTime"])
        }
        LiveAktivitet.folg = JobbFolgTog(tog: v.tog, status: status, info: info, kl: kl, fra: navn(stops[0]), til: navn(neste),
                                         andel: ni > 0 ? Double(max(pos, 0)) / Double(ni) : 0)
        if let gikk, t?.varslet != true {
            t?.varslet = true
            varsle(tittel: "\(v.tog) har gått fra \(v.navn)", tekst: ["Gikk \(JobbTekst.kl(gikk))", avvik(s)].filter { !$0.isEmpty }.joined(separator: " · "))
        }
        // Ferdig når toget er ved neste stasjon (eller har passert den)
        if t?.varslet == true, pos >= ni { stopp() }
    }

    // MARK: - Hjelpere

    private func hent(_ v: Valg) async -> [[String: Any]]? {
        guard var k = URLComponents(string: v.origin + "/api/departure") else { return nil }
        k.queryItems = [URLQueryItem(name: "trainId", value: v.trainId), URLQueryItem(name: "date", value: v.date)]
        guard let url = k.url else { return nil }
        // Samme informasjonskapsler som TOPAS-siden i appen bruker
        let kaker = await WKWebsiteDataStore.default().httpCookieStore.allCookies()
        var req = URLRequest(url: url, timeoutInterval: 20)
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        HTTPCookie.requestHeaderFields(with: kaker.filter { url.host?.hasSuffix($0.domain.trimmingCharacters(in: CharacterSet(charactersIn: "."))) ?? false })
            .forEach { req.setValue($0.value, forHTTPHeaderField: $0.key) }
        guard let res = try? await URLSession.shared.data(for: req),
              (res.1 as? HTTPURLResponse)?.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: res.0) as? [String: Any] else { return nil }
        return json["stops"] as? [[String: Any]]
    }

    private func navn(_ x: [String: Any]) -> String {
        ((x["stopName"] as? String) ?? "").replacingOccurrences(of: #"\s+(stasjon|godsterminal)$"#, with: "", options: [.regularExpression, .caseInsensitive])
    }

    private func tid(_ x: [String: Any], _ felt: [String]) -> Date? {
        for f in felt { if let s = x[f] as? String, let d = dato(s) { return d } }
        return nil
    }

    private func avvik(_ x: [String: Any]) -> String {
        guard let dv = (x["departureDelay"] as? Int) ?? (x["arrivalDelay"] as? Int) else { return "" }
        return dv == 0 ? "i rute" : dv > 0 ? "+\(dv) min" : "−\(-dv) min"
    }

    private func dato(_ iso: String) -> Date? {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.date(from: iso) ?? ISO8601DateFormatter().date(from: iso)
    }

    private func varsle(tittel: String, tekst: String) {
        let c = UNMutableNotificationContent()
        c.title = tittel
        c.body = tekst
        c.sound = .default
        c.interruptionLevel = .timeSensitive
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "togvarsel-\(Date().timeIntervalSince1970)", content: c, trigger: nil))
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        // Posisjonen brukes ikke til noe – den holder bare appen i live mens toget følges
    }
}
