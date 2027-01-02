import SwiftUI
import Felles
import AuthenticationServices
import CryptoKit
import UniformTypeIdentifiers
#if os(macOS)
import AppKit
#else
import UIKit
#endif

// MARK: - Budsjettet på PC-en (skisse A, Tor 1.1.2027)
//
// Uten adresse til PC-en virker appen som før. Med adresse settes nøkkelen opp på PC-en (reservekoden vises én gang).
// Budsjettkallene går til PC-en først når den svarer «klar», altså etter at tallene er flyttet og kontrollert.
// Nøkkelen kommer fra Tors passkey (PRF), sendes bare for å låse opp og lagres aldri.
// Låst eller uten kontakt meldes som «ikke sendt», så lageret på enheten og køen virker som uten nett.

private struct PCOppsett: Codable {
    var adresse: String
    var passkey: Data?
    var iBruk = false
}

struct Reservekode: Identifiable {
    let kode: String
    var id: String { kode }
}

private struct PCStatus: Decodable {
    var finnes: Bool
    var klar: Bool
    var sist_hentet: String?
}

private struct PCOkt: Decodable {
    var okt: String?
    var laas_etter_min: Int
    /// Reservekoden, så lenge PC-en ikke har fått vite at den er lagret
    var kode: String?
    /// «slettet» eller «ligger»: banknøkkelen er lagt inn i hvelvet, og slik gikk det med fila
    var banknokkel: String?
}

private struct PCFlytting: Decodable { var stemmer: Bool }

#if os(iOS)
/// Windows-appen ber om å slippe inn: navnet på PC-en og koden som står på skjermen der
struct PCParing: Decodable, Equatable {
    var id: String
    var kode: String
    var navn: String
}

private struct PCVenter: Decodable { var venter: PCParing? }
#endif

@MainActor
final class PCBudsjett: ObservableObject {
    static let shared = PCBudsjett()
    static let tider = [15, 30, 60, 120, 240]
    private static let ring = SynketNokkelring(tjeneste: "no.sparhell.budsjett.pc")
    private static let salt = Data("budsjett-lokal/v1".utf8)

    @Published private var oppsett: PCOppsett?
    @Published private(set) var apen = false
    /// Passkeyarket er oppe, eller PC-en spørres
    @Published private(set) var jobber = false
    @Published private(set) var henter = false
    /// Øker når Tor ber om å låse opp (knappen, dra for å hente); `PCLaas` viser arket
    @Published var onsket = 0
    @Published var reservekode: Reservekode?
    @Published private(set) var banknokkel: String?
    @Published private(set) var kodeLagret = false
    /// Øker etter opplåsing med reservekoden; `PCLaas` kobler til passkeyen på nytt
    @Published private(set) var nyPasskeyOnsket = 0
    /// Svaret på flyttingen: stemmer antall og summer?
    @Published private(set) var flyttet: Bool?
    @Published private(set) var laasEtter = 60
    @Published private(set) var finnes: Bool?
    #if os(iOS)
    @Published private(set) var paring: PCParing?
    #endif
    @Published private(set) var sistHentet = UserDefaults.standard.object(forKey: "pcSistHentet") as? Date
    private var okt: String?
    /// Arket kommer av seg selv bare én gang til appen har vært borte, eller til det er låst opp
    private var spurtSelv = false
    private let nett = URLSession(configuration: .ephemeral)

    private init() { les() }

    var adresse: String { oppsett?.adresse ?? "" }
    var iBruk: Bool { oppsett?.iBruk ?? false }

    /// Oppsettet følger med mellom enhetene gjennom iCloud-nøkkelringen
    private func les() {
        let ny = Self.ring.les("oppsett").flatMap { try? JSONDecoder().decode(PCOppsett.self, from: $0) }
        if ny?.adresse != oppsett?.adresse { okt = nil; apen = false; finnes = nil }
        oppsett = ny
    }

    private func lagre(_ ny: PCOppsett?) {
        oppsett = ny
        Self.ring.lagre(ny.flatMap { try? JSONEncoder().encode($0) }, "oppsett")
    }

    /// false når teksten ikke er en adresse til en av Tors egne maskiner. Tom tekst fjerner oppsettet.
    func settAdresse(_ tekst: String) -> Bool {
        var t = tekst.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        while t.hasSuffix("/") { t.removeLast() }
        if t.isEmpty {
            if oppsett != nil { lagre(nil); okt = nil; apen = false; finnes = nil }
            return true
        }
        if !t.contains("://") { t = "https://" + t }
        guard Tailnett.godkjent(t) != nil else { return false }
        guard t != oppsett?.adresse else { return true }
        var ny = oppsett ?? PCOppsett(adresse: t)
        ny.adresse = t
        okt = nil; apen = false; finnes = nil
        lagre(ny)
        return true
    }

