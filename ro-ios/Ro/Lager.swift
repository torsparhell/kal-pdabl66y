// Appens kopi av innstillingene. Alt lagres i det du trykker (ingen Lagre-knapp), rett i nøkkelringen
// som Safari-utvidelsen leser. Endringer gjort fra menyen i Safari hentes når appen kommer fram igjen.
import Felles
import SwiftUI

@MainActor
final class Lager: ObservableObject {
    @Published var innst: RoInnstillinger {
        didSet { guard innst != oldValue, !henter else { return }; lagre() }
    }
    @Published private(set) var utvidelsenErPaa: Bool
    @Published var angre: Angre?
    /// Feil fra nøkkelringen, vist i banneret øverst med «Prøv igjen» (Tors regel 13.12.2026).
    /// Alt som vises, lagres også i `app_feil`, så Claude finner det igjen (Tor 8.12.2026).
    @Published var feil: String? {
        didSet {
            feilProvIgjen = nil
            if let feil { Feillogg.logg("app", feil) }
        }
    }
    /// Det «Prøv igjen» skal gjøre når feilen ikke gjelder nøkkelringen. Settes etter `feil`.
    var feilProvIgjen: (() -> Void)?

    private var henter = false
    /// Sant når innstillingene ikke kunne leses: da lagres ingenting, så blokkeringslista ikke skrives over med
    /// standardverdier (kodegjennomgang 21.12.2026, ro-2).
    private var lesingFeilet = false

    struct Angre: Identifiable {
        let id = UUID()
        let tekst: String
        let forrige: RoInnstillinger
        let etter: RoInnstillinger
    }

    init() {
        let l = RoLager.lesInnstillinger()
        innst = l.innst ?? RoInnstillinger()
        utvidelsenErPaa = RoLager.sistSett() != nil
        if let f = l.feil { lesingFeilet = true; feil = "Nøkkelringen: " + f }
        // didSet går ikke i init
        if let feil { Feillogg.logg("app", feil) }
    }

    /// Kalles når appen kommer fram: henter det utvidelsen har endret, og ser om den er slått på.
    func hentPaaNytt() {
        utvidelsenErPaa = RoLager.sistSett() != nil
        Task { await Feillogg.sendLagrede() } // feil lagret uten nett
        let l = RoLager.lesInnstillinger()
        if let f = l.feil { lesingFeilet = true; feil = "Nøkkelringen: " + f; return }
        if lesingFeilet {
            // Lesingen virker igjen: det som ligger der, er fasit.
            lesingFeilet = false
            feil = nil
            if let lagret = l.innst { henter = true; innst = lagret; henter = false }
            return
        }
        if let lagret = l.innst, lagret.endret > innst.endret {
            henter = true
            innst = lagret
            henter = false
        }
    }

    private func lagre() {
        // Er banneret lukket, sier det fra igjen når noe ikke blir lagret
        guard !lesingFeilet else { feil = "Nøkkelringen: ikke lagret, lesingen feilet"; return }
        henter = true
        innst.endret = Date().timeIntervalSince1970
        henter = false
        if let f = RoLager.lagre(innst) { feil = "Nøkkelringen: " + f } else { feil = nil }
    }

    /// «Prøv igjen» i feilbanneret: les på nytt, og lagre det som står i appen hvis lesingen virker.
    func provIgjen() {
        if let handling = feilProvIgjen {
            feil = nil
            handling()
            return
        }
        hentPaaNytt()
        if !lesingFeilet { lagre() }
    }

    /// Endring som kan angres i boblen nederst (sletting).
    func endre(_ tekst: String, _ fn: (inout RoInnstillinger) -> Void) {
        let forrige = innst
        fn(&innst)
        angre = Angre(tekst: tekst, forrige: forrige, etter: innst)
    }

    func angreSiste() {
        guard let a = angre else { return }
        var ny = innst
        ny.angre(fra: a.forrige, til: a.etter)
        innst = ny
        angre = nil
    }
}
