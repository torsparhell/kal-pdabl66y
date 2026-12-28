import Foundation
import CoreLocation

/// Værvarsel fra MET Norway (api.met.no), samme kilde som yr.
struct Vaer: Codable {
    var hentet: Date
    var lat: Double
    var lon: Double
    var timer: [Time]

    struct Time: Codable, Identifiable {
        var tid: Date
        var temp: Double
        var vind: Double
        var symbol: String?
        var nedbor: Double?
        var id: Date { tid }
    }
}

private struct MetSvar: Decodable {
    struct Props: Decodable { let timeseries: [TS] }
    struct TS: Decodable {
        let time: String
        let data: DataD
    }
    struct DataD: Decodable {
        let instant: Instant
        let next_1_hours: Neste?
        let next_6_hours: Neste?
    }
    struct Instant: Decodable { let details: Det }
    struct Det: Decodable { let air_temperature: Double; let wind_speed: Double? }
    struct Neste: Decodable {
        let summary: Sum?
        let details: NDet?
    }
    struct Sum: Decodable { let symbol_code: String }
    struct NDet: Decodable { let precipitation_amount: Double? }
    let properties: Props
}

enum VaerTjeneste {
    static func hent(lat: Double, lon: Double) async throws -> Vaer {
        let la = String(format: "%.4f", lat), lo = String(format: "%.4f", lon)
        var req = URLRequest(url: URL(string: "https://api.met.no/weatherapi/locationforecast/2.0/compact?lat=\(la)&lon=\(lo)")!)
        req.timeoutInterval = 15   // MET treg: ikke la hele oppdateringen henge (feiljakt gj-b23-02)
        req.setValue("Hjem/0.1 github.com/torsparhell/kal-pdabl66y", forHTTPHeaderField: "User-Agent")
        let (data, resp) = try await URLSession.shared.data(for: req)
        guard (resp as? HTTPURLResponse)?.statusCode == 200 else { throw APIError.http((resp as? HTTPURLResponse)?.statusCode ?? 0, "Været") }
        let m = try JSONDecoder().decode(MetSvar.self, from: data)
        let f = ISO8601DateFormatter()
        let timer: [Vaer.Time] = m.properties.timeseries.prefix(120).compactMap { t in
            guard let d = f.date(from: t.time) else { return nil }
            let neste = t.data.next_1_hours ?? t.data.next_6_hours
            return Vaer.Time(tid: d, temp: t.data.instant.details.air_temperature,
                             vind: t.data.instant.details.wind_speed ?? 0,
                             symbol: neste?.summary?.symbol_code,
                             nedbor: t.data.next_1_hours?.details?.precipitation_amount)
        }
        return Vaer(hentet: Date(), lat: lat, lon: lon, timer: timer)
    }

    /// SF Symbol (multicolor) for MET sine symbolkoder.
    static func sfSymbol(_ kode: String?) -> String {
        guard let kode else { return "cloud" }
        let natt = kode.hasSuffix("_night")
        let base = kode.replacingOccurrences(of: "_day", with: "").replacingOccurrences(of: "_night", with: "").replacingOccurrences(of: "_polartwilight", with: "")
        if base.contains("thunder") { return "cloud.bolt.rain.fill" }
        switch base {
        case "clearsky": return natt ? "moon.stars.fill" : "sun.max.fill"
        case "fair", "partlycloudy": return natt ? "cloud.moon.fill" : "cloud.sun.fill"
        case "cloudy": return "cloud.fill"
        case "fog": return "cloud.fog.fill"
        case "lightrain": return "cloud.drizzle.fill"
        case "rain": return "cloud.rain.fill"
        case "heavyrain": return "cloud.heavyrain.fill"
        case "lightrainshowers", "rainshowers", "heavyrainshowers": return natt ? "cloud.moon.rain.fill" : "cloud.sun.rain.fill"
        default:
            if base.contains("sleet") { return "cloud.sleet.fill" }
            if base.contains("snow") { return "cloud.snow.fill" }
            return "cloud.fill"
        }
    }

    static func navn(_ kode: String?) -> String {
        guard let kode else { return "" }
        let base = kode.replacingOccurrences(of: "_day", with: "").replacingOccurrences(of: "_night", with: "").replacingOccurrences(of: "_polartwilight", with: "")
        let torden = base.hasSuffix("andthunder")
        let b = base.replacingOccurrences(of: "andthunder", with: "")
        let n: [String: String] = [
            "clearsky": "Klarvær", "fair": "Lettskyet", "partlycloudy": "Delvis skyet", "cloudy": "Skyet", "fog": "Tåke",
            "lightrain": "Lett regn", "rain": "Regn", "heavyrain": "Kraftig regn",
            "lightrainshowers": "Lette regnbyger", "rainshowers": "Regnbyger", "heavyrainshowers": "Kraftige regnbyger",
            "lightsleet": "Lett sludd", "sleet": "Sludd", "heavysleet": "Kraftig sludd",
            "lightsleetshowers": "Lette sluddbyger", "sleetshowers": "Sluddbyger", "heavysleetshowers": "Kraftige sluddbyger",
            "lightsnow": "Lett snø", "snow": "Snø", "heavysnow": "Kraftig snø",
            "lightsnowshowers": "Lette snøbyger", "snowshowers": "Snøbyger", "heavysnowshowers": "Kraftige snøbyger",
        ]
        return (n[b] ?? "") + (torden ? " og torden" : "")
    }
}

