import SwiftUI

/// Almanakk for Mac (Tor 2.12.2026). Deler kalender-, konto-, vær- og synkkoden med iPhone-appen
/// (`almanakk-ios/Almanakk/Models` og `Services`), mens skjermene er egne Mac-skjermer.
@main
struct AlmanakkMacApp: App {
    @StateObject private var accounts: AccountStore
    @StateObject private var settings: SettingsStore
    @StateObject private var calendar: CalendarStore
    @StateObject private var weather: WeatherStore
    @StateObject private var ui = MacUI.shared

    init() {
        if Skjermtest.på { Skjermtestdata.start() } else { AlmanakkFelles.start() }
        let store = AccountStore()
        let prefs = SettingsStore()
        _accounts = StateObject(wrappedValue: store)
        _settings = StateObject(wrappedValue: prefs)
        let kal = CalendarStore(accounts: store, settings: prefs)
        let vaer = WeatherStore(settings: prefs)
        if Skjermtest.på {
            if Skjermtest.navn.hasPrefix("innstillinger") { prefs.eventAlerts = true }
            Skjermtestdata.fyll(store, prefs, kal, vaer)
        }
        _calendar = StateObject(wrappedValue: kal)
        _weather = StateObject(wrappedValue: vaer)
        if !Skjermtest.på {
            _ = NotificationManager.shared
            AlmanakkSynk.shared.start(settings: prefs, accounts: store)
        }
    }

    /// Kalenderfil åpnet før innlogging
    @State private var ventendeFil: URL?

    private func åpneKalenderfil(_ url: URL) {
        if let utkast = Kalenderfil.utkast(fra: url) {
            ui.hurtig = false
            ui.skjema = utkast
        } else {
            calendar.meldFeil(Kalenderfil.feiltekst, tjeneste: "Kalenderfil", sted: "kalenderfil")
        }
    }

    /// Klikk i widgeten (22.12.2026), som på iPhone: «+» er skjemaet for i dag, en hendelse vises i panelet
    private func åpne(_ lenke: Kalenderlenke) {
        guard !accounts.accounts.isEmpty else { return }
        if case .ny = lenke {
            if !ui.arkÅpent { ui.nyHendelse(Date()) }   // et skjema han holder på med, byttes ikke ut
            return
        }
        ui.søk = ""; ui.søkAktiv = false
        if case .hendelse(let id, let dato) = lenke {
            ui.visPanel = true
            ui.valgtHendelse = id   // vises i panelet så snart hendelsen er hentet
            ui.gaaTil(dato ?? Date())
        } else {
            ui.valgtHendelse = nil
            ui.iDag()
        }
    }

    var body: some Scene {
        Window("Almanakk", id: "main") {
            Group {
                if Skjermtest.navn == "menyer" { SkjermtestMenyer() }
                else if Skjermtest.navn.hasPrefix("innstillinger") { MacSettingsView() }
                else if Skjermtest.navn.hasPrefix("panel-") { PanelProve() }
                else { MainView() }
            }
                .modifier(Miljø(accounts: accounts, settings: settings, calendar: calendar, weather: weather))
                .frame(minWidth: Skjermtest.på ? 1280 : 860, minHeight: Skjermtest.på ? 800 : 560)
                .task {
                    guard Skjermtest.på else { return }
                    Skjermtestdata.vis(ui, calendar)
                    SkjermProve.tegn(etter: 5)
                }
                // En kalenderfil (.ics) fra Finder, Mail eller sluppet på Dock-ikonet: det vanlige skjemaet, ferdig
                // utfylt. Ingenting lagres før «Legg til»; «Avbryt» forkaster (Tor 12.12.2026, skisse 11).
                .onOpenURL { url in
                    // «Almanakk» på et datoforslag i Gjøreliste (Tor 22.12.2026), som på iPhone
                    if let f = Gjoremalsforslag(url) {
                        ui.søk = ""; ui.søkAktiv = false
                        ui.valgtForslag = nil; ui.valgtHendelse = nil
                        ui.hurtig = false
                        ui.visPanel = true
                        ui.gaaTil(f.dag)
                        calendar.forslag = f
                        return
                    }
                    if let lenke = Kalenderlenke(url) { åpne(lenke); return }
                    guard url.isFileURL else { return }
                    // Uten konto skjedde ingenting: nå åpnes fila når kontoen er lagt til (gjennomgang 21.12.2026)
                    if accounts.accounts.isEmpty { ventendeFil = url; return }
                    åpneKalenderfil(url)
                }
                .onChange(of: accounts.accounts.isEmpty) { _, tom in
                    if !tom, let fil = ventendeFil { ventendeFil = nil; åpneKalenderfil(fil) }
                }
        }
        .defaultSize(width: 1280, height: 820)
        .commands { AlmanakkCommands(ui: ui, calendar: calendar) }

        Settings {
            MacSettingsView()
                .modifier(Miljø(accounts: accounts, settings: settings, calendar: calendar, weather: weather))
        }

        // Kalender i menylinjen, som Fantastical sitt minivindu
        MenuBarExtra {
            MenuBarView()
                .modifier(Miljø(accounts: accounts, settings: settings, calendar: calendar, weather: weather))
        } label: {
            Image(systemName: "calendar")
        }
        .menuBarExtraStyle(.window)
    }
}

