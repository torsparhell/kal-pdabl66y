// Ro – roligere lesing i Safari (Tor 15.12.2026). Appen er stedet for alle innstillinger; selve jobben gjør
// Safari-utvidelsen (Utvidelse/). Tre faner i søylen: Verktøy, Fokus, Nettsteder (skissen 15.12.2026).
import SwiftUI

#if os(iOS)
@main
struct RoApp: App {
    @StateObject private var lager: Lager
    init() {
        Skjermbilde.klargjor()
        _lager = StateObject(wrappedValue: Lager())
    }
    @Environment(\.scenePhase) private var fase
    @Environment(\.accessibilityReduceMotion) private var reduserBevegelse
    @AppStorage("fane") private var fane = Fane.verktoy
    @AppStorage("forbiForsteStart") private var forbiForsteStart = false

    enum Fane: String { case verktoy, fokus, nettsteder }

    var body: some Scene {
        WindowGroup {
            if let side = Skjermbilde.nettside { ProveNettside(side: side).ignoresSafeArea().task { await Skjermbilde.tegn() } } else {
            TabView(selection: $fane) {
                Tab("Verktøy", systemImage: "slider.horizontal.3", value: Fane.verktoy) {
                    NavigationStack {
                        if lager.utvidelsenErPaa || forbiForsteStart { VerktoySkjerm().modifier(ProveIndre()).defaultScrollAnchor(Skjermbilde.anker) } else { ForsteStart() }
                    }
                }
                Tab("Fokus", systemImage: "scope", value: Fane.fokus) {
                    NavigationStack(path: .constant(Skjermbilde.stiFokus)) { FokusSkjerm() }
                }
                Tab("Nettsteder", systemImage: "globe", value: Fane.nettsteder) {
                    NavigationStack(path: .constant(Skjermbilde.stiNett)) { NettstederSkjerm() }
                }
            }
            .tabViewStyle(.sidebarAdaptable)
            .overlay(alignment: .bottom) { AngreBoble().padding(.bottom, fane == .fokus ? 132 : 64) }   // over «Nytt nettsted»
            .animation(reduserBevegelse ? .easeInOut(duration: 0.2) : .spring, value: lager.angre?.id)
            .animation(reduserBevegelse ? .easeInOut(duration: 0.2) : .spring, value: lager.feil)
            .environmentObject(lager)
            .iIndreMaal(Skjermbilde.indreMaal)
            .task { Skjermbilde.etter(lager); await Skjermbilde.rull(); await Skjermbilde.tegn() }
            .onChange(of: fase) { _, ny in if ny == .active { lager.hentPaaNytt() } }
            // «Åpne appen» i menyen i Safari åpner ro://
            .onOpenURL { url in if let f = Fane(rawValue: url.host ?? "") { fane = f } }
            }
        }
    }
}

#endif

/// Liten boble nederst med «Angre» etter sletting, som i Mail (IOS-DESIGNREGLER.md punkt 9).
struct AngreBoble: View {
    @EnvironmentObject var lager: Lager
    @Environment(\.accessibilityReduceMotion) private var reduserBevegelse
    @Environment(\.dynamicTypeSize) private var skrift
    var body: some View {
        if let a = lager.angre {
            // Stor skrift: knappen under teksten, som i feilbanneret
            let oppsett = skrift.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 16))
            oppsett {
                Text(a.tekst).fixedSize(horizontal: false, vertical: true)
                Button("Angre") { lager.angreSiste() }.fontWeight(.semibold)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .glassEffect(.regular, in: .rect(cornerRadius: 24)) // ikke kapsel: den ble en oval når teksten gikk over flere linjer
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

/// Feilbanner øverst (Tors regel 13.12.2026): hvilken tjeneste som feilet, feilkoden og «Prøv igjen». Står til
/// feilen er borte eller han lukker det med krysset. Skyver innholdet ned i stedet for å ligge oppå det.
/// Oransje, aldri rødt.
extension View {
    func medFeilbanner() -> some View {
        safeAreaInset(edge: .top, spacing: 0) { FeilBanner() }
    }
}

struct FeilBanner: View {
    @EnvironmentObject var lager: Lager
    @Environment(\.accessibilityReduceMotion) private var reduserBevegelse
    @Environment(\.dynamicTypeSize) private var skrift
    var body: some View {
        if let f = lager.feil {
            // Stor skrift: knappene under teksten
            let oppsett = skrift.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 12))
            oppsett {
                HStack(spacing: 12) {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    Text(f).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                HStack(spacing: 16) {
                    Button("Prøv igjen") { lager.provIgjen() }.fontWeight(.semibold)
                    Button { lager.feil = nil } label: { Image(systemName: "xmark") }
                        .foregroundStyle(.secondary)
                        .accessibilityLabel("Lukk")
                }
                .buttonStyle(.borderless)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .glassEffect(.regular, in: .rect(cornerRadius: 16))
            .padding(.horizontal, 16)
            .padding(.top, 4)
            .transition(reduserBevegelse ? .opacity : .move(edge: .top).combined(with: .opacity))
        }
    }
}
