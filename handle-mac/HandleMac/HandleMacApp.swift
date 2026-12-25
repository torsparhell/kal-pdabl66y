import AppKit
import Felles
import SwiftUI

/// Handle for Mac (Tor 22.12.2026: «Lag A og B, at A kan utvides til full størrelse»).
/// Ett vindu: smalt er det Lappen (A), bredt er det Kjøkkenbenken (B). Dataene, raden, «Handlet» og innstillingene
/// ligger i felles/Handle, så Hjem, Gjøreliste og iPhone viser den samme lista.
@main
struct HandleMacApp: App {
    @StateObject private var lager = HandleLager.felles
    @StateObject private var vindu = HandleMacTilstand.felles

    init() {
        #if DEBUG
        if Skjermbilde.navn != nil { Skjermbilde.forbered(); return }
        #endif
        HandleKonto.koble()
        // Avsluttes appen mens angre-boblen står, legges slettingen i køen på disk først.
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { HandleLager.felles.fullforAngre() }
        }
    }

    var body: some Scene {
        // Window (ikke WindowGroup): ett vindu, og macOS husker størrelsen og plassen til neste gang.
        Window("Handle", id: "handle") {
            HandleMacVindu()
                .environmentObject(vindu)
                #if DEBUG
                .task { await Skjermbilde.kjor() }
                #endif
        }
        .defaultSize(width: 420, height: 660)
        .windowResizability(.contentMinSize)
        .commands { HandleKommandoer(lager: lager, vindu: vindu) }
    }
}

/// Det vinduet holder på med. Ligger utenfor visningene, så ingenting forsvinner når oppsettet bytter mellom smalt og
/// bredt, og så menyene virker på den valgte varen.
@MainActor
final class HandleMacTilstand: ObservableObject {
    static let felles = HandleMacTilstand()

    /// Det som står i «Ny vare». Lagres mens han skriver, så det står der også etter at appen er avsluttet.
    @Published var tekst = UserDefaults.standard.string(forKey: "handle.mac.kladd") ?? "" {
        didSet { if tekst != oldValue { UserDefaults.standard.set(tekst, forKey: "handle.mac.kladd") } }
    }
    @Published var valgt: String?
    @Published var bred = false
    @Published var visHandlet = false
    @Published var visInnstillinger = false
    @Published var visLoggInn = false
    /// Økes av «Ny vare» (⌘N); vinduet setter da markøren i feltet
    @Published var fokuserFelt = 0
    /// Varen lista skal rulle til (nettopp lagt inn, eller valgt med piltastene)
    @Published var rullTil: String?

    var arkErOppe: Bool { visHandlet || visInnstillinger || visLoggInn }

    /// Flytter valget opp eller ned i lista. Uten valg: den første varen.
    func flytt(_ steg: Int) {
        let varer = HandleLager.felles.varer
        guard !varer.isEmpty else { valgt = nil; return }
        if let i = varer.firstIndex(where: { $0.id == valgt }) {
            valgt = varer[min(max(i + steg, 0), varer.count - 1)].id
        } else {
            valgt = varer[0].id
        }
        rullTil = valgt
    }

    var valgtVare: HandleVare? { HandleLager.felles.varer.first { $0.id == valgt } }

    /// Krysser av eller sletter den valgte varen fra tastaturet, og velger den neste.
    func utfor(_ handling: (HandleVare) -> Void) {
        let varer = HandleLager.felles.varer
        guard let i = varer.firstIndex(where: { $0.id == valgt }) else { return }
        let neste = i + 1 < varer.count ? varer[i + 1].id : (i > 0 ? varer[i - 1].id : nil)
        handling(varer[i])
        valgt = neste
    }
}
