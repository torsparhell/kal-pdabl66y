import Felles
import SwiftUI
import AppIntents

@main
struct HjemApp: App {
    @UIApplicationDelegateAdaptor(HjemAppDelegate.self) private var appDelegate
    @StateObject var store = Store.shared
    @Environment(\.scenePhase) var fase

    init() {
        Krasjrapport.start(app: "hjem"); Feillogg.tilgang = { try? await API.shared.token() }; Store.koblHandle()
        // Svarene fra nettet skal ikke mellomlagres på disken: veggen henter hele døgnet, og appen har sine egne kopier (krasjrapport 463)
        URLCache.shared = URLCache(memoryCapacity: 8_000_000, diskCapacity: 0)
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if store.innlogget {
                    HjemView()
                } else {
                    LoginView()
                }
            }
            .environmentObject(store)
            // Spotify åpner Hjemme igjen etter at musikken er startet
            .onOpenURL { u in
                // hjemme://… går til React Native. Hvem som helst kan lage en slik lenke, så den er bare et ønske: den utfører ingenting her.
                guard u.scheme?.lowercased() == "hjemme" else { SpotifyStyrer.shared.svar(u); return }
                let felt = URLComponents(url: u, resolvingAgainstBaseURL: false)?.queryItems ?? []
                RNBro.shared.siNår(["type": "hendelse", "hva": "lenke", "sted": String((u.host() ?? "").prefix(60)), "sti": String(u.path().prefix(200)),
                                    "felt": Dictionary(felt.prefix(12).map { ($0.name, String(($0.value ?? "").prefix(300))) }) { a, _ in a }])
            }
            .onChange(of: [store.erFastVegg, store.speiler, store.innlogget]) { _, _ in startNærhet() }
            // Feil vises som banner øverst med tjeneste, feilkode og «Prøv igjen» – ingen popup (designreglene 7b)
            .overlay(alignment: .top) { Feilbanner().environmentObject(store) }
            // Grønn helskjerm når noen trykker på en knapp hjemme (Tor 21.12.2026)
            .modifier(GronnFeiring())
            // Går appen i bakgrunnen mens angre-boblen står, legges slettingen i køen nå (feiljakt gj-b22-01).
            .onChange(of: fase) { _, ny in
                if ny == .background { Task { await MacData.shared.fullforVentende(); await store.fullforSletting() } }
            }
            // Henter nytt hvert 20. sekund mens appen er åpen, så beskjeder dukker opp raskt.
            .task(id: fase) {
                guard fase == .active else { if fase == .background { FeiringLive.shared.stopp() }; return }
                if !store.innlogget, API.shared.lesPåNytt() { store.innlogget = true }
                FeiringLive.shared.start(token: { try? await API.shared.token() }, endret: { await RNBro.shared.sendTrykk(); await MacData.shared.lastOppgaver() })
                store.oppdaterSkjermlas()
                startNærhet()
                Varsler.shared.start()
                // Bilen: skjermen melder seg inn selv, uten at noen merker det
                Task { await Bilnøkkel.shared.meldInn() }
                while !Task.isCancelled {
                    await store.last()
                    await VeggSynk.shared.oppdater()
                    EgneWidgeter.shared.framme()
                    // Veggen hvert 30. s, ellers hvert minutt: telefonen får push om nye beskjeder (gk-hjem-08: før hvert 20. s).
                    try? await Task.sleep(for: .seconds(store.erVegg ? 30 : 60))
                }
            }
        }
    }

    /// Bluetooth hører bare veggskjermen på. Speilet på iPhone Duo åpnes med låseknappen.
    private func startNærhet() {
        Naerhet.shared.start(vegg: store.erFastVegg && store.innlogget, speil: store.speiler && store.innlogget, innlogget: store.innlogget)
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
            .navigationTitle("Hjem")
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
                .onSubmit { Task { await login() } }
        } footer: {
            Text("Bruk samme innlogging som i Gjøreliste.")
        }
        Section {
            Button {
                Task { await login() }
            } label: {
                HStack(spacing: 8) { Text("Logg inn").fontWeight(.semibold); if busy { ProgressView() } }
                    .frame(maxWidth: .infinity, minHeight: 32)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(email.isEmpty || password.isEmpty || busy)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())
        }
        if let feil { Section { Text(feil).foregroundStyle(.orange) } }
    }

    /// Ferdig innlogget: først nå lagres økta, og køene sendes
    private func inne(_ okt: SupabaseOkt) async {
        API.shared.taInn(okt)
        UserDefaults.standard.set(okt.email, forKey: "email")
        password = ""
        store.innlogget = true
        await store.last()
    }

    private func login() async {
        guard !email.isEmpty, !password.isEmpty else { return }
        busy = true
        defer { busy = false }
        let mail = email.trimmingCharacters(in: .whitespaces).lowercased()
        do {
            if let h = try await API.shared.signIn(email: mail, password: password) { password = ""; halv = h; return }
            UserDefaults.standard.set(mail, forKey: "email")
            store.innlogget = true
            await store.last()
        } catch {
            feil = hjemFeiltekst(error, innlogging: true)
        }
    }
}

// MARK: - Siri og Snarveier (design-review 30.11.2026)

/// «Legg melk på handlelista» / «Legg til på handlelista i Hjem».
struct LeggPaaHandlelistaIntent: AppIntent {
    static var title: LocalizedStringResource = "Legg på handlelista"
    static var description = IntentDescription("Legger en vare på handlelista i Hjem.")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Vare", requestValueDialog: "Hva skal på handlelista?")
    var vare: String

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let v = vare.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !v.isEmpty else { return .result(dialog: "Jeg fikk ikke med meg noen vare.") }
        await Store.shared.leggTil(v, liste: "handle", frist: nil)
        return .result(dialog: "La \(v) på handlelista.")
    }
}

/// «Husk … i Hjem»: noe dere må huske i dag.
struct HuskIntent: AppIntent {
    static var title: LocalizedStringResource = "Husk i dag"
    static var description = IntentDescription("Legger noe på huskelista for i dag i Hjem.")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Hva", requestValueDialog: "Hva skal dere huske?")
    var tekst: String

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let t = tekst.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return .result(dialog: "Jeg fikk ikke med meg noe å huske.") }
        await Store.shared.leggTil(t, liste: "huske", frist: Dato.idag)
        return .result(dialog: "Lagt på huskelista for i dag.")
    }
}

struct HjemShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: LeggPaaHandlelistaIntent(),
                    phrases: ["Legg til på handlelista i \(.applicationName)", "Handleliste i \(.applicationName)"],
                    shortTitle: "Legg på handlelista", systemImageName: "cart.badge.plus")
        AppShortcut(intent: HuskIntent(),
                    phrases: ["Husk i \(.applicationName)", "Legg til på huskelista i \(.applicationName)"],
                    shortTitle: "Husk i dag", systemImageName: "checklist")
    }
}

/// Den grønne helskjermen, men ikke når React Native viser sin egen plakat
private struct GronnFeiring: ViewModifier {
    @ObservedObject private var bro = RNBro.shared
    func body(content: Content) -> some View {
        content.overlay { if !bro.egenPlakat { Color.clear.allowsHitTesting(false).feiring() } }
    }
}
