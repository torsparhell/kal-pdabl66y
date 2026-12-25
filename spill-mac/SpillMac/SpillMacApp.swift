import Felles
import SwiftUI

/// Spill for Mac (22.12.2026): de samme spillene som på iPhone, med lista til venstre og spillet til høyre.
@main
struct SpillMacApp: App {
    init() {
        if !Skjermtest.navn.isEmpty { Skjermtest.start(); return }
        Krasjrapport.start(app: "spill")
        PausespillLager.start()
    }

    var body: some Scene {
        // Window (ikke WindowGroup): ett vindu, og macOS husker størrelsen og plassen til neste gang.
        Window("Spill", id: "spill") {
            SpillForside()
                .frame(minWidth: 680, minHeight: 640)
                .task { Skjermtest.tegnMac() }
        }
        .defaultSize(width: 820, height: 760)
        .windowResizability(.contentMinSize)
        .commands {
            SidebarCommands()
            SpillKommandoer()
        }
    }
}

/// ⌘1–⌘5 i Vis-menyen åpner spillene
private struct SpillKommandoer: Commands {
    @AppStorage(SpillForside.valgtNokkel) private var valgt: PausespillType?

    var body: some Commands {
        CommandGroup(before: .sidebar) {
            ForEach(Array(zip(PausespillType.allCases, 1...)), id: \.0) { s, nr in
                Button(s.navn) { valgt = s }
                    .keyboardShortcut(KeyEquivalent(Character("\(nr)")), modifiers: .command)
            }
            Divider()
        }
    }
}
