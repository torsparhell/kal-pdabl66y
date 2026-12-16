import SwiftUI
import UIKit
import UserNotifications

/// Morgenhilsenen som ekte push (Tor 9.12.2026, tone A; bygget 16.12.2026).
/// Telefonen registrerer push-tokenet sitt i `gjoreliste_push_enheter`. Når BRIEF-kjøringen skriver
/// `gjoreliste_morgenhilsen`, kaller triggeren Edge-funksjonen gjoreliste-push, som sender hilsenen med APNs.
/// Trykk på hilsenen åpner bare appen (lista) – `VarselKnapper` finner ingen oppgave med den ID-en.
/// Ingen ny skjerm og ingen bryter: tillatelsen til varsler har appen fra før (påminnelsene).
@MainActor
final class PushVarsler {
    static let shared = PushVarsler()
    private var token: String? = UserDefaults.standard.string(forKey: "gjorelistePushToken")

    /// Kalles ved oppstart, når appen blir aktiv og etter innlogging
    func oppdater() async {
        guard API.shared.isLoggedIn else { return }
        let ok = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        guard ok else { return }
        UIApplication.shared.registerForRemoteNotifications()
        if let token { await registrer(token) }
    }

    func nyttToken(_ t: String) {
        let nytt = t != token
        token = t
        UserDefaults.standard.set(t, forKey: "gjorelistePushToken")
        if nytt { Task { await registrer(t) } }
    }

    private func registrer(_ t: String) async {
        guard API.shared.isLoggedIn else { return }
        do {
            try await API.shared.upsert("gjoreliste_push_enheter", ["token": t, "oppdatert": ISO8601DateFormatter().string(from: Date())])
        } catch {
            NSLog("Gjøreliste push-token: %@", String(describing: error))
        }
    }
}

final class GjorelisteAppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        let t = deviceToken.map { String(format: "%02x", $0) }.joined()
        Task { @MainActor in PushVarsler.shared.nyttToken(t) }
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        NSLog("Gjøreliste push: %@", String(describing: error))
    }
}
