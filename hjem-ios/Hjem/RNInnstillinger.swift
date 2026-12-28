import Felles
import SwiftUI

/// Tall som før lå fast i koden. Standarden er som før; de kan endres fra React Native uten nytt bygg (Tor 28.12.2026).
enum HjemValg: String, CaseIterable {
    case angreTid, roligEtter, smartSjekk, smartToning, musikkStille, husHvert, husAktivt, holdTid
    var standard: Double {
        switch self {
        case .angreTid: 6
        case .roligEtter: 20
        case .smartSjekk: 10
        case .smartToning: 0.7
        case .musikkStille: 60
        case .husHvert: 15
        case .husAktivt: 3
        case .holdTid: 0.6
        }
    }
    var lov: ClosedRange<Double> {
        switch self {
        case .angreTid: 3...60
        case .roligEtter: 0...600
        case .smartSjekk: 2...300
        case .smartToning: 0...3
        case .musikkStille: 0...1800
        case .husHvert: 5...600
        case .husAktivt: 2...60
        case .holdTid: 0.3...3
        }
    }
    var navn: String {
        switch self {
        case .angreTid: "Så lenge Angre står (sekunder)"
        case .roligEtter: "Smartflisa venter etter siste trykk (sekunder)"
        case .smartSjekk: "Smartflisa ser etter noe nytt hvert (sekunder)"
        case .smartToning: "Overgangen i Smartflisa (sekunder)"
        case .musikkStille: "Musikken regnes som stoppet etter (sekunder)"
        case .husHvert: "Huset hentes hvert (sekunder)"
        case .husAktivt: "Huset hentes hvert, rett etter et trykk (sekunder)"
        case .holdTid: "Hold så lenge for å redigere (sekunder)"
        }
    }
    /// Standarden kan endres på serveren (HjemRegel)
    var fraServeren: Double { HjemRegel.tall(UserDefaults.standard.dictionary(forKey: HjemRegel.nøkkel)?[rawValue], standard, lov) }
    static func tall(_ v: HjemValg) -> Double {
        let t = UserDefaults.standard.object(forKey: "valg." + v.rawValue) as? Double ?? v.fraServeren
        return min(v.lov.upperBound, max(v.lov.lowerBound, t))
    }
}

/// Registeret over innstillinger React Native kan lese og endre (Tor 28.12.2026: «jeg vil helst kunne endre også
/// Innstillinger-menyen»). Bare det som står her, og bare lovlige verdier. Innlogging og passord er ikke med.
@MainActor
enum RNInnstillinger {
    typealias Mulig = (id: String, navn: String)
    enum Slag { case bryter, tekst(maks: Int), tall(ClosedRange<Double>), ett([Mulig]) }
    struct Valg {
        let id: String, navn: String, gruppe: String
        let slag: Slag
        /// «alle», «ipad», «iphone»
        var enhet = "alle"
        /// Endres bare mens veggen er åpen
        var åpen = false
        let standard: Any
        let les: () -> Any
        let sett: (Any) -> Void
    }

