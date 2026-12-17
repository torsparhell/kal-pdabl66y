import SwiftUI
import UIKit
import UserNotifications
import BackgroundTasks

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
    /// Widget i bakgrunnen (Tor 17.12.2026): hjemskjerm-widgeten viser bare det appen sist lagret.
    /// To veier vekker appen så den henter lista og skriver widgeten på nytt, uten at Tor åpner den:
    /// 1. stille push fra Supabase (cron gjoreliste-stille-push) når oppgaver er endret,
    /// 2. bakgrunnsoppdatering fra iOS omtrent hver halvtime som reserve (iOS bestemmer selv når).
    static let widgetOppgave = "no.sparhell.gjoreliste.widget"

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: Self.widgetOppgave, using: nil) { oppgave in
            Self.planleggBakgrunn()
            let jobb = Task { @MainActor in
                if Store.shared.loggedIn { await Store.shared.load() }
                oppgave.setTaskCompleted(success: true)
            }
            oppgave.expirationHandler = { jobb.cancel() }
        }
        Self.planleggBakgrunn()
        return true
    }

    static func planleggBakgrunn() {
        let r = BGAppRefreshTaskRequest(identifier: widgetOppgave)
        r.earliestBeginDate = Date().addingTimeInterval(30 * 60)
        try? BGTaskScheduler.shared.submit(r)
    }

    func application(_ application: UIApplication, didReceiveRemoteNotification userInfo: [AnyHashable: Any],
                     fetchCompletionHandler completionHandler: @escaping (UIBackgroundFetchResult) -> Void) {
        guard userInfo["type"] as? String == "widget" else { completionHandler(.noData); return }
        Task { @MainActor in
            // Er appen åpen, holder Live-koblingen lista oppdatert fra før.
            guard Store.shared.loggedIn, application.applicationState != .active else { completionHandler(.noData); return }
            await Store.shared.load()
            completionHandler(.newData)
        }
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        let t = deviceToken.map { String(format: "%02x", $0) }.joined()
        Task { @MainActor in PushVarsler.shared.nyttToken(t) }
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        NSLog("Gjøreliste push: %@", String(describing: error))
    }
}
