// Skjermbilder av Hjemme med OPPDIKTEDE data (se Motor.swift i samme mappe). Fila er ikke en del av appen.
// Viser at React Native-skjermen kommer i gang: klokka tegnes av React Native (Tor 28.12.2026).

import CryptoKit
import HjemRNBibliotek
import SwiftUI
import Vision

@main
struct SkjermbildeApp: App {
    @UIApplicationDelegateAdaptor(HjemAppDelegate.self) private var appDelegate
    var body: some Scene { WindowGroup { SkjermbildeRot(app: "hjem", scener: SBHjem.scener) } }
}

@MainActor
enum SBHjem {
    /// Legger inn en vegg før broen leser den
    static func legg(fest: Bool) {
        let k = DateFormatter(); k.dateFormat = "yyyy-MM-dd"
        let f = { (id: String, type: String, x: Int, y: Int, b: Int, h: Int) in ["id": id, "type": type, "x": x, "y": y, "b": b, "h": h] as [String: Any] }
        let p = "hjem.prove.rn."
        let rader: [String: Any] = [
            p + "vegg.Tor.borte": [f("n", "nedtelling", 0, 0, 2, 2), f("l", "liste", 2, 0, 1, 3), f("t", "notat", 0, 2, 1, 1), f("k", "timer", 1, 2, 1, 1),
                                   f("g", "gjestenett", 0, 3, 1, 1), f("klokke", "klokke", 1, 3, 2, 1).merging(["utseende": "tradisjonell", "laast": "skjul"]) { $1 }],
            p + "innhold.n": ["type": "nedtelling", "navn": "Nyttårsaften", "hilsen": "Godt nytt år!", "dato": k.string(from: .now.addingTimeInterval(fest ? 0 : 3 * 86400))],
            p + "innhold.l": ["type": "liste", "navn": "Før gjestene", "rader": [["id": "1", "tekst": "Støvsuge", "ferdig": true], ["id": "2", "tekst": "Dekke bord", "ferdig": false]]],
            p + "innhold.t": ["type": "notat", "tekst": "Pakke i boden"],
            p + "innhold.k": ["type": "timer"],
            p + "innhold.g": ["type": "gjestenett", "nett": "Eksempelnett", "passord": "eksempel"],
        ]
        UserDefaults.standard.set(try? JSONSerialization.data(withJSONObject: rader), forKey: "hjem.rn.rader")
    }

    /// Bare de siste linjene vises i loggen til jobben, så alt samles og skrives til slutt i hver runde
    static var linjer: [String] = []
    static func noter(_ t: String) { linjer.append("RN " + t); print("RN " + t); fflush(stdout) }

    static var vindu: UIWindow? {
        let v = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
        return v.first(where: \.isKeyWindow) ?? v.first
    }

    /// Teksten som faktisk står på skjermen (SwiftUI-tekst finnes ikke som UIView-etiketter)
    static func lest() async -> [String] {
        guard let v = vindu else { return [] }
        let f = UIGraphicsImageRendererFormat(); f.scale = 4
        let bilde = UIGraphicsImageRenderer(bounds: v.bounds, format: f).image { _ in v.drawHierarchy(in: v.bounds, afterScreenUpdates: true) }
        guard let cg = bilde.cgImage else { return [] }
        return await Task.detached {
            let r = VNRecognizeTextRequest()
            r.recognitionLevel = .accurate
            r.minimumTextHeight = 0.004
            do { try VNImageRequestHandler(cgImage: cg).perform([r]) } catch { return ["tekstlesing feilet: \(error)"] }
            return (r.results ?? []).compactMap { $0.topCandidates(1).first?.string }
        }.value
    }

    static func plakater() -> [String] {
        func finn(_ v: UIView) -> [UIView] { (v.accessibilityLabel == "Legg til flis her" ? [v] : []) + v.subviews.flatMap(finn) }
        return (vindu.map(finn) ?? []).map { "\(Int($0.frame.minX)),\(Int($0.frame.minY)) \(Int($0.frame.width))x\(Int($0.frame.height))" }
    }

    /// Vegg med hull: en L (kolonnen til høyre og ruta nederst i midten)
    static func leggHull() {
        let f = { (type: String, x: Int, y: Int, b: Int, h: Int) in ["id": type, "type": type, "x": x, "y": y, "b": b, "h": h] as [String: Any] }
        // Som en rad fra serveren: broen har alt lest det som lå på disken
        let rad: [String: Any] = ["v": [f("klokke", 0, 0, 2, 1), f("spotify", 0, 1, 1, 2), f("handle", 1, 1, 1, 2), f("beskjed", 0, 3, 1, 1)]]
        if let d = try? JSONSerialization.data(withJSONObject: rad) { RNBro.shared.ta("hjem.prove.rn.vegg.Tor.borte", d) }
    }

