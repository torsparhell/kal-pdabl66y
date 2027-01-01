import Felles
import SwiftUI

@main
struct BudsjettApp: App {
    @StateObject var store = Store()
    @Environment(\.scenePhase) var fase

    init() { Krasjrapport.start(app: "budsjett"); Feillogg.tilgang = { try? await API.shared.token() } }

    var body: some Scene {
        WindowGroup {
            Group {
                if store.innlogget {
                    Hovedvisning()
                } else {
                    LoginView()
                }
            }
            .environmentObject(store)
            // Feil som banner øverst med tjeneste, kode og «Prøv igjen», lagret i app_feil (designgjennomgangen 20.12.2026)
            .feilBanner(store)
            .onOpenURL { _ in Task { await store.last() } }
            .onChange(of: fase) { _, ny in
                // Planlagte føres også når appen kommer tilbake fra bakgrunnen, ikke bare ved oppstart (gk-budsjett-10)
                // (ikke når oppstarten alt henter, eller forrige henting er under 30 s gammel – yt-budsjett-1)
                if ny == .active { Task { await store.framkomst() } }
                // Det som venter på angre-tiden, sendes før appen legges bort
                if ny == .background { store.fullforVentende() }
            }
        }
    }
}

struct Hovedvisning: View {
    @EnvironmentObject var store: Store
    var body: some View {
        TabView {
            Tab("Budsjett", systemImage: "square.grid.2x2") { BudsjettView().angreBoble() }
            Tab("Kontoer", systemImage: "building.columns") { KontoerView().angreBoble() }
            Tab("Plan", systemImage: "chart.line.uptrend.xyaxis") { PlanView().angreBoble() }
        }
        .task { await store.folgMed() }
        .modifier(PCLaas())
        .task {
            await store.last()
            // Planlagte som har forfalt føres når appen åpnes (forslag 20.12.2026)
            await PlanlagteLager.shared.kjorForfalte(store)
        }
    }
}

struct LoginView: View {
    @EnvironmentObject var store: Store
    @State var email = UserDefaults.standard.string(forKey: "email") ?? ""
    @State var password = ""
    @State var busy = false
    @State var feil: String?
    /// Riktig passord, men koden fra Proton mangler (29.12.2026)
    @State private var halv: HalvInnlogging?

    var body: some View {
        NavigationStack {
            Form {
                if let halv {
                    KodeDel(halv, tilbake: { self.halv = nil }) { await inne($0) }
                } else {
                    felter
                }
            }
            .navigationTitle("Budsjett")
        }
        // Kontoen er kjent, men økta mangler koden: spør om den med en gang
        .onAppear { if halv == nil { halv = API.shared.venterPaKode } }
    }

    @ViewBuilder private var felter: some View {
        Section {
            PasskeyDel { await inne($0) }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
        }
        Section {
            TextField("E-post", text: $email)
                .textContentType(.username)
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            SecureField("Passord", text: $password)
                .textContentType(.password)
        } footer: {
            Text("Bruk samme innlogging som i Gjøreliste.")
        }
        Section {
            Button {
                Task { await login() }
            } label: {
                HStack { Text("Logg inn"); if busy { Spacer(); ProgressView() } }
            }
            .disabled(email.isEmpty || password.isEmpty || busy)
        }
    }

    /// Ferdig innlogget: først nå lagres økta, og køen sendes
    private func inne(_ okt: SupabaseOkt) async {
        API.shared.taInn(okt)
        UserDefaults.standard.set(okt.email, forKey: "email")
        password = ""
        store.innlogget = true
        await store.last()
    }

    private func login() async {
        busy = true
        defer { busy = false }
        let mail = email.trimmingCharacters(in: .whitespaces).lowercased()
        do {
            if let h = try await API.shared.signIn(email: mail, password: password) { password = ""; halv = h; return }
            UserDefaults.standard.set(mail, forKey: "email")
            store.innlogget = true
            await store.last()
        } catch {
            store.vis(error) /* banner med kode, i app_feil (gk-budsjett-25) */
        }
    }
}

