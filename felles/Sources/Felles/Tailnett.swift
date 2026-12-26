import Foundation
import Security

/// Tilkobling til Tors egne tjenester på PC-en gjennom Tailscale (Brev: e-postkopien, Lokal KI: språkmodellene).
/// Flyttet hit fra Brevs VisningSok 26.12.2026, så reglene er de samme i alle appene.
public enum Tailnett {
    /// Bare https rett til en maskin i et Tailscale-nett. Hele teksten må passe, så verken brukernavn, sti, spørring eller et
    /// domene som bare inneholder «ts.net» slipper gjennom. Samme regel som ADRESSE i epostkopi/tailnett.py.
    public static func godkjent(_ adresse: String) -> URL? {
        guard adresse.wholeMatch(of: #/https://[a-z0-9\-]{1,63}\.[a-z0-9\-]{1,63}\.ts\.net(:[0-9]{1,5})?/#) != nil else { return nil }
        return URL(string: adresse)
    }

    /// Et svar som ber om å gå til en annen adresse, følges aldri: nøkkel og innhold skal bare til maskinen Tor koblet til
    public final class IngenVideresending: NSObject, URLSessionTaskDelegate {
        public func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                               newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) { completionHandler(nil) }
    }
}

/// Én liten verdi i appens nøkkelring som følger med til Mac og iPhone gjennom iCloud-nøkkelringen.
/// (Brev har sin egen `Keychain` med flytting fra eldre versjoner. Nye apper bruker denne.)
public struct SynketNokkelring: Sendable {
    public let tjeneste: String
    public init(tjeneste: String) { self.tjeneste = tjeneste }

    private func base(_ konto: String) -> [String: Any] {
        var q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: tjeneste,
                                kSecAttrAccount as String: konto]
        #if os(macOS)
        q[kSecUseDataProtectionKeychain as String] = true
        #endif
        return q
    }

    public func les(_ konto: String) -> Data? {
        var q = base(konto)
        q[kSecAttrSynchronizable as String] = kSecAttrSynchronizableAny
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var ut: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &ut) == errSecSuccess else { return nil }
        return ut as? Data
    }

    /// nil sletter. Feiler lagringen med synk, lagres verdien bare på denne enheten.
    @discardableResult
    public func lagre(_ data: Data?, _ konto: String) -> Bool {
        let gammel = les(konto)
        var bort = base(konto)
        bort[kSecAttrSynchronizable as String] = kSecAttrSynchronizableAny
        SecItemDelete(bort as CFDictionary)
        guard let data else { return true }
        for (verdi, ok) in [(data, true)] + (gammel.map { [($0, false)] } ?? []) {
            for synk in [true, false] {
                var q = base(konto)
                q[kSecValueData as String] = verdi
                q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
                q[kSecAttrSynchronizable as String] = synk
                if SecItemAdd(q as CFDictionary, nil) == errSecSuccess { return ok }
            }
        }
        return false
    }
}
