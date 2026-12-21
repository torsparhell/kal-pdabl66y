import SwiftUI
import AppKit

/// Menylinjen med hurtigtaster, som i Apple Mail
struct BrevCommands: Commands {
    @ObservedObject var mail: MailStore
    @ObservedObject var state: MacState
    @ObservedObject var settings: SettingsStore
    @Environment(\.openWindow) private var openWindow
    /// Skrivevinduet eller nettleseren er i fokus: da skal ikke ⌘⌫ og ⌘R virke på e-posten som er markert
    /// i hovedvinduet (feiljakt b12-02, 12.12.2026)
    @FocusedValue(\.brevAnnetVindu) private var annetVindu: Bool?
    /// Klassisk eller Magasin i hovedvinduet (Tor 13.12.2026)
    @AppStorage(BrevDesign.nokkel) private var design = BrevDesign.klassisk.rawValue

    private var selected: [MailItem] {
        guard annetVindu != true else { return [] }
        return state.selection.compactMap { mail.item($0) }
    }

    private var single: MailItem? { selected.count == 1 ? selected.first : nil }

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("Ny e-post") {
                openWindow(id: "compose", value: state.newCompose(.new(accountID: mail.defaultAccountID)))
            }
            .keyboardShortcut("n")
        }

        // Rediger → Angre (⌘Z) angrer også arkiver og slett, som «Angre» i boblen (Tor 13.12.2026, skisse gj-27).
        // Står markøren i et tekstfelt med noe å angre, angres teksten som før.
        CommandGroup(replacing: .undoRedo) {
            Button("Angre") { angre() }
                .keyboardShortcut("z")
            Button("Gjenta") { NSApp.sendAction(Selector(("redo:")), to: nil, from: nil) }
                .keyboardShortcut("z", modifiers: [.command, .shift])
        }

        CommandMenu("Postkasse") {
            // Markøren i søkefeltet over e-postlista (Tor 12.12.2026)
            Button("Søk") { state.fokuserSøk += 1 }
                .keyboardShortcut("f")
            Button("Hent ny e-post") { Task { await mail.refresh() } }
                .keyboardShortcut("n", modifiers: [.command, .shift])
            Divider()
            Button("Alle innbokser") { state.sidebar = .inbox(nil) }
                .keyboardShortcut("1")
            Button("Festet") { state.sidebar = .pinned }
                .keyboardShortcut("3")
            Button("Utsatt") { state.sidebar = .snoozed }
                .keyboardShortcut("4")
            Button("Sendt") { state.sidebar = .folder(.sent) }
                .keyboardShortcut("5")
            Button("Kladd") { state.sidebar = .folder(.drafts) }
                .keyboardShortcut("6")
            Divider()
            // Samme bryter som i verktøylinja (Tor 13.12.2026)
            Button(design == BrevDesign.magasin.rawValue ? "Bytt til Klassisk" : "Bytt til Magasin") {
                design = design == BrevDesign.magasin.rawValue ? BrevDesign.klassisk.rawValue : BrevDesign.magasin.rawValue
            }
            .keyboardShortcut("m", modifiers: [.command, .shift])
        }

        CommandMenu("E-post") {
            Button("Svar") { reply(all: false) }
                .keyboardShortcut("r")
                .disabled(single == nil)
            Button("Svar alle") { reply(all: true) }
                .keyboardShortcut("r", modifiers: [.command, .shift])
                .disabled(single == nil)
            Button("Videresend") { forward() }
                .keyboardShortcut("f", modifiers: [.command, .shift])
                .disabled(single == nil)
            Divider()
            // Som E, Delete og høyreklikk: raden glir ut og neste e-post velges (gk-brev-4-13)
            Button("Arkiver") { state.fjern(state.helSamtale(selected, mail), som: .archive) { await mail.archive($0) } }
                .keyboardShortcut("a", modifiers: [.command, .control])
                .disabled(selected.isEmpty)
            Button("Slett") {
                // Står markøren i et tekstfelt (svar i hovedvinduet, søk), er ⌘⌫ «slett til linjestart» – ikke slett e-post
                if let tekst = NSApp.keyWindow?.firstResponder as? NSTextView, tekst.isEditable {
                    tekst.deleteToBeginningOfLine(nil)
                    return
                }
                state.fjern(state.helSamtale(selected, mail), som: .trash) { await mail.trash($0) }
            }
                .keyboardShortcut(.delete, modifiers: [.command])
                .disabled(selected.isEmpty)
            Button("Fest / løsne") { sett(\.isFlagged) { await mail.toggleFlag($0) } }
                .keyboardShortcut("l", modifiers: [.command, .shift])
                .disabled(selected.isEmpty)
            Button("Merk som lest / ulest") { sett(\.isSeen) { await mail.toggleSeen($0) } }
                .keyboardShortcut("u", modifiers: [.command, .shift])
                .disabled(selected.isEmpty)
            Button("Utsett") { state.snoozing = single }
                .keyboardShortcut("s", modifiers: [.command, .control])
                .disabled(single == nil)
        }
    }

    private func angre() {
        // Sendingen som venter, først – som «Angre sending» i boblen
        if annetVindu != true, mail.pendingSend != nil {
            withAnimation(.snappy) { mail.undoSend() }
            return
        }
        // Tekst du skriver (svar, søk, skrivevinduet): vanlig angre
        if let tekst = NSApp.keyWindow?.firstResponder as? NSTextView, tekst.isEditable,
           tekst.undoManager?.canUndo == true {
            tekst.undoManager?.undo()
            return
        }
        // «Arkivert/Slettet/Ikke spam · Angre»
        if annetVindu != true, mail.undoBubble != nil {
            withAnimation(.snappy) { mail.undoRemoval() }
            return
        }
        NSApp.sendAction(Selector(("undo:")), to: nil, from: nil)
    }

    private func act(_ action: @escaping (MailItem) async -> Void) {
        // Hele samtalen, som E, sveip og høyreklikk (Tor 7.12.2026)
        let items = state.helSamtale(selected, mail)
        state.selection = []
        Task { for item in items { await action(item) } }
    }

    /// Lest/fest for hele samtalen: alle får samme verdi, i stedet for at hver e-post snus for seg
    private func sett(_ flagg: KeyPath<MailItem, Bool>, _ snu: @escaping (MailItem) async -> Void) {
        let items = state.helSamtale(selected, mail)
        let mål = !items.allSatisfy { $0[keyPath: flagg] }
        Task { for item in items where item[keyPath: flagg] != mål { await snu(item) } }
    }

    private func reply(all: Bool) {
        guard let item = single else { return }
        Task {
            guard let message = await mail.hentForSkriving(item, feiltekst: "Fikk ikke hentet e-posten") else { return }
            state.svarInline(.reply(item, message, all: all), itemID: item.id, openWindow: openWindow, mail: mail)
        }
    }

    private func forward() {
        guard let item = single else { return }
        Task {
            guard let message = await mail.hentForSkriving(item, feiltekst: "Fikk ikke hentet e-posten") else { return }
            state.svarInline(.forward(item, message), itemID: item.id, openWindow: openWindow, mail: mail)
        }
    }
}

/// Satt i skrivevinduet og nettleseren (feiljakt b12-02)
struct BrevAnnetVinduNøkkel: FocusedValueKey {
    typealias Value = Bool
}

extension FocusedValues {
    var brevAnnetVindu: Bool? {
        get { self[BrevAnnetVinduNøkkel.self] }
        set { self[BrevAnnetVinduNøkkel.self] = newValue }
    }
}
