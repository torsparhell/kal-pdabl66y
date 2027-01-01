import Felles
import SwiftUI

@main
struct Ny1MacApp: App {
    @NSApplicationDelegateAdaptor(VarselDelegat.self) private var delegat
    @State private var ramme: Ramme

    init() {
        Krasjrapport.start(app: "ny1")
        Feillogg.tilgang = { await Konto.innlogging.tilgang() }
        let m = Motor()
        m.vekkekall = { try await Vekkesignal.send() }
        let r = Ramme(motor: m)
        Varsel.koble(r)
        _ramme = State(initialValue: r)
    }

    var body: some Scene {
        // Window (ikke WindowGroup): ett vindu, og macOS husker størrelsen og plassen til neste gang.
        Window("Lokal KI", id: "hoved") {
            Rot(ramme: ramme).frame(minWidth: 760, minHeight: 520)
                .onAppear { ramme.motor.start() }
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in Varsel.ryddBort(); if !ramme.motor.koblet { ramme.motor.nyttForsok() } }
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.willResignActiveNotification)) { _ in ramme.motor.lagreAlt() }
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in ramme.motor.lagreAlt() }
        }
        .defaultSize(width: 1180, height: 780)
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .newItem) { Button("Ny samtale") { ramme.hjem() }.keyboardShortcut("n") }
        }
    }
}
