#if DEBUG
import Foundation

/// En oppdiktet tjeneste i minnet, til testene, forhåndsvisningene og skjermbildene. Svarer som app/API.md, også med strøm i
/// biter. Er ikke med i appen Tor får (bare i Debug), og ingenting går ut på nettet.
final class LiksomTjeneste: URLProtocol, @unchecked Sendable {
    struct Oppsett {
        /// Alle kall feiler slik (PC-en sover, telefonen er uten nett …)
        var feil: URLError.Code?
        /// Alle kall får dette svaret (Tailscale svarer for en tjeneste som er nede, feil konto …)
        var status: (Int, String)?
        var svar = ["Hei! ", "Jeg kjører ", "på PC-en din."]
        var tanker = ["Brukeren ", "hilser."]
        /// Biter som kommer før teksten (kuttet, privat, verktoy)
        var forst: [[String: Any]] = []
        /// Sekunder mellom hver bit
        var pause = 0.002
        /// Strømmen dør etter så mange biter
        var bruddEtter: Int?
        /// Strømmen blir stille etter så mange biter
        var stilleEtter: Int?
        var chatfeil: String?
        var talefeil: (Int, String)?
        var tale = "Husk å bestille time til torsdag."
        var lastetid = 0.05
        /// En eldre tjeneste kjenner ikke proev og last-flere
        var gammel = false
    }
    nonisolated(unsafe) static var oppsett = Oppsett()
    nonisolated(unsafe) private static var modeller: [[String: Any]] = []
    nonisolated(unsafe) private static var lastet: [[String: Any]] = []
    nonisolated(unsafe) private static var samtaler: [String: [String: Any]] = [:]
    nonisolated(unsafe) private static var kalt: [(String, String, Data)] = []
    nonisolated(unsafe) private static var brutt = 0
    nonisolated(unsafe) private static var ekstra: [String: Any] = [:]
    nonisolated(unsafe) private static var strommer: [ObjectIdentifier: LiksomTjeneste] = [:]
    private static let las = NSRecursiveLock()

    static let adresse = URL(string: "https://liksom.prove.ts.net:9942")!
    static var nett: URLSession {
        let k = URLSessionConfiguration.ephemeral
        k.protocolClasses = [LiksomTjeneste.self]
        return URLSession(configuration: k)
    }
    static var kall: [(sti: String, metode: String, kropp: Data)] { las.withLock { kalt.map { (sti: $0.0, metode: $0.1, kropp: $0.2) } } }
    /// Svar som ble avbrutt av den som spurte
    static var avbrutte: Int { las.withLock { brutt } }
    static var lagrede: [String: [String: Any]] { las.withLock { samtaler } }

