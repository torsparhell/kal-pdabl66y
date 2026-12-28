import CoreBluetooth
import UIKit
import Felles
import LocalAuthentication
import SwiftUI

/// Nærhet (Tor 27.12.2026): veggskjermen åpner når en enhet knyttet til kontoen som vises er helt inntil.
/// Ingen andre enheter åpner. iPaden ser klokka med navn (sett 27.12). Grensene stilles i Innstillinger.
@MainActor
final class Naerhet: NSObject, ObservableObject {
    static let shared = Naerhet()
    /// Valgene i Innstillinger. dBm: åpner ved sterkere enn «inn», holder åpent så lenge noe er sterkere enn «ut».
    /// Målt 27.12: klokka rett på skjermen gir -30 til -45, en halv meter unna rundt -50.
    static let btNøkkel = "naer.bt", innNøkkel = "naer.inn", utNøkkel = "naer.ut", minuttNøkkel = "naer.minutter"
    static let innStandard = -47, utStandard = -58
    /// På telefonen: 15 minutter (Tor 28.12.2026). Veggskjermen: to minutter.
    static let erTelefon = UIDevice.current.userInterfaceIdiom == .phone
    static let minuttStandard = FingerTid.standard(telefon: erTelefon)
    private static func tall(_ nøkkel: String, _ standard: Int) -> Int { UserDefaults.standard.object(forKey: nøkkel) as? Int ?? standard }
    /// Uten signal så lenge: lås igjen
    private static var glemEtter: TimeInterval { HjemRegel.naerGlem.verdi }

    @Published private(set) var nær = false
    /// Besøk (Tor 27.12.2026): veggen står låst, verken Bluetooth eller fingeren åpner
    @Published var besøk = UserDefaults.standard.bool(forKey: "naer.besok") {
        didSet {
            UserDefaults.standard.set(besøk, forKey: "naer.besok")
            VeggSynk.shared.endret()
            if besøk { lukk() }
            vurder()
        }
    }
    /// Sterkeste signal akkurat nå, vises i Innstillinger så grensene kan stilles inn
    @Published private(set) var signal: Int?
    /// Bluetooth-enheter skjermen hører nå, vises i Innstillinger
    @Published private(set) var seteller = 0
    /// En synlig Bluetooth-enhet, til lista i Innstillinger (Tor 27.12.2026). Lagres bare på skjermen.
    struct Enhet: Identifiable, Equatable, Codable {
        let id: UUID
        var navn: String?
        var merke: String?
        var styrke = 0

        var tittel: String { navn ?? merke ?? "Ukjent \(id.uuidString.prefix(4))" }

        /// Samme enhet: lik adresse, eller likt navn (adressen kan skifte)
        func treffer(_ e: Enhet) -> Bool { id == e.id || (navn != nil && navn == e.navn) }
    }
    /// En enhet som er knyttet til en konto, og dermed får åpne skjermen når kontoen vises
    struct Kobling: Codable, Identifiable, Equatable {
        var enhet: Enhet
        var konto: String
        var id: UUID { enhet.id }
    }
    private static let knyttetNøkkel = "naer.knyttet"
    @Published private(set) var knyttet: [Kobling] = UserDefaults.standard.data(forKey: knyttetNøkkel)
        .flatMap { try? JSONDecoder().decode([Kobling].self, from: $0) } ?? []

    /// Alt som er sett, med det enheten selv sender. Bare på denne skjermen.
    struct Spor: Identifiable, Equatable, Codable {
        let id: UUID
        var navn: String?
        var merke: String?
        var tjenester: [String] = []
        var sendestyrke: Int?
        var kanKobles: Bool?
        var rådata: String?
        var først = Date()
        var sist = Date()
        /// Besøk: teller på nytt etter fem minutter borte
        var ganger = 1
        var sterkest = -127

        var enhet: Enhet { Enhet(id: id, navn: navn, merke: merke) }
    }
    private static let sporNøkkel = "naer.spor"
    private var spor: [UUID: Spor] = Dictionary(
        (UserDefaults.standard.data(forKey: sporNøkkel).flatMap { try? JSONDecoder().decode([Spor].self, from: $0) } ?? []).map { ($0.id, $0) },
        uniquingKeysWith: { a, _ in a })
    private var lagret = Date()
    private var sisteRådata: [UUID: Data] = [:]

    private static let tjenesteNavn = [
        "180A": "enhetsinfo", "180D": "pulsmåler", "180F": "batteri", "1812": "tastatur eller mus", "1816": "sykkelsensor",
        "1826": "treningsapparat", "FD5A": "Samsung SmartTag", "FE1F": "Garmin", "FE2C": "Google hurtigparing",
        "FEAA": "Eddystone", "FEED": "Tile", "FEF3": "Google",
    ]

