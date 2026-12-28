import Combine
import Felles
import GjorelisteKjerne
import Photos
import SwiftUI

/// Data til fliser som tegnes av React Native (Tor 28.12.2026: alle flisene skal etter hvert tegnes der, og Swift leverer
/// data, handlinger og lås). Formene står i hjem-rn/fliser/data.ts. En kilde sendes bare når veggen har en flis som ønsker
/// den, og bare når noe er endret. Post og penger følger valget «Når veggen er låst» på flisa som bruker dem, og tas bort
/// med en gang veggen låses.
@MainActor
final class RNData {
    static let shared = RNData()
    static let navn = ["vakter", "kalender", "kalendere", "gjoremal", "handleliste", "huskeliste", "vaer", "beskjeder", "hus", "musikk", "spillelister",
                       "bilder", "album", "gjoremaltall", "post", "penger", "skjerm", "posisjoner"]
    /// Det bare Tors profil får
    private static let tors: Set<String> = ["gjoremaltall", "vakter", "kalender", "kalendere", "gjoremal", "post", "penger", "moter", "posisjoner"]

    private var ønsket: Set<String> = []
    private var sendt: [String: Data] = [:]
    private var hentet: [String: Date] = [:]
    private var lyttere: [AnyCancellable] = []
    private var oppgaver: [String: Task<Void, Never>] = [:]
    private var venter: Task<Void, Never>?
    private(set) var bilder: [[String: Any]] = []
    private var posisjoner: [[String: Any]] = []
    private var feil: [String: String] = [:]
    /// Rader fra kilder som er lagt til på serveren, uten nytt bygg
    private var egne: [String: Any] = [:]

    // MARK: Hvilke

    func ønsk(_ navn: [String]) {
        let ny = Set(navn.filter { Self.navn.contains($0) || RNTillatt.shared.kilder[$0] != nil })
        guard ny != ønsket else { return }
        for n in ønsket.subtracting(ny) { sendt[n] = nil }
        ønsket = ny
        start()
        endret(straks: true)
    }
    /// Siden er startet på nytt og har ingenting
    func nyStart() { sendt = [:]; endret(straks: true) }
    func rørt() { if ønsket.contains("hus") { hold("hus", tving: true) } }

    private func start() {
        lyttere = []
        guard !ønsket.isEmpty else { oppgaver.values.forEach { $0.cancel() }; oppgaver = [:]; return }
        func hør<O: ObservableObject>(_ o: O) { lyttere.append(o.objectWillChange.sink { [weak self] _ in Task { @MainActor in self?.endret() } }) }
        hør(Naerhet.shared); hør(Vegg.shared); hør(Store.shared)
        if !ønsket.isDisjoint(with: ["kalender", "kalendere", "vakter"]) { hør(VeggKalender.shared.lager) }
        if ønsket.contains("vakter") { hør(JobbFraTelefon.shared) }
        if ønsket.contains("handleliste") { hør(HandleLager.felles) }
        if !ønsket.isDisjoint(with: ["musikk", "spillelister"]) { hør(SpotifyStyrer.shared) }
        if !ønsket.isDisjoint(with: ["hus", "penger"]) { hør(MacData.shared) }
        if ønsket.contains("penger") { hør(VeggBudsjett.shared) }
        if ønsket.contains("post") { hør(VeggBrev.shared) }
        if !ønsket.isDisjoint(with: ["gjoremal", "gjoremaltall"]) { lyttere.append(GjorelisteBro.endret.sink { [weak self] in Task { @MainActor in self?.endret() } }) }
        for n in oppgaver.keys where !ønsket.contains(n) { oppgaver[n]?.cancel(); oppgaver[n] = nil }
        for n in ønsket { hold(n) }
    }

