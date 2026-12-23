import Felles
import SwiftUI

/// Handle – delt dagligvareliste for Tor og Elisabeth (fra 21.12.2026).
/// Selve lista ligger i felles/Handle, så Hjem og Gjøreliste viser nøyaktig samme side.
@main
struct HandleApp: App {
    @StateObject private var lager = HandleLager.felles

    init() {
        HandleKonto.koble()
        HandleRing.koble()
    }

    var body: some Scene {
        WindowGroup {
            if lager.utlogget {
                // Innloggingen vises i hovedvinduet med en gang den mangler (Tor 2.12.2026)
                HandleInnlogging()
            } else {
                NavigationStack { HandleListeView() }
                    .task { await HandleRing.oppdater() }
            }
        }
    }
}

/// Logg inn med samme konto som i Gjøreliste og Hjem.
struct HandleInnlogging: View {
    @StateObject private var skjema = HandleInnloggingsskjema()

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("E-post", text: $skjema.epost)
                        .textContentType(.username)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    SecureField("Passord", text: $skjema.passord)
                        .textContentType(.password)
                        .onSubmit { Task { await skjema.loggInn() } }
                } footer: {
                    Text("Lista hentes når du er logget inn. Bruk samme innlogging som i Gjøreliste.")
                }
                Section {
                    Button { Task { await skjema.loggInn() } } label: {
                        HStack { Text("Logg inn"); if skjema.jobber { Spacer(); ProgressView() } }
                    }
                    .disabled(!skjema.klar)
                }
                if let feil = skjema.feil {
                    Section { Label(feil, systemImage: "exclamationmark.triangle").foregroundStyle(.orange) }
                }
            }
            .navigationTitle("Handle")
        }
    }
}
