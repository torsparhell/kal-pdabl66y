import Foundation
import HealthKit

/// Apple Helse til flisene (Tor 28.12.2026: «Jeg ønsker kanskje å se vekten min, antall skritt, hvilepuls, søvnkvalitet»).
/// Bare lesing. Tallene leses på denne enheten og går bare til flisa på skjermen: aldri til databasen, widgeter, loggen eller
/// en KI. De vises bare på Tors profil når veggen er åpen. Hvilke målinger som finnes, står i raden «hjem.tillatt» (`helse`),
/// så nye kan komme uten nytt bygg. Kjenner ikke enheten målingen, er svaret «mangler».
@MainActor
final class RNHelse {
    static let shared = RNHelse()
    /// slag: sum, snitt, siste (én verdi for dagen), prover (hver måling), kategori (søvn o.l., fra og til), ringer
    struct Maaling: Codable, Equatable { var hk: String; var slag: String; var enhet: String?; var gang: Double?; var dager: Int? }
    static let foran = "helse."

    static let vanlige: [String: Maaling] = [
        "skritt": .init(hk: "HKQuantityTypeIdentifierStepCount", slag: "sum", enhet: "count", dager: 400),
        "distanse": .init(hk: "HKQuantityTypeIdentifierDistanceWalkingRunning", slag: "sum", enhet: "km", dager: 400),
        "energi": .init(hk: "HKQuantityTypeIdentifierActiveEnergyBurned", slag: "sum", enhet: "kcal", dager: 400),
        "trening": .init(hk: "HKQuantityTypeIdentifierAppleExerciseTime", slag: "sum", enhet: "min", dager: 400),
        "hvilepuls": .init(hk: "HKQuantityTypeIdentifierRestingHeartRate", slag: "snitt", enhet: "count/min", dager: 400),
        "hrv": .init(hk: "HKQuantityTypeIdentifierHeartRateVariabilitySDNN", slag: "snitt", enhet: "ms", dager: 400),
        "kondisjon": .init(hk: "HKQuantityTypeIdentifierVO2Max", slag: "siste", enhet: "ml/kg*min", dager: 400),
        "vekt": .init(hk: "HKQuantityTypeIdentifierBodyMass", slag: "prover", enhet: "kg", dager: 3650),
        "sovn": .init(hk: "HKCategoryTypeIdentifierSleepAnalysis", slag: "kategori", dager: 60),
        "ringer": .init(hk: "HKActivitySummaryTypeIdentifier", slag: "ringer", dager: 60),
    ]
    /// En ukjent enhet stopper hele appen i HealthKit, så bare disse slippes gjennom
    private static let enheter: Set<String> = ["count", "%", "count/min", "count/s", "kg", "g", "mg", "mcg", "lb", "m", "cm", "km", "mi", "kcal", "kJ", "s", "min", "hr", "ms", "degC", "mL", "L", "L/min", "mmHg", "m/s", "km/hr", "W", "ml/kg*min", "dBASPL", "IU", "mS", "lux", "kcal/hr*kg"]

    private let lager = HKHealthStore()

    func maaling(_ kilde: String) -> Maaling? {
        guard kilde.hasPrefix(Self.foran) else { return nil }
        let n = String(kilde.dropFirst(Self.foran.count))
        return RNTillatt.shared.helse[n] ?? Self.vanlige[n]
    }
    /// Bare Tor, bare når veggen er åpen. Elisabeths profil kan aldri få dem, uansett valg.
    static var kanVises: Bool { Vegg.shared.profil == "Tor" && Naerhet.shared.nær }

