import AppIntents

/// «Legg til i Handle» til Siri og Snarveier (Tor 31.12.2026). Flere varer i én setning deles av Haiku.
struct LeggTilIHandle: AppIntent {
    static let title: LocalizedStringResource = "Legg til i Handle"
    static let description = IntentDescription("Legger en eller flere varer på handlelista.")
    static let openAppWhenRun = false

    @Parameter(title: "Varer", requestValueDialog: "Hva skal på lista?")
    var tekst: String

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let lager = HandleLager.felles
        let svar: String
        switch lager.leggTil(tekst) {
        case .ny: svar = "Lagt til \(tekst)"
        case .fantes: svar = "\(tekst) står på lista fra før"
        case .tom: svar = "Ingenting ble lagt til"
        }
        await lager.sendVentende()
        await lager.sorter()
        return .result(dialog: IntentDialog(stringLiteral: svar))
    }
}

struct HandleSnarveier: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: LeggTilIHandle(),
                    phrases: ["Legg til i \(.applicationName)", "Ny vare i \(.applicationName)", "Skriv på \(.applicationName)"],
                    shortTitle: "Legg til", systemImageName: "cart.badge.plus")
    }
}
