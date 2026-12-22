import AppKit
import UserNotifications

/// Ekte push på Mac (Tor 8.12.2026): samme server som iPhone (Edge-funksjonen brev-push) varsler
/// Mac-en med en gang, også når Brev er lukket. Kontoene og innloggingene sendes fra iPhone;
/// Mac-en melder bare inn sitt eget push-token (brev_push_enheter har ett token per enhet).
/// Virker ikke push (ingen innlogging, Apple sier nei eller iPhone har slått push av),
/// varsler Brev selv fra innboks-hentingen som før (MailStore.refresh).
final class BrevMacAppDelegate: NSObject, NSApplicationDelegate {
    func application(_ application: NSApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        let token = deviceToken.map { String(format: "%02x", $0) }.joined()
        Task { @MainActor in await MacPush.shared.registrer(token: token) }
    }

    func application(_ application: NSApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        Task { @MainActor in
            MacPush.shared.feil = "macOS ga ikke tilgang til push: " + error.localizedDescription
            MacPush.shared.settAktiv(false)
        }
    }

    /// Push om ny e-post mens Brev kjører: hent den med en gang, så den ligger i lista
    func application(_ application: NSApplication, didReceiveRemoteNotification userInfo: [String: Any]) {
        // Arkivert eller lest på iPhone: fjern varslene her også (Tor 17.12.2026)
        if let ider = userInfo["fjernVarsler"] as? [String] {
            Task { @MainActor in await NotificationManager.shared.fjernVarsler(ider: ider) }
            return
        }
        // Arkivert eller slettet et annet sted (Gmail på nett, iPhone): hent innboksen på nytt (Tor 17.12.2026)
        if userInfo["innboksEndret"] != nil {
            Task { @MainActor in await NotificationManager.shared.innboksEndret() }
            return
        }
        guard let konto = (userInfo["accountID"] as? String).flatMap(UUID.init(uuidString:)),
              let uid = (userInfo["uid"] as? NSNumber)?.uint32Value else { return }
        Task { @MainActor in await NotificationManager.shared.prefetch(accountID: konto, uid: uid) }
    }
}

@MainActor
final class MacPush: ObservableObject {
    static let shared = MacPush()
    @Published var feil: String?
    private var sistSjekket: Date?

    /// Ved oppstart og når Brev blir aktivt (høyst hvert 10. minutt): meld inn tokenet og sjekk at serveren varsler
    func oppstart(tving: Bool = false) async {
        if !tving, let sist = sistSjekket, Date().timeIntervalSince(sist) < 600 { return }
        sistSjekket = Date()
        guard await GjorelisteInnlogging.tilgang() != nil else { settAktiv(false); return }
        _ = await NotificationManager.shared.requestPermission()
        NSApplication.shared.registerForRemoteNotifications()
    }

    func registrer(token: String) async {
        do {
            try await PushAPI.rpcMedNyttForsøk("brev_push_enhet", ["p_token": token])
            // Push teller bare når serveren faktisk følger med på minst én konto med varsler på
            let data = try await PushAPI.rpcMedNyttForsøk("brev_push_status")
            let liste = (try? JSONSerialization.jsonObject(with: data) as? [[String: Any]]) ?? []
            settAktiv(liste.contains { ($0["varsle"] as? Bool) == true })
            feil = nil
        } catch {
            feil = MailStore.describe(error)
            settAktiv(false)
        }
    }

    func settAktiv(_ på: Bool) {
        UserDefaults.standard.set(på, forKey: PushAPI.aktivNokkel)
    }
}
