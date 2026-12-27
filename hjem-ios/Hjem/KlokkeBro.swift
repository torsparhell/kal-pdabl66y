import Felles
import UIKit
import WatchConnectivity

/// Klokkeappen (Tor 27.12.2026): klokka ber iPhonen åpne eller låse veggen. iPhonen legger det inn på serveren med
/// sin egen innlogging og svarer først når veggskjermen har kvittert.
final class KlokkeBro: NSObject, WCSessionDelegate {
    static let shared = KlokkeBro()

    func start() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    func session(_ s: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        if let error { Feillogg.logg("klokke.bro", "\(error)") }
    }
    func sessionDidBecomeInactive(_ s: WCSession) {}
    func sessionDidDeactivate(_ s: WCSession) { s.activate() }

    func session(_ s: WCSession, didReceiveMessage m: [String: Any], replyHandler: @escaping ([String: Any]) -> Void) {
        let handling = m["handling"] as? String == "las" ? "las" : "apne"
        Task { @MainActor in
            let tid = UIApplication.shared.beginBackgroundTask()
            replyHandler(await Self.utfør(handling))
            UIApplication.shared.endBackgroundTask(tid)
        }
    }

    private struct Bedt: Decodable { let bedt: String; let minutter: Int }
    private struct Status: Decodable { let tatt: Bool }

    @MainActor
    private static func utfør(_ handling: String) async -> [String: Any] {
        do {
            let svar = try await API.shared.rest("POST", "rpc/hjem_vegg_opplas_be", body: JSONEncoder().encode(["p_handling": handling]))
            let bedt = try JSONDecoder().decode(Bedt.self, from: svar)
            for _ in 0..<10 {
                try await Task.sleep(for: .seconds(1))
                let s = try await API.shared.rest("POST", "rpc/hjem_vegg_opplas_status", body: JSONEncoder().encode(["p_bedt": bedt.bedt]))
                if try JSONDecoder().decode(Status.self, from: s).tatt { return ["minutter": bedt.minutter] }
            }
            return ["feil": "Veggen svarte ikke"]
        } catch {
            Feillogg.logg("klokke.bro", "\(error)")
            return ["feil": "Fikk ikke kontakt. Åpne Hjemme på iPhonen"]
        }
    }
}
