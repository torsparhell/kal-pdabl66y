import SwiftUI
private let delAccent = Color(red: 0.12, green: 0.42, blue: 0.33)
struct DelSkjerm: View {
    @ObservedObject var m: DelModell
    let avbryt: () -> Void
    let leggTil: () -> Void
    @FocusState private var skriver: Bool

    var body: some View {
        NavigationStack {
            Form {
                TextField("Noe du må huske?", text: $m.tittel, axis: .vertical)
                    .focused($skriver)
                    .onChange(of: m.tittel) { _, ny in
                        // Retur legger til, som i «Ny oppgave» (tittelen er én linje som kan bryte over flere)
                        if ny.contains("\n") {
                            m.tittel = ny.replacingOccurrences(of: "\n", with: "")
                            leggTil()
                        }
                    }
                if let d = m.domene {
                    Label(d, systemImage: "globe")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .accessibilityLabel("Lenke til \(d)")
                }
                if !m.bilder.isEmpty {
                    Label(m.bilder.joined(separator: ", "), systemImage: "photo")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .accessibilityLabel("Bilde: \(m.bilder.joined(separator: ", "))")
                }
            }
            .navigationTitle("Ny oppgave")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Avbryt") { avbryt() } }
                ToolbarItem(placement: .confirmationAction) { Button("Legg til") { leggTil() }.disabled(m.tom) }
            }
        }
        .tint(delAccent)
        // Ingenting å fylle ut med (for eksempel et bilde): tastaturet opp, så Tor kan skrive med en gang
        .onAppear { if m.tom { skriver = true } }
    }
}
