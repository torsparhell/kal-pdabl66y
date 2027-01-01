import Felles
import SwiftUI
import UserNotifications
#if os(iOS)
import BackgroundTasks
import UIKit
#else
import AppKit
#endif

/// Varsler (Tor 1.1.2027): fra PC-en gjennom Apple, også når appen er lukket (lokalki-push). Virker ikke det, gir appen
/// selv et lokalt varsel som før. Teksten er nøytral: ingenting fra samtalen står på låst skjerm.
@MainActor
enum Varsel {
    /// Har appen han foran seg nå? Da trengs ikke noe varsel.
    static var framme: Bool {
        #if os(iOS)
        UIApplication.shared.applicationState != .background
        #else
        NSApplication.shared.isActive
        #endif
    }

    /// Kobles én gang ved oppstart: lokalt varsel når noe blir ferdig, og trykk på et varsel åpner samtalen
    static func koble(_ ramme: Ramme) {
        ramme.motor.vedFerdig = { [weak motor = ramme.motor] f in
            guard let motor, !framme else { return }
            send(f, motor.valg)
        }
        Varseltrykk.delt.aapne = { [weak ramme] id in
            guard let ramme else { return }
            if Motor.erInk(id) {
                ramme.sluttSnakk()
                Task { if ramme.motor.ink?.id != id { guard await ramme.motor.aapneInk(id) else { return } }; ramme.visSamtale() }
            } else if ramme.motor.post(id) != nil { ramme.aapne(id) }
        }
        UNUserNotificationCenter.current().delegate = Varseltrykk.delt
    }

    private static func send(_ f: Motor.Ferdig, _ valg: Skjermvalg) {
        let type: Varseltype, samtale: String?
        switch f {
        case .svar(let id): type = .svarKlart; samtale = id
        case .bilde(let id): type = .bildeKlart; samtale = id
        case .jobb(let id, let stoppet): type = stoppet ? .kodejobbTrenger : .kodejobbFerdig; samtale = id
        case .feil(let id): type = .svarFeil; samtale = id
        case .vekking: type = .vekking; samtale = nil
        }
        // Sender PC-en varsel til denne enheten, kommer det ikke et lokalt i tillegg. Vekkingen vet bare appen om.
        if type != .vekking, VarselPush.virker { return }
        guard valg.vil(type, ink: samtale.map(Motor.erInk) ?? false) else { return }
        let c = UNMutableNotificationContent()
        c.title = switch type {
        case .svarKlart: "Svaret er klart"
        case .bildeKlart: "Bildet er klart"
        case .kodejobbFerdig: "Kodejobben er ferdig"
        case .kodejobbTrenger: "Kodejobben trenger deg"
        case .svarFeil: "Svaret eller lastingen feilet"
        default: "PC-en våknet ikke"
        }
        c.sound = .default
        if let samtale { c.userInfo = ["samtale": samtale] }
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: type.rawValue + (samtale ?? ""), content: c, trigger: nil), withCompletionHandler: nil)
    }

    /// Spør bare når han slår bryteren på
    static func beOmTillatelse() async -> Bool { (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) == true }
    static func avslaatt() async -> Bool { await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .denied }
    /// Han er inne i appen: varslene har gjort sitt
    static func ryddBort() { UNUserNotificationCenter.current().removeAllDeliveredNotifications() }

    static var systeminnstillinger: URL? {
        #if os(iOS)
        URL(string: UIApplication.openNotificationSettingsURLString)
        #else
        URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension")
        #endif
    }

    #if os(iOS)
    /// Samme tekst står i Ny1-Info.plist
    nonisolated static let bakgrunnsid = "no.sparhell.ny1.sjekk"
    /// Ber iOS vekke appen en kort stund senere. iOS bestemmer selv når, og om, det skjer.
    static func planlegg(_ m: Motor) {
        guard m.valg.varsler, m.venterPaaNoe else { return }
        let r = BGAppRefreshTaskRequest(identifier: bakgrunnsid)
        r.earliestBeginDate = Date(timeIntervalSinceNow: 60)
        try? BGTaskScheduler.shared.submit(r)
    }
    #endif
}

final class Varseltrykk: NSObject, UNUserNotificationCenterDelegate, @unchecked Sendable {
    static let delt = Varseltrykk()
    @MainActor var aapne: ((String) -> Void)?

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler completionHandler: @escaping () -> Void) {
        let id = response.notification.request.content.userInfo["samtale"] as? String
        Task { @MainActor in if let id { Varseltrykk.delt.aapne?(id) } }
        completionHandler()
    }
}

/// Push-adressen til denne enheten, og valgene hans, meldt inn så PC-en vet hva den skal sende hit
@MainActor @Observable
final class VarselPush {
    static let delt = VarselPush()
    private(set) var innlogget = true
    private(set) var feil: String?
    @ObservationIgnored private var jobb: Task<Void, Never>?
    @ObservationIgnored private var sagtFra = false