/// Felles miljø for alle vinduene
struct Miljø: ViewModifier {
    let accounts: AccountStore
    let settings: SettingsStore
    let calendar: CalendarStore
    let weather: WeatherStore

    func body(content: Content) -> some View {
        content
            .environmentObject(accounts)
            .environmentObject(settings)
            .environmentObject(calendar)
            .environmentObject(weather)
            .tint(Theme.accent)
            .preferredColorScheme(settings.appearance == "light" ? .light : settings.appearance == "dark" ? .dark : nil)
    }
}

// Visning, Flytting og MacUI ligger i felles/KalenderSkjermerMac/MacKalenderUI.swift (3.12.2026)

extension MacUI {
    /// Et skjema, et ark eller slettevalget er oppe
    var arkÅpent: Bool { skjema != nil || dupliser != nil || hurtig || slettValgt }
}

/// Menylinja med hurtigtaster
struct AlmanakkCommands: Commands {
    @ObservedObject var ui: MacUI
    @ObservedObject var calendar: CalendarStore

    /// Står markøren i et tekstfelt (søket, notater, sted), er ⌘⌫ og ⌘←/⌘→ redigering av teksten – ikke «slett den
    /// valgte hendelsen» og «bla i kalenderen» (kontroll 22.12.2026, som i Brev)
    private func iTekstfelt(_ gjor: (NSTextView) -> Void) -> Bool {
        guard let tekst = NSApp.keyWindow?.firstResponder as? NSTextView, tekst.isEditable else { return false }
        gjor(tekst)
        return true
    }

    /// Et skjema eller ark er oppe: hurtigtastene skal ikke bytte det ut (⌘E og ⌘⇧N kastet det Tor holdt på med)
    /// eller åpne «Slette?» mens han skriver (⌘⌫ i et tekstfelt) – feiljakt 13.12.2026
    private var arkApent: Bool { ui.arkÅpent }

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("Ny hendelse") { ui.hurtig = true }
                .keyboardShortcut("n")
                .disabled(arkApent)
            Button("Ny hendelse med skjema") { ui.nyHendelse() }
                .keyboardShortcut("n", modifiers: [.command, .shift])
                .disabled(arkApent)
            // Uten innlogging for synk kan ikke forslaget lagres: vis innloggingen i stedet for et skjema
            // som først feiler på siste steg (feiljakt b04-02). Knappen i sidemenyen er sperret på samme måte.
            Button("Ny spørreundersøkelse") {
                if AlmanakkSynk.shared.innloggetSom == nil { ui.visSynkInnlogging = true } else { ui.nyttForslag = true }
            }
            .keyboardShortcut("n", modifiers: [.command, .option])
        }
        // Arkiv → Skriv ut … (12.12.2026): visningen du står i (dag, uke eller måned) med tittelen øverst
        CommandGroup(replacing: .printItem) {
            Button("Skriv ut") { KalenderUtskrift.skrivUt(ui: ui, calendar: calendar) }
                .keyboardShortcut("p")
                .disabled(calendar.googleAccounts.isEmpty)
        }
        CommandGroup(after: .textEditing) {
            Button("Søk") { ui.søkAktiv = true }
                .keyboardShortcut("f")
        }
        CommandMenu("Hendelse") {
            Button("Rediger") {
                if let id = ui.valgtHendelse, let e = calendar.event(id) { ui.rediger(e, calendar: calendar) }
            }
            .keyboardShortcut("e")
            .disabled(ui.valgtHendelse == nil || arkApent)
            // Samme ark som «Dupliser …» i panelet (DupliserArk via ui.dupliser) – ikke en ny funksjon (12.12.2026)
            Button("Dupliser") {
                // Ikke for en kollegas jobbkalender, som i panelet (25.12.2026)
                if let id = ui.valgtHendelse, let e = calendar.event(id), !calendar.erAndresJobbkalender(e.calendarKey) { ui.dupliser = e }
            }
            .keyboardShortcut("d")
            .disabled(ui.valgtHendelse == nil || arkApent)
            Button("Slett") {
                if iTekstfelt({ $0.deleteToBeginningOfLine(nil) }) { return }
                if let id = ui.valgtHendelse, let e = calendar.event(id), calendar.kanEndres(e) { ui.slettValgt = true }
            }
                .keyboardShortcut(.delete, modifiers: [.command])
                .disabled(ui.valgtHendelse == nil || arkApent)
        }
        CommandGroup(before: .sidebar) {
            Button("Dag") { ui.visning = .dag }
                .keyboardShortcut("1")
            Button("Uke") { ui.visning = .uke }
                .keyboardShortcut("2")
            Button("Måned") { ui.visning = .maaned }
                .keyboardShortcut("3")
            Button("Liste") { ui.visning = .liste }
                .keyboardShortcut("4")
            Divider()
            Button("I dag") { ui.iDag() }
                .keyboardShortcut("t")
            Button("Forrige") {
                if iTekstfelt({ $0.moveToBeginningOfLine(nil) }) { return }
                ui.bla(-1)
            }
                .keyboardShortcut(.leftArrow, modifiers: [.command])
            Button("Neste") {
                if iTekstfelt({ $0.moveToEndOfLine(nil) }) { return }
                ui.bla(1)
            }
                .keyboardShortcut(.rightArrow, modifiers: [.command])
            Divider()
            Button("Vis/skjul hendelsespanelet") { ui.visPanel.toggle() }
                .keyboardShortcut("i", modifiers: [.command, .option])
            Button("Oppdater") {
                Task {
                    await calendar.reload(around: ui.dato)
                    await AlmanakkSynk.shared.synk()
                }
            }
            .keyboardShortcut("r")
            Divider()
        }
    }
}

