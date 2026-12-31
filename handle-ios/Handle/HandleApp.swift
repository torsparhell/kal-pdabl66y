import Felles
import SwiftUI

/// Handle – delt dagligvareliste for Tor og Elisabeth (fra 21.12.2026).
/// Selve lista ligger i felles/Handle, så Hjem og Gjøreliste viser nøyaktig samme side.
@main
struct HandleApp: App {
    @StateObject private var lager = HandleLager.felles
    @Environment(\.scenePhase) private var fase

    init() {
        HandleKonto.koble()
        HandleRing.koble()
        HandleOppsett.etterEndring = { HandleWidgetSkriver.skriv() }
        let loggUt = HandleOppsett.loggUt
        HandleOppsett.loggUt = {
            loggUt?()
            HandleWidgetSkriver.skriv()
        }
        HandleOppsett.knappFarge = Color(red: 0x23 / 255, green: 0x79 / 255, blue: 0x4A / 255)
        HandleOppsett.loggInnArk = { AnyView(HandleInnlogging(iArk: true)) }
        #if os(iOS)
        HandleOppsett.smartRad = { lagtTil, lukk in AnyView(HandleSmartRad(lagtTil: lagtTil, lukkNyVare: lukk)) }
        HandleOppsett.lesArk = { tekst, lagtTil in AnyView(HandleLesArk(inn: .tekst(tekst), lagtTil: lagtTil)) }
        #endif
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if lager.maaLoggeInnForst {
                    // Innloggingen vises i hovedvinduet med en gang den mangler (Tor 2.12.2026). Er lista hentet før,
                    // blir den stående med «Logg inn» øverst.
                    HandleInnlogging()
                } else {
                    NavigationStack { HandleListeView() }
                        .task { await HandleRing.oppdater() }
                }
            }
            // Widgeten får lista slik den står når appen tas fram eller legges bort
            .onChange(of: fase, initial: true) { HandleWidgetSkriver.skriv() }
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
                if let halv = skjema.halv {
                    KodeDel(halv, tilbake: { skjema.halv = nil }) { await skjema.taInn($0) }
                } else {
                    felter
                }
            }
            .navigationTitle("Handle")
            .toolbar {
                if iArk {
                    ToolbarItem(placement: .cancellationAction) { Button("Avbryt") { lukk() } }
                }
            }
        }
    }

    @ViewBuilder private var felter: some View {
        Section {
            PasskeyDel(farge: HandleOppsett.knappFarge) { await skjema.taInn($0) }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
        }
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
}
