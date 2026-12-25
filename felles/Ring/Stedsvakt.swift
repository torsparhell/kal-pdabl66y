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

    /// Ber om «Alltid». false = posisjonen er slått av for appen.
    func beOmLov() -> Bool {
        koble()
        guard let p = posisjon else { return false }
        switch p.authorizationStatus {
        case .notDetermined: p.requestWhenInUseAuthorization()
        case .authorizedWhenInUse: p.requestAlwaysAuthorization()
        case .authorizedAlways: break
        default: return false
        }
        return true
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
        guard let svar = try? await MKLocalSearch(request: q).start(), let m = svar.mapItems.first else { return nil }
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