    // MARK: Nettet

    private func send(_ sti: String, kropp: Data? = nil, frist: TimeInterval = 10) async throws -> (Int, Data) {
        guard let url = Tailnett.godkjent(adresse) else { throw URLError(.cannotConnectToHost) }
        var r = URLRequest(url: url.appendingPathComponent(sti))
        r.timeoutInterval = frist
        if let kropp {
            r.httpMethod = "POST"
            r.httpBody = kropp
            r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        if let okt { r.setValue("Bearer \(okt)", forHTTPHeaderField: "Authorization") }
        let (data, svar) = try await nett.data(for: r, delegate: Tailnett.IngenVideresending())
        return ((svar as? HTTPURLResponse)?.statusCode ?? 0, data)
    }

    private var ikkeKlar: (tid: Date, adresse: String)?

    /// Skal kallet til PC-en? Er PC-en satt opp, går appen bare til skyen når PC-en selv har svart at den ikke har
    /// tallene ennå. Uten kontakt er appen frakoblet – den går aldri til skyen (Tor 1.1.2027).
    func viaPC() async throws -> Bool {
        les()   // adressen kan være fjernet eller endret på en annen enhet
        guard oppsett != nil else { return false }
        if iBruk { return true }
        if let i = ikkeKlar, i.adresse == adresse, Date().timeIntervalSince(i.tid) < 15 { return false }
        let klar: Bool
        do { klar = try await status().klar }
        catch let e as URLError { throw e }
        catch { throw URLError(.cannotConnectToHost) }
        if !klar { ikkeKlar = (Date(), adresse) }
        return klar
    }

    /// Budsjettkallene når tallene ligger på PC-en. Samme svar som fra skyen.
    func kall(_ kropp: Data, langsom: Bool) async throws -> Data {
        guard okt != nil else { throw URLError(.cannotConnectToHost) }
        let (kode, data) = try await send("budsjett", kropp: kropp, frist: langsom ? 90 : 20)
        if kode == 401 { okt = nil; apen = false; throw URLError(.cannotConnectToHost) }
        guard (200..<300).contains(kode) else { throw APIError.http(kode, String(data: data, encoding: .utf8) ?? "") }
        return data
    }

    private func status() async throws -> PCStatus {
        let (kode, data) = try await send("status")
        guard kode == 200 else { throw APIError.http(kode, "") }
        let s = try JSONDecoder().decode(PCStatus.self, from: data)
        finnes = s.finnes
        if let t = Fmt.datoFraTid(s.sist_hentet) {
            sistHentet = t
            UserDefaults.standard.set(t, forKey: "pcSistHentet")
        }
        // Først «klar» tar PC-en over. Går aldri av seg selv tilbake til skyen.
        if s.klar, var o = oppsett, !o.iBruk { o.iBruk = true; lagre(o) }
        return s
    }

    // MARK: Passkey

    private func passkey(_ styrer: AuthorizationController) async throws -> Data {
        var tilfeldig = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, tilfeldig.count, &tilfeldig)
        let s = ASAuthorizationPlatformPublicKeyCredentialProvider(relyingPartyIdentifier: Supabase.passkeySted)
            .createCredentialAssertionRequest(challenge: Data(tilfeldig))
        s.userVerificationPreference = .required
        // Samme passkey hver gang: en annen gir en annen nøkkel
        if let id = oppsett?.passkey { s.allowedCredentials = [ASAuthorizationPlatformPublicKeyCredentialDescriptor(credentialID: id)] }
        s.prf = .inputValues(ASAuthorizationPublicKeyCredentialPRFAssertionInput.InputValues(saltInput1: Self.salt))
        guard case .passkeyAssertion(let a) = try await styrer.performRequest(s), let prf = a.prf else { throw Passkeyfeil() }
        if var o = oppsett, o.passkey == nil { o.passkey = a.credentialID; lagre(o) }
        return prf.first.withUnsafeBytes { Data($0) }
    }

    private struct Passkeyfeil: Error {}

    private func apne(_ sti: String, _ styrer: AuthorizationController) async throws -> PCOkt? {
        let hemmelighet = try await passkey(styrer)
        let kropp = try JSONSerialization.data(withJSONObject: ["hemmelighet": hemmelighet.base64EncodedString()])
        okt = nil
        let (kode, data) = try await send(sti, kropp: kropp, frist: 30)
        if kode == 401, var o = oppsett { o.passkey = nil; lagre(o) }   // feil passkey valgt: la Tor velge på nytt
        guard kode == 200 else { throw APIError.http(kode, String(data: data, encoding: .utf8) ?? "") }
        let svar = try JSONDecoder().decode(PCOkt.self, from: data)
        inne(svar)
        return svar
    }

