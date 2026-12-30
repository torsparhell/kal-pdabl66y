import Felles
import SwiftUI

@main
struct LoftApp: App {
    @StateObject var lager = Lager.delt
    @Environment(\.scenePhase) var fase

    init() {
        Krasjrapport.start(app: "loft")
        // Felles feillogg (gk 21.12.2026): samme app-navn som før i app_feil, og med Tors innlogging.
        Feillogg.app = "loft-tor"
        Feillogg.tilgang = { await API.innlogging.tilgang() }
        // Ved oppstart, ikke når skjermen tegnes: klokka og knappene på låseskjermen kan starte appen i bakgrunnen (ko-loft-04)
        Coach.delt.lager = Lager.delt
        Klokke.delt.koble(Lager.delt)
        LiveAktivitet.koble(Lager.delt)
    }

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
                if ny == .active { Task { await lager.hent(tving: false); await Feillogg.sendLagrede() } }
                if ny == .active, lager.innlogget { Task { await Helse.delt.oppfrisk() } }   // ny dag: ikke gårsdagens søvn
                if ny == .background { lager.lagreLokaltNaa() }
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
    /// Riktig passord, men koden fra Proton mangler – også når kontoen har fått tofaktor siden sist (29.12.2026)
    @State private var halv = API.innlogging.ventende

    var body: some View {
        NavigationStack {
            Form {
                if let halv {
                    KodeDel(halv, farge: Farge.handling, tilbake: { self.halv = nil }) { await lager.taInn($0) }
                } else {
                    felter
                }
            }
            .navigationTitle("Løft")
        }
    }

    @ViewBuilder private var felter: some View {
        Section {
            PasskeyDel(farge: Farge.handling, tekstfarge: Farge.paaHandling) { await lager.taInn($0) }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
        }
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
                        halv = try await lager.loggInn(epost: epost, passord: passord)
                        passord = ""
                    } catch {
                        // Tjeneste og kode, ikke rå systemtekst (gk 21.12.2026).
                        let f = error as? API.Feil
                        let kode = f?.kode ?? (error as NSError).code
                        // Innloggingen sier selv hva som er galt («Feil e-post eller passord.»). Før ble den feilen lest
                        // som kode 1, så feil passord ga «Kontoen svarer ikke» (ko-loft-11).
                        let sagt = (error as? LagretInnlogging.Feil)?.errorDescription
                        feil = sagt ?? ((kode == 400 || kode == 401) ? "Feil e-post eller passord."
                            : "\(f?.tjeneste ?? "Kontoen") svarer ikke (feil \(kode)). Prøv igjen om litt.")
                        Feillogg.logg("innlogging", "\(f?.tjeneste ?? "Kontoen") \(kode)")
                    }
                    opptatt = false
                }
            }
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())
        }
    }
}
