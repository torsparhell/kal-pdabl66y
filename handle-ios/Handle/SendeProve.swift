#if DEBUG
import Felles
import SwiftUI

/// Bare grenen skjermbilder/handle: en falsk server i appen. Alle kall fanges her – ingenting går ut på nettet.
final class FalskServer: URLProtocol {
    nonisolated(unsafe) static var rader: [String: [String: Any]] = [:]
    nonisolated(unsafe) static var skrivKode = 0      // 0 = godta, ellers status på POST/PATCH/DELETE
    nonisolated(unsafe) static var alleKode = 0       // 401 = utløpt innlogging
    nonisolated(unsafe) static var utenNett = false
    nonisolated(unsafe) static var hentForsinkelse = 0.0
    nonisolated(unsafe) static var logg: [String] = []
    static let las = NSLock()

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        let m = request.httpMethod ?? "GET"
        let url = request.url!
        let sti = url.lastPathComponent
        let q = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func v(_ n: String) -> String? { q.first { $0.name == n }?.value }
        var kropp = request.httpBody
        if kropp == nil, let s = request.httpBodyStream {
            s.open(); var d = Data(); var b = [UInt8](repeating: 0, count: 4096)
            while s.hasBytesAvailable { let n = s.read(&b, maxLength: b.count); if n <= 0 { break }; d.append(b, count: n) }
            s.close(); kropp = d
        }
        let felter = kropp.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
        if Self.utenNett {
            Self.notér("\(m) \(sti) -> uten nett")
            client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet)); return
        }
        var kode = 200
        var ut: Any = [Any]()
        Self.las.lock()
        if Self.alleKode != 0 { kode = Self.alleKode }
        else if sti == "handle_varer" { ut = [Any]() }
        else if sti == "hjem_liste" {
            let id = v("id")?.replacingOccurrences(of: "eq.", with: "")
            if m != "GET", Self.skrivKode != 0 { kode = Self.skrivKode }
            else if m == "POST" {
                kode = 201
                if let nid = felter["id"] as? String, Self.rader[nid] == nil {
                    var r = felter
                    r["done"] = false; r["created_at"] = { let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]; return f.string(from: Date()) }(); r["done_at"] = NSNull()
                    Self.rader[nid] = r
                }
            } else if m == "PATCH" { kode = 204; if let id, var r = Self.rader[id] { felter.forEach { r[$0.key] = $0.value }; Self.rader[id] = r } }
            else if m == "DELETE" { kode = 204; if let id { Self.rader[id] = nil } }
            else {
                let ferdig = v("done") == "eq.true"
                ut = Self.rader.values.filter { ($0["done"] as? Bool ?? false) == ferdig }
                    .sorted { ($0["created_at"] as? String ?? "") < ($1["created_at"] as? String ?? "") }
            }
        }
        Self.las.unlock()
        let data = (try? JSONSerialization.data(withJSONObject: ut)) ?? Data("[]".utf8)
        let forsinkelse = m == "GET" ? Self.hentForsinkelse : 0
        if m != "GET", sti != "handle_varer" {
            Self.notér("\(m) \(sti) \(felter.filter { $0.key != "id" && $0.key != "updated_at" && $0.key != "done_at" }.map { "\($0.key)=\($0.value)" }.sorted().joined(separator: ",")) -> \(kode)")
        }
        DispatchQueue.global().asyncAfter(deadline: .now() + forsinkelse) { [self] in
            let svar = HTTPURLResponse(url: url, statusCode: kode, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!
            client?.urlProtocol(self, didReceive: svar, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        }
    }

    static func notér(_ s: String) { las.lock(); logg.append(s); las.unlock() }
}

/// Kjører HandleLager (den ekte send-, angre- og «Prøv igjen»-koden) mot den falske serveren og skriver resultatet.
@MainActor
enum SendeProve {
    static var ut: [String] = []
    private static var l: HandleLager { HandleLager.felles }

    private static func vent(_ s: Double = 0.6) async { try? await Task.sleep(for: .seconds(s)) }
    private static func sjekk(_ navn: String, _ ok: Bool, _ info: String = "") {
        ut.append("\(ok ? "OK  " : "FEIL") \(navn)\(info.isEmpty ? "" : "  [\(info)]")")
    }
    private static func rad(_ tekst: String) -> [String: Any]? { FalskServer.rader.values.first { $0["tekst"] as? String == tekst } }
    private static func vare(_ tekst: String) -> HandleVare? { l.varer.first { $0.tekst == tekst } }
    private static func ferdig(_ tekst: String) -> Bool? { rad(tekst).flatMap { $0["done"] as? Bool } }
    private static var listen: String { l.varer.map(\.tekst).joined(separator: "+") }
    private static func kall(_ prefiks: String) -> Int { FalskServer.logg.filter { $0.hasPrefix(prefiks) }.count }