    /// Henter det som ikke kommer av seg selv, så lenge en flis ønsker det
    private func hold(_ n: String, tving: Bool = false) {
        if tving { oppgaver[n]?.cancel(); oppgaver[n] = nil }
        guard oppgaver[n] == nil else { return }
        let jobb: (@MainActor () async -> Double)? = switch n {
        case "gjoremal", "gjoremaltall": { await GjorelisteBro.hold { HjemOkt(tilgang: try await API.shared.token(), utloper: Date().timeIntervalSince1970 + 120, epost: await API.shared.email) }; return 60 }
        case "vakter": { await JobbFraTelefon.shared.hold(); return 60 }
        case "musikk": { await SpotifyStyrer.shared.hold(); return 30 }
        case "spillelister": { await SpotifyStyrer.shared.hentLister(); return 1800 }
        case "hus": {
            await MacData.shared.lastHA()
            return HjemValg.tall(Date().timeIntervalSince(Berøring.shared.sist) < 30 ? .husAktivt : .husHvert)
        }
        case "penger": {
            await MacData.shared.lastInnstillinger()
            if RNData.shared.åpning("penger") == .alltid { await MacData.shared.lastSparing(); await VeggBudsjett.shared.hent() }
            return 120
        }
        case "bilder": { await RNData.shared.hentBilder(); return 3600 }
        case "posisjoner": { await RNData.shared.hentPosisjoner(); return 60 }
        default: RNTillatt.shared.kilder[n].map { k in { await RNData.shared.hentEgen(n, k); return max(15, k.hvert ?? 300) } }
        }
        guard let jobb else { return }
        oppgaver[n] = Task {
            while !Task.isCancelled {
                let vent = await jobb()
                hentet[n] = .now
                endret()
                try? await Task.sleep(for: .seconds(vent))
            }
        }
    }

    func oppdater(_ n: String) async {
        switch n {
        case "kalender", "kalendere": await VeggKalender.shared.hent()
        case "post": await VeggKalender.shared.hent(); await VeggBrev.shared.hent()
        case "vaer": await Store.shared.hentVaer(tving: true)
        case "handleliste", "huskeliste", "beskjeder": await Store.shared.last()
        default: hold(n, tving: true)
        }
        hentet[n] = .now
        endret(straks: true)
    }

    // MARK: Låsen

    /// Hva flisene som bruker kilden, får vise nå. Standarden er skjult.
    func åpning(_ kilde: String) -> Låst {
        guard Vegg.shared.profil == "Tor" else { return .skjul }
        if Naerhet.shared.nær { return .alltid }
        var best = Låst.skjul
        for f in RNBro.shared.fliserNå() {
            let bruker = Self.bruker(f)
            guard bruker.contains(kilde), let v = (f["laast"] as? String).flatMap(Låst.init(rawValue:)) else { continue }
            if v == .alltid { return .alltid }
            if v == .litt { best = .litt }
        }
        return best
    }
    private static func bruker(_ f: [String: Any]) -> [String] {
        if let k = f["kilder"] as? [String] { return k }
        switch f["type"] as? String {
        case "brev", "post": return ["post"]
        case "sparemal", "formue", "budsjett", "penger": return ["penger"]
        default: return []
        }
    }
    /// Kalles når oppsettet er endret, så det som ikke lenger er lov, tas bort med en gang
    func vurderLåsen() { if !ønsket.isDisjoint(with: ["post", "penger"]) { send(["post", "penger"]) } }

    // MARK: Sending

    private func endret(straks: Bool = false) {
        // Det som blir låst, skal bort nå, ikke om litt
        vurderLåsen()
        if straks { venter?.cancel(); venter = nil; send(ønsket); return }
        guard venter == nil else { return }
        venter = Task { try? await Task.sleep(for: .milliseconds(250)); guard !Task.isCancelled else { return }; venter = nil; send(ønsket) }
    }

    private func send(_ navn: Set<String>) {
        for n in navn.intersection(ønsket).sorted() {
            var o: [String: Any] = ["type": "kilde", "navn": n]
            if Self.tors.contains(n) || RNTillatt.shared.kilder[n]?.kunTor == true, Vegg.shared.profil != "Tor" {
                o["status"] = "mangler"
            } else {
                o.merge(les(n)) { $1 }
            }
            guard let d = try? JSONSerialization.data(withJSONObject: o, options: .sortedKeys), d != sendt[n] else { continue }
            sendt[n] = d
            if let h = hentet[n] { o["hentet"] = h.timeIntervalSince1970 * 1000 }
            RNBro.shared.si(o)
        }
    }

    private static func ms(_ d: Date) -> Double { (d.timeIntervalSince1970 * 1000).rounded() }
    private func klar(_ d: Any) -> [String: Any] { ["status": "klar", "data": d] }
    private func eller(_ d: [Any], _ henter: Bool, _ feil: String?) -> [String: Any] {
        if d.isEmpty, let feil { return ["status": "feil", "feil": feil] }
        return d.isEmpty && henter ? ["status": "henter"] : klar(d)
    }

