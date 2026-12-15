// Appens kopi av innstillingene. Alt lagres i det du trykker (ingen Lagre-knapp), rett i nøkkelringen
// som Safari-utvidelsen leser. Endringer gjort fra menyen i Safari hentes når appen kommer fram igjen.
import SwiftUI

@MainActor
final class Lager: ObservableObject {
    @Published var innst: RoInnstillinger {
        didSet { guard innst != oldValue, !henter else { return }; lagre() }
    }
    @Published private(set) var utvidelsenErPaa: Bool
    @Published var angre: Angre?

    private var henter = false

    struct Angre: Identifiable {
        let id = UUID()
        let tekst: String
        let forrige: RoInnstillinger
    }

    init() {
        innst = RoLager.innstillinger() ?? RoInnstillinger()
        utvidelsenErPaa = RoLager.sistSett() != nil
    }

    /// Kalles når appen kommer fram: henter det utvidelsen har endret, og ser om den er slått på.
    func hentPaaNytt() {
        utvidelsenErPaa = RoLager.sistSett() != nil
        if let lagret = RoLager.innstillinger(), lagret.endret > innst.endret {
            henter = true
            innst = lagret
            henter = false
        }
    }

    private func lagre() {
        henter = true
        innst.endret = Date().timeIntervalSince1970
        henter = false
        RoLager.lagre(innst)
    }

    /// Endring som kan angres i boblen nederst (sletting).
    func endre(_ tekst: String, _ fn: (inout RoInnstillinger) -> Void) {
        let forrige = innst
        fn(&innst)
        angre = Angre(tekst: tekst, forrige: forrige)
    }

    func angreSiste() {
        guard let a = angre else { return }
        innst = a.forrige
        angre = nil
    }
}
