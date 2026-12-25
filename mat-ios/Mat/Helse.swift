import Felles
import Foundation
import HealthKit

/// Skriver næringen til Apple Helse og leser vekta derfra. Hver verdi er merket med måltidets ID, så den byttes ut når
/// måltidet endres og forsvinner når det slettes.
@MainActor
final class Helse: ObservableObject {
    static let delt = Helse()
    @Published private(set) var vekt: (naa: Double, for30: Double?)?
    @Published var paa = UserDefaults.standard.object(forKey: "helse") as? Bool ?? true { didSet { UserDefaults.standard.set(paa, forKey: "helse") } }

    private let lager = HKHealthStore()
    private static let merke = "no.sparhell.mat.maltid"
    private static let typer: [(Naering, HKQuantityType, HKUnit)] = [
        (.kcal, HKQuantityType(.dietaryEnergyConsumed), .kilocalorie()), (.protein, HKQuantityType(.dietaryProtein), .gram()),
        (.karbo, HKQuantityType(.dietaryCarbohydrates), .gram()), (.fett, HKQuantityType(.dietaryFatTotal), .gram()),
        (.mettet, HKQuantityType(.dietaryFatSaturated), .gram()), (.fiber, HKQuantityType(.dietaryFiber), .gram()),
        (.sukker, HKQuantityType(.dietarySugar), .gram()), (.jern, HKQuantityType(.dietaryIron), .gramUnit(with: .milli)),
    ]

    private func tilgang() async -> Bool {
        if Skjermbilde.paa { if !Skjermbilde.er("uka-tom") { vekt = (81.4, 82.9) }; return false }
        guard paa, HKHealthStore.isHealthDataAvailable() else { return false }
        do {
            try await lager.requestAuthorization(toShare: Set(Self.typer.map(\.1)), read: [HKQuantityType(.bodyMass)])
            return true
        } catch {
            Feillogg.logg("helse", "Fikk ikke tilgang til Helse", feil: error)
            return false
        }
    }

    func skriv(_ m: Maltid) async {
        guard !m.varer.isEmpty, await tilgang() else { return }
        await fjern(m.id)
        let prover = Self.typer.compactMap { n, t, e -> HKQuantitySample? in
            let v = m.verdi(n)
            guard v > 0, lager.authorizationStatus(for: t) == .sharingAuthorized else { return nil }
            return HKQuantitySample(type: t, quantity: HKQuantity(unit: e, doubleValue: v), start: m.tid, end: m.tid,
                                    metadata: [Self.merke: m.id.uuidString, HKMetadataKeyFoodType: m.tittel])
        }
        guard !prover.isEmpty else { return }
        do { try await lager.save(prover) } catch { Feillogg.logg("helse", "Kunne ikke skrive til Helse", feil: error) }
    }

    func slett(_ id: UUID) async {
        guard paa, HKHealthStore.isHealthDataAvailable() else { return }
        await fjern(id)
    }

    private func fjern(_ id: UUID) async {
        let p = HKQuery.predicateForObjects(withMetadataKey: Self.merke, allowedValues: [id.uuidString])
        for (_, t, _) in Self.typer where lager.authorizationStatus(for: t) == .sharingAuthorized {
            _ = try? await lager.deleteObjects(of: t, predicate: p)   // finnes ingen fra før, svarer Helse med en feil – det er greit
        }
    }

    func hentVekt() async {
        guard await tilgang() else { return }
        guard let naa = await siste(for: Date()) else { return }
        vekt = (naa, await siste(for: Calendar.current.date(byAdding: .day, value: -30, to: Date()) ?? Date()))
    }

    private func siste(for dato: Date) async -> Double? {
        let p = HKQuery.predicateForSamples(withStart: nil, end: dato)
        let d = HKSampleQueryDescriptor(predicates: [.quantitySample(type: HKQuantityType(.bodyMass), predicate: p)], sortDescriptors: [SortDescriptor(\.endDate, order: .reverse)], limit: 1)
        return try? await d.result(for: lager).first?.quantity.doubleValue(for: .gramUnit(with: .kilo))
    }
}
