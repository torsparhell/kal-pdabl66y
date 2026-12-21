import SwiftUI

/// Innstillinger-menyen med ⌘, (gk-regnskap-3-07). Åpner den samme siden som tannhjulet (InnstillingerView) som ark
/// i hovedvinduet, så innstillingene finnes ett sted.
@MainActor final class MacInnstillinger: ObservableObject {
    static let felles = MacInnstillinger()
    @Published var vis = false
}

/// Menyene og hurtigtastene (Tor 2.12.2026: sidemeny og hurtigtaster på Mac).
/// ⌘↩ Registrer/Godkjenn og ⌘→ Hopp over står på knappene selv, i de felles skjermene.
struct MacKommandoer: Commands {
    @ObservedObject var store: Store
    @ObservedObject var superforing: SuperforingModell
    @AppStorage("regnskap-mac-design") private var design = MacDesign.klassisk.rawValue
    /// Oppdateringen til siden som vises (.oppdaterbar i Plattform.swift)
    @FocusedValue(\.oppdaterSiden) private var oppdaterSiden

    var body: some Commands {
        // Ett vindu holder: «Nytt vindu» ville gitt to vinduer som fører i de samme linjene
        CommandGroup(replacing: .newItem) {}

        // Regnskap → Innstillinger (⌘,): samme side som tannhjulet
        CommandGroup(replacing: .appSettings) {
            Button("Innstillinger") { MacInnstillinger.felles.vis = true }
                .keyboardShortcut(",", modifiers: .command)
        }

        CommandMenu("Gå til") {
            Button("Superføring") { store.fane = .superforing }.keyboardShortcut("1", modifiers: .command)
            Button("Regnskap") { store.fane = .fiken }.keyboardShortcut("2", modifiers: .command)
            Button("Innboks") { store.fane = .innboks }.keyboardShortcut("3", modifiers: .command)
            Button("Salg") { store.fane = .salg }.keyboardShortcut("4", modifiers: .command)
            Button("Oppfølging") { store.fane = .oversikt }.keyboardShortcut("5", modifiers: .command)
            Divider()
            // Macen har ikke «dra for å oppdatere» – ⌘R gjør det samme som ↻-knappen på siden som vises
            Button("Oppdater") {
                Task {
                    if let oppdaterSiden {
                        await oppdaterSiden.kjor()
                    } else {
                        await store.last()
                        await superforing.last(samleNye: true)
                    }
                }
            }
            .keyboardShortcut("r", modifiers: .command)
        }

        // Magasin er et alternativt design som testes en uke (Tor 13.12.2026)
        CommandGroup(after: .sidebar) {
            Button(design == MacDesign.magasin.rawValue ? "Bytt til klassisk design" : "Bytt til Magasin") {
                design = design == MacDesign.magasin.rawValue ? MacDesign.klassisk.rawValue : MacDesign.magasin.rawValue
            }
            .keyboardShortcut("m", modifiers: [.command, .shift])
        }
    }
}
