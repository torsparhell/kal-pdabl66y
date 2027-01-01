import Felles
import Foundation

/// Setter sammen «data:»-linjene i en hendelsesstrøm. `AsyncBytes.lines` hopper over de tomme linjene som skiller hendelsene.
struct SSELeser {
    private var linje: [UInt8] = []
    private var data: [String] = []

    mutating func ta(_ b: UInt8) -> String? {
        if b == 13 { return nil }
        guard b == 10 else { linje.append(b); return nil }
        defer { linje.removeAll(keepingCapacity: true) }
        if linje.isEmpty { return slutt() }
        if linje.starts(with: Array("data:".utf8)) {
            var d = linje.dropFirst(5)
            if d.first == 32 { d = d.dropFirst() }
            data.append(String(decoding: d, as: UTF8.self))
        }
        return nil
    }
    mutating func slutt() -> String? {
        guard !data.isEmpty else { return nil }
        defer { data = [] }
        return data.joined(separator: "\n")
    }
}

enum Chatbit: Equatable, Sendable {
    case venter(tekst: String, sekunder: Double?)
    case tekst(String), tanke(String)
    /// Så mange av de eldste meldingene fikk ikke plass i dette svaret
    case kuttet(Int)
    /// Samtalen er nå merket privat, for godt
    case privat
    /// Det modellen leser akkurat nå
    case leser(String)
    /// Bildemodellen: «laster» eller «tegner», med prosent av det steget
    case bildeStatus(String, prosent: Double?)
    /// Bildet er ferdig og hentes på /api/bilde/<id>
    case bilde(String)
    case ferdig(grunn: String, fart: Double?)

    static func tolk(_ s: String) throws -> [Chatbit] {
        struct Ramme: Decodable {
            struct Valg: Decodable { struct Delta: Decodable { var content: String?; var reasoning_content: String? }; var delta: Delta?; var finish_reason: String? }
            struct Venter: Decodable { var tekst: String?; var lastetidSek: Double? }
            struct Tider: Decodable { var predicted_per_second: Double? }
            struct Verktoy: Decodable { var status: String?; var tekst: String?; var privat: Bool? }
            struct Antall: Decodable { var meldinger: Int? }
            struct Bilde: Decodable { var status: String?; var prosent: Double?; var id: String? }
            enum N: String, CodingKey { case choices, venter, timings, feil, kuttet, privat, verktoy, bilde }
            var choices: [Valg]; var venter: Venter?; var timings: Tider?; var feil: Tjenestefeil?
            var kuttet: Int?; var privat: Bool; var verktoy: Verktoy?; var bilde: Bilde?
            /// Hvert felt for seg: et felt i en ny form skal ikke ta med seg teksten
            init(from d: Decoder) throws {
                let c = try d.container(keyedBy: N.self)
                choices = c.verdi(.choices, []); venter = c.valgfri(.venter); timings = c.valgfri(.timings); feil = c.valgfri(.feil)
                kuttet = c.valgfri(.kuttet) ?? c.valgfri(.kuttet, Antall.self)?.meldinger
                verktoy = c.valgfri(.verktoy); bilde = c.valgfri(.bilde); privat = c.verdi(.privat, false) || verktoy?.privat == true
            }
        }
        guard s != "[DONE]", let r = try? JSONDecoder().decode(Ramme.self, from: Data(s.utf8)) else { return [] }
        if let f = r.feil { throw Motorfeil(tjeneste: f.tjeneste, kode: f.kode, tekst: f.tekst, bytt: f.bytt) }
        var ut: [Chatbit] = []
        if let v = r.venter { ut.append(.venter(tekst: v.tekst ?? "Venter på modellen.", sekunder: v.lastetidSek)) }
        if let n = r.kuttet, n > 0 { ut.append(.kuttet(n)) }
        if r.privat { ut.append(.privat) }
        if let v = r.verktoy, let t = v.tekst, !t.isEmpty { ut.append(.leser(t)) }   // også venting på godkjennelse og roboter-sjekk: teksten skal synes
        if let b = r.bilde {
            if let id = b.id, Tjeneste.gyldigBildeid(id) { ut.append(.bilde(id)) }
            else if let s = b.status { ut.append(.bildeStatus(s, prosent: b.prosent)) }
        }
        if let c = r.choices.first {
            if let t = c.delta?.reasoning_content, !t.isEmpty { ut.append(.tanke(t)) }
            if let t = c.delta?.content, !t.isEmpty { ut.append(.tekst(t)) }
            if let g = c.finish_reason { ut.append(.ferdig(grunn: g, fart: r.timings?.predicted_per_second)) }
        }
        return ut
    }
}

