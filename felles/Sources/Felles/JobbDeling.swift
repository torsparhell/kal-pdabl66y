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

    // Delt i flere små elementer (27.12.2026): vaktene i «deling» og hver skjerm i «skjerm-<dato>», så en stor
    // Dagsverk-skjerm aldri holder igjen vaktene i synken. «skjermer» i hovedelementet står tom, så eldre lesere virker.
    private static let hovedkonto = "deling"
    private static let skjermPrefiks = "skjerm-"

    /// nil = alle elementene delingen har
    private static func oppslag(_ konto: String?) -> [String: Any] {
        var q: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "no.sparhell.jobb",
            kSecAttrAccessGroup as String: "58JTXHRBED.no.sparhell.jobb.deling",
            kSecAttrSynchronizable as String: true,
            kSecUseDataProtectionKeychain as String: true]
        if let konto { q[kSecAttrAccount as String] = konto }
        return q
    }

    private static func hent(_ konto: String) -> (data: Data?, status: OSStatus) {
        var q = oppslag(konto)
        q[kSecReturnData as String] = true
        var svar: CFTypeRef?
        let status = SecItemCopyMatching(q as CFDictionary, &svar)
        guard status == errSecSuccess else { return (nil, status) }
        guard let pakket = svar as? Data, let data = try? (pakket as NSData).decompressed(using: .zlib) as Data
        else { return (nil, errSecDecode) }
        return (data, status)
    }

    private static func skjermdatoer() -> [String] {
        var q = oppslag(nil)
        q[kSecReturnAttributes as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitAll
        var svar: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &svar) == errSecSuccess, let rader = svar as? [[String: Any]] else { return [] }
        return rader.compactMap { $0[kSecAttrAccount as String] as? String }
            .filter { $0.hasPrefix(skjermPrefiks) }
            .map { String($0.dropFirst(skjermPrefiks.count)) }
    }

    private static func skjerm(_ dato: String) -> String? {
        hent(skjermPrefiks + dato).data.flatMap { String(data: $0, encoding: .utf8) }
    }

    public static func les() -> JobbDeling? { lesMedStatus().deling }

    /// Delingen og SecItem-statusen for vaktene (errSecSuccess når alt gikk bra), til diagnose. Aldri innholdet.
    public static func lesMedStatus() -> (deling: JobbDeling?, status: OSStatus) {
        let (data, status) = hent(hovedkonto)
        guard let data else { return (nil, status) }
        guard var d = try? JSONDecoder().decode(JobbDeling.self, from: data) else { return (nil, errSecDecode) }
        for dato in skjermdatoer() {
            if let html = skjerm(dato) { d.skjermer[dato] = html }
        }
        return (d, status)
    }

    private static func skriv(_ konto: String, _ data: Data) -> OSStatus {
        guard let pakket = try? (data as NSData).compressed(using: .zlib) as Data else { return errSecParam }
        let status = SecItemUpdate(oppslag(konto) as CFDictionary, [kSecValueData as String: pakket] as CFDictionary)
        guard status == errSecItemNotFound else { return status }
        var q = oppslag(konto)
        q[kSecValueData as String] = pakket
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        return SecItemAdd(q as CFDictionary, nil)
    }

    /// Skriver det som er endret. Gir errSecSuccess, eller den første feilkoden.
    @discardableResult
    public func lagre() -> OSStatus {
        var feil = errSecSuccess
        var hoved = self
        hoved.skjermer = [:]
        let gammel = Self.hent(Self.hovedkonto).data.flatMap { try? JSONDecoder().decode(JobbDeling.self, from: $0) }
        if hoved != gammel {
            guard let data = try? JSONEncoder().encode(hoved) else { return errSecParam }
            feil = Self.skriv(Self.hovedkonto, data)
        }
        for (dato, html) in skjermer where Self.skjerm(dato) != html {
            let status = Self.skriv(Self.skjermPrefiks + dato, Data(html.utf8))
            if feil == errSecSuccess { feil = status }
        }
        for dato in Self.skjermdatoer() where skjermer[dato] == nil {
            SecItemDelete(Self.oppslag(Self.skjermPrefiks + dato) as CFDictionary)
        }
        return feil
    }

    public static func slett() { SecItemDelete(oppslag(nil) as CFDictionary) }
}
