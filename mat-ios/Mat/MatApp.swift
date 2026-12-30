import Felles
import SwiftUI

@main
struct MatApp: App {
    @StateObject private var lager = Lager.delt
    @StateObject private var helse = Helse.delt
    @Environment(\.scenePhase) private var fase

    init() {
        // «mat» er Elisabeths Android-app i krasjrapportene og feilloggen, denne er «mat-tor»
        Krasjrapport.start(app: "mat-tor")
        Feillogg.app = "mat-tor"
        Feillogg.tilgang = { await API.innlogging.tilgang() }
    }

    var body: some Scene {
        WindowGroup {
            Group { if lager.innlogget { Hovedvisning() } else { Innlogging() } }
                .environmentObject(lager)
                .environmentObject(helse)
                .tint(Farge.gul)
                .preferredColorScheme(.dark)
                .sensoryFeedback(.success, trigger: lager.ferdige)
                .onChange(of: fase) { _, ny in
                    if ny == .active { Task { await lager.hent(tving: false); await Feillogg.sendLagrede() } } else { lager.altNaa() }
                }
        }
    }
}

struct Hovedvisning: View {
    @EnvironmentObject var lager: Lager
    @SceneStorage("fane") private var fane = "idag"
    var body: some View {
        TabView(selection: $fane) {
            Tab("I dag", systemImage: "fork.knife", value: "idag") { IDag() }
            Tab("Uka", systemImage: "chart.bar", value: "uka") { Uka() }
        }
        .tabViewStyle(.sidebarAdaptable)
        .meldinger()
        .task { await lager.hent() }
    }
}

/// Innlogging med Gjøreliste-kontoen, som i de andre appene. Vises med en gang når den mangler.
struct Innlogging: View {
    @EnvironmentObject var lager: Lager
    @State private var epost = UserDefaults.standard.string(forKey: "epost") ?? ""
    @State private var passord = ""
    @State private var opptatt = false
    @State private var feil: String?
    /// Riktig passord, men koden fra Proton mangler – også når kontoen har fått tofaktor siden sist (29.12.2026)
    @State private var halv = API.innlogging.ventende

    var body: some View {
        NavigationStack {
            Form {
                if let halv {
                    KodeDel(halv, farge: Farge.gul, tilbake: { self.halv = nil }) { await lager.taInn($0) }
                } else {
                    felter
                }
            }
            .navigationTitle("Mat")
        }
    }

    @ViewBuilder private var felter: some View {
        Section {
            PasskeyDel(farge: Farge.gul, tekstfarge: Farge.paaGul) { await lager.taInn($0) }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
        }
        Section {
            TextField("E-post", text: $epost)
                .textContentType(.username).keyboardType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled()
            SecureField("Passord", text: $passord).textContentType(.password).onSubmit(loggInn)
        } footer: {
            Text("Samme konto som Gjøreliste. Uten innlogging kan ikke Claude kjenne igjen maten.")
        }
        if let feil { Section { Text(feil).foregroundStyle(Farge.gul) } }
        Section {
            Button(action: loggInn) {
                HStack {
                    if opptatt { ProgressView().tint(Farge.paaGul) } else { Image(systemName: "person.crop.circle") }
                    Text("Logg inn")
                }
                .font(.headline).foregroundStyle(Farge.paaGul).frame(maxWidth: .infinity).padding(.vertical, 14)
                .background(Farge.gul, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(opptatt || epost.isEmpty || passord.isEmpty)
            .listRowBackground(Color.clear).listRowInsets(EdgeInsets())
        }
    }

    private func loggInn() {
        guard !opptatt else { return }
        opptatt = true; feil = nil
        UserDefaults.standard.set(epost, forKey: "epost")
        Task {
            do { halv = try await lager.loggInn(epost: epost, passord: passord); passord = "" } catch {
                feil = error.localizedDescription
                Feillogg.logg("innlogging", error.localizedDescription)
            }
            opptatt = false
        }
    }
}
