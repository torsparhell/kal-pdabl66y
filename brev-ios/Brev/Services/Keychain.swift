import Foundation
import Security

/// Passord og Google-innlogging lagres i nøkkelringen, aldri i vanlige innstillinger.
/// Fra 0.24 synkes de med iCloud-nøkkelringen (kSecAttrSynchronizable), så kontoene virker
/// på både iPhone og Mac uten å logge inn på nytt. Krever at iCloud-nøkkelring er på.
enum Keychain {
    private static let service = "no.sparhell.brev"

    private static func base(_ account: String) -> [String: Any] {
        var q: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        #if os(macOS)
        q[kSecUseDataProtectionKeychain as String] = true
        #endif
        return q
    }

    static func setData(_ data: Data, for account: String) {
        if Skjermtest.på { return }
        glemSkjemaLager()
        // Det som ligger der fra før, tas vare på: feiler begge forsøkene under, legges det tilbake, så
        // passordet eller Google-innloggingen ikke forsvinner (feiljakt b06-07, 12.12.2026)
        let gammel = lagret(account)
        var del = base(account)
        del[kSecAttrSynchronizable as String] = kSecAttrSynchronizableAny
        SecItemDelete(del as CFDictionary)
        var item = base(account)
        item[kSecValueData as String] = data
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        item[kSecAttrSynchronizable as String] = true
        if SecItemAdd(item as CFDictionary, nil) != errSecSuccess {
            // Synk ikke tilgjengelig: lagre bare på denne enheten
            item[kSecAttrSynchronizable as String] = false
            if SecItemAdd(item as CFDictionary, nil) != errSecSuccess, let gammel {
                item[kSecValueData as String] = gammel
                SecItemAdd(item as CFDictionary, nil)
            }
        }
    }

    /// Bare oppslaget i den vanlige nøkkelringen (uten flytting fra den gamle Mac-nøkkelringen)
    private static func lagret(_ account: String) -> Data? {
        if Skjermtest.på { return nil }
        var query = base(account)
        query[kSecAttrSynchronizable as String] = kSecAttrSynchronizableAny
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess else { return nil }
        return result as? Data
    }

    static func data(for account: String) -> Data? {
        if Skjermtest.på { return nil }
        var query = base(account)
        query[kSecAttrSynchronizable as String] = kSecAttrSynchronizableAny
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        if SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess { return result as? Data }
        #if os(macOS)
        // Eldre Mac-versjoner lagret i den gamle fil-nøkkelringen: flytt det over så det synkes
        let legacy: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var old: AnyObject?
        if SecItemCopyMatching(legacy as CFDictionary, &old) == errSecSuccess, let d = old as? Data {
            setData(d, for: account)
            return d
        }
        #endif
        return nil
    }

    static func delete(_ account: String) {
        if Skjermtest.på { return }
        glemSkjemaLager()
        var query = base(account)
        query[kSecAttrSynchronizable as String] = kSecAttrSynchronizableAny
        SecItemDelete(query as CFDictionary)
    }

    static func setPassword(_ password: String, for id: UUID) { setData(Data(password.utf8), for: id.uuidString) }

    static func password(for id: UUID) -> String? {
        data(for: id.uuidString).flatMap { String(data: $0, encoding: .utf8) }
    }

    static func deletePassword(for id: UUID) { delete(id.uuidString) }

    // Til startverdien i kontoskjemaene (Innstillinger på iPhone og Mac). Skjemaet bygges på nytt ved hver tegning
    // av Innstillinger, og leste da nøkkelringen på hovedtråden for hver konto, hver gang – enda bare den første
    // verdien brukes (yt-brev-17/25). Her huskes svaret i tre sekunder, og glemmes straks Brev skriver til eller
    // sletter fra nøkkelringen, så et skjema som åpnes aldri får et gammelt passord.
    private static let skjemaLås = NSLock()
    nonisolated(unsafe) private static var skjemaLager: [UUID: (verdi: String?, tid: Date)] = [:]

    private static func glemSkjemaLager() {
        skjemaLås.lock(); skjemaLager.removeAll(); skjemaLås.unlock()
    }

    static func passordTilSkjema(for id: UUID) -> String? {
        skjemaLås.lock()
        if let husket = skjemaLager[id], Date().timeIntervalSince(husket.tid) < 3 {
            skjemaLås.unlock()
            return husket.verdi
        }
        skjemaLås.unlock()
        let verdi = password(for: id)
        skjemaLås.lock(); skjemaLager[id] = (verdi, Date()); skjemaLås.unlock()
        return verdi
    }

    /// Lagrer et passord som bare lå på denne enheten på nytt, så det synkes (kjøres ved oppstart)
    /// Svarer true når det ikke er mer å gjøre for denne kontoen (flyttet nå, eller ingenting lå bare på enheten).
    /// False når nøkkelringen ikke kunne leses (for eksempel låst) – da prøves det igjen ved neste oppstart.
    @discardableResult
    static func migrateToSync(_ id: UUID) -> Bool {
        if Skjermtest.på { return true }
        var query = base(id.uuidString)
        query[kSecAttrSynchronizable as String] = false
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return true }
        guard status == errSecSuccess, let d = result as? Data else { return false }
        setData(d, for: id.uuidString)
        return true
    }
}
