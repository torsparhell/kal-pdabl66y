import CoreBluetooth
import UIKit
import Felles
import LocalAuthentication
import SwiftUI

/// Nærhet (Tor 27.12.2026): et svært sterkt Bluetooth-signal betyr at noe er helt inntil veggskjermen, og da vises
/// e-posten. Test 27.12: klokka merkes, men ikke som Apple-enhet, så alle typer teller. Alt Bluetooth som legges helt
/// inntil åpner derfor. Kan slås av, og grensene stilles i Innstillinger. Ingen app på klokka, og ingenting lagres.
@MainActor
final class Naerhet: NSObject, ObservableObject {
    static let shared = Naerhet()
    /// Valgene i Innstillinger. dBm: åpner ved sterkere enn «inn», holder åpent så lenge noe er sterkere enn «ut».
    /// Målt 27.12: klokka rett på skjermen gir -30 til -45, en halv meter unna rundt -50.
    static let btNøkkel = "naer.bt", innNøkkel = "naer.inn", utNøkkel = "naer.ut", minuttNøkkel = "naer.minutter"
    static let innStandard = -47, utStandard = -58, minuttStandard = 2
    private static func tall(_ nøkkel: String, _ standard: Int) -> Int { UserDefaults.standard.object(forKey: nøkkel) as? Int ?? standard }
    /// Uten signal så lenge: lås igjen
    private static let glemEtter: TimeInterval = 12

    @Published private(set) var nær = false
    /// Sterkeste signal akkurat nå, vises i Innstillinger så grensene kan stilles inn
    @Published private(set) var signal: Int?
    /// Bluetooth-enheter skjermen hører nå, vises i Innstillinger
    @Published private(set) var seteller = 0
    private var klokke: Task<Void, Never>?
    /// «Lås nå» holder også Bluetooth ute en stund, ellers åpner klokka på armen straks igjen
    private var sperretTil = Date.distantPast

    func lås() {
        fingerTil = .distantPast
        sperretTil = Date().addingTimeInterval(60)
        vurder()
    }

    private func åpneEnStund() {
        fingerTil = Date().addingTimeInterval(TimeInterval(Self.tall(Self.minuttNøkkel, Self.minuttStandard) * 60))
        sperretTil = .distantPast
        vurder()
    }

    private struct Forespørsel: Decodable { let handling: String?; let bedt: String? }

    /// Henter det klokka har bedt om, og kvitterer så den vet at veggen fikk det
    private func hørKlokka() async {
        do {
            let minutter = Self.tall(Self.minuttNøkkel, Self.minuttStandard)
            let data = try await API.shared.rest("POST", "rpc/hjem_vegg_opplas_les", body: JSONEncoder().encode(["p_minutter": minutter]))
            let f = try JSONDecoder().decode(Forespørsel.self, from: data)
            guard let handling = f.handling, let bedt = f.bedt else { return }
            if handling == "las" { lås() } else { åpneEnStund() }
            _ = try await API.shared.rest("POST", "rpc/hjem_vegg_opplas_tatt", body: JSONEncoder().encode(["p_bedt": bedt]))
        } catch {
            // Uten nett prøves det igjen om tre sekunder; hovedskjermen viser alt at den er frakoblet
        }
    }

    /// Hvorfor det ikke lyttes (tom når alt virker)
    @Published private(set) var hindring = ""

    private var lytter: CBCentralManager?
    /// Reserve når klokka ikke merkes (Tor 27.12.2026): fingeren på hjemknappen åpner i de valgte minuttene
    private var fingerTil = Date.distantPast

    func medFinger() {
        guard !nær, lytter != nil else { return }
        let lås = LAContext()
        lås.localizedFallbackTitle = ""
        Task {
            do {
                let ok = try await lås.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: "Vis e-posten og pengene på veggen")
                if ok {
                    åpneEnStund()
                }
            } catch let feil as LAError where [.userCancel, .systemCancel, .appCancel].contains(feil.code) {
                return
            } catch {
                hindring = "Fingeravtrykk virket ikke: \(error.localizedDescription)"
                Feillogg.logg("vegg.naerhet.finger", "\(error)")
            }
        }
    }
    private var sett: [UUID: (snitt: Double, tid: Date)] = [:]
    private var rydder: Task<Void, Never>?

    func start(vegg: Bool) {
        if !vegg {
            rydder?.cancel(); klokke?.cancel(); lytter?.stopScan(); lytter = nil
            sett = [:]; signal = nil; seteller = 0; nær = false; fingerTil = .distantPast
        } else if lytter == nil {
            lytter = CBCentralManager(delegate: self, queue: .main)
            klokke = Task {
                while !Task.isCancelled {
                    if UIApplication.shared.applicationState == .active { await hørKlokka() }
                    try? await Task.sleep(for: .seconds(3))
                }
            }
            rydder = Task {
                while !Task.isCancelled {
                    vurder()
                    try? await Task.sleep(for: .seconds(2))
                }
            }
        }
    }

    private func vurder() {
        let grense = Date().addingTimeInterval(-Self.glemEtter)
        sett = sett.filter { $0.value.tid > grense }
        let sterkest = sett.values.map(\.snitt).max()
        let s = sterkest.map { Int($0.rounded()) }
        if s != signal { signal = s }
        let inn = Self.tall(Self.innNøkkel, Self.innStandard)
        let grenseNå = nær ? min(inn, Self.tall(Self.utNøkkel, Self.utStandard)) : inn
        let bt = UserDefaults.standard.object(forKey: Self.btNøkkel) as? Bool ?? true
        let ny = Date() < fingerTil || (bt && Date() > sperretTil && (sterkest ?? -999) > Double(grenseNå))
        if seteller != sett.count { seteller = sett.count }
        if ny != nær { nær = ny }
    }
}

extension Naerhet: @preconcurrency CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ c: CBCentralManager) {
        let h = switch c.state {
        case .unauthorized: "Bluetooth er ikke tillatt for Hjemme"
        case .poweredOff: "Bluetooth er av på denne skjermen"
        case .unsupported: "Skjermen har ikke Bluetooth"
        default: ""
        }
        if h != hindring { hindring = h; if !h.isEmpty { Feillogg.logg("vegg.naerhet", h) } }
        guard c.state == .poweredOn else { sett = [:]; vurder(); return }
        c.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
    }

    func centralManager(_ c: CBCentralManager, didDiscover p: CBPeripheral,
                        advertisementData: [String: Any], rssi: NSNumber) {
        // 127 betyr ukjent styrke
        guard rssi.doubleValue < 0 else { return }
        let gammel = sett[p.identifier]?.snitt
        let snitt = gammel.map { ($0 + rssi.doubleValue) / 2 } ?? rssi.doubleValue
        sett[p.identifier] = (snitt, Date())
        if !nær, snitt > Double(Self.tall(Self.innNøkkel, Self.innStandard)), gammel != nil { vurder() }
    }
}
