import Felles
import SwiftUI
import AppKit

@main
struct HjemMacApp: App {
    @StateObject private var store = Store.shared
    @StateObject private var data = MacData.shared
    @StateObject private var varsler = Varsler.shared
    @StateObject private var synk = Synk.shared
    @AppStorage("menylinje") private var menylinje = true

    init() {
        Krasjrapport.start(app: "hjem")
        // Feilloggen sender med Tors innlogging, så databasen merker radene som hans (app_feil.fra_eier, 21.12.2026)
        Feillogg.tilgang = { try? await API.shared.token() }
        Store.koblHandle()
        Synk.shared.start()
    }

    var body: some Scene {
        Window("Hjem", id: "hoved") {
            HovedVindu()
                .environmentObject(store)
                .environmentObject(data)
                .environmentObject(synk)
                .frame(minWidth: 820, minHeight: 560)
                .feiring()   // grønn helskjerm når noen trykker på en knapp hjemme (Tor 21.12.2026)
        }
        .defaultSize(width: 1180, height: 780)
        .commands { HjemKommandoer(store: store, synk: synk) }

        Settings {
            InnstillingerVindu()
                .environmentObject(store)
                .environmentObject(data)
                .environmentObject(varsler)
        }

        MenuBarExtra("Hjem", systemImage: "house.fill", isInserted: $menylinje) {
            Menylinje()
                .environmentObject(store)
                .environmentObject(data)
                .environmentObject(synk)
        }
        .menuBarExtraStyle(.window)
    }
}

/// Henter alt hvert 20. sekund så lenge appen kjører (også uten vindu, fra menylinjen).
@MainActor
final class Synk: ObservableObject {
    static let shared = Synk()
    @Published var henter = false
    @Published var visNyBeskjed = false
    @Published var valgt: Seksjon? = .oversikt
    private var startet = false

    func start() {
        guard !startet else { return }
        startet = true
        // Bilen: Macen melder seg inn selv ved start, når innmeldingen er åpen på serveren
        Task { await Bilnøkkel.shared.meldInn() }
        Varsler.shared.start()
        WifiVakt.shared.start()
        FeiringLive.shared.start(token: { try? await API.shared.token() }, endret: { await MacData.shared.lastOppgaver() })
        Task {
            while !Task.isCancelled {
                await oppdater()
                // Hvert 20. sekund bare mens Tor har Hjem framme; ellers hvert minutt som iPhone. Før gikk alt hvert
                // 20. sekund hele døgnet, også bare med menylinja (ytelsesgjennomgang 22.12.2026, yt-hjem-2).
                try? await Task.sleep(for: .seconds(NSApp.isActive ? 20 : 60))
            }
        }
        NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in
            Task { @MainActor in await Synk.shared.oppdater() }
        }
        // Avsluttes appen mens angre-boblen står, legges slettingen i køen på disk først (feiljakt gj-b22-01).
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { _ in
            // En avkryssing i angre-vinduet er alt husket på disk og sendes ved neste start (fl-hjem-01)
            MainActor.assumeIsolated { _ = Store.shared.leggSlettingIKo() }
        }
    }

    /// `vis`: Tor trykket selv på Oppdater – bare da vises «Oppdaterer …». Bakgrunnsrundene blinket teksten i
    /// sidepanelet hvert 20. sekund og tegnet alt som følger Synk på nytt (yt-hjem-2).
    private var opptatt = false
    func oppdater(vis: Bool = false) async {
        guard !opptatt, Store.shared.innlogget else { return }
        opptatt = true
        if vis { henter = true }
        defer { opptatt = false; if henter { henter = false } }
        await Store.shared.last()
        Varsler.shared.sjekk(Store.shared)
        // Sparing, julegaver, Home Assistant og kalender bare når et vindu faktisk vises (gk-hjem-07: før hvert
        // 20. sekund døgnet rundt, også bare med menylinja). Julegavearket og sparingen høyst hvert 5. minutt.
        let synlig = NSApp.windows.contains { $0.isVisible && !$0.isMiniaturized && $0.occlusionState.contains(.visible) && $0.canBecomeMain }
        if synlig { await MacData.shared.lastAlt(trykk: vis) } else { await MacData.shared.lastOppgaver() }
    }
}

struct HjemKommandoer: Commands {
    @ObservedObject var store: Store
    @ObservedObject var synk: Synk

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("Ny beskjed") { synk.visNyBeskjed = true }
                .keyboardShortcut("n", modifiers: [.command, .shift])
        }
        CommandGroup(after: .undoRedo) {
            Button("Angre sletting") { store.angreSletting() }
                .keyboardShortcut("z", modifiers: [.command, .option])
                .disabled(store.angreRad == nil)
        }
        CommandMenu("Vis") {
            ForEach(Array(Seksjon.allCases.enumerated()), id: \.element) { i, s in
                if i < 9 {
                    Button(s.navn) { synk.valgt = s }
                        .keyboardShortcut(KeyEquivalent(Character("\(i + 1)")), modifiers: .command)
                } else {
                    Button(s.navn) { synk.valgt = s }
                }
            }
            Divider()
            Button("Oppdater") { Task { await synk.oppdater(vis: true) } }
                .keyboardShortcut("r")
        }
    }
}
