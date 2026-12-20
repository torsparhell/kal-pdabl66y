import SwiftUI

// Én felles popup for beløp og én for navn på bilag (designgjennomgang 20.12.2026).
// Før fantes de i flere varianter med ulik tittel og tekst; nå har de samme tittel, felt og knapper overalt.
// Endrer du en av dem, endrer du alle stedene samtidig.

/// «Beløpet på bilaget»: Tor skriver beløpet han ser. `handling` er knappeteksten, som sier hele handlingen.
struct SkrivBilagsbelop: ViewModifier {
    @Binding var vis: Bool
    @Binding var tekst: String
    let handling: String
    let lagre: () -> Void
    var avbryt: () -> Void = {}

    func body(content: Content) -> some View {
        content.alert("Beløpet på bilaget", isPresented: $vis) {
            TextField("", text: $tekst, prompt: Text("0,00")).tastatur(.desimal)
            Button(handling) { lagre() }
            Button("Avbryt", role: .cancel) { avbryt() }
        } message: {
            Text("Skriv totalbeløpet du ser på bilaget.")
        }
    }
}

/// «Endre navn på bilaget»: samme felt og knapper i Innboks, bilagsvisningen og kurssiden.
/// `tilbake` er knappen som fjerner Tors eget navn (bare når han har gitt det et), med hele handlingen i teksten.
struct EndreBilagsnavn: ViewModifier {
    @Binding var vis: Bool
    @Binding var navn: String
    let tilbake: String?
    /// Ekstra setning under (Innboks: navnet i Fiken-innboksen endres ikke – Tor 20.12.2026)
    var merknad: String? = nil
    let lagre: (String) -> Void

    func body(content: Content) -> some View {
        content.alert("Endre navn på bilaget", isPresented: $vis) {
            TextField("Navn", text: $navn)
            Button("Lagre det nye navnet") { lagre(navn) }
            if let tilbake { Button(tilbake) { lagre("") } }
            Button("Avbryt", role: .cancel) {}
        } message: {
            Text("Navnet gjelder i Regnskap på alle enhetene dine." + (merknad.map { " " + $0 } ?? ""))
        }
    }
}
