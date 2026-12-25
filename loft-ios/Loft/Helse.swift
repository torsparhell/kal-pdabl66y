import Felles
import Foundation
import HealthKit

/// Det Løft leser fra Apple Helse (Tor 15.12.2026: «bruk min readiness fra Apple og vekt osv. fra Helse»).
/// Apple gir ikke apper tilgang til selve readiness-scoren, så appen leser det den bygger på (søvn, HRV, hvilepuls)
/// sammenlignet med de siste 14 dagene, pluss vekt og de siste øktene (også løping o.l. som ikke er tatt i Løft).
/// Alt leses på telefonen; coachen får et kort sammendrag når den lager økta.
@MainActor
final class Helse: ObservableObject {
    static let delt = Helse()

    struct Bilde: Equatable {
        var sovnTimer: Double?
        var hrv: Double?
        var hrvSnitt: Double?
        var hvilepuls: Double?
        var hvilepulsSnitt: Double?
        var vekt: Double?
        var vekt30: Double?
        var okter: [String] = []

        /// Kort tekst til forsiden, f.eks. «Søvn 6 t 40 · HRV lavere enn vanlig · hvilepuls som vanlig».
        var linje: String? {
            var d: [String] = []
            if let s = sovnTimer { d.append("Søvn \(Int(s)) t \(Int((s - floor(s)) * 60)) min") }
            if let h = hrv, let s = hrvSnitt, s > 0 {
                let r = h / s
                d.append(r < 0.9 ? "HRV lavere enn vanlig" : r > 1.1 ? "HRV høyere enn vanlig" : "HRV som vanlig")
            }
            if let p = hvilepuls, let s = hvilepulsSnitt {
                d.append(p > s + 3 ? "hvilepuls høyere enn vanlig" : p < s - 3 ? "hvilepuls lavere enn vanlig" : "hvilepuls som vanlig")
            }
            return d.isEmpty ? nil : d.joined(separator: " · ")
        }

        /// Forslag til energi i dagsform-arket (1–5), bare når Helse har nok data.
        var foreslattEnergi: Int? {
            guard let s = sovnTimer, let h = hrv, let hs = hrvSnitt, hs > 0 else { return nil }
            var e = 3
            if s < 6 { e -= 1 }
            if s >= 7.5 { e += 1 }
            if h / hs < 0.85 { e -= 1 }
            if h / hs > 1.1 { e += 1 }
            return max(1, min(5, e))
        }

        /// Til coachen (loft-coach lag_okt).
        var somOrdbok: [String: Any] {
            var d: [String: Any] = ["siste_okter_i_helse": okter]
            if let v = sovnTimer { d["sovn_timer"] = (v * 10).rounded() / 10 }
            if let v = hrv { d["hrv_natt_ms"] = Int(v) }
            if let v = hrvSnitt { d["hrv_snitt_14d_ms"] = Int(v) }
            if let v = hvilepuls { d["hvilepuls"] = Int(v) }
            if let v = hvilepulsSnitt { d["hvilepuls_snitt_14d"] = Int(v) }
            if let v = vekt { d["vekt_kg"] = (v * 10).rounded() / 10 }
            if let v = vekt30 { d["vekt_for_30_dager_kg"] = (v * 10).rounded() / 10 }
            return d
        }
    }

    @Published var bilde = Bilde()
    private let lager = HKHealthStore()

    private var hentet: Date?
    /// Når appen kommer fram igjen: høyst hvert kvarter. Før ble Helse bare lest da «I dag» ble tegnet første gang, så
    /// neste morgen sto gårsdagens søvn og HRV der – og gikk til coachen.
    func oppfrisk() async {
        if let h = hentet, Date().timeIntervalSince(h) > 900 { await hent() }
    }

    func hent() async {
        if Skjermtest.paa { return }
        guard HKHealthStore.isHealthDataAvailable() else { return }
        let les: Set<HKObjectType> = [
            HKQuantityType(.bodyMass), HKQuantityType(.restingHeartRate), HKQuantityType(.heartRateVariabilitySDNN),
            HKCategoryType(.sleepAnalysis), HKObjectType.workoutType(), HKQuantityType(.heartRate),
        ]
        do {
            try await lager.requestAuthorization(toShare: [HKObjectType.workoutType()], read: les)
        } catch {
            Feillogg.logg("helse-tilgang", error.localizedDescription)
            return
        }
        var b = Bilde()
        let naa = Date()
        let iGarKveld = Regn.nattFra(naa)   // kl. 18 kvelden før (ko-loft-13)
        let fjorten = Calendar.current.date(byAdding: .day, value: -14, to: naa)!
        b.hrv = await snitt(.heartRateVariabilitySDNN, fra: iGarKveld, til: naa, enhet: .secondUnit(with: .milli))
        b.hrvSnitt = await snitt(.heartRateVariabilitySDNN, fra: fjorten, til: iGarKveld, enhet: .secondUnit(with: .milli))
        let bpm = HKUnit.count().unitDivided(by: .minute())
        b.hvilepuls = await siste(.restingHeartRate, enhet: bpm)?.verdi
        b.hvilepulsSnitt = await snitt(.restingHeartRate, fra: fjorten, til: naa, enhet: bpm)
        b.vekt = await siste(.bodyMass, enhet: .gramUnit(with: .kilo))?.verdi
        b.vekt30 = await siste(.bodyMass, enhet: .gramUnit(with: .kilo), for: Calendar.current.date(byAdding: .day, value: -30, to: naa)!)?.verdi
        b.sovnTimer = await sovn(siden: iGarKveld)
        b.okter = await sisteOkter()
        bilde = b
        hentet = Date()
    }

