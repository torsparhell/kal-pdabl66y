import AppKit
import Felles
import SwiftUI
import UserNotifications

/// Gjøreliste for Mac. Deler data- og logikkoden med iPhone-appen (Store, Score, API, Ko),
/// men skjermene er egne Mac-skjermer: tre kolonner som Påminnelser, menyer og hurtigtaster.
@main
struct GjorelisteMacApp: App {
    @StateObject private var store = Store.shared
    @StateObject private var ui = MacUI.shared
    @Environment(\.scenePhase) private var phase

    init() {
        VarselKnapper.registrer()
        Krasjrapport.start(app: "gjoreliste-mac")
        // Feilloggen sender med Tors innlogging, så databasen merker radene som hans (app_feil.fra_eier, 21.12.2026)
        Feillogg.tilgang = { try? await API.shared.token() }
        Store.koblHandle()
        // Spillene eies av appen Spill (felles/Pausespill, 22.12.2026)
        PausespillLager.start()
    }

    var body: some Scene {
        WindowGroup("Gjøreliste", id: "main") {
            Group {
                if store.loggedIn { MacMainView() } else { MacLoginView() }
            }
            .environmentObject(store)
            .environmentObject(ui)
            .gjoreFeilBanner(store)
            .feiring()
            .frame(minWidth: 860, minHeight: 520)
            .task { if store.loggedIn { GjoreLive.shared.start(store); await store.load(); store.sjekkSidenSist() } }
            .onChange(of: phase) { _, p in
                if p == .active, store.loggedIn { GjoreLive.shared.start(store); Task { await store.load(); store.sjekkSidenSist(); await store.merkeVedAapning() } }
                if p != .active { store.skrivCacheNa(); store.merkSidenSistSett() }
            }
            // Live (Tor 13.12.2026): på Macen står forbindelsen åpen også når vinduet ikke er i front,
            // så lista følger med mens du ser på den og skriver på telefonen
            .onChange(of: store.loggedIn) { _, inne in
                if inne { GjoreLive.shared.start(store) } else { GjoreLive.shared.stopp() }
            }
            .onOpenURL { store.handle($0) }
            // ⌘Q: lista og køen skrives til disk før appen lukkes (kontroll 26.12.2026, tekst-1)
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
                store.skrivForAvslutning()
            }
        }
        .defaultSize(width: 1180, height: 760)
        .commands { GjorelisteCommands(store: store, ui: ui) }

        Settings {
            MacSettingsView()
                .environmentObject(store)
                .environmentObject(ui)
        }
    }
}

/// Valg og tilstand for vinduet, delt med menyene (hurtigtastene virker på oppgaven som er valgt).
@MainActor
final class MacUI: ObservableObject {
    static let shared = MacUI()
    /// Lista han sto i sist, huskes – som på iPhone (Tor 13.12.2026: «aldri bytt hvor på en side jeg ser når appen åpner»)
    @Published var liste: MacListe? = UserDefaults.standard.string(forKey: "gjoreliste.liste").flatMap(MacListe.init(lagret:)) ?? .idag {
        didSet { UserDefaults.standard.set(liste?.lagret, forKey: "gjoreliste.liste") }
    }
    @Published var selectedId: String?
    @Published var showNew = false
    @Published var showSort = false
    @Published var search = ""
    /// Økes av «Søk» i menyen (⌘F); hovedvinduet setter da markøren i søkefeltet
    @Published var fokuserSok = 0
}

/// Menyene og hurtigtastene.
struct GjorelisteCommands: Commands {
    @ObservedObject var store: Store
    @ObservedObject var ui: MacUI

    private var valgt: TaskRow? {
        guard let id = ui.selectedId else { return nil }
        return store.tasks.first { $0.id == id && $0.done != true && $0.dropped != true }
    }