struct Chatmelding: Encodable, Equatable, Sendable {
    enum Del: Encodable, Equatable, Sendable { case tekst(String), bilde(String)
        private enum N: String, CodingKey { case type, text, image_url }
        private struct Bilde: Encodable { var url: String }
        func encode(to e: Encoder) throws {
            var c = e.container(keyedBy: N.self)
            switch self {
            case .tekst(let t): try c.encode("text", forKey: .type); try c.encode(t, forKey: .text)
            case .bilde(let u): try c.encode("image_url", forKey: .type); try c.encode(Bilde(url: u), forKey: .image_url)
            }
        }
    }
    var role: String
    var deler: [Del]
    init(_ rolle: String, _ tekst: String, bilder: [String] = []) { role = rolle; deler = [.tekst(tekst)] + bilder.map(Del.bilde) }
    private enum N: String, CodingKey { case role, content }
    func encode(to e: Encoder) throws {
        var c = e.container(keyedBy: N.self)
        try c.encode(role, forKey: .role)
        if deler.count == 1, case .tekst(let t) = deler[0] { try c.encode(t, forKey: .content) } else { try c.encode(deler, forKey: .content) }
    }
}
struct Chatkall: Encodable, Sendable {
    var modell: String; var meldinger: [Chatmelding]; var kontekst: Int?; var bytt: [String]?
    var samtale: String?
    /// Bare det Tor selv har skrevet, aldri vedlegg
    var torsTekst: [String]?
    /// true når samtalen er privat, ellers utelatt
    var privat: Bool?
    /// false når nettet er slått av for samtalen, ellers utelatt
    var nett: Bool?
    /// Id-en til inkognito-samtalen. Da skal ingen av de fire over være med.
    var inkognito: String?
    /// Med denne skriver PC-en svaret ferdig selv om forbindelsen brytes, og det kan hentes igjen
    var svarId: String?
}

struct Talesvar: Decodable, Equatable, Sendable { var tekst: String }
struct Samtalehode: Codable, Equatable, Sendable, Identifiable { var id: String; var tittel: String; var endret: String
    enum N: String, CodingKey { case id, tittel, endret }
    init(id: String, tittel: String, endret: String) { self.id = id; self.tittel = tittel; self.endret = endret }
    init(from d: Decoder) throws { let c = try d.container(keyedBy: N.self); id = try c.decode(String.self, forKey: .id); tittel = c.verdi(.tittel, ""); endret = c.verdi(.endret, "") }
}

/// Kallene til tjenesten på PC-en. Fasit: app/API.md i Lokal KI. Adressen er alltid godkjent av `Tailnett.godkjent`.
struct Tjeneste: Sendable {
    let grunn: URL
    let nett: URLSession
    /// Tjenesten sender livstegn hvert 15.–20. sekund mens en strøm står åpen. Er det stille lenger, er forbindelsen død.
    var stillhet = 45.0

    static func nyttNett() -> URLSession {
        let k = URLSessionConfiguration.ephemeral   // ingenting fra samtalene i hurtiglager eller kapsler
        k.waitsForConnectivity = false
        k.httpCookieStorage = nil
        k.urlCache = nil
        return URLSession(configuration: k)
    }