    private func les(_ n: String) -> [String: Any] {
        switch n {
        case "vakter": return klar(Self.vakter())
        case "kalender": return eller(Self.kalender(), VeggKalender.shared.lager.calendars.isEmpty, VeggKalender.shared.feil)
        case "kalendere": return klar(VeggKalender.shared.lager.calendars.filter { $0.eier == true }.map { ["id": $0.id, "navn": $0.name, "farge": $0.colorHex] })
        case "gjoremal":
            guard let d = GjorelisteBro.data() else { return GjorelisteBro.feil.map { ["status": "feil", "feil": $0] } ?? ["status": "henter"] }
            return klar(d)
        case "gjoremaltall": return GjorelisteBro.tall().map { klar($0) } ?? ["status": "henter"]
        case "handleliste":
            return klar(HandleLager.felles.varer.map { ["id": $0.id, "tekst": $0.tekst, "ferdig": false, "av": $0.laget_av ?? ""] })
        case "huskeliste":
            return klar(Store.shared.liste.filter { $0.liste == "huske" }.map { r in
                var o: [String: Any] = ["id": r.id, "tekst": r.tekst, "ferdig": r.done]
                o["av"] = r.laget_av; o["frist"] = r.frist
                return o
            })
        case "vaer":
            guard let v = Store.shared.vaer else { return Store.shared.sted == nil ? ["status": "mangler"] : Store.shared.vaerFeil.map { ["status": "feil", "feil": $0] } ?? ["status": "henter"] }
            return klar([Self.vaer(v)])
        case "beskjeder":
            return klar(Store.shared.beskjeder.map { b in
                var o: [String: Any] = ["id": b.id, "fra": b.fra ?? "", "sett": b.sett_at != nil, "tid": Self.ms(Dato.tidspunkt(b.created_at) ?? .now), "tegning": b.tegning != nil]
                o["til"] = b.til; o["tekst"] = b.tekst
                return o
            })
        case "hus":
            switch MacData.shared.ha {
            case .klar(let e): return klar(e.compactMap(RNHus.enhet))
            case .henter: return ["status": "henter"]
            case .ikkeOppsatt: return ["status": "mangler"]
            case .feil(let f): return ["status": "feil", "feil": f]
            }
        case "musikk":
            let s = SpotifyStyrer.shared
            guard s.klient != nil else { return ["status": "mangler"] }
            var o: [String: Any] = ["navn": s.laat?.navn ?? "", "artist": s.laat?.artist ?? "", "uri": s.laat?.uri ?? "", "spiller": s.spiller,
                                    "posisjon": s.posisjon.rounded(), "lengde": s.laat?.lengde ?? 0, "malt": Self.ms(s.målt), "venter": s.venter]
            if s.omslag != nil, let l = s.laat { o["omslag"] = SpotifyStyrer.omslagsfil.absoluteString + "?" + String(l.uri.hashValue) }
            o["melding"] = s.melding
            return klar(o)
        case "spillelister":
            switch SpotifyStyrer.shared.lister {
            case .klar(let l): return klar(l.map { ["id": $0.uri, "navn": $0.navn, "bilde": $0.bilde?.absoluteString ?? ""] })
            case .loggInn: return ["status": "mangler"]
            case .henter: return ["status": "henter"]
            case .feil(let f): return ["status": "feil", "feil": f]
            }
        case "bilder": return bilder.isEmpty ? ["status": oppgaver[n] == nil ? "mangler" : "henter"] : klar(bilder)
        case "album":
            guard Album.harTilgang else { return ["status": "mangler"] }
            return klar([["id": "", "navn": "Favoritter"]] + Album.alle().map { ["id": $0.localIdentifier, "navn": $0.localizedTitle ?? "Uten navn"] })
        case "post": return post()
        case "penger": return penger()
        case "posisjoner": return posisjoner.isEmpty ? (feil[n].map { ["status": "feil", "feil": $0] } ?? ["status": "mangler"]) : klar(posisjoner)
        case "skjerm":
            var o: [String: Any] = ["profil": Vegg.shared.profil, "naer": Naerhet.shared.nær, "besok": Naerhet.shared.besøk, "sistRort": Self.ms(Berøring.shared.sist),
                                    "nett": Store.shared.frakoblet == nil, "navn": Vegger.shared.navn]
            o["vegg"] = Vegger.shared.rnId
            UIDevice.current.isBatteryMonitoringEnabled = true
            if UIDevice.current.batteryLevel >= 0 { o["batteri"] = Int((UIDevice.current.batteryLevel * 100).rounded()) }
            return klar(o)
        default:
            if let d = egne[n] { return klar(d) }
            return feil[n].map { ["status": "feil", "feil": $0] } ?? ["status": "henter"]
        }
    }

