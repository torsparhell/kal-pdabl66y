import CryptoKit
import Felles
import Security
import SwiftUI

/// Bilen styres fra skjermer Tor har godkjent (Tor 28.12.2026). Hver skjerm har sitt eget nøkkelpar i Secure Enclave, som
/// ikke kan hentes ut. Hver kommando signeres med handling, tid og engangsnummer, og serveren sjekker alt (Edge «hjem»,
/// handlingene «bil…»). En innlogging alene kan altså ikke styre bilen. En ny skjerm godkjennes med et trykk på en av
/// bryterne hjemme. Å låse opp og åpne krever i tillegg at Swift selv har sett en finger holdt nede: koden over nett kan byttes.
@MainActor
final class Bilnøkkel: ObservableObject {
    static let shared = Bilnøkkel()
    struct Skjerm: Decodable, Identifiable, Equatable { let id: String; let navn: String; let laget: String; let sist: String? }

    @Published private(set) var skjermer: [Skjerm] = []
    @Published private(set) var godkjent = UserDefaults.standard.bool(forKey: "bil.godkjent")
    @Published private(set) var venter = false
    @Published private(set) var melding: String?
    /// Hva han skal gjøre for å godkjenne skjermen, og når tiden er ute
    @Published private(set) var tekst: String?
    @Published private(set) var til: Date?

    /// Åpner noe: krever at fingeren holdes
    static let åpner: Set<String> = ["laasOpp", "bagasje", "frunk", "ladeport", "vinduer"]
    static let andre: Set<String> = ["laas", "klimaPaa", "klimaAv", "ladeportIgjen", "vinduerIgjen"]

    private static let konto = "bil.nokkel"

