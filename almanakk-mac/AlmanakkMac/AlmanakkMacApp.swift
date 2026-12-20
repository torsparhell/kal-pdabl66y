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
        AlmanakkFelles.start()
        let store = AccountStore()
        let prefs = SettingsStore()
        _accounts = StateObject(wrappedValue: store)
        _settings = StateObject(wrappedValue: prefs)
        _calendar = StateObject(wrappedValue: CalendarStore(accounts: store, settings: prefs))
        _weather = StateObject(wrappedValue: WeatherStore(settings: prefs))
        _ = NotificationManager.shared
        AlmanakkSynk.shared.start(settings: prefs, accounts: store)
    }

    var body: some Scene {
        Window("Almanakk", id: "main") {
            MainView()
                .modifier(Miljø(accounts: accounts, settings: settings, calendar: calendar, weather: weather))
                .frame(minWidth: 860, minHeight: 560)
                // En kalenderfil (.ics) fra Finder, Mail eller sluppet på Dock-ikonet: det vanlige skjemaet, ferdig
                // utfylt. Ingenting lagres før «Legg til»; «Avbryt» forkaster (Tor 12.12.2026, skisse 11).
                .onOpenURL { url in
                    guard url.isFileURL, !accounts.accounts.isEmpty else { return }
                    if let utkast = Kalenderfil.utkast(fra: url) {
                        ui.hurtig = false
                        ui.skjema = utkast
                    } else {
                        calendar.meldFeil(Kalenderfil.feiltekst, tjeneste: "Kalenderfil", sted: "kalenderfil")
                    }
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

/// Menylinja med hurtigtaster
struct AlmanakkCommands: Commands {
    @ObservedObject var ui: MacUI
    @ObservedObject var calendar: CalendarStore

    /// Et skjema eller ark er oppe: hurtigtastene skal ikke bytte det ut (⌘E og ⌘⇧N kastet det Tor holdt på med)
    /// eller åpne «Slette?» mens han skriver (⌘⌫ i et tekstfelt) – feiljakt 13.12.2026
    private var arkApent: Bool { ui.skjema != nil || ui.dupliser != nil || ui.hurtig || ui.slettValgt }

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("Ny hendelse …") { ui.hurtig = true }
                .keyboardShortcut("n")
                .disabled(arkApent)
            Button("Ny hendelse med skjema …") { ui.nyHendelse() }
                .keyboardShortcut("n", modifiers: [.command, .shift])
                .disabled(arkApent)
            // Uten innlogging for synk kan ikke forslaget lagres: vis innloggingen i stedet for et skjema
            // som først feiler på siste steg (feiljakt b04-02). Knappen i sidemenyen er sperret på samme måte.
            Button("Nytt møteforslag …") {
                if AlmanakkSynk.shared.innloggetSom == nil { ui.visSynkInnlogging = true } else { ui.nyttForslag = true }
            }
            .keyboardShortcut("n", modifiers: [.command, .option])
        }
        // Arkiv → Skriv ut … (12.12.2026): visningen du står i (dag, uke eller måned) med tittelen øverst
        CommandGroup(replacing: .printItem) {
            Button("Skriv ut …") { KalenderUtskrift.skrivUt(ui: ui, calendar: calendar) }
                .keyboardShortcut("p")
                .disabled(calendar.googleAccounts.isEmpty)
        }
        CommandGroup(after: .textEditing) {
            Button("Søk") { ui.søkAktiv = true }
                .keyboardShortcut("f")
        }
        CommandMenu("Hendelse") {
            Button("Rediger") {
                if let id = ui.valgtHendelse, let e = calendar.event(id) { ui.skjema = EventDraft.editing(e) }
            }
            .keyboardShortcut("e")
            .disabled(ui.valgtHendelse == nil || arkApent)
            // Samme ark som «Dupliser …» i panelet (DupliserArk via ui.dupliser) – ikke en ny funksjon (12.12.2026)
            Button("Dupliser …") {
                if let id = ui.valgtHendelse, let e = calendar.event(id) { ui.dupliser = e }
            }
            .keyboardShortcut("d")
            .disabled(ui.valgtHendelse == nil || arkApent)
            Button("Slett …") { ui.slettValgt = true }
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
            Divider()
            Button("I dag") { ui.iDag() }
                .keyboardShortcut("t")
            Button("Forrige") { ui.bla(-1) }
                .keyboardShortcut(.leftArrow, modifiers: [.command])
            Button("Neste") { ui.bla(1) }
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

/// Mac har ingen widgets ennå; kalenderkoden kaller denne når data endres.
@MainActor
final class WidgetBridge {
    static let shared = WidgetBridge()
    weak var calendar: CalendarStore?
    var weather: [Date: DayWeather] = [:]
    func scheduleWrite() {}
}

/// Legge til en Google-konto (velkomstskjermen og Innstillinger)
enum GoogleAccounts {
    /// Returnerer en feilmelding, eller nil når det gikk bra (eller ble avbrutt).
    @MainActor
    static func add(accounts: AccountStore, calendar: CalendarStore) async -> String? {
        do {
            let result = try await GoogleAuth.signIn(hint: nil)
            var account = accounts.accounts.first { $0.email.lowercased() == result.email.lowercased() }
                ?? Account(displayName: "", label: result.email, email: result.email, username: result.email,
                           imapHost: "", smtpHost: "", kind: .gmail,
                           colorIndex: accounts.accounts.count)
            account.kind = .gmail
            Keychain.setPassword(result.refreshToken, for: account.id)
            await GoogleAuth.shared.remember(result, for: account.id)
            accounts.upsert(account)
            await calendar.reload(around: Date())
            // Kontoen kan gjøre at sett fra iPhone nå kan oversettes
            await AlmanakkSynk.shared.hentFraServer()
            return nil
        } catch GoogleAuthError.cancelled {
            return nil
        } catch {
            return ErrorText.describe(error)
        }
    }
}
