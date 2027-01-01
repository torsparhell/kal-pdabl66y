import Foundation

/// Hva Motor sier fra om, så skallet kan gi et lokalt varsel når fjernvarselet ikke virker. Inkognito likt (Tor 1.1.2027).
extension Motor {
    enum Ferdig: Equatable, Sendable {
        case svar(String)
        /// `stoppet`: jobben ga seg uten å bli ferdig
        case jobb(samtale: String, stoppet: Bool)
        case bilde(String)
        case feil(String)
        /// PC-en våknet ikke. Bare appen vet det.
        case vekking
    }

    /// Sier fra én gang når en kodejobb slutter å arbeide. Huskes på enheten, så det også virker når iOS har lukket appen imens.
    func folgJobber(_ jobber: [Kodejobb]) {
        var gaar = valg.jobbGaar
        for j in jobber where !Self.erInk(j.samtale) {
            if j.arbeider {
                if !gaar.contains(j.id) { gaar.append(j.id) }
            } else if let i = gaar.firstIndex(of: j.id) {
                gaar.remove(at: i)
                vedFerdig?(.jobb(samtale: j.samtale, stoppet: j.feil || j.steg < 4))
            }
        }
        gaar = Array(gaar.suffix(20))
        if gaar != valg.jobbGaar { valg.jobbGaar = gaar }
    }

    /// Er det noe det er verdt å se etter senere?
    var venterPaaNoe: Bool { svarerNoen || !valg.jobbGaar.isEmpty }

    /// iOS ga appen et kort øyeblikk i bakgrunnen: se om kodejobbene er ferdige, og hent svar PC-en har skrevet videre på.
    /// Bare lesing. Aldri `motta`, som også ville bedt PC-en velge og laste en modell.
    func sjekkIBakgrunnen() async {
        guard valg.varsler, let t = tjeneste else { return }
        bakSjekk += 1
        if let s = try? await t.tilstand() { folgJobber(s.kodejobber) }
        for _ in 0..<20 {
            if !svarerNoen || Task.isCancelled { return }
            try? await Task.sleep(for: .seconds(1))
        }
    }
}