    private static func oppslag() -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "no.sparhell.hjem.bil", kSecAttrAccount as String: konto,
         kSecUseDataProtectionKeychain as String: true]
    }

    /// Nøkkelen kan bare brukes på akkurat denne enheten. Det som lagres, er en kryptert henvisning til Secure Enclave.
    private func nøkkel(lag: Bool) throws -> SecureEnclave.P256.Signing.PrivateKey? {
        var q = Self.oppslag()
        q[kSecReturnData as String] = true
        var svar: CFTypeRef?
        if SecItemCopyMatching(q as CFDictionary, &svar) == errSecSuccess, let d = svar as? Data { return try SecureEnclave.P256.Signing.PrivateKey(dataRepresentation: d) }
        guard lag else { return nil }
        guard SecureEnclave.isAvailable else { throw RNHandlinger.Feil("Denne enheten har ikke Secure Enclave") }
        let ny = try SecureEnclave.P256.Signing.PrivateKey()
        var inn = Self.oppslag()
        inn[kSecValueData as String] = ny.dataRepresentation
        inn[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        SecItemDelete(Self.oppslag() as CFDictionary)
        guard SecItemAdd(inn as CFDictionary, nil) == errSecSuccess else { throw RNHandlinger.Feil("Fikk ikke lagret nøkkelen") }
        return ny
    }

    private static func id(_ n: SecureEnclave.P256.Signing.PrivateKey) -> String {
        SHA256.hash(data: n.publicKey.rawRepresentation).prefix(16).map { String(format: "%02x", $0) }.joined()
    }

    /// Meldingen som signeres. Den samme settes sammen på serveren.
    static func melding(_ skjerm: String, _ handling: String, _ tid: Int, _ nummer: String) -> Data { Data("hjem-bil|\(skjerm)|\(handling)|\(tid)|\(nummer)".utf8) }

    private func signert(_ handling: String, _ n: SecureEnclave.P256.Signing.PrivateKey) throws -> [String: Any] {
        let id = Self.id(n), tid = Int(Date().timeIntervalSince1970 * 1000), nummer = UUID().uuidString.lowercased()
        let s = try n.signature(for: Self.melding(id, handling, tid, nummer))
        return ["skjerm": id, "handling": handling, "tid": tid, "nummer": nummer, "signatur": s.rawRepresentation.base64EncodedString()]
    }

    private func kallTjener(_ hva: String, _ data: [String: Any]) async throws -> [String: Any] {
        do {
            return try JSONSerialization.jsonObject(with: await API.shared.funksjon(hva, data)) as? [String: Any] ?? [:]
        } catch APIError.http(let kode, let tekst) where [400, 403, 409, 429, 503].contains(kode) && !tekst.isEmpty {
            throw RNHandlinger.Feil(tekst)   // serverens egne norske svar
        }
    }

    // MARK: Kommandoer

    func kall(_ handling: String) async throws -> [String: Any] {
        guard Self.åpner.contains(handling) || Self.andre.contains(handling) else { throw RNHandlinger.Feil("Ukjent handling") }
        guard Vegg.shared.profil == "Tor" else { throw RNHandlinger.Feil("Bare på Tors profil") }
        guard UIApplication.shared.applicationState == .active else { throw RNHandlinger.Feil("Hjemme må være framme") }
        // Fingeren er sett av Swift, ikke meldt av koden over nett
        guard Berøring.shared.trykket(minst: Self.åpner.contains(handling) ? 0.5 : 0) else { throw RNHandlinger.Feil(Self.åpner.contains(handling) ? "Hold inne for å åpne" : "Trykk på knappen") }
        guard let n = try nøkkel(lag: false) else { throw RNHandlinger.Feil("Slå på bilen for denne skjermen i Innstillinger") }
        let svar = try await kallTjener("bil", signert(handling, n))
        return ["svar": svar["svar"] as? String ?? "Svarer ikke", "tilstand": svar["tilstand"] ?? NSNull()]
    }

    // MARK: Godkjenning

    /// Sender den offentlige nøkkelen, og venter til en bryter hjemme er trykket (høyst to minutter)
    func godkjenn() async {
        guard !venter else { return }
        venter = true; melding = nil; tekst = nil; til = nil
        defer { venter = false; tekst = nil; til = nil }
        do {
            guard let n = try nøkkel(lag: true) else { return }
            let navn = Vegger.shared.navn.isEmpty ? UIDevice.current.name : Vegger.shared.navn
            let start = try await kallTjener("bil-ny-skjerm", ["skjerm": Self.id(n), "navn": String(navn.prefix(40)), "nokkel": n.publicKey.rawRepresentation.base64EncodedString()])
            if start["godkjent"] as? Bool == true { await hent(); return }
            tekst = start["tekst"] as? String
            til = (start["til"] as? Double).map { Date(timeIntervalSince1970: $0 / 1000) }
            for _ in 0..<28 {
                try await Task.sleep(for: .seconds(4))
                let s = try await kallTjener("bil-godkjenn", signert("godkjenn", n))
                if s["godkjent"] as? Bool == true {
                    godkjent = true
                    UserDefaults.standard.set(true, forKey: "bil.godkjent")
                    await hent()
                    return
                }
            }
            melding = "Bryteren ble ikke holdt inne i tide. Prøv igjen."
        } catch {
            guard !erAvbrutt(error) else { return }
            melding = (error as? RNHandlinger.Feil)?.tekst ?? hjemFeiltekst(error)
            Feillogg.logg("bil.godkjenning", hjemFeilkode(error))
        }
    }

    func hent() async {
        guard let d = try? await API.shared.funksjon("bil-skjermer") else { return }
        struct Svar: Decodable { let skjermer: [Skjerm] }
        guard let s = try? JSONDecoder().decode(Svar.self, from: d) else { return }
        skjermer = s.skjermer
        let her = (try? nøkkel(lag: false)).flatMap { $0 }.map(Self.id)
        godkjent = skjermer.contains { $0.id == her }
        UserDefaults.standard.set(godkjent, forKey: "bil.godkjent")
    }

    func fjern(_ s: Skjerm) async {
        do { _ = try await kallTjener("bil-fjern-skjerm", ["skjerm": s.id]); await hent() } catch { melding = hjemFeiltekst(error) }
    }
}

/// Innstillinger: «Styr bilen fra denne skjermen», og skjermene som er godkjent
struct BilRad: View {
    @ObservedObject private var bil = Bilnøkkel.shared

    var body: some View {
        Section {
            if bil.venter {
                HStack(spacing: 12) { ProgressView(); Text(bil.tekst ?? "Et øyeblikk") }
            } else if bil.godkjent {
                Label("Denne skjermen kan styre bilen", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
            } else {
                Button { Task { await bil.godkjenn() } } label: { Label("Styr bilen fra denne skjermen", systemImage: "car.fill") }
            }
            if let m = bil.melding { Text(m).font(.footnote).foregroundStyle(.orange) }
            ForEach(bil.skjermer) { s in
                HStack {
                    Text(s.navn)
                    Spacer()
                    Button { Task { await bil.fjern(s) } } label: { KnappEtikett(tekst: "Fjern", symbol: "minus.circle") }.buttonStyle(.bordered)
                }
            }
        } header: {
            Text("Bilen")
        } footer: {
            Text("Godkjennes én gang per skjerm. Låse opp og åpne krever at du holder inne.")
        }
        .task { await bil.hent() }
    }
}
