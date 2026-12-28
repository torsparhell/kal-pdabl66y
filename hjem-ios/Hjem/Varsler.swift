import Felles
import SwiftUI
import UIKit
import UserNotifications

/// Varsel ved nye beskjeder og ting på listene (0.3, Tor 2.12.2026).
/// Telefonen registrerer push-tokenet sitt og hvem som bruker den i `hjem_push_enheter`.
/// Triggerne på hjem_beskjed og hjem_liste kaller Edge-funksjonen hjem-push, som sender varselet med APNs
/// til de andre: beskjeder til den de er til (eller alle andre enn avsenderen), listeting til alle andre enn den som la dem til.
@MainActor
final class Varsler: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    static let shared = Varsler()

    /// Standard: på for iPhone, av for iPad (veggskjermen skal ikke pipe)
    @Published var pa: Bool = UserDefaults.standard.object(forKey: "varsler") as? Bool
        ?? (UIDevice.current.userInterfaceIdiom == .phone) {
        didSet {
            UserDefaults.standard.set(pa, forKey: "varsler")
            Task { await oppdater() }
        }
    }
    @Published var feil: String?
    private var token: String? = UserDefaults.standard.string(forKey: "pushToken")

    func start() {
        UNUserNotificationCenter.current().delegate = self
        Task { await oppdater() }
    }

    /// Før utlogging: enheten tas ut av varsellista, ellers fortsatte varslene å komme til en telefon som er logget ut
    /// (feiljakt 13.12.2026). Venter høyst to sekunder, så utloggingen ikke henger uten nett.
    func avregistrer() async {
        UserDefaults.standard.removeObject(forKey: "pushRegistrert")
        guard let token, API.shared.isLoggedIn else { return }
        let jobb = Task { _ = try? await API.shared.rest("DELETE", "hjem_push_enheter", query: [URLQueryItem(name: "token", value: "eq." + token)]) }
        let frist = Task { try? await Task.sleep(for: .seconds(2)); jobb.cancel() }
        await jobb.value
        frist.cancel()
    }

    /// Kalles ved oppstart, når bryteren endres og når «Hvem bruker den» endres
    func oppdater() async {
        guard API.shared.isLoggedIn else { return }
        if pa {
            let ok = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
            guard ok else { feil = "Varsler er slått av for Hjem i iPhone-innstillingene."; return }
            feil = nil
            UIApplication.shared.registerForRemoteNotifications()
            if let token { await registrer(token) }
        } else if let token {
            UserDefaults.standard.removeObject(forKey: "pushRegistrert")
            _ = try? await API.shared.rest("DELETE", "hjem_push_enheter", query: [URLQueryItem(name: "token", value: "eq." + token)])
        }
    }

    func nyttToken(_ t: String) {
        token = t
        UserDefaults.standard.set(t, forKey: "pushToken")
        guard pa else { return }
        Task { await registrer(t) }
    }

    /// Sendes bare når nøkkelen eller «Hvem bruker den» er ny, og ellers én gang om dagen (yt-hjem-3: før hver gang
    /// appen kom fram)
    private func registrer(_ t: String) async {
        let merke = [t, Store.shared.hvem, Dato.idag].joined(separator: "|")
        guard UserDefaults.standard.string(forKey: "pushRegistrert") != merke else { return }
        let rad: [String: Any] = ["token": t, "hvem": Store.shared.hvem, "oppdatert": Dato.iso()]
        do {
            _ = try await API.shared.rest("POST", "hjem_push_enheter", body: try JSONSerialization.data(withJSONObject: rad),
                                          prefer: "resolution=merge-duplicates,return=minimal")
            UserDefaults.standard.set(merke, forKey: "pushRegistrert")
        } catch {
            if erAvbrutt(error) { return }
            meld(error, uten: error is URLError)
        }
    }

    /// Samme feil logges bare én gang mens appen går. Uten nett prøves det igjen neste gang appen kommer fram.
    private var logget: String?
    func meld(_ error: Error, uten nett: Bool = false) {
        let kode = hjemFeilkode(error)
        feil = "Fikk ikke slått på varsler (\(kode)). Prøver igjen neste gang appen åpnes."
        guard !nett, logget != kode else { return }
        logget = kode
        Feillogg.logg("varsler.registrering", "Fikk ikke slått på varsler (\(kode))", feil: error)
    }

    // Mens appen er åpen, vises det nye uansett (appen henter hvert 20. sekund), så ingen banner da
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        []
    }

    /// Han trykket på varselet eller en knapp på det. Varslene fra fliser meldes til React Native, som avgjør hva det betyr.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive r: UNNotificationResponse) async {
        let id = r.notification.request.identifier, knapp = r.actionIdentifier, data = r.notification.request.content.userInfo["rn"] as? [String: String] ?? [:]
        guard id.hasPrefix("rn."), knapp != UNNotificationDismissActionIdentifier else { return }
        await MainActor.run {
            RNBro.shared.siNår(["type": "hendelse", "hva": "varsel", "id": String(id.dropFirst(3)), "knapp": knapp.hasPrefix("rn.") ? String(knapp.dropFirst(3)) : "", "data": data])
        }
    }
}

final class HjemAppDelegate: NSObject, UIApplicationDelegate {
    /// React Native spør etter vinduet her når appen går i bakgrunnen (RCTKeyWindow). Uten dette krasjet Hjemme da
    /// (Tor 28.12.2026: «-[SwiftUI.AppDelegate window]: unrecognized selector»). Ikke ta det bort.
    @objc var window: UIWindow? {
        get {
            let scener = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            return scener.compactMap { $0.keyWindow }.first ?? scener.first?.windows.first
        }
        set {}
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        let t = deviceToken.map { String(format: "%02x", $0) }.joined()
        Task { @MainActor in Varsler.shared.nyttToken(t) }
    }

    /// Apple ga ingen nøkkel for varsler. Før ble det ikke sagt noe sted.
    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        Varsler.shared.meld(error)
    }
}
