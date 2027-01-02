import Felles
import SwiftUI
import AppKit

/// Budsjett for Mac (2.12.2026). Samme data og logikk som iPhone-appen (API, Store, Mellomlager, Ko deles),
/// men med Mac-skjermer: sidepanel, regneark-tabell, inspektør, menyer og hurtigtaster.
/// Sier fra FØR avslutningen (⌘Q) at appen avsluttes. `applicationShouldTerminate` kommer alltid før varselet
/// `willTerminate`, så skjemaene og Store vet at de må lagre rett i køen på disk (feiljakt 2026-12-22-ff-budsjett-1).
final class BudsjettAppDelegat: NSObject, NSApplicationDelegate {
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        Store.avslutter = true
        return .terminateNow
    }
}

@main
struct BudsjettMacApp: App {
    @NSApplicationDelegateAdaptor(BudsjettAppDelegat.self) private var delegat
    @StateObject var store = Store.delt

    init() { Krasjrapport.start(app: "budsjett"); Feillogg.tilgang = { try? await API.shared.token() } }

    var body: some Scene {
        WindowGroup("Budsjett", id: "hoved") {
            Group {
                if store.innlogget { Hovedvindu() } else { MacLogin() }
            }
            .environmentObject(store)
            .frame(minWidth: 900, minHeight: 560)
            // Feil som banner øverst med tjeneste, kode og «Prøv igjen», lagret i app_feil (designgjennomgangen 20.12.2026)
            .feilBanner(store)
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                // Planlagte føres også når appen blir aktiv igjen (gk-budsjett-10)
                // (ikke når oppstarten alt henter, eller forrige henting er under 30 s gammel – yt-budsjett-4)
                Task { await store.framkomst() }
            }
            // Det som venter på angre-tiden, sendes før appen avsluttes
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
                store.fullforVentende()
            }
        }
        .defaultSize(width: 1180, height: 760)
        .commands { BudsjettKommandoer(store: store) }

        Settings {
            MacInnstillinger()
                .environmentObject(store)
                .frame(width: 640, height: 520)
        }
    }
}

/// Meny-kommandoer og hurtigtaster. Visningene lytter på `Kommando`-varslene.
struct BudsjettKommandoer: Commands {
    @ObservedObject var store: Store

    var body: some Commands {
        CommandGroup(after: .newItem) {
            Button("Ny transaksjon") { Kommando.send(.nyTransaksjon) }
                .keyboardShortcut("n", modifiers: .command)
                .disabled(!store.innlogget)
        }
        CommandMenu("Budsjett") {
            Button("Forrige måned") { store.byttManed(-1) }
                .keyboardShortcut(.leftArrow, modifiers: [.command, .option])
            Button("Neste måned") { store.byttManed(1) }
                .keyboardShortcut(.rightArrow, modifiers: [.command, .option])
            Button("Denne måneden") { store.gaTilDenneManed() }
                .keyboardShortcut("t", modifiers: .command)
            Divider()
            Button("Hent fra banken nå") { Task { await store.synk() } }
                .keyboardShortcut("r", modifiers: [.command, .shift])
            Button("Oppdater") { Task { await store.last() } }
                .keyboardShortcut("r", modifiers: .command)
            Divider()
            Menu("Fordel automatisk") {
                Button("Dekk forbruk og fyll resten") { Task { await store.fordelSmart() } }
                Button("Spør Lokal KI") { Task { await store.fordelKI() } }
                Button("Fyll opp alle mål") { Task { await store.autoFordel("mal") } }
                Button("Som forrige måned") { Task { await store.autoFordel("forrige") } }
                Button("Det som ble brukt forrige måned") { Task { await store.autoFordel("brukt_forrige") } }
                Button("Snitt siste 12 måneder") { Task { await store.fordelSnitt12() } }
            }
            Button("Nullstill fordelingen") { Kommando.send(.nullstill) }
            Divider()
            Button("Budsjett") { Kommando.send(.gaTil("budsjett")) }.keyboardShortcut("1", modifiers: .command)
            Button("Til gjennomgang") { Kommando.send(.gaTil("gjennomgang")) }.keyboardShortcut("2", modifiers: .command)
            Button("Alle transaksjoner") { Kommando.send(.gaTil("alle")) }.keyboardShortcut("3", modifiers: .command)
            Button("Plan") { Kommando.send(.gaTil("plan")) }.keyboardShortcut("4", modifiers: .command)
        }
        CommandGroup(replacing: .help) {
            Button("Slik virker budsjettet") { Kommando.send(.omMetoden) }
        }
    }
}

