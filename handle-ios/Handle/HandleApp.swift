import SwiftUI

/// Handle – delt dagligvareliste for Tor og Elisabeth (fra 21.12.2026).
/// Selve lista ligger i felles/Handle, så Hjem og Gjøreliste viser nøyaktig samme side.
@main
struct HandleApp: App {
    var body: some Scene {
        WindowGroup {
            NavigationStack {
                List {
                    Section {
                        Text("Lista kommer i neste versjon.")
                            .foregroundStyle(.secondary)
                    }
                }
                .navigationTitle("Handle")
            }
        }
    }
}