    private func inne(_ svar: PCOkt) {
        okt = svar.okt; apen = true; laasEtter = svar.laas_etter_min; spurtSelv = false
        kodeLagret = svar.kode == nil
        reservekode = svar.kode.map(Reservekode.init)
        banknokkel = svar.banknokkel
    }

    private func meld(_ e: Error, _ store: Store) {
        if e is CancellationError || (e as? ASAuthorizationError)?.code == .canceled { return }
        if let u = e as? URLError {
            if u.code == .cancelled { return }
            store.settFeil("Får ikke kontakt med PC-en", kode: "Budsjett på PC-en · feil \(u.code.rawValue)")
        } else if let a = e as? APIError, case .http(let kode, _) = a {
            store.settFeil(kode == 401 ? "Passkeyen passer ikke til budsjettet på PC-en" : "PC-en svarte med en feil",
                           kode: "Budsjett på PC-en · feil \(kode)")
        } else {
            store.settFeil("Passkeyen kunne ikke brukes", kode: "Passkey · feil \((e as NSError).code)", detaljer: String(describing: e))
        }
        store.provIgjen = { [weak self] in self?.onsket += 1 }
    }

    // MARK: Flyten

    /// Appen kom fram: er PC-en i bruk og låst, kommer arket av seg selv
    func framme(_ styrer: AuthorizationController, _ store: Store) async {
        guard !jobber else { return }
        les()
        guard oppsett != nil, store.innlogget else { return }
        do {
            _ = try await status()
        } catch {
            if iBruk { meld(error, store) }
            return
        }
        guard iBruk else { return }
        if okt != nil, let (kode, _) = try? await send("sjekk", kropp: Data("{}".utf8)), kode == 200 {
            apen = true
            #if os(iOS)
            await sjekkParing()
            #endif
            return
        }
        okt = nil; apen = false
        guard !spurtSelv, !jobber else { return }
        spurtSelv = true
        await laasOpp(styrer, store)
    }

    /// Appen gikk i bakgrunnen: neste gang kommer arket av seg selv igjen
    func borte() { if !jobber { spurtSelv = false } }

    func laasOpp(_ styrer: AuthorizationController, _ store: Store) async {
        // Før flyttingen kan det også låses opp, for å lagre reservekoden og flytte tallene
        guard iBruk || finnes == true, !jobber else { return }
        jobber = true
        defer { jobber = false }
        do {
            _ = try await apne("laas-opp", styrer)
            store.feil = nil
            #if os(iOS)
            await sjekkParing()   // kortet skal komme med en gang, før tallene er hentet
            #endif
            try await hentAlt(store)
        } catch { meld(error, store) }
    }

    private func hentAlt(_ store: Store) async throws {
        guard iBruk else { return }
        henter = true
        defer { henter = false }
        await store.sendKo()
        await store.last()
        await store.synk()
        _ = try await status()
    }

    // MARK: Reservekoden og flyttingen

    /// Svarer med feilteksten arket skal vise, eller nil når det er låst opp
    func laasOppMedKode(_ kode: String) async -> String? {
        guard !jobber else { return "Vent litt og prøv igjen" }
        jobber = true
        defer { jobber = false }
        do {
            let kropp = try JSONSerialization.data(withJSONObject: ["kode": kode])
            okt = nil
            let (status, data) = try await send("laas-opp-kode", kropp: kropp, frist: 30)
            if status == 401 { return "Koden stemmer ikke" }
            guard status == 200 else { return "PC-en svarte med feil \(status)" }
            inne(try JSONDecoder().decode(PCOkt.self, from: data))
            nyPasskeyOnsket += 1
            return nil
        } catch {
            return "Får ikke kontakt med PC-en"
        }
    }

    func kobleNyPasskey(_ styrer: AuthorizationController, _ store: Store) async {
        jobber = true
        defer { jobber = false }
        let forrige = oppsett?.passkey
        do {
            try await Task.sleep(for: .milliseconds(700))   // kodearket skal være nede først
            if var o = oppsett { o.passkey = nil; lagre(o) }
            let h = try await passkey(styrer)
            let kropp = try JSONSerialization.data(withJSONObject: ["hemmelighet": h.base64EncodedString()])
            let (kode, _) = try await send("ny-passkey", kropp: kropp, frist: 30)
            guard kode == 200 else { throw APIError.http(kode, "") }
        } catch {
            if var o = oppsett { o.passkey = forrige; lagre(o) }
            meld(error, store)
        }
        do { try await hentAlt(store) } catch { meld(error, store) }
    }

