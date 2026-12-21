import Foundation
import CryptoKit
import WatchConnectivity

/// Kobler iPhone-appen til klokkeappen (Apple Watch Smart Stack, 4.12.2026).
///
/// Klokka får en egen tilfeldig nøkkel som bare kan lese raden «gjoreliste» i tabellen `klokke`
/// (RPC `klokke_hent`). Databasen lagrer bare sha256 av nøkkelen. Nøkkelen og siste øyeblikksbilde
/// sendes til klokka med WatchConnectivity; etterpå henter klokke-widgeten selv fra Supabase.
final class Klokke: NSObject, WCSessionDelegate {
    static let shared = Klokke()

    private let nokkelKey = "klokkeNokkel"
    private let registrertKey = "klokkeNokkelRegistrert"
    private var sisteSnap: Data?

    func start() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    func send(_ snap: Data) {
        sisteSnap = snap
        Task { await sendTilKlokka() }
    }

    /// Nøkkelen ligger i nøkkelringen på telefonen, ikke i UserDefaults (feiljakt gj-b18-07).
    /// En gammel nøkkel fra UserDefaults flyttes over første gang.
    private func nokkel() -> String {
        if let n = lesNokkel() { return n }
        if let gammel = UserDefaults.standard.string(forKey: nokkelKey) {
            lagreNokkel(gammel)
            UserDefaults.standard.removeObject(forKey: nokkelKey)
            return gammel
        }
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        let n = Data(bytes).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        lagreNokkel(n)
        UserDefaults.standard.set(false, forKey: registrertKey)
        return n
    }

    private var nokkelSporring: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrAccount as String: "gjoreliste-klokkenokkel"]
    }
    private func lesNokkel() -> String? {
        var q = nokkelSporring
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }
    private func lagreNokkel(_ n: String) {
        SecItemDelete(nokkelSporring as CFDictionary)
        var q = nokkelSporring
        q[kSecValueData as String] = Data(n.utf8)
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(q as CFDictionary, nil)
    }

    /// Ved utlogging, mens innloggingen ennå finnes: nøkkelen slettes også på serveren, så en klokke som ikke fikk
    /// beskjeden (ikke i nærheten), ikke kan hente flere bilder med den gamle nøkkelen (fe-gjoreliste-19).
    func fjernNokkelPaServer() async {
        guard API.shared.isLoggedIn, let n = lesNokkel() else { return }
        let hash = SHA256.hash(data: Data(n.utf8)).map { String(format: "%02x", $0) }.joined()
        try? await API.shared.delete("klokke_nokler", hvor: "hash", er: hash)
    }

    /// Ved utlogging: glem nøkkelen og be klokka slette sin, så klokka og klokke-widgeten
    /// slutter å vise oppgavene (feiljakt gj-b19-10). Ny innlogging lager en ny nøkkel.
    func koblFra() {
        sisteSnap = nil
        SecItemDelete(nokkelSporring as CFDictionary)
        UserDefaults.standard.removeObject(forKey: nokkelKey)
        UserDefaults.standard.set(false, forKey: registrertKey)
        guard WCSession.isSupported() else { return }
        let s = WCSession.default
        guard s.activationState == .activated, s.isPaired, s.isWatchAppInstalled else { return }
        try? s.updateApplicationContext(["fra": true, "tid": Date().timeIntervalSince1970])
    }

    private func sendTilKlokka() async {
        guard WCSession.isSupported() else { return }
        let s = WCSession.default
        guard s.activationState == .activated, s.isPaired, s.isWatchAppInstalled, API.shared.isLoggedIn else { return }
        let n = nokkel()
        if !UserDefaults.standard.bool(forKey: registrertKey) {
            let hash = SHA256.hash(data: Data(n.utf8)).map { String(format: "%02x", $0) }.joined()
            do {
                try await API.shared.upsert("klokke_nokler", ["hash": hash, "app": "gjoreliste"])
                UserDefaults.standard.set(true, forKey: registrertKey)
            } catch { return }
        }
        var ctx: [String: Any] = ["nokkel": n]
        if let d = sisteSnap { ctx["snap"] = d }
        try? s.updateApplicationContext(ctx)
    }

    // MARK: WCSessionDelegate

    func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        Task { await sendTilKlokka() }
    }
    func sessionWatchStateDidChange(_ session: WCSession) {
        Task { await sendTilKlokka() }
    }
    func sessionDidBecomeInactive(_ session: WCSession) {}
    func sessionDidDeactivate(_ session: WCSession) { WCSession.default.activate() }
}
