import SwiftUI
import Combine

// Tor 13.12.2026: «når jeg åpner en meny og sjekker noe og så går tilbake er det vanskelig å huske hva jeg trykket på».
// Som når Mail og Innstillinger fjerner markeringen på raden du kom fra: kortet du åpnet noe fra, lyser kort opp i
// appens farge når du går tilbake, og toner ut. Vanlige NavigationLink-rader i en List gjør dette selv (systemet);
// dette er for kortene med knapper inni (ManglerKort), der systemet ikke kan vite hvilken rad du kom fra.
//
// Bruk: kortet får `merke: "k-\(id)"`, og siden knappen åpner får
// `.apnetFra("k-\(id)")`. Samme merke begge steder.

@MainActor
final class SistApnet: ObservableObject {
    static let delt = SistApnet()
    /// Raden man sist kom tilbake til, og en teller så samme rad kan lyse opp flere ganger på rad
    @Published private(set) var tilbake: (merke: String, nr: Int)? = nil
    private var apen: String?
    private var nr = 0

    func apnet(_ merke: String) { apen = merke }
    func lukket(_ merke: String) {
        guard apen == merke else { return }
        apen = nil
        nr += 1
        tilbake = (merke, nr)
    }
}

private struct ApnetFra: ViewModifier {
    let merke: String
    func body(content: Content) -> some View {
        content
            .onAppear { SistApnet.delt.apnet(merke) }
            .onDisappear { SistApnet.delt.lukket(merke) }
    }
}

/// Lyset som tones ut – brukes som (del av) radens bakgrunn
struct SistApnetLys: View {
    let merke: String?
    @ObservedObject private var sist = SistApnet.delt
    @State private var lys = false
    var body: some View {
        Color.accentColor.opacity(lys ? 0.32 : 0)
            .allowsHitTesting(false)
            .onChange(of: sist.tilbake?.nr) { _, _ in
                guard let merke, sist.tilbake?.merke == merke else { return }
                lys = true
                // Vent til tilbake-animasjonen er ferdig, så Tor faktisk ser det, og ton ut som Apples egne lister
                withAnimation(.easeOut(duration: 1.1).delay(0.4)) { lys = false }
            }
    }
}

extension View {
    /// På siden som åpnes fra et kort: lyser opp kortet med samme merke når man går tilbake
    func apnetFra(_ merke: String) -> some View { modifier(ApnetFra(merke: merke)) }

}
