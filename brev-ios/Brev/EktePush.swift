import SwiftUI
import Felles
import UIKit

/// Tar imot push-tokenet fra iOS
final class BrevAppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        let token = deviceToken.map { String(format: "%02x", $0) }.joined()
        Task { await EktePush.shared.registrer(token: token) }
    }

    /// Varsel om ny e-post: last ned hele e-posten med bildene mens den ligger i varselet (Tor 1.12.2026)
    func application(_ application: UIApplication,
                     didReceiveRemoteNotification userInfo: [AnyHashable: Any]) async -> UIBackgroundFetchResult {
        // Serveren har sendt en planlagt e-post: ta den ut av Utboks
        if userInfo["planlagtSendt"] != nil {
            await NotificationManager.shared.syncScheduled()
            return .newData
        }
        // E-post arkivert, slettet eller lest på Mac-en (eller en annen enhet): fjern varslene her (Tor 17.12.2026)
        if let ider = userInfo["fjernVarsler"] as? [String] {
            await NotificationManager.shared.fjernVarsler(ider: ider)
            return .newData
        }
        // Arkivert eller slettet et annet sted (Gmail på nett, Mac-en): hent innboksen på nytt (Tor 17.12.2026)
        if userInfo["innboksEndret"] != nil {
            await NotificationManager.shared.innboksEndret()
            return .newData
        }
        guard let account = (userInfo["accountID"] as? String).flatMap(UUID.init(uuidString:)),
              let uid = (userInfo["uid"] as? NSNumber)?.uint32Value else { return .noData }
        await NotificationManager.shared.prefetch(accountID: account, uid: uid)
        return .newData
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        let melding = "iOS ga ikke tilgang til push: " + MailStore.describe(error)
        Task { @MainActor in EktePush.shared.feil = melding }
    }
}

/// Ekte push (fra 0.27): serveren (Edge-funksjonen brev-push) sjekker innboksene hvert minutt
/// og varsler med en gang, også når Brev er lukket. Passord og Google-innlogging ligger kryptert i Supabase Vault.
@MainActor
final class EktePush: ObservableObject {
    static let shared = EktePush()

    @Published private(set) var aktiv = PushAPI.aktiv
    @Published private(set) var arbeider = false
    /// Feil i push-oppsettet: lagres i app_feil og vises i feilbanneret, ikke bare på push-siden i Innstillinger –
    /// ellers kunne varslene stoppe uten at noen merket det (gk-brev-3-10)
    @Published var feil: String? {
        didSet {
            guard let feil, feil != oldValue else { return }
            Feillogg.logg("ekte-push", feil)
            NotificationCenter.default.post(name: .brevLagringFeilet, object: "Push-varsler: " + feil)
        }
    }
    @Published private(set) var status: [KontoStatus] = []
    private var sistSynket: Date?

    struct KontoStatus: Decodable, Identifiable {
        let konto_id: UUID
        let etikett: String
        let varsle: Bool
        let feil: String?
        var id: UUID { konto_id }
    }

    func slaPa(accounts: AccountStore, settings: SettingsStore) async {
        arbeider = true
        defer { arbeider = false }
        feil = nil
        guard await GjorelisteInnlogging.tilgang() != nil else { feil = PushAPI.Feil.ikkeInnlogget.errorDescription; return }
        _ = await NotificationManager.shared.requestPermission()
        do {
            try await synk(accounts: accounts, settings: settings)
            settAktiv(true)
            UIApplication.shared.registerForRemoteNotifications()
            await hentStatus()
        } catch {
            feil = MailStore.describe(error)
        }
    }

    func slaAv() async {
        arbeider = true
        defer { arbeider = false }
        do {
            try await PushAPI.rpc("brev_push_rydd", ["p_beholde": NSNull()])   // sletter innlogginger og push-token på serveren
            settAktiv(false)
            status = []
            feil = nil
        } catch {
            feil = MailStore.describe(error)
        }
    }

    /// Når Brev åpnes: nytt push-token, endrede varselvalg, regler og innlogginger (høyst hvert 10. minutt)
    func oppstart(accounts: AccountStore, settings: SettingsStore, tving: Bool = false) async {
        guard aktiv else { return }
        if !tving, let sist = sistSynket, Date().timeIntervalSince(sist) < 600 { return }
        UIApplication.shared.registerForRemoteNotifications()
        do { try await synk(accounts: accounts, settings: settings) } catch {
            // Nettbrudd ved åpning: ingen feilbanner – synken prøves igjen neste gang Brev blir aktiv,
            // og serveren varsler med det den har fra før (app_feil 21.–22.12.2026)
            guard !PushAPI.erForbigaende(error) else { return }
            feil = MailStore.describe(error)
        }
        await hentStatus()
    }

    func registrer(token: String) async {
        guard aktiv else { return }
        do { try await PushAPI.rpcMedNyttForsøk("brev_push_enhet", ["p_token": token]) } catch { feil = MailStore.describe(error) }
    }

    func hentStatus() async {
        guard let data = try? await PushAPI.rpc("brev_push_status"),
              let liste = try? JSONDecoder().decode([KontoStatus].self, from: data) else { return }
        status = liste
    }

    private func synk(accounts: AccountStore, settings: SettingsStore) async throws {
        for account in accounts.active {
            let prefs = settings.notify(for: account.id)
            let konto: [String: Any] = [
                "konto_id": account.id.uuidString,
                "etikett": account.label,
                "epost": account.email,
                "type": account.kind.rawValue,
                "imap_host": account.imapHost,
                "imap_port": account.imapPort,
                "brukernavn": account.username,
                // Kontosynk (16.12.2026): Brev for Windows henter kontoene herfra og trenger også disse
                "smtp_host": account.smtpHost,
                "smtp_port": account.smtpPort,
                "visningsnavn": account.displayName,
                "farge": account.colorIndex,
                "varsle": prefs.enabled,   // også skjult innboks: e-post som bare ligger der, skal varsles (Tor 2.12.2026)
                "lyd": prefs.sound,
                "forhandsvisning": prefs.showPreview,
            ]
            let hemmelighet: Any = Keychain.password(for: account.id).map { $0 as Any } ?? NSNull()
            try await PushAPI.rpcMedNyttForsøk("brev_push_konto", ["p_konto": konto, "p_hemmelighet": hemmelighet])
        }
        try await PushAPI.rpcMedNyttForsøk("brev_push_rydd", ["p_beholde": accounts.active.map(\.id.uuidString)])
        // Regler går via RegelSynk, så regler laget på Macen ikke overskrives av en eldre liste her
        await RegelSynk.synk(settings)
        sistSynket = Date()
    }

    private func settAktiv(_ på: Bool) {
        aktiv = på
        UserDefaults.standard.set(på, forKey: PushAPI.aktivNokkel)
    }
}
