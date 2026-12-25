import Felles
import SwiftUI

@main
struct BudsjettApp: App {
    @StateObject var store = Store()
    @Environment(\.scenePhase) var fase

    init() { Skjerm.forbered() }

    var body: some Scene {
        WindowGroup {
            Group {
                if Skjerm.paa { Skjermtest() } else if store.innlogget {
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
    @State private var fane = Skjerm.fane
    @EnvironmentObject var store: Store
    var body: some View {
        TabView(selection: $fane) {
            Tab("Budsjett", systemImage: "square.grid.2x2", value: "b") { BudsjettView().angreBoble() }
            Tab("Kontoer", systemImage: "building.columns", value: "k") { KontoerView().angreBoble() }
            Tab("Plan", systemImage: "chart.line.uptrend.xyaxis", value: "p") { PlanView().angreBoble() }
        }
        .task { await store.folgMed() }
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

    var body: some View {
        NavigationStack {
            Form {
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
            .navigationTitle("Budsjett")
        }
    }

    private func login() async {
        busy = true
        defer { busy = false }
        let mail = email.trimmingCharacters(in: .whitespaces).lowercased()
        do {
            try await API.shared.signIn(email: mail, password: password)
            UserDefaults.standard.set(mail, forKey: "email")
            store.innlogget = true
            await store.last()
        } catch {
            store.vis(error) /* banner med kode, i app_feil (gk-budsjett-25) */
        }
    }
}

