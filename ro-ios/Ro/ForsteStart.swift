// Skisse 1: vises i Verktøy-fanen til appen har sett at Safari-utvidelsen er i bruk.
// Apple lar ingen app slå på en Safari-utvidelse selv, så stegene står her, én gang.
import SwiftUI

struct ForsteStart: View {
    @EnvironmentObject var lager: Lager
    @Environment(\.openURL) private var aapne
    @Environment(\.colorScheme) private var fargevalg
    /// Vei forbi skjermen hvis appen ikke merker at utvidelsen er på (kodegjennomgang 21.12.2026, ro-12).
    @AppStorage("forbiForsteStart") private var forbi = false

    var body: some View {
        List {
            Section {
                Text("Apple krever at du slår på utvidelsen selv, én gang.")
            }
            Section {
                steg(1, "Innstillinger › Apper › Safari › Utvidelser")
                steg(2, "Ro: slå på")
                steg(3, "Tillat på alle nettsteder")
                steg(4, "Åpne en nettside i Safari")
            } footer: {
                Text("Appen ser selv når det er gjort, og går videre.")
            }
            Section {
                Button {
                    // Safari-siden i Innstillinger hvis iOS slipper oss dit, ellers Ros egen side der.
                    if let safari = URL(string: "App-prefs:SAFARI") { aapne(safari) { ok in
                        if !ok, let egen = URL(string: UIApplication.openSettingsURLString) { aapne(egen) }
                    } }
                } label: {
                    HStack(spacing: 6) { Image(systemName: "gear"); Text("Åpne Innstillinger") }   // ikke Label: kan bli en høy pille (ro-12)
                        .fixedSize()
                        // Hvit tekst på den lyse grønne i mørk modus kan ikke leses
                        .foregroundStyle(fargevalg == .dark ? Color.black : Color.white)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            }
        }
        .medFeilbanner()
        .navigationTitle("Slå på i Safari")
        .refreshable { lager.hentPaaNytt() }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Hopp over", systemImage: "forward") { forbi = true }
                    .labelStyle(.titleAndIcon)
            }
        }
    }

    private func steg(_ n: Int, _ tekst: String) -> some View {
        Label {
            Text(tekst).fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: "\(n).circle.fill").foregroundStyle(.tint)
        }
    }
}