enum Kommando: Equatable {
    case nyTransaksjon, nullstill, omMetoden
    case gaTil(String)

    static let navn = Notification.Name("BudsjettKommando")
    static func send(_ k: Kommando) { NotificationCenter.default.post(name: navn, object: nil, userInfo: ["k": k]) }
}

extension View {
    func paKommando(_ handling: @escaping (Kommando) -> Void) -> some View {
        onReceive(NotificationCenter.default.publisher(for: Kommando.navn)) { n in
            if let k = n.userInfo?["k"] as? Kommando { handling(k) }
        }
    }
}

// MARK: - Hovedvinduet

enum Seksjon: Hashable {
    case budsjett, gjennomgang, alle, plan
    case konto(String)

    var noekkel: String {
        switch self {
        case .budsjett: return "budsjett"
        case .gjennomgang: return "gjennomgang"
        case .alle: return "alle"
        case .plan: return "plan"
        case .konto(let id): return "konto:" + id
        }
    }
}

struct Hovedvindu: View {
    @Lager var store: Store
    @ObservedObject private var pc = PCBudsjett.shared
    @State private var valgt: Seksjon? = .budsjett
    @State private var nyTransaksjon = false
    @State private var visOm = false
    @State private var nyKonto = false
    @State private var kobleBank = false
    @State private var visSkjulte = false
    /// Banken som fornyes fra varselet nederst i sidemenyen
    @State private var forny: Kobling?

    private var kontoer: [Konto] { store.oversikt?.kontoer ?? [] }
    private var tilGjennomgang: Int { store.oversikt?.tilGjennomgang ?? 0 }

