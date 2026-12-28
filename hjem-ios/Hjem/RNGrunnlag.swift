import UIKit
import CryptoKit
import Combine
import CoreGraphics
import Felles
import GameController
import LocalAuthentication
import SwiftUI
import WidgetKit

// Det nye fliser trenger for å kunne lages over nett (Tor 28.12.2026: «poenget er å slippe den jævla byggingen»): lese og
// skrive i tabellene som er åpnet for dem, huset med rom, filer, og Elisabeths egen innlogging.

/// Huset til fliser i React Native: rom, hva hver enhet kan, og bilen (Edge «ha-status», utgave 2). Hjemmet-flisa i Swift og
/// Mac-appen bruker fortsatt MacData.
@MainActor
final class RNHusdata: ObservableObject {
    static let shared = RNHusdata()
    @Published private(set) var enheter: [HAEntitet] = []
    @Published private(set) var status = "henter"
    @Published private(set) var feil: String?

    func hent() async {
        do {
            struct Svar: Decodable { var entiteter: [HAEntitet]?; var ikkeOppsatt: Bool? }
            let s = try JSONDecoder().decode(Svar.self, from: try await API.shared.funksjon("ha-status", ["v": 2]))
            let ny = s.entiteter ?? []
            if ny != enheter { enheter = ny }
            let st = s.ikkeOppsatt == true ? "mangler" : "klar"
            if st != status { status = st }
            feil = nil
        } catch {
            guard !erAvbrutt(error) else { return }
            if hjemFeiltekst(error) != feil { feil = hjemFeiltekst(error); if !(error is URLError) { Feillogg.logg("vegg.rn.hus", hjemFeilkode(error)) } }
            if enheter.isEmpty { status = "feil" }
        }
    }

    /// Vises med en gang, til huset svarer
    func visLokalt(_ ider: [String], tjeneste: String, _ data: [String: Any]) {
        var ny = enheter
        for i in ny.indices where ider.contains(ny[i].id) { ny[i].bruk(tjeneste, data) }
        if ny != enheter { enheter = ny }
    }
}

/// Lese og skrive rett i tabeller. Hvilke som er lov, står her og i raden «hjem.tillatt» på serveren, som koden over nett ikke
/// kan skrive. Radtilgangen i databasen gjelder i tillegg.
@MainActor
enum RNRest {
    /// Gjøry er felles for Tor og Elisabeth (Tor 28.12.2026)
    static let skrivbare: Set<String> = ["gjory_oppgaver", "gjory_historikk", "gjory_rom", "gjory_oppsett", "gjory_personer"]
    /// Tabellene til Elisabeths egne apper. Bare med hennes egen innlogging.
    static let hennes: Set<String> = ["vaner_data", "trening_data"]
    /// Hva hvert kildenavn er. Slås opp her, så det hun deler, alltid er akkurat dette, og koden over nett ikke kan be om noe annet.
    private static let faste: [String: RNTillatt.Kilde] = {
        func t(_ app: String) -> RNTillatt.Kilde { .init(tabell: "trening_data", valg: ["select": "data,oppdatert", "app": "eq." + app], vern: "elisabeth") }
        return ["elisabeth.vaner": .init(tabell: "vaner_data", valg: ["select": "data,oppdatert"], vern: "elisabeth"),
                "elisabeth.loft": t("loft"), "elisabeth.hard75": t("hard75"), "elisabeth.mat": t("mat"), "elisabeth.tema": t("felles")]
    }()
    static func fast(_ navn: String) -> RNTillatt.Kilde? { faste[navn] }
    static func hennesKilde(_ navn: String) -> RNTillatt.Kilde? { faste[navn] ?? RNTillatt.shared.kilder[navn].flatMap { $0.vern == "elisabeth" ? $0 : nil } }
    /// Koden over nett har lest noe utenom de vanlige kildene, og kan ha det på skjermen
    static var lestAnnet = false

