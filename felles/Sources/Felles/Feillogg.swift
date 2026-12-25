import Foundation

/// Felles for alle appene (flyttet hit fra Brev 17.12.2026, Tor: «Feillogg i alle appene, ikke bare Brev»).
/// Feil Tor får se, lagres i Supabase-tabellen `app_feil`, så Claude finner dem igjen etterpå
/// (Tor 8.12.2026: feilmeldingen forsvant med en gang, og ingen kunne se hva tjenesten svarte).
/// Uten nett lagres de på enheten og sendes neste gang. Slettes på serveren etter 60 dager.
/// Feiler lagringen, merker ingen noe. Ingenting endres i det Tor ser.
public enum Feillogg {
    /// Appens navn i `app_feil`, ut fra bundle-ID-en (no.sparhell.<app>[.utvidelse]).
    public static var app: String = {
        let deler = (Bundle.main.bundleIdentifier ?? "ukjent").split(separator: ".")
        let navn = deler.count >= 3 ? String(deler[2]) : String(deler.last ?? "ukjent")
        return navn == "motelogg" ? "referat" : navn
    }()

    private static let mappe: URL = {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("feil-ventende", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    /// Tors innlogging (tilgangsnøkkelen), så databasen merker raden som hans (app_feil.fra_eier). Bare de radene får
    /// feilmeldingsjobben rette automatisk (sikkerhetsfunn 21.12.2026: hvem som helst kan skrive anonymt i app_feil).
    /// Hver app setter den i init() ved oppstart. nil eller ikke logget inn: raden sendes anonymt og blir bare sortert.
    nonisolated(unsafe) public static var tilgang: (@Sendable () async -> String?)?

    /// Samme feil i en løkke skal bare lagres én gang i minuttet.
    private static let sisteLas = NSLock()
    nonisolated(unsafe) private static var siste: [String: Date] = [:]

    /// sted: hvor i appen (f.eks. «sending»), melding: det Tor fikk se, detaljer: rå feiltekst o.l.
    public static func logg(_ sted: String, _ melding: String, detaljer: [String: String] = [:]) {
        if ProcessInfo.processInfo.arguments.contains("-skjermbilde") { return }   // skjermbildeprøven: ingenting til databasen
        let nokkel = sted + "|" + melding
        sisteLas.lock()
        if let t = siste[nokkel], Date().timeIntervalSince(t) < 60 { sisteLas.unlock(); return }
        siste[nokkel] = Date()
        sisteLas.unlock()
        #if os(macOS)
        let plattform = "mac"
        #else
        let plattform = "ios"
        #endif
        let info = Bundle.main.infoDictionary ?? [:]
        let versjon = "\(info["CFBundleShortVersionString"] ?? "?") (\(info["CFBundleVersion"] ?? "?"))"
        let rad: [String: Any] = [
            "app": app, "plattform": plattform, "versjon": versjon, "sted": sted,
            "melding": String(melding.prefix(1500)),
            "detaljer": detaljer.mapValues { String($0.prefix(3000)) },
            "tid": ISO8601DateFormatter().string(from: Date()),
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: rad) else { return }
        try? data.write(to: mappe.appendingPathComponent(UUID().uuidString + ".json"), options: .atomic)
        Task.detached(priority: .utility) { await sendLagrede() }
    }

    /// Logger en Swift-feil med den rå teksten i detaljene.
    public static func logg(_ sted: String, _ melding: String, feil: Error) {
        logg(sted, melding, detaljer: ["feil": String(describing: feil)])
    }

    /// Bare én opplasting om gangen: ellers sendte logg() og flushOutbox() samme fil flere ganger (6 like rader 9.12.2026)
    private actor Las {
        private var opptatt = false
        func ta() -> Bool { if opptatt { return false }; opptatt = true; return true }
        func slipp() { opptatt = false }
    }
    private static let las = Las()

    /// Sender feil som ble lagret uten nett. Kalles også når appen får nett igjen.
    public static func sendLagrede() async {
        if ProcessInfo.processInfo.arguments.contains("-skjermbilde") { return }   // skjermbildeprøven: ingenting til databasen
        guard await las.ta() else { return }
        defer { Task { await las.slipp() } }
        let filer = ((try? FileManager.default.contentsOfDirectory(at: mappe, includingPropertiesForKeys: nil)) ?? [])
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        guard !filer.isEmpty else { return }
        var token = await tilgang?()
        for fil in filer {
            guard let data = try? Data(contentsOf: fil) else { try? FileManager.default.removeItem(at: fil); continue }
            var kode = 0
            for _ in 0..<2 {
                var req = URLRequest(url: Supabase.url.appendingPathComponent("rest/v1/app_feil"), timeoutInterval: 20)
                req.httpMethod = "POST"
                req.setValue(Supabase.nokkel, forHTTPHeaderField: "apikey")
                if let token { req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
                req.setValue("application/json", forHTTPHeaderField: "Content-Type")
                req.setValue("return=minimal", forHTTPHeaderField: "Prefer")
                req.httpBody = data
                guard let (_, resp) = try? await URLSession.shared.data(for: req) else { return }   // uten nett: prøv neste gang
                kode = (resp as? HTTPURLResponse)?.statusCode ?? 0
                // Utløpt eller ugyldig innlogging: send anonymt i stedet for å miste feilen
                if kode == 401 && token != nil { token = nil; continue }
                break
            }
            if (200..<300).contains(kode) || (400..<500).contains(kode) { try? FileManager.default.removeItem(at: fil) }
        }
    }
}