    private static func nullstill() async {
        FalskServer.skrivKode = 0; FalskServer.alleKode = 0; FalskServer.utenNett = false; FalskServer.hentForsinkelse = 0
        l.fullforAngre(); await vent()
        l.tomAlt(); FalskServer.rader = [:]; FalskServer.logg = []; l.utlogget = false
        await l.last(alt: true); await vent(0.2)
    }

    static func kjor() async {
        await nullstill()
        l.leggTil("Melk"); await vent()
        sjekk("1 legg til sendes", ferdig("Melk") == false && l.ko.isEmpty, "ko=\(l.ko.count)")
        sjekk("2 samme vare to ganger avvises lokalt", l.leggTil("melk") == .fantes && FalskServer.rader.count == 1)
        l.kryssAv(vare("Melk")!); await vent()
        sjekk("3 kryss av sendes", ferdig("Melk") == true && vare("Melk") == nil)
        l.angreSiste(); await vent()
        sjekk("4 angre avkryssing sendes", ferdig("Melk") == false && vare("Melk") != nil)

        l.slett(vare("Melk")!); await vent(2)
        sjekk("5 slett sendes ikke mens Angre står", rad("Melk") != nil && kall("DELETE") == 0)
        l.angreSiste(); await vent(6)
        sjekk("6 angre sletting: ingen DELETE", rad("Melk") != nil && kall("DELETE") == 0 && vare("Melk") != nil)
        l.slett(vare("Melk")!); await vent(8)
        sjekk("7 slettingen sendes etter 6 s", rad("Melk") == nil && kall("DELETE") == 1)
        l.leggTil("Ost"); await vent(); l.slett(vare("Ost")!); l.fullforAngre(); await vent()
        sjekk("8 app legges bort: slettingen sendes med en gang", rad("Ost") == nil)

        await nullstill()
        FalskServer.utenNett = true
        l.leggTil("Brød"); await vent()
        l.kryssAv(vare("Brød")!); await vent()
        sjekk("9 uten nett: køen holdes", l.ko.count == 2 && l.frakoblet != nil, "ko=\(l.ko.count) \(l.frakoblet ?? "-")")
        sjekk("10 køen ligger på disk (ny oppstart)", HandleLager().ko.count == 2)
        FalskServer.utenNett = false; await l.last(alt: true); await vent()
        sjekk("11 nettet tilbake: sendt i rekkefølge", ferdig("Brød") == true && l.ko.isEmpty && l.frakoblet == nil)
        FalskServer.utenNett = true
        l.leggTil("Saft"); await vent(); l.slett(vare("Saft")!); l.fullforAngre(); await vent()
        FalskServer.utenNett = false; await l.last(alt: true); await vent()
        sjekk("12 lagt til og slettet uten nett: finnes ikke på serveren", rad("Saft") == nil && l.ko.isEmpty)

        await nullstill()
        FalskServer.skrivKode = 500
        l.leggTil("Ris"); await vent()
        sjekk("13 500: endringen beholdes", l.ko.count == 1 && l.feil == nil)
        FalskServer.skrivKode = 0; await l.last(alt: true); await vent()
        sjekk("14 500 så OK: sendt", ferdig("Ris") == false && l.ko.isEmpty)

        await nullstill()
        FalskServer.skrivKode = 403
        l.leggTil("Egg"); await vent()
        sjekk("15 avvist innsetting: banner nevner varen", l.feil?.tekst.contains("«Egg»") == true && l.ko.isEmpty, l.feil?.tekst ?? "intet banner")
        await l.last(alt: true); await vent()
        FalskServer.skrivKode = 0; l.provIgjen(); await vent(1.5)
        sjekk("16 Prøv igjen legger inn den avviste", ferdig("Egg") == false && vare("Egg") != nil && l.feil == nil, "liste=\(listen)")
        FalskServer.skrivKode = 403; l.kryssAv(vare("Egg")!); await vent()
        sjekk("17 avvist avkryssing: banner nevner varen", l.feil?.tekst.contains("«Egg»") == true, l.feil?.tekst ?? "intet banner")
        FalskServer.skrivKode = 0; l.provIgjen(); await vent(1.5)
        sjekk("18 Prøv igjen krysser av", ferdig("Egg") == true && vare("Egg") == nil, "liste=\(listen)")
        l.leggTil("Te"); await vent()
        FalskServer.skrivKode = 403; l.slett(vare("Te")!); l.fullforAngre(); await vent()
        sjekk("19 avvist sletting: banner nevner varen", l.feil?.tekst.contains("«Te»") == true, l.feil?.tekst ?? "intet banner")
        FalskServer.skrivKode = 0; l.provIgjen(); await vent(1.5)
        sjekk("20 Prøv igjen sletter", rad("Te") == nil && vare("Te") == nil)
        FalskServer.skrivKode = 403; l.leggTil("En"); await vent(); l.leggTil("To"); await vent()
        sjekk("21 to avviste: begge nevnt", l.feil?.tekst.contains("«En»") == true && l.feil?.tekst.contains("«To»") == true, l.feil?.tekst ?? "-")
        FalskServer.skrivKode = 0; l.provIgjen(); await vent(1.5)
        sjekk("22 Prøv igjen sender begge", rad("En") != nil && rad("To") != nil)

        // Banneret står mens han gjør noe annet med samme vare
        await nullstill()
        FalskServer.skrivKode = 403; l.leggTil("Sjampo"); await vent()
        FalskServer.skrivKode = 0
        if let v = vare("Sjampo") { l.slett(v); l.fullforAngre(); await vent() }
        l.provIgjen(); await vent(1.5)
        sjekk("23 avvist vare som han så sletter, kommer ikke tilbake av Prøv igjen", rad("Sjampo") == nil && vare("Sjampo") == nil, "liste=\(listen)")
        await nullstill()
        l.leggTil("Kaffe"); await vent()
        FalskServer.skrivKode = 403; l.kryssAv(vare("Kaffe")!); await vent()
        FalskServer.skrivKode = 0; l.angreSiste(); await vent()
        l.provIgjen(); await vent(1.5)
        sjekk("24 angret avkryssing gjøres ikke om igjen av Prøv igjen", ferdig("Kaffe") == false, "done=\(String(describing: ferdig("Kaffe")))")

        await nullstill()
        l.leggTil("Smør"); await vent()
        FalskServer.alleKode = 401
        await l.last(alt: true)
        sjekk("25 401: utlogget, lista står", l.utlogget && !l.maaLoggeInnForst && vare("Smør") != nil)
        l.leggTil("Jus"); await vent()
        sjekk("26 utlogget: ny vare venter i køen", l.ko.count == 1 && vare("Jus") != nil)
        l.kryssAv(vare("Smør")!); await vent()
        sjekk("27 utlogget: avkryssing venter i køen", l.ko.count == 2 && HandleLager().ko.count == 2)
        FalskServer.alleKode = 0; await l.last(alt: true); await vent()
        sjekk("28 innlogget igjen (eller hikst over): alt sendt, raden borte", !l.utlogget && l.ko.isEmpty && ferdig("Smør") == true && ferdig("Jus") == false, "ko=\(l.ko.count) utlogget=\(l.utlogget)")

        await nullstill()
        l.leggTil("Pære"); await vent()
        FalskServer.hentForsinkelse = 2
        let henting = Task { await l.last(alt: true) }
        await vent(0.5); l.kryssAv(vare("Pære")!)
        await henting.value
        sjekk("29 gammelt svar legges ikke over en avkryssing", vare("Pære") == nil && ferdig("Pære") == true)

        sjekk("30 liten forbokstav, forkortelser beholdes",
              HandleLager.varetekst(["Melk", "OLW-chips", "AAA-batterier", "TV-pute", "C-vitamin", "Brød"]) == "Melk, OLW-chips, AAA-batterier, TV-pute, C-vitamin og brød",
              HandleLager.varetekst(["Melk", "OLW-chips", "AAA-batterier", "TV-pute", "C-vitamin", "Brød"]))

        ut.append(""); ut.append("Kall (skriving):"); ut += FalskServer.logg.suffix(30)
        ut.append("FERDIG")
        skriv()
    }

    static func skriv() {
        let d = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        try? ut.joined(separator: "\n").write(to: d.appendingPathComponent("prove.txt"), atomically: true, encoding: .utf8)
    }

    static func start() async {
        // Skriv underveis, så en krasj viser hvor langt den kom
        let jevnlig = Task { while !Task.isCancelled { skriv(); try? await Task.sleep(for: .seconds(1)) } }
        await kjor()
        jevnlig.cancel()
    }
}
#endif