    private func snitt(_ id: HKQuantityTypeIdentifier, fra: Date, til: Date, enhet: HKUnit) async -> Double? {
        let p = HKQuery.predicateForSamples(withStart: fra, end: til)
        let d = HKStatisticsQueryDescriptor(predicate: .quantitySample(type: HKQuantityType(id), predicate: p), options: .discreteAverage)
        return try? await d.result(for: lager)?.averageQuantity()?.doubleValue(for: enhet)
    }

    private func siste(_ id: HKQuantityTypeIdentifier, enhet: HKUnit, for dato: Date = .distantFuture) async -> (verdi: Double, tid: Date)? {
        let p = HKQuery.predicateForSamples(withStart: nil, end: dato)
        let d = HKSampleQueryDescriptor(predicates: [.quantitySample(type: HKQuantityType(id), predicate: p)],
                                        sortDescriptors: [SortDescriptor(\.endDate, order: .reverse)], limit: 1)
        guard let s = try? await d.result(for: lager).first else { return nil }
        return (s.quantity.doubleValue(for: enhet), s.endDate)
    }

    private func sovn(siden: Date) async -> Double? {
        let p = HKQuery.predicateForSamples(withStart: siden, end: Date())
        let d = HKSampleQueryDescriptor(predicates: [.categorySample(type: HKCategoryType(.sleepAnalysis), predicate: p)],
                                        sortDescriptors: [], limit: HKObjectQueryNoLimit)
        guard let prover = try? await d.result(for: lager), !prover.isEmpty else { return nil }
        let sover: Set<Int> = [HKCategoryValueSleepAnalysis.asleepCore.rawValue, HKCategoryValueSleepAnalysis.asleepDeep.rawValue,
                               HKCategoryValueSleepAnalysis.asleepREM.rawValue, HKCategoryValueSleepAnalysis.asleepUnspecified.rawValue]
        // Klokka og iPhone (og andre apper) kan logge den samme natta: overlappende tider slås sammen, så søvnen
        // ikke telles dobbelt (gk 21.12.2026).
        let perioder = prover.filter { sover.contains($0.value) }.map { ($0.startDate, $0.endDate) }.sorted { $0.0 < $1.0 }
        var sek = 0.0
        var naa: (Date, Date)?
        for p in perioder {
            if let n = naa, p.0 <= n.1 { naa = (n.0, max(n.1, p.1)) }
            else { if let n = naa { sek += n.1.timeIntervalSince(n.0) }; naa = p }
        }
        if let n = naa { sek += n.1.timeIntervalSince(n.0) }
        return sek > 0 ? sek / 3600 : nil
    }

    private func sisteOkter() async -> [String] {
        let d = HKSampleQueryDescriptor(predicates: [.workout()], sortDescriptors: [SortDescriptor(\.endDate, order: .reverse)], limit: 6)
        guard let okter = try? await d.result(for: lager) else { return [] }
        let f = DateFormatter()
        f.locale = Locale(identifier: "nb_NO")
        f.dateFormat = "EEEE d. MMM"
        return okter.map { w in
            "\(f.string(from: w.startDate)): \(Self.navn(w.workoutActivityType)), \(Int(w.duration / 60)) min"
        }
    }

    static func navn(_ t: HKWorkoutActivityType) -> String {
        switch t {
        case .traditionalStrengthTraining, .functionalStrengthTraining: return "styrke"
        case .running: return "løping"
        case .walking: return "gåtur"
        case .cycling: return "sykling"
        case .hiking: return "fottur"
        case .highIntensityIntervalTraining: return "intervaller"
        case .rowing: return "roing"
        case .yoga: return "yoga"
        case .coreTraining: return "kjerne"
        case .swimming: return "svømming"
        default: return "trening"
        }
    }
}
