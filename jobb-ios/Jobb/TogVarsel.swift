import CoreLocation
import UIKit
import UserNotifications
import WebKit

/// Følg et tog fra stasjonsraden i Tog (Tor 7.12.2026, bare telefonen, ingen server, ingen alarmer):
/// - «Varsle når toget går herfra»: varsel når stasjonen har faktisk avgang. Følger så toget til neste stoppestasjon.
/// - «Varsle før toget kommer hit»: varsel N minutter før TOPAS regner med at toget er på stasjonen (f.eks. natta
///   før på utestasjon). Varselet legges inn i iOS på forhånd og flyttes hvert minutt etter beregningen, så det kommer
///   selv om Jobb skulle bli stoppet i løpet av natta. Før toget har startet flyttes det aldri senere enn den
///   tidligste tiden Jobb har sett; når toget kjører og er forsinket, flyttes det etter (feiljakt 2026-12-12-gk-jobb-15).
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
        /// Én avgangs- og én ankomstfølging per stasjon
        var id: String { nokkel + (forMin == nil ? "|gaar" : "|kommer") }
        var varselId: String { "togvarsel-for-" + id }
    }

    private struct Tilstand: Codable {
        var valg: Valg
        var varslet = false
        /// Tidligste varseltid sett så langt (bare «før toget kommer»)
        var tidligste: Date?
    }

    /// Alt Jobb følger nå – f.eks. avgang fra Hove og «30 min før Lillehammer» på samme tog (Tor 7.12.2026)
    private var alle: [Tilstand] = [] { didSet { lagre() } }
    /// Nøklene (tog|dato|stasjon) som følges, for klokka på stasjonsraden
    var nokler: [String] { Array(Set(alle.map(\.valg.nokkel))) }
    private let lm = CLLocationManager()
    private var timer: Timer?
    private var henter = false
    private var feil = 0
    /// Kalles når noe starter eller stopper, så skallet kan vise klokka på stasjonsradene
    var endret: (([String]) -> Void)?
    private static let lagerNokkel = "togvarsel.alle"

    override init() {
        super.init()
        lm.delegate = self
        lm.desiredAccuracy = kCLLocationAccuracyThreeKilometers
        lm.distanceFilter = 500
        lm.pausesLocationUpdatesAutomatically = false
    }

    /// Ved oppstart: fortsett å følge toget hvis Jobb ble stoppet midt i (varselet i iOS står uansett)
    func gjenoppta() {
        guard alle.isEmpty, let d = UserDefaults.standard.data(forKey: Self.lagerNokkel),
              let lagret = try? JSONDecoder().decode([Tilstand].self, from: d) else { return }
        alle = lagret.filter { Date().timeIntervalSince($0.valg.startet) < maks($0.valg) }
        if !alle.isEmpty { kjor() }
    }

    /// Avgang: noen timer holder. Før toget kommer: kan være natta før.
    private func maks(_ v: Valg) -> TimeInterval { v.forMin == nil ? 4 * 3600 : 18 * 3600 }

    // MARK: - Valgarket

    /// Har Tor sagt nei til varsler for Jobb i iOS? Da kommer ingen togvarsler (gjennomgang 12.12.2026).
    /// Utenfor hovedtråden med vilje: iOS svarer på en egen tråd.
    nonisolated static func varslerAvslaatt() async -> Bool {
        await withCheckedContinuation { k in
            UNUserNotificationCenter.current().getNotificationSettings { s in
                k.resume(returning: s.authorizationStatus == .denied)
            }
        }
    }

    /// Åpner Jobb i iOS-innstillingene, på siden for varsler
    static func aapneVarselInnstillinger() {
        guard let url = URL(string: UIApplication.openNotificationSettingsURLString) ?? URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }

    /// Tor trykket på en stasjon i Tog: vis systemets valgark
    func velg(_ d: [String: Any]) {
        guard let origin = d["origin"] as? String, let trainId = d["trainId"] as? String, let date = d["date"] as? String,
              let stopId = d["stopId"] as? String, let navn = d["navn"] as? String else { return }
        let tog = d["tog"] as? String ?? trainId
        let siste = d["siste"] as? Bool ?? false
        let valg = Valg(origin: origin, trainId: trainId, date: date, stopId: stopId, navn: navn, tog: tog)
        // Varselstatusen hentes rett før arket vises (iOS svarer på noen millisekunder)
        Task {
            let utenVarsler = await Self.varslerAvslaatt()
            self.visValg(valg, siste: siste, utenVarsler: utenVarsler)
        }
    }

    private func visValg(_ valg: Valg, siste: Bool, utenVarsler: Bool) {
        // Uten posisjon stopper iOS Jobb i bakgrunnen, og da kommer ikke varselet – si det der valget tas
        let utenPosisjon = lm.authorizationStatus == .denied || lm.authorizationStatus == .restricted
        let melding: String? = utenVarsler && utenPosisjon ? "Varsler og posisjon er slått av for Jobb. Da kommer ingen togvarsler."
            : utenVarsler ? "Varsler er slått av for Jobb. Da kommer ingen togvarsler."
            : utenPosisjon ? "Posisjon er slått av for Jobb. Da kommer varselet om avgang bare mens Jobb er åpen." : nil
        let ark = UIAlertController(title: "\(valg.tog) · \(valg.navn)", message: melding, preferredStyle: .actionSheet)
        if utenVarsler {
            ark.addAction(UIAlertAction(title: "Slå på varsler i Innstillinger", style: .default) { _ in Self.aapneVarselInnstillinger() })
        }
        let gaar = alle.first { $0.valg.nokkel == valg.nokkel && $0.valg.forMin == nil }
        let kommer = alle.first { $0.valg.nokkel == valg.nokkel && $0.valg.forMin != nil }
        if let gaar {
            ark.addAction(UIAlertAction(title: "Slutt å varsle når toget går", style: .destructive) { _ in self.stopp(gaar.valg.id) })
        } else if !siste {
            ark.addAction(UIAlertAction(title: "Varsle når toget går herfra", style: .default) { _ in self.start(valg) })
        }
        if let kommer {
            ark.addAction(UIAlertAction(title: "Slutt å varsle før toget kommer (\(kommer.valg.forMin ?? 0) min)", style: .destructive) { _ in self.stopp(kommer.valg.id) })
        } else {
            ark.addAction(UIAlertAction(title: "Varsle før toget kommer hit", style: .default) { _ in self.velgMinutter(valg) })
        }
        ark.addAction(UIAlertAction(title: "Avbryt", style: .cancel))
        vis(ark)
    }

    private func velgMinutter(_ valg: Valg) {
        let ark = UIAlertController(title: "Varsle før \(valg.tog) er ventet på \(valg.navn)", message: "Flyttes hvis toget kommer tidligere eller blir forsinket.", preferredStyle: .actionSheet)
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
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [valg.varselId])
        alle.removeAll { $0.valg.id == valg.id }
        alle.append(Tilstand(valg: valg))
        feil = 0
        kjor()
    }

    private func kjor() {
        if lm.authorizationStatus == .notDetermined { lm.requestWhenInUseAuthorization() }
        lm.allowsBackgroundLocationUpdates = true
        lm.showsBackgroundLocationIndicator = true
        lm.startUpdatingLocation()
        if timer == nil {
            timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { _ in Task { @MainActor in await TogVarsel.shared.sjekk() } }
        }
        endret?(nokler)
        Task { await sjekk() }
    }

    /// Stopper én følging (id), eller alt når id er nil
    func stopp(_ id: String? = nil, fjernVarsel: Bool = true) {
        let borte = alle.filter { id == nil || $0.valg.id == id }
        if fjernVarsel { UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: borte.map(\.valg.varselId)) }
        alle.removeAll { id == nil || $0.valg.id == id }
        endret?(nokler)
        guard alle.isEmpty else { return }
        LiveAktivitet.folg = nil
        timer?.invalidate(); timer = nil
        lm.stopUpdatingLocation()
        lm.allowsBackgroundLocationUpdates = false
    }

    private func lagre() {
        if !alle.isEmpty, let d = try? JSONEncoder().encode(alle) { UserDefaults.standard.set(d, forKey: Self.lagerNokkel) }
        else { UserDefaults.standard.removeObject(forKey: Self.lagerNokkel) }
    }

    private func oppdater(_ id: String, _ endring: (inout Tilstand) -> Void) {
        guard let i = alle.firstIndex(where: { $0.valg.id == id }) else { return }
        endring(&alle[i])
    }

    // MARK: - Hvert minutt

    private func sjekk() async {
        guard !alle.isEmpty, !henter else { return }
        henter = true; defer { henter = false }
        for x in alle where Date().timeIntervalSince(x.valg.startet) > maks(x.valg) {
            if !x.varslet, x.valg.forMin == nil { varsle(tittel: "Sluttet å følge \(x.valg.tog)", tekst: "Fikk ikke avgang fra \(x.valg.navn).") }
            stopp(x.valg.id, fjernVarsel: false)
        }
        // Hent hvert tog én gang, selv om flere stasjoner på det følges
        var togene: [String: [[String: Any]]] = [:]
        var bomtet = false
        var visning: [(JobbFolgTog, Date)] = []
        for x in alle {
            let v = x.valg
            let k = v.origin + "|" + v.trainId + "|" + v.date
            if togene[k] == nil, let s = await hent(v) { togene[k] = s }
            guard let stops = togene[k] else { bomtet = true; continue }
            guard alle.contains(where: { $0.valg.id == v.id }),
                  let ti = stops.firstIndex(where: { "\($0["stopId"] ?? "")" == v.stopId }) else { continue }
            let s = stops[ti]
            // Siste stasjon toget faktisk har vært ved
            let pos = stops.indices.last { stops[$0]["actualDepartureTime"] is String || stops[$0]["actualArrivalTime"] is String } ?? -1
            let f = v.forMin != nil ? forKommer(v, stops, ti, s, pos) : forAvgang(v, stops, ti, s, pos)
            if let f { visning.append((f, tid(s, ["estimatedArrivalTime", "scheduledArrivalTime", "estimatedDepartureTime", "scheduledDepartureTime"]) ?? .distantFuture)) }
        }
        if bomtet {
            feil += 1
            // 15 minutter uten svar: si fra én gang (varsler som står i iOS kommer uansett)
            if feil == 15 {
                let naar = alle.compactMap(\.tidligste).min().map { " Varselet står på \(JobbTekst.kl($0))." } ?? ""
                varsle(tittel: "Jobb får ikke kontakt med TOPAS", tekst: "Åpne Jobb og sjekk at du er logget inn.\(naar)")
            }
        } else { feil = 0 }
        // Live-aktiviteten viser stasjonen toget kommer til først
        if !alle.isEmpty, let forst = visning.min(by: { $0.1 < $1.1 }) { LiveAktivitet.folg = forst.0 }
    }

    /// «Varsle før toget kommer hit»
    private func forKommer(_ v: Valg, _ stops: [[String: Any]], _ ti: Int, _ s: [String: Any], _ pos: Int) -> JobbFolgTog? {
        let minutter = v.forMin ?? 30
        if let kom = tid(s, ["actualArrivalTime", "actualDepartureTime"]) {
            UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [v.varselId])
            varsle(tittel: "\(v.tog) er på \(v.navn)", tekst: ["Kom \(JobbTekst.kl(kom))", avvik(s)].filter { !$0.isEmpty }.joined(separator: " · "), lyd: Self.floyte)
            stopp(v.id, fjernVarsel: false); return nil
        }
        let ventet = tid(s, ["estimatedArrivalTime", "scheduledArrivalTime", "estimatedDepartureTime", "scheduledDepartureTime"])
        var tidligste = alle.first { $0.valg.id == v.id }?.tidligste
        if let ventet {
            let ny = ventet.addingTimeInterval(Double(-minutter * 60))
            let forrige = tidligste
            // Tidligere: flyttes alltid fram. Senere (toget er forsinket): flyttes bare når toget har startet, så
            // forsinkelsen er reell – før det er beregningen bare ruta (feiljakt 2026-12-12-gk-jobb-15).
            tidligste = pos >= 0 ? ny : min(forrige ?? ny, ny)
            let varslet = alle.first { $0.valg.id == v.id }?.varslet ?? false
            if forrige != tidligste, !varslet, let tidligste { planlegg(v, tidligste, ventet) }
            oppdater(v.id) { $0.tidligste = tidligste; if let t = tidligste, t <= Date() { $0.varslet = true } }
        }
        let status = pos == ti ? "På \(v.navn)" : pos >= 0 ? "Ved \(navn(stops[pos]))" : "Ikke startet"
        let info = [pos >= 0 ? avvik(stops[pos]) : "", tidligste.map { "varsel \(JobbTekst.kl($0))" } ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
        return JobbFolgTog(tog: v.tog, status: status, info: info, kl: ventet, fra: navn(stops[0]), til: v.navn,
                           andel: ti > 0 ? Double(max(pos, 0)) / Double(ti) : 0)
    }

    /// Legger varselet inn i iOS på forhånd, så det kommer selv om Jobb ikke kjører da.
    /// Samme id hver gang, så et nytt erstatter det gamle.
    private func planlegg(_ v: Valg, _ naar: Date, _ ventet: Date) {
        let c = UNMutableNotificationContent()
        c.title = "\(v.tog) er ventet på \(v.navn) \(JobbTekst.kl(ventet))"
        c.body = "Om ca. \(max(Int(ventet.timeIntervalSince(naar) / 60), 0)) min. Trykk for å se toget i Jobb."
        c.sound = Self.floyte
        c.interruptionLevel = .timeSensitive
        let om = naar.timeIntervalSinceNow
        let trigger: UNNotificationTrigger? = om > 1 ? UNTimeIntervalNotificationTrigger(timeInterval: om, repeats: false) : nil
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: v.varselId, content: c, trigger: trigger))
    }

    /// «Varsle når toget går herfra»
    private func forAvgang(_ v: Valg, _ stops: [[String: Any]], _ ti: Int, _ s: [String: Any], _ pos: Int) -> JobbFolgTog? {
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
        let varslet = alle.first { $0.valg.id == v.id }?.varslet ?? false
        if let gikk, !varslet {
            oppdater(v.id) { $0.varslet = true }
            varsle(tittel: "\(v.tog) har gått fra \(v.navn)", tekst: ["Gikk \(JobbTekst.kl(gikk))", avvik(s)].filter { !$0.isEmpty }.joined(separator: " · "), lyd: Self.floyte)
        }
        // Ferdig når toget er ved neste stasjon (eller har passert den)
        if gikk != nil, pos >= ni { stopp(v.id); return nil }
        return JobbFolgTog(tog: v.tog, status: status, info: info, kl: kl, fra: navn(stops[0]), til: navn(neste),
                           andel: ni > 0 ? Double(max(pos, 0)) / Double(ni) : 0)
    }

    // MARK: - Hjelpere

    private func hent(_ v: Valg) async -> [[String: Any]]? { await Self.hent(origin: v.origin, trainId: v.trainId, date: v.date) }
    private func navn(_ x: [String: Any]) -> String { Self.navn(x) }
    private func tid(_ x: [String: Any], _ felt: [String]) -> Date? { Self.tid(x, felt) }

    /// Stoppene til et tog fra TOPAS (/api/departure), med innloggingen i appen. Brukes også av Kjoring.
    static func hent(origin: String, trainId: String, date: String) async -> [[String: Any]]? {
        // Adressen kommer fra siden i appen: bare arbeidsgiverens egne https-sider får innloggingen med seg
        // (gjennomgang 12.12.2026)
        guard let vert = URL(string: origin)?.host?.lowercased(), origin.lowercased().hasPrefix("https://"),
              vert == "vy.no" || vert.hasSuffix(".vy.no") else { return nil }
        guard var k = URLComponents(string: origin + "/api/departure") else { return nil }
        k.queryItems = [URLQueryItem(name: "trainId", value: trainId), URLQueryItem(name: "date", value: date)]
        guard let url = k.url else { return nil }
        // Samme informasjonskapsler som TOPAS-siden i appen bruker
        let kaker = await alleKaker()
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        HTTPCookie.requestHeaderFields(with: kaker.filter { kake in
            let domene = kake.domain.trimmingCharacters(in: CharacterSet(charactersIn: ".")).lowercased()
            return vert == domene || vert.hasSuffix("." + domene)
        })
            .forEach { req.setValue($0.value, forHTTPHeaderField: $0.key) }
        guard let res = try? await nettOkt.data(for: req),
              let svar = res.1 as? HTTPURLResponse, svar.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: res.0) as? [String: Any],
              let stops = json["stops"] as? [[String: Any]] else { return nil }
        // Fornyer TOPAS innloggingen i svaret, får nettsiden i appen den også – som når siden selv henter
        if svar.url?.host?.lowercased() == vert, let felt = svar.allHeaderFields as? [String: String] {
            for k in HTTPCookie.cookies(withResponseHeaderFields: felt, for: url) { WKWebsiteDataStore.default().httpCookieStore.setCookie(k, completionHandler: nil) }
        }
        return stops
    }

    /// Egen nettøkt uten eget kakelager og mellomlager. URLSession.shared husker informasjonskapslene fra svarene og kan bruke
    /// dem i stedet for dem fra nettsiden. Da slutter posisjonen å komme når Tor har logget inn på nytt (feiljakt 25.12.2026).
    private static let nettOkt: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.httpCookieStorage = nil
        c.httpShouldSetCookies = false
        c.urlCache = nil
        return URLSession(configuration: c)
    }()
    private static var sisteKaker: [HTTPCookie] = []
    /// Informasjonskapslene fra nettsiden. WebKit kan la være å svare mens appen ligger i bakgrunnen: etter 5 s brukes de forrige,
    /// så hentingen hvert minutt ikke blir hengende for alltid.
    private static func alleKaker() async -> [HTTPCookie] {
        let nye = try? await WebStore.medTidsgrense(5, navn: "Innloggingen") { await WKWebsiteDataStore.default().httpCookieStore.allCookies() } as? [HTTPCookie]
        if let nye { sisteKaker = nye }
        return sisteKaker
    }

    static func navn(_ x: [String: Any]) -> String {
        ((x["stopName"] as? String) ?? "").replacingOccurrences(of: #"\s+(stasjon|godsterminal)$"#, with: "", options: [.regularExpression, .caseInsensitive])
    }

    static func tid(_ x: [String: Any], _ felt: [String]) -> Date? {
        for f in felt { if let s = x[f] as? String, let d = dato(s) { return d } }
        return nil
    }

    private func avvik(_ x: [String: Any]) -> String {
        guard let dv = (x["departureDelay"] as? Int) ?? (x["arrivalDelay"] as? Int) else { return "" }
        return dv == 0 ? "i rute" : dv > 0 ? "+\(dv) min" : "−\(-dv) min"
    }

    private static func dato(_ iso: String) -> Date? {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.date(from: iso) ?? ISO8601DateFormatter().date(from: iso)
    }

    /// Togfløyte (to tut) på varslene om selve toget (Tor 23.12.2026). Feilmeldinger har vanlig lyd.
    private static let floyte = UNNotificationSound(named: UNNotificationSoundName("togfloyte.wav"))

    private func varsle(tittel: String, tekst: String, lyd: UNNotificationSound = .default) {
        let c = UNMutableNotificationContent()
        c.title = tittel
        c.body = tekst
        c.sound = lyd
        c.interruptionLevel = .timeSensitive
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "togvarsel-\(Date().timeIntervalSince1970)", content: c, trigger: nil))
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        // Posisjonen brukes ikke til noe – den holder bare appen i live mens toget følges
    }
}
