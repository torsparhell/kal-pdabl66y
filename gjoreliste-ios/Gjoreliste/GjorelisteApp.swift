import Felles
import SwiftUI
import EventKit
import AppIntents
import UserNotifications

@main
struct GjorelisteApp: App {
    @StateObject private var store = Store.shared
    @UIApplicationDelegateAdaptor(GjorelisteAppDelegate.self) private var appDelegate

    init() { VarselKnapper.registrer(); Krasjrapport.start(app: "gjoreliste"); Feillogg.tilgang = { try? await API.shared.token() }; Klokke.shared.start(); Store.koblHandle(); PausespillLager.start() }
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            Group {
                if store.loggedIn { MainView() } else { LoginView() }
            }
            .environmentObject(store)
            .gjoreFeilBanner(store)
            .feiring()
            .task { if store.loggedIn { GjoreLive.shared.start(store); await store.load(); store.sjekkSidenSist(); await PushVarsler.shared.oppdater(); await Ring.shared.oppdater() } }
            .onChange(of: phase) { _, p in
                if p == .active, store.loggedIn { GjoreLive.shared.start(store); Task { await store.load(); store.sjekkSidenSist(); await store.merkeVedAapning(); await Ring.shared.oppdater() } }
                if p == .background { store.skrivCacheNa(); GjoreLive.shared.stopp(); store.oppdaterMerke(); store.merkSidenSistSett(); GjorelisteAppDelegate.planleggBakgrunn() }
            }
            // Live (Tor 13.12.2026): koble til når du logger inn, steng når du logger ut
            .onChange(of: store.loggedIn) { _, inne in
                if inne { GjoreLive.shared.start(store); Task { await PushVarsler.shared.oppdater() } } else { GjoreLive.shared.stopp() }
            }
            .onOpenURL { url in
                // Smartflisa i Hjemme sender id-en bak spørsmålstegnet: gjoreliste://task?id=<id> (Tor 29.12.2026)
                if url.scheme == "gjoreliste", url.host == "task", url.pathComponents.count < 2,
                   let id = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "id" })?.value, !id.isEmpty {
                    store.openTaskId = id
                } else { store.handle(url) }
            }
            .onReceive(NotificationCenter.default.publisher(for: .EKEventStoreChanged)) { _ in
                store.scheduleSync()
            }
        }
    }
}

// MARK: - Siri og Snarveier (design-review 30.11.2026)

/// «Legg til i Gjøreliste»: ny oppgave uten å åpne appen. Lagres i den lokale køen og sendes når det er nett.
struct AddTaskIntent: AppIntent {
    static var title: LocalizedStringResource = "Legg til i Gjøreliste"
    static var description = IntentDescription("Legger til en ny oppgave i gjørelista.")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Oppgave", requestValueDialog: "Hva vil du legge til?")
    var text: String

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return .result(dialog: "Jeg fikk ikke med meg noe å legge til.") }
        await Store.shared.add(t, undo: false)
        // Sendt før Siri er ferdig, ikke først neste gang appen åpnes (feiljakt 2026-12-12-gk-gjore-12)
        await Store.shared.ventPaKo()
        return .result(dialog: "La til «\(t)».")
    }
}

/// «Hvor mange poeng har jeg?»: dagens poeng og hvor langt det er til dagsmålet.
struct PointsTodayIntent: AppIntent {
    static var title: LocalizedStringResource = "Poeng i dag"
    static var description = IntentDescription("Forteller hvor mange poeng du har i dag.")
    static var openAppWhenRun: Bool = false

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let s = Store.shared
        let st = s.todayStats()
        let rest = s.goal - st.p
        let tekst = rest > 0
            ? "Du har \(st.p) poeng og \(st.n) gjort i dag. \(rest) igjen til dagsmålet."
            : "Du har \(st.p) poeng i dag. Dagsmålet er nådd – alt nå er bonus!"
        return .result(dialog: IntentDialog(stringLiteral: tekst))
    }
}

struct GjorelisteShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: AddTaskIntent(),
                    phrases: ["Legg til i \(.applicationName)", "Ny oppgave i \(.applicationName)"],
                    shortTitle: "Ny oppgave", systemImageName: "plus.circle")
        AppShortcut(intent: PointsTodayIntent(),
                    phrases: ["Hvor mange poeng har jeg i \(.applicationName)", "Poeng i \(.applicationName)"],
                    shortTitle: "Poeng i dag", systemImageName: "star.circle")
    }
}

