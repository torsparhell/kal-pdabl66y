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
                if ny == .active { Task { await store.last() } }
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
                if let feil { Section { Text(feil).foregroundStyle(.orange) } }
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
            feil = norskFeil(error)
        }
    }
}

/// Tolker beløp som «1 200,50», «-300» eller «+500». `relativTil` gir regning som i YNAB («+500» legger til).
func tolkBelop(_ s: String, relativTil: Double? = nil) -> Double? {
    var t = s.replacingOccurrences(of: "kr", with: "")
        .replacingOccurrences(of: "\u{00a0}", with: "")
        .replacingOccurrences(of: "\u{202f}", with: "")
        .replacingOccurrences(of: "\u{2212}", with: "-")
        .replacingOccurrences(of: " ", with: "")
        .replacingOccurrences(of: ",", with: ".")
        .trimmingCharacters(in: .whitespaces)
    guard !t.isEmpty else { return nil }
    var relativ = 0.0
    if let r = relativTil, t.hasPrefix("+") {
        relativ = r
        t.removeFirst()
    }
    guard let v = Double(t) else { return nil }
    return relativ + v
}