    /// Tekstfeltet Tor skriver i nå (tittel, notat, søk), om noe
    static var tekstfelt: NSTextView? { NSApp.keyWindow?.firstResponder as? NSTextView }

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("Ny oppgave") { ui.showNew = true }
                .keyboardShortcut("n")
                .disabled(!store.loggedIn)
            Button("Sorter nye oppgaver") { ui.showSort = true }
                .keyboardShortcut("s", modifiers: [.command, .shift])
                .disabled(!store.loggedIn || store.sorteringsListe().isEmpty)
        }
        CommandGroup(replacing: .undoRedo) {
            // Skriver Tor i et tekstfelt, angrer ⌘Z skrivingen – ellers siste handling på en oppgave
            Button(store.undoItem.map { "Angre: \($0.text)" } ?? "Angre") {
                if let tekst = Self.tekstfelt { tekst.undoManager?.undo() }
                else if let u = store.undoItem { Task { await store.undo(u) } }
            }
            .keyboardShortcut("z")
            Button("Gjør om") { Self.tekstfelt?.undoManager?.redo() }
                .keyboardShortcut("z", modifiers: [.command, .shift])
        }
        CommandMenu("Oppgave") {
            Button("Gjort") { if let t = valgt { Task { await store.complete(t) } } }
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(valgt == nil)
            Button("Ikke nå") { if let t = valgt { Task { await store.ikkeNaa(t) } } }
                .keyboardShortcut("t")
                .disabled(valgt == nil)
            Button("Hent tilbake") { if let t = valgt { Task { await store.bringBack(t) } } }
                .disabled(valgt?.snooze == nil)
            Divider()
            Button(valgt.map { store.prioritet($0) == .hevet } == true ? "Normal prioritet" : "Hev prioriteten") {
                if let t = valgt { Task { await store.hev(t) } }
            }
            .keyboardShortcut(.upArrow, modifiers: [.command, .option])
            .disabled(valgt == nil)
            Button(valgt.map { store.prioritet($0) == .dempet } == true ? "Normal prioritet" : "Demp prioriteten") {
                if let t = valgt { Task { await store.demp(t) } }
            }
            .keyboardShortcut(.downArrow, modifiers: [.command, .option])
            .disabled(valgt == nil)
            // «Viktig for meg» er slått sammen med Prioritet (21.12.2026) og er tatt ut av menyen (gk-gjoreliste-2-13)
            Divider()
            Button("Stryk") {
                // ⌘⌫ i et tekstfelt sletter linja som vanlig – stryker ikke oppgaven
                if let tekst = Self.tekstfelt { tekst.deleteToBeginningOfLine(nil) }
                else if let t = valgt { Task { await store.drop(t) } }
            }
                .keyboardShortcut(.delete, modifiers: .command)
                .disabled(valgt == nil)
        }
        CommandMenu("Husarbeid") {
            ForEach(Chains.groups, id: \.id) { g in
                Menu(g.name) {
                    ForEach(Chains.chains(in: g.id), id: \.id) { c in
                        let run = store.displayRun(c)
                        ForEach(c.steps, id: \.id) { s in
                            Button("\(s.title)  +\(store.stepPoints(s))") { Task { await store.logStep(s.id) } }
                                .help(store.stepKind(s.id, run: run) != nil ? "Gjort – klikk igjen for en ny runde" : "")
                        }
                        Divider()
                    }
                }
            }
        }
        CommandGroup(after: .sidebar) {
            Button("Oppdater") { Task { await store.load() } }
                .keyboardShortcut("r")
            Button("Søk i oppgavene") { ui.fokuserSok += 1 }
                .keyboardShortcut("f")
                .disabled(!store.loggedIn)
            Divider()
            ForEach(Array(MacListe.faste.enumerated()), id: \.offset) { i, l in
                Button(l.title) { ui.liste = l }
                    .keyboardShortcut(KeyEquivalent(Character("\(i + 1)")), modifiers: .command)
            }
        }
    }
}

/// Varsler med «Gjort» og «Ikke nå» rett i varselet, som på iPhone.
final class VarselKnapper: NSObject, UNUserNotificationCenterDelegate {
    static let oppgave = "oppgave"
    static let delegat = VarselKnapper()

    static func registrer() {
        let gjort = UNNotificationAction(identifier: "gjort", title: "Gjort", options: [])
        let imorgen = UNNotificationAction(identifier: "imorgen", title: "Ikke nå", options: [])
        let kategori = UNNotificationCategory(identifier: oppgave, actions: [gjort, imorgen], intentIdentifiers: [])
        let senter = UNUserNotificationCenter.current()
        senter.setNotificationCategories([kategori])
        senter.delegate = delegat
    }

    /// Ferdig-svar i stedet for `async`: async-utgaven svarer systemet fra en bakgrunnstråd, og det kan stoppe appen
    /// (krasjet i Gjøreliste 21.12.2026). Svaret gis alltid på hovedtråden, som på iPhone.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                            withCompletionHandler completionHandler: @escaping () -> Void) {
        let id = response.notification.request.identifier
        let handling = response.actionIdentifier
        Task { @MainActor in
            await Self.utfor(id: id, handling: handling)
            completionHandler()
        }
    }

    /// Venter til endringen er lagt i køen og forsøkt sendt før svaret går tilbake, som på iPhone (feiljakt 2026-12-12-gk-gjore-12).
    @MainActor static func utfor(id: String, handling: String) async {
        let store = Store.shared
        // Startet av varselet mens appen var lukket: lista er ikke lastet ennå. Vent på den, ellers forsvinner
        // «Gjort» og «Ikke nå» (feiljakt 20.12.2026).
        if !store.tasks.contains(where: { $0.id == id }), store.loggedIn { await store.load() }
        guard let t = store.tasks.first(where: { $0.id == id }) else {
            // Oppgaven finnes ikke lenger (slettet, gjort et annet sted): si fra i stedet for å ikke gjøre noe (gk-gjoreliste-2-19)
            if handling == "gjort" || handling == "imorgen" {
                store.visFeil("Fant ikke oppgaven fra varselet. Den kan være gjort eller strøket et annet sted.", kode: "Gjøreliste · varsel")
            }
            return
        }
        switch handling {
        case "gjort": await store.complete(t)
        case "imorgen": await store.ikkeNaa(t)
        default: MacUI.shared.selectedId = id; return
        }
        await store.ventPaKo()
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}

/// På Mac synkes ikke Påminnelser – det gjør iPhone-appen, så lista ikke får doble oppgaver.
final class RemindersSync {
    static let shared = RemindersSync()
    func run(store: Store) async {}
}
