// Ro – roligere lesing i Safari (Tor 15.12.2026). Appen er stedet for alle innstillinger; selve jobben gjør
// Safari-utvidelsen (Utvidelse/). Tre faner i søylen: Verktøy, Fokus, Nettsteder (skissen 15.12.2026).
import SwiftUI

@main
struct RoApp: App {
    @StateObject private var lager = Lager()
    @Environment(\.scenePhase) private var fase
    @Environment(\.accessibilityReduceMotion) private var reduserBevegelse
    @AppStorage("fane") private var fane = Fane.verktoy

    enum Fane: String { case verktoy, fokus, nettsteder }

    var body: some Scene {
        WindowGroup {
            TabView(selection: $fane) {
                Tab("Verktøy", systemImage: "slider.horizontal.3", value: Fane.verktoy) {
                    NavigationStack {
                        if lager.utvidelsenErPaa { VerktoySkjerm() } else { ForsteStart() }
                    }
                }
                Tab("Fokus", systemImage: "scope", value: Fane.fokus) {
                    NavigationStack { FokusSkjerm() }
                }
                Tab("Nettsteder", systemImage: "globe", value: Fane.nettsteder) {
                    NavigationStack { NettstederSkjerm() }
                }
            }
            .tabViewStyle(.sidebarAdaptable)
            .overlay(alignment: .bottom) { AngreBoble().padding(.bottom, 64) }
            .animation(reduserBevegelse ? .easeInOut(duration: 0.2) : .spring, value: lager.angre?.id)
            .environmentObject(lager)
            .onChange(of: fase) { _, ny in if ny == .active { lager.hentPaaNytt() } }
            // «Åpne appen» i menyen i Safari åpner ro://
            .onOpenURL { url in if let f = Fane(rawValue: url.host ?? "") { fane = f } }
        }
    }
}

/// Liten boble nederst med «Angre» etter sletting, som i Mail (IOS-DESIGNREGLER.md punkt 9).
struct AngreBoble: View {
    @EnvironmentObject var lager: Lager
    @Environment(\.accessibilityReduceMotion) private var reduserBevegelse
    var body: some View {
        if let a = lager.angre {
            HStack(spacing: 16) {
                Text(a.tekst).fixedSize(horizontal: false, vertical: true)
                Button("Angre") { lager.angreSiste() }.fontWeight(.semibold)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .glassEffect(.regular, in: .capsule)
            .padding(.horizontal, 16)
            .transition(reduserBevegelse ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            .sensoryFeedback(.success, trigger: a.id)
            .task(id: a.id) {
                try? await Task.sleep(for: .seconds(6))
                if lager.angre?.id == a.id { lager.angre = nil }
            }
        }
    }
}