    static func kall(_ o: [String: Any]) async throws -> Any {
        let metode = o["metode"] as? String ?? "GET", tabell = o["tabell"] as? String ?? "", henne = o["som"] as? String == "elisabeth"
        var sporring = (o["valg"] as? [String: String] ?? [:]).sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        guard ["GET", "POST", "PATCH", "DELETE"].contains(metode), tabell.count < 80, tabell.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_" || $0 == "/") }) else { throw RNHandlinger.Feil("Ugyldig") }
        let t = RNTillatt.shared
        if henne {
            guard let k = hennesKilde(o["kilde"] as? String ?? ""), k.tabell == tabell, metode == "GET" || metode == "PATCH" else { throw RNHandlinger.Feil("Ikke tillatt") }
            var valg = k.valg
            if metode == "PATCH" {
                // Bare innholdet i den samme raden, og bare når den er som den var da den ble lest
                for n in ["select", "order", "limit"] { valg[n] = nil }
                guard let fra = (o["valg"] as? [String: String])?["oppdatert"], fra.hasPrefix("eq."), let ny = o["kropp"] as? [String: Any], Set(ny.keys).isSubset(of: ["data", "oppdatert"]) else { throw RNHandlinger.Feil("Ikke tillatt") }
                valg["oppdatert"] = fra
            }
            sporring = valg.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
            guard ElisabethOkt.shared.aapen || (metode == "GET" && ElisabethOkt.shared.kanVise(o["kilde"] as? String ?? "")) else { throw RNHandlinger.Feil("Lås opp veggen på Elisabeths profil") }
        } else {
            let les = skrivbare.union(RNBro.lesbare).union(t.tabeller).union(t.skrivbare).union(t.rpc.map { "rpc/" + $0 }), skriv = skrivbare.union(t.skrivbare).union(t.rpc.map { "rpc/" + $0 })
            if !skrivbare.contains(tabell), !RNBro.lesbare.contains(tabell), tabell != "rpc/hjem_ki_status" { lestAnnet = true }
            guard RNBro.shared.kanBrukeTabell(tabell), (metode == "GET" ? les : skriv).contains(tabell) else { throw RNHandlinger.Feil("Ikke tillatt") }
        }
        // En oppdatering eller sletting uten vilkår ville truffet alle radene
        if ["PATCH", "DELETE"].contains(metode), !sporring.contains(where: { !["select", "order", "limit", "on_conflict"].contains($0.name) && !($0.value ?? "").isEmpty }) { throw RNHandlinger.Feil("Mangler vilkår") }
        // «select» med parenteser kan hente rader fra andre tabeller
        if !tabell.hasPrefix("rpc/"), sporring.contains(where: { $0.name == "select" && ($0.value ?? "").contains("\u{28}") }) { throw RNHandlinger.Feil("Ikke tillatt") }
        var kropp: Data?
        if let k = o["kropp"], !(k is NSNull) {
            guard JSONSerialization.isValidJSONObject(k), let d = try? JSONSerialization.data(withJSONObject: k), d.count < 200_000 else { throw RNHandlinger.Feil("Ugyldig") }
            kropp = d
        }
        let prefer = metode == "GET" ? nil : "return=representation" + (sporring.contains { $0.name == "on_conflict" } ? ",resolution=merge-duplicates" : "")
        let d = henne ? try await ElisabethOkt.shared.rest(metode, tabell, sporring, kropp, prefer) : try await API.shared.rest(metode, tabell, query: sporring, body: kropp, prefer: prefer)
        // Profilen kan være byttet mens svaret var på vei
        if henne, !ElisabethOkt.shared.kanVise(o["kilde"] as? String ?? "") { throw RNHandlinger.Feil("Låst") }
        return d.isEmpty ? [Any]() : try JSONSerialization.jsonObject(with: d, options: .fragmentsAllowed)
    }
}

/// Elisabeths egen innlogging på denne skjermen, for flisene fra hennes egne apper (Tor 28.12.2026). Den er adskilt fra Tors,
/// ligger bare i nøkkelringen her, og React Native ser den aldri. Dataene hennes vises på hennes profil når veggen er åpen,
/// eller i en flis hun selv har valgt å dele. De lagres ikke, og feil logges uten innhold.
@MainActor
final class ElisabethOkt: ObservableObject {
    static let shared = ElisabethOkt()
    private static let deltNøkkel = "elisabeth.delt"
    @Published private(set) var epost: String?
    /// Kildene hun har delt med veggen. Bare hun kan endre dem, mens hennes profil er åpen.
    @Published private(set) var delt = Set(UserDefaults.standard.stringArray(forKey: deltNøkkel) ?? [])
    private var okt: SupabaseOkt?
    private var fornyer: Task<SupabaseOkt, Error>?

    var innlogget: Bool { okt != nil }
    /// Alle som velger profilen hennes på en åpen vegg, ser flisene hennes. Det står der hun logger inn, og hun kan slå på en kode
    /// (Tor 28.12.2026: godtatt, siden hun ikke kan låse med klokka ennå). Av som standard.
    enum Kode: Codable, Equatable { case av, paa(salt: Data, sum: Data) }
    @Published private(set) var kode: Kode?
    @Published private var ulåst = false
    private var feiltrykk = 0
    private var venterTil = Date.distantPast
    private var følger: [AnyCancellable] = []
    private var vakt: Task<Void, Never>?
    static let stengerEtter: TimeInterval = 15 * 60

