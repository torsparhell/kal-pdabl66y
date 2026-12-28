import Combine
import Felles
import Foundation
import GjorelisteKjerne

/// Det som gjøres i fliser Swift tegner, meldes til React Native, så det havner i den samme bobla og i «Nylig gjort» (Tor
/// 28.12.2026 kl. 13.44). Teksten sier bare hva slags ting det var, aldri innholdet. Selve angringen er den Swift har fra før.
@MainActor
final class SwiftGjort {
    static let shared = SwiftGjort()
    private struct Punkt { let nr: Int; let slag: String; let angre: () -> Void }
    private var punkter: [Punkt] = []
    private var nr = 0
    private var abo: [String: AnyCancellable] = [:]
    /// Når React Native sist gjorde noe av hvert slag. Den lager sin egen boble for det.
    private var egne: [String: Date] = [:]

    func fraRN(_ handling: String) { egne[String(handling.prefix { $0 != "." })] = .now }
    private func erEgen(_ del: String) -> Bool { egne[del].map { Date().timeIntervalSince($0) < 2.5 } ?? false }

    /// Et punkt uten kjent slutt, som et lys. Angre virker til React Native tar det bort.
    func meld(_ hva: String, _ tekst: String, angre: @escaping () -> Void) {
        guard RNBro.shared.tarGjort else { return }
        send(slag: "", hva, tekst, stille: false, angre)
        if punkter.count > 50 { punkter.removeFirst() }
    }

    private func send(slag: String, _ hva: String, _ tekst: String, stille: Bool, _ angre: @escaping () -> Void) {
        nr += 1
        punkter.append(Punkt(nr: nr, slag: slag, angre: angre))
        RNBro.shared.si(["type": "gjort", "id": nr, "hva": hva, "tekst": tekst, "kan": true, "stille": stille])
    }

    /// false: for sent
    func angre(_ id: Int) -> Bool {
        guard let i = punkter.firstIndex(where: { $0.nr == id }) else { return false }
        punkter.remove(at: i).angre()
        return true
    }

    /// `id`: det som kan angres nå. nil: tiden er ute, eller det er angret.
    private func endret(_ slag: String, _ id: String?, _ del: String, _ hva: String, _ tekst: String, stille: Bool = false, _ angre: @escaping () -> Void) {
        for p in punkter where p.slag == slag { RNBro.shared.si(["type": "gjortUt", "id": p.nr]) }
        punkter.removeAll { $0.slag == slag }
        guard id != nil, RNBro.shared.tarGjort, !erEgen(del) else { return }
        send(slag: slag, hva, tekst, stille: stille, angre)
    }

    /// Følger angrepunktene i lagrene. Verdien kommer etter at lageret er ferdig med endringen.
    private func følg<P: Publisher>(_ navn: String, _ p: P, _ f: @escaping (String?) -> Void) where P.Output == String?, P.Failure == Never {
        guard abo[navn] == nil else { return }
        abo[navn] = p.removeDuplicates().dropFirst().receive(on: DispatchQueue.main).sink { v in MainActor.assumeIsolated { f(v) } }
    }

    func start() {
        let s = Store.shared, d = MacData.shared, h = HandleLager.felles
        følg("oppgave", d.$angreOppgave.map { $0?.id }) { [weak self] in self?.endret("oppgave", $0, "gjoremal", "gjoremal.kryss", "Gjøremålet er krysset av") { d.angreFullfor() } }
        følg("husk", s.$angreHusk.map { $0?.id }) { [weak self] in self?.endret("husk", $0, "huske", "huskeliste.kryss", "Krysset av på huskelista") { Task { await s.angreKryss() } } }
        følg("beskjed", s.$angreBeskjed.map { $0?.id }) { [weak self] in self?.endret("beskjed", $0, "beskjed", "beskjed.fjern", "Beskjeden er fjernet") { s.angreFjern() } }
        følg("rad", s.$angreRad.map { $0?.id }) { [weak self] in self?.endret("rad", $0, "huske", "huskeliste.slett", "Raden er slettet") { s.angreSletting() } }
        følg("sparemål", d.$angreSparemal.map { $0?.mal.id }) { [weak self] in self?.endret("sparemål", $0, "sparemaal", "sparemaal.slett", "Sparemålet er slettet") { Task { await d.angreSlettSparemal() } } }
        følg("handle", h.$angre.map { $0?.vare.id }) { [weak self] id in
            // En vare slettet fra lista i Hjem står alt i «rad»
            if id != nil, id == s.angreRad?.id { return }
            self?.endret("handle", id, "handle", "handleliste.kryss", h.angre?.art == .slettet ? "Varen er slettet" : "Varen er krysset av") { h.angreSiste() }
        }
        // Gjøreliste viser Angre i flisa. Lista der er ikke klar før den har vært framme.
        if let g = GjorelisteBro.angrepunkt {
            var ny = false
            følg("gjøreliste", g.handleEvents(receiveOutput: { ny = $0?.ny ?? false }).map { $0?.id }) { [weak self] id in
                self?.endret("gjøreliste", id, "gjoremal", ny ? "gjoremal.ny" : "gjoremal.kryss", ny ? "Gjøremålet er lagt til" : "Gjøremålet er krysset av", stille: true) {
                    if let id { Task { await GjorelisteBro.angre(punkt: id) } }
                }
            }
        }
    }
}