    // MARK: Formene

    static func vakter() -> [[String: Any]] {
        let nå = Date(), kal = Calendar.current
        func slag(_ s: Date, _ e: Date, _ t: String) -> String {
            if t.lowercased().contains("reserve") { return "reserve" }
            let k = kal.component(.hour, from: s)
            if !kal.isDate(s, inSameDayAs: e) || k >= 20 { return "natt" }
            return k < 8 ? "tidlig" : k < 12 ? "dag" : "sen"
        }
        if let d = JobbFraTelefon.shared.deling?.vakter.filter({ $0.slutt > nå }), !d.isEmpty {
            return d.sorted { $0.start < $1.start }.map { v in
                ["id": v.dato + v.nummer, "start": ms(v.start), "slutt": ms(v.slutt), "tittel": v.nummer, "slag": slag(v.start, v.slutt, v.nummer), "fra": v.fra, "til": v.til,
                 "oppgaver": v.oppgaver.map { ["klokke": $0.tid, "sted": $0.strekning, "tekst": $0.tekst] }]
            }
        }
        return VeggVakter.kalender(nå).map { ["id": $0.id, "start": ms($0.start), "slutt": ms($0.end), "tittel": $0.title, "slag": slag($0.start, $0.end, $0.title)] }
    }

    static func kalender() -> [[String: Any]] {
        let lager = VeggKalender.shared.lager, idag = Calendar.current.startOfDay(for: .now)
        var sett: Set<String> = [], ut: [[String: Any]] = []
        for i in 0..<60 {
            guard let dag = Calendar.current.date(byAdding: .day, value: i, to: idag) else { continue }
            for e in lager.events(on: dag) where !sett.contains(e.id) {
                guard let k = lager.calendar(e.calendarKey), k.eier == true else { continue }
                sett.insert(e.id)
                var o: [String: Any] = ["id": e.id, "tittel": e.title, "start": ms(e.start), "slutt": ms(e.end), "heldag": e.allDay, "kalender": k.name, "kalenderId": k.id, "farge": k.colorHex]
                o["sted"] = e.location
                ut.append(o)
            }
        }
        return ut
    }

    static func vaer(_ v: Vaer) -> [String: Any] {
        func t(_ x: Vaer.Time) -> [String: Any] { ["tid": ms(x.tid), "temp": x.temp, "nedbor": x.nedbor ?? 0, "vind": x.vind, "symbol": x.symbol ?? "cloudy"] }
        let timer = v.timer.filter { $0.tid > Date().addingTimeInterval(-3600) }
        let dager = Dictionary(grouping: timer) { Dato.dag($0.tid) }.sorted { $0.key < $1.key }.map { dato, d -> [String: Any] in
            let midt = d.min { abs(Calendar.current.component(.hour, from: $0.tid) - 13) < abs(Calendar.current.component(.hour, from: $1.tid) - 13) }
            return ["dato": dato, "min": d.map(\.temp).min() ?? 0, "maks": d.map(\.temp).max() ?? 0, "nedbor": d.compactMap(\.nedbor).reduce(0, +), "symbol": midt?.symbol ?? "cloudy"]
        }
        var o: [String: Any] = ["sted": Store.shared.sted?.navn ?? "Hjemme", "timer": timer.map(t), "dager": dager]
        if let n = timer.first { o["naa"] = t(n) }
        if let s = Sol.tider(.now, lat: v.lat, lon: v.lon) { o["opp"] = ms(s.opp); o["ned"] = ms(s.ned) }
        return o
    }

    private func post() -> [String: Any] {
        let v = VeggBrev.shared
        switch åpning("post") {
        case .skjul: return ["status": "laast"]
        case .litt: return ["status": "laast", "antall": v.antall]
        case .alltid:
            return eller(v.brev.map { ["id": $0.id, "fra": $0.fra, "emne": $0.emne, "utdrag": $0.utdrag, "tid": Self.ms($0.tid), "konto": $0.konto, "kontonavn": $0.kontonavn] }, !v.hentet, v.feil)
        }
    }