    private static func type(_ m: Maaling) -> HKObjectType? {
        guard m.hk.count < 100, m.hk.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }) else { return nil }
        if m.slag == "ringer" { return HKObjectType.activitySummaryType() }
        if m.hk.hasPrefix("HKQuantityTypeIdentifier") { return HKObjectType.quantityType(forIdentifier: HKQuantityTypeIdentifier(rawValue: m.hk)) }
        if m.hk.hasPrefix("HKCategoryTypeIdentifier") { return HKObjectType.categoryType(forIdentifier: HKCategoryTypeIdentifier(rawValue: m.hk)) }
        return nil
    }
    private func skalSpørres(_ t: HKObjectType) async -> Bool {
        await withCheckedContinuation { c in lager.getRequestStatusForAuthorization(toShare: [], read: [t]) { s, _ in c.resume(returning: s == .shouldRequest) } }
    }

    /// Spør om tilgang til målingene en flis trenger. Kalles når han legger til flisa, aldri av seg selv.
    func be(_ navn: [String]) async throws {
        guard Self.kanVises else { throw RNHandlinger.Feil("Lås opp veggen først") }
        guard HKHealthStore.isHealthDataAvailable() else { throw RNHandlinger.Feil("Helse finnes ikke på denne skjermen") }
        let typer = Set(navn.compactMap { maaling(Self.foran + $0) }.compactMap(Self.type))
        guard !typer.isEmpty else { throw RNHandlinger.Feil("Målingen finnes ikke på denne skjermen") }
        try await lager.requestAuthorization(toShare: [], read: typer)
    }

    /// Apple sier ikke om han svarte nei: da er lista bare tom. `tilgang` false betyr at det ikke er spurt ennå.
    func hent(_ kilde: String) async -> [String: Any] {
        guard Self.kanVises else { return ["status": "laast"] }
        guard HKHealthStore.isHealthDataAvailable(), let m = maaling(kilde), let t = Self.type(m) else { return ["status": "mangler"] }
        if await skalSpørres(t) { return ["status": "mangler", "tilgang": false] }
        do {
            var o = try await les(m, t)
            guard Self.kanVises else { return ["status": "laast"] }
            o["slag"] = m.slag; o["enhet"] = m.enhet
            return ["status": "klar", "data": o]
        } catch {
            // Låst iPad: Helse er kryptert til den er låst opp
            return ["status": "feil", "feil": (error as? HKError)?.code == .errorDatabaseInaccessible ? "Lås opp skjermen for å lese Helse" : "Fikk ikke lest Helse"]
        }
    }

    private func les(_ m: Maaling, _ t: HKObjectType) async throws -> [String: Any] {
        let kal = Calendar.current, dager = min(4000, max(1, m.dager ?? 120)), nå = Date()
        let fra = kal.date(byAdding: .day, value: 1 - dager, to: kal.startOfDay(for: nå)) ?? nå
        let tid = HKQuery.predicateForSamples(withStart: fra, end: nå)
        func ms(_ d: Date) -> Double { (d.timeIntervalSince1970 * 1000).rounded() }
        if m.slag == "ringer" {
            var a = kal.dateComponents([.year, .month, .day], from: fra), b = kal.dateComponents([.year, .month, .day], from: nå)
            a.calendar = kal; b.calendar = kal
            let l = try await HKActivitySummaryQueryDescriptor(predicate: HKQuery.predicate(forActivitySummariesBetweenStart: a, end: b)).result(for: lager)
            var ut: [String: Any] = [:]
            for s in l {
                guard let d = kal.date(from: s.dateComponents(for: kal)) else { continue }
                ut[Dato.dag(d)] = ["energi": s.activeEnergyBurned.doubleValue(for: .kilocalorie()), "energiMaal": s.activeEnergyBurnedGoal.doubleValue(for: .kilocalorie()),
                                   "trening": s.appleExerciseTime.doubleValue(for: .minute()), "treningMaal": s.exerciseTimeGoal?.doubleValue(for: .minute()) ?? 30,
                                   "staa": s.appleStandHours.doubleValue(for: .count()), "staaMaal": s.standHoursGoal?.doubleValue(for: .count()) ?? 12]
            }
            return ["ringer": ut]
        }
        if let k = t as? HKCategoryType {
            let l = try await HKSampleQueryDescriptor(predicates: [.categorySample(type: k, predicate: tid)], sortDescriptors: [SortDescriptor(\.endDate, order: .reverse)], limit: 6000).result(for: lager)
            return ["prover": l.reversed().map { ["fra": ms($0.startDate), "til": ms($0.endDate), "v": $0.value, "kilde": $0.sourceRevision.source.bundleIdentifier] as [String: Any] }]
        }
        guard let q = t as? HKQuantityType, let e = m.enhet, Self.enheter.contains(e) else { throw RNHandlinger.Feil("Ukjent enhet") }
        let enhet = HKUnit(from: e), gang = m.gang ?? 1
        guard q.is(compatibleWith: enhet) else { throw RNHandlinger.Feil("Ukjent enhet") }
        if m.slag == "prover" {
            let l = try await HKSampleQueryDescriptor(predicates: [.quantitySample(type: q, predicate: tid)], sortDescriptors: [SortDescriptor(\.endDate, order: .reverse)], limit: 6000).result(for: lager)
            return ["prover": l.reversed().map { [ms($0.endDate), $0.quantity.doubleValue(for: enhet) * gang] }]
        }
        // Hva som kan regnes ut, følger av målingen selv: feil valg her ville stoppet appen
        let sum = q.aggregationStyle == .cumulative, siste = m.slag == "siste" && !sum
        let valg: HKStatisticsOptions = sum ? .cumulativeSum : siste ? .mostRecent : [.discreteAverage, .discreteMin, .discreteMax]
        func samlet(_ steg: DateComponents, _ start: Date) async throws -> [HKStatistics] {
            try await HKStatisticsCollectionQueryDescriptor(predicate: .quantitySample(type: q, predicate: HKQuery.predicateForSamples(withStart: start, end: nå)), options: valg, anchorDate: kal.startOfDay(for: nå), intervalComponents: steg).result(for: lager).statistics()
        }
        func verdi(_ s: HKStatistics) -> Double? { (sum ? s.sumQuantity() : siste ? s.mostRecentQuantity() : s.averageQuantity()).map { $0.doubleValue(for: enhet) * gang } }
        var dag: [String: Double] = [:], minst: [String: Double] = [:], mest: [String: Double] = [:]
        for s in try await samlet(DateComponents(day: 1), fra) {
            let n = Dato.dag(s.startDate)
            if let v = verdi(s) { dag[n] = v }
            if !sum, !siste { minst[n] = s.minimumQuantity().map { $0.doubleValue(for: enhet) * gang }; mest[n] = s.maximumQuantity().map { $0.doubleValue(for: enhet) * gang } }
        }
        var o: [String: Any] = ["dag": dag]
        if !minst.isEmpty { o["minst"] = minst; o["mest"] = mest }
        // Time for time i dag
        var timer: [String: Double] = [:]
        for s in try await samlet(DateComponents(hour: 1), kal.startOfDay(for: nå)) { if let v = verdi(s) { timer[String(kal.component(.hour, from: s.startDate))] = v } }
        o["timer"] = timer
        // Uker (navngitt med mandagen) og måneder: sum for det som telles, snitt av dagene for resten
        var uke: [String: [Double]] = [:], måned: [String: [Double]] = [:]
        var iso = Calendar(identifier: .iso8601); iso.timeZone = kal.timeZone
        for (n, v) in dag {
            måned[String(n.prefix(7)), default: []].append(v)
            if let d = Dato.fraDag(n), let man = iso.dateInterval(of: .weekOfYear, for: d)?.start { uke[Dato.dag(man), default: []].append(v) }
        }
        func samle(_ l: [String: [Double]]) -> [String: Double] { l.mapValues { let s = $0.reduce(0, +); return sum ? s : s / Double($0.count) } }
        o["uke"] = samle(uke); o["maaned"] = samle(måned)
        return o
    }
}
