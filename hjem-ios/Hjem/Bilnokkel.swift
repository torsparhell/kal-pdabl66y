import CryptoKit
import Felles
import Security
import SwiftUI

#if !os(iOS)
/// De samme feilene som i RNBroMer.swift, som Macen ikke har med
enum RNHandlinger {
    struct Feil: Error { let tekst: String; init(_ t: String) { tekst = t } }
    struct Ukjent: Error { let tekst: String }
}
#endif

/// Bilen styres fra Tors egne skjermer (Tor 28.12.2026). Hver skjerm har sitt eget nøkkelpar i Secure Enclave, som ikke kan
/// hentes ut. Hver kommando signeres med handling, tid og engangsnummer, og serveren sjekker alt (Edge «hjem», «bil…»). En
/// innlogging alene kan altså ikke styre bilen. Skjermen melder seg inn selv i bakgrunnen. Alt er ett vanlig trykk, men Swift
/// må selv ha sett fingeren: koden over nett kan byttes, og skal aldri kunne åpne bilen av seg selv.
/// Macen har ingen kode over nett, og kan bare styre varmen (serveren: bil.bareVarme i hjem_server).
@MainActor
final class Bilnøkkel: ObservableObject {
    static let shared = Bilnøkkel()

    @Published private(set) var godkjent = UserDefaults.standard.bool(forKey: "bil.godkjent")
    /// Hvorfor denne skjermen ikke kan styre bilen, når den ikke kan det
    @Published private(set) var melding: String?
    private var prøvd = Date.distantPast
    private var melder: Task<Void, Never>?

    #if os(iOS)
    static let kommandoer: Set<String> = ["laasOpp", "bagasje", "frunk", "ladeport", "vinduer", "laas", "klimaPaa", "klimaAv", "bagasjeIgjen", "ladeportIgjen", "vinduerIgjen"]
    #else
    static let kommandoer = varme
    #endif
    static let varme: Set<String> = ["klimaPaa", "klimaAv"]
    /// Å låse og lukke virker alltid. Dette åpner bilen, og trenger at veggen er åpen.
    static let åpner: Set<String> = ["laasOpp", "bagasje", "frunk", "ladeport", "vinduer"]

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
            // Bilen kan bruke tid på å våkne. Appen venter lenger enn serveren gjør, så svaret er serverens.
            return try JSONSerialization.jsonObject(with: await API.shared.egenFunksjon("hjem/" + hva, data, tid: 75)) as? [String: Any] ?? [:]
        } catch APIError.http(let kode, let tekst) where [400, 403, 409, 429, 503].contains(kode) && !tekst.isEmpty {
            throw RNHandlinger.Feil(tekst)   // serverens egne norske svar
        }
    }

    // MARK: Kommandoer

    /// `flis`: knappen er tegnet av Swift. Varmen virker da på alle profilene, som før, men signert.
    func kall(_ handling: String, flis: Bool = false) async throws -> [String: Any] {
        guard Self.kommandoer.contains(handling) else { throw RNHandlinger.Feil("Ukjent handling") }
        #if os(iOS)
        guard Vegg.shared.profil == "Tor" || (flis && Self.varme.contains(handling)) else { throw RNHandlinger.Feil("Bare på Tors profil") }
        guard !Self.åpner.contains(handling) || Naerhet.shared.nær else { throw RNHandlinger.Feil("Lås opp veggen først") }
        guard UIApplication.shared.applicationState == .active else { throw RNHandlinger.Feil("Hjemme må være framme") }
        // Fingeren er sett av Swift, ikke meldt av koden over nett
        guard Berøring.shared.trykket else { throw RNHandlinger.Feil("Trykk på knappen") }
        #endif
        if !godkjent { await meldInn(tving: true) }
        guard godkjent, let n = try nøkkel(lag: false) else { throw RNHandlinger.Feil(melding ?? "Denne skjermen kan ikke styre bilen ennå. Si fra i chatten, så ordnes det") }
        do {
            let svar = try await kallTjener("bil", signert(handling, n))
            if svar["ukjent"] as? Bool == true { throw URLError(.timedOut) }
            return ["svar": svar["svar"] as? String ?? "Svarer ikke", "tilstand": svar["tilstand"] ?? NSNull()]
        } catch let e as URLError where e.code != .notConnectedToInternet && e.code != .cannotFindHost && e.code != .cannotConnectToHost && e.code != .dnsLookupFailed {
            // Kommandoen kan være utført. Hent det bilen sier, i stedet for å påstå noe.
            #if os(iOS)
            Task { for s in [2, 15] { try? await Task.sleep(for: .seconds(s)); await RNHusdata.shared.hent() } }
            #endif
            throw RNHandlinger.Ukjent(tekst: "Vet ikke om bilen svarte")
        } catch let f as RNHandlinger.Feil where f.tekst.contains("ikke meldt inn") {
            sett(false)
            throw RNHandlinger.Feil("Denne skjermen kan ikke styre bilen ennå. Si fra i chatten, så ordnes det")
        }
    }

    // MARK: Innmelding

    private func sett(_ på: Bool) { godkjent = på; UserDefaults.standard.set(på, forKey: "bil.godkjent") }

    /// Skjermen melder seg inn i bakgrunnen, høyst én gang i timen til det går. Tor merker ingenting.
    func meldInn(tving: Bool = false) async {
        if let melder { await melder.value; return }
        guard !godkjent, API.shared.isLoggedIn, tving || Date().timeIntervalSince(prøvd) > 3600 else { return }
        #if os(iOS)
        guard Vegg.shared.profil == "Tor" else { return }
        let navn = Vegger.shared.navn.isEmpty ? UIDevice.current.name : Vegger.shared.navn
        #else
        let navn = "Mac"
        #endif
        prøvd = .now
        let jobb = Task { [weak self] in
            guard let self else { return }
            do {
                guard let n = try nøkkel(lag: true) else { return }
                var data = try signert("meldInn", n)
                data["navn"] = String(navn.prefix(40))
                data["nokkel"] = n.publicKey.rawRepresentation.base64EncodedString()
                if try await kallTjener("bil-meld-inn", data)["kjent"] as? Bool == true { melding = nil; sett(true) }
            } catch {
                guard !erAvbrutt(error) else { return }
                melding = (error as? RNHandlinger.Feil)?.tekst ?? hjemFeiltekst(error)
                #if !os(iOS)
                if melding?.contains("ikke styre bilen ennå") == true { return }   // innmeldingen er lukket: ventet, ingen feil
                #endif
                Feillogg.logg("bil.innmelding", (error as? RNHandlinger.Feil)?.tekst ?? hjemFeilkode(error))
            }
        }
        melder = jobb
        await jobb.value
        melder = nil
    }
}
