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
    /// Det som sist lå i nøkkelringen, så langt appen vet. nil = aldri lest. Brukes til å se hva som er endret her, så
    /// det Safari har lagret i mellomtiden, ikke skrives over (etter-ro-04).
    private var grunnlag: RoInnstillinger?

    struct Angre: Identifiable {
        let id = UUID()
        let tekst: String
        let forrige: RoInnstillinger
        let etter: RoInnstillinger
    }

    init() {
        let l = RoLager.lesInnstillinger()
        innst = l.innst ?? RoInnstillinger()
        grunnlag = l.feil == nil ? (l.innst ?? RoInnstillinger()) : nil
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
        let varFeil = lesingFeilet
        if varFeil { lesingFeilet = false; feil = nil }
        if let g = grunnlag {
            if let lagret = l.innst, lagret.endret > g.endret {
                sett(.flett(grunnlag: g, mine: innst, deres: lagret))
                grunnlag = lagret
            }
            // Det han endret mens nøkkelringen ikke svarte, lagres nå
            if varFeil, innst != grunnlag { lagre() }
        } else {
            // Aldri lest før: det som ligger der, er fasit.
            if let lagret = l.innst { sett(lagret) }
            grunnlag = l.innst ?? RoInnstillinger()
        }
    }

    /// Bytter innstillingene uten å lagre dem.
    private func sett(_ ny: RoInnstillinger) {
        henter = true
        innst = ny
        henter = false
    }

    private func lagre() {
        // Er banneret lukket, sier det fra igjen når noe ikke blir lagret
        guard !lesingFeilet else { feil = "Nøkkelringen: ikke lagret, lesingen feilet"; return }
        // Safari kan ha lagret noe mens appen sto åpen ved siden av: det blir med (etter-ro-04)
        let l = RoLager.lesInnstillinger()
        if let f = l.feil { feil = "Nøkkelringen: ikke lagret, " + f; return }
        var ny = innst
        if let lagret = l.innst, let g = grunnlag, lagret.endret > g.endret {
            ny = .flett(grunnlag: g, mine: innst, deres: lagret)
            grunnlag = lagret
        }
        ny.endret = max(Date().timeIntervalSince1970, (l.innst?.endret ?? 0) + 0.001)
        sett(ny)
        if let f = RoLager.lagre(ny) { feil = "Nøkkelringen: " + f } else { grunnlag = ny; feil = nil }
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
        var ny = innst
        fn(&ny)
        innst = ny
        angre = Angre(tekst: tekst, forrige: forrige, etter: ny) // ikke innst: der kan noe fra Safari være flettet inn
    }

    func angreSiste() {
        guard let a = angre else { return }
        var ny = innst
        ny.angre(fra: a.forrige, til: a.etter)
        innst = ny
        angre = nil
    }
}