    var body: some View {
        NavigationSplitView {
            List(selection: $valgt) {
                Section {
                    Label("Budsjett", systemImage: "square.grid.2x2").tag(Seksjon.budsjett)
                    Label("Til gjennomgang", systemImage: "tray")
                        .badge(tilGjennomgang)
                        .tag(Seksjon.gjennomgang)
                    Label("Alle transaksjoner", systemImage: "list.bullet.rectangle").tag(Seksjon.alle)
                    Label("Plan", systemImage: "chart.line.uptrend.xyaxis").tag(Seksjon.plan)
                }
                if store.oversikt != nil { nettoformue }
                kontoSeksjon("I budsjettet", kontoer.filter { $0.pa_budsjett && $0.type != "kredittkort" })
                kontoSeksjon("Kredittkort", kontoer.filter { $0.pa_budsjett && $0.type == "kredittkort" })
                kontoSeksjon("Utenfor budsjettet", kontoer.filter { !$0.pa_budsjett })
            }
            .navigationSplitViewColumnWidth(min: 220, ideal: 250, max: 320)
            .safeAreaInset(edge: .bottom) {
                VStack(alignment: .leading, spacing: 2) {
                    bankvarsel
                    if pc.iBruk {
                        Text(pc.undertittel(synker: store.synker)).font(.caption).foregroundStyle(.secondary)
                        if !store.ko.isEmpty {
                            Text(store.ko.count == 1 ? "1 endring venter" : "\(store.ko.count) endringer venter").font(.caption)
                        }
                        if !pc.apen && !pc.henter { LaasOppKnapp() }
                    } else if let f = store.frakoblet {
                        Label(f == .distantPast ? "Uten nett – endringer venter" : "Uten nett – tall fra \(f.formatted(date: .abbreviated, time: .shortened))",
                              systemImage: "wifi.slash")
                            .font(.caption).foregroundStyle(.orange)
                    }
                    if let p = store.oversikt?.pengealder {
                        Text("Pengealder \(p) dager").font(.caption).foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)
            }
            .contextMenu {
                Button("Koble til bank") { kobleBank = true }
                Button("Legg til konto for hånd") { nyKonto = true }
            }
        } detail: {
            switch valgt ?? .budsjett {
            case .budsjett: MacBudsjett()
            case .gjennomgang: MacGjennomgang()
            case .alle: MacTransaksjoner(kontoId: nil)
            case .plan: MacPlan()
            case .konto(let id): MacTransaksjoner(kontoId: id).id(id)
            }
        }
        .task { await store.folgMed() }
        .modifier(PCLaas())
        .task {
            await store.last()
            await PlanlagteLager.shared.kjorForfalte(store)   // forslag 20.12.2026
            await store.hentSkjulteKontoer()   // fotnoten under Nettoformue
        }
        .sheet(isPresented: $nyTransaksjon) {
            MacTransaksjonEditor(eksisterende: nil, kontoId: valgtKonto).feilBannerIArk()
        }
        .sheet(isPresented: $visOm) { MacOmMetoden() }
        .sheet(isPresented: $nyKonto) { MacNyKonto().feilBannerIArk() }
        .sheet(isPresented: $kobleBank) { MacKobleBank(forhandsvalgt: nil).feilBannerIArk() }
        .sheet(item: $forny) { k in MacKobleBank(forhandsvalgt: k.aspsp).feilBannerIArk() }
        .sheet(isPresented: $visSkjulte) { MacSkjulteKontoer().feilBannerIArk() }
        // Nullstilling skjer med en gang, og angre-boblen legger beløpene tilbake (designgjennomgangen 20.12.2026)
        .angreBoble()
        .paKommando { k in
            switch k {
            case .nyTransaksjon: nyTransaksjon = true
            case .nullstill: Task { await store.nullstillMedAngre() }
            case .omMetoden: visOm = true
            case .gaTil(let s):
                switch s {
                case "gjennomgang": valgt = .gjennomgang
                case "alle": valgt = .alle
                case "plan": valgt = .plan
                default: valgt = .budsjett
                }
            }
        }
    }

    private var valgtKonto: String? {
        if case .konto(let id) = valgt { return id }
        return nil
    }

    /// Nettoformue over kontoene, med fotnoten om skjulte kontoer – som øverst i Kontoer på iPhone (likhetsregelen, 22.12.2026)
    private var nettoformue: some View {
        Section {
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text("Nettoformue")
                    Spacer()
                    Text(Fmt.belop(kontoer.reduce(0) { $0 + $1.saldo })).monospacedDigit().fontWeight(.semibold)
                }
                let n = store.skjulteKontoer.count
                if n > 0 {
                    Button { visSkjulte = true } label: {
                        Text(n == 1 ? "Uten 1 skjult konto" : "Uten \(n) skjulte kontoer").font(.callout).foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help("Viser de skjulte kontoene")
                }
            }
        }
    }