    func bekreftKode(_ store: Store) async {
        do {
            let (kode, _) = try await send("kode-lagret", kropp: Data("{}".utf8))
            guard kode == 200 else { throw APIError.http(kode, "") }
            kodeLagret = true
        } catch { meld(error, store) }
    }

    /// Kopierer alt fra skyen til PC-en med Tors egen innlogging. Skyen slettes ikke.
    func flytt(_ store: Store) async {
        guard apen, kodeLagret, !iBruk, !jobber else { return }
        jobber = true
        defer { jobber = false }
        flyttet = nil
        await store.sendKo()
        guard store.ko.isEmpty else {
            store.settFeil("Endringer venter på å bli sendt. Prøv igjen når de er sendt", kode: "Flytting · kø")
            return
        }
        let alt: Data
        do {
            alt = try await API.shared.kall("eksport")
        } catch {
            store.settFeil("Fikk ikke hentet tallene fra skyen", kode: "Flytting · sky", detaljer: norskFeil(error))
            return
        }
        do {
            let (kode, data) = try await send("flytt", kropp: alt, frist: 180)
            guard kode == 200 else { throw APIError.http(kode, "") }
            let svar = try JSONDecoder().decode(PCFlytting.self, from: data)
            flyttet = svar.stemmer
            if svar.stemmer {
                _ = try await status()
                await store.last()
            }
        } catch { meld(error, store) }
    }

    /// Første gang, etter at adressen er skrevet inn: nøkkelen lages på PC-en og reservekoden vises
    func settOpp(_ styrer: AuthorizationController, _ store: Store) async {
        guard oppsett != nil, !jobber else { return }
        jobber = true
        do {
            let s = try await status()
            if !s.finnes, let svar = try await apne("opprett", styrer) {
                finnes = true
                reservekode = svar.kode.map(Reservekode.init)
            }
            jobber = false
            if iBruk, !apen { await laasOpp(styrer, store) }
        } catch {
            jobber = false
            meld(error, store)
        }
    }

    func settLaasetid(_ min: Int, _ store: Store) async {
        do {
            let kropp = try JSONSerialization.data(withJSONObject: ["min": min])
            let (kode, _) = try await send("laasetid", kropp: kropp)
            guard kode == 200 else { throw APIError.http(kode, "") }
            laasEtter = min
        } catch { meld(error, store) }
    }

    func laasNa(_ store: Store) async {
        do {
            let (kode, _) = try await send("laas", kropp: Data("{}".utf8))
            guard kode == 200 || kode == 401 else { throw APIError.http(kode, "") }
            okt = nil; apen = false; spurtSelv = true
        } catch { meld(error, store) }
    }

    /// «Hentet i går 14:10», eller «Henter fra banken»
    func undertittel(synker: Bool) -> String {
        if henter || synker { return "Henter fra banken" }
        guard let t = sistHentet else { return "Ikke hentet ennå" }
        let dag: String
        if Calendar.current.isDateInToday(t) { dag = "i dag" }
        else if Calendar.current.isDateInYesterday(t) { dag = "i går" }
        else { dag = t.formatted(.dateTime.day().month().locale(Locale(identifier: "nb_NO"))) }
        return "Hentet \(dag) \(t.formatted(.dateTime.hour().minute().locale(Locale(identifier: "nb_NO"))))"
    }
}

#if os(iOS)
// MARK: Slipp inn Windows (Tor 2.1.2027, bare iPhone)

extension PCBudsjett {
    /// Venter Windows? Spørsmålet utsetter ikke låsingen på PC-en.
    func sjekkParing() async {
        guard iBruk else { return }
        guard okt != nil else { if paring != nil { paring = nil }; return }
        guard let (kode, data) = try? await send("paring/venter", kropp: Data("{}".utf8)) else { return }
        if kode == 401 { okt = nil; apen = false; paring = nil; return }
        let ny = kode == 200 ? (try? JSONDecoder().decode(PCVenter.self, from: data))?.venter : nil
        if ny != paring { paring = ny }
    }

