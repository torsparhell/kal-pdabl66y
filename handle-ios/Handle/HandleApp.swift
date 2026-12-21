import Felles
import SwiftUI

/// Handle – delt dagligvareliste for Tor og Elisabeth (fra 21.12.2026).
/// Selve lista ligger i felles/Handle, så Hjem og Gjøreliste viser nøyaktig samme side.
@main
struct HandleApp: App {
    /// Appens egen oppføring i nøkkelringen. Samme konto som i Gjøreliste og Hjem.
    static let innlogging = LagretInnlogging(tjeneste: "no.sparhell.handle", konto: "supabase")
    @StateObject private var lager = HandleLager.felles

    init() {
        Krasjrapport.start(app: "handle")
        Feillogg.tilgang = { await HandleApp.innlogging.tilgang() }
        HandleOppsett.tilgang = { await HandleApp.innlogging.tilgang() }
        HandleOppsett.loggUt = {
            HandleApp.innlogging.loggUt()
            HandleLager.felles.tomAlt()
            HandleLager.felles.utlogget = true
        }
        HandleLager.felles.utlogget = HandleApp.innlogging.les() == nil
    }

    var body: some Scene {
        WindowGroup {
            if lager.utlogget {
                // Innloggingen vises i hovedvinduet med en gang den mangler (Tor 2.12.2026)
                HandleInnlogging()
            } else {
                NavigationStack { HandleListeView() }
            }
        }
    }
}

/// Logg inn med samme konto som i Gjøreliste og Hjem.
struct HandleInnlogging: View {
    @State private var epost = UserDefaults.standard.string(forKey: "handle.epost") ?? ""
    @State private var passord = ""
    @State private var jobber = false
    @State private var feil: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("E-post", text: $epost)
                        .textContentType(.username)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    SecureField("Passord", text: $passord)
                        .textContentType(.password)
                        .onSubmit { Task { await loggInn() } }
                } footer: {
                    Text("Lista hentes når du er logget inn. Bruk samme innlogging som i Gjøreliste.")
                }
                Section {
                    Button { Task { await loggInn() } } label: {
                        HStack { Text("Logg inn"); if jobber { Spacer(); ProgressView() } }
                    }
                    .disabled(epost.isEmpty || passord.isEmpty || jobber)
                }
                if let feil {
                    Section { Label(feil, systemImage: "exclamationmark.triangle").foregroundStyle(.orange) }
                }
            }
            .navigationTitle("Handle")
        }
    }

    private func loggInn() async {
        guard !epost.isEmpty, !passord.isEmpty else { return }
        jobber = true
        defer { jobber = false }
        do {
            try await HandleApp.innlogging.loggInn(epost: epost, passord: passord)
            UserDefaults.standard.set(epost.trimmingCharacters(in: .whitespaces).lowercased(), forKey: "handle.epost")
            passord = ""
            feil = nil
            HandleLager.felles.utlogget = false
            await HandleLager.felles.last()
        } catch {
            feil = error.localizedDescription
            Feillogg.logg("innlogging", "Innloggingen feilet: \(error.localizedDescription)", feil: error)
        }
    }
}
