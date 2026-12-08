import Foundation
import SwiftMail

/// Dine egne navn på e-postadresser (Tor 1.12.2026). Navnet i en e-post kommer fra avsenderens
/// adressebok («"Mary Ohlanders" <leder@…>») og kan være feil. Trykker du på navnet, ser du hvor det
/// kommer fra og kan gi adressen ditt eget navn, som da brukes overalt i Brev.
enum NameBook {
    private static let key = "brev.navn"

    static func name(for address: String) -> String? {
        let all = UserDefaults.standard.dictionary(forKey: key) as? [String: String]
        return all?[address.lowercased()]
    }

    /// `synk`: send navnet til serveren, så iPhone og Mac har de samme navnene (Tor 5.12.2026)
    static func set(_ name: String?, for address: String, synk: Bool = true) {
        var all = (UserDefaults.standard.dictionary(forKey: key) as? [String: String]) ?? [:]
        let clean = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        all[address.lowercased()] = clean.isEmpty ? nil : clean
        UserDefaults.standard.set(all, forKey: key)
        NotificationCenter.default.post(name: .brevNavnEndret, object: nil)
        if synk {
            let navn: String? = clean.isEmpty ? nil : clean
            Task.detached(priority: .utility) { await NavnSynk.lastOpp(navn, for: address) }
        }
    }

    /// Alle dine egne navn (adresse → navn)
    static var alle: [String: String] {
        (UserDefaults.standard.dictionary(forKey: key) as? [String: String]) ?? [:]
    }

    /// Navnet som står i selve e-posten (uten ditt eget)
    static func headerName(_ a: EmailAddress) -> String? {
        rensetNavn(a.name)
    }

    /// Fjerner «undefined»/«null»/«None» som avsendere med feil i koden sin skriver inn i navnet
    /// (LinkedIn: «Tor undefined», Tor 9.12.2026)
    static func rensetNavn(_ navn: String?) -> String? {
        let n = navn?.trimmingCharacters(in: CharacterSet(charactersIn: "\"' ")) ?? ""
        let søppel: Set<String> = ["undefined", "null", "none", "nil", "(null)", "nan"]
        let ord = n.split(whereSeparator: \.isWhitespace).filter { !søppel.contains($0.lowercased()) }
        let renset = ord.joined(separator: " ")
        return renset.isEmpty ? nil : renset
    }

    /// Navnet som vises: ditt eget først, så navnet i e-posten, så adressen
    static func display(_ a: EmailAddress) -> String {
        name(for: a.address) ?? headerName(a) ?? a.address
    }
}

extension Notification.Name {
    static let brevNavnEndret = Notification.Name("brevNavnEndret")
}

extension EmailAddress: @retroactive Identifiable {
    public var id: String { address.lowercased() }
}