    private func noter(_ id: UUID, _ data: [String: Any], enhet: Enhet, rssi: Int) {
        var s = spor[id] ?? Spor(id: id)
        let nå = Date()
        if nå.timeIntervalSince(s.sist) > 300 { s.ganger += 1 }
        s.sist = nå
        s.navn = enhet.navn ?? s.navn
        s.merke = enhet.merke ?? s.merke
        s.sterkest = max(s.sterkest, rssi)
        if let t = data[CBAdvertisementDataTxPowerLevelKey] as? NSNumber { s.sendestyrke = t.intValue }
        if let k = data[CBAdvertisementDataIsConnectable] as? NSNumber { s.kanKobles = k.boolValue }
        // Bare når den er ny: pakkene kommer flere ganger i sekundet fra hver enhet
        if let m = data[CBAdvertisementDataManufacturerDataKey] as? Data, m != sisteRådata[id] {
            sisteRådata[id] = m
            s.rådata = m.map { String(format: "%02X", $0) }.joined()
        }
        let uuider = (data[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID] ?? [])
            + Array((data[CBAdvertisementDataServiceDataKey] as? [CBUUID: Data] ?? [:]).keys)
        for u in uuider.map(\.uuidString) {
            let tekst = Self.tjenesteNavn[u].map { "\($0) (\(u))" } ?? u
            if !s.tjenester.contains(tekst) { s.tjenester.append(tekst) }
        }
        spor[id] = s
    }

    /// Holder historikken liten: de som er sett oftest og sist beholdes
    private func lagreSpor() {
        if spor.count > 600 {
            let behold = spor.values.sorted { ($0.ganger, $0.sist) > ($1.ganger, $1.sist) }.prefix(500)
            spor = Dictionary(uniqueKeysWithValues: behold.map { ($0.id, $0) })
            sisteRådata = sisteRådata.filter { spor[$0.key] != nil }
        }
        UserDefaults.standard.set(try? JSONEncoder().encode(Array(spor.values)), forKey: Self.sporNøkkel)
        lagret = Date()
    }

    func konto(_ e: Enhet) -> String? { knyttet.first { $0.enhet.treffer(e) }?.konto }

    /// Knytter enheten til en konto, eller fjerner koblingen
    func knytt(_ e: Enhet, til konto: String?) {
        var nye = knyttet.filter { !$0.enhet.treffer(e) }
        if let konto { nye.append(Kobling(enhet: e, konto: konto)) }
        knyttet = nye
        UserDefaults.standard.set(try? JSONEncoder().encode(nye), forKey: Self.knyttetNøkkel)
        vurder()
    }

    private static let merker: [UInt16: String] = [
        0x004C: "Apple", 0x0087: "Garmin", 0x0075: "Samsung", 0x00E0: "Google", 0x0006: "Microsoft", 0x012D: "Sony",
        0x027D: "Huawei", 0x038F: "Xiaomi", 0x0157: "Amazfit", 0x006B: "Polar", 0x009F: "Suunto", 0x009E: "Bose",
    ]

    private static func merke(_ data: [String: Any]) -> String? {
        if let m = data[CBAdvertisementDataManufacturerDataKey] as? Data, m.count >= 2 {
            let nr = UInt16(m[m.startIndex]) | UInt16(m[m.startIndex + 1]) << 8
            return merker[nr] ?? String(format: "Produsent %04X", nr)
        }
        let tjenester = (data[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID] ?? []).map(\.uuidString)
        if tjenester.contains("FE1F") { return "Garmin" }
        if tjenester.contains(where: { $0.hasPrefix("ADABFB") }) { return "Fitbit" }
        return nil
    }

    /// «Lås nå» holder også Bluetooth ute en stund, ellers åpner klokka på armen straks igjen
    private var sperretTil = Date.distantPast

    func lås() {
        valgt = false
        lukk()
        sperretTil = Date().addingTimeInterval(HjemRegel.naerSperre.verdi)
        vurder()
    }

    // MARK: Låsen som en bryter (Tor 28.12.2026: «la den stå som jeg velger til jeg velger noe annet»)

