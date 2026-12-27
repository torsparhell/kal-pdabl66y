import Foundation
import Security

/// Dagsverk og TPO-vakter fra Jobb til Hjemme (Tor 27.12.2026: «Ja synk via iCloud»).
/// Ligger i Tors egen iCloud-nøkkelring (ende-til-ende-kryptert) i en tilgangsgruppe bare Jobb og Hjem har.
/// Ingenting går til Supabase eller noen annen server.
public struct JobbDeling: Codable, Equatable {
    public struct Oppgave: Codable, Equatable {
        public var tid: String
        public var strekning: String
        public var tekst: String
        public init(tid: String, strekning: String, tekst: String) {
            self.tid = tid; self.strekning = strekning; self.tekst = tekst
        }
    }
    public struct Vakt: Codable, Equatable {
        public var dato: String       // yyyy-MM-dd
        public var nummer: String
        public var start: Date
        public var slutt: Date
        public var fra: String
        public var til: String
        public var oppgaver: [Oppgave]
        public init(dato: String, nummer: String, start: Date, slutt: Date, fra: String, til: String, oppgaver: [Oppgave]) {
            self.dato = dato; self.nummer = nummer; self.start = start; self.slutt = slutt
            self.fra = fra; self.til = til; self.oppgaver = oppgaver
        }
    }

    public var vakter: [Vakt] = []
    public var hentet: Date?
    /// Selve Dagsverk-skjermen (ferdig HTML) per dato
    public var skjermer: [String: String] = [:]

    public init() {}

    private static var oppslag: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "no.sparhell.jobb",
         kSecAttrAccount as String: "deling",
         kSecAttrAccessGroup as String: "58JTXHRBED.no.sparhell.jobb.deling",
         kSecAttrSynchronizable as String: true,
         kSecUseDataProtectionKeychain as String: true]
    }

    public static func les() -> JobbDeling? {
        var q = oppslag
        q[kSecReturnData as String] = true
        var svar: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &svar) == errSecSuccess, let pakket = svar as? Data,
              let data = try? (pakket as NSData).decompressed(using: .zlib) as Data else { return nil }
        return try? JSONDecoder().decode(JobbDeling.self, from: data)
    }

    public func lagre() {
        guard let data = try? JSONEncoder().encode(self),
              let pakket = try? (data as NSData).compressed(using: .zlib) as Data else { return }
        let ny = [kSecValueData as String: pakket]
        if SecItemUpdate(Self.oppslag as CFDictionary, ny as CFDictionary) == errSecItemNotFound {
            var q = Self.oppslag
            q[kSecValueData as String] = pakket
            q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
            SecItemAdd(q as CFDictionary, nil)
        }
    }

    public static func slett() { SecItemDelete(oppslag as CFDictionary) }
}