// MARK: - Knapper i varslene: «Gjort» og «Ikke nå» (design-review 30.11.2026; «Ikke nå» 12.12.2026)

@MainActor
final class VarselKnapper: NSObject, UNUserNotificationCenterDelegate {
    static let oppgave = "oppgave"
    static let delegat = VarselKnapper()

    static func registrer() {
        let gjort = UNNotificationAction(identifier: "gjort", title: "Gjort", options: [],
                                         icon: UNNotificationActionIcon(systemImageName: "checkmark.circle"))
        let imorgen = UNNotificationAction(identifier: "imorgen", title: "Ikke nå", options: [],
                                           icon: UNNotificationActionIcon(systemImageName: "tray.and.arrow.down"))
        let kategori = UNNotificationCategory(identifier: oppgave, actions: [gjort, imorgen], intentIdentifiers: [])
        let senter = UNUserNotificationCenter.current()
        senter.setNotificationCategories([kategori])
        senter.delegate = delegat
    }

    /// Med ferdig-svar i stedet for `async`: async-utgaven svarte iOS fra en bakgrunnstråd, og UIKit stopper da appen
    /// (krasj 21.12.2026 kl. 17:25 i 1.6.4, krasj-gjoreliste-ios). Svaret gis nå alltid på hovedtråden.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                            withCompletionHandler completionHandler: @escaping () -> Void) {
        let id = response.notification.request.identifier
        let handling = response.actionIdentifier
        // Push fra serveren (Tor 20.12.2026): gjøremålet står i task_id, varselet i varsel_id (gjoreliste_varsler).
        let innhold = response.notification.request.content
        let info = innhold.userInfo
        let taskId = info["task_id"] as? String
        let varselId = (info["varsel_id"] as? NSNumber)?.intValue
        let varsel = Varseltrykk(varselId: varselId, tittel: innhold.title, tekst: innhold.body, dato: response.notification.date)
        Task { @MainActor in
            await Self.utfor(id: taskId ?? id, handling: handling, varsel: varsel)
            completionHandler()
        }
    }

    /// Det som trengs for å vise et varsel uten gjøremål som infopunkt.
    struct Varseltrykk: Sendable { var varselId: Int?; var tittel: String; var tekst: String; var dato: Date }

    /// Venter til endringen er lagt i køen og forsøkt sendt før iOS får svaret, så appen ikke legges i dvale
    /// med «Gjort» eller «Ikke nå» usendt til neste gang den åpnes (feiljakt 2026-12-12-gk-gjore-12).
    @MainActor static func utfor(id: String, handling: String, varsel: Varseltrykk? = nil) async {
        let store = Store.shared
        // Startet av varselet mens appen var lukket: lista er ikke lastet ennå. Vent på den, ellers forsvinner
        // «Gjort» og «Ikke nå» (feiljakt 20.12.2026).
        // «Neste steg i kjeden» er et lokalt varsel: er lista lastet og oppgaven borte, er steget alt tatt – da trengs
        // ingen full henting for å finne det ut (fe-gjoreliste-04).
        let lokaltKjedevarsel = id.hasPrefix("kjede-") && !store.tasks.isEmpty
        if !store.tasks.contains(where: { $0.id == id }), store.loggedIn, !lokaltKjedevarsel { await store.load() }
        guard let t = store.tasks.first(where: { $0.id == id }) else {
            // «Gjort» eller «Ikke nå» på en oppgave som ikke finnes lenger: si fra i banneret, som på Mac (fe-gjoreliste-16)
            if handling == "gjort" || handling == "imorgen", store.loggedIn {
                store.visFeil("Fant ikke oppgaven fra varselet. Den kan være gjort eller strøket et annet sted.", kode: "Gjøreliste · varsel")
            }
            // Ikke et gjøremål (kreditt-vakta, morgenhilsenen m.fl.): vis varselet som infopunkt med hele teksten,
            // i stedet for bare å åpne lista (Tor 20.12.2026).
            if handling == UNNotificationDefaultActionIdentifier, let v = varsel, store.loggedIn {
                await VarselVisning.shared.apne(id: v.varselId, tittel: v.tittel, tekst: v.tekst, dato: v.dato)
            }
            return
        }
        switch handling {
        case "gjort": await store.complete(t)
        case "imorgen": await store.ikkeNaa(t)
        // Trykk på selve varselet åpner oppgaven, som på Mac (funksjonsgjennomgang 12.12.2026)
        default: store.openTaskId = id; return
        }
        await store.ventPaKo()
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}