    /// Hvordan låsen virker her. Fra serveren (RNTillatt), med standarden per enhet.
    var regel: LåsRegel { RNTillatt.shared.lås }
    /// Elisabeth er logget inn på denne enheten og profilen hennes vises: da gjelder låsen hennes som før
    private var hennes: Bool { Vegg.shared.profil == "Elisabeth" && ElisabethOkt.shared.innlogget }
    /// Det han sist valgte med låseknappen. Verken profilbytte, Besøk eller omstart endrer det.
    private var valgt = UserDefaults.standard.object(forKey: "naer.valgt") as? Bool ?? (Naerhet.erTelefon && (UserDefaults.standard.object(forKey: "naer.til") as? Date ?? .distantPast) > Date()) {
        didSet { if valgt != oldValue { UserDefaults.standard.set(valgt, forKey: "naer.valgt") } }
    }
    private var husker: Bool { regel.husk && !hennes }
    /// Åpnet med knappen eller fingeren, og gjelder fortsatt
    private var holdt: Bool { husker ? valgt : Date() < fingerTil }
    /// Symbolet på låseknappen når den er låst, og det skjermleseren sier
    var ikon: String { regel.finger || hennes ? "touchid" : "lock.fill" }
    var låsOppTekst: String { regel.finger || hennes ? "Lås opp med fingeren" : "Lås opp" }
    /// Regelen på serveren er endret
    func nyRegel() { if vises { vurder(); objectWillChange.send() } }

    private func åpneEnStund() {
        valgt = true
        åpnet = Date()
        fingerTil = frist(fra: Date())
        sperretTil = .distantPast
        vurder()
    }

    private func frist(fra: Date) -> Date {
        FingerTid.til(minutter: Self.tall(Self.minuttNøkkel, Self.minuttStandard), standard: Self.minuttStandard, fra: fra)
    }

    /// Fingeren holder ikke åpent lenger. En knyttet Bluetooth-enhet på veggskjermen kan fortsatt åpne.
    private func lukk() { fingerTil = .distantPast; åpnet = nil }

    /// Den andre profilen er valgt: tilbake til Tor trengs fingeren på nytt
    func byttetProfil() { lukk(); vurder() }

    /// Tiden er endret i Innstillinger: gjelder også åpningen som er i gang, regnet fra da fingeren åpnet
    func nyTid() {
        guard let åpnet, Date() < fingerTil else { return }
        fingerTil = frist(fra: åpnet)
        vurder()
    }

    /// Hvorfor det ikke lyttes (tom når alt virker)
    @Published private(set) var hindring = ""

    private var lytter: CBCentralManager?
    /// Reserve når klokka ikke merkes (Tor 27.12.2026): fingeren på hjemknappen åpner i de valgte minuttene
    /// På telefonen huskes tiden også når systemet stopper appen i bakgrunnen, så den varer når han bytter mellom apper.
    private var fingerTil = Naerhet.erTelefon ? UserDefaults.standard.object(forKey: "naer.til") as? Date ?? .distantPast : .distantPast {
        didSet { if Self.erTelefon, fingerTil != oldValue { UserDefaults.standard.set(fingerTil == .distantPast ? nil : fingerTil, forKey: "naer.til") } }
    }
    private var åpnet: Date?