    static func prøvHull() async {
        try? await Task.sleep(for: .seconds(3))
        // Fliser Swift tegner: de tegnes ellers av React Native fra 0.8.0
        RNBro.shared.ta("hjem.prove.rn.valg.swift", Data(#"{"v":["klokke","handle","huske"]}"#.utf8))
        noter("plakater utenfor Rediger: \(plakater().count)")
        noter("Spotify uten client ID: \(await lest().contains { $0.contains("ikke satt opp") }), klient \(SpotifyStyrer.shared.klient ?? "nil")")
        Vegg.shared.rediger = true
        try? await Task.sleep(for: .seconds(2))
        noter("plakater i Rediger: \(plakater())")
        // Størrelsen valgt på Swift-siden, som når han velger en app-flis fra «Legg til»
        RNBro.shared.ta(#"{"type":"velgStorrelse","flis":"huske"}"#)
        try? await Task.sleep(for: .seconds(2))
        noter("størrelsessiden: \(await lest().filter { $0.contains("Huske") || $0.contains("Legg til") || $0.contains("Avbryt") })")
        RNBro.shared.størrelse = nil
        try? await Task.sleep(for: .seconds(1))
        RNBro.shared.valgt(VeggFlis(type: .huske, x: 0, y: 0, b: 1, h: 2))
        try? await Task.sleep(for: .seconds(2))
        let r = RNBro.shared.rammer.first { $0.flis.type == .huske }
        noter("huskeflisa: \(r.map { "rute \($0.flis.x),\($0.flis.y) str \($0.flis.b)x\($0.flis.h)" } ?? "mangler"), plakater igjen \(plakater().count)")
        Vegg.shared.rediger = false
    }

    /// Flere vegger: navn på rader, bytte, endringer som ikke er sendt, og en vegg som slettes mens den vises
    static func prøvVegger() async {
        noter("vegger nøkler: \(VeggNokkel.rad("hjem.vegg.fliser.naer.Elisabeth", "a1")) \(VeggNokkel.tolk("hjem.vegger.a1.fliser.naer").map { "\($0.vegg)|\($0.n ?? "-")" } ?? "nil") \(VeggNokkel.tolk("hjem.vegger.a1").map { "\($0.vegg)|\($0.n ?? "-")" } ?? "nil") \(VeggNokkel.tolk("hjem.vegg.fliser") == nil) \(VeggNokkel.rnRad(nil, "Tor", "borte")) \(VeggNokkel.rnRad("a1", "Tor", "naer")) \(VeggNokkel.ledigNavn(["iPad", "iPad 2"]))")
        func d(_ o: Any) -> Data { try! JSONSerialization.data(withJSONObject: ["v": o, "fra": "x"]) }
        func f(_ t: String, _ x: Int, _ y: Int, _ b: Int, _ h: Int) -> [String: Any] { ["type": t, "x": x, "y": y, "b": b, "h": h] }
        let gamle: [String: Data] = ["hjem.vegg.fliser": d([f("klokke", 0, 0, 1, 1)]), "hjem.vegg.skjerm": d(["b": 1080, "h": 810])]
        let v = Vegger.shared
        // Scenen går to ganger (lys og mørk): egne vegger hver gang, ellers ligger den usendte endringen fra første runde der
        let b = "b" + String(UUID().uuidString.lowercased().filter(\.isLetter).prefix(4)) + "2"
        v.hentet(gamle)
        let førOppdatert = "\(v.navn) \(v.serverRad("hjem.vegg.fliser")) rn \(v.rnId ?? "nil")"
        var nye = gamle
        nye["hjem.vegger.gang"] = d(["navn": "Gang", "laget": "2026-12-28T09:00:00Z", "enhet": "A"])
        nye["hjem.vegger.gang.fliser"] = d([f("klokke", 0, 0, 1, 1), f("vaer", 1, 0, 2, 2)])
        nye["hjem.vegger.\(b)"] = d(["navn": "Kjøkken", "laget": "2026-12-28T10:00:00Z", "enhet": "B"])
        nye["hjem.vegger.\(b).fliser"] = d([f("handle", 0, 0, 1, 4), f("brev", 1, 0, 1, 2), f("bilder", 2, 0, 1, 2)])
        nye["hjem.vegger.c3"] = d(["navn": "Kjøkken", "laget": "2026-12-28T11:00:00Z", "enhet": "C"])
        v.hentet(nye)
        noter("vegger: gammel iPad «\(førOppdatert)», nå \(v.sortert) viser \(v.vist ?? "nil") \(v.serverRad("hjem.vegg.fliser"))")
        let ny = v.forslag(enhet: "Z")
        noter("vegger ny iPad: hadde \(v.hadde), id \(ny.id == "gang" ? "gang" : "ny"), navn \(ny.info.navn)")
        VeggSynk.shared.bytt(til: b)
        let b2 = Vegg.shared.fliser(for: "hjem.vegg.fliser").map(\.type.rawValue)
        // Endres uten nett, og telefonen går til en annen vegg og tilbake
        Vegg.shared.bruk([VeggFlis(type: .huske, x: 0, y: 0, b: 1, h: 1)], for: "hjem.vegg.fliser")
        VeggSynk.shared.bytt(til: "gang")
        let gang = Vegg.shared.fliser(for: "hjem.vegg.fliser").map(\.type.rawValue)
        VeggSynk.shared.bytt(til: b)
        noter("vegger bytte: b2 \(b2), gang \(gang), b2 igjen \(Vegg.shared.fliser(for: "hjem.vegg.fliser").map(\.type.rawValue)), miniatyr \(v.ruter("gang").count) ruter, usendt \(UserDefaults.standard.dictionary(forKey: "hjem.vegger.parkert")?.keys.sorted() ?? [])")
        try? await Task.sleep(for: .seconds(1))
        RNBro.shared.visVegger = true
        try? await Task.sleep(for: .seconds(2))
        noter("veggarket: \(await lest().filter { ["Vegger", "Gang", "Kjøkken", "Ferdig"].contains($0) })")
        v.slettet("hjem.vegger.\(b)")
        noter("vegg slettet mens den vises: nå \(v.vist ?? "nil"), igjen \(v.sortert)")
        RNBro.shared.visVegger = false
    }

    static func prøvTopp() async {
        Naerhet.shared.besøk = false
        try? await Task.sleep(for: .seconds(2))
        noter("toppen, Besøk av: \(await lest().prefix(8))")
        Naerhet.shared.besøk = true
        try? await Task.sleep(for: .seconds(2))
        let på = await lest()
        noter("Besøk på, teksten borte: \(!på.contains { $0.contains("Besøk") || $0.contains("Holder") }), \(på.prefix(6))")
        Naerhet.shared.besøk = false
        // Maksimert: de andre skjules og kommer tilbake uten å bygges opp på nytt
        func flater() -> [ObjectIdentifier] { (vindu.map(alleFlater) ?? []).map { ObjectIdentifier($0) } }
        func alleFlater(_ v: UIView) -> [UIView] { (String(describing: type(of: v)).contains("_UIHostingView") ? [v] : []) + v.subviews.flatMap(alleFlater) }
        let før = Set(flater())
        let klokke = RNBro.shared.rammer.map { r in "{\"flis\":{\"type\":\"\(r.flis.type.rawValue)\",\"x\":\(r.flis.x),\"y\":\(r.flis.y),\"b\":\(r.flis.b),\"h\":\(r.flis.h)},\"x\":\(r.x),\"y\":\(r.y),\"b\":\(r.b),\"h\":\(r.h)}" }
        RNBro.shared.ta(#"{"type":"rammer","rammer":[{"flis":{"type":"klokke","x":0,"y":0,"b":3,"h":4},"x":10,"y":52,"b":1060,"h":660}],"foran":[]}"#)
        try? await Task.sleep(for: .seconds(1))
        RNBro.shared.ta("{\"type\":\"rammer\",\"rammer\":[\(klokke.joined(separator: ","))],\"foran\":[]}")
        try? await Task.sleep(for: .seconds(1))
        noter("maksimert og minimert, samme flater: \(før == Set(flater())) (\(før.count))")
        await prøvNettkode()
        // Kjøreskriptet viser bare de siste 20 linjene: ni svar per linje, og begge rundene (lys og mørk)
        print("— SAMLET —")
        for i in stride(from: 0, to: linjer.count, by: 9) { print(linjer[i..<min(i + 9, linjer.count)].joined(separator: " ¦ ")) }
        fflush(stdout)
    }

    /// Kode over nett: skriving og rydding i en mappe med to skrivemåter (som /var og /private/var på telefonen), bytte mens
    /// siden er framme, og vanlig JavaScript som den nettkoden er (den innebygde kan være ferdig oversatt).
    static func prøvNettkode() async {
        let fm = FileManager.default, grunn = fm.temporaryDirectory.appending(path: "rnkode")
        try? fm.removeItem(at: grunn)
        // Lenken ligger midt i stien, som /var → /private/var
        let ekte = grunn.appending(path: "ekte/kode"), lenke = grunn.appending(path: "lenke/kode")
        try? fm.createDirectory(at: ekte, withIntermediateDirectories: true)
        try? fm.createSymbolicLink(at: grunn.appending(path: "lenke"), withDestinationURL: grunn.appending(path: "ekte"))
        try? Data("gammel".utf8).write(to: ekte.appending(path: "gammel.jsbundle"))
        try? Data("i bruk".utf8).write(to: ekte.appending(path: "ibruk.jsbundle"))
        try? RNKode.skriv(Data("ny".utf8), sha: "ny", i: lenke, iBruk: ekte.appending(path: "ibruk.jsbundle"))
        let igjen = ((try? fm.contentsOfDirectory(atPath: ekte.path)) ?? []).sorted()
        noter("kode over nett: filen finnes \(igjen.contains("ny.jsbundle")), igjen \(igjen), skrivemåten er ulik \((try? fm.contentsOfDirectory(at: lenke, includingPropertiesForKeys: nil))?.first.map { !$0.path.hasPrefix(lenke.path) } ?? false)")
        func sha(_ d: Data) -> String { SHA256.hash(data: d).map { String(format: "%02x", $0) }.joined() }
        guard let url = Bundle.allFrameworks.compactMap({ $0.url(forResource: "main", withExtension: "jsbundle") }).first, let kode = try? Data(contentsOf: url) else {
            noter("bytte: fant ikke den innebygde koden"); return
        }
        // Den ferdig pakkede koden slik den hentes over nett: vanlig JavaScript, ikke ferdig oversatt (lagt inn av workflowen)
        let ren = Bundle.main.url(forResource: "nettkode", withExtension: "txt").flatMap { try? Data(contentsOf: $0) }
        do {
            try RNKode.shared.bruk(kode, sha: sha(kode))
            try? await Task.sleep(for: .seconds(6))
            noter("bytte mens siden er framme: kode \(ReactNativeHostManager.kode?.lastPathComponent.prefix(8) ?? "innebygd"), i gang \(UserDefaults.standard.object(forKey: "hjem.rn.prover") == nil), ekte fliser \(RNBro.shared.rammer.count)")
            if let ren {
                try RNKode.shared.bruk(ren, sha: sha(ren))
                try? await Task.sleep(for: .seconds(8))
                noter("nettkode som vanlig JavaScript (\(ren.count / 1000) kB): kode \(ReactNativeHostManager.kode?.lastPathComponent.prefix(8) ?? "innebygd"), i gang \(UserDefaults.standard.object(forKey: "hjem.rn.prover") == nil), ekte fliser \(RNBro.shared.rammer.count)")
            } else { noter("nettkode: fila mangler i prøven") }
            try RNKode.shared.bruk(kode, sha: sha(kode))
            try? await Task.sleep(for: .seconds(6))
            noter("tilbake: ekte fliser \(RNBro.shared.rammer.count)")
        } catch { noter("bytte feilet: \(error)") }
        // Slettes raden, brukes koden som fulgte med
        RNBro.shared.slettet("hjem.prove.rn")
        try? await Task.sleep(for: .seconds(5))
        noter("raden slettet: kode \(ReactNativeHostManager.kode == nil ? "innebygd" : "FEIL"), ekte fliser \(RNBro.shared.rammer.count)")
        // Egne endringer via sanntid: ekko av eldre egen skriving brukes ikke, andres brukes, og sletting når fram
        let rad = "hjem.prove.rn.innhold.sb"
        func fra(_ t: String) -> Data { Data("{\"v\":{\"type\":\"notat\",\"tekst\":\"\(t)\"}}".utf8) }
        RNBro.shared.ta(rad, fra("en"), tid: "2026-01-01T10:00:00.000Z")
        let inn = RNBro.shared.har(rad)
        RNBro.shared.slettet(rad)
        noter("sanntid: ny rad \(inn), borte etter sletting \(!RNBro.shared.har(rad))")
        // Huset: bare navngitte enheter av samme slag
        func hus(_ d: String, _ t: String, _ data: [String: Any]) -> Bool { RNBro.trygtHuskall(["domene": d, "tjeneste": t, "data": data]) != nil }
        noter("huset tillatt: \(hus("light", "turn_on", ["entity_id": "light.stue"])) \(hus("media_player", "volume_set", ["entity_id": ["media_player.stue"], "volume_level": 0.3]))")
        noter("huset avvist: " + [
            hus("lock", "unlock", ["entity_id": "lock.dor"]), hus("light", "turn_on", ["entity_id": "lock.dor"]), hus("light", "turn_on", ["entity_id": ["light.stue", "lock.dor"]]),
            hus("light", "turn_on", ["entity_id": "light.stue,lock.dor"]), hus("light", "turn_on", ["entity_id": "all"]), hus("light", "turn_on", ["entity_id": "light.stue", "area_id": "gang"]),
            hus("light", "turn_on", ["device_id": "x"]), hus("light", "turn_on", [:]), hus("switch", "turn_on", ["entity_id": "switch.port"]), hus("homeassistant", "turn_off", ["entity_id": "homeassistant.alt"]), hus("automation", "trigger", ["entity_id": "automation.plantelys"]),
        ].map { $0 ? "FEIL" : "nei" }.joined(separator: " "))
        // Toppmenyen overlatt til React Native, og tilbake ved feil
        RNBro.shared.ta(#"{"type":"topp","egen":true}"#)
        let skjult = RNBro.shared.egenTopp
        RNBro.shared.ta(#"{"type":"feil","tekst":"prøve"}"#)
        noter("egen topp: \(skjult), etter feil \(RNBro.shared.egenTopp)")
        // Koden over nett får ikke åpne Tors oppsett utenfor Rediger, og aldri innholdet
        RNBro.shared.ta(#"{"type":"oppsett","v":"naer"}"#)
        noter("oppsett uten Rediger: \(Vegg.shared.oppsett == .borte ? "avvist" : "FEIL"), åpen \(Naerhet.shared.nær)")
    }

    static func skriv(_ hva: String) async {
        try? await Task.sleep(for: .seconds(4))
        func tekster(_ v: UIView) -> [String] { [v.accessibilityLabel].compactMap { $0 } + v.subviews.flatMap(tekster) }
        let vinduer = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
        print("RN \(hva): i gang \(UserDefaults.standard.object(forKey: "hjem.rn.prover") == nil), stoppet \(RNKode.shared.stoppet), ekte fliser \(RNBro.shared.rammer.map { "\($0.flis.type) \(Int($0.x)),\(Int($0.y)) \(Int($0.b))x\(Int($0.h))" }), fang \(RNBro.shared.fang)")
        print("RN \(hva) viser: \(vinduer.flatMap(tekster))")
        fflush(stdout)
    }

    /// Krasjet 28.12.2026: React Native spør appens delegat etter «window» når appen går i bakgrunnen.
    /// Og: innstillingene til en ekte flis skal gå til React Native og tilbake.
    static func prøvFlisvalg() async {
        RNBro.shared.ta("hjem.prove.rn.valg.swift", Data(#"{"v":["klokke","handle","huske","bilder"]}"#.utf8))
        let vindu = Selector(("window")), d = UIApplication.shared.delegate as? NSObject
        noter("vindu: svarer \(d?.responds(to: vindu) == true), fikk \(d?.perform(vindu)?.takeUnretainedValue() is UIWindow)")
        Vegg.shared.rediger = true
        try? await Task.sleep(for: .seconds(3))
        RNBro.shared.ta(#"{"type":"innstillinger","flis":{"id":"klokke","type":"klokke","x":1,"y":3,"b":2,"h":1}}"#)
        noter("klokka har innstillinger: \(RNBro.shared.flisvalg != nil)")
        let f = { (type: String, x: Int, y: Int, b: Int, h: Int) in ["id": type, "type": type, "x": x, "y": y, "b": b, "h": h] as [String: Any] }
        let rad: [String: Any] = ["v": [f("klokke", 0, 0, 2, 1), f("spotify", 0, 1, 1, 2), f("handle", 1, 1, 1, 2), f("beskjed", 0, 3, 1, 1), f("bilder", 1, 3, 2, 1)]]
        if let d = try? JSONSerialization.data(withJSONObject: rad) { RNBro.shared.ta(VeggNokkel.rnRad(Vegger.shared.rnId, "Tor", "borte"), d) }
        try? await Task.sleep(for: .seconds(1))
        RNBro.shared.ta(#"{"type":"innstillinger","flis":{"id":"bilder","type":"bilder","x":1,"y":3,"b":2,"h":1}}"#)
        if var f = RNBro.shared.flisvalg { f.utseende = "livlig"; RNBro.shared.endret(f) }
        await skriv("flisvalg")
        noter("flisvalg kom tilbake: \(RNBro.shared.rammer.contains { $0.flis.type == .bilder && $0.flis.utseende == "livlig" && $0.flis.b == 2 })")
        fflush(stdout)
        // Paletten på klokka: lagret i React Native, og flisa får stilen
        noter("stiler: \(VeggFlis(type: .klokke, x: 0, y: 0, b: 1, h: 1).harStiler), kalender \(VeggFlis(type: .kalender, x: 0, y: 0, b: 1, h: 1).harStiler)")
        fflush(stdout)
        Vegg.shared.rediger = false
        RNBro.shared.flisvalg = nil
        try? await Task.sleep(for: .seconds(1))
    }

    /// Trykk hvor som helst maksimerer flisa, og neste trykk minimerer den (Tor 28.12.2026)
    static func prøvTrykk() async {
        RNBro.shared.ta("hjem.prove.rn.valg.stor", Data(#"{"v":"overalt"}"#.utf8))
        try? await Task.sleep(for: .seconds(2))
        func fliser() -> Int { RNBro.shared.rammer.count }
        let før = fliser()
        guard før > 1, let r = RNBro.shared.rammer.first else { noter("trykk: for få ekte fliser (\(før))"); return }
        var sett: [String] = []
        for _ in 0..<3 {
            RNBro.shared.trykk(r.flis.type.rawValue, CGPoint(x: 20, y: 20), CGSize(width: r.b, height: r.h))
            try? await Task.sleep(for: .seconds(2))
            sett.append("\(fliser()) flis(er), bredde \(Int(RNBro.shared.rammer.first { $0.flis.type == r.flis.type }?.b ?? 0))")
        }
        noter("trykk på \(r.flis.type.rawValue): før \(før) fliser, bredde \(Int(r.b)); etter hvert trykk \(sett)")
        RNBro.shared.trykk(r.flis.type.rawValue, CGPoint(x: 20, y: 20), CGSize(width: r.b, height: r.h))
        try? await Task.sleep(for: .seconds(1))
    }

    /// Toppmenyen i React Native (skisse A 28.12.2026): rekkefølgen og det skjulte følger raden, og appens meny kommer tilbake
    static func prøvMeny(_ rediger: Bool) async {
        try? await Task.sleep(for: .seconds(5))
        noter("menyen tegnes av React Native: \(RNBro.shared.egenTopp), stoppet \(RNKode.shared.stoppet), fliser fra Swift \(RNBro.shared.rammer.map { "\($0.flis.type.rawValue) y\(Int($0.y))" })")
        noter("skjermen viser: \(await lest().prefix(40))")
        if rediger {
            Vegg.shared.rediger = true
            let rad: [String: Any] = ["v": ["orden": ["besok", "innst", "profil.Tor", "profil.Elisabeth", "laas", "klokke", "rediger"], "skjult": ["klokke", "laas"]]]
            if let d = try? JSONSerialization.data(withJSONObject: rad) { RNBro.shared.ta("hjem.rn.valg.topp." + (Vegger.shared.rnId ?? "gang"), d) }
            try? await Task.sleep(for: .seconds(2))
            noter("i Rediger, Besøk først og lås skjult: \(await lest().prefix(14))")
        }
        await skriv(rediger ? "meny i Rediger" : "meny")
    }

    /// En oppdiktet kalender på disken, som om den var hentet før. Leses når lageret lages.
    static func leggKalender() {
        struct Fil: Encodable { var calendars: [GCalendar]; var events: [CalEvent]; var saved: Date }
        let k = GCalendar(accountID: UUID(), calendarID: "oppdiktet", name: "Oppdiktet", colorHex: "#2173F2", writable: true, primary: true, eier: true)
        let start = Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: .now.addingTimeInterval(86400))!
        let e = (1...8).map { n in CalEvent(id: "\(k.id)|h\(n)", calendarKey: k.id, eventID: "h\(n)", title: "Oppdiktet \(n)", start: start.addingTimeInterval(Double(n) * 3600), end: start.addingTimeInterval(Double(n) * 3600 + 1800), allDay: false) }
        guard let d = try? JSONEncoder().encode(Fil(calendars: [k], events: e, saved: .now)) else { return }
        try? FileManager.default.createDirectory(at: Maanedslager.gammelFil.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? d.write(to: Maanedslager.gammelFil)
    }

    /// Angre gjelder akkurat det den sier, også etter at veggen er låst, og sier fra når det er for sent
    static func prøvAngre() async {
        func gjør(_ h: String, _ d: [String: Any]) async -> String {
            do {
                let r = try await RNHandlinger.utfor(h, d)
                return "ok" + ((r["frist"] as? Double).map { " frist \(Int($0))" } ?? "") + (((r["angre"] as? [String: Any])?["data"] as? [String: Any])?["id"] as? String == d["id"] as? String ? " riktig id" : "")
            } catch { return (error as? RNHandlinger.Feil)?.tekst ?? "\(type(of: error))" }
        }
        let s = Store.shared
        for n in 1...3 { _ = await s.send(fra: "Tor", til: "Alle", tekst: "Oppdiktet beskjed \(n)", tegning: nil) }
        let b = s.beskjeder.prefix(3).map(\.id)
        guard b.count == 3 else { noter("angre: fikk ikke laget beskjeder"); return }
        let ut = [await gjør("beskjed.fjern", ["id": b[0]]), await gjør("beskjed.fjern", ["id": b[1]])]
        Naerhet.shared.lås()
        try? await Task.sleep(for: .seconds(9))
        let a = await gjør("beskjed.angre", ["id": b[0]])
        noter("angre beskjed etter 9 s på låst vegg: \(ut), \(a), den første er tilbake \(s.beskjeder.contains { $0.id == b[0] }), den andre fortsatt borte \(!s.beskjeder.contains { $0.id == b[1] })")
        // Fjernet, angret og fjernet igjen: den nye får hele tiden sin, også når den første klokka går ut
        _ = await gjør("beskjed.fjern", ["id": b[2]]); try? await Task.sleep(for: .seconds(12))
        let mellom = await gjør("beskjed.angre", ["id": b[2]]); _ = await gjør("beskjed.fjern", ["id": b[2]]); try? await Task.sleep(for: .seconds(12))
        noter("angre, fjern igjen, 24 s etter den første: \(mellom), \(await gjør("beskjed.angre", ["id": b[2]]))")
        _ = await gjør("beskjed.fjern", ["id": b[1]])
        s.leggSlettingIKo()   // appen legges bort
        noter("angre etter at appen ble lagt bort: \(await gjør("beskjed.angre", ["id": b[1]])), i køen \(s.ventende.contains { $0.radId == b[1] })")
        await s.leggTil("Oppdiktet rad", liste: "huske", frist: nil)
        if let r = s.liste.first(where: { $0.tekst == "Oppdiktet rad" }) { noter("angre huskeliste: \(await gjør("huske.slett", ["id": r.id])), \(await gjør("huske.angre", ["id": r.id])), igjen \(await gjør("huske.angre", ["id": r.id]))") }
        let k = VeggKalender.shared.lager, h = RNData.kalender().compactMap { $0["id"] as? String }.filter { $0.contains("|h") }.sorted()
        guard h.count >= 3, let før = k.event(h[2])?.start else { noter("angre kalender: mangler oppdiktede hendelser (\(h.count))"); return }
        let slett = [await gjør("hendelse.slett", ["id": h[0]]), await gjør("hendelse.slett", ["id": h[1]])]
        try? await Task.sleep(for: .seconds(9))
        noter("angre slettet avtale etter 9 s: \(slett), \(await gjør("hendelse.angreSlett", ["id": h[0]])), den første er tilbake \(k.event(h[0]) != nil), den andre borte \(k.event(h[1]) == nil), ukjent id \(await gjør("hendelse.angreSlett", ["id": "x"]))")
        let flytt = await gjør("hendelse.flyttDagEtter", ["id": h[2]]), etter = k.event(h[2])?.start
        let tilbake = await gjør("hendelse.angreFlytt", ["id": h[2]])
        noter("flyttet avtale: \(flytt), flyttet \(Int((etter ?? før).timeIntervalSince(før) / 3600)) t, \(tilbake), tilbake \(k.event(h[2])?.start == før)")
    }

    /// En ny vegg uten usendte endringer. Rader fra serveren tas ellers ikke imot før våre egne er sendt.
    static func nyVegg() async {
        let id = "p" + String(UUID().uuidString.lowercased().filter(\.isLetter).prefix(5))
        func d(_ o: Any) -> Data { try! JSONSerialization.data(withJSONObject: ["v": o, "fra": "x"]) }
        Vegger.shared.hentet(["hjem.vegger.gang": d(["navn": "Gang", "laget": "2026-12-28T09:00:00Z", "enhet": "A"]), "hjem.vegger.\(id)": d(["navn": "Prøve", "laget": "2026-12-28T10:00:00Z", "enhet": "B"])])
        VeggSynk.shared.bytt(til: id)
        RNBro.shared.meldTilstand()
        try? await Task.sleep(for: .seconds(1))
    }

    /// Raden fra 0.7.0: vegg uten id, og valg som ligger på flisa. Ingenting av det skal gå tapt, og veggen skal komme fram.
    static func prøvOppgradering() async {
        func f(_ type: String, _ x: Int, _ y: Int, _ b: Int, _ h: Int, _ mer: [String: Any] = [:]) -> [String: Any] { ["id": type, "type": type, "x": x, "y": y, "b": b, "h": h].merging(mer) { $1 } }
        let gamle = [f("klokke", 0, 0, 3, 1, ["utseende": "tradisjonell"]), f("handle", 0, 1, 1, 3, ["visTittel": false]), f("brev", 1, 1, 1, 3, ["laast": "skjul"]), f("bilder", 2, 1, 1, 3, ["album": "oppdiktet", "kilde": "google"])]
        RNBro.shared.ta("hjem.prove.rn.valg.swift", Data(#"{"v":[]}"#.utf8))
        await nyVegg()
        if let d = try? JSONSerialization.data(withJSONObject: ["v": gamle]) { RNBro.shared.ta(VeggNokkel.rnRad(Vegger.shared.rnId, "Tor", "borte"), d) }
        try? await Task.sleep(for: .seconds(4))
        noter("oppgradering: vegg \(Vegger.shared.rnId ?? "uten id"), skjermen viser \(await lest().prefix(18))")
        noter("oppgradering: antall \((RNBro.shared.oppsett(Vegger.shared.rnId)["Tor.borte"] as? [Any])?.count ?? 0), handle \(RNBro.shared.flis(.handle)?.visTittel.map { "\($0)" } ?? "mangler"), bilder \(RNBro.shared.flis(.bilder)?.album ?? "mangler") \(RNBro.shared.flis(.bilder)?.kilde ?? "-"), brev \(RNBro.shared.flis(.brev)?.laast ?? "mangler"), i gang \(UserDefaults.standard.object(forKey: "hjem.rn.prover") == nil)")
    }

    /// Skjermbildet til chatten: aldri når noe vernet kan synes, også på en flistype som ikke er kjent
    static func prøvBildevern() async {
        func vegg(_ type: String, _ mer: [String: Any]) { if let d = try? JSONSerialization.data(withJSONObject: ["v": [["id": "x", "type": type, "x": 0, "y": 0, "b": 1, "h": 1].merging(mer) { $1 }]]) { RNBro.shared.ta(VeggNokkel.rnRad(Vegger.shared.rnId, "Tor", "borte"), d) } }
        await nyVegg()
        var svar: [String] = []
        for (n, type, mer) in [("bare klokke", "klokke", [:]), ("festet e-post", "epost", ["laast": "alltid", "epostId": "oppdiktet"]), ("festet e-post, skjult", "epost", ["laast": "skjul", "epostId": "oppdiktet"]),
                               ("ukjent flis med post", "nyflis", ["kilder": ["post"], "laast": "alltid"]), ("ukjent flis med penger", "nyflis", ["kilder": ["penger"], "laast": "litt"])] as [(String, String, [String: Any])] {
            vegg(type, mer)
            try? await Task.sleep(for: .seconds(1.5))
            svar.append("\(n): \(Skjermstatus.kanAvbildes ? "ja" : "nei")")
        }
        noter("skjermbilde: \(svar)")
        // Kildenavnet bestemmer tabellen. Hun er ikke logget inn her, så ingenting kan hentes uansett.
        var e: [String] = []
        for o in [["kilde": "elisabeth.loft", "tabell": "vaner_data"], ["kilde": "elisabeth.finnesikke", "tabell": "trening_data"], ["kilde": "elisabeth.loft", "tabell": "trening_data"]] {
            do { _ = try await RNRest.kall(o.merging(["som": "elisabeth"]) { $1 }); e.append("FEIL") } catch { e.append((error as? RNHandlinger.Feil)?.tekst ?? "annen feil") }
        }
        noter("Elisabeths kilder: \(e)")
    }

    /// Et trykk på en flis Swift tegner: når det fram til riktig lag? Og bilen på låst vegg.
    static func prøvTreff() async {
        // Laget flisene ligger i. Punktene er i dets egne mål, som rammene fra React Native.
        func finn(_ v: UIView) -> UIView? { String(describing: type(of: v)).hasPrefix("Flate") ? v : v.subviews.lazy.compactMap(finn).first }
        func lag(_ x: Double, _ y: Double) -> String {
            guard let v = vindu, let flate = finn(v) else { return "fant ikke laget" }
            let p = flate.convert(CGPoint(x: x, y: y), to: v)
            var h = v.hitTest(p, with: nil), navn: [String] = []
            while let n = h { navn.append(String(describing: type(of: n))); h = n.superview }
            return navn.contains { $0.contains("RCT") || $0.contains("Expo") } ? "React Native" : navn.first.map { "Swift (\($0.prefix(30)))" } ?? "ingen"
        }
        RNBro.shared.ta("hjem.prove.rn.valg.swift", Data(#"{"v":["klokke","handle","huske"]}"#.utf8))
        let f = { (type: String, x: Int, y: Int, b: Int, h: Int) in ["id": type, "type": type, "x": x, "y": y, "b": b, "h": h] as [String: Any] }
        if let d = try? JSONSerialization.data(withJSONObject: ["v": [f("klokke", 0, 0, 3, 1), f("huske", 0, 1, 1, 3), f("handle", 1, 1, 2, 3)]]) { RNBro.shared.ta(VeggNokkel.rnRad(Vegger.shared.rnId, "Tor", "borte"), d) }
        try? await Task.sleep(for: .seconds(3))
        guard let r = RNBro.shared.rammer.first(where: { $0.flis.type == .handle }) else { noter("treff: handle-flisa mangler"); return }
        let mx = r.x + r.b / 2, my = r.y + r.h / 2, bunn = r.y + r.h - 45
        noter("treff: midt i flisa \(lag(mx, my)), nederst \(lag(540, bunn))")
        RNBro.shared.ta(#"{"type":"fang","paa":true}"#)
        try? await Task.sleep(for: .milliseconds(500))
        noter("treff med «Bytt ut» over: \(lag(mx, my))")
        RNBro.shared.ta(#"{"type":"fang","paa":false}"#)
        // En handling i en Swift-flis: boblen er React Native sin, og Angre når tilbake
        var angret = false
        noter("melder fra Swift: \(RNBro.shared.tarGjort)")
        SwiftGjort.shared.meld("hus.lys", "Lyset er tent") { angret = true }
        try? await Task.sleep(for: .seconds(2))
        noter("treff med boble: nederst \(lag(540, bunn)), midt i flisa \(lag(mx, my)), boblen står der \(await lest().contains { $0.contains("Lyset er tent") }), foran \(RNBro.shared.foran.map { "\(Int($0.minY))–\(Int($0.maxY))" }), flisa \(Int(r.y))–\(Int(r.y + r.h))")
        for id in 1...9 { RNBro.shared.ta("{\"type\":\"angreGjort\",\"id\":\(id)}") }
        noter("angret i Swift: \(angret)")
        // Bilen på låst vegg: å åpne stoppes av veggen, å låse og lukke av at ingen finger er sett (ingen bil her)
        var svar: [String] = []
        for h in ["laasOpp", "bagasje", "frunk", "laas", "bagasjeIgjen"] {
            do { _ = try await Bilnøkkel.shared.kall(h); svar.append("\(h): FEIL, gikk gjennom") } catch { svar.append("\(h): \((error as? RNHandlinger.Feil)?.tekst ?? "annen feil")") }
        }
        noter("bilen, åpen \(Naerhet.shared.nær): \(svar)")
        await skriv("treff")
    }

    static var scener: [SBScene] {
        [
            SBScene("vegg", sider: 1, for_: { leggKalender(); legg(fest: false) }, etter: { await skriv("vegg"); noter("vegg uten id: viser \(await lest().prefix(12)), klokka \(RNBro.shared.flis(.klokke)?.utseende ?? "mangler") \(RNBro.shared.flis(.klokke)?.laast ?? "mangler")") }) { vegg },
            SBScene("meny", sider: 1, etter: { await prøvMeny(false) }) { vegg },
            SBScene("meny-rediger", sider: 1, etter: { await prøvMeny(true) }) { vegg },
            SBScene("treff", sider: 1, etter: { await prøvTreff() }) { vegg },
            SBScene("angre", sider: 1, etter: { await prøvAngre() }) { vegg },
            SBScene("bildevern", sider: 1, etter: { await prøvBildevern() }) { vegg },
            SBScene("oppgradering", sider: 1, etter: { await prøvOppgradering() }) { vegg },
            SBScene("elisabeth-kode", sider: 1) { AnyView(NavigationStack { ElisabethSide() }) },
            SBScene("rediger", sider: 1, etter: { Vegg.shared.rediger = true; await skriv("rediger") }) { vegg },
            SBScene("hull", sider: 1, for_: { leggHull() }, etter: { await prøvHull() }) { vegg },
            SBScene("vegger", sider: 1, etter: { await prøvVegger() }) { vegg },
            SBScene("legg-til", sider: 1, etter: { Vegg.shared.visLeggTil = true; await skriv("legg-til") }) { vegg },
            SBScene("flisvalg", sider: 1, etter: { await prøvFlisvalg() }) { vegg },
            SBScene("trykk", sider: 1, etter: { await prøvTrykk() }) { vegg },
            SBScene("topp", sider: 1, etter: { await prøvTopp() }) { vegg },
        ]
    }

    /// Tegnet i iPadens mål og krympet, som på den indre skjermen
    static var vegg: AnyView {
        AnyView(GeometryReader { g in
            let s = min(g.size.width / 1080, g.size.height / 810)
            ReactVegg(innstillinger: {}).environmentObject(Store.shared).environmentObject(MacData.shared).environment(\.veggSkala, s)
                .frame(width: 1080, height: 810).scaleEffect(s).frame(width: g.size.width, height: g.size.height)
        })
    }
}