    private func penger() -> [String: Any] {
        let d = MacData.shared, b = VeggBudsjett.shared
        switch åpning("penger") {
        case .skjul: return ["status": "laast"]
        case .litt: return ["status": "laast", "antall": d.sparemal.count]
        case .alltid:
            var ut: [[String: Any]] = []
            if case .klar = d.sparing { ut += d.sparemal.map { ["id": $0.id, "navn": $0.navn.isEmpty ? "Mål" : $0.navn, "naa": d.saldo($0.konto), "mal": $0.belop, "slag": "sparemal"] } }
            if let f = b.formue.last { ut.append(["id": "formue", "navn": "Formue", "naa": f.sum, "slag": "formue", "historikk": b.formue.map { ["maned": $0.maned, "sum": $0.sum] }]) }
            ut += b.kategorier.map { ["id": $0.id, "navn": $0.navn, "naa": $0.tilgjengelig, "mal": max(0, $0.tilgjengelig - $0.aktivitet), "slag": "budsjett"] }
            return eller(ut, b.feil == nil, b.feil)
        }
    }

    // MARK: Hentinger

    /// Bilder som filer React Native kan vise, med midten av det viktigste. Høyst ti om gangen, og bare de siste ligger igjen.
    func hentBilder(album: String = "", kilde: String = "ipad", antall: Int = 6, tilfeldig: Bool = true) async {
        var f = VeggFlis(type: .bilder, x: 0, y: 0, b: 1, h: 1)
        if let sto = RNBro.shared.flis(.bilder), album.isEmpty, kilde == "ipad" { f = sto } else { f.album = album; f.kilde = kilde }
        let ny = await bilder(f, antall: antall, tilfeldig: tilfeldig)
        if !ny.isEmpty { bilder = ny }
    }

