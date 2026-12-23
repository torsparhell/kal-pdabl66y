import SwiftUI

@main
struct MaritApp: App {
    var body: some Scene {
        WindowGroup { Handleliste() }
    }
}

/// Enkel handleliste: liste og pluss-knapp. Lagres på telefonen. Samme som Android-utgaven.
struct Handleliste: View {
    @State private var varer = UserDefaults.standard.stringArray(forKey: "varer") ?? []
    @State private var legger = false
    @State private var tekst = ""

    var body: some View {
        NavigationStack {
            List(Array(varer.enumerated()), id: \.offset) { _, vare in
                Text(vare)
            }
            .navigationTitle("Marit")
            .toolbar {
                ToolbarItem(placement: .bottomBar) { Spacer() }
                ToolbarItem(placement: .bottomBar) {
                    Button { legger = true } label: { Label("Ny vare", systemImage: "plus") }
                        .buttonStyle(.borderedProminent)
                }
            }
            .alert("Ny vare", isPresented: $legger) {
                TextField("Vare", text: $tekst)
                    .textInputAutocapitalization(.sentences)
                Button("Legg til") { leggTil() }
                Button("Avbryt", role: .cancel) { tekst = "" }
            }
        }
    }

    private func leggTil() {
        let vare = tekst.trimmingCharacters(in: .whitespacesAndNewlines)
        tekst = ""
        guard !vare.isEmpty else { return }
        varer.append(vare)
        UserDefaults.standard.set(varer, forKey: "varer")
    }
}