    /// Godkjenningen krever Face ID på nytt: en ny nøkkel fra passkeyen sendes sammen med økta
    func slippInn(_ p: PCParing, _ styrer: AuthorizationController, _ store: Store) async {
        guard !jobber else { return }
        jobber = true
        defer { jobber = false }
        do {
            let h = try await passkey(styrer)
            let kropp = try JSONSerialization.data(withJSONObject: ["id": p.id, "hemmelighet": h.base64EncodedString()])
            let (kode, data) = try await send("paring/godkjenn", kropp: kropp, frist: 30)
            switch kode {
            case 200:
                inne(try JSONDecoder().decode(PCOkt.self, from: data))
                paring = nil
                store.feil = nil
            case 400:
                if var o = oppsett { o.passkey = nil; lagre(o) }   // feil passkey valgt: la Tor velge på nytt
                throw APIError.http(401, "")
            case 401:
                okt = nil; apen = false; paring = nil
                store.settFeil("Budsjettet har låst seg. Lås opp og prøv igjen", kode: "Slipp inn Windows · feil 401")
                store.provIgjen = { [weak self] in self?.onsket += 1 }
            case 410:
                paring = nil
                store.settFeil("Koden er utløpt. Be om en ny i Windows", kode: "Slipp inn Windows · feil 410")
            default:
                throw APIError.http(kode, "")
            }
        } catch {
            meld(error, store)
            // «Prøv igjen» skal godkjenne på nytt, ikke bare låse opp
            if !(error is CancellationError) && (error as? ASAuthorizationError)?.code != .canceled {
                store.provIgjen = { [weak self] in await self?.slippInn(p, styrer, store) }
            }
        }
    }

    func avvis(_ p: PCParing, _ store: Store) async {
        do {
            let kropp = try JSONSerialization.data(withJSONObject: ["id": p.id])
            let (kode, _) = try await send("paring/avvis", kropp: kropp)
            guard kode == 200 || kode == 401 else { throw APIError.http(kode, "") }
            paring = nil
        } catch { meld(error, store) }
    }
}

/// Kortet øverst i Budsjett når Windows venter
struct PCParingKort: View {
    @ObservedObject private var pc = PCBudsjett.shared
    @Lager var store: Store
    @Environment(\.authorizationController) private var styrer

    var body: some View {
        if let p = pc.paring {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text("\(p.navn) vil inn").font(.headline)
                    Text("Kode på skjermen: \(p.kode)").font(.title3).monospacedDigit()
                    Button { Task { await pc.slippInn(p, styrer, store) } } label: {
                        KnappEtikett(tekst: "Slipp inn Windows", symbol: "desktopcomputer", fyll: true)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(pc.jobber)
                    Button("Avvis") { Task { await pc.avvis(p, store) } }
                        .buttonStyle(.borderless)
                        .font(.subheadline)
                }
                .padding(.vertical, 4)
            }
        }
    }
}
#endif

/// Legges på rotvisningen: viser passkeyarket når PC-en er i bruk
struct PCLaas: ViewModifier {
    @ObservedObject private var pc = PCBudsjett.shared
    @Lager var store: Store
    @Environment(\.authorizationController) private var styrer
    @Environment(\.scenePhase) private var fase

    func body(content: Content) -> some View {
        content
            .task { await pc.framme(styrer, store) }
            .onChange(of: pc.onsket) { Task { await pc.laasOpp(styrer, store) } }
            .onChange(of: pc.nyPasskeyOnsket) { Task { await pc.kobleNyPasskey(styrer, store) } }
            #if os(macOS)
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                Task { await pc.framme(styrer, store) }
            }
            #else
            .onChange(of: fase) { _, ny in
                if ny == .background { pc.borte() }
                if ny == .active { Task { await pc.framme(styrer, store) } }
            }
            // Står appen åpen, kommer kortet av seg selv når Windows spør
            .task(id: fase) {
                while fase == .active && !Task.isCancelled {
                    await pc.sjekkParing()
                    try? await Task.sleep(for: .seconds(3))
                }
            }
            #endif
    }
}

/// Undertittelen på budsjettsiden, bare når PC-en er i bruk
struct PCUndertittel: ViewModifier {
    @ObservedObject private var pc = PCBudsjett.shared
    @Lager var store: Store

    func body(content: Content) -> some View {
        if pc.iBruk { content.navigationSubtitle(pc.undertittel(synker: store.synker)) } else { content }
    }
}

struct LaasOppKnapp: View {
    @ObservedObject private var pc = PCBudsjett.shared
    @State private var medKode = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button { pc.onsket += 1 } label: { KnappEtikett(tekst: "Lås opp og hent", symbol: "touchid") }
                .buttonStyle(.borderedProminent)
                .disabled(pc.jobber)
            Button("Bruk reservekoden") { medKode = true }
                .buttonStyle(.borderless)
                .font(.subheadline)
        }
        .sheet(isPresented: $medKode) { ReservekodeInnArk() }
    }
}

