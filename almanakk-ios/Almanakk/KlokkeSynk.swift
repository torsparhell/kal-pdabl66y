import Foundation
import UIKit
import WatchConnectivity

/// Sender kalenderen til Almanakk på Apple Watch (6.12.2026).
/// Klokka henter ikke fra Google selv: den viser det iPhonen sist sendte, som widgetene.
/// Gratis og lokalt (WatchConnectivity), ingen server og ingen KI.
final class KlokkeSynk: NSObject, WCSessionDelegate {
    static let shared = KlokkeSynk()

    /// Siste pakke som venter på at økta er klar
    private var venter: Data?
    /// Siste pakke som er sendt (svaret når klokka ber om data)
    private var sist: Data?
    /// Når klokka sist fikk iPhonen til å hente fra Google (bare lest og skrevet på hovedtråden)
    private var sistHentetForKlokka: Date?

    func start() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    /// Kalles fra hovedtråden når widgetdataene skrives
    func send(_ snapshot: WidgetSnapshot) {
        guard WCSession.isSupported(), let data = snapshot.pakket() else { return }
        venter = data
        sendHvisKlar()
    }

    private func sendHvisKlar() {
        let s = WCSession.default
        guard s.activationState == .activated, s.isPaired, s.isWatchAppInstalled, let data = venter else { return }
        do {
            try s.updateApplicationContext(["snapshot": data])
            sist = data
            venter = nil
        } catch {
            // Prøves igjen ved neste endring eller når klokka ber om data
        }
    }

    // MARK: WCSessionDelegate (kalles på en bakgrunnstråd)

    func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        DispatchQueue.main.async { self.sendHvisKlar() }
    }

    func sessionDidBecomeInactive(_ session: WCSession) {}

    func sessionDidDeactivate(_ session: WCSession) {
        // Byttet klokke: koble til den nye
        session.activate()
    }

    func sessionWatchStateDidChange(_ session: WCSession) {
        DispatchQueue.main.async { self.sendHvisKlar() }
    }

    /// Klokka ber om ferske data («hent»): svar med det siste vi har
    func session(_ session: WCSession, didReceiveMessage message: [String: Any],
                 replyHandler: @escaping ([String: Any]) -> Void) {
        DispatchQueue.main.async {
            let data = self.venter ?? self.sist ?? WidgetSnapshot.load()?.pakket()
            replyHandler(data.map { ["snapshot": $0] } ?? [:])
            // Appen ble kanskje vekket bare for dette. Da henter vi fra Google først (feiljakt b03-08): før ble bare
            // det gamle bildet skrevet på nytt, så klokka viste en kalender uten endringer gjort andre steder.
            // Når hentingen er ferdig, sender kalenderen selv en ny pakke til klokka (WidgetBridge → send).
            // Er appen framme, henter den allerede selv. Høyst én henting hvert annet minutt; uten nett skjer ingenting.
            Task { @MainActor in
                if UIApplication.shared.applicationState != .active,
                   let store = WidgetBridge.shared.calendar,
                   self.sistHentetForKlokka.map({ Date().timeIntervalSince($0) > 120 }) ?? true {
                    self.sistHentetForKlokka = Date()
                    await store.reload(around: Date())
                }
                KalenderApp.oppdatert()
            }
        }
    }
}
