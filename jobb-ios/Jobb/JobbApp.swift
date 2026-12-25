import SwiftUI
import UserNotifications

@main
struct JobbApp: App {
    init() {
        #if DEBUG
        if Skjermtest.aktiv { Skjermtest.klargjor(); return }
        #endif
        // Jobb sender ingen krasjrapporter (Tor 22.12.2026: «skru av krasjrapportering i jobb») – appen skal ikke sende
        // noe til Tors server. Rapporter eldre versjoner la i kø på telefonen, slettes her uten å bli sendt.
        // Legg aldri Krasjrapport.start, Feillogg eller annet som sender til Supabase inn i Jobb igjen.
        if let stotte = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
            try? FileManager.default.removeItem(at: stotte.appendingPathComponent("krasj-ventende", isDirectory: true))
        }
        JobbVarsler.registrer()
        JobbKlokkeSynk.shared.start()   // Jobb på Apple Watch (Tor 7.12.2026)
        Task { @MainActor in TogVarsel.shared.gjenoppta() }   // fortsett å følge toget etter omstart
        // Filer lagret av eldre versjoner: ta dem ut av iCloud-sikkerhetskopien og krypter dem
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        for navn in ["telefonliste.txt", "tpo.json"] {
            let url = dir.appendingPathComponent(navn)
            if FileManager.default.fileExists(atPath: url.path) { Personvern.beskytt(url) }
        }
    }

    var body: some Scene {
        WindowGroup {
            #if DEBUG
            if Skjermtest.harEgenRot { Skjermtest.egenRot }
            else if Skjermtest.indre { SkjermtestIndre(innhold: ContentView()).ignoresSafeArea() }
            else { ContentView() }
            #else
            ContentView()
            #endif
        }
    }
}

// MARK: - Knapp i TPO-varslene: «Åpne TPO» (design-review 1.12.2026)

@MainActor
final class JobbVarsler: NSObject, UNUserNotificationCenterDelegate {
    static let delegat = JobbVarsler()
    static let kategori = "tpo"
    /// Siden som skal vises når appen åpnes fra et varsel (ContentView følger med på den)
    static let visSide = Notification.Name("jobb.visSide")

    static func registrer() {
        let apne = UNNotificationAction(identifier: "apne-tpo", title: "Åpne TPO", options: [.foreground],
                                        icon: UNNotificationActionIcon(systemImageName: "person.2.badge.gearshape"))
        UNUserNotificationCenter.current().setNotificationCategories([
            UNNotificationCategory(identifier: kategori, actions: [apne], intentIdentifiers: [])
        ])
        UNUserNotificationCenter.current().delegate = delegat
    }

    /// Ferdig-svar i stedet for `async`: async-utgaven svarer iOS fra en bakgrunnstråd, og UIKit kan da stoppe appen
    /// (krasjet i Gjøreliste 21.12.2026). Svaret gis alltid på hovedtråden.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                            withCompletionHandler completionHandler: @escaping () -> Void) {
        let kategori = response.notification.request.content.categoryIdentifier
        Task { @MainActor in
            if kategori == JobbVarsler.kategori { NotificationCenter.default.post(name: JobbVarsler.visSide, object: Site.tpo.rawValue) }
            completionHandler()
        }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}
