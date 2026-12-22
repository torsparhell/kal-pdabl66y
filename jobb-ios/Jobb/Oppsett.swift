import Foundation
import Security

/// Interne adresser som ikke skal stå i den offentlige koden (01.12.2026).
/// Tor limer dem inn én gang under Innstillinger → Interne adresser. De lagres bare i nøkkelringen på telefonen.
enum Oppsett {
    private static let service = "no.sparhell.jobb.oppsett"

    /// Lenken til Forms-skjemaet «Lok til stamme» (https://forms.cloud.microsoft/…)
    static var skjema: String {
        get { hent("skjema") }
        set { lagre("skjema", newValue) }
    }

    /// Navnet på SharePoint-området (det som står etter /sites/ i adressen)
    static var spOmrade: String {
        get { hent("spOmrade") }
        set { lagre("spOmrade", newValue.replacingOccurrences(of: "/sites/", with: "").trimmingCharacters(in: CharacterSet(charactersIn: "/ "))) }
    }

    /// Mappen med vognopptak i «Delte dokumenter»
    static var voMappe: String {
        get { hent("voMappe") }
        set { lagre("voMappe", newValue.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))) }
    }

    /// Adressen til nettsiden for å registrere innsett og uttak av lok (fanen «Innsett og uttak», 0.4.19).
    /// Skrives uten https:// foran, legges det til.
    static var innsettUttak: String {
        get { hent("innsettUttak") }
        set {
            let v = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
            lagre("innsettUttak", v.isEmpty || v.contains("://") ? v : "https://" + v)
        }
    }

    /// Gyldig https-adresse med vertsnavn, ellers nil (fanen viser da «Legg inn adressen»)
    static var innsettUttakURL: URL? {
        guard let u = URL(string: innsettUttak), u.scheme?.lowercased() == "https", !(u.host ?? "").isEmpty else { return nil }
        return u
    }

    /// ATC-tabellen fra arbeidsgiverens prosedyre, som JSON (se ATCTabell). Flyttet ut av den offentlige koden 21.12.2026.
    static var atc: String {
        get { hent("atc") }
        set { lagre("atc", newValue) }
    }

    static var skjemaURL: URL? {
        guard let u = URL(string: skjema.trimmingCharacters(in: .whitespacesAndNewlines)), u.scheme == "https" else { return nil }
        return u
    }

    /// Full adresse til SharePoint-området, eller roten hvis området ikke er lagt inn
    static var spURL: URL {
        URL(string: "https://nsbas.sharepoint.com" + (spOmrade.isEmpty ? "/" : "/sites/" + spOmrade))!
    }

    static var komplett: Bool { skjemaURL != nil && !spOmrade.isEmpty && !voMappe.isEmpty }

    /// JavaScript som legger verdiene klar for skriptene (`window.__jobbOppsett`)
    static var js: String {
        let d: [String: String] = ["sp": spOmrade.isEmpty ? "" : "/sites/" + spOmrade,
                                   "spUrl": spOmrade.isEmpty ? "" : spURL.absoluteString,
                                   "vo": voMappe]
        let json = (try? JSONSerialization.data(withJSONObject: d)).map { String(decoding: $0, as: UTF8.self) } ?? "{}"
        // ATC-tabellen til Dagsverk-skallet (bare når den er lagt inn og lar seg lese)
        let atcJS = ATCTabell.les(atc) != nil ? atc : "null"
        return "window.__jobbOppsett = \(json); window.__jobbOppsett.atc = \(atcJS);"
    }

    /// Verdiene leses fra nøkkelringen én gang og huskes (feiljakt 22.12.2026): før var hvert oppslag et eget
    /// nøkkelring-kall – opptil åtte per nettvindu ved oppstart og flere per tegning av Innstillinger.
    /// Bare denne fila skriver til tjenesten, og `lagre` oppdaterer lageret, så det kan ikke bli stående gammelt.
    nonisolated(unsafe) private static var lager: [String: String] = [:]
    private static let lagerLas = NSLock()

    private static func hent(_ key: String) -> String {
        lagerLas.lock(); defer { lagerLas.unlock() }
        if let v = lager[key] { return v }
        let v = lesNokkelring(key)
        lager[key] = v
        return v
    }

    private static func lesNokkelring(_ key: String) -> String {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                kSecAttrAccount as String: key, kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return "" }
        return String(decoding: d, as: UTF8.self)
    }

    private static func lagre(_ key: String, _ value: String) {
        let v = value.trimmingCharacters(in: .whitespacesAndNewlines)
        lagerLas.lock(); defer { lagerLas.unlock() }
        lager[key] = nil   // leses fra nøkkelringen igjen ved neste oppslag, så lageret alltid er det som faktisk ble lagret
        let base: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: key]
        if v.isEmpty { SecItemDelete(base as CFDictionary); return }
        let attrs: [String: Any] = [kSecValueData as String: Data(v.utf8), kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        if SecItemUpdate(base as CFDictionary, attrs as CFDictionary) == errSecItemNotFound {
            SecItemAdd(base.merging(attrs) { $1 } as CFDictionary, nil)
        }
    }
}