/// Når passkeyen er borte: koden låser opp, og passkeyen kobles til på nytt etterpå
struct ReservekodeInnArk: View {
    @ObservedObject private var pc = PCBudsjett.shared
    @Environment(\.dismiss) private var dismiss
    @State private var kode = ""
    @State private var feil: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Reservekode", text: $kode, axis: .vertical)
                        .fontDesign(.monospaced)
                        .autocorrectionDisabled()
                        #if os(iOS)
                        .textInputAutocapitalization(.characters)
                        #endif
                    Button { lim() } label: { Label("Lim inn", systemImage: "doc.on.clipboard") }
                } footer: {
                    if let feil { Text(feil).foregroundStyle(.red) }
                }
                Section {
                    Button { Task { feil = await pc.laasOppMedKode(kode); if feil == nil { dismiss() } } } label: {
                        Label("Lås opp", systemImage: "lock.open")
                    }
                    .disabled(kode.isEmpty || pc.jobber)
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Bruk reservekoden")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Avbryt") { dismiss() } }
            }
        }
        #if os(macOS)
        .frame(width: 380, height: 260)
        #endif
    }

    private func lim() {
        #if os(macOS)
        let t = NSPasteboard.general.string(forType: .string)
        #else
        let t = UIPasteboard.general.string
        #endif
        if let t { kode = t.trimmingCharacters(in: .whitespacesAndNewlines) }
    }
}

/// Raden(e) i Innstillinger, felles for iPhone og Mac
struct PCSikkerhetSeksjon: View {
    @ObservedObject private var pc = PCBudsjett.shared
    @Lager var store: Store
    @Environment(\.authorizationController) private var styrer
    @State private var adresse = PCBudsjett.shared.adresse
    @State private var ugyldig = false
    @FocusState private var skriver: Bool

    var body: some View {
        Section {
            TextField("Adresse til PC-en", text: $adresse)
                .autocorrectionDisabled()
                #if os(iOS)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                #endif
                .focused($skriver)
                .onSubmit { kobleTil() }
                .onChange(of: skriver) { _, na in if !na { lagre() } }
                .onDisappear { lagre() }
                .sheet(item: $pc.reservekode) { r in ReservekodeArk(kode: r.kode) }
            if !pc.adresse.isEmpty && pc.finnes != true && !pc.apen {
                Button { kobleTil() } label: { Label("Koble til", systemImage: "link") }
                    .disabled(pc.jobber)
            }
            if pc.apen {
                Picker("Lås etter", selection: Binding(get: { pc.laasEtter }, set: { m in Task { await pc.settLaasetid(m, store) } })) {
                    ForEach(PCBudsjett.tider, id: \.self) { m in Text(navn(m)).tag(m) }
                }
                Button { Task { await pc.laasNa(store) } } label: { Label("Lås nå", systemImage: "lock") }
                if pc.kodeLagret && !pc.iBruk {
                    Button { Task { await pc.flytt(store) } } label: {
                        Label(pc.jobber ? "Flytter tallene" : "Flytt tallene til PC-en", systemImage: "arrow.right.doc.on.clipboard")
                    }
                    .disabled(pc.jobber)
                }
            } else if pc.iBruk || pc.finnes == true {
                LaasOppKnapp()
            }
        } header: {
            Text("Sikkerhet")
        } footer: {
            if ugyldig { Text("Adressen må slutte på ts.net").foregroundStyle(.orange) }
            else if pc.flyttet == true { Text("Tallene er flyttet. Antall og summer stemmer.") }
            else if pc.flyttet == false { Text("Stemmer ikke. Skyen brukes som før.").foregroundStyle(.orange) }
            else if pc.apen && pc.banknokkel == "ligger" { Text("Banknøkkelen er lagt inn, men fila ligger igjen i Nedlastinger").foregroundStyle(.orange) }
            else if !pc.adresse.isEmpty && pc.finnes == true && !pc.iBruk { Text(pc.apen && pc.banknokkel == "slettet" ? "Banknøkkelen er lagret kryptert og fila slettet. Tallene er ikke flyttet ennå." : "Tallene er ikke flyttet til PC-en ennå") }
            else if pc.apen && pc.banknokkel == "slettet" { Text("Banknøkkelen er lagret kryptert og fila slettet") }
        }
    }

    private func navn(_ min: Int) -> String {
        min < 60 ? "\(min) minutter" : (min == 60 ? "1 time" : "\(min / 60) timer")
    }

    private func lagre() { ugyldig = !pc.settAdresse(adresse) }

    private func kobleTil() {
        lagre()
        if !ugyldig { Task { await pc.settOpp(styrer, store) } }
    }
}

/// Reservekoden vises til Tor har bekreftet at den er lagret
struct ReservekodeArk: View {
    let kode: String
    @Environment(\.dismiss) private var dismiss
    @Lager var store: Store
    @State private var kopiert = false