    private override init() {
        super.init()
        guard Self.erTelefon else { return }
        // Er tiden ute mens appen lå i bakgrunnen, låses det før noe tegnes
        NotificationCenter.default.addObserver(self, selector: #selector(framme), name: UIApplication.willEnterForegroundNotification, object: nil)
    }
    @objc private func framme() { if innlogget { vurder() } }

    func medFinger() {
        guard !nær, !besøk, RNBro.shared.modus?.skjul != true, vises else { return }
        // Bryteren: ett trykk. Swift må selv ha sett trykket, så koden over nett aldri åpner den alene.
        if !regel.finger, !hennes {
            guard Berøring.shared.trykket else { return }
            åpneEnStund()
            return
        }
        let lås = LAContext()
        lås.localizedFallbackTitle = ""
        Task {
            do {
                let ok = try await lås.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: Vegg.shared.profil == "Tor" ? "Vis e-posten og pengene på veggen" : "Vis flisene dine")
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
    private var sett: [UUID: (snitt: Double, tid: Date, enhet: Enhet)] = [:]
    private var rydder: Task<Void, Never>?
    /// En vegg er framme på denne skjermen
    private var vises = false
    private var innlogget = false

    /// `speil`: veggen vist på iPhone Duo. Da åpner bare låseknappen; Bluetooth er veggskjermens.
    func start(vegg: Bool, speil: Bool = false, innlogget: Bool = true) {
        vises = vegg || speil
        self.innlogget = innlogget
        // Telefonen er brettet sammen, eller systemet tar bilde av appen i den ytre størrelsen når han bytter app:
        // tiden fra fingeren går videre, i stedet for at det låses med en gang (Tor 28.12.2026)
        if !vises, innlogget, Self.erTelefon, lytter == nil, nær, holdt { return }
        if !vegg, lytter != nil || !speil {
            rydder?.cancel(); rydder = nil; lytter?.stopScan()
            if lytter != nil { lagreSpor() }
            lytter = nil
            sett = [:]; NaerhetListe.shared.tøm(); signal = nil; seteller = 0; nær = false; lukk()
        }
        if vegg, lytter == nil {
            lytter = CBCentralManager(delegate: self, queue: .main)
        }
        if vises { vurder() }
        if vises, rydder == nil {
            rydder = Task {
                while !Task.isCancelled {
                    vurder()
                    // Står låsen til han velger noe annet, er det ingen tid å følge når veggen ikke er framme
                    if !vises, husker || !holdt { rydder = nil; return }
                    try? await Task.sleep(for: .seconds(2))
                }
            }
        }
    }

    /// Kontoen til den som er tett ved skjermen, så veggen kan vise profilen til den som kommer (av som standard). Åpner ingenting.
    @Published private(set) var hvem: String?
    private func finnHvem(_ inn: Int, _ ut: Int, _ på: Bool) {
        var best: [String: Double] = [:]
        if på, !besøk { for v in sett.values { if let k = konto(v.enhet) { best[k] = max(best[k] ?? -999, v.snitt) } } }
        let l = best.sorted { $0.value > $1.value }
        var ny = hvem
        if let h = hvem, (best[h] ?? -999) <= Double(min(inn, ut)) { ny = nil }
        // Tydelig sterkest, så den ikke bytter fram og tilbake når begge står der
        if let f = l.first, f.value > Double(inn), l.count < 2 || f.value - l[1].value > HjemRegel.naerForskjell.verdi { ny = f.key }
        if ny != hvem { hvem = ny }
    }

    /// Grovt hvor nær en knyttet enhet er. Aldri hvilken.
    var nivå: String { signal.map { $0 > Self.tall(Self.innNøkkel, Self.innStandard) ? "naer" : Double($0) > HjemRegel.naerRommet.verdi ? "i rommet" : "langt unna" } ?? "ingen" }

    func vurder() {
        let grense = Date().addingTimeInterval(-Self.glemEtter)
        sett = sett.filter { $0.value.tid > grense }
        let alle = sett.values.map { v in
            var e = v.enhet
            e.styrke = Int(v.snitt.rounded())
            return e
        }
        // Sterkeste øverst, i små trinn så radene ikke hopper for hvert lille utslag
        let sortert = alle.sorted { a, b in
            let x = a.styrke / 4, y = b.styrke / 4
            return x != y ? x > y : a.id.uuidString < b.id.uuidString
        }
        let liste = NaerhetListe.shared
        if liste.vises {
            if sortert != liste.enheter { liste.enheter = sortert }
            let historikk = spor.values.sorted { ($0.ganger, $0.sist) > ($1.ganger, $1.sist) }
            if historikk != liste.spor { liste.spor = historikk }
        }
        if Date().timeIntervalSince(lagret) > 60 { lagreSpor() }
        // Bare enheter knyttet til kontoen som vises. Elisabeths fliser har ikke Tors e-post eller penger.
        let profil = Vegg.shared.profil
        let sterkest = sett.values.filter { konto($0.enhet) == profil }.map(\.snitt).max()
        let s = sterkest.map { Int($0.rounded()) }
        if s != signal { signal = s }
        let inn = Self.tall(Self.innNøkkel, Self.innStandard)
        let grenseNå = nær ? min(inn, Self.tall(Self.utNøkkel, Self.utStandard)) : inn
        let bt = UserDefaults.standard.object(forKey: Self.btNøkkel) as? Bool ?? true
        finnHvem(inn, Self.tall(Self.utNøkkel, Self.utStandard), bt)
        // En modus med «skjul» («Festen») gjelder som Besøk, til den går ut
        let ny = !besøk && RNBro.shared.modus?.skjul != true && (holdt || (bt && Date() > sperretTil && (sterkest ?? -999) > Double(grenseNå)))
        if seteller != sett.count { seteller = sett.count }
        if ny != nær { nær = ny }
    }
}

/// Listene til Innstillinger, fylles bare mens de vises
@MainActor
final class NaerhetListe: ObservableObject {
    static let shared = NaerhetListe()
    var vises = false
    @Published var enheter: [Naerhet.Enhet] = []
    @Published var spor: [Naerhet.Spor] = []

    func tøm() { enheter = []; spor = [] }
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
        // Ikke alle pakker har navn og merke, så det vi har sett før beholdes
        var enhet = sett[p.identifier]?.enhet ?? Enhet(id: p.identifier)
        if let navn = advertisementData[CBAdvertisementDataLocalNameKey] as? String ?? p.name, !navn.isEmpty { enhet.navn = navn }
        if let merke = Self.merke(advertisementData) { enhet.merke = merke }
        let snitt = gammel.map { ($0 + rssi.doubleValue) / 2 } ?? rssi.doubleValue
        sett[p.identifier] = (snitt, Date(), enhet)
        noter(p.identifier, advertisementData, enhet: enhet, rssi: Int(rssi.intValue))
        if !nær, snitt > Double(Self.tall(Self.innNøkkel, Self.innStandard)), gammel != nil { vurder() }
    }
}