    private var vedVeggen: Bool { innlogget && Vegg.shared.profil == "Elisabeth" && Naerhet.shared.nær && !Naerhet.shared.besøk }
    private var ligger: Bool { Date().timeIntervalSince(max(Berøring.shared.sist, åpnet)) > Self.stengerEtter }
    private var åpnet = Date.distantPast
    var aapen: Bool {
        guard vedVeggen else { return false }
        return kode == nil || kode == .av || (ulåst && !ligger)
    }
    /// Det hun har delt, vises også på Tors profil, men aldri når det er besøk
    func delerNå(_ kilde: String) -> Bool { innlogget && Vegg.shared.profil == "Tor" && har(delt, kilde) && !Naerhet.shared.besøk }
    /// Det hun har valgt å vise også når veggen er låst, på sin egen profil
    @Published private(set) var låst = Set(UserDefaults.standard.stringArray(forKey: "elisabeth.laast") ?? [])
    private func låstNå(_ kilde: String) -> Bool { innlogget && Vegg.shared.profil == "Elisabeth" && har(låst, kilde) && !Naerhet.shared.besøk }
    func kanVise(_ kilde: String) -> Bool { aapen || delerNå(kilde) || låstNå(kilde) }
    /// Valgene er lagret som «kilde|flis», så to fliser med samme innhold kan stå ulikt
    private func har(_ s: Set<String>, _ kilde: String) -> Bool { bundet[kilde] == Self.avtrykk(kilde) && s.contains { $0.hasPrefix(kilde + "|") } }
    /// Tabellen og feltene kilden var da hun valgte. Er de endret siden, vises ingenting før hun velger på nytt.
    private var bundet = UserDefaults.standard.dictionary(forKey: "elisabeth.bundet") as? [String: String] ?? [:] { didSet { UserDefaults.standard.set(bundet, forKey: "elisabeth.bundet") } }
    private static func avtrykk(_ kilde: String) -> String? {
        RNRest.hennesKilde(kilde).map { k in k.tabell + "?" + k.valg.sorted { $0.key < $1.key }.map { $0.key + "=" + $0.value }.joined(separator: "&") }
    }
    /// Binder kilden til det den er nå. Er den endret, gjelder ikke det hun valgte før.
    private func bind(_ kilde: String) {
        let ny = Self.avtrykk(kilde)
        guard bundet[kilde] != ny else { return }
        delt = delt.filter { !$0.hasPrefix(kilde + "|") }; låst = låst.filter { !$0.hasPrefix(kilde + "|") }
        bundet[kilde] = ny
        // Begge listene, ellers kom det gamle valget i den andre tilbake ved neste oppstart
        UserDefaults.standard.set(delt.sorted(), forKey: Self.deltNøkkel)
        UserDefaults.standard.set(låst.sorted(), forKey: "elisabeth.laast")
    }