    /// Fire og fire grupper på hver linje
    private var linjer: String {
        let deler = kode.split(separator: "-")
        return stride(from: 0, to: deler.count, by: 4).map { deler[$0..<min($0 + 4, deler.count)].joined(separator: "-") }.joined(separator: "\n")
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                Text("Ta vare på reservekoden").font(.headline)
                Text("Den åpner budsjettet hvis passkeyen blir borte. Den vises ikke igjen når du har lagret den.")
                    .multilineTextAlignment(.center)
                Text(linjer)
                    .font(.title3).fontDesign(.monospaced)
                    .multilineTextAlignment(.center)
                    .textSelection(.enabled)
                    .fixedSize()
                    .padding(12)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
                Button { kopier(); kopiert = true } label: {
                    KnappEtikett(tekst: kopiert ? "Kopiert" : "Kopier koden", symbol: "doc.on.doc", fyll: true)
                }
                .buttonStyle(.bordered)
                Button { Task { await PCBudsjett.shared.bekreftKode(store) }; dismiss() } label: { KnappEtikett(tekst: "Jeg har lagret den", symbol: "checkmark", fyll: true) }
                    .buttonStyle(.borderedProminent)
                Text("Lim den inn som et notat i Apple Passord.").font(.footnote).foregroundStyle(.secondary)
            }
            .padding(20)
        }
        .frame(minWidth: 320, minHeight: 380)
        .interactiveDismissDisabled()
    }

    private func kopier() {
        #if os(macOS)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(kode, forType: .string)
        #else
        // Bare på denne telefonen, og borte etter fem minutter
        UIPasteboard.general.setItems([[UTType.plainText.identifier: kode]],
                                      options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(300)])
        #endif
    }
}

// MARK: - Kortfakturaen (PDF) leses på PC-en (Tor 2.1.2027)
//
// PDF-en sendes bare til PC-en. Den fordeler selv, erstatter den antatte fordelingen og oppdaterer gjetningen for neste
// regning. Arket sier hva som skjedde, og Tor bekrefter bare nye gjetninger.

struct PCFakturaSvar: Decodable {
    struct Del: Decodable { var kategori: String; var belop: Double }
    struct Gjetning: Decodable { var butikk: String; var kategori_id: String; var belop: Double }
    struct Venter: Decodable { var sum: Double? }
    struct Neste: Decodable { var kategori: String; var prosent: Int }
    var lest: Int?
    var ikke_pdf: Bool?
    var allerede: Bool?
    var fort: Bool?
    var sum: Double?
    var betalt: Double?
    var fordeling: [Del]?
    var ki_svarte: Bool?
    var gjetninger: [Gjetning]?
    var venter_paa_betaling: [Venter]?
    var neste: [Neste]?
}

/// Knappen som åpner arket. Vises bare når tallene ligger på PC-en.
/// Egen knapp for KI (Tor 2.1.2027): det skal synes tydelig at det er Lokal KI som fordeler.
struct PCKIKnapp: View {
    @ObservedObject private var pc = PCBudsjett.shared
    @Lager var store: Store

    var body: some View {
        if pc.iBruk {
            Button { Task { await store.fordelKI() } } label: {
                if store.spørKI {
                    HStack(spacing: 8) { ProgressView(); Text("Lokal KI fordeler") }
                } else {
                    Label("Spør Lokal KI", systemImage: "sparkles").labelStyle(.titleAndIcon)
                }
            }
            .disabled(store.fordeler)
        }
    }
}

struct PCFakturaKnapp: View {
    @ObservedObject private var pc = PCBudsjett.shared
    @Lager var store: Store
    @State private var vis = false
    @State private var antall = 0

    var body: some View {
        if pc.iBruk {
            Button { vis = true } label: {
                Label(antall == 0 ? "Les inn faktura" : "Bekreft \(antall) gjetninger", systemImage: "doc.badge.plus")
            }
            .sheet(isPresented: $vis) { PCFakturaArk() }
            .task(id: "\(pc.apen)-\(vis)-\(store.transaksjonerEndret)") {
                guard pc.apen, let data = try? await API.shared.kall("faktura_status"),
                      let svar = try? JSONDecoder().decode(PCFakturaSvar.self, from: data) else { return }
                antall = svar.gjetninger?.count ?? 0
            }
        }
    }
}

