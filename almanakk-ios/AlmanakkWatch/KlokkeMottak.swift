import Foundation
import WatchConnectivity
import WidgetKit

/// Tar imot kalenderen fra iPhonen og lagrer den, så appen og Smart Stack-widgeten kan vise den uten nett.
@MainActor
final class KlokkeMottak: NSObject, ObservableObject {
    @Published private(set) var snapshot: WidgetSnapshot?
    /// iPhonen svarte ikke sist klokka spurte (gjennomgang 21.12.2026: klokka sa ingenting om det)
    @Published private(set) var ikkeKontakt = false
    /// Kalendersettet som er valgt på klokka (nil = som på iPhonen, «all» = alle)
    @Published var sett: String? {
        didSet {
            guard sett != oldValue else { return }
            KlokkeValg.lagre(sett)
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    override init() {
        snapshot = WidgetSnapshot.load()
        sett = KlokkeValg.hent()
        super.init()
    }

    func start() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    /// Ber iPhonen om det siste den har (når appen åpnes eller kommer fram igjen).
    /// Når vi sist ba iPhonen om data – både oppstarten og kalendervisningen spør, og hver forespørsel får iPhonen til å bygge kalenderen
    private var sistSpurt: Date?

    func hent() async {
        let s = WCSession.default
        guard s.activationState == .activated, s.isReachable else { ikkeKontakt = true; return }
        if let sistSpurt, Date().timeIntervalSince(sistSpurt) < 10 { return }
        sistSpurt = Date()
        let svar: [String: Any]? = await withCheckedContinuation { fortsett in
            s.sendMessage(["hent": true], replyHandler: { fortsett.resume(returning: $0) },
                          errorHandler: { _ in fortsett.resume(returning: nil) })
        }
        ikkeKontakt = svar == nil
        if let data = svar?["snapshot"] as? Data { ta(imot: data) }
    }

    fileprivate func ta(imot data: Data) {
        guard let ny = WidgetSnapshot.pakketUt(data) else { return }
        // Eldre data enn det vi har, droppes (meldinger kan komme i feil rekkefølge)
        if let gammel = snapshot, gammel.updated > ny.updated { return }
        ny.save()
        snapshot = ny
        // Valgt sett finnes ikke lenger på iPhonen: tilbake til «som på iPhonen»
        if let id = sett, id != "all", !ny.sets.contains(where: { $0.id == id }) { sett = nil }
        WidgetCenter.shared.reloadAllTimelines()
    }
}

extension KlokkeMottak: WCSessionDelegate {
    nonisolated func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        let data = session.receivedApplicationContext["snapshot"] as? Data
        Task { @MainActor in
            if let data { self.ta(imot: data) }
            await self.hent()
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext context: [String: Any]) {
        guard let data = context["snapshot"] as? Data else { return }
        Task { @MainActor in self.ta(imot: data) }
    }
}
