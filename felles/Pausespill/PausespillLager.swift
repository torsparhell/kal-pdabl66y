// Hvor spillene lagres (22.12.2026, da Spill ble en egen app). Fremgangen ligger i app-gruppen, så Spill og Gjøreliste på
// samme enhet deler den: påbegynte spill, rekker og rekorder. Alt lagres med en gang (autolagring).
//
// Før lå alt i Gjørelistes egne innstillinger. Gjøreliste kopierer det over første gang den nye versjonen startes
// (`PausespillLager.start()`). Originalen slettes aldri.
import SwiftUI
#if os(iOS)
import UIKit
#else
import AppKit
#endif

/// Det alle spillenes lagrede tilstander kan, så de kan flyttes og deles mellom apper.
protocol PausespillFremgang: Codable, Equatable {
    /// Ingenting er gjort i spillet ennå
    var urort: Bool { get }
    /// Midt i et spill
    var paagaar: Bool { get }
    /// Ta med rekker og rekorder fra den andre tilstanden, så de aldri blir lavere
    mutating func taMedRekorder(_ andre: Self)
    /// Samme spill (sudoku ser bort fra klokka)
    func sammeSpill(_ andre: Self) -> Bool
}

extension PausespillFremgang {
    func sammeSpill(_ andre: Self) -> Bool { self == andre }

    /// Begge appene har fremgang når Gjørelistes flyttes over. Det Tor alt hadde, går foran, men et urørt eller ferdig spill
    /// fortrenger aldri et som er i gang. Rekorder tas med fra begge.
    func slaattSammen(medGammel gammel: Self) -> Self {
        let velgGammel = urort || gammel.paagaar || (!paagaar && !gammel.urort)
        var ut = velgGammel ? gammel : self
        ut.taMedRekorder(velgGammel ? self : gammel)
        return ut
    }
}

enum PausespillLager {
    /// Gjørelistes app-gruppe. Den fantes fra før, så ingen av appene trenger ny signering for å dele.
    static let gruppe = "group.no.sparhell.gjoreliste"
    static let flyttetNokkel = "pausespill.flyttet"

    static func nokkel(_ navn: String) -> String { "pausespill." + navn }

    /// Lageret, etter at det gamle er flyttet
    static let lager: UserDefaults = {
        guard let delt = UserDefaults(suiteName: gruppe) else { return .standard }
        flytt(fra: .standard, til: delt)
        return delt
    }()

    /// Kalles når Gjøreliste starter, så Spill finner fremgangen selv om spillene ikke er åpnet i Gjøreliste først.
    static func start() { _ = lager }

    static func les<T: Decodable>(_ navn: String, _ type: T.Type) -> T? { tolk(lager.data(forKey: nokkel(navn)), type) }

    static func tolk<T: Decodable>(_ d: Data?, _ type: T.Type) -> T? {
        guard let d else { return nil }
        return try? JSONDecoder().decode(T.self, from: d)
    }

    // MARK: Flytting

    /// Kopierer fremgangen én gang. Merket ligger i samme lager som dataene, så de alltid følges ad.
    static func flytt(fra gammelt: UserDefaults, til delt: UserDefaults) {
        guard !delt.bool(forKey: flyttetNokkel) else { return }
        let harNoe = PausespillType.allCases.contains { gammelt.data(forKey: nokkel($0.lagernavn)) != nil }
        guard harNoe else { return }
        flytt("ordet", OrdetTilstand.self, gammelt, delt)
        flytt("sudoku", SudokuTilstand.self, gammelt, delt)
        flytt("brikker", BrikkeTilstand.self, gammelt, delt)
        flytt("2048", TallTilstand.self, gammelt, delt)
        flytt("miner", MineTilstand.self, gammelt, delt)
        delt.set(true, forKey: flyttetNokkel)
    }

    private static func flytt<T: PausespillFremgang>(_ navn: String, _ type: T.Type, _ gammelt: UserDefaults, _ delt: UserDefaults) {
        let k = nokkel(navn)
        guard let d = gammelt.data(forKey: k) else { return }
        guard let her = tolk(delt.data(forKey: k), type) else { delt.set(d, forKey: k); return }
        guard let gammel = tolk(d, type), let ny = try? JSONEncoder().encode(her.slaattSammen(medGammel: gammel)) else { return }
        delt.set(ny, forKey: k)
    }
}

/// Holder rede på hva visningen sist så i lageret. Er den andre appen kommet lenger i samme spill, hentes det i stedet for
/// å bli skrevet over.
struct PausespillSpor<T: PausespillFremgang> {
    let navn: String
    var lager: UserDefaults
    private var sett: Data?

    init(_ navn: String, lager: UserDefaults) { self.navn = navn; self.lager = lager }

