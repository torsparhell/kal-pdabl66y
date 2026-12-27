import CoreBluetooth
import Felles
import LocalAuthentication
import SwiftUI

/// Nærhet (Tor 27.12.2026): veggskjermen lytter etter Apples egne Bluetooth-pakker. Et sterkt signal betyr at et
/// Apple-produkt (klokke, iPhone, Mac) er helt inntil, og da vises e-posten. Elisabeth har Android, og ved besøk
/// står e-postflisa ikke framme. Ingen app på klokka, og ingenting lagres.
@MainActor
final class Naerhet: NSObject, ObservableObject {
    static let shared = Naerhet()
    /// dBm. Åpner ved sterkere enn «inn»; holder åpent så lenge noe er sterkere enn «ut».
    private static let inn = -55.0, ut = -68.0
    /// Uten signal så lenge: lås igjen
    private static let glemEtter: TimeInterval = 12

    @Published private(set) var nær = false
    /// Sterkeste signal akkurat nå, vises i Innstillinger så grensene kan stilles inn
    @Published private(set) var signal: Int?
    /// Alle Bluetooth-enheter skjermen har hørt siden sist, vises i Innstillinger som test
    @Published private(set) var seteller = 0
    /// Test (Tor 27.12.2026): sterkeste signal fra hva som helst de siste sekundene – merkes klokka uten navn?
    @Published private(set) var signalAlle: Int?
    private var nylig: [UUID: (rssi: Double, tid: Date)] = [:]
    /// Hvorfor det ikke lyttes (tom når alt virker)
    @Published private(set) var hindring = ""

    private var lytter: CBCentralManager?
    /// Reserve når klokka ikke merkes (Tor 27.12.2026): fingeren på hjemknappen åpner i to minutter
    private var fingerTil = Date.distantPast
    private static let fingerTid: TimeInterval = 120

    func medFinger() {
        guard !nær, lytter != nil else { return }
        let lås = LAContext()
        lås.localizedFallbackTitle = ""
        Task {
            do {
                let ok = try await lås.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: "Vis e-posten og pengene på veggen")
                if ok {
                    fingerTil = Date().addingTimeInterval(Self.fingerTid)
                    vurder()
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

    /// Måling (Tor 27.12.2026): kommer Apples data fram til appen? Skrives til feilloggen tre ganger etter oppstart.
    private var alle: [UUID: Double] = [:]
    private var maling: Task<Void, Never>?

    private func mal() {
        maling?.cancel()
        maling = Task {
            for _ in 0..<3 {
                try? await Task.sleep(for: .seconds(40))
                if Task.isCancelled { return }
                Feillogg.logg("vegg.naerhet.maling", "enheter \(alle.count), sterkest \(alle.values.max().map { Int($0) } ?? 0), Apple \(sett.count), Apple sterkest \(signal ?? 0)")
                alle = [:]
            }
        }
    }

    func start(vegg: Bool) {
        if !vegg {
            rydder?.cancel(); lytter?.stopScan(); lytter = nil
            sett = [:]; nylig = [:]; signal = nil; signalAlle = nil; nær = false; fingerTil = .distantPast
        } else if lytter == nil {
            lytter = CBCentralManager(delegate: self, queue: .main)
            mal()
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
        nylig = nylig.filter { $0.value.tid > grense }
        let alt = nylig.values.map(\.rssi).max().map { Int($0.rounded()) }
        if alt != signalAlle { signalAlle = alt }
        let sterkest = sett.values.map(\.snitt).max()
        let s = sterkest.map { Int($0.rounded()) }
        if s != signal { signal = s }
        let ny = Date() < fingerTil || (sterkest ?? -999) > (nær ? Self.ut : Self.inn)
        if seteller != alle.count { seteller = alle.count }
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
        if rssi.doubleValue < 0 {
            alle[p.identifier] = max(rssi.doubleValue, alle[p.identifier] ?? -999)
            nylig[p.identifier] = (rssi.doubleValue, Date())
        }
        // Bare Apple (produsent-ID 0x004C); 127 betyr ukjent styrke
        guard let d = advertisementData[CBAdvertisementDataManufacturerDataKey] as? Data,
              d.starts(with: [0x4C, 0x00]), rssi.doubleValue < 0 else { return }
        let gammel = sett[p.identifier]?.snitt
        let snitt = gammel.map { $0 * 0.7 + rssi.doubleValue * 0.3 } ?? rssi.doubleValue
        sett[p.identifier] = (snitt, Date())
        if !nær, snitt > Self.inn, gammel != nil { vurder() }
    }
}
