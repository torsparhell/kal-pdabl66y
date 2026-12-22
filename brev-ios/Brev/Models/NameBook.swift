import Foundation
import SwiftMail

/// Dine egne navn på e-postadresser (Tor 1.12.2026). Navnet i en e-post kommer fra avsenderens
/// adressebok («"Fornavn Etternavn" <leder@…>») og kan være feil. Trykker du på navnet, ser du hvor det
/// kommer fra og kan gi adressen ditt eget navn, som da brukes overalt i Brev.
enum NameBook {
    private static let key = "brev.navn"

    static func name(for address: String) -> String? {
        alleNavn[address.lowercased()]
    }

    /// Navnene i minnet: før ble hele ordboka lest fra UserDefaults for hver avsender i hver rad, i søk og i
    /// regel-treff (hakking, gk-brev-3-13). Leses på nytt når et navn endres.
    private final class Buffer: @unchecked Sendable {
        let lås = NSLock()
        var navn: [String: String]?
    }
    private static let buffer = Buffer()
    private static var alleNavn: [String: String] {
        buffer.lås.lock(); defer { buffer.lås.unlock() }
        if let n = buffer.navn { return n }
        let lest = (UserDefaults.standard.dictionary(forKey: key) as? [String: String]) ?? [:]
        buffer.navn = lest
        return lest
    }

    /// `synk`: send navnet til serveren, så iPhone og Mac har de samme navnene (Tor 5.12.2026)
    static func set(_ name: String?, for address: String, synk: Bool = true) {
        var all = (UserDefaults.standard.dictionary(forKey: key) as? [String: String]) ?? [:]
        let clean = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        all[address.lowercased()] = clean.isEmpty ? nil : clean
        UserDefaults.standard.set(all, forKey: key)
        buffer.lås.lock(); buffer.navn = all; buffer.lås.unlock()
        MailSearchQuery.glemSøkefelt()
        // Fjernes ditt navn, forsvinner de eldre navnene også (navnet i e-posten brukes igjen overalt)
        if clean.isEmpty, !tidligere(for: address).isEmpty {
            settTidligere([], for: address, synk: synk)
        }
        NotificationCenter.default.post(name: .brevNavnEndret, object: nil)
        if synk {
            let navn: String? = clean.isEmpty ? nil : clean
            if Thread.isMainThread { MainActor.assumeIsolated { NavnSynk.merkVenterNå(address) } }
            Task.detached(priority: .utility) { await NavnSynk.lastOpp(navn, for: address) }
        }
    }

    /// Alle dine egne navn (adresse → navn)
    static var alle: [String: String] { alleNavn }

    // MARK: Eldre navn (adresser som går på omgang, Tor 10.12.2026)

    /// Et eldre navn på adressen: brukes på e-post sendt før `til`. Nyere e-post får navnet over.
    /// Foreningen flytter e-postkontoene videre ved vervbytte, så «studieutvalg@» var Ola før
    /// og er Kari nå – de gamle e-postene skal fortsatt vise Ola.
    struct Tidligere: Codable, Hashable, Sendable {
        var til: Date
        var navn: String
    }

    private static let tidligereKey = "brev.navn.tidligere"
    nonisolated(unsafe) private static var tidligereBuffer: [String: [Tidligere]]?

    /// adresse → eldre navn, eldst først
    static var alleTidligere: [String: [Tidligere]] {
        if let tidligereBuffer { return tidligereBuffer }
        let data = UserDefaults.standard.data(forKey: tidligereKey)
        let alle = data.flatMap { try? JSONDecoder().decode([String: [Tidligere]].self, from: $0) } ?? [:]
        tidligereBuffer = alle
        return alle
    }

    static func tidligere(for address: String) -> [Tidligere] {
        alleTidligere[address.lowercased()] ?? []
    }

    /// Bytter ut alle de eldre navnene på adressen. `synk`: send til serveren (iPhone og Mac)
    static func settTidligere(_ liste: [Tidligere], for address: String, synk: Bool = true) {
        let nøkkel = address.lowercased()
        var alle = alleTidligere
        let ny = liste.filter { !$0.navn.trimmingCharacters(in: .whitespaces).isEmpty }.sorted { $0.til < $1.til }
        alle[nøkkel] = ny.isEmpty ? nil : ny
        lagreTidligere(alle)
        NotificationCenter.default.post(name: .brevNavnEndret, object: nil)
        if synk {
            Task.detached(priority: .utility) { await NavnSynk.lastOppTidligere(ny, for: nøkkel) }
        }
    }

    /// Hele lista fra serveren (NavnSynk.hent)
    static func erstattTidligere(_ alle: [String: [Tidligere]]) {
        guard alle != alleTidligere else { return }
        lagreTidligere(alle)
        NotificationCenter.default.post(name: .brevNavnEndret, object: nil)
    }

    private static func lagreTidligere(_ alle: [String: [Tidligere]]) {
        tidligereBuffer = alle
        MailSearchQuery.glemSøkefelt()
        UserDefaults.standard.set(try? JSONEncoder().encode(alle), forKey: tidligereKey)
    }

    /// Ditt navn på adressen for en e-post sendt `dato`: det eldre navnet som gjaldt da, ellers det vanlige
    static func name(for address: String, dato: Date?) -> String? {
        if let dato, let gammel = tidligere(for: address).first(where: { dato < $0.til }) {
            return gammel.navn
        }
        return name(for: address)
    }

    /// Som `display`, men med navnet som gjaldt da e-posten ble sendt
    static func display(_ a: EmailAddress, dato: Date?) -> String {
        name(for: a.address, dato: dato) ?? headerName(a) ?? a.address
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
