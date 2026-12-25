// Hvor spillene lagres. Alt lagres med en gang (autolagring), i appens egne innstillinger, så Spill og Gjøreliste har hver
// sin fremgang.
//
// Felles fremgang er laget og prøvd (testene), men IKKE slått på (`delt`): Apple krever at app-gruppen kobles til
// no.sparhell.spill for hånd på developer.apple.com, og nøkkelen byggene bruker, får ikke gjort det (prøvd 22.12.2026).
// Når det er gjort: se «Felles fremgang» i spill-ios/DESIGN.md.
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

    /// Begge appene har fremgang når den slås sammen. `gammel` (Gjørelistes) går foran, men et urørt eller ferdig spill
    /// fortrenger aldri et som er i gang. Rekorder tas med fra begge.
    func slaattSammen(medGammel gammel: Self) -> Self {
        let velgGammel = urort || gammel.paagaar || (!paagaar && !gammel.urort)
        var ut = velgGammel ? gammel : self
        ut.taMedRekorder(velgGammel ? self : gammel)
        return ut
    }
}

enum PausespillLager {
    /// Deler Spill og Gjøreliste fremgangen? Slås bare på når begge appene har app-gruppen i rettighetene.
    static let delt = false
    /// Gjørelistes app-gruppe. Gjøreliste (iPhone og Mac) har den fra før.
    static let gruppe = "group.no.sparhell.gjoreliste"
    /// Hver app flytter sitt én gang
    static func flyttetNokkel(_ app: String) -> String { "pausespill.flyttet." + app }

    static func nokkel(_ navn: String) -> String { "pausespill." + navn }

    /// Lageret (når fremgangen er felles: etter at appens eget er flyttet)
    static let lager: UserDefaults = {
        guard delt, let felles = UserDefaults(suiteName: gruppe) else { return .standard }
        flytt(fra: .standard, til: felles, app: Bundle.main.bundleIdentifier ?? "")
        return felles
    }()

    /// Kalles når appen starter, så den andre appen finner fremgangen selv om spillene ikke er åpnet her først.
    static func start() { _ = lager }

    static func les<T: Decodable>(_ navn: String, _ type: T.Type) -> T? { tolk(lager.data(forKey: nokkel(navn)), type) }

    static func tolk<T: Decodable>(_ d: Data?, _ type: T.Type) -> T? {
        guard let d else { return nil }
        return try? JSONDecoder().decode(T.self, from: d)
    }

    // MARK: Flytting

    /// Kopierer appens fremgang én gang. Originalen slettes aldri. Merket ligger i samme lager som dataene, så de alltid
    /// følges ad. Har begge appene et spill i gang, går det i Gjøreliste foran, uansett hvilken app som flytter først.
    static func flytt(fra gammelt: UserDefaults, til delt: UserDefaults, app: String) {
        guard !delt.bool(forKey: flyttetNokkel(app)) else { return }
        let foran = app.hasPrefix("no.sparhell.gjoreliste")
        let harNoe = PausespillType.allCases.contains { gammelt.data(forKey: nokkel($0.lagernavn)) != nil }
        guard harNoe else { return }
        flytt("ordet", OrdetTilstand.self, gammelt, delt, foran)
        flytt("sudoku", SudokuTilstand.self, gammelt, delt, foran)
        flytt("brikker", BrikkeTilstand.self, gammelt, delt, foran)
        flytt("2048", TallTilstand.self, gammelt, delt, foran)
        flytt("miner", MineTilstand.self, gammelt, delt, foran)
        delt.set(true, forKey: flyttetNokkel(app))
    }

    private static func flytt<T: PausespillFremgang>(_ navn: String, _ type: T.Type, _ gammelt: UserDefaults, _ delt: UserDefaults, _ foran: Bool) {
        let k = nokkel(navn)
        guard let d = gammelt.data(forKey: k) else { return }
        guard let her = tolk(delt.data(forKey: k), type) else { delt.set(d, forKey: k); return }
        guard let gammel = tolk(d, type), let ny = try? JSONEncoder().encode(foran ? her.slaattSammen(medGammel: gammel) : gammel.slaattSammen(medGammel: her)) else { return }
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
        // Også når lageret er uendret: «Dagens ord» skal byttes når appen tas fram en ny dag
        vis(klargjor(spor.hent(vist: t) ?? t))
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
