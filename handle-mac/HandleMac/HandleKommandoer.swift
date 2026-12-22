import AppKit
import SwiftUI

/// Menyene og hurtigtastene (skissen 22.12.2026).
struct HandleKommandoer: Commands {
    @ObservedObject var lager: HandleLager
    @ObservedObject var vindu: HandleMacTilstand

    /// Første gang, før han har logget inn: bare innloggingen vises, så menyene har ingenting å virke på.
    private var av: Bool { vindu.arkErOppe || lager.maaLoggeInnForst }

    /// Tekstfeltet han skriver i nå, om noe
    private static var tekstfelt: NSTextView? { NSApp.keyWindow?.firstResponder as? NSTextView }

    var body: some Commands {
        CommandGroup(replacing: .appSettings) {
            Button("Innstillinger") { vindu.visInnstillinger = true }
                .keyboardShortcut(",")
                .disabled(av)
        }
        CommandGroup(replacing: .newItem) {
            Button("Ny vare") { vindu.fokuserFelt += 1 }
                .keyboardShortcut("n")
                .disabled(av)
        }
        CommandGroup(replacing: .undoRedo) {
            // Står det tekst i feltet han skriver i, angrer ⌘Z skrivingen. Ellers den siste handlingen på en vare.
            Button(lager.angre.map { "Angre «\($0.vare.tekst)»" } ?? "Angre") {
                if let felt = Self.tekstfelt, !felt.string.isEmpty || lager.angre == nil { felt.undoManager?.undo() }
                else { lager.angreSiste() }
            }
            .keyboardShortcut("z")
            Button("Gjør om") { Self.tekstfelt?.undoManager?.redo() }
                .keyboardShortcut("z", modifiers: [.command, .shift])
        }
        CommandMenu("Vare") {
            Button("Handlet") { vindu.utfor { lager.kryssAv($0) } }
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(av || vindu.valgtVare == nil)
            Button("Slett") {
                // ⌘⌫ i et tekstfelt sletter det han har skrevet, som ellers på Mac – ikke varen
                if let felt = Self.tekstfelt { felt.deleteToBeginningOfLine(nil) }
                else { vindu.utfor { lager.slett($0) } }
            }
            .keyboardShortcut(.delete, modifiers: .command)
            .disabled(av || vindu.valgtVare == nil)
        }
        CommandGroup(before: .toolbar) {
            Button("Vis Handlet") { vindu.visHandlet = true }
                .keyboardShortcut("h", modifiers: [.command, .shift])
                .disabled(av || vindu.bred)   // i det brede vinduet står Handlet framme
            Button("Oppdater") { Task { await lager.last(alt: true) } }
                .keyboardShortcut("r")
                .disabled(lager.utlogget)
            Divider()
        }
    }
}

extension HandleLager {
    /// Aldri hentet noe og ikke logget inn: hele vinduet er innloggingen. Er lista hentet før, blir den stående.
    var maaLoggeInnForst: Bool { utlogget && !lastet && varer.isEmpty && ko.isEmpty }
}