    static func nullstill(lastet ider: [String] = ["gemma-4-12b"], _ e: [String: Any] = [:]) {
        las.withLock {
            oppsett = Oppsett(); samtaler = [:]; kalt = []; brutt = 0; strommer = [:]; ekstra = e; flere = nil; ink = [:]; inkLagret = [:]
            modeller = [
                modell("gemma-4-12b", "Gemma 4 12B", "Norsk tekst og bilder", 7.3, bilder: true, "Bør få plass helt på skjermkortet. Ellers går den tregt."),
                modell("qwen4-35b", "Qwen 4 35B", "Vanskelige spørsmål", 14.2, bytt: ["gemma-4-12b"], "Tåler å ligge delvis i RAM. Mer ledig skjermkort gir høyere fart."),
                modell("qwen-liten", "Qwen 3.5 4B", "Raske småjobber", 3.1, "Får plass ved siden av en større modell."),
                modell("glimmer-liten", "Muse Glimmer 1.5 liten", "Lange, grundige svar", 11.8, status: "ikke-lastet-ned", "Bør få plass helt på skjermkortet. Ellers går den tregt."),
                modell("gemma-4-12b-usensurert", "Gemma 4 12B usensurert", "Norsk tekst og bilder", 7.4, bilder: true, bytt: ["gemma-4-12b"], "Bør få plass helt på skjermkortet. Ellers går den tregt.").merging(["kategori": "usensurert", "bareInkognito": true]) { $1 },
                modell("nb-whisper", "NB-Whisper", "Norsk tale til tekst", 1.6, type: "tale", "Får plass ved siden av de andre."),
            ]
            lastet = []
            for i in ider { leggInn(i, "klar") }
        }
    }
    static func modell(_ id: String, _ navn: String, _ kort: String, _ gb: Double, type: String = "tekst", bilder: Bool = false, status: String = "nedlastet", bytt: [String] = [], _ plass: String) -> [String: Any] {
        ["id": id, "navn": navn, "type": type, "kort": kort, "anbefaling": kort + ".", "plass": plass, "gb": gb, "bilder": bilder, "manglerBilder": false, "status": status,
         "kontekstvalg": [["id": "kort", "tokens": 8192, "gb": 0.5], ["id": "vanlig", "tokens": 32768, "gb": 1.5], ["id": "lang", "tokens": 65536, "gb": 3]],
         "passer": "ja", "bytt": bytt, "byttOpptatt": false, "mangler": 0, "prosentPaaKort": 100, "lastetidSek": 24]
    }
    private static func leggInn(_ id: String, _ status: String, _ framdrift: Double? = nil) {
        guard let m = modeller.first(where: { $0["id"] as? String == id }) else { return }
        lastet.removeAll { $0["id"] as? String == id }
        lastet.append(["id": id, "navn": m["navn"]!, "type": m["type"]!, "status": status, "framdrift": framdrift as Any? ?? NSNull(), "gpuGb": (m["gb"] as! Double) + 1.4, "ramGb": 0,
                       "prosentPaaKort": 100, "trappetNed": false, "holdLastet": false, "kontekst": 32768, "fart": 41.3, "kanFaaMer": 0, "lastetidSek": 24, "bilder": m["bilder"]!])
    }
    static func sett(_ id: String, _ status: String, framdrift: Double? = nil) { las.withLock { leggInn(id, status, framdrift) }; meld() }
    static func settEkstra(_ e: [String: Any]) { las.withLock { ekstra = e }; meld() }
    static func endreModell(_ id: String, _ f: [String: Any]) {
        las.withLock { modeller = modeller.map { $0["id"] as? String == id ? $0.merging(f) { $1 } : $0 } }
        meld()
    }
    static func taUt(_ id: String) { las.withLock { lastet.removeAll { $0["id"] as? String == id } }; meld() }
    static func leggSamtale(_ s: Samtale) {
        let o = try? JSONSerialization.jsonObject(with: JSONEncoder().encode(s.json)) as? [String: Any]
        las.withLock { samtaler[s.id] = o }
    }
    static func slettSamtale(_ id: String) { las.withLock { samtaler[id] = nil } }
    /// Alle hendelsesstrømmene brytes, som når PC-en legger seg til å sove
    static func brytStrommer(_ kode: URLError.Code = .networkConnectionLost) {
        for s in las.withLock({ Array(strommer.values) }) { s.client?.urlProtocol(s, didFailWithError: URLError(kode)); las.withLock { strommer[ObjectIdentifier(s)] = nil } }
    }