    static var alle: [Valg] {
        let l = UserDefaults.standard
        let vegg: [Mulig] = [("vanlig", "Vanlig"), ("prove", "Prøve"), ("rn", "React Native")]
        let indre: [Mulig] = [("", "Som iPaden"), ("prove", "Prøve"), ("rn", "React Native")]
        let visning: [Mulig] = [("auto", "Vanlig"), ("vegg", "Veggskjerm")]
        let minutter: [Mulig] = FingerTid.valg.map { (String($0), $0 == FingerTid.tilJegLåser ? "Til jeg låser selv" : "\($0) min") }
        var ut: [Valg] = [
            Valg(id: "ipadenViser", navn: Vegger.shared.navn.isEmpty ? "iPaden viser" : "«\(Vegger.shared.navn)» viser", gruppe: "Veggskjerm", slag: .ett(vegg),
                 standard: "vanlig", les: { ProveData.shared.ipad }, sett: { if let v = $0 as? String { ProveData.shared.settIpad(v) } }),
            Valg(id: "indreSkjerm", navn: "Indre skjerm", gruppe: "Veggskjerm", slag: .ett(indre), enhet: "iphone",
                 standard: "", les: { l.string(forKey: "hjem.prove.speil") ?? "" }, sett: { l.set($0, forKey: "hjem.prove.speil") }),
            Valg(id: "visning", navn: "Visning", gruppe: "Denne enheten", slag: .ett(visning),
                 standard: Vegger.erPad ? "vegg" : "auto", les: { Store.shared.visning }, sett: { if let v = $0 as? String { Store.shared.visning = v } }),
            Valg(id: "hvem", navn: "Hvem bruker den", gruppe: "Denne enheten", slag: .ett(Vegg.profiler.map { ($0, $0) }), åpen: true,
                 standard: "Tor", les: { Store.shared.hvem }, sett: { if let v = $0 as? String { Store.shared.hvem = v } }),
            Valg(id: "veggnavn", navn: "Navn på skjermen", gruppe: "Denne enheten", slag: .tekst(maks: 20), enhet: "ipad",
                 standard: "iPad", les: { Vegger.shared.navn }, sett: { if let v = $0 as? String { Vegger.shared.settNavn(v) } }),
            Valg(id: "apning", navn: "Åpning", gruppe: "Animasjon", slag: .ett(Apning.allCases.map { ($0.rawValue, $0.rawValue) }),
                 standard: Apning.vend.rawValue, les: { l.string(forKey: Apning.nøkkel) ?? Apning.vend.rawValue }, sett: { l.set($0, forKey: Apning.nøkkel) }),
            Valg(id: "toppKlokke", navn: "Klokke i toppmenyen", gruppe: "Veggskjerm", slag: .bryter,
                 standard: false, les: { l.bool(forKey: "topp.klokke") }, sett: { l.set($0, forKey: "topp.klokke") }),
            Valg(id: "varsler", navn: "Nye beskjeder og ting på listene", gruppe: "Varsler", slag: .bryter,
                 standard: !Vegger.erPad, les: { Varsler.shared.pa }, sett: { if let v = $0 as? Bool { Varsler.shared.pa = v } }),
            Valg(id: "besok", navn: "Besøk", gruppe: "Låsen på veggen", slag: .bryter,
                 standard: false, les: { Naerhet.shared.besøk }, sett: { if let v = $0 as? Bool, v != Naerhet.shared.besøk { Naerhet.shared.besøk = v } }),
            Valg(id: "laasMinutter", navn: "Holder veggen åpen i", gruppe: "Låsen på veggen", slag: .ett(minutter), åpen: true,
                 standard: String(Naerhet.minuttStandard), les: { String(l.object(forKey: Naerhet.minuttNøkkel) as? Int ?? Naerhet.minuttStandard) },
                 sett: { if let v = ($0 as? String).flatMap({ Int($0) }) { l.set(v, forKey: Naerhet.minuttNøkkel); Naerhet.shared.nyTid() } }),
            Valg(id: "bluetooth", navn: "Åpne også med Bluetooth", gruppe: "Låsen på veggen", slag: .bryter, enhet: "ipad", åpen: true,
                 standard: true, les: { l.object(forKey: Naerhet.btNøkkel) as? Bool ?? true }, sett: { l.set($0, forKey: Naerhet.btNøkkel); Naerhet.shared.vurder() }),
            Valg(id: "bluetoothInn", navn: "Åpner ved", gruppe: "Låsen på veggen", slag: .tall(-90 ... -25), enhet: "ipad", åpen: true,
                 standard: Double(Naerhet.innStandard), les: { Double(l.object(forKey: Naerhet.innNøkkel) as? Int ?? Naerhet.innStandard) },
                 sett: { if let v = $0 as? Double { l.set(Int(v), forKey: Naerhet.innNøkkel) } }),
            Valg(id: "bluetoothUt", navn: "Låser under", gruppe: "Låsen på veggen", slag: .tall(-95 ... -25), enhet: "ipad", åpen: true,
                 standard: Double(Naerhet.utStandard), les: { Double(l.object(forKey: Naerhet.utNøkkel) as? Int ?? Naerhet.utStandard) },
                 sett: { if let v = $0 as? Double { l.set(Int(v), forKey: Naerhet.utNøkkel) } }),
        ]
        for p in Vegg.profiler {
            ut.append(Valg(id: "profil.\(p).navn", navn: "Navn", gruppe: p, slag: .tekst(maks: 20), standard: p,
                           les: { ProfilUtseende.navn(p) }, sett: { l.set($0, forKey: "profil.\(p).navn") }))
            ut.append(Valg(id: "profil.\(p).ikon", navn: "Ikon", gruppe: p, slag: .ett(ProfilUtseende.ikoner.map { ($0, $0) }), standard: p == "Tor" ? "tram.fill" : "moon.stars.fill",
                           les: { ProfilUtseende.ikon(p) }, sett: { l.set($0, forKey: "profil.\(p).ikon") }))
            ut.append(Valg(id: "profil.\(p).farge", navn: "Farge", gruppe: p, slag: .ett(ProfilUtseende.farger.map { ($0.id, $0.id) }), standard: p == "Tor" ? "bla" : "sotgoth",
                           les: { ProfilUtseende.farge(p).id }, sett: { l.set($0, forKey: "profil.\(p).farge") }))
        }
        for v in HjemValg.allCases {
            ut.append(Valg(id: v.rawValue, navn: v.navn, gruppe: "Tider", slag: .tall(v.lov), standard: v.standard,
                           les: { HjemValg.tall(v) }, sett: { l.set($0, forKey: "valg." + v.rawValue) }))
        }
        // Låsen står til han velger noe annet: da er det ingen tid å velge
        if Naerhet.shared.regel.husk { ut.removeAll { $0.id == "laasMinutter" } }
        return ut.filter { $0.enhet == "alle" || $0.enhet == (Vegger.erPad ? "ipad" : "iphone") }
    }

