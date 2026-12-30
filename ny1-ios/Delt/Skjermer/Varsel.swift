import SwiftUI
import UserNotifications
#if os(iOS)
import BackgroundTasks
import UIKit
#else
import AppKit
#endif

/// Lokale varsler (ingen fjernpush). Teksten er nøytral: ingenting fra samtalen står på låst skjerm.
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

    /// Kobles én gang ved oppstart: varsel når noe blir ferdig, og trykk på varselet åpner samtalen
    static func koble(_ ramme: Ramme) {
        ramme.motor.vedFerdig = { [weak motor = ramme.motor] f in
            guard let motor, motor.valg.varsler, !framme else { return }
            send(f)
        }
        Varseltrykk.delt.aapne = { [weak ramme] id in
            guard let ramme, ramme.motor.post(id) != nil else { return }
            ramme.aapne(id)
        }
        UNUserNotificationCenter.current().delegate = Varseltrykk.delt
    }

    private static func send(_ f: Motor.Ferdig) {
        let c = UNMutableNotificationContent()
        let samtale: String, nokkel: String
        switch f {
        case .svar(let id): c.title = "Svaret er klart"; samtale = id; nokkel = "svar-"
        case .jobb(let id, let stoppet): c.title = stoppet ? "Kodejobben stoppet" : "Kodejobben er ferdig"; samtale = id; nokkel = "jobb-"
        }
        c.sound = .default
        c.userInfo = ["samtale": samtale]
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: nokkel + samtale, content: c, trigger: nil), withCompletionHandler: nil)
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

/// Bryteren på Innstillinger
struct Varselvalg: View {
    let motor: Motor
    @State private var avslaatt = false
    @Environment(\.scenePhase) private var fase
    @Environment(\.openURL) private var aapne

    var body: some View {
        Section {
            Toggle("Varsler", isOn: Binding(get: { motor.valg.varsler && !avslaatt }, set: { sett($0) }))
            if avslaatt {
                Label("Varsler for Lokal KI er slått av i systemet", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                Button("Åpne innstillingene", systemImage: "gearshape") { if let u = Varsel.systeminnstillinger { aapne(u) } }
            }
        } footer: {
            #if os(iOS)
            Text("Sier fra når et svar eller en kodejobb er ferdig mens du er ute av appen.\nTar det mer enn et halvt minutt, kan varselet komme sent eller utebli.\nSveiper du bort appen, kommer det ingen.")
            #else
            Text("Sier fra når et svar eller en kodejobb er ferdig mens du er i et annet program.\nAvslutter du Lokal KI, kommer det ingen.")
            #endif
        }
        .task { await sjekk() }
        .onChange(of: fase) { _, ny in if ny == .active { Task { await sjekk() } } }
    }
    private func sjekk() async {
        let nei = await Varsel.avslaatt()
        avslaatt = nei && (avslaatt || motor.valg.varsler)
    }
    private func sett(_ paa: Bool) {
        guard paa else { motor.valg.varsler = false; return }
        Task {
            let ja = await Varsel.beOmTillatelse()
            motor.valg.varsler = ja
            avslaatt = !ja
        }
    }
}
