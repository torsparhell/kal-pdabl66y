import Felles
import SwiftUI

/// Spill (22.12.2026): appen som bare er spillene, og som eier koden de andre appene henter dem fra (felles/Pausespill).
/// Forsiden og spillene er de samme som i Gjøreliste, og fremgangen deles med Gjøreliste på samme enhet.
@main
struct SpillApp: App {
    init() {
        Krasjrapport.start(app: "spill")
        PausespillLager.start()
    }

    var body: some Scene {
        WindowGroup { SpillForside() }
    }
}
