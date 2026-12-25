import Felles
import SwiftUI

/// Handle – delt dagligvareliste for Tor og Elisabeth (fra 21.12.2026).
/// Selve lista ligger i felles/Handle, så Hjem og Gjøreliste viser nøyaktig samme side.
@main
struct HandleApp: App {
    @StateObject private var lager = HandleLager.felles

    init() {
        HandleOppsett.knappFarge = Color(red: 0x23 / 255, green: 0x79 / 255, blue: 0x4A / 255)
        HandleOppsett.loggInnArk = { AnyView(HandleInnlogging(iArk: true)) }
        #if DEBUG
        if Skjermbilde.navn != nil { Skjermbilde.forbered(); return }
        #endif
        HandleKonto.koble()
        HandleRing.koble()
    }

    var body: some Scene {
        WindowGroup {
            #if DEBUG
            if let navn = Skjermbilde.navn { SkjermbildeVisning(navn: navn) } else { vanlig }
            #else
            vanlig
            #endif
        }
    }

    @ViewBuilder private var vanlig: some View {
            if lager.maaLoggeInnForst {
                // Innloggingen vises i hovedvinduet med en gang den mangler (Tor 2.12.2026). Er lista hentet før,
                // blir den stående med «Logg inn» øverst.
                HandleInnlogging()
            } else {
                NavigationStack { HandleListeView() }
                    .task { await HandleRing.oppdater() }
            }
    }
}

/// Logg inn med samme konto som i Gjøreliste og Hjem.
struct HandleInnlogging: View {
    var iArk = false
    @Environment(\.dismiss) private var lukk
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
                        KnappEtikett(tekst: skjema.jobber ? "Logger inn" : "Logg inn", symbol: nil, hoyde: 40, fyll: true)
                    }
                    .buttonStyle(.borderedProminent)
                    .handleKnappFarge()
                    .disabled(!skjema.klar)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }
                if let feil = skjema.feil {
                    Section { Label(feil, systemImage: "exclamationmark.triangle").foregroundStyle(.orange) }
                }
            }
            .navigationTitle("Handle")
            #if DEBUG
            .onAppear { if Skjermbilde.navn == "logg-inn-feil" { skjema.epost = "ola@example.com"; skjema.passord = "xxxxxx"; skjema.feil = "Ingen nettforbindelse. Prøv igjen når du er på nett. (feilkode -1009)" } }
            #endif
            .toolbar {
                if iArk {
                    ToolbarItem(placement: .cancellationAction) { Button("Avbryt") { lukk() } }
                }
            }
        }
    }
}