    /// Id-en havner i adressen og i et filnavn: bare tegn som ikke kan peke noe annet sted
    static func gyldigBildeid(_ id: String) -> Bool {
        !id.isEmpty && id.count <= 100 && !id.hasPrefix(".") && id.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || "-_.".contains($0)) }
    }
    /// PNG-en til et bilde PC-en har laget
    func bilde(_ id: String) async throws -> Data { try await kall("GET", "bilde/\(id)", frist: 60) }

    private func adresse(_ sti: String, _ felt: [URLQueryItem]) -> URL {
        var u = URLComponents(url: grunn, resolvingAgainstBaseURL: false)!
        u.path = "/api/" + sti
        if !felt.isEmpty { u.queryItems = felt }
        return u.url!
    }
    private func foresporsel(_ metode: String, _ sti: String, felt: [URLQueryItem] = [], kropp: Data? = nil, type: String = "application/json", frist: Double) -> URLRequest {
        var r = URLRequest(url: adresse(sti, felt), cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: frist)
        r.httpMethod = metode
        if metode != "GET" { r.setValue("1", forHTTPHeaderField: "X-LokalKI") }
        // PC-en gir verktøy og private samtaler bare når appen sier hvem den er (sammen med Tors Tailscale-konto)
        #if os(macOS)
        r.setValue("mac", forHTTPHeaderField: "X-LokalKI-App")
        #else
        r.setValue("iphone", forHTTPHeaderField: "X-LokalKI-App")
        #endif
        // Push-adressen vår, så «Svar klart» går til enheten som spurte. Bare til egen PC.
        if sti == "chat", let e = UserDefaults.standard.string(forKey: "pushEnhet") { r.setValue(e, forHTTPHeaderField: "X-LokalKI-Enhet") }
        if let kropp { r.httpBody = kropp; r.setValue(type, forHTTPHeaderField: "Content-Type") }
        return r
    }
    private func sjekk(_ data: Data, _ svar: URLResponse) throws -> Data {
        let kode = (svar as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(kode) else { throw Motorfeil.svar(kode, data) }
        return data
    }

    @discardableResult
    func kall(_ metode: String, _ sti: String, kropp: Data? = nil, frist: Double = 20) async throws -> Data {
        let (d, s) = try await nett.data(for: foresporsel(metode, sti, kropp: kropp, frist: frist), delegate: Tailnett.IngenVideresending())
        return try sjekk(d, s)
    }
    @discardableResult
    func post<K: Encodable>(_ sti: String, _ kropp: K, frist: Double = 20) async throws -> Data {
        try await kall("POST", sti, kropp: try JSONEncoder().encode(kropp), frist: frist)
    }

    func tilstand(frist: Double = 8) async throws -> Tilstand {
        try JSONDecoder().decode(Tilstand.self, from: await kall("GET", "tilstand", frist: frist))
    }
    /// «Hva skjer hvis disse lastes sammen?» Endrer ingenting på PC-en.
    func proev(_ u: Utvalg) async throws -> Proev { try JSONDecoder().decode(Proev.self, from: await post("proev", u, frist: 10)) }
    func hendelser() -> AsyncThrowingStream<Tilstand, Error> {
        strom(foresporsel("GET", "hendelser", frist: stillhet)) { s in
            (try? JSONDecoder().decode(Tilstand.self, from: Data(s.utf8))).map { [$0] } ?? []
        }
    }
    /// Avbrytes når den som leser, slutter å lese. Da lukkes forbindelsen, og tjenesten stopper svaret.
    /// Et langt spørsmål kan leses i mange minutter før første ord, derfor den lange fristen.
    func chat(_ k: Chatkall) throws -> AsyncThrowingStream<Chatbit, Error> {
        strom(foresporsel("POST", "chat", kropp: try JSONEncoder().encode(k), frist: 1200), tolk: Chatbit.tolk)
    }

    /// Alt som er skrevet til nå, og resten etter hvert
    func svar(_ id: String) -> AsyncThrowingStream<Chatbit, Error> {
        strom(foresporsel("GET", "svar/" + id, frist: 1200), tolk: Chatbit.tolk)
    }
    func stoppSvar(_ id: String) async throws { try await post("stopp", ["id": id]) }

    func samtaler() async throws -> [Samtalehode] {
        struct Rad: Decodable { var h: Samtalehode?; init(from d: Decoder) { h = try? Samtalehode(from: d) } }
        return try JSONDecoder().decode([Rad].self, from: await kall("GET", "samtaler")).compactMap(\.h).filter { Samtale.gyldig($0.id) }
    }
    func samtale(_ id: String) async throws -> Samtale? {
        do { return Samtale(try JSONDecoder().decode(JSONVerdi.self, from: await kall("GET", "samtaler/" + id, frist: 60)), id: id) }
        catch let f as Motorfeil where f.kode == "FINNES_IKKE" { return nil }
    }
    func lagre(_ s: Samtale) async throws { try await kall("PUT", "samtaler/" + s.id, kropp: try JSONEncoder().encode(s.json), frist: 60) }
    func slett(_ id: String) async throws { try await kall("DELETE", "samtaler/" + id) }

    /// Filnavnet sendes aldri i adressen. `vanlig`: ikke inkognito, så PC-en kan la Mac-en skrive ut talen. Uten blir lyden på PC-en.
    func tale(_ fil: URL, bytt: [String], vanlig: Bool) async throws -> Talesvar {
        var f = [URLQueryItem(name: "navn", value: "opptak.wav")]
        if vanlig { f.append(URLQueryItem(name: "vanlig", value: "1")) }
        if !bytt.isEmpty { f.append(URLQueryItem(name: "bytt", value: bytt.joined(separator: ","))) }
        var r = foresporsel("POST", "tale", felt: f, frist: 900)
        r.setValue("audio/wav", forHTTPHeaderField: "Content-Type")
        let (d, s) = try await nett.upload(for: r, fromFile: fil, delegate: Tailnett.IngenVideresending())
        var svar = try JSONDecoder().decode(Talesvar.self, from: sjekk(d, s))
        // Hører Whisper bare stillhet, skriver den merkelapper som <|nocaptions|>
        svar.tekst = svar.tekst.replacingOccurrences(of: "<\\|[^>]*\\|>", with: "", options: .regularExpression)
        return svar
    }

    private final class Livstegn: @unchecked Sendable {
        private let las = NSLock()
        private var sist = Date()
        func slag() { las.withLock { sist = Date() } }
        var alder: Double { las.withLock { Date().timeIntervalSince(sist) } }
    }

    private func strom<T: Sendable>(_ r: URLRequest, tolk: @escaping @Sendable (String) throws -> [T]) -> AsyncThrowingStream<T, Error> {
        let nett = nett, stillhet = stillhet
        return AsyncThrowingStream { k in
            let puls = Livstegn()
            let leser = Task {
                do {
                    let (bytes, svar) = try await nett.bytes(for: r, delegate: Tailnett.IngenVideresending())
                    let kode = (svar as? HTTPURLResponse)?.statusCode ?? 0
                    guard kode == 200 else {
                        var d = Data()
                        for try await b in bytes { d.append(b); if d.count > 200_000 { break } }
                        throw Motorfeil.svar(kode, d)
                    }
                    puls.slag()
                    let vakt = Task {
                        while !Task.isCancelled {
                            try await Task.sleep(for: .seconds(stillhet / 5))
                            if puls.alder > stillhet { k.finish(throwing: Motorfeil.brudd); return }
                        }
                    }
                    defer { vakt.cancel() }
                    var l = SSELeser()
                    for try await b in bytes {
                        if b == 10 { puls.slag() }
                        if let s = l.ta(b) { for x in try tolk(s) { k.yield(x) } }
                    }
                    if let s = l.slutt() { for x in try tolk(s) { k.yield(x) } }
                    k.finish()
                } catch { k.finish(throwing: error) }
            }
            k.onTermination = { _ in leser.cancel() }
        }
    }
}
