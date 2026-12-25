import Felles
import SwiftUI

/// Spill (22.12.2026): appen som bare er spillene, og som eier koden de andre appene henter dem fra (felles/Pausespill).
/// Forsiden og spillene er de samme som i Gjøreliste.
@main
struct SpillApp: App {
    init() {
        if !Skjermtest.navn.isEmpty { Skjermtest.start(); return }
        Krasjrapport.start(app: "spill")
        PausespillLager.start()
    }

    var body: some Scene {
        WindowGroup { SpillForside().task { await Skjermtest.tegn() } }
    }
}
