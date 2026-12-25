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
    @StateObject var store = Store()

    init() {
        Skjerm.forbered()
        if Skjerm.paa { DispatchQueue.main.async { Skjerm.apneVindu() } }
    }

    var body: some Scene {
        WindowGroup("Budsjett", id: "hoved") {
            Group {
                if Skjerm.paa { Color.clear } else if store.innlogget { Hovedvindu() } else { MacLogin() }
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
                Button("Dekk mål og forbruk") { Task { await store.fordelSmart() } }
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
    @EnvironmentObject var store: Store
    @State private var valgt: Seksjon? = Skjerm.seksjon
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
                    if let f = store.frakoblet {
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
    @EnvironmentObject var store: Store
    @State var email = UserDefaults.standard.string(forKey: "email") ?? ""
    @State var password = ""
    @State var busy = false
    @State var feil: String?

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "chart.bar.doc.horizontal")
                .font(.system(size: 52)).foregroundStyle(.tint)
            Text("Budsjett").font(.largeTitle.bold())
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
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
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

// MARK: - Skjermbilder (bare gren)
typealias J = [String: Any]

@MainActor
enum Skjerm {
    nonisolated static let raa = UserDefaults.standard.string(forKey: "skjermbilde") ?? ""
    nonisolated static var paa: Bool { !raa.isEmpty }
    nonisolated static let deler = raa.split(separator: "_").map(String.init)
    nonisolated static var navn: String { deler.first ?? "" }
    nonisolated static var side: Int { deler.count > 1 ? Int(deler[1]) ?? 1 : 1 }
    nonisolated static func er(_ n: String) -> Bool { navn == n }
    nonisolated static var tom: Bool { navn.hasSuffix("-tom") }
    nonisolated static var fane: String {
        if navn.hasPrefix("kontoer") { return "k" }
        if navn.hasPrefix("plan") && !navn.hasPrefix("planl") { return "p" }
        return "b"
    }

    static func forbered() {
        guard paa else { return }
        UserDefaults.standard.removePersistentDomain(forName: Bundle.main.bundleIdentifier ?? "")
        UserDefaults.standard.set(["nb-NO"], forKey: "AppleLanguages")
        UserDefaults.standard.set("nb_NO", forKey: "AppleLocale")
        Mellomlager.slettAlt(); BudsjettKo.slett()
        if er("budsjett-utennett") {
            Mellomlager.lagre(data("oversikt", [:]), "oversikt", ["maned": Fmt.iso(Date().forsteIManed)])
            Mellomlager.lagre(data("kategorier", [:]), "kategorier", [:])
            let b = try! JSONSerialization.data(withJSONObject: ["kategori_id": "k2", "maned": mnd(0), "belop": 2500.0] as J)
            BudsjettKo.skriv([BudsjettOp(handling: "fordel", body: b, maned: mnd(0)), BudsjettOp(handling: "fordel", body: b, maned: mnd(0))])
        }
    }

    // MARK: Svar i stedet for nett

    nonisolated static func svar(_ handling: String, _ body: J) async throws -> Data {
        if navn == "budsjett-utennett" { throw URLError(.notConnectedToInternet) }
        if navn == "budsjett-laster" { try await Task.sleep(for: .seconds(600)) }
        if navn == "framover-feil", handling == "prognose" { throw APIError.http(503, "{}") }
        if navn == "inntekter-feil", handling == "inntekter" { throw APIError.http(503, "{}") }
        if navn == "framtid-feil", handling == "prognose" { throw APIError.http(503, "{}") }
        if navn == "plan-feil", handling == "plan" || handling == "historikk" { throw APIError.http(503, "{}") }
        return data(handling, body)
    }

    nonisolated static func mnd(_ n: Int) -> String { Fmt.iso(Date().forsteIManed.leggTilManeder(n)) }
    nonisolated static func dag(_ n: Int) -> String { Fmt.iso(Date().addingTimeInterval(Double(n) * 86400)) }

    nonisolated static func data(_ handling: String, _ body: J) -> Data {
        let j: J
        switch handling {
        case "stempel": j = ["s": "1"]
        case "oversikt": j = oversikt(body["maned"] as? String ?? mnd(0))
        case "kategorier": j = kategorier()
        case "transaksjoner": j = ["transaksjoner": filtrer(body)]
        case "plan": j = plan()
        case "historikk": j = historikk()
        case "pengealder_historikk": j = ["alder": tom ? [J]() : (0..<18).map { ["maned": mnd($0 - 17), "dager": 12 + $0 * 2] as J }]
        case "planlagte": j = ["planlagte": tom ? [J]() : planlagte]
        case "planlagte_kjor": j = ["fort": 0]
        case "undergrupper": j = ["undergrupper": tom ? [J]() : undergrupper]
        case "regler": j = ["regler": tom ? [J]() : [
            ["id": "r1", "monster": "EKSEMPELBUTIKKEN", "kategori": "Dagligvarer"],
            ["id": "r2", "monster": "OPPDIKTET KAFFEBAR OG BAKERI AVDELING JERNBANETORGET", "kategori": "Kafé/restaurant"],
            ["id": "r3", "monster": "VIPPS*NAVN NAVNESEN", "kategori": "Gaver, bursdager og jul til hele familien"]] as [J]]
        case "skjulte_kontoer": j = ["kontoer": tom ? [J]() : [
            ["id": "a9", "navn": "Gammel konto", "type": "brukskonto", "pa_budsjett": false, "bank": "Eksempelbanken"],
            ["id": "a8", "navn": "Sparekonto med et veldig langt navn fra banken", "type": "sparekonto", "pa_budsjett": false, "bank": "Sparebanken Eksempelvik og Omegn"]] as [J]]
        case "banker": j = ["banker": [["navn": "Eksempelbanken", "land": "NO"], ["navn": "Oppdiktet Kort", "land": "NO", "beta": true, "maks_dager": 90],
                                       ["navn": "Sparebanken Eksempelvik, Omegn og Nabokommunene", "land": "NO", "maks_dager": 180]] as [J]]
        case "inntekter": j = inntekter()
        case "prognose": j = prognose(body["til"] as? String ?? mnd(12))
        case "prognose_historikk": j = ["rader": (1...12).map { ["id": "h\($0)", "navn": body["kategori_id"] == nil ? "Eksempelarbeidsgiver AS" as Any : NSNull(), "dato": mnd(-$0), "belop": 40000.0 + Double($0 * 317)] as J }]
        case "flytt_forslag": j = ["forslag": ["x0": "k7", "x3": "k9"]]
        default: j = ["ok": true, "id": "ny", "nye": 0, "koblinger": 0]
        }
        return try! JSONSerialization.data(withJSONObject: j)
    }

    nonisolated static func kat(_ id: String, _ navn: String, _ f: Double, _ a: Double, _ t: Double, _ e: J = [:]) -> J {
        (["id": id, "navn": navn, "fordelt": f, "aktivitet": a, "tilgjengelig": t] as J).merging(e) { $1 }
    }
    nonisolated static var grupper: [(String, String, [J])] {
        [("g1", "Faste kostnader", [
            kat("k1", "Husleie og felleskostnader til borettslaget", 11111, -11111, 0, ["mal_type": "manedlig", "mal_belop": 11111.0, "mal_behov": 0.0, "snitt12": 11111.0]),
            kat("k2", "Strøm", 2222, -1987, 235, ["mal_type": "manedlig", "mal_belop": 2500.0, "mal_behov": 278.0, "snitt12": 2104.0]),
            kat("k3", "Forsikring", 1234, 0, 4321, ["mal_type": "innen_dato", "mal_belop": 9999.0, "mal_dato": mnd(5), "mal_behov": 1135.0]),
            kat("k4", "Mobil og internett", 999, -1099, -100, ["snitt12": 1050.0]),
            kat("k13", "Studielån", 2345, 0, 2345)]),
         ("g2", "Variable kostnader", [
            kat("k5", "Dagligvarer", 7777, -8123, -346, ["snitt12": 7650.0, "notat": "Oppdiktet notat om at vi skal handle sjeldnere og større."]),
            kat("k6", "Reise og kollektiv", 1500, -432, 1068),
            kat("k7", "Kafé/restaurant", 800, -1234, -434, ["kreditt_over": 434.0]),
            kat("k8", "Klær", 0, 0, 0),
            kat("k14", "Diverse", 5000, -4321, 679, ["snitt12": 5432.0]),
            kat("k9", "Gaver, bursdager og jul til hele familien", 500, -250, 1750)]),
         ("g3", "Sparemål", [
            kat("k10", "Buffer", 3000, 0, 1234567, ["mal_type": "saldo", "mal_belop": 1500000.0, "mal_behov": 265433.0]),
            kat("k11", "Ferie", 2000, 0, 12345),
            kat("k15", "Trening", 499, -499, 0, ["mal_type": "manedlig", "mal_belop": 499.0, "mal_behov": 0.0])]),
         ("g4", "Kredittkortbetalinger", [
            kat("k12", "Eksempelkortet", 0, -3456, 3456, ["spesial": "kortbetaling", "kort_konto_id": "a3"])])]
    }
    nonisolated static func oversikt(_ m: String) -> J {
        if tom { return ["maned": m, "klar_til_fordeling": 0.0, "inntekt_maned": 0.0, "ukategorisert": 0, "ikke_godkjent": 0, "grupper": [J](), "kontoer": [J](), "koblinger": [J]()] }
        return ["maned": m, "klar_til_fordeling": er("budsjett-overfordelt") ? -12345.0 : 23456.0, "inntekt_maned": 45678.0, "ukategorisert": 3, "ikke_godkjent": 25, "til_gjennomgang": 26, "pengealder": 23,
                "grupper": grupper.enumerated().map { i, g in ["id": g.0, "navn": g.1, "sortering": i, "kategorier": g.2] as J },
                "kontoer": kontoer, "koblinger": koblinger] as J
    }
    nonisolated static var kontoer: [J] {
        let t = dag(0) + "T00:05:00.123456+00:00"   // seks desimaler, som databasen gir
        return [
            ["id": "a1", "navn": "Brukskonto", "type": "brukskonto", "pa_budsjett": true, "bank": "Eksempelbanken", "saldo": 23456.78, "saldo_bank": 23456.78, "saldo_tid": t, "koblet": true],
            ["id": "a2", "navn": "Sparekonto med et langt navn fra banken – Høyrente Pluss", "type": "sparekonto", "pa_budsjett": true, "bank": "Eksempelbanken", "saldo": 1234567.0, "saldo_bank": 1234500.0, "saldo_tid": t, "koblet": true],
            ["id": "a3", "navn": "Eksempelkortet", "type": "kredittkort", "pa_budsjett": true, "bank": "Oppdiktet Kort", "saldo": -3706.5, "koblet": true],
            ["id": "a4", "navn": "Boliglån", "type": "lan", "pa_budsjett": false, "bank": "Eksempelbanken", "saldo": -2345678.0],
            ["id": "a5", "navn": "Aksjefond", "type": "annet", "pa_budsjett": false, "saldo": 98765.0],
        ] as [J]
    }
    nonisolated static var koblinger: [J] {
        [["id": "b1", "aspsp": "Eksempelbanken", "status": "aktiv", "gyldig_til": dag(60) + "T10:00:00Z", "sist_synk": dag(0) + "T01:00:00Z"],
         ["id": "b2", "aspsp": "Oppdiktet Kort", "status": "aktiv", "gyldig_til": dag(3) + "T10:00:00Z", "sist_synk": dag(-4) + "T07:00:00Z", "feil": "503"],
         ["id": "b3", "aspsp": "Sparebanken Eksempelvik, Omegn og Nabokommunene", "status": "utlopt", "gyldig_til": dag(-3) + "T10:00:00Z", "sist_synk": dag(-4) + "T07:00:00Z"]] as [J]
    }
    nonisolated static func kategorier() -> J {
        if tom { return ["kategorier": [J](), "grupper": [J]()] }
        var k: [J] = [["id": "inn", "navn": "Inntekt", "gruppe_id": "g0", "gruppe": "Inntekt", "spesial": "inntekt", "skjult": false, "sortering": 0]]
        for g in grupper {
            for (i, r) in g.2.enumerated() {
                var n: J = ["id": r["id"]!, "navn": r["navn"]!, "gruppe_id": g.0, "gruppe": g.1, "skjult": false, "sortering": i]
                for f in ["spesial", "mal_type", "mal_belop", "mal_dato", "notat"] { if let v = r[f] { n[f] = v } }
                k.append(n)
            }
        }
        k.append(["id": "k20", "navn": "Sommerferie i Eksempelland", "gruppe_id": "g3", "gruppe": "Sparemål", "skjult": true, "sortering": 9])
        let g0: J = ["id": "g0", "navn": "Inntekt", "sortering": -1, "skjult": false]
        return ["kategorier": k, "grupper": [g0] + grupper.enumerated().map { i, g in ["id": g.0, "navn": g.1, "sortering": i, "skjult": false] as J }]
    }
    nonisolated static func tr(_ id: String, _ d: Int, _ belop: Double, _ motpart: String?, _ k: (String, String)?, _ godkjent: Bool = true, _ e: J = [:]) -> J {
        var t: J = ["id": id, "konto_id": "a1", "konto": "Brukskonto", "dato": dag(d), "belop": belop, "godkjent": godkjent, "kilde": "bank"]
        if let motpart { t["motpart"] = motpart }
        if let k { t["kategori_id"] = k.0; t["kategori"] = k.1 }
        return t.merging(e) { $1 }
    }
    nonisolated static var transaksjoner: [J] {
        let alt: [J] = [["id": "k5", "navn": "Dagligvarer"], ["id": "k9", "navn": "Gaver, bursdager og jul til hele familien"]]
        let lang = "Sparekonto med et langt navn fra banken – Høyrente Pluss"
        var t: [J] = [
            tr("t1", 0, -456.7, "Eksempelbutikken Sentrum", ("k14", "Diverse"), false, ["forslag": ["kilde": "regel", "alternativer": alt] as J, "detalj": "Kiosk og automat"]),
            tr("t2", 0, -89, "Oppdiktet Kaffebar og Bakeri Avdeling Jernbanetorget", ("k7", "Kafé/restaurant"), false, ["forslag": ["kilde": "ki", "ny_kategori": "Kaffe ute", "alternativer": alt] as J, "tekst": "KORTKJØP 24.12 OPPDIKTET KAFFEBAR OG BAKERI AVD JERNBANETORGET OSLO NOK 89,00"]),
            tr("t3", -1, -1234.5, "VIPPS*NAVN NAVNESEN", nil, false, ["tekst": "Vipps-betaling uten kategori, med en lang banktekst som forklarer lite"]),
            tr("t9", -1, -123456.7, nil, nil, false, ["tekst": "GIRO 1234567890 REF 00012345678901234567890"]),
            tr("t10", -2, -250, "Oppdiktet Bokhandel", ("k9", "Gaver, bursdager og jul til hele familien"), false, ["forslag": ["kilde": "ki", "alternativer": alt] as J, "detalj": "Bøker og leker til tantebarn"]),
            tr("t4", -1, 45678, "Eksempelarbeidsgiver AS", ("inn", "Inntekt"), true, ["notat": "Lønn"]),
            tr("t5", -2, -11111, "Eksempelvik Borettslag", ("k1", "Husleie og felleskostnader til borettslaget"), true, ["avstemt": true]),
            tr("t6", -3, -3000, nil, nil, true, ["overforing_konto_id": "a2", "overforing_konto": lang]),
            tr("t7", -3, -2345, "Oppdiktet Varehus", nil, true, ["deler": [["id": "d1", "kategori_id": "k8", "belop": -1345.0, "notat": "Jakke"], ["id": "d2", "kategori_id": "k9", "belop": -1000.0]] as [J]]),
            tr("t8", -4, -199, "Strømmetjeneste Eksempel", ("k4", "Mobil og internett"), true, ["konto_id": "a3", "konto": "Eksempelkortet", "kilde": "manuell"]),
        ]
        let b = ["Eksempelbutikken", "Oppdiktet Bensin og Bilvask Eksempelvik Nord Avdeling 1234", "Kiosk Eksempel", "Apotek Oppdiktet"]
        for i in 0..<40 { t.append(tr("x\(i)", -1 - i * 2, i % 9 == 8 ? 120 : -Double(100 + i * 337), b[i % 4], ("k5", "Dagligvarer"), i % 3 != 1)) }
        return t
    }
    nonisolated static func filtrer(_ f: J) -> [J] {
        if tom { return [] }
        var l = transaksjoner
        if let k = f["konto_id"] as? String { l = l.filter { $0["konto_id"] as? String == k } }
        if let k = f["kategori_id"] as? String { l = l.filter { t in t["kategori_id"] as? String == k || (t["deler"] as? [J] ?? []).contains { $0["kategori_id"] as? String == k } } }
        if let m = f["maned"] as? String { l = l.filter { ($0["dato"] as! String).hasPrefix(m.prefix(7)) } }
        if let d = f["for_dato"] as? String { l = l.filter { ($0["dato"] as! String) < d } }
        if f["ikke_godkjent"] as? Bool == true { l = l.filter { $0["godkjent"] as? Bool == false } }
        if f["ukategorisert"] as? Bool == true { l = l.filter { $0["kategori_id"] == nil && $0["overforing_konto_id"] == nil && $0["deler"] == nil } }
        return l.sorted { ($0["dato"] as! String) > ($1["dato"] as! String) }
    }
    nonisolated static func plan() -> J {
        if tom { return ["snitt": [J](), "gjeld": [J](), "mal": [J]()] }
        var s: [J] = [["id": "inn", "navn": "Inntekt", "spesial": "inntekt", "snitt_mnd": -45678.0]]
        for g in grupper { for k in g.2 { if let v = k["snitt12"] as? Double { s.append(["id": k["id"]!, "navn": k["navn"]!, "gruppe": g.1, "snitt_mnd": v]) } } }
        return ["snitt": s,
                "gjeld": [["id": "a4", "navn": "Boliglån", "type": "lan", "rente": 5.5, "saldo": -2345678.0], ["id": "a3", "navn": "Eksempelkortet", "type": "kredittkort", "saldo": -3706.5],
                          ["id": "a6", "navn": "Forbrukslån hos Oppdiktet Kredittbank Norge", "type": "lan", "rente": 14.25, "saldo": -87654.0]] as [J],
                "mal": [["id": "l1", "navn": "Ny bil om tre år, brukt elbil med hengerfeste", "type": "sparing", "malbelop": 2500000.0, "dato": mnd(36), "konto_id": "a2", "notat": "Oppdiktet mål", "ferdig": false],
                        ["id": "l3", "navn": "Oppussing", "type": "sparing", "malbelop": 80000.0, "ferdig": false],
                        ["id": "l2", "navn": "Buffer", "type": "sparing", "malbelop": 60000.0, "kategori_id": "k10", "ferdig": true]] as [J]]
    }
    nonisolated static func historikk() -> J {
        if tom { return ["maneder": [String](), "utgifter": [J](), "inntekt": [J](), "nettoformue": [J]()] }
        var u: [J] = [], n: [J] = [], f: [J] = [], m: [String] = []
        for i in 0..<18 {
            let d = mnd(i - 17); m.append(d)
            var j = 0
            for g in grupper where g.0 != "g4" { for k in g.2 { j += 1; u.append(["maned": d, "kategori_id": k["id"]!, "kategori": k["navn"]!, "gruppe": g.1, "sum": Double(400 * j + (i * 317 * j) % 1500)]) } }
            n.append(["maned": d, "hvem": "Person A", "sum": 45678.0]); n.append(["maned": d, "hvem": "Annet", "sum": Double((i % 4) * 1500)])
            f.append(["maned": d, "sum": Double(-1200000 + i * 15000)])
        }
        return ["maneder": m, "utgifter": u, "inntekt": n, "nettoformue": f]
    }
    nonisolated static var planlagte: [J] {
        [["id": "p1", "konto_id": "a1", "belop": -11111.0, "motpart": "Eksempelvik Borettslag", "kategori_id": "k1", "neste": dag(12), "gjentakelse": "manedlig"],
         ["id": "p2", "konto_id": "a1", "belop": -9999.0, "motpart": "Oppdiktet Forsikring – årlig premie for hus, bil og reise samlet", "kategori_id": "k3", "notat": "Sjekk prisen før fornyelse", "neste": dag(400), "gjentakelse": "arlig"],
         ["id": "p3", "konto_id": "a1", "belop": 45678.0, "motpart": "Eksempelarbeidsgiver AS", "kategori_id": "inn", "neste": dag(18), "gjentakelse": "manedlig"]] as [J]
    }
    nonisolated static var undergrupper: [J] {
        [["detalj": "Kiosk og automat", "antall": 41, "sum": 7650.0, "snitt_mnd": 750.0], ["detalj": "Husholdningsartikler, vaskemidler og småting til kjøkkenet", "antall": 6, "sum": 123543.0, "snitt_mnd": 10295.0], ["detalj": "Annet", "antall": 1, "sum": 99.0]] as [J]
    }
    nonisolated static func inntekter() -> J {
        if tom { return ["mottatt": [J](), "ikke_med": [J](), "ventes": [J]()] }
        return ["mottatt": [["id": "i1", "navn": "Eksempelarbeidsgiver AS", "dato": dag(-13), "belop": 45678.0, "fast": true], ["id": "i2", "navn": "Oppdiktet Skatteetat", "dato": dag(-15), "belop": 1234.0, "fast": false]] as [J],
                "ikke_med": [["id": "i3", "navn": "Tilbakebetaling fra Oppdiktet Treningssenter Avdeling Sentrum", "dato": dag(-5), "belop": 449.0, "fast": false]] as [J],
                "ventes": er("budsjett-venter") ? [["navn": "Eksempelarbeidsgiver Kommunale Tjenester AS", "dag": 28, "belop": 31234.0] as J] : [J]()]
    }
    nonisolated static func prognose(_ til: String) -> J {
        var r: [J] = [], samlet = 23456.0
        for i in 1...12 {
            let m = mnd(i); if m > til { break }
            let ut = i == 6 ? 52345.0 : 38123.0; samlet += 45678 - ut
            var p: [J] = []
            for g in grupper where g.0 != "g4" { for (n, k) in g.2.enumerated() {
                p.append(["kan_angres": er("framtid-angre") && g.0 == "g1" && n == 1, "id": k["id"]!, "navn": k["navn"]!, "gruppe": g.1, "belop": (k["snitt12"] as? Double) ?? (k["fordelt"] as! Double), "kilde": ["snitt", "mal", "endret", "videre"][n % 4],
                          "mal_belop": g.0 == "g3" ? 1500000.0 as Any : NSNull(), "spart": g.0 == "g3" ? 1237567.0 as Any : NSNull()])
            } }
            r.append(["inn_kan_angres": er("framtid-angre"), "maned": m, "inn": 45678.0, "inn_endret": i == 1 && !er("framtid-angre"), "inn_videre": i > 1, "ut": ut, "til_overs": 45678 - ut, "samlet": samlet, "poster": p])
        }
        return ["maneder": r]
    }
}


@MainActor
enum SkjermProve {
    static func tegn(etter sekunder: Double = 3) {
        NSApp.setActivationPolicy(.accessory)
        for v in NSApp.windows { v.setFrameOrigin(NSPoint(x: -20000, y: -20000)) }
        DispatchQueue.main.asyncAfter(deadline: .now() + sekunder) {
            let ut = ProcessInfo.processInfo.environment["SKJERM_UT"] ?? NSTemporaryDirectory() + "skjerm"
            var nr = 0
            for v in NSApp.windows where v.isVisible {
                guard let flate = v.contentView?.superview ?? v.contentView,
                      let bilde = flate.bitmapImageRepForCachingDisplay(in: flate.bounds) else { continue }
                flate.cacheDisplay(in: flate.bounds, to: bilde)
                try? bilde.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(ut)-\(nr).png"))
                nr += 1
            }
            exit(0)
        }
    }
}

// BARE i grenen skjermbilder-mac/budsjett
@MainActor
extension Skjerm {
    static var seksjon: Seksjon {
        switch navn {
        case "gjennomgang": return .gjennomgang
        case "alle": return .alle
        case "konto": return .konto("a1")
        case let n where n.hasPrefix("plan") && !n.hasPrefix("planl"): return .plan
        default: return .budsjett
        }
    }
    static var storrelse: NSSize {
        switch navn {
        case let n where n.hasPrefix("innst-"): return NSSize(width: 640, height: 520)
        case let n where n.hasPrefix("transaksjon") || n == "ny-transaksjon": return NSSize(width: 560, height: 560)
        case "gjeld-bolig": return NSSize(width: 520, height: 560)
        case "inntekter", "inntekter-feil", "framover", "framover-feil": return NSSize(width: 480, height: 620)
        case "nytt-mal", "endre-mal", "planlagt", "skjulte", "koble-bank", "ny-konto", "om-metoden": return NSSize(width: 520, height: 560)
        default: return NSSize(width: 1180, height: 760)
        }
    }
    /// Eget vindu: scenen til appen åpnes ikke når den startes fra byggetjenesten
    static func apneVindu() {
        NSApplication.shared.setActivationPolicy(.accessory)
        let egne = NSApplication.shared.windows.count
        NSApplication.shared.windows.forEach { $0.orderOut(nil) }
        let s = storrelse
        let c = NSHostingController(rootView: MacSkjermtest().environmentObject(Store()).frame(width: s.width, height: s.height))
        c.sceneBridgingOptions = [.toolbars, .title]
        let w = NSWindow(contentViewController: c)
        w.styleMask = [.titled, .closable, .resizable]
        w.isReleasedWhenClosed = false
        w.setContentSize(s)
        w.setFrameOrigin(NSPoint(x: -20000, y: -20000))
        w.orderFrontRegardless()
        vindu = w
        FileHandle.standardError.write(Data("vinduer fra appen: \(egne)\n".utf8))
    }
    static var vindu: NSWindow?
    static func tegnVindu() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
            let ut = ProcessInfo.processInfo.environment["SKJERM_UT"] ?? NSTemporaryDirectory() + "skjerm"
            if let w = vindu, let flate = w.contentView?.superview ?? w.contentView,
               let bilde = flate.bitmapImageRepForCachingDisplay(in: flate.bounds) {
                flate.cacheDisplay(in: flate.bounds, to: bilde)
                try? bilde.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(ut)-0.png"))
            }
            exit(0)
        }
    }
    static var innstFane: String { navn.hasPrefix("innst-") ? String(navn.dropFirst(6).split(separator: "-").first ?? "") : "" }
}

struct MacSkjermtest: View {
    @EnvironmentObject var store: Store
    @State private var klar = false

    private func trans(_ id: String) -> Transaksjon {
        let d = try! JSONSerialization.data(withJSONObject: Skjerm.transaksjoner.first { $0["id"] as? String == id }!)
        return try! JSONDecoder().decode(Transaksjon.self, from: d)
    }
    private func hent<T: Decodable>(_ t: T.Type, _ h: String) -> T { try! JSONDecoder().decode(T.self, from: Skjerm.data(h, [:])) }

    var body: some View {
        Group { if klar { skjerm } else { Color.clear } }
            .environment(\.locale, Locale(identifier: "nb_NO"))
            .task {
                if Skjerm.navn.hasPrefix("framtid") { store.maned = Date().forsteIManed.leggTilManeder(1) } else { store.maned = Date().forsteIManed }
                await store.last()
                await store.hentSkjulteKontoer()
                klar = true
                if Skjerm.er("innst-kategorier") {
                    try? await Task.sleep(for: .seconds(0.6))
                    store.tilbyAngre("Sommerferie i Eksempelland skjult")
                }
                Skjerm.tegnVindu()
            }
    }

    @ViewBuilder private var skjerm: some View {
        switch Skjerm.navn {
        case "logg-inn": MacLogin()
        case let n where n.hasPrefix("innst-"): MacInnstillinger().frame(width: 640, height: 520)
        case "ny-transaksjon": MacTransaksjonEditor(eksisterende: nil, kontoId: "a1").feilBannerIArk()
        case "transaksjon": MacTransaksjonEditor(eksisterende: trans("t2"), kontoId: "a1").feilBannerIArk()
        case "transaksjon-bank": MacTransaksjonEditor(eksisterende: trans("t5"), kontoId: "a1").feilBannerIArk()
        case "transaksjon-manuell": MacTransaksjonEditor(eksisterende: trans("t8"), kontoId: "a3").feilBannerIArk()
        case "transaksjon-delt": MacTransaksjonEditor(eksisterende: trans("t7"), kontoId: "a1").feilBannerIArk()
        case "transaksjon-delt-mangler": MacTransaksjonEditor(eksisterende: { var t = trans("t7"); t.deler?[1].kategori_id = nil; return t }(), kontoId: "a1").feilBannerIArk()
        case "gjeld-bolig": NavigationStack { GjeldView(gjeld: hent(Plan.self, "plan").gjeld[0]) }.frame(width: 520, height: 560)
        case "nytt-mal": MacLangtidsmal(mal: nil).feilBannerIArk()
        case "endre-mal": MacLangtidsmal(mal: hent(Plan.self, "plan").mal[0]).feilBannerIArk()
        case "inntekter", "inntekter-feil": NavigationStack { InntekterView(maned: store.maned) }.frame(width: 480, height: 620).angreBoble().feilBannerIArk()
        case "framover", "framover-feil": NavigationStack { FramoverView() }.frame(width: 480, height: 620).feilBannerIArk()
        case "inn-ut": NavigationStack { InntektMotUtgiftView() }.frame(width: 600, height: 600)
        case "planlagt": MacPlanlagtEditor(planlagt: hent(PlanlagtListe.self, "planlagte").planlagte[1]).feilBannerIArk()
        case "skjulte": MacSkjulteKontoer().feilBannerIArk()
        case "koble-bank": MacKobleBank(forhandsvalgt: nil).feilBannerIArk()
        case "ny-konto": MacNyKonto().feilBannerIArk()
        case "om-metoden": MacOmMetoden()
        default: Hovedvindu().frame(width: 1180, height: 760).feilBanner(store)
        }
    }
}