    /// Banktilgangen går ut innen sju dager eller er gått ut: fast linje med «Forny», samme grense som varseltrekanten
    /// på iPhone (likhetsregelen, 22.12.2026)
    @ViewBuilder
    private var bankvarsel: some View {
        ForEach((store.oversikt?.bankerSomMaFornyes ?? []).filter { !store.slettet.contains($0.id) }) { k in
            HStack(alignment: .firstTextBaseline) {
                Label(k.fornyTekst, systemImage: "exclamationmark.triangle")
                    .font(.callout).foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 6)
                Button("Forny") { forny = k }.controlSize(.small).help("Forny med BankID")
            }
            .padding(.bottom, 4)
        }
    }

    @ViewBuilder
    private func kontoSeksjon(_ tittel: String, _ liste: [Konto]) -> some View {
        if !liste.isEmpty {
            Section {
                ForEach(liste) { k in
                    HStack {
                        Label(k.navn, systemImage: k.ikon)
                        Spacer()
                        Text(Fmt.kolonne(k.saldo))
                            .monospacedDigit()
                            .foregroundStyle(k.saldo < -0.5 ? Color.orange : Color.secondary)
                    }
                    .tag(Seksjon.konto(k.id))
                }
            } header: {
                HStack {
                    Text(tittel)
                    Spacer()
                    Text(Fmt.kolonne(liste.reduce(0) { $0 + $1.saldo })).monospacedDigit()
                }
            }
        }
    }
}

// MARK: - Innlogging

struct MacLogin: View {
    @Lager var store: Store
    @State var email = UserDefaults.standard.string(forKey: "email") ?? ""
    @State var password = ""
    @State var busy = false
    @State var feil: String?
    /// Riktig passord, men koden fra Proton mangler (29.12.2026)
    @State private var halv: HalvInnlogging?

    var body: some View {
        Group {
            if let halv {
                Form { KodeDel(halv, tilbake: { self.halv = nil }) { await inne($0) } }
                    .formStyle(.grouped)
                    .frame(width: 380, height: 280)
            } else {
                felter
            }
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // Kontoen er kjent, men økta mangler koden: spør om den med en gang
        .onAppear { if halv == nil { halv = API.shared.venterPaKode } }
    }

    private var felter: some View {
        VStack(spacing: 18) {
            Image(systemName: "chart.bar.doc.horizontal")
                .font(.system(size: 52)).foregroundStyle(.tint)
            Text("Budsjett").font(.largeTitle.bold())
            PasskeyDel { await inne($0) }.frame(width: 340)
            Form {
                TextField("E-post", text: $email)
                    .textContentType(.username)
                SecureField("Passord", text: $password)
                    .textContentType(.password)
                    .onSubmit { Task { await login() } }
            }
            .formStyle(.grouped)
            .frame(width: 380)
            Button {
                Task { await login() }
            } label: {
                if busy { ProgressView().controlSize(.small) } else { Text("Logg inn").frame(width: 120) }
            }
            .keyboardShortcut(.defaultAction)
            .controlSize(.large)
            .disabled(email.isEmpty || password.isEmpty || busy)
            Text("Bruk samme innlogging som i Gjøreliste.").font(.footnote).foregroundStyle(.secondary)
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

// MARK: - Felles hjelpere (samme som i iPhone-appen)



struct MacOmMetoden: View {
    @Environment(\.dismiss) var dismiss
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Slik virker budsjettet").font(.title2.bold())
            Group {
                Text("**1. Gi hver krone en jobb.** Fordel pengene i «Klar til fordeling» ut på kategoriene til det står 0 kr.")
                Text("**2. Ta høyde for de store, sjeldne utgiftene.** Sett mål på kategoriene, så setter du av litt hver måned.")
                Text("**3. Juster underveis.** Bruker du for mye et sted, flytter du penger fra en annen kategori.")
                Text("**4. La pengene eldes.** Pengealderen viser hvor lenge pengene har ligget før de brukes. Målet er over 30 dager.")
                Text("Kortkjøp fra en kategori med dekning flytter pengene til kortets betalingskategori. Kjøp uten dekning blir oransje (ny gjeld). Overforbruk med kontanter trekkes fra Klar til fordeling neste måned.")
                    .foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            HStack { Spacer(); Button("Lukk") { dismiss() }.keyboardShortcut(.defaultAction) }
        }
        .padding(24)
        .frame(width: 520)
    }
}
