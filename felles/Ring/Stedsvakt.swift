#if os(iOS)
import CoreLocation
import Felles
import MapKit

/// Et sted appen vil vite om: ringen rundt det, og om den skal si fra når Tor kommer eller drar.
struct Ringsted: Equatable {
    var id: String
    var lat: Double
    var lon: Double
    var radius: Double = 200
    var vedAnkomst: Bool
}

/// Stedsvakta: iOS vekker appen når Tor går inn i eller ut av en ring, også når den er lukket.
@MainActor
final class Stedsvakt: NSObject {
    static let felles = Stedsvakt()
    private var posisjon: CLLocationManager?
    /// Kalles med id-en til stedet. Settes før `koble()`.
    var hendt: (@MainActor (_ id: String, _ ankom: Bool) async -> Void)?
    var lovEndret: (@MainActor () async -> Void)?

    /// Må kalles ved oppstart, også når iOS starter appen i bakgrunnen.
    func koble() {
        guard posisjon == nil else { return }
        let p = CLLocationManager()
        p.delegate = self
        posisjon = p
    }

    /// `venter`: iOS spør akkurat nå. `bareIBruk`: telefonen kan ikke ringe når appen er lukket.
    enum Lov: String { case alltid, venter, bareIBruk, av }
    private static let spurtNokkel = "ring.spurtAlltid"

    /// Hva Tor har svart, uten å spørre om noe.
    var lov: Lov {
        koble()
        switch posisjon?.authorizationStatus {
        case .authorizedAlways: return .alltid
        case .authorizedWhenInUse: return UserDefaults.standard.bool(forKey: Self.spurtNokkel) ? .bareIBruk : .venter
        case .notDetermined: return .venter
        default: return .av
        }
    }

    /// Ber om «Alltid». iOS viser det spørsmålet bare én gang; etter et nei skjer det ingenting mer. Før svarte dette «i orden»
    /// også da, så bryteren så ut som den virket (feiljakt 25.12.2026).
    func beOmLov() -> Lov {
        let naa = lov
        guard naa == .venter, let p = posisjon else { return naa }
        if p.authorizationStatus == .notDetermined {
            p.requestWhenInUseAuthorization()
        } else {
            UserDefaults.standard.set(true, forKey: Self.spurtNokkel)
            p.requestAlwaysAuthorization()
        }
        return .venter
    }

    /// Det som skal stå i banneret, eller nil når det er i orden. Høyst én gang i døgnet, ellers maste det hver gang appen åpnes.
    /// `straks`: Tor har nettopp slått på bryteren og skal ha svaret med en gang.
    static func varsel(_ lov: Lov, app: String, straks: Bool) -> String? {
        let d = UserDefaults.standard, nokkel = "ring.varslet"
        guard lov == .bareIBruk || lov == .av else {
            if lov == .alltid { d.removeObject(forKey: nokkel) }
            return nil
        }
        guard straks || Date().timeIntervalSince1970 - d.double(forKey: nokkel) > 24 * 3600 else { return nil }
        d.set(Date().timeIntervalSince1970, forKey: nokkel)
        return lov == .av
            ? "Telefonen kan ikke ringe deg: \(app) får ikke bruke posisjonen. Åpne Innstillinger på iPhonen, velg \(app), Posisjon og «Alltid»."
            : "Telefonen kan bare ringe deg mens \(app) er åpen. Åpne Innstillinger på iPhonen, velg \(app), Posisjon og «Alltid»."
    }

    /// Passer iOS på dette stedet nå?
    func passerPaa(_ id: String) -> Bool {
        koble()
        return posisjon?.monitoredRegions.contains { $0.identifier == id } == true
    }

    /// Passer på akkurat disse stedene (høyst 15; iOS tillater 20).
    func pass(paa steder: [Ringsted]) {
        koble()
        guard let p = posisjon, CLLocationManager.isMonitoringAvailable(for: CLCircularRegion.self) else { return }
        let onsket = Array(steder.prefix(15))
        for r in p.monitoredRegions where !onsket.contains(where: { $0.id == r.identifier }) { p.stopMonitoring(for: r) }
        for s in onsket {
            let r = CLCircularRegion(center: CLLocationCoordinate2D(latitude: s.lat, longitude: s.lon),
                                     radius: max(s.radius, 100), identifier: s.id)
            r.notifyOnEntry = s.vedAnkomst
            r.notifyOnExit = !s.vedAnkomst
            if let gammel = p.monitoredRegions.first(where: { $0.identifier == s.id }) as? CLCircularRegion,
               gammel.center.latitude == s.lat, gammel.center.longitude == s.lon { continue }
            p.startMonitoring(for: r)
        }
    }

    /// Finner et sted ut fra navnet (Apples kartsøk, gratis). Svaret huskes på enheten.
    static func finn(_ sok: String, naer: CLLocationCoordinate2D?) async -> CLLocationCoordinate2D? {
        let nokkel = "ringsted." + sok.lowercased()
        if let k = UserDefaults.standard.array(forKey: nokkel) as? [Double], k.count == 2 {
            return CLLocationCoordinate2D(latitude: k[0], longitude: k[1])
        }
        let q = MKLocalSearch.Request()
        q.naturalLanguageQuery = sok
        if let naer { q.region = MKCoordinateRegion(center: naer, latitudinalMeters: 30_000, longitudinalMeters: 30_000) }
        let treff: MKMapItem?
        do { treff = try await MKLocalSearch(request: q).start().mapItems.first }
        catch let e as MKError where e.code == .placemarkNotFound { treff = nil }
        catch { return nil }   // uten nett: prøves igjen neste gang
        guard let m = treff else {
            // Sies fra én gang per sted, så feilloggen ikke fylles (feiljakt 25.12.2026)
            if !UserDefaults.standard.bool(forKey: nokkel + ".mangler") {
                UserDefaults.standard.set(true, forKey: nokkel + ".mangler")
                Feillogg.logg("ring", "Fant ikke «\(sok)» på kartet, så telefonen ringer ikke når du kommer dit.")
            }
            return nil
        }
        UserDefaults.standard.removeObject(forKey: nokkel + ".mangler")
        let k = m.location.coordinate
        UserDefaults.standard.set([k.latitude, k.longitude], forKey: nokkel)
        return k
    }
}

extension Stedsvakt: @preconcurrency CLLocationManagerDelegate {
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let s = manager.authorizationStatus
        if s == .authorizedWhenInUse || s == .authorizedAlways { Task { await lovEndret?() } }
    }

    func locationManager(_ manager: CLLocationManager, didEnterRegion region: CLRegion) {
        let id = region.identifier
        Task { await hendt?(id, true) }
    }

    func locationManager(_ manager: CLLocationManager, didExitRegion region: CLRegion) {
        let id = region.identifier
        Task { await hendt?(id, false) }
    }

    func locationManager(_ manager: CLLocationManager, monitoringDidFailFor region: CLRegion?, withError error: Error) {
        Feillogg.logg("ring", "Stedsvakta feilet: \(error.localizedDescription)", feil: error)
    }
}
#endif