    static func json() -> [[String: Any]] {
        alle.map { v in
            var o: [String: Any] = ["id": v.id, "navn": v.navn, "gruppe": v.gruppe, "enhet": v.enhet, "verdi": v.les(), "standard": v.standard, "bareAapen": v.åpen]
            switch v.slag {
            case .bryter: o["slag"] = "bryter"
            case .tekst(let m): o["slag"] = "tekst"; o["maks"] = m
            case .tall(let r): o["slag"] = "tall"; o["min"] = r.lowerBound; o["maks"] = r.upperBound
            case .ett(let m): o["slag"] = "ett"; o["mulige"] = m.map { ["v": $0.id, "navn": $0.navn] }
            }
            return o
        }
    }

    /// Verdien i riktig form, eller nil når den ikke er lov
    static func gyldig(_ slag: Slag, _ v: Any?) -> Any? {
        func bryter(_ n: NSNumber) -> Bool { CFGetTypeID(n) == CFBooleanGetTypeID() }
        switch slag {
        case .bryter:
            guard let n = v as? NSNumber, bryter(n) else { return nil }
            return n.boolValue
        case .tekst(let maks):
            guard let t = (v as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty, t.count <= maks else { return nil }
            return t
        case .tall(let r):
            guard let n = v as? NSNumber, !bryter(n), n.doubleValue.isFinite, r.contains(n.doubleValue) else { return nil }
            return n.doubleValue
        case .ett(let m):
            guard let t = v as? String, m.contains(where: { $0.id == t }) else { return nil }
            return t
        }
    }

    /// nil: gikk bra. Ellers hvorfor ikke.
    static func sett(_ id: String, _ v: Any?) -> String? {
        guard let valg = alle.first(where: { $0.id == id }) else { return "Ukjent innstilling" }
        guard let ny = gyldig(valg.slag, v) else { return "Ugyldig verdi" }
        if valg.åpen, !Naerhet.shared.nær { return "Lås opp veggen først" }
        valg.sett(ny)
        Naerhet.shared.objectWillChange.send()
        return nil
    }
}
