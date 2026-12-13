import Foundation

/// Standardsignaturene (Tor 2.12.2026): ligger i Supabase-tabellen brev_signaturer, funnet fra det Tor faktisk
/// har brukt i sendte e-poster. Kontoer uten egen signatur får den derfra. Endrer du signaturen i Brev, beholdes din.
enum SignaturAPI {
    private struct Rad: Decodable { let epost: String; let signatur: String }

    static func hent() async -> [String: String] {
        guard let tilgang = await GjorelisteInnlogging.tilgang(),
              let url = URL(string: Secrets.supabaseURL + "/rest/v1/brev_signaturer?select=epost,signatur") else { return [:] }
        var r = URLRequest(url: url)
        r.timeoutInterval = 20
        r.setValue(Secrets.supabaseAnonKey, forHTTPHeaderField: "apikey")
        r.setValue("Bearer " + tilgang, forHTTPHeaderField: "Authorization")
        guard let (data, response) = try? await URLSession.shared.data(for: r),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let rader = try? JSONDecoder().decode([Rad].self, from: data) else { return [:] }
        return Dictionary(rader.map { ($0.epost.lowercased(), $0.signatur) }, uniquingKeysWith: { a, _ in a })
    }
}

extension AccountStore {
    /// Fyller inn standardsignaturen der kontoen ikke har noen – bare én gang per konto. Tømmer du signaturen
    /// selv, skal den ikke komme tilbake ved neste oppstart (gk-brev-40, 13.12.2026).
    @MainActor
    func fillDefaultSignatures() async {
        let nøkkel = "brev.signatur.standardGitt"
        var gitt = Set(UserDefaults.standard.stringArray(forKey: nøkkel) ?? [])
        let før = gitt
        // Kontoer som alt har en signatur (fra før eller skrevet selv) er ferdige: tømmes den senere, er det ditt valg
        for account in accounts where !(account.signature?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "").isEmpty {
            gitt.insert(account.email.lowercased())
        }
        defer { if gitt != før { UserDefaults.standard.set(Array(gitt).sorted(), forKey: nøkkel) } }
        guard accounts.contains(where: { !gitt.contains($0.email.lowercased()) }) else { return }
        let defaults = await SignaturAPI.hent()
        guard !defaults.isEmpty else { return }
        for account in accounts {
            let epost = account.email.lowercased()
            let current = account.signature?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !gitt.contains(epost), current.isEmpty, let signatur = defaults[epost] else { continue }
            var updated = account
            updated.signature = signatur
            upsert(updated)
            gitt.insert(epost)
        }
    }
}
