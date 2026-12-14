// FELLES KALENDER (felles/Kalender) – se felles/README.md.
// Feil Tor får se i kalenderen lagres i `app_feil`, så Claude finner dem igjen (Tor 8.12.2026: «se der først»).
// Stille: feiler lagringen, merker ingen noe.
import Foundation

enum KalenderFeil {
    static func logg(_ sted: String, _ melding: String, detaljer: [String: String] = [:]) {
        #if os(macOS)
        let plattform = "mac"
        #else
        let plattform = "ios"
        #endif
        let info = Bundle.main.infoDictionary ?? [:]
        let versjon = "\(info["CFBundleShortVersionString"] ?? "?") (\(info["CFBundleVersion"] ?? "?"))"
        Task.detached(priority: .utility) {
            let rad: [String: Any] = [
                "app": await KalenderApp.navn.lowercased(), "plattform": plattform, "versjon": versjon, "sted": sted,
                "melding": String(melding.prefix(1500)),
                "detaljer": detaljer.mapValues { String($0.prefix(3000)) },
            ]
            guard let kropp = try? JSONSerialization.data(withJSONObject: rad) else { return }
            var r = URLRequest(url: Supabase.url.appendingPathComponent("rest/v1/app_feil"), timeoutInterval: 20)
            r.httpMethod = "POST"
            r.setValue(Supabase.nokkel, forHTTPHeaderField: "apikey")
            r.setValue("application/json", forHTTPHeaderField: "Content-Type")
            r.setValue("return=minimal", forHTTPHeaderField: "Prefer")
            r.httpBody = kropp
            _ = try? await URLSession.shared.data(for: r)
        }
    }
}