    private init() {
        les()
        for o in [Naerhet.shared.objectWillChange.eraseToAnyPublisher(), Vegg.shared.objectWillChange.map { _ in }.eraseToAnyPublisher()] {
            følger.append(o.sink { [weak self] _ in Task { @MainActor in self?.vurder() } })
        }
        følger.append(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification).sink { [weak self] _ in MainActor.assumeIsolated { self?.steng() } })
    }
    /// Låst, byttet profil, besøk eller lenge uten berøring: koden må til igjen
    private func vurder() { if ulåst, !vedVeggen || ligger { steng() } }
    func steng() {
        guard ulåst else { return }
        ulåst = false
        vakt?.cancel(); vakt = nil
        RNData.shared.tømHenne()
    }
    private func åpne() {
        åpnet = .now; feiltrykk = 0; ulåst = true
        vakt?.cancel()
        vakt = Task { [weak self] in while !Task.isCancelled { try? await Task.sleep(for: .seconds(20)); self?.vurder() } }
        RNData.shared.hentHenne()
    }
    nonisolated private static func sum(_ kode: String, _ salt: Data) -> Data {
        // Mange runder, så en kort kode ikke kan gjettes fort av den som får tak i nøkkelringen
        var d = Data(SHA256.hash(data: salt + Data(kode.utf8)))
        for _ in 0..<100_000 { d = Data(SHA256.hash(data: d + salt)) }
        return d
    }
    static func gyldig(_ k: String) -> Bool { (4...8).contains(k.count) && k.allSatisfy(\.isNumber) }
    /// nil: riktig kode. Ellers hva som er galt.
    func laasOpp(_ k: String) async -> String? {
        guard case .paa(let salt, let fasit) = kode else { return "Lås opp veggen først" }
        guard Date() >= venterTil else { return "For mange forsøk. Vent \(Int(venterTil.timeIntervalSinceNow) + 1) sekunder." }
        guard Vegg.shared.profil == "Elisabeth", Naerhet.shared.nær else { return "Velg profilen Elisabeth og lås opp veggen først" }
        guard !Naerhet.shared.besøk else { return "Slå av Besøk først" }
        let s = await Task.detached { Self.sum(k, salt) }.value
        guard s == fasit else {
            feiltrykk += 1
            if feiltrykk >= 5 { venterTil = Date().addingTimeInterval(60 * Double(min(30, feiltrykk - 4))) }
            return "Feil kode"
        }
        åpne()
        return nil
    }
    /// Ny kode, eller av (nil). Bare rett etter innlogging eller når hun alt har låst opp.
    func settKode(_ k: String?) async -> Bool {
        guard innlogget, kode == nil || aapen else { return false }
        if let k {
            guard Self.gyldig(k) else { return false }
            let salt = Data((0..<16).map { _ in UInt8.random(in: 0...255) })
            kode = .paa(salt: salt, sum: await Task.detached { Self.sum(k, salt) }.value)
        } else { kode = .av }
        lagreKode()
        if vedVeggen { åpne() }
        return true
    }
    private static var kodeOppslag: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "no.sparhell.hjem.elisabeth", kSecAttrAccount as String: "kode", kSecUseDataProtectionKeychain as String: true]
    }
    private func lagreKode() {
        SecItemDelete(Self.kodeOppslag as CFDictionary)
        guard let kode, let d = try? JSONEncoder().encode(kode) else { return }
        SecItemAdd(Self.kodeOppslag.merging([kSecValueData as String: d, kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly]) { $1 } as CFDictionary, nil)
    }

    private static var oppslag: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "no.sparhell.hjem.elisabeth", kSecAttrAccount as String: "okt", kSecUseDataProtectionKeychain as String: true]
    }
    private func les() {
        var q = Self.oppslag
        q[kSecReturnData as String] = true
        var ut: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &ut) == errSecSuccess, let d = ut as? Data else { return }
        okt = try? JSONDecoder().decode(SupabaseOkt.self, from: d)
        epost = okt?.email
        var k = Self.kodeOppslag
        k[kSecReturnData as String] = true
        var kd: CFTypeRef?
        if SecItemCopyMatching(k as CFDictionary, &kd) == errSecSuccess, let d = kd as? Data { kode = try? JSONDecoder().decode(Kode.self, from: d) }
    }
    private func sett(_ ny: SupabaseOkt?) {
        okt = ny
        epost = ny?.email
        SecItemDelete(Self.oppslag as CFDictionary)
        guard let ny, let d = try? JSONEncoder().encode(ny) else { return }
        var q = Self.oppslag
        q[kSecValueData as String] = d
        q[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        SecItemAdd(q as CFDictionary, nil)
    }

    func loggInn(_ epost: String, _ passord: String) async throws {
        let ny = try await Supabase.loggInn(epost: epost.trimmingCharacters(in: .whitespaces), passord: passord)
        // Tors konto her ville gitt hans data på hennes profil
        if ny.email?.lowercased() == API.shared.email?.lowercased() { throw RNHandlinger.Feil("Dette er Tors konto. Bruk den Elisabeth har i sine egne apper.") }
        sett(ny)
    }
    func loggUt() {
        sett(nil)
        kode = nil; ulåst = false; lagreKode()
        delt = []; låst = []; bundet = [:]
        UserDefaults.standard.removeObject(forKey: Self.deltNøkkel); UserDefaults.standard.removeObject(forKey: "elisabeth.laast")
        RNData.shared.tømHenne()
    }

    private func valg(_ kilde: String, _ flis: String) -> String? {
        aapen && kilde.hasPrefix("elisabeth.") && RNRest.hennesKilde(kilde) != nil && kilde.count < 80 && !flis.isEmpty && flis.count < 80 && !(kilde + flis).contains("|") ? kilde + "|" + flis : nil
    }
    func visLåst(_ kilde: String, _ flis: String, _ på: Bool) -> Bool {
        guard let v = valg(kilde, flis) else { return false }
        if på { bind(kilde); låst.insert(v) } else { låst.remove(v) }
        UserDefaults.standard.set(Array(låst).sorted(), forKey: "elisabeth.laast")
        return true
    }
    func del(_ kilde: String, _ flis: String, _ på: Bool) -> Bool {
        guard let v = valg(kilde, flis) else { return false }
        if på { bind(kilde); delt.insert(v) } else { delt.remove(v) }
        UserDefaults.standard.set(Array(delt).sorted(), forKey: Self.deltNøkkel)
        return true
    }

    private func nøkkel(tving: Bool) async throws -> String {
        guard let o = okt else { throw RNHandlinger.Feil("Elisabeth er ikke logget inn") }
        if !tving, !o.gaarUtSnart { return o.access_token }
        // Bare én fornying om gangen: nøkkelen kan brukes én gang
        let jobb = fornyer ?? Task { try await Supabase.forny(o) }
        fornyer = jobb
        defer { fornyer = nil }
        do {
            let ny = try await jobb.value
            if okt != nil { sett(ny) }
            return ny.access_token
        } catch let f as SupabaseFeil where f.erUtlopt {
            sett(nil)
            throw RNHandlinger.Feil("Elisabeth må logge inn på nytt")
        }
    }

    func rest(_ metode: String, _ tabell: String, _ sporring: [URLQueryItem], _ kropp: Data?, _ prefer: String?) async throws -> Data {
        for forsøk in 0..<2 {
            var c = URLComponents(url: Supabase.url.appendingPathComponent("rest/v1/" + tabell), resolvingAgainstBaseURL: false)!
            if !sporring.isEmpty { c.queryItems = sporring }
            var r = URLRequest(url: c.url!, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30)
            r.httpMethod = metode
            r.setValue(Supabase.nokkel, forHTTPHeaderField: "apikey")
            r.setValue("Bearer \(try await nøkkel(tving: forsøk > 0))", forHTTPHeaderField: "Authorization")
            r.setValue("application/json", forHTTPHeaderField: "Content-Type")
            if let prefer { r.setValue(prefer, forHTTPHeaderField: "Prefer") }
            r.httpBody = kropp
            let (d, svar) = try await Self.nett.data(for: r)
            let kode = (svar as? HTTPURLResponse)?.statusCode ?? 0
            if kode == 401, forsøk == 0 { continue }
            // Svaret kan ha innhold i seg: bare koden blir med
            guard (200..<300).contains(kode) else { throw RNHandlinger.Feil("Fikk ikke hentet (\(kode))") }
            return d
        }
        throw RNHandlinger.Feil("Fikk ikke hentet")
    }
    /// Ingenting legges på disken
    private static let nett = URLSession(configuration: .ephemeral)
}

