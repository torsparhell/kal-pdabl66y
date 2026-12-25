import Felles
import Foundation
import HealthKit
import WatchConnectivity

/// Koblingen til Apple Watch (LoftKlokke). iPhonen sender øvelse, vekt, sett og hvile; klokka sender puls,
/// «sett ferdig» (med reps den telte) og «neste». Starter styrkeøkta på klokka når en økt starter her.
@MainActor
final class Klokke: NSObject, WCSessionDelegate {
    static let delt = Klokke()
    weak var lager: Lager?
    private let helse = HKHealthStore()

    func koble(_ lager: Lager) {
        self.lager = lager
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    /// Åpner Løft på klokka og starter styrkeøkta der (puls hele økta).
    func startPaaKlokka() {
        guard HKHealthStore.isHealthDataAvailable(), WCSession.default.isPaired, WCSession.default.isWatchAppInstalled else { return }
        let k = HKWorkoutConfiguration()
        k.activityType = .traditionalStrengthTraining
        k.locationType = .indoor
        helse.startWatchApp(with: k) { _, feil in
            if let feil { Task { @MainActor in Feillogg.logg("klokke-start", feil.localizedDescription) } }
        }
    }

    /// Sender det klokka skal vise. Kalles når økta, settet eller hvilen endrer seg.
    private var sistSendt: [String: Any]?
    func send() {
        if Skjermtest.paa { return }
        guard WCSession.default.activationState == .activated, WCSession.default.isPaired else { return }
        var d: [String: Any] = ["aktiv": lager?.aktiv != nil && lager?.aktiv?.slutt == nil]
        if let o = lager?.aktiv, let ov = o.aktivOvelse {
            let neste = ov.nesteSett ?? Sett(kg: ov.mal.kg, reps: ov.mal.reps)
            d["ovelse"] = ov.navn
            d["kg"] = neste.kg
            d["reps"] = neste.reps
            d["sett"] = min(ov.ferdigeSett.count + 1, ov.sett.count)
            d["av"] = ov.sett.count
        }
        if let h = lager?.hvileSlutt { d["hvileSlutt"] = h.timeIntervalSince1970 }
        // Likt det klokka fikk sist: ikke send på nytt (ytelsesgjennomgang 22.12.2026, yt-loft-1)
        if let s = sistSendt, (d as NSDictionary).isEqual(to: s) { return }
        do { try WCSession.default.updateApplicationContext(d); sistSendt = d } catch { sistSendt = nil }
        if WCSession.default.isReachable { WCSession.default.sendMessage(d, replyHandler: nil, errorHandler: nil) }
    }

    private var mottatt: [String] = []
    private func motta(_ m: [String: Any]) {
        guard let lager else { return }
        // Fra klokka uten kontakt kommer meldingene i kø, også etter at økta er over: et sett fra forrige økt skal aldri
        // telle i den neste, og samme melding (sendt to ganger når svaret glapp) bare én gang (ko-loft-09).
        if let tid = m["tid"] as? Double {
            guard let o = lager.aktiv, o.slutt == nil, tid >= o.start.timeIntervalSince1970 - 60 else { return }
        }
        if let id = m["id"] as? String {
            guard !mottatt.contains(id) else { return }
            mottatt.append(id)
            if mottatt.count > 100 { mottatt.removeFirst() }
        }
        switch m["type"] as? String {
        case "puls":
            // Pulsen endrer ikke det klokka viser: ikke send hele tilstanden tilbake hvert 4. sekund (yt-loft-1).
            // Forkorter pulsen hvilen, sendes det fra hvileSlutt.
            if let b = m["bpm"] as? Double { lager.nyPuls(b) }
            return
        case "sett":
            let reps = (m["reps"] as? Int).flatMap { (1...50).contains($0) ? $0 : nil }
            guard lager.aktiv?.slutt == nil, lager.settFerdigFraKnapp(
                reps: reps, boble: false, trykket: (m["tid"] as? Double).map { Date(timeIntervalSince1970: $0) } ?? Date()) else { return }
            if let s = lager.aktiv?.alleFerdigeSett.last, Coach.delt.tilstand != .av {
                Coach.delt.si("\(Format.kg(s.kg)) ganger \(s.reps).\(lager.nyRekord != nil ? " Ny rekord!" : "")")
            }
        case "neste":
            if let o = lager.aktiv, let i = o.ovelser.indices.first(where: { $0 > o.aktiv && !o.ovelser[$0].erFerdig }) {
                lager.velgOvelse(i)
            }
        default: break
        }
        send()
    }

    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        Task { @MainActor in self.sistSendt = nil; self.send() }
    }
    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}
    nonisolated func sessionDidDeactivate(_ session: WCSession) { session.activate() }
    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        Task { @MainActor in self.motta(message) }
    }
    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        Task { @MainActor in self.motta(userInfo) }
    }
}
