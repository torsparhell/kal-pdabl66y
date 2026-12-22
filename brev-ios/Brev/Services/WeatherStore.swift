import Foundation
import CoreLocation
import Felles

// DayWeather og selve hentingen fra Yr ligger i Felles (felles/Sources/Felles/Yr.swift)

/// Henter værvarsel fra Yr (Meteorologisk institutt, api.met.no) for posisjonen din eller et valgt sted.
@MainActor
final class WeatherStore: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published private(set) var days: [Date: DayWeather] = [:]
    @Published private(set) var placeName: String?
    @Published var error: String?

    let settings: SettingsStore
    private let manager = CLLocationManager()
    /// Alle som venter på posisjonen (flere visninger kan spørre samtidig – feiljakt b09-08)
    private var locationVentere: [CheckedContinuation<CLLocation?, Never>] = []

    private func svarVentere(_ location: CLLocation?) {
        let ventere = locationVentere
        locationVentere = []
        for v in ventere { v.resume(returning: location) }
    }
    private var lastFetch: Date?
    private var lastCoordinate: (Double, Double)?

    init(settings: SettingsStore) {
        self.settings = settings
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    func weather(on day: Date) -> DayWeather? {
        guard settings.showWeather else { return nil }
        return days[CalendarMath.cal.startOfDay(for: day)]
    }

    /// Henter på nytt hvis det er mer enn en time siden, eller stedet er endret
    func refreshIfNeeded(force: Bool = false) async {
        guard settings.showWeather else { return }
        guard let coordinate = await coordinate() else { return }
        let same = lastCoordinate.map { abs($0.0 - coordinate.0) < 0.01 && abs($0.1 - coordinate.1) < 0.01 } ?? false
        if !force, same, let lastFetch, Date().timeIntervalSince(lastFetch) < 3600 { return }
        do {
            days = try await Yr.hent(lat: coordinate.0, lon: coordinate.1,
                                    brukerAgent: "Brev/0.4 (privat e-post- og kalenderapp; kontakt via github.com/torsparhell)",
                                    kalender: CalendarMath.cal)
            lastFetch = Date()
            lastCoordinate = coordinate
            error = nil
        } catch {
            if !KalenderFeil.avbrutt(error) { self.error = "Fikk ikke hentet været fra Yr." }
        }
    }

    // MARK: Sted

    private func coordinate() async -> (Double, Double)? {
        if let place = settings.weatherPlace {
            placeName = place.name
            return (place.latitude, place.longitude)
        }
        guard let location = await currentLocation() else {
            error = "Gi Brev tilgang til posisjon, eller velg et sted under Innstillinger → Vær."
            return nil
        }
        if let mark = try? await CLGeocoder().reverseGeocodeLocation(location).first {
            placeName = mark.locality ?? mark.name
        }
        return (location.coordinate.latitude, location.coordinate.longitude)
    }

    private func currentLocation() async -> CLLocation? {
        let status = manager.authorizationStatus
        switch status {
        case .denied, .restricted:
            return nil
        default:
            break
        }
        if status != .notDetermined, let recent = manager.location, recent.timestamp.timeIntervalSinceNow > -3600 { return recent }
        return await withCheckedContinuation { continuation in
            let førsteVenter = locationVentere.isEmpty
            locationVentere.append(continuation)
            guard førsteVenter else { return }   // posisjonen er alt bedt om
            if status == .notDetermined {
                // Vent på svaret i tillatelsesdialogen; locationManagerDidChangeAuthorization henter posisjonen etterpå
                manager.requestWhenInUseAuthorization()
            } else {
                manager.requestLocation()
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        let location = locations.last
        Task { @MainActor in self.svarVentere(location) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            // Feil mens tillatelsesdialogen står oppe: vent på svaret i stedet for å gi opp
            guard status != .notDetermined else { return }
            self.svarVentere(nil)
        }
    }

    nonisolated private static func isAuthorized(_ status: CLAuthorizationStatus) -> Bool {
        #if os(iOS)
        return status == .authorizedWhenInUse || status == .authorizedAlways
        #else
        return status == .authorizedAlways
        #endif
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            if Self.isAuthorized(status), !self.locationVentere.isEmpty {
                self.manager.requestLocation()
            } else if status == .denied || status == .restricted {
                self.svarVentere(nil)
            }
        }
    }

    /// Søk etter et sted (for «Endre sted»)
    static func search(_ text: String) async -> [WeatherPlace] {
        guard let marks = try? await CLGeocoder().geocodeAddressString(text) else { return [] }
        return marks.compactMap { mark in
            guard let loc = mark.location else { return nil }
            let name = [mark.locality ?? mark.name, mark.administrativeArea].compactMap { $0 }.joined(separator: ", ")
            return WeatherPlace(name: name.isEmpty ? text : name,
                                latitude: loc.coordinate.latitude, longitude: loc.coordinate.longitude)
        }
    }
}