    /// Begge deler må virke: enheten er meldt inn, og PC-en kan sende
    static var virker: Bool { UserDefaults.standard.string(forKey: "pushEnhet") != nil && UserDefaults.standard.bool(forKey: "pushKlar") }

    /// Ved oppstart, når appen kommer fram, når han endrer et valg og etter innlogging
    func oppdater(_ motor: Motor) {
        if motor.valg.varsler {
            #if os(iOS)
            UIApplication.shared.registerForRemoteNotifications()
            #else
            NSApplication.shared.registerForRemoteNotifications()
            #endif
        }
        meld(motor)
    }
    func fikk(_ token: Data) {
        UserDefaults.standard.set(token.map { String(format: "%02x", $0) }.joined(), forKey: "pushToken")
        if let m = motor { meld(m) }
    }
    func mislyktes(_ e: Error) {
        UserDefaults.standard.removeObject(forKey: "pushEnhet")
        feil = "Apple ga ikke appen en varseladresse."
        Feillogg.logg("varsler", "Registrering for fjernvarsler feilet", feil: e)
    }
    @ObservationIgnored private weak var motor: Motor?

    private func meld(_ motor: Motor) {
        self.motor = motor
        let forrige = jobb
        jobb = Task {
            await forrige?.value
            guard let token = UserDefaults.standard.string(forKey: "pushToken") else { return }
            let paa = motor.valg.varsler
            guard let tilgang = await Konto.innlogging.tilgang() else {
                innlogget = Konto.innlogging.innloggetSom != nil
                if innlogget { feil = "Fikk ikke lagret varselvalgene. Sjekk nettet." }
                UserDefaults.standard.removeObject(forKey: "pushEnhet")
                if paa, !sagtFra, !innlogget {
                    sagtFra = true
                    motor.lokalFeil = Visningsfeil(tjeneste: "Varsler", kode: "LOGG_INN", tekst: "Logg inn under Innstillinger og Varsler for å få varsler når appen er lukket.", kanProves: false)
                }
                return
            }
            innlogget = true
            struct Kall: Encodable { var p_token: String; var p_plattform: String; var p_typer: [String]; var p_ink_typer: [String] }
            #if os(iOS)
            let plattform = "iphone"
            #else
            let plattform = "mac"
            #endif
            var r = URLRequest(url: Supabase.url.appendingPathComponent("rest/v1/rpc/lokalki_push_enhet"), timeoutInterval: 30)
            r.httpMethod = "POST"
            r.setValue(Supabase.nokkel, forHTTPHeaderField: "apikey")
            r.setValue("Bearer " + tilgang, forHTTPHeaderField: "Authorization")
            r.setValue("application/json", forHTTPHeaderField: "Content-Type")
            r.httpBody = try? JSONEncoder().encode(Kall(p_token: token, p_plattform: plattform, p_typer: motor.valg.valgte(ink: false), p_ink_typer: motor.valg.valgte(ink: true)))
            do {
                let (d, s) = try await URLSession.shared.data(for: r)
                let kode = (s as? HTTPURLResponse)?.statusCode ?? 0
                guard (200..<300).contains(kode) else {
                    feil = "Fikk ikke lagret varselvalgene (HTTP \(kode))."
                    Feillogg.logg("varsler", "Fikk ikke meldt inn enheten: HTTP \(kode)", detaljer: ["svar": String(decoding: d.prefix(500), as: UTF8.self)])
                    return
                }
                feil = nil
                if paa { UserDefaults.standard.set(token, forKey: "pushEnhet") } else { UserDefaults.standard.removeObject(forKey: "pushEnhet") }
            } catch { feil = "Fikk ikke lagret varselvalgene. Sjekk nettet." }
        }
    }
}

#if os(iOS)
final class VarselDelegat: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) { VarselPush.delt.fikk(deviceToken) }
    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) { VarselPush.delt.mislyktes(error) }
}
#else
final class VarselDelegat: NSObject, NSApplicationDelegate {
    func application(_ application: NSApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) { VarselPush.delt.fikk(deviceToken) }
    func application(_ application: NSApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) { VarselPush.delt.mislyktes(error) }
}
#endif

/// Holder innmeldingen i takt med valgene
struct Varselmelding: ViewModifier {
    let motor: Motor
    @Environment(\.scenePhase) private var fase
    func body(content: Content) -> some View {
        content
            .onChange(of: [motor.valg.valgte(ink: false), motor.valg.valgte(ink: true)], initial: true) { _, _ in VarselPush.delt.oppdater(motor) }
            .onChange(of: fase) { _, ny in if ny == .active { VarselPush.delt.oppdater(motor) } }
    }
}