    static func tilstand() -> Data {
        las.withLock {
            var gpu: [[String: Any]] = lastet.map { ["type": "modell", "id": $0["id"]!, "navn": $0["navn"]!, "gb": $0["gpuGb"]!] }
            gpu += [["type": "annet", "navn": "Nettleser", "gb": 0.6, "kanLukkes": true], ["type": "annet", "navn": "Et spill", "gb": 1.2, "kanLukkes": true], ["type": "windows", "navn": "Windows", "gb": 0.4]]
            let brukt = gpu.reduce(0) { $0 + ($1["gb"] as! Double) }
            let t: [String: Any] = ["tid": Tid.naa(), "gpu": ["totalt": 15.9, "ledig": max(0, 15.9 - brukt), "deler": gpu],
                                    "ram": ["totalt": 63.9, "ledig": 38.9, "deler": [["type": "annet", "navn": "Nettleser", "gb": 3.1, "kanLukkes": true], ["type": "windows", "navn": "Windows", "gb": 2.9]]],
                                    "lastet": lastet, "modeller": modeller, "ko": [], "feil": NSNull(), "innstillinger": oppsett.gammel ? ["utlastMin": 15, "tilpass": true] : ["utlastMin": 15, "tilpass": true, "inkognitoTimer": 4],
                                    "logg": [["tid": Tid.naa(Date().addingTimeInterval(-900)), "hvem": "auto", "tekst": "Tjenesten startet. Ingen modell er lastet."],
                                             ["tid": Tid.naa(Date().addingTimeInterval(-600)), "hvem": "du", "tekst": "Gemma 4 12B er klar"]]]
            return try! JSONSerialization.data(withJSONObject: t.merging(oppsett.gammel ? [:] : ["flere": flere ?? NSNull()]) { $1 }.merging(ekstra) { $1 })
        }
    }
    /// Inkognito-samtalene «i minnet på PC-en», og de som er lagret der
    nonisolated(unsafe) static var ink: [String: [String: Any]] = [:]
    nonisolated(unsafe) static var inkLagret: [String: [String: Any]] = [:]
    static func slettInk(_ id: String) { las.withLock { ink[id] = nil } }
    private static func inkhode(_ id: String) -> Data {
        las.withLock { try! JSONSerialization.data(withJSONObject: ["id": id, "tittel": ink[id]?["tittel"] ?? "", "endret": Tid.naa(), "slettes": Tid.naa(Date().addingTimeInterval(4 * 3600)), "lagret": inkLagret[id] != nil] as [String: Any]) }
    }
    nonisolated(unsafe) private static var flere: Any?
    private static func settFlere(_ f: [String: Any]?) { las.withLock { flere = f }; meld() }
    /// Forenklet utgave av regningen i tjenesten: helt på kortet, delvis når 4 GB er ledig, ellers nei
    static func proev(_ k: [String: Any]) -> [String: Any] {
        las.withLock {
            let uten = k["uten"] as? [String] ?? [], valgt = (k["modeller"] as? [[String: Any]] ?? []).compactMap { $0["id"] as? String }
            var r = 38.9
            var g = 15.9 - 2.2 - lastet.filter { !uten.contains($0["id"] as! String) }.reduce(0) { $0 + ($1["gpuGb"] as! Double) }
            let g0 = g
            var rader: [[String: Any]] = [], passer = "ja", krever = 0.0, bruker = 0.0, minnebruk = 0.0
            for id in valgt {
                guard let m = modeller.first(where: { $0["id"] as? String == id }) else { continue }
                if let l = lastet.first(where: { $0["id"] as? String == id }) { rader.append(["id": id, "passer": "ja", "gpu": ["krever": l["gpuGb"]!, "bruker": l["gpuGb"]!, "ledig": NSNull(), "mangler": 0], "ram": ["krever": 1, "bruker": 0, "ledig": NSNull(), "mangler": 0]]); continue }
                let full = (m["gb"] as! Double) + 1.4, p = g >= full - 0.001 ? "ja" : g >= 4 ? "delvis" : "nei", b = p == "ja" ? full : p == "delvis" ? g : 0, iMinnet = p == "ja" ? 1 : p == "delvis" ? full - b + 1 : 0
                rader.append(["id": id, "passer": p, "gpu": ["krever": full, "bruker": b, "ledig": g, "mangler": p == "ja" ? 0 : full - g], "ram": ["krever": 9, "bruker": iMinnet, "ledig": r, "mangler": 0]])
                g -= b; r -= iMinnet; krever += full; bruker += b; minnebruk += iMinnet
                if p != "ja", passer != "nei" { passer = p }
            }
            return ["modeller": rader, "lastesUt": uten, "rekkefolge": [] as [String], "hindringer": [] as [Any], "kanLastes": passer != "nei",
                    "samlet": ["passer": passer, "gpu": ["krever": krever, "bruker": bruker, "ledig": g0, "mangler": passer == "ja" ? 0 : max(0, krever - g0), "igjen": max(0, g)], "ram": ["krever": 9, "bruker": minnebruk, "ledig": 38.9, "mangler": 0, "igjen": r]]]
        }
    }
    private func lastFlere(_ k: [String: Any], _ o: Oppsett) {
        for u in k["uten"] as? [String] ?? [] { Self.taUt(u) }
        var igjen = (k["modeller"] as? [[String: Any]] ?? []).compactMap { $0["id"] as? String }.filter { id in Self.las.withLock { !Self.lastet.contains { $0["id"] as? String == id } } }
        var ferdig: [String] = []
        while let id = igjen.first {
            Self.settFlere(["gaar": true, "steg": "laster-inn", "id": id, "ferdig": ferdig, "igjen": igjen, "feil": NSNull()])
            Self.sett(id, "laster", framdrift: 0.4)
            Thread.sleep(forTimeInterval: o.lastetid)
            Self.sett(id, "klar")
            igjen.removeFirst(); ferdig.append(id)
        }
        Self.settFlere(["gaar": false, "steg": "ferdig", "id": NSNull(), "ferdig": ferdig, "igjen": igjen, "feil": NSNull()])
    }
    static func meld() {
        let d = Data("data: ".utf8) + tilstand() + Data("\n\n".utf8)
        for s in las.withLock({ Array(strommer.values) }) { s.client?.urlProtocol(s, didLoad: d) }
    }

