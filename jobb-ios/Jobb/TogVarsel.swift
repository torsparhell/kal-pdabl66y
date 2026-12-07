import CoreLocation
import UIKit
import UserNotifications
import WebKit

/// «Varsle når toget går herfra» (Tor 7.12.2026, alternativ 1: bare telefonen, ingen server).
/// Jobb bruker posisjonen i bakgrunnen mens varselet står på – slik kartapper gjør – så iOS lar appen leve.
/// Hvert minutt hentes toget fra TOPAS med innloggingen i appen, og når stasjonen har faktisk avgangstid
/// kommer et lokalt varsel. Følger toget videre til det er ved neste stoppestasjon og viser det i live-aktiviteten. Stopper da, når Tor slår det av, eller etter 3 timer.
@MainActor
final class TogVarsel: NSObject, CLLocationManagerDelegate {
    static let shared = TogVarsel()

    struct Valg: Codable, Equatable {
        let origin: String, trainId: String, date: String, stopId: String, navn: String, tog: String
        var startet = Date()
        var nokkel: String { "\(trainId)|\(date)|\(stopId)" }
    }

    private(set) var aktiv: Valg?
    /// Varselet om avgang er sendt; vi følger toget videre til det er ved neste stoppestasjon
    private var varslet = false
    private let lm = CLLocationManager()
    private var timer: Timer?
    private var henter = false
    /// Kalles når varselet starter eller stopper, så skallet kan vise klokka på stasjonsraden
    var endret: ((String?) -> Void)?
    private let maksVarighet: TimeInterval = 3 * 3600

    override init() {
        super.init()
        lm.delegate = self
        lm.desiredAccuracy = kCLLocationAccuracyThreeKilometers
        lm.distanceFilter = 500
        lm.pausesLocationUpdatesAutomatically = false
    }

    /// Tor trykket på en stasjon i Tog: vis systemets valgark
    func velg(_ d: [String: Any]) {
        guard let origin = d["origin"] as? String, let trainId = d["trainId"] as? String, let date = d["date"] as? String,
              let stopId = d["stopId"] as? String, let navn = d["navn"] as? String else { return }
        let tog = d["tog"] as? String ?? trainId
        let valg = Valg(origin: origin, trainId: trainId, date: date, stopId: stopId, navn: navn, tog: tog)
        let gjelderDenne = aktiv?.nokkel == valg.nokkel
        let ark = UIAlertController(title: "\(tog) · \(navn)", message: nil, preferredStyle: .actionSheet)
        if gjelderDenne {
            ark.addAction(UIAlertAction(title: "Slutt å varsle", style: .destructive) { _ in self.stopp() })
        } else {
            ark.addAction(UIAlertAction(title: "Varsle når toget går herfra", style: .default) { _ in self.start(valg) })
        }
        ark.addAction(UIAlertAction(title: "Avbryt", style: .cancel))
        guard let vindu = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).flatMap(\.windows).first(where: \.isKeyWindow),
              var top = vindu.rootViewController else { return }
        while let p = top.presentedViewController { top = p }
        if let pop = ark.popoverPresentationController { pop.sourceView = top.view; pop.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.midY, width: 1, height: 1) }
        top.present(ark, animated: true)
    }

    func start(_ valg: Valg) {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
        aktiv = valg
        varslet = false
        if lm.authorizationStatus == .notDetermined { lm.requestWhenInUseAuthorization() }
        lm.allowsBackgroundLocationUpdates = true
        lm.showsBackgroundLocationIndicator = true
        lm.startUpdatingLocation()
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { _ in Task { @MainActor in await TogVarsel.shared.sjekk() } }
        endret?(valg.nokkel)
        Task { await sjekk() }
    }

    func stopp() {
        aktiv = nil
        varslet = false
        LiveAktivitet.folg = nil
        timer?.invalidate(); timer = nil
        lm.stopUpdatingLocation()
        lm.allowsBackgroundLocationUpdates = false
        endret?(nil)
    }

    private func sjekk() async {
        guard let v = aktiv, !henter else { return }
        if Date().timeIntervalSince(v.startet) > maksVarighet {
            if !varslet { varsle(tittel: "Sluttet å følge \(v.tog)", tekst: "Fikk ikke avgang fra \(v.navn) innen 3 timer.") }
            stopp(); return
        }
        henter = true; defer { henter = false }
        guard var k = URLComponents(string: v.origin + "/api/departure") else { return }
        k.queryItems = [URLQueryItem(name: "trainId", value: v.trainId), URLQueryItem(name: "date", value: v.date)]
        guard let url = k.url else { return }
        // Samme informasjonskapsler som TOPAS-siden i appen bruker
        let kaker = await WKWebsiteDataStore.default().httpCookieStore.allCookies()
        var req = URLRequest(url: url, timeoutInterval: 20)
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        HTTPCookie.requestHeaderFields(with: kaker.filter { url.host?.hasSuffix($0.domain.trimmingCharacters(in: CharacterSet(charactersIn: "."))) ?? false })
            .forEach { req.setValue($0.value, forHTTPHeaderField: $0.key) }
        guard let res = try? await URLSession.shared.data(for: req),
              (res.1 as? HTTPURLResponse)?.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: res.0) as? [String: Any],
              let stops = json["stops"] as? [[String: Any]],
              aktiv?.nokkel == v.nokkel else { return }
        guard let ti = stops.firstIndex(where: { "\($0["stopId"] ?? "")" == v.stopId }) else { return }
        let s = stops[ti]
        let navn = { (x: [String: Any]) -> String in
            ((x["stopName"] as? String) ?? "").replacingOccurrences(of: #"\s+(stasjon|godsterminal)$"#, with: "", options: [.regularExpression, .caseInsensitive])
        }
        let tid = { (x: [String: Any], felt: [String]) -> Date? in felt.lazy.compactMap { x[$0] as? String }.compactMap(self.dato).first }
        let avvik = { (x: [String: Any]) -> String in
            guard let dv = (x["departureDelay"] as? Int) ?? (x["arrivalDelay"] as? Int) else { return "" }
            return dv == 0 ? "i rute" : dv > 0 ? "+\(dv) min" : "−\(-dv) min"
        }
        // Neste stasjon toget stopper på etter stasjonen Tor venter på (der han typisk tar over)
        let ni = stops.indices.first { $0 > ti && stops[$0]["justPassingThrough"] as? Bool != true } ?? min(ti + 1, stops.count - 1)
        let neste = stops[ni]
        // Siste stasjon toget faktisk har vært ved
        let pos = stops.indices.last { stops[$0]["actualDepartureTime"] is String || stops[$0]["actualArrivalTime"] is String } ?? -1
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
        if let gikk, !varslet {
            varslet = true
            varsle(tittel: "\(v.tog) har gått fra \(v.navn)", tekst: ["Gikk \(JobbTekst.kl(gikk))", avvik(s)].filter { !$0.isEmpty }.joined(separator: " · "))
        }
        // Ferdig når toget er ved neste stasjon (eller har passert den)
        if varslet, pos >= ni { stopp() }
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