    func bilder(_ f: VeggFlis, antall: Int, tilfeldig: Bool) async -> [[String: Any]] {
        let alle = f.bilder(), mappe = URL.cachesDirectory.appending(path: "rn-bilder")
        try? FileManager.default.createDirectory(at: mappe, withIntermediateDirectories: true)
        var ut: [[String: Any]] = []
        for b in (tilfeldig ? alle.shuffled() : alle.reversed()).prefix(min(10, max(1, antall))) {
            let navn = String(b.motivId.unicodeScalars.reduce(UInt64(5381)) { ($0 << 5) &+ $0 &+ UInt64($1.value) }, radix: 36) + ".jpg", fil = mappe.appending(path: navn)
            var midt = CGPoint(x: 0.5, y: 0.5)
            if FileManager.default.fileExists(atPath: fil.path) {
                try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: fil.path)
                if let m = await Motivfinner.shared.kjent(b.motivId) { midt = m.midt }
            } else {
                guard let bilde = await b.last(side: 1600) else { continue }
                midt = await Motivfinner.shared.finn(b.motivId, bilde).midt
                guard let d = await Task.detached(operation: { bilde.jpegData(compressionQuality: 0.82) }).value, (try? d.write(to: fil, options: .atomic)) != nil else { continue }
            }
            var o: [String: Any] = ["id": b.id, "adresse": fil.absoluteString, "midt": ["x": Double(midt.x), "y": Double(midt.y)]]
            if case .ipad(let a) = b { o["dato"] = a.creationDate.map { Dato.dag($0) }; if let l = a.location { o["lat"] = l.coordinate.latitude; o["lon"] = l.coordinate.longitude } }
            ut.append(o)
        }
        let filer = (try? FileManager.default.contentsOfDirectory(at: mappe, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        if filer.count > 60 {
            let etterTid = filer.sorted { ((try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast) > ((try? $1.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast) }
            for f in etterTid.dropFirst(60) { try? FileManager.default.removeItem(at: f) }
        }
        return ut
    }

    private func hentPosisjoner() async {
        do {
            let d = try await API.shared.funksjon("posisjoner")
            let ny = (try JSONSerialization.jsonObject(with: d) as? [String: Any])?["posisjoner"] as? [[String: Any]] ?? []
            let før = Dictionary(posisjoner.map { ($0["id"] as? String ?? "", $0["hjemme"] as? Bool) }, uniquingKeysWith: { a, _ in a })
            for p in ny {
                guard let id = p["id"] as? String, let sto = før[id] ?? nil, let nå = p["hjemme"] as? Bool, sto != nå else { continue }
                RNBro.shared.si(["type": "hendelse", "hva": nå ? "kom" : "dro", "id": id, "navn": p["navn"] ?? ""])
            }
            posisjoner = ny; feil["posisjoner"] = nil
        } catch { if !erAvbrutt(error) { feil["posisjoner"] = hjemFeiltekst(error) } }
    }

    private func hentEgen(_ n: String, _ k: RNTillatt.Kilde) async {
        do {
            let d = try await API.shared.rest("GET", k.tabell, query: k.valg.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) })
            egne[n] = try JSONSerialization.jsonObject(with: d); feil[n] = nil
        } catch {
            guard !erAvbrutt(error) else { return }
            feil[n] = hjemFeiltekst(error)
            if !(error is URLError) { Feillogg.logg("vegg.rn.kilde", "\(n): \(hjemFeilkode(error))") }
        }
    }
}

/// Soloppgang og solnedgang, regnet ut her (innenfor et par minutter). nil: midnattssol eller mørketid.
enum Sol {
    static func tider(_ d: Date, lat: Double, lon: Double) -> (opp: Date, ned: Date)? {
        let rad = Double.pi / 180
        let dag = (d.timeIntervalSince1970 / 86_400 + 2_440_587.5 - 2_451_545 + lon / 360).rounded() - lon / 360
        let m = (357.5291 + 0.98560028 * dag).truncatingRemainder(dividingBy: 360)
        let c = 1.9148 * sin(m * rad) + 0.02 * sin(2 * m * rad) + 0.0003 * sin(3 * m * rad)
        let l = (m + c + 282.9372).truncatingRemainder(dividingBy: 360)
        let midt = 2_451_545 + dag + 0.0053 * sin(m * rad) - 0.0069 * sin(2 * l * rad)
        let dekl = asin(sin(l * rad) * sin(23.44 * rad))
        let cosw = (sin(-0.833 * rad) - sin(lat * rad) * sin(dekl)) / (cos(lat * rad) * cos(dekl))
        guard abs(cosw) <= 1 else { return nil }
        let w = acos(cosw) / rad / 360
        func dato(_ j: Double) -> Date { Date(timeIntervalSince1970: (j - 2_440_587.5) * 86_400) }
        return (dato(midt - w), dato(midt + w))
    }
}

/// Husets enheter i formen React Native bruker. Dører, låser og porter er aldri med (`RNBro.synligForKoden`).
enum RNHus {
    static let slag = ["light": "lys", "climate": "varme", "vacuum": "stovsuger", "media_player": "musikk", "scene": "scene", "sensor": "maler",
                       "binary_sensor": "maler", "switch": "bryter", "fan": "vifte", "select": "valg", "person": "person", "camera": "kamera"]

    static func enhet(_ e: HAEntitet) -> [String: Any]? {
        guard let s = slag[e.domene], RNBro.synligForKoden(["id": e.id, "navn": e.navn]) || ["switch", "scene", "fan", "select", "binary_sensor", "person", "camera"].contains(e.domene) && !RNBro.sperret(e.id, e.navn) else { return nil }
        var attr: [String: Any] = [:]
        for (k, v) in e.attr ?? [:] { attr[k] = v.verdi }
        var o: [String: Any] = ["id": e.id, "navn": e.navn, "slag": e.slag ?? s, "tilstand": e.state, "attr": attr, "kan": e.kan ?? Array(RNBro.husTjenester[e.domene] ?? []).sorted()]
        o["rom"] = e.rom; o["etasje"] = e.etasje
        return o
    }
}

extension JSONValue {
    var verdi: Any {
        switch self {
        case .s(let v): v
        case .n(let v): v
        case .b(let v): v
        case .o(let v): v.mapValues(\.verdi)
        case .a(let v): v.map(\.verdi)
        case .null: NSNull()
        }
    }
}

extension Bildemotiv {
    /// Midten av det viktigste
    var midt: CGPoint {
        guard let alle = ruter.first.map({ ruter.dropFirst().reduce($0) { $0.union($1) } }) else { return CGPoint(x: 0.5, y: 0.5) }
        return CGPoint(x: alle.midX, y: alle.midY)
    }
}