    /// Det som ligger i lageret, når det er noe annet enn det som vises
    mutating func hent(vist: T) -> T? {
        let d = lager.data(forKey: PausespillLager.nokkel(navn))
        guard d != sett else { return nil }
        sett = d
        guard let ny = PausespillLager.tolk(d, T.self), ny != vist else { return nil }
        return ny
    }

    /// Lagrer. Gir den andre appens spill tilbake, uten å lagre, når det er spilt videre der siden sist.
    mutating func lagre(_ verdi: T) -> T? {
        let k = PausespillLager.nokkel(navn)
        let d = lager.data(forKey: k)
        if d != sett, let andre = PausespillLager.tolk(d, T.self), !andre.sammeSpill(verdi) {
            let kjent = PausespillLager.tolk(sett, T.self)
            if kjent == nil || !andre.sammeSpill(kjent!) { sett = d; return andre }
        }
        guard let ny = try? JSONEncoder().encode(verdi) else { return nil }
        lager.set(ny, forKey: k)
        sett = ny
        return nil
    }
}

private struct PausespillAutolagring<T: PausespillFremgang>: ViewModifier {
    @Binding var t: T
    let klargjor: (T) -> T
    let hentet: (T) -> Void
    @State private var spor: PausespillSpor<T>

    init(navn: String, t: Binding<T>, klargjor: @escaping (T) -> T, hentet: @escaping (T) -> Void) {
        _t = t
        self.klargjor = klargjor
        self.hentet = hentet
        _spor = State(initialValue: PausespillSpor(navn, lager: PausespillLager.lager))
    }

    #if os(iOS)
    private static var aktiv: Notification.Name { UIApplication.didBecomeActiveNotification }
    #else
    private static var aktiv: Notification.Name { NSApplication.didBecomeActiveNotification }
    #endif

    func body(content: Content) -> some View {
        content
            .onAppear { hent() }
            .onReceive(NotificationCenter.default.publisher(for: Self.aktiv)) { _ in hent() }
            .onChange(of: t) { _, ny in
                if let andre = spor.lagre(ny) { vis(klargjor(andre)) }
            }
    }

    private func hent() {
        if let ny = spor.hent(vist: t) { vis(klargjor(ny)) }
    }

    private func vis(_ ny: T) {
        guard ny != t else { return }
        t = ny
        hentet(ny)
    }
}

extension View {
    /// Autolagring av et spill, og henting når det er spilt videre i den andre appen.
    func pausespillLagres<T: PausespillFremgang>(_ navn: String, _ t: Binding<T>, klargjor: @escaping (T) -> T = { $0 },
                                                 hentet: @escaping (T) -> Void = { _ in }) -> some View {
        modifier(PausespillAutolagring(navn: navn, t: t, klargjor: klargjor, hentet: hentet))
    }
}

// MARK: - Hva som teller som fremgang i hvert spill

extension OrdetTilstand: PausespillFremgang {
    var urort: Bool { gjetninger.isEmpty && (utkast ?? "").isEmpty }
    var paagaar: Bool { !urort && !ferdig }
    mutating func taMedRekorder(_ andre: OrdetTilstand) { vunnetPaRad = max(vunnetPaRad, andre.vunnetPaRad) }
}

extension SudokuTilstand: PausespillFremgang {
    var urort: Bool { losning.isEmpty || (tall == start && notater.allSatisfy(\.isEmpty)) }
    var paagaar: Bool { !urort && !ferdig }
    mutating func taMedRekorder(_ andre: SudokuTilstand) {}
    /// Klokka lagres hvert 15. sekund og skal aldri fortrenge et trekk
    func sammeSpill(_ andre: SudokuTilstand) -> Bool {
        var a = self, b = andre
        a.tid = 0; b.tid = 0
        return a == b
    }
}

extension BrikkeTilstand: PausespillFremgang {
    var urort: Bool { poeng == 0 && runde == 1 && ord.isEmpty }
    var paagaar: Bool { !urort && !ferdig }
    mutating func taMedRekorder(_ andre: BrikkeTilstand) { beste = max(beste, andre.beste, andre.poeng) }
}

extension TallTilstand: PausespillFremgang {
    var urort: Bool { poeng == 0 && forrige == nil }
    var paagaar: Bool { !urort && !ferdig }
    mutating func taMedRekorder(_ andre: TallTilstand) { beste = max(beste, andre.beste, andre.poeng) }
}

extension MineTilstand: PausespillFremgang {
    var urort: Bool { !startet && flagg.isEmpty }
    var paagaar: Bool { !urort && !ferdig }
    mutating func taMedRekorder(_ andre: MineTilstand) { vunnetIRad = max(vunnetIRad, andre.vunnetIRad) }
}