/// Henter posisjonen én gang.
@MainActor
final class Posisjon: NSObject, CLLocationManagerDelegate {
    private let mgr = CLLocationManager()
    /// Alle som venter på posisjonen. Et nytt trykk mens den hentes, venter på samme svar i stedet for å overskrive
    /// det første (som da hang for alltid – kodegjennomgang 21.12.2026, gk-hjem-24).
    private var venter: [CheckedContinuation<CLLocation, Error>] = []
    private func svar(_ r: Result<CLLocation, Error>) {
        let alle = venter
        venter.removeAll()
        for c in alle { c.resume(with: r) }
    }

    func hent() async throws -> CLLocation {
        mgr.delegate = self
        mgr.desiredAccuracy = kCLLocationAccuracyKilometer
        return try await withCheckedThrowingContinuation { c in
            venter.append(c)
            guard venter.count == 1 else { return }   // allerede i gang
            if mgr.authorizationStatus == .notDetermined { mgr.requestWhenInUseAuthorization() }
            else { mgr.requestLocation() }
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in
            switch manager.authorizationStatus {
            case .authorizedWhenInUse, .authorizedAlways: manager.requestLocation()
            case .denied, .restricted:
                svar(.failure(APIError.http(0, "Appen har ikke lov til å se posisjonen. Slå det på i Innstillinger → Hjem.")))
            default: break
            }
        }
    }
    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        Task { @MainActor in
            if let l = locations.last { svar(.success(l)) }
        }
    }
    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in svar(.failure(error)) }
    }
}

/// Vær-hjelpere for alle skjermene: iPhone-lista, veggen og Mac-vinduet (samlet her 21.12.2026, gk-hjem-27 –
/// før sto de tre steder: VaerSeksjon, VaerFlis og VaerHjelp på Mac).
enum VaerHjelp {
    static func naa(_ v: Vaer) -> Vaer.Time? { v.timer.first { $0.tid > Date().addingTimeInterval(-3600) } }
    /// Resten av dagen (fra timen nå til midnatt)
    static func resten(_ v: Vaer) -> [Vaer.Time] {
        let slutt = Calendar.current.date(bySettingHour: 23, minute: 59, second: 0, of: Date())!
        return v.timer.filter { $0.tid > Date().addingTimeInterval(-3600) && $0.tid <= slutt }
    }
    /// De neste 24 timene, time for time
    static func timeliste(_ v: Vaer) -> [Vaer.Time] {
        Array(v.timer.filter { $0.tid > Date().addingTimeInterval(-3600) }.prefix(24))
    }
    static func hvert3(_ v: Vaer) -> [Vaer.Time] {
        let t = v.timer.filter { $0.tid > Date().addingTimeInterval(-3600) }
        return Array(stride(from: 0, to: min(t.count, 18), by: 3).map { t[$0] })
    }
    static func spenn(_ v: Vaer) -> String {
        let t = resten(v).map(\.temp)
        guard let lo = t.min(), let hi = t.max(), Int(lo.rounded()) != Int(hi.rounded()) else { return "" }
        return " · \(Int(lo.rounded()))° til \(Int(hi.rounded()))°"
    }
    /// Første nedbør de neste 24 timene, timen vi er i medregnet (samme tekst som på iPaden)
    static func varsel(_ v: Vaer, naa: Date = Date()) -> String? {
        guard let f = v.timer.first(where: { $0.tid > naa.addingTimeInterval(-3600) && $0.tid < naa.addingTimeInterval(24 * 3600) && ($0.nedbor ?? 0) >= 0.3 }) else { return nil }
        let kode = f.symbol ?? ""
        let hva = kode.contains("snow") ? "Snø" : kode.contains("sleet") ? "Sludd" : "Regn"
        let kl = f.tid.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).locale(Dato.norsk))
        let dag = Calendar.current.isDateInToday(f.tid) ? "" : " i morgen"
        if f.tid <= naa { return hva + " nå" + (hva == "Regn" ? " – ta med paraply" : "") }
        return "\(hva) fra kl. \(kl)\(dag)" + (hva == "Regn" ? " – ta med paraply" : "")
    }
}