struct PCFakturaArk: View {
    @Lager var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var svar: PCFakturaSvar?
    @State private var lest: PCFakturaSvar?
    @State private var velger = false
    @State private var jobber = false
    @State private var feil: String?
    @State private var valg: [String: String] = [:]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button { velger = true } label: { Label(jobber ? "PC-en leser" : "Velg PDF", systemImage: "doc") }
                        .disabled(jobber)
                    if jobber { ProgressView() }
                    if let feil { Text(feil).foregroundStyle(.orange) }
                }
                if let l = lest { resultat(l) }
                gjetninger
                if let v = svar?.venter_paa_betaling, !v.isEmpty {
                    Section("Venter på betalingen") {
                        ForEach(v.indices, id: \.self) { i in
                            LabeledContent("Faktura", value: Fmt.belop(v[i].sum ?? 0, presis: true))
                        }
                        Text("Føres av seg selv når betalingen kommer fra banken.").font(.footnote)
                    }
                }
                if let n = svar?.neste, !n.isEmpty {
                    Section("Neste regning gjettes slik") {
                        ForEach(n, id: \.kategori) { r in LabeledContent(r.kategori, value: "\(r.prosent) %") }
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Kortfaktura")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Lukk") { dismiss() } } }
            .fileImporter(isPresented: $velger, allowedContentTypes: [.pdf]) { r in
                if case .success(let url) = r { Task { await les(url) } }
            }
            .task { await kall("faktura_status") }
        }
        #if os(macOS)
        .frame(width: 480, height: 560)
        #endif
    }

    @ViewBuilder private func resultat(_ l: PCFakturaSvar) -> some View {
        if l.ikke_pdf == true {
            Section { Text("Fila kunne ikke leses som PDF.").foregroundStyle(.orange) }
        } else if (l.lest ?? 0) == 0 {
            Section { Text("**Fant ingen kjøp i PDF-en.** Ingenting er endret.").foregroundStyle(.orange) }
        } else if l.allerede == true {
            Section { Text("Denne fakturaen er lest inn før. Ingenting er endret.") }
        } else {
            Section(l.fort == true ? "Fordelt nå · \(l.lest ?? 0) kjøp" : "Lest · \(l.lest ?? 0) kjøp") {
                ForEach(l.fordeling ?? [], id: \.kategori) { d in
                    LabeledContent(d.kategori, value: Fmt.belop(d.belop, presis: true))
                }
                if l.fort == true {
                    Label("Den gamle gjetningen er erstattet", systemImage: "checkmark.circle.fill")
                    if let s = l.sum, let b = l.betalt, abs(s - b) >= 1 {
                        Text("Fakturaen viser \(Fmt.belop(s, presis: true)), betalt er \(Fmt.belop(b, presis: true)). Forskjellen står på egen del.")
                            .foregroundStyle(.orange)
                    }
                } else {
                    Label("Ikke ført ennå. Fant ingen betaling som passer.", systemImage: "clock")
                }
                if l.ki_svarte == false { Text("Lokal KI svarte ikke. Ukjente butikker står på Diverse.").foregroundStyle(.orange) }
            }
        }
    }

    @ViewBuilder private var gjetninger: some View {
        if let g = svar?.gjetninger, !g.isEmpty {
            Section("Nye gjetninger å bekrefte") {
                ForEach(g, id: \.butikk) { r in
                    VStack(alignment: .leading, spacing: 6) {
                        LabeledContent(r.butikk, value: Fmt.belop(r.belop, presis: true))
                        HStack {
                            Picker("Kategori", selection: Binding(get: { valg[r.butikk] ?? r.kategori_id }, set: { valg[r.butikk] = $0 })) {
                                ForEach(store.kategorier.filter { !$0.skjult && $0.spesial == nil }) { k in Text(k.navn).tag(k.id) }
                            }
                            .labelsHidden()
                            Spacer()
                            Button("Stemmer") {
                                Task { await kall("faktura_bekreft", ["butikk": r.butikk, "kategori_id": valg[r.butikk] ?? r.kategori_id]) }
                            }
                            .buttonStyle(.bordered)
                            .disabled(jobber)
                        }
                    }
                }
            }
        }
    }

    private func les(_ url: URL) async {
        let lov = url.startAccessingSecurityScopedResource()
        defer { if lov { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url), data.count < 12_000_000 else { feil = "Fila kunne ikke åpnes, eller den er for stor"; return }
        lest = nil
        await kall("faktura_les", ["pdf": data.base64EncodedString()])
    }

    private func kall(_ handling: String, _ body: [String: Any] = [:]) async {
        jobber = true
        defer { jobber = false }
        do {
            let s = try JSONDecoder().decode(PCFakturaSvar.self, from: await API.shared.kall(handling, body))
            feil = nil
            if handling == "faktura_les" { lest = s }
            if s.gjetninger != nil { svar = s }
            if handling == "faktura_les" && s.gjetninger == nil { await kall("faktura_status") }
            if handling != "faktura_status" {
                await store.last()
                store.transaksjonerEndret += 1
            }
        } catch {
            feil = norskFeil(error)
        }
    }
}