import AppKit

@MainActor
enum SkjermProve {
    static func tegn(etter sekunder: Double = 3) {
        fputs("skjerm: tegn kalt\n", stderr)
        NSApp.setActivationPolicy(.accessory)
        for v in NSApp.windows { v.setFrameOrigin(NSPoint(x: -20000, y: -20000)) }
        DispatchQueue.main.asyncAfter(deadline: .now() + sekunder) {
            let ut = ProcessInfo.processInfo.environment["SKJERM_UT"] ?? NSTemporaryDirectory() + "skjerm"
            var nr = 0
            fputs("skjerm: vinduer \(NSApp.windows.map { "\(type(of: $0)) synlig=\($0.isVisible)" }) ut=\(ut)\n", stderr)
            for v in NSApp.windows where v.isVisible {
                guard let flate = v.contentView?.superview ?? v.contentView,
                      let bilde = flate.bitmapImageRepForCachingDisplay(in: flate.bounds) else { continue }
                flate.cacheDisplay(in: flate.bounds, to: bilde)
                // Sandkassen slipper ikke appen til arbeidsmappa: bildet går ut på stdout
                if let png = bilde.representation(using: .png, properties: [:]) { print("PNG " + png.base64EncodedString()) }
                nr += 1
            }
            // Ett bilde til rullet helt ned, der vinduet har noe å rulle
            var rullet: [NSWindow] = []
            func rull(_ x: NSView, _ v: NSWindow) {
                if let r = x as? NSScrollView, let d = r.documentView, d.bounds.height > r.contentSize.height + 4 {
                    r.contentView.scroll(to: NSPoint(x: 0, y: d.isFlipped ? d.bounds.height - r.contentSize.height : 0))
                    r.reflectScrolledClipView(r.contentView)
                    if !rullet.contains(v) { rullet.append(v) }
                }
                x.subviews.forEach { rull($0, v) }
            }
            for v in NSApp.windows where v.isVisible { if let c = v.contentView { rull(c, v) } }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                for v in rullet {
                    guard let flate = v.contentView?.superview ?? v.contentView,
                          let bilde = flate.bitmapImageRepForCachingDisplay(in: flate.bounds) else { continue }
                    flate.cacheDisplay(in: flate.bounds, to: bilde)
                    if let png = bilde.representation(using: .png, properties: [:]) { print("PNG " + png.base64EncodedString()) }
                }
                fflush(stdout)
                exit(0)
            }
        }
    }
}

/// Panelet til høyre alene: i hovedvinduet tegnes ikke inspektøren med i bildet
struct PanelProve: View {
    @ObservedObject var ui = MacUI.shared
    var body: some View {
        if let id = ui.valgtHendelse { MacEventDetail(eventID: id).frame(width: 340) }
    }
}
