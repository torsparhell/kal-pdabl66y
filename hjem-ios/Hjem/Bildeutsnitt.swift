import CoreGraphics
import Foundation

/// Det viktigste i et bilde, som andeler av bredden og høyden (0–1, øverste venstre hjørne er 0,0).
/// Bare dette lagres; bildet kopieres og endres aldri (Tor 28.12.2026).
struct Bildemotiv: Codable, Equatable {
    var ruter: [CGRect]
    /// Ansikter: hodene får plassen sin først, og øynene legges litt over midten
    var ansikter = false
    /// Folk eller dyr. Uten dem er rutene bare det øyet ser på først, og da gjør det ikke noe at litt faller utenfor.
    var viktig = false
    static let ingen = Bildemotiv(ruter: [])
}

/// Hvor bildet legges bak flisa. Ren regning, prøvd i tester/Tester/Hjem.
enum Bildeutsnitt {
    /// Bildets plass i flisa: det fyller hele flisa, og det som stikker utenfor, kuttes. Uten motiv midtstilles det.
    static func ramme(bilde: CGSize, flis: CGSize, motiv: Bildemotiv = .ingen) -> CGRect {
        guard bilde.width > 0, bilde.height > 0, flis.width > 0, flis.height > 0 else { return CGRect(origin: .zero, size: flis) }
        let skala = max(flis.width / bilde.width, flis.height / bilde.height)
        let b = bilde.width * skala, h = bilde.height * skala
        let x = start(motiv.ruter.map { Strekk($0.minX, $0.maxX, vekt: $0.width * $0.height) }, vindu: min(1, flis.width / b), anker: 0.5, toppFørst: false)
        let y = start(motiv.ruter.map { Strekk($0.minY, $0.maxY, vekt: $0.width * $0.height) }, vindu: min(1, flis.height / h),
                      anker: motiv.ansikter ? 0.42 : 0.5, toppFørst: motiv.ansikter)
        return CGRect(x: -x * b, y: -y * h, width: b, height: h)
    }

    struct Strekk { var fra, til, vekt: Double
        init(_ fra: Double, _ til: Double, vekt: Double) { self.fra = fra; self.til = til; self.vekt = max(vekt, 0.0001) }
    }

    /// Hvor det synlige begynner (0 til 1 − vindu). Får ikke alt plass, velges det som gir mest helt innenfor.
    static func start(_ alle: [Strekk], vindu: Double, anker: Double, toppFørst: Bool) -> Double {
        let siste = max(0, 1 - vindu)
        guard siste > 0.0001 else { return 0 }
        guard !alle.isEmpty else { return siste / 2 }
        let slakk = 0.0001
        var best: (vekt: Double, fra: Double, til: Double)?
        for s in alle {
            let fra = min(s.fra, siste)
            let med = alle.filter { $0.fra >= fra - slakk && $0.til <= fra + vindu + slakk }
            guard !med.isEmpty else { continue }
            let vekt = med.reduce(0) { $0 + $1.vekt }
            if best == nil || vekt > best!.vekt + slakk * slakk {
                best = (vekt, med.map(\.fra).min()!, med.map(\.til).max()!)
            }
        }
        guard let b = best else {
            // Selv det største er større enn flisa: ansiktet beholder toppen av hodet, ellers midten
            let s = alle.max { $0.vekt < $1.vekt }!
            return min(siste, max(0, toppFørst ? s.fra : (s.fra + s.til - vindu) / 2))
        }
        let ønsket = (b.fra + b.til) / 2 - vindu * anker
        return min(siste, max(0, min(b.fra, max(b.til - vindu, ønsket))))
    }

    /// Ansiktsruta går fra panna til haka. Håret, ørene og litt av halsen skal også med.
    static func medHår(_ r: CGRect) -> CGRect {
        CGRect(x: r.minX - r.width * 0.2, y: r.minY - r.height * 0.45, width: r.width * 1.4, height: r.height * 1.6)
            .intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
    }
}

extension Bildeutsnitt {
    /// Hodene i et bilde: ansiktene, og toppen av dem som er snudd bort. Små hoder langt bak telles ikke (29.12.2026).
    static func hoder(ansikter: [CGRect], overkropper: [CGRect]) -> [CGRect] {
        let sett = ansikter.map(medHår)
        let snudd = overkropper.filter { k in !ansikter.contains { k.insetBy(dx: -k.width * 0.05, dy: -k.height * 0.05).contains(CGPoint(x: $0.midX, y: $0.midY)) } }
            .map { CGRect(x: $0.minX + $0.width * 0.15, y: $0.minY, width: $0.width * 0.7, height: $0.height * 0.45) }
        let alle = sett + snudd, størst = alle.map(\.height).max() ?? 0
        return alle.filter { $0.height >= størst * 0.35 }
    }
}

/// Når bildeflisa skal bytte bilde (Tor 28.12.2026: «hver gang jeg alt tabber til den så skifter den bilde»).
/// Det som vises og når det kom, huskes per kilde, også når appen starter på nytt.
struct BildeVist: Codable, Equatable {
    var id: String
    var byttet: Date

    /// Sekunder til neste bytte. 0 = nå. Er klokka stilt tilbake, byttes det i stedet for å vente.
    func igjen(sekunder: Int, nå: Date) -> TimeInterval {
        let gått = nå.timeIntervalSince(byttet)
        return gått < -5 ? 0 : max(0, min(Double(sekunder), Double(sekunder) - gått))
    }

    /// Rekkefølgen å prøve de neste bildene i: aldri det som vises nå, bortsett fra når det er det eneste
    static func neste(_ ider: [String], etter: String?, tilfeldig: Bool) -> [String] {
        let i = etter.flatMap { ider.firstIndex(of: $0) }
        guard let i else { return tilfeldig ? ider.shuffled() : ider }
        let andre = Array(ider[(i + 1)...] + ider[..<i])
        return (tilfeldig ? andre.shuffled() : andre) + [ider[i]]
    }
}
