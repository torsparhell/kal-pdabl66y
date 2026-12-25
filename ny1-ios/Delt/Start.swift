// RESERVE: tom startskjerm for iPhone og Mac. Bytt ut hele fila når appen tas i bruk (BYGG.md «Ny app»).
import SwiftUI

struct Start: View {
    /// Navnet fra App.xcconfig
    static let navn = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? "Ny app"

    var body: some View {
        NavigationStack {
            ContentUnavailableView(
                "Klar til en ny app",
                systemImage: "app.dashed",
                description: Text("Fortell Claude hva den skal gjøre, så kommer den hit som en oppdatering.")
            )
            .navigationTitle(Self.navn)
        }
    }
}
