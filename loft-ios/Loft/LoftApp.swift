import Felles
import SwiftUI

@main
struct LoftApp: App {
    @StateObject var lager = Lager()
    @Environment(\.scenePhase) var fase

    init() { Krasjrapport.start(app: "loft") }

    var body: some Scene {
        WindowGroup {
            Group {
                if lager.innlogget { Hovedvisning() } else { Innlogging() }
            }
            .environmentObject(lager)
            .environmentObject(Coach.delt)
            .tint(Farge.handling)
            .preferredColorScheme(.dark)
            .onChange(of: fase) { _, ny in
                if ny == .active { Task { await lager.hent(); await Feillogg.sendLagrede() } }
            }
        }
    }
}

struct Hovedvisning: View {
    @EnvironmentObject var lager: Lager
    @SceneStorage("fane") var fane = "idag"

    var body: some View {
        TabView(selection: $fane) {
            Tab("I dag", systemImage: "flame", value: "idag") { IDag() }
            Tab("Fremgang", systemImage: "chart.line.uptrend.xyaxis", value: "fremgang") { Fremgang() }
            Tab("Senteret", systemImage: "building.2", value: "senter") { Senteret() }
            Tab("Venner", systemImage: "person.2", value: "venner") { Venner() }
        }
        .tabViewStyle(.sidebarAdaptable)
        .meldinger()
        .fullScreenCover(isPresented: $lager.visOkt) {
            OktSkjerm().environmentObject(lager).environmentObject(Coach.delt).meldinger()
        }
        .task {
            Klokke.delt.koble(lager)
            LiveAktivitet.koble(lager)
            await lager.hent()
        }
    }
}

/// Innlogging med Gjøreliste-kontoen (samme som de andre appene). Vises med en gang appen åpner uten innlogging.
struct Innlogging: View {
    @EnvironmentObject var lager: Lager
    @State var epost = UserDefaults.standard.string(forKey: "epost") ?? ""
    @State var passord = ""
    @State var opptatt = false
    @State var feil: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("E-post", text: $epost)
                        .textContentType(.username)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    SecureField("Passord", text: $passord).textContentType(.password)
                } footer: {
                    Text("Samme konto som Gjøreliste. Uten innlogging kan ikke coachen lage økter, og øktene lagres bare på telefonen.")
                }
                if let feil { Section { Text(feil).foregroundStyle(Farge.handling) } }
                Section {
                    Hovedknapp(tekst: "Logg inn", symbol: "person.crop.circle", opptatt: opptatt) {
                        opptatt = true
                        Task {
                            do {
                                UserDefaults.standard.set(epost, forKey: "epost")
                                try await lager.loggInn(epost: epost, passord: passord)
                            } catch { feil = error.localizedDescription }
                            opptatt = false
                        }
                    }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }
            }
            .navigationTitle("Løft")
        }
    }
}
