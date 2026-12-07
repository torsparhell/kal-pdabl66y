import Foundation

/// Lenker i e-post åpnes i Brev, så du kan gjøre ting (f.eks. godkjenne en faktura i Fiken)
/// uten å forlate appen (Tor 3.12.2026). Mac: eget vindu med WKWebView; iPhone: Safari-arket (SFSafariViewController).
/// Innloggingen huskes i Brev. «Åpne i Safari» finnes alltid.
enum Nettleser {
    static let nokkel = "brev.lenkerIBrev"

    /// På som standard
    static var iBrev: Bool { UserDefaults.standard.object(forKey: nokkel) as? Bool ?? true }

    /// Nettsider (http/https) åpnes i Brev; mailto:, tel: og annet går til systemet
    static func skalApnesIBrev(_ url: URL) -> Bool {
        guard iBrev, let s = url.scheme?.lowercased() else { return false }
        return s == "http" || s == "https"
    }

    /// Google-lenker (Dokumenter, Regneark, Disk …) åpnes som kontoen e-posten kom til, ikke som den
    /// Google-kontoen nettleseren i Brev tilfeldigvis er logget inn med (Tor 7.12.2026).
    /// Google bytter selv til riktig konto, eller ber om innlogging for den, når lenka har `authuser`.
    static func forKonto(_ url: URL, konto: Account?) -> URL {
        guard let konto, konto.kind == .gmail, !konto.email.isEmpty,
              let host = url.host?.lowercased(), host == "google.com" || host.hasSuffix(".google.com"),
              var deler = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return url }
        var sporring = deler.queryItems ?? []
        guard !sporring.contains(where: { $0.name.lowercased() == "authuser" }) else { return url }
        sporring.append(URLQueryItem(name: "authuser", value: konto.email))
        deler.queryItems = sporring
        return deler.url ?? url
    }
}
