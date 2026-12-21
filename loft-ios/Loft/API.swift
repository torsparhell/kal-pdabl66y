import Foundation
import Felles

/// Supabase (Tors Gjøreliste-konto) og coach-funksjonen loft-coach.
enum API {
    static let innlogging = LagretInnlogging(tjeneste: "no.sparhell.loft", konto: "supabase")

    /// Feil med tjeneste og kode, så banneret kan si hva som feilet (designreglene 7b).
    struct Feil: LocalizedError {
        let tjeneste: String
        let kode: Int
        let tekst: String
        var errorDescription: String? { "\(tjeneste) svarte \(kode): \(tekst)" }
    }

    static let dekoder: JSONDecoder = {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        let med = ISO8601DateFormatter()
        med.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let uten = ISO8601DateFormatter()
        d.dateDecodingStrategy = .custom { dec in
            let s = try dec.singleValueContainer().decode(String.self)
            if let t = med.date(from: s) ?? uten.date(from: s) { return t }
            throw DecodingError.dataCorrupted(.init(codingPath: dec.codingPath, debugDescription: "Ukjent dato \(s)"))
        }
        return d
    }()

    static let koder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        return e
    }()

    /// Gjør en Codable-verdi om til JSON-objekt som kan legges i en ordbok.
    static func json<T: Encodable>(_ v: T) -> Any {
        guard let d = try? koder.encode(v), let o = try? JSONSerialization.jsonObject(with: d) else { return NSNull() }
        return o
    }

    /// Tors bruker-ID (sub i innloggingsnøkkelen).
    nonisolated(unsafe) private static var idHuskes: (token: String, id: UUID?)?
    static func minId() -> UUID? {
        guard let t = innlogging.les()?.access_token else { return nil }
        if let h = idHuskes, h.token == t { return h.id }
        let id = lesId(t)
        idHuskes = (t, id)
        return id
    }

    private static func lesId(_ t: String) -> UUID? {
        let deler = t.split(separator: ".")
        guard deler.count > 1 else { return nil }
        var b = String(deler[1]).replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while b.count % 4 != 0 { b += "=" }
        guard let d = Data(base64Encoded: b),
              let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
              let sub = o["sub"] as? String else { return nil }
        return UUID(uuidString: sub)
    }

    @discardableResult
    static func rest(_ sti: String, metode: String = "GET", body: Any? = nil, prefer: String? = nil) async throws -> Data {
        guard let tilgang = await innlogging.tilgang() else { throw Feil(tjeneste: "Innlogging", kode: 401, tekst: "Logg inn på nytt") }
        var req = URLRequest(url: URL(string: Supabase.url.absoluteString + "/rest/v1/" + sti)!)
        req.httpMethod = metode
        req.timeoutInterval = 20
        req.setValue(Supabase.nokkel, forHTTPHeaderField: "apikey")
        req.setValue("Bearer \(tilgang)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let prefer { req.setValue(prefer, forHTTPHeaderField: "Prefer") }
        if let body { req.httpBody = try JSONSerialization.data(withJSONObject: body) }
        let (data, svar) = try await URLSession.shared.data(for: req)
        let kode = (svar as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(kode) else {
            throw Feil(tjeneste: "Supabase", kode: kode, tekst: String(data: data, encoding: .utf8).map { String($0.prefix(200)) } ?? "")
        }
        return data
    }

    /// Kaller coachen (Edge-funksjonen loft-coach).
    static func coach<T: Decodable>(_ body: [String: Any], som: T.Type, tidsfrist: TimeInterval = 60) async throws -> T {
        guard let tilgang = await innlogging.tilgang() else { throw Feil(tjeneste: "Innlogging", kode: 401, tekst: "Logg inn på nytt") }
        var req = URLRequest(url: URL(string: Supabase.url.absoluteString + "/functions/v1/loft-coach")!)
        req.httpMethod = "POST"
        req.timeoutInterval = tidsfrist
        req.setValue(Supabase.nokkel, forHTTPHeaderField: "apikey")
        req.setValue("Bearer \(tilgang)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, svar) = try await URLSession.shared.data(for: req)
        let kode = (svar as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(kode) else {
            let tekst = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["feil"] as? String
            throw Feil(tjeneste: "Coachen (loft-coach)", kode: kode, tekst: tekst ?? String(data: data, encoding: .utf8)?.prefix(200).description ?? "")
        }
        return try dekoder.decode(T.self, from: data)
    }
}

/// Feilmeldinger lagres i Supabase-tabellen app_feil, så Claude finner dem igjen (samme som Brev).
enum Feillogg {
    private static let mappe: URL = {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("feil-ventende", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    static func logg(_ sted: String, _ melding: String, detaljer: [String: String] = [:]) {
        let info = Bundle.main.infoDictionary ?? [:]
        let versjon = "\(info["CFBundleShortVersionString"] ?? "?") (\(info["CFBundleVersion"] ?? "?"))"
        let rad: [String: Any] = [
            "app": "loft-tor", "plattform": "ios", "versjon": versjon, "sted": sted,
            "melding": String(melding.prefix(1500)),
            "detaljer": detaljer.mapValues { String($0.prefix(3000)) },
            "tid": ISO8601DateFormatter().string(from: Date()),
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: rad) else { return }
        try? data.write(to: mappe.appendingPathComponent(UUID().uuidString + ".json"), options: .atomic)
        Task.detached(priority: .utility) { await sendLagrede() }
    }

    private actor Las {
        private var opptatt = false
        func ta() -> Bool { if opptatt { return false }; opptatt = true; return true }
        func slipp() { opptatt = false }
    }
    private static let las = Las()

    static func sendLagrede() async {
        guard await las.ta() else { return }
        let filer = ((try? FileManager.default.contentsOfDirectory(at: mappe, includingPropertiesForKeys: nil)) ?? [])
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        // Med Tors innlogging, så databasen merker raden som hans (app_feil.fra_eier, sikkerhetsfunn 21.12.2026)
        var token = filer.isEmpty ? nil : await API.innlogging.tilgang()
        ytre: for fil in filer {
            guard let data = try? Data(contentsOf: fil) else { try? FileManager.default.removeItem(at: fil); continue }
            var kode = 0
            for _ in 0..<2 {
                var req = URLRequest(url: Supabase.url.appendingPathComponent("rest/v1/app_feil"))
                req.httpMethod = "POST"
                req.setValue(Supabase.nokkel, forHTTPHeaderField: "apikey")
                if let token { req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
                req.setValue("application/json", forHTTPHeaderField: "Content-Type")
                req.setValue("return=minimal", forHTTPHeaderField: "Prefer")
                req.httpBody = data
                guard let (_, resp) = try? await URLSession.shared.data(for: req) else { break ytre }
                kode = (resp as? HTTPURLResponse)?.statusCode ?? 0
                if kode == 401 && token != nil { token = nil; continue }
                break
            }
            if (200..<300).contains(kode) || (400..<500).contains(kode) { try? FileManager.default.removeItem(at: fil) }
        }
        await las.slipp()
    }
}
