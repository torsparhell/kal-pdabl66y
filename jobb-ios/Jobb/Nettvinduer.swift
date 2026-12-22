import Foundation

/// Nettvinduene, ett per fane. iOS stenger gjerne prosessen bak skjulte faner mens appen ligger i bakgrunnen. Før lastet alle på nytt
/// samtidig, også dem ingen så på (opptil ni sider når appen kom fram). Nå venter de skjulte her og lastes én om gangen
/// (`WebStore.vekkStengte`), eller med en gang noe trenger dem: hvert oppslag på en fane vekker den, så skriptene mot skjulte faner
/// møter en side som lastes, som før (yt-jobb-1, 22.12.2026).
@MainActor
final class Nettvinduer<Fane: Hashable, Vindu: AnyObject> {
    /// Alle vinduene, uten å vekke noen
    private(set) var alle: [Fane: Vindu] = [:]
    private var stengt: [Fane] = []
    private let lastPaaNytt: @MainActor (Vindu) -> Void

    init(lastPaaNytt: @escaping @MainActor (Vindu) -> Void) { self.lastPaaNytt = lastPaaNytt }

    subscript(_ f: Fane) -> Vindu? {
        get { vekk(f); return alle[f] }
        set { alle[f] = newValue; stengt.removeAll { $0 == f } }
    }

    /// Prosessen bak fanen er stengt: lastes på nytt når den trengs, eller når det blir dens tur
    func erStengt(_ f: Fane) { if alle[f] != nil, !stengt.contains(f) { stengt.append(f) } }
    /// Fanen laster alt en side
    func lastes(_ f: Fane) { stengt.removeAll { $0 == f } }
    /// Den neste som venter på å bli lastet på nytt
    var neste: Fane? { stengt.first }

    func vekk(_ f: Fane) {
        guard let i = stengt.firstIndex(of: f), let v = alle[f] else { return }
        stengt.remove(at: i)
        lastPaaNytt(v)
    }
}