    override class func canInit(with r: URLRequest) -> Bool { true }
    override class func canonicalRequest(for r: URLRequest) -> URLRequest { r }
    private var stoppet = false
    private var chatter = false
    override func stopLoading() {
        Self.las.withLock {
            stoppet = true
            if chatter { Self.brutt += 1 }
            Self.strommer[ObjectIdentifier(self)] = nil
        }
    }
    override func startLoading() {
        var kropp = request.httpBody ?? Data()
        if let s = request.httpBodyStream {
            s.open()
            var b = [UInt8](repeating: 0, count: 65536)
            while case let n = s.read(&b, maxLength: b.count), n > 0 { kropp.append(b, count: n) }
            s.close()
        }
        let sti = String(request.url!.path.dropFirst(5)), metode = request.httpMethod ?? "GET"
        Self.las.withLock { Self.kalt.append((sti, metode, kropp)) }
        DispatchQueue.global().async { [self] in svar(sti, metode, kropp) }
    }

    private func start(_ kode: Int, _ type: String) {
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: kode, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": type])!, cacheStoragePolicy: .notAllowed)
    }
    private func json(_ d: Data, _ kode: Int = 200) { start(kode, "application/json"); client?.urlProtocol(self, didLoad: d); client?.urlProtocolDidFinishLoading(self) }
    private func ok() { json(Data(#"{"ok":true}"#.utf8)) }
    private func feil(_ kode: Int, _ k: String) { json(Data(#"{"feil":{"tjeneste":"Lokal KI","kode":"\#(k)","tekst":"Oppdiktet feil."}}"#.utf8), kode) }

    private func svar(_ sti: String, _ metode: String, _ kropp: Data) {
        let o = Self.las.withLock { Self.oppsett }
        if let f = o.feil { client?.urlProtocol(self, didFailWithError: URLError(f)); return }
        if let (kode, tekst) = o.status { json(Data(tekst.utf8), kode); return }
        if metode != "GET", request.value(forHTTPHeaderField: "X-LokalKI") != "1" { return feil(403, "MANGLER_HODE") }
        let k = (try? JSONSerialization.jsonObject(with: kropp)) as? [String: Any] ?? [:]
        let id = k["id"] as? String ?? ""
        switch sti {
        case "tilstand": json(Self.tilstand())
        case "nett-svar": json(Data("{}".utf8))
        case "hendelser":
            start(200, "text/event-stream")
            Self.las.withLock { if !stoppet { Self.strommer[ObjectIdentifier(self)] = self } }
            client?.urlProtocol(self, didLoad: Data("retry: 2000\ndata: ".utf8) + Self.tilstand() + Data("\n\n: her\n\n".utf8))
        case "chat": chat(k, o)
        case "tale":
            if let (kode, tekst) = o.talefeil { json(Data(tekst.utf8), kode) } else { json(try! JSONSerialization.data(withJSONObject: ["tekst": o.tale, "biter": [] as [Any], "sprak": "no", "lydSek": 4])) }
        case "last":
            for b in k["bytt"] as? [String] ?? [] { Self.taUt(b) }
            Self.sett(id, "laster", framdrift: 0.4)
            ok()
            Thread.sleep(forTimeInterval: o.lastetid)
            Self.sett(id, "klar")
        case "last-ut": Self.taUt(id); ok()
        case "omstart": ok()
        case "proev", "last-flere", "avbryt-flere":
            if o.gammel { json(Data(#"{"feil":{"tjeneste":"Lokal KI","kode":"UKJENT","tekst":"Ukjent adresse."}}"#.utf8), 404) }
            else if sti == "proev" { json(try! JSONSerialization.data(withJSONObject: Self.proev(k))) }
            else { ok(); if sti == "last-flere" { lastFlere(k, o) } }
        case "inkognito":
            if metode == "POST" { let n = k["fra"] as? String ?? ("ink-" + String(UUID().uuidString.lowercased().filter { $0 != "-" }.prefix(24))); Self.las.withLock { if Self.ink[n] == nil { Self.ink[n] = Self.inkLagret[n] ?? [:] } }; json(Self.inkhode(n)) }
            else { json(try! JSONSerialization.data(withJSONObject: Self.las.withLock { Self.ink.keys.sorted() }.map { try! JSONSerialization.jsonObject(with: Self.inkhode($0)) })) }
        case "inkognito-lagre": Self.las.withLock { Self.inkLagret[id] = Self.ink[id] }; json(Self.inkhode(id))
        case "inkognito-lagret": json(try! JSONSerialization.data(withJSONObject: Self.las.withLock { Self.inkLagret.map { ["id": $0.key, "tittel": $0.value["tittel"] ?? "", "lagret": Tid.naa()] } }))
        case _ where sti.hasPrefix("inkognito/"):
            let n = String(sti.dropFirst(10))
            guard Self.las.withLock({ Self.ink[n] != nil }) else { return feil(404, "INKOGNITO_BORTE") }
            if metode == "DELETE" { Self.slettInk(n); ok() } else if metode == "PUT" { Self.las.withLock { Self.ink[n] = k }; json(Self.inkhode(n)) }
            else { let h = try! JSONSerialization.jsonObject(with: Self.inkhode(n)) as! [String: Any]; json(try! JSONSerialization.data(withJSONObject: Self.las.withLock { Self.ink[n] ?? [:] }.merging(h) { $1 })) }
        case "samtaler": json(try! JSONSerialization.data(withJSONObject: Self.lagrede.values.map { ["id": $0["id"]!, "tittel": $0["tittel"] ?? "", "endret": $0["endret"] ?? ""] }))
        case _ where sti.hasPrefix("samtaler/"):
            let sid = String(sti.dropFirst(9))
            if metode == "PUT" { Self.las.withLock { Self.samtaler[sid] = k }; ok() }
            else if metode == "DELETE" { Self.slettSamtale(sid); ok() }
            else if let s = Self.lagrede[sid] { json(try! JSONSerialization.data(withJSONObject: s)) } else { feil(404, "FINNES_IKKE") }
        default: ok()
        }
    }
    private func chat(_ k: [String: Any], _ o: Oppsett) {
        if let f = o.chatfeil { return feil(409, f) }
        start(200, "text/event-stream")
        Self.las.withLock { chatter = true }
        var biter = o.forst + o.tanker.map { ["choices": [["delta": ["reasoning_content": $0]]]] as [String: Any] } + o.svar.map { ["choices": [["delta": ["content": $0]]]] as [String: Any] }
        biter.append(["choices": [["delta": [:] as [String: Any], "finish_reason": "stop"] as [String: Any]], "timings": ["predicted_per_second": 41.27]])
        for (i, b) in biter.enumerated() {
            if Self.las.withLock({ stoppet }) { return }
            if i == o.bruddEtter { Self.las.withLock { chatter = false }; client?.urlProtocol(self, didFailWithError: URLError(.networkConnectionLost)); return }
            if i == o.stilleEtter { return }
            client?.urlProtocol(self, didLoad: Data("data: ".utf8) + (try! JSONSerialization.data(withJSONObject: b)) + Data("\n\n".utf8))
            Thread.sleep(forTimeInterval: o.pause)
        }
        Self.las.withLock { chatter = false }
        client?.urlProtocol(self, didLoad: Data("data: [DONE]\n\n".utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}
#endif