/// Innlogging for Elisabeth. Hun skriver selv, og React Native ser aldri feltene.
struct ElisabethSide: View {
    /// Lukker siden når koden er riktig
    var ferdig: () -> Void = {}
    @ObservedObject private var okt = ElisabethOkt.shared
    @State private var epost = ""
    @State private var passord = ""
    @State private var feil: String?
    @State private var logger = false
    @State private var kode = ""
    @State private var nyKode = false

    private var harKode: Bool { if case .paa = okt.kode { true } else { false } }
    @State private var vilHaKode = false
    /// Bare tall, som koden på en telefon
    private func felt(_ navn: String, _ gjor: @escaping () -> Void) -> some View {
        SecureField(navn, text: $kode).keyboardType(.numberPad).textContentType(.oneTimeCode).onSubmit(gjor)
    }
    private func settKode() {
        let k = kode
        kode = ""; feil = nil
        Task { if await okt.settKode(k) { nyKode = false } else { feil = "Koden må ha 4 til 8 tall" } }
    }
    private func laasOpp() {
        guard !kode.isEmpty else { return }
        let k = kode
        kode = ""
        Task { feil = await okt.laasOpp(k); if feil == nil { ferdig() } }
    }

    var body: some View {
        Form {
            if okt.innlogget, nyKode {
                Section {
                    felt("Ny kode, 4 til 8 tall", settKode)
                    Button("Lagre koden", action: settKode).disabled(!ElisabethOkt.gyldig(kode))
                    if let feil { Text(feil).foregroundStyle(.orange) }
                } header: { Text("Velg en kode") } footer: { Text("Koden åpner flisene dine på denne skjermen. De lukkes når veggen låses, når profilen byttes og etter 15 minutter uten berøring.") }
                if case .paa = okt.kode { Section { Button("Slå av koden") { Task { if await okt.settKode(nil) { nyKode = false } } } } footer: { Text("Da kan alle som velger profilen din her, se flisene dine.") } }
            } else if okt.innlogget, !okt.aapen, case .paa = okt.kode {
                Section {
                    felt("Koden din", laasOpp)
                    Button("Lås opp", action: laasOpp).disabled(kode.isEmpty)
                    if let feil { Text(feil).foregroundStyle(.orange) }
                } footer: { Text("Har du glemt koden, logger du ut og inn igjen.") }
            } else if okt.innlogget, okt.aapen {
                Section { Button(harKode ? "Endre eller slå av koden" : "Bruk kode") { feil = nil; nyKode = true } } footer: { Text(harKode ? "Koden åpner flisene dine på denne skjermen." : "Alle som velger profilen din her, kan se flisene dine.") }
            }
            if okt.innlogget {
                Section {
                    LabeledContent("Logget inn", value: okt.epost ?? "Elisabeth")
                    Button("Logg ut", role: .destructive) { okt.loggUt() }
                } footer: { Text("Gjelder bare denne skjermen.") }
            } else {
                Section {
                    TextField("E-post", text: $epost).textContentType(.username).keyboardType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled()
                    SecureField("Passord", text: $passord).textContentType(.password).onSubmit(loggInn)
                    Toggle("Vil du ha en kode?", isOn: $vilHaKode)
                    if vilHaKode { felt("Kode, 4 til 8 tall", loggInn) }
                    Button(action: loggInn) {
                        HStack { Text("Logg inn"); if logger { Spacer(); ProgressView() } }
                    }
                    .disabled(logger || epost.isEmpty || passord.isEmpty || (vilHaKode && !ElisabethOkt.gyldig(kode)))
                    if let feil { Text(feil).foregroundStyle(.orange) }
                } header: {
                    Text("Alle som velger profilen din her, kan se flisene dine.").textCase(nil).font(.body).foregroundStyle(.primary)
                } footer: {
                    Text("Den samme innloggingen som i Elisabeths egne apper. Flisene hennes vises på profilen hennes når veggen er åpen, eller der hun selv velger å dele dem.")
                }
            }
        }
        .navigationTitle("Elisabeths fliser")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func loggInn() {
        guard !logger, !epost.isEmpty, !passord.isEmpty, !vilHaKode || ElisabethOkt.gyldig(kode) else { return }
        logger = true; feil = nil
        Task {
            do {
                try await okt.loggInn(epost, passord)
                if vilHaKode { _ = await okt.settKode(kode) }
            } catch { feil = (error as? RNHandlinger.Feil)?.tekst ?? hjemFeiltekst(error, innlogging: true) }
            passord = ""; kode = ""
            logger = false
        }
    }
}

/// Tallene på et tastatur koblet til skjermen, til snarveier på veggen
@MainActor
final class RNTast {
    static let shared = RNTast()
    private var følger: NSObjectProtocol?
    /// `alle`: også de andre tastene, med tallet systemet bruker for tasten. Ellers bare 1–4.
    private var alle = false
    func lytt(_ på: Bool, alle: Bool = false) {
        self.alle = alle
        if let følger { NotificationCenter.default.removeObserver(følger) }
        følger = nil
        GCKeyboard.coalesced?.keyboardInput?.keyChangedHandler = nil
        guard på else { return }
        koble()
        følger = NotificationCenter.default.addObserver(forName: .GCKeyboardDidConnect, object: nil, queue: .main) { _ in MainActor.assumeIsolated { RNTast.shared.koble() } }
    }
    private func koble() {
        let taster: [GCKeyCode: String] = [.one: "1", .two: "2", .three: "3", .four: "4", .keypad1: "1", .keypad2: "2", .keypad3: "3", .keypad4: "4"]
        GCKeyboard.coalesced?.keyboardInput?.keyChangedHandler = { _, _, kode, nede in
            guard nede else { return }
            let kjent = taster[kode], rå = "k\(kode.rawValue)"
            Task { @MainActor in if let nr = kjent ?? (RNTast.shared.alle ? rå : nil) { RNBro.shared.si(["type": "hendelse", "hva": "tast", "id": nr]) } }
        }
    }
}

/// Bilder og lyd en flis har laget, i en privat mappe på serveren, så de er like på alle skjermene
@MainActor
enum RNFiler {
    private static let boette = "storage/v1/object/hjem-filer/"
    private static var mappe: URL {
        let m = URL.cachesDirectory.appending(path: "rn-filer")
        try? FileManager.default.createDirectory(at: m, withIntermediateDirectories: true)
        return m
    }
    private static func gyldig(_ id: String) -> Bool { id.count < 80 && id.wholeMatch(of: #/[a-z0-9-]+\.(jpg|png|m4a)/#) != nil }

    private static func kall(_ metode: String, _ id: String, _ d: Data? = nil, type: String = "image/jpeg") async throws -> Data {
        var r = URLRequest(url: Config.url.appendingPathComponent(boette + id), timeoutInterval: 60)
        r.httpMethod = metode
        r.setValue(Config.key, forHTTPHeaderField: "apikey")
        r.setValue("Bearer \(try await API.shared.token())", forHTTPHeaderField: "Authorization")
        if let d { r.setValue(type, forHTTPHeaderField: "Content-Type"); r.setValue("true", forHTTPHeaderField: "x-upsert"); r.httpBody = d }
        let (svar, h) = try await URLSession.shared.data(for: r)
        let kode = (h as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(kode) else { throw APIError.http(kode, "") }
        return svar
    }

    /// Bare filer appen selv har laget (kameraet og opptakeren legger dem i mellomlageret)
    static func send(_ adresse: String) async throws -> [String: Any] {
        guard let url = URL(string: adresse), url.isFileURL else { throw RNHandlinger.Feil("Ugyldig") }
        let sti = url.resolvingSymlinksInPath().path, hjem = URL.homeDirectory.resolvingSymlinksInPath().path
        guard ["/Library/Caches/", "/tmp/", "/Documents/"].contains(where: { sti.hasPrefix(hjem + $0) }), let d = try? Data(contentsOf: url) else { throw RNHandlinger.Feil("Fant ikke fila") }
        let lyd = url.pathExtension.lowercased() == "m4a"
        var ut = d
        if !lyd {
            guard let b = UIImage(data: d), let liten = b.preparingThumbnail(of: b.size.krympet(til: 2000))?.jpegData(compressionQuality: 0.85) else { throw RNHandlinger.Feil("Ikke et bilde") }
            ut = liten
        }
        let id = UUID().uuidString.lowercased() + (lyd ? ".m4a" : ".jpg")
        try await legg(ut, id, type: lyd ? "audio/mp4" : "image/jpeg")
        return ["id": id, "adresse": try fil(id, ut)]
    }
    /// Et bilde tatt her: i den private mappa på serveren
    static func nytt(_ foto: Data) async throws -> [String: Any] {
        let id = UUID().uuidString.lowercased() + ".jpg", d = krympet(foto)
        try await legg(d, id)
        return ["id": id, "adresse": try fil(id, d)]
    }
    /// Bare på denne skjermen, så bildet kan vises med en gang
    static func midlertidig(_ foto: Data) throws -> [String: Any] {
        let id = UUID().uuidString.lowercased() + ".jpg"
        return ["id": id, "adresse": try fil(id, krympet(foto))]
    }
    private static func krympet(_ d: Data) -> Data { UIImage(data: d).flatMap { b in b.preparingThumbnail(of: b.size.krympet(til: 2000))?.jpegData(compressionQuality: 0.85) } ?? d }
    static func legg(_ d: Data, _ id: String, type: String = "image/jpeg") async throws { _ = try await kall("POST", id, d, type: type) }
    private static func fil(_ id: String, _ d: Data) throws -> String {
        let u = mappe.appending(path: id)
        try d.write(to: u, options: .atomic)
        return u.absoluteString
    }
    static func hent(_ id: String) async throws -> [String: Any] {
        guard gyldig(id) else { throw RNHandlinger.Feil("Ugyldig") }
        let u = mappe.appending(path: id)
        if FileManager.default.fileExists(atPath: u.path) { return ["id": id, "adresse": u.absoluteString] }
        return ["id": id, "adresse": try fil(id, try await kall("GET", id))]
    }
    static func slett(_ id: String) async throws {
        guard gyldig(id) else { throw RNHandlinger.Feil("Ugyldig") }
        _ = try await kall("DELETE", id)
        try? FileManager.default.removeItem(at: mappe.appending(path: id))
    }

    /// Bilde fra Home Assistant (printeren), som fil. Serveren vet hvilke som finnes.
    static func hus(_ navn: String) async throws -> [String: Any] {
        guard navn.count < 40, navn.allSatisfy({ $0.isASCII && $0.isLetter }) else { throw RNHandlinger.Feil("Ugyldig") }
        struct Svar: Decodable { let data: String }
        guard let d = Data(base64Encoded: try JSONDecoder().decode(Svar.self, from: try await API.shared.funksjon("bilde", ["navn": navn])).data) else { throw RNHandlinger.Feil("Bildet svarer ikke") }
        return ["adresse": try fil("hus-\(navn.lowercased()).jpg", d) + "?" + String(Int(Date().timeIntervalSince1970))]
    }
}

private extension CGSize {
    func krympet(til maks: CGFloat) -> CGSize {
        let k = min(1, maks / max(width, height, 1))
        return CGSize(width: (width * k).rounded(), height: (height * k).rounded())
    }
}

/// Holder widgetene med hans egne fliser ferske
@MainActor
final class EgneWidgeter {
    static let shared = EgneWidgeter()
    private var venter: Task<Void, Never>?

    /// Appen er framme: send det som er trykket i widgeten, og si hvilke kilder de trenger
    func framme() {
        guard Vegg.shared.profil == "Tor" else { return }
        var lagret = EgneFliser.les()
        let egne = RNBro.shared.egneFliser(), finnes = Set(egne.map(\.id))
        var endret = false
        for i in lagret.indices where !lagret[i].trykk.isEmpty && finnes.contains(lagret[i].id) {
            RNBro.shared.tell(lagret[i].id, lagret[i].trykk); lagret[i].trykk = []; endret = true
        }
        if endret { EgneFliser.skriv(lagret) }
        if egne.isEmpty, lagret.isEmpty { return }
        RNData.shared.ønskTilWidget(egne.reduce(into: Set<String>()) { $0.formUnion(EgenFlis.kilder($1.valg["beskrivelse"] as? [String: Any] ?? [:])) })
        planlegg()
    }
    func planlegg() {
        venter?.cancel()
        venter = Task { try? await Task.sleep(for: .seconds(2)); guard !Task.isCancelled else { return }; skriv() }
    }
    private func skriv() {
        let sto = EgneFliser.les()
        let ny = RNBro.shared.egneFliser().prefix(20).compactMap { f -> EgenFlisData? in
            guard let b = f.valg["beskrivelse"] as? [String: Any] else { return nil }
            var o: [String: Any] = ["beskrivelse": b]
            for n in ["logg", "for", "kryss"] { o[n] = f.valg[n] }
            // Post og penger følger valget på akkurat denne flisa, ikke om veggen er åpen nå: widgeten kan stå på låseskjermen
            var data = RNData.shared.forWidget(EgenFlis.kilder(b))
            if f.valg["naarLaast"] as? String != Låst.alltid.rawValue { for n in ["post", "penger", "moter"] where data[n] != nil { data[n] = ["status": "laast"] } }
            o["data"] = data
            guard JSONSerialization.isValidJSONObject(o), let d = try? JSONSerialization.data(withJSONObject: o, options: .sortedKeys), d.count < 400_000 else { return nil }
            return EgenFlisData(id: f.id, navn: b["navn"] as? String ?? "Flis", json: String(decoding: d, as: UTF8.self), trykk: sto.first { $0.id == f.id }?.trykk ?? [])
        }
        guard ny != sto else { return }
        EgneFliser.skriv(ny)
        WidgetCenter.shared.reloadTimelines(ofKind: "HjemEgen")
    }
}

/// Det chatten trenger for å se hva hver skjerm kjører, og hvordan den ser ut (Tor 28.12.2026)
@MainActor
enum Skjermstatus {
    static let bildeRad = "hjem.skjermbilde"
    private static var sist: (tekst: String, tid: Date)?

    /// Versjon, bro og kode, på raden «hjem.skjerm.<enhet>». Når noe er nytt, ellers hver sjette time.
    static func meld() async {
        guard API.shared.isLoggedIn, let enhet = UserDefaults.standard.string(forKey: "hjem.vegg.enhet") else { return }
        var v = RNKode.shared.info
        v["versjon"] = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        v["bygg"] = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
        v["navn"] = Vegger.shared.navn
        v["enhet"] = Vegger.erPad ? "ipad" : "iphone"
        v["ios"] = UIDevice.current.systemVersion
        guard let d = try? JSONSerialization.data(withJSONObject: v, options: .sortedKeys) else { return }
        let tekst = String(decoding: d, as: UTF8.self)
        if let sist, sist.tekst == tekst, Date().timeIntervalSince(sist.tid) < 6 * 3600 { return }
        v["sett"] = Dato.iso()
        guard let kropp = try? JSONSerialization.data(withJSONObject: ["id": "hjem.skjerm." + enhet, "data": ["v": v], "updated_at": Dato.iso()]) else { return }
        guard (try? await API.shared.rest("POST", "hjem_innstillinger", query: [URLQueryItem(name: "on_conflict", value: "id")], body: kropp, prefer: "resolution=merge-duplicates,return=minimal")) != nil else { return }
        sist = (tekst, .now)
    }

    /// Ingen flis viser e-post, penger, Helse eller noe av Elisabeths. Avgjøres av kildene som er i bruk, så det gjelder også
    /// fliser som ikke er laget ennå.
    static var kanAvbildes: Bool {
        !Naerhet.shared.nær && Vegg.shared.profil == "Tor" && !RNRest.lestAnnet && !RNData.shared.viserVernet && ElisabethOkt.shared.delt.isEmpty
    }

    /// Chatten har bedt om et bilde av skjermen. Bare når veggen er låst og ingen flis viser e-post, penger eller noe av Elisabeths.
    static func bilde(_ raw: Data) async {
        struct Rad: Decodable { struct V: Decodable { let bedt: Double }; let v: V }
        guard let bedt = try? JSONDecoder().decode(Rad.self, from: raw).v.bedt, abs(Date().timeIntervalSince1970 * 1000 - bedt) < 120_000,
              UIApplication.shared.applicationState == .active, kanAvbildes,
              let vindu = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first, vindu.rootViewController?.presentedViewController == nil,
              let enhet = UserDefaults.standard.string(forKey: "hjem.vegg.enhet")?.lowercased() else { return }
        let b = UIGraphicsImageRenderer(bounds: vindu.bounds).image { _ in vindu.drawHierarchy(in: vindu.bounds, afterScreenUpdates: false) }
        guard let d = b.jpegData(compressionQuality: 0.8) else { return }
        do { try await RNFiler.legg(d, "skjerm-\(enhet).jpg") } catch { if !(error is URLError) { Feillogg.logg("vegg.skjermbilde", hjemFeilkode(error)) } }
    }
}

/// Kameraet i galleriet, bedt om av en flis i React Native. Åpnes bare etter et trykk, og synes hele tiden det er på.
@MainActor
final class RNKamera {
    static let shared = RNKamera()
    private var venter: CheckedContinuation<Data?, Never>?
    /// nil: han avbrøt
    func ta() async -> Data? {
        guard venter == nil, Berøring.shared.trykket else { return nil }
        await RNBro.shared.ingenArk()
        return await withCheckedContinuation { c in venter = c; RNBro.shared.visSide = .kamera }
    }
    func ferdig(_ d: Data?) { venter?.resume(returning: d); venter = nil }
}
