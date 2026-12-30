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
                       "bilder", "album", "gjoremaltall", "post", "penger", "skjerm", "posisjoner", "hjemsted", "poeng", "kjeder", "plakat", "dagsverk",
                       "postantall", "pengeframdrift", "formuehistorikk", "formueretning", "bil.styring", "handleliste.pleier", "elisabeth"]
    /// Det bare Tors profil får
    static let tors: Set<String> = ["gjoremaltall", "vakter", "kalender", "kalendere", "gjoremal", "post", "penger", "moter", "posisjoner", "hjemsted", "poeng", "kjeder", "plakat", "dagsverk",
                                             "postantall", "pengeframdrift", "formuehistorikk", "formueretning", "bil.styring"]
    /// Det som følger låsen, og skal bort med en gang veggen låses
    private static let låste: Set<String> = ["post", "postantall", "penger", "pengeframdrift", "formuehistorikk", "formueretning"]

    private var ønsket: Set<String> = []
    /// Det React Native har bedt om, og det widgetene trenger
    private var fraSiden: Set<String> = []
    private var tilWidget: Set<String> = []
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
    /// Festede e-poster (`epost:<konto>:<id>`), bare i minnet
    private var eposter: [String: [String: Any]] = [:]
    private var hjemsted: [String: Any]?
    /// Målinger fra Helse, bare i minnet og bare så lenge veggen er åpen på Tors profil
    private var helse: [String: [String: Any]] = [:]

    // MARK: Hvilke

    func ønsk(_ navn: [String]) {
        fraSiden = Set(navn.filter { Self.navn.contains($0) || $0.hasPrefix("epost:") || $0.hasPrefix("bilder.") || RNHelse.shared.maaling($0) != nil || RNTillatt.shared.kilder[$0] != nil })
        bruk()
    }
    func ønskTilWidget(_ navn: Set<String>) {
        let ny = navn.intersection(Self.navn)
        guard ny != tilWidget else { return }
        tilWidget = ny
        bruk()
    }
    /// Kildene slik de er nå, i samme form som React Native får dem
    func forWidget(_ navn: Set<String>) -> [String: [String: Any]] {
        var ut: [String: [String: Any]] = [:]
        for n in navn.intersection(Self.navn) { ut[n] = !RNBro.shared.kanBruke(n) ? ["status": "mangler"] : les(n) }
        return ut
    }
    private func bruk() {
        let ny = fraSiden.union(tilWidget)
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
        if ønsket.contains("hus") { hør(RNHusdata.shared) }
        if ønsket.contains("bil.styring") { hør(Bilnøkkel.shared) }
        if ønsket.contains("elisabeth") || ønsket.contains(where: { $0.hasPrefix("elisabeth.") }) { hør(ElisabethOkt.shared) }
        if !ønsket.isDisjoint(with: Self.pengekilder) { hør(MacData.shared); hør(VeggBudsjett.shared) }
        if !ønsket.isDisjoint(with: ["post", "postantall"]) { hør(VeggBrev.shared) }
        if ønsket.contains("dagsverk") { hør(JobbFraTelefon.shared) }
        if ønsket.contains("handleliste.pleier") { hør(HandleLager.felles) }
        if !ønsket.isDisjoint(with: Self.gjørekilder) { lyttere.append(GjorelisteBro.endret.sink { [weak self] in Task { @MainActor in self?.endret() } }) }
        for n in oppgaver.keys where !ønsket.contains(n) { oppgaver[n]?.cancel(); oppgaver[n] = nil }
        for n in ønsket { hold(n) }
    }

    private static let pengekilder: Set<String> = ["penger", "pengeframdrift", "formuehistorikk", "formueretning"]
    private static let gjørekilder: Set<String> = ["gjoremal", "gjoremaltall", "poeng", "kjeder", "plakat"]

    /// Henter det som ikke kommer av seg selv, så lenge en flis ønsker det
    private func hold(_ n: String, tving: Bool = false) {
        if tving { oppgaver[n]?.cancel(); oppgaver[n] = nil }
        guard oppgaver[n] == nil else { return }
        let jobb: (@MainActor () async -> Double)? = switch n {
        case _ where Self.gjørekilder.contains(n): { await GjorelisteBro.hold { HjemOkt(tilgang: try await API.shared.token(), utloper: Date().timeIntervalSince1970 + 120, epost: await API.shared.email) }; return 60 }
        case "vakter", "dagsverk": { await JobbFraTelefon.shared.hold(); return 60 }
        case "musikk": { await SpotifyStyrer.shared.hold(); return 30 }
        case "spillelister": { await SpotifyStyrer.shared.hentLister(); return 1800 }
        case "hus": {
            await RNHusdata.shared.hent()
            return HjemValg.tall(Date().timeIntervalSince(Berøring.shared.sist) < 30 ? .husAktivt : .husHvert)
        }
        case _ where Self.pengekilder.contains(n): {
            await MacData.shared.lastInnstillinger()
            if RNData.shared.åpning("penger") != .skjul { await MacData.shared.lastSparing(); await VeggBudsjett.shared.hent() }
            return 120
        }
        case "bilder": { await RNData.shared.hentBilder(); return 3600 }
        // Et eget album i en flis: bilder.<ipad|google|telefon>.<album>
        case _ where n.hasPrefix("bilder.") && RNTillatt.shared.kilder[n] == nil: {
            let d = n.split(separator: ".", maxSplits: 2, omittingEmptySubsequences: false).map(String.init)
            var f = VeggFlis(type: .bilder, x: 0, y: 0, b: 1, h: 1)
            f.kilde = d.count > 1 ? d[1] : "ipad"; f.album = d.count > 2 ? d[2] : ""
            RNData.shared.egne[n] = await RNData.shared.bilder(f, antall: 6, tilfeldig: true)
            return 3600
        }
        case "posisjoner", "hjemsted": { await RNData.shared.hentPosisjoner(); return 60 }
        case "bil.styring": { await Bilnøkkel.shared.meldInn(); return 3600 }
        case _ where n.hasPrefix("epost:"): { await RNData.shared.hentEpost(n); return 900 }
        case _ where n.hasPrefix(RNHelse.foran): { let s = await RNHelse.shared.hent(n); if RNHelse.kanVises { RNData.shared.helse[n] = s }; return 300 }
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
        case "post", "postantall": await VeggKalender.shared.hent(); await VeggBrev.shared.hent()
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
        guard RNBro.shared.kanBruke(kilde) else { return .skjul }
        if Naerhet.shared.nær { return .alltid }
        var best = Låst.skjul
        for (f, valg) in RNBro.shared.flisvalgNå() {
            guard Self.bruker(f, valg).contains(kilde), let v = RNBro.låst(f, valg) else { continue }
            if v == .alltid { return .alltid }
            if v == .litt { best = .litt }
        }
        return best
    }
    /// Noe på veggen viser, eller kan vise, e-post, penger, Helse eller noe av Elisabeths. Til skjermbildet i Skjermstatus.
    var viserVernet: Bool {
        if åpning("post") != .skjul || åpning("penger") != .skjul { return true }
        // Det React Native har fått. En kilde som ikke er låst, regnes som vist, også når flistypen er ukjent her.
        for n in ønsket {
            let k = RNTillatt.shared.kilder[n]
            guard Self.låste.contains(n) || n.hasPrefix("epost:") || n.hasPrefix("elisabeth.") || n.hasPrefix(RNHelse.foran) || k?.vern != nil || k?.kunTor == true else { continue }
            let s = les(n)
            if !["laast", "mangler"].contains(s["status"] as? String ?? "") || s["antall"] != nil { return true }
        }
        // En festet e-post kan vises uten at «post» er åpen
        if RNBro.shared.flisvalgNå().contains(where: { f, valg in
            (f["type"] as? String == "epost" || valg["post"] != nil || valg["epostId"] != nil || f["epostId"] != nil) && RNBro.låst(f, valg).map { $0 != .skjul } == true
        }) { return true }
        // Fliser Swift tegner, også inni Smartflisa
        let vernet: Set<FlisType> = [.brev, .sparemal, .formue, .budsjett]
        return (RNBro.shared.rammer.map(\.flis) + Vegg.shared.fliser).contains { f in
            (vernet.contains(f.type) && f.låsValg != .skjul) || (f.type == .smart && (f.inne ?? []).contains { vernet.contains($0.type) && $0.låsValg != .skjul })
        }
    }
    /// Elisabeth har låst opp: kildene hennes hentes med en gang, ikke ved neste runde
    func hentHenne() {
        for n in ønsket where n.hasPrefix("elisabeth.") { hold(n, tving: true) }
        vurderLåsen(alltid: true)
    }
    /// Hvilke vernede kilder flisa åpner når veggen er låst. En festet e-post står ikke her: den ville åpnet hele innboksen.
    private static func bruker(_ f: [String: Any], _ valg: [String: Any]) -> [String] {
        if let k = f["kilder"] as? [String] ?? valg["kilder"] as? [String] { return k }
        switch f["type"] as? String {
        // «Lag din egen»: kildene står i beskrivelsen
        case "egen":
            guard let b = valg["beskrivelse"], JSONSerialization.isValidJSONObject(b), let d = try? JSONSerialization.data(withJSONObject: b) else { return [] }
            let t = String(decoding: d, as: UTF8.self)
            return ["post", "penger"].filter { t.contains("\"kilde\":\"\($0)\"") }
        case "brev", "post": return ["post"]
        case "sparemal", "formue", "budsjett", "penger": return ["penger"]
        default: return []
        }
    }
    private var låstegn: [String] = []
    /// Kalles når oppsettet er endret, så det som ikke lenger er lov, tas bort med en gang
    func vurderLåsen(alltid: Bool = false) {
        // Bare når noe som avgjør hva som er åpent, er endret. Ellers kommer endringen med den vanlige, dempede sendingen.
        let e = ElisabethOkt.shared, tegn = ["\(Naerhet.shared.nær)", "\(Naerhet.shared.besøk)", Vegg.shared.profil, "\(åpning("post"))", "\(åpning("penger"))", "\(RNHelse.kanVises)",
                                             "\(e.innlogget)", "\(e.aapen)", e.delt.sorted().joined(), e.låst.sorted().joined(), RNBro.shared.festede.joined(separator: ",")]
        guard alltid || tegn != låstegn else { return }
        låstegn = tegn
        if Vegg.shared.profil != "Tor" { eposter = [:] }
        if !RNHelse.kanVises { helse = [:] }
        let n = ønsket.filter { Self.låste.contains($0) || $0.hasPrefix("epost:") || $0.hasPrefix("elisabeth") || $0.hasPrefix(RNHelse.foran) || RNTillatt.shared.kilder[$0]?.vern != nil }
        if !n.isEmpty { send(n) }
    }
    /// Tor har endret hva Elisabeths profil kan bruke: gjelder med en gang
    func tillatelserEndret() { endret(straks: true) }
    /// Elisabeth er logget ut: ingenting av hennes ligger igjen
    func tømHenne() {
        for n in egne.keys where n.hasPrefix("elisabeth.") { egne[n] = nil }
        vurderLåsen(alltid: true)
    }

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
            if !RNBro.shared.kanBruke(n) || (RNTillatt.shared.kilder[n]?.kunTor == true && Vegg.shared.profil != "Tor") {
                o["status"] = "mangler"
            } else {
                o.merge(les(n)) { $1 }
            }
            guard let d = try? JSONSerialization.data(withJSONObject: o, options: .sortedKeys), d != sendt[n] else { continue }
            sendt[n] = d
            if tilWidget.contains(n) { EgneWidgeter.shared.planlegg() }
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
        case "kalendere": return klar(VeggKalender.shared.lager.calendars.filter { RNBro.shared.paaVeggen($0) }.map { ["id": $0.id, "navn": $0.name, "farge": $0.colorHex] })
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
                var o: [String: Any] = ["id": b.id, "fra": b.fra ?? "", "sett": b.sett_at != nil, "tid": Self.ms(Dato.tidspunkt(b.created_at) ?? .now)]
                o["til"] = b.til; o["tekst"] = b.tekst; o["hjerte"] = b.hjerte; o["festet"] = b.festet; o["lyd"] = b.lyd; o["bilde"] = b.bilde
                if let t = b.tegning, let d = try? JSONEncoder().encode(t), let x = try? JSONSerialization.jsonObject(with: d) { o["tegning"] = x }
                return o
            })
        case "hus":
            let h = RNHusdata.shared
            if h.status == "klar" { return klar(h.enheter.map(RNHus.enhet)) }
            var o: [String: Any] = ["status": h.status]
            o["feil"] = h.feil
            return o
        case "musikk":
            let s = SpotifyStyrer.shared
            guard s.klient != nil else { return ["status": "mangler"] }
            var o: [String: Any] = ["navn": s.laat?.navn ?? "", "artist": s.laat?.artist ?? "", "uri": s.laat?.uri ?? "", "spiller": s.spiller,
                                    "posisjon": s.posisjon.rounded(), "lengde": s.laat?.lengde ?? 0, "malt": Self.ms(s.målt), "venter": s.venter]
            if s.omslag != nil, let l = s.laat { o["omslag"] = SpotifyStyrer.omslagsfil.absoluteString + "?" + String(l.uri.hashValue) }
            o["melding"] = s.melding
            o["farger"] = s.omslagsfarger()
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
        case "poeng": return GjorelisteBro.poeng().map { klar($0) } ?? ["status": "henter"]
        case "kjeder": return GjorelisteBro.kjeder().map { klar($0) } ?? ["status": "henter"]
        case "plakat": return GjorelisteBro.tall() == nil ? ["status": "henter"] : klar(GjorelisteBro.plakat() ?? NSNull())
        case "dagsverk": return JobbFraTelefon.shared.deling.map { klar($0.skjermer) } ?? ["status": "mangler"]
        case "handleliste.pleier": return klar(HandleLager.felles.kjente.map { ["tekst": $0.tekst, "ganger": $0.ganger] })
        case "bil.styring":
            let b = Bilnøkkel.shared
            var o: [String: Any] = ["tilstand": b.godkjent ? "godkjent" : b.melding != nil ? "avvist" : "ingen"]
            o["grunn"] = b.melding
            return klar(o)
        case "elisabeth": return klar(["innlogget": ElisabethOkt.shared.innlogget, "aapen": ElisabethOkt.shared.aapen, "delt": ElisabethOkt.shared.delt.sorted(), "laast": ElisabethOkt.shared.låst.sorted()])
        case "postantall": return åpning("post") == .skjul ? ["status": "laast"] : VeggBrev.shared.hentet ? klar(["antall": VeggBrev.shared.antall]) : ["status": "henter"]
        case "pengeframdrift": return framdrift()
        case "formuehistorikk", "formueretning": return formue(n)
        case "hjemsted": return hjemsted.map { klar($0) } ?? ["status": "mangler"]
        case "posisjoner": return posisjoner.isEmpty ? (feil[n].map { ["status": "feil", "feil": $0] } ?? ["status": "mangler"]) : klar(posisjoner)
        case "skjerm":
            var o: [String: Any] = ["profil": Vegg.shared.profil, "naer": Naerhet.shared.nær, "besok": Naerhet.shared.besøk, "sistRort": Self.ms(Berøring.shared.sist),
                                    "nett": Store.shared.frakoblet == nil, "navn": Vegger.shared.navn]
            o["vegg"] = Vegger.shared.rnId
            UIDevice.current.isBatteryMonitoringEnabled = true
            if UIDevice.current.batteryLevel >= 0 { o["batteri"] = Int((UIDevice.current.batteryLevel * 100).rounded()) }
            return klar(o)
        case _ where n.hasPrefix(RNHelse.foran):
            guard RNHelse.kanVises else { return ["status": "laast"] }
            if let s = helse[n], s["status"] as? String != "laast" { return s }
            // Åpnet igjen: hent på nytt med en gang. Er en henting i gang, ventes det på den.
            if hentet[n] != nil { hentet[n] = nil; Task { @MainActor in self.hold(n, tving: true) } }
            return ["status": "henter"]
        case _ where n.hasPrefix("epost:"):
            let d = n.split(separator: ":").map(String.init)
            guard d.count == 3, Naerhet.shared.nær || RNBro.shared.erFestet(d[2]) else { eposter[n] = nil; return ["status": "laast"] }
            if let e = eposter[n] { return e.isEmpty ? ["status": "klar"] : klar(e) }
            return feil[n].map { ["status": "feil", "feil": $0] } ?? ["status": "henter"]
        default:
            if let v = RNTillatt.shared.kilder[n]?.vern {
                if v == "elisabeth" {
                    let e = ElisabethOkt.shared
                    guard e.innlogget else { egne[n] = nil; return ["status": "mangler"] }
                    guard e.kanVise(n) else { egne[n] = nil; return ["status": "laast"] }
                } else if åpning(v) != .alltid { return ["status": "laast"] }
            }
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
            return d.sorted { $0.start < $1.start }.map { v -> [String: Any] in
                let oppgaver = v.oppgaver.map { o -> [String: Any] in
                    let sted = o.strekning.components(separatedBy: "–").first?.trimmingCharacters(in: .whitespaces) ?? o.strekning
                    var r: [String: Any] = ["klokke": o.tid, "sted": sted, "strekning": o.strekning, "tekst": o.tekst]
                    // Klokkeslettet på vaktdagen. Etter midnatt hører det til dagen etter.
                    if let m = SmartTilstand.minutter(o.tid.replacingOccurrences(of: ".", with: ":")), var t = kal.date(bySettingHour: m / 60, minute: m % 60, second: 0, of: v.start) {
                        if t < v.start.addingTimeInterval(-3600) { t = kal.date(byAdding: .day, value: 1, to: t) ?? t }
                        r["tid"] = ms(t)
                    }
                    return r
                }
                return ["id": v.dato + v.nummer, "start": ms(v.start), "slutt": ms(v.slutt), "tittel": v.nummer, "slag": slag(v.start, v.slutt, v.nummer), "fra": v.fra, "til": v.til, "oppgaver": oppgaver]
            }
        }
        return VeggVakter.kalender(nå).map { ["id": $0.id, "start": ms($0.start), "slutt": ms($0.end), "tittel": $0.title, "slag": slag($0.start, $0.end, $0.title)] }
    }

    static func kalender() -> [[String: Any]] {
        VeggKalender.shared.friskSett()
        let lager = VeggKalender.shared.lager, idag = Calendar.current.startOfDay(for: .now)
        var sett: Set<String> = [], ut: [[String: Any]] = []
        // En uke tilbake også, til kalenderflisene
        for i in -7..<60 {
            guard let dag = Calendar.current.date(byAdding: .day, value: i, to: idag) else { continue }
            for e in lager.events(on: dag) where !sett.contains(e.id) {
                guard let k = lager.calendar(e.calendarKey), RNBro.shared.paaVeggen(k) else { continue }
                sett.insert(e.id)
                var o: [String: Any] = ["id": e.id, "tittel": e.title, "start": ms(e.start), "slutt": ms(e.end), "heldag": e.allDay, "kalender": k.name, "kalenderId": k.id, "farge": k.colorHex]
                o["sted"] = e.location
                o["kanEndres"] = lager.kanEndres(e)
                o["kanFlyttes"] = lager.kanEndres(e) && !e.recurring
                o["digital"] = e.videoURL != nil
                if AlarmMerker.gjelder(e) { o["alarmSatt"] = AlarmMerker.shared.erSatt(e) }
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

    /// Hvor langt han er kommet, aldri beløp
    private func framdrift() -> [String: Any] {
        if åpning("penger") == .skjul { return ["status": "laast"] }
        let d = MacData.shared
        var ut: [[String: Any]] = []
        for m in d.sparemal {
            let andel: Double = m.belop > 0 ? min(1, max(0, d.saldo(m.konto) / m.belop)) : 0
            ut.append(["id": m.id, "navn": m.navn, "naa": 0, "slag": "sparemal", "andel": andel])
        }
        for k in VeggBudsjett.shared.kategorier {
            let satt = max(0, k.tilgjengelig - k.aktivitet), andel: Double = satt > 0 ? min(1, max(0, k.tilgjengelig / satt)) : 0
            ut.append(["id": k.id, "navn": k.navn, "naa": 0, "slag": "budsjett", "andel": andel])
        }
        return klar(ut)
    }
    private func formue(_ n: String) -> [String: Any] {
        let alt = åpning("penger"), b = VeggBudsjett.shared
        if alt == .skjul || (n == "formuehistorikk" && alt != .alltid) { return ["status": "laast"] }
        if b.formue.isEmpty { return b.feil.map { ["status": "feil", "feil": $0] } ?? ["status": "henter"] }
        if n == "formuehistorikk" { return klar(b.formue.map { ["maned": $0.maned, "sum": $0.sum] as [String: Any] }) }
        // Bare retningen
        let summer = b.formue.map(\.sum), lav = summer.min() ?? 0, bredde = (summer.max() ?? 0) - lav
        return klar(b.formue.map { f -> [String: Any] in ["maned": f.maned, "sum": bredde > 0 ? ((f.sum - lav) / bredde * 100).rounded() / 100 : 0.5] })
    }

    // MARK: Hentinger

    private func hentEpost(_ n: String) async {
        let d = n.split(separator: ":").map(String.init)
        guard d.count == 3, Vegg.shared.profil == "Tor", Naerhet.shared.nær || RNBro.shared.erFestet(d[2]) else { return }
        do {
            let e = try await VeggBrev.shared.hentEn(d[2], konto: d[1])
            guard Naerhet.shared.nær || RNBro.shared.erFestet(d[2]) else { return }
            eposter[n] = e; feil[n] = nil
        } catch {
            guard !erAvbrutt(error) else { return }
            // Slettet i mellomtiden: klar, uten innhold
            if case APIError.http(404, _) = error { eposter[n] = [:]; return }
            feil[n] = hjemFeiltekst(error)
        }
    }

    /// Bilder som filer React Native kan vise, med det viktigste i dem. Høyst ti om gangen, og bare de siste ligger igjen.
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
            var motiv = Bildemotiv.ingen, mål = CGSize.zero
            if FileManager.default.fileExists(atPath: fil.path) {
                try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: fil.path)
                // Åpner bare toppen av fila til bildet faktisk trengs
                let lagret = UIImage(contentsOfFile: fil.path)
                mål = lagret?.size ?? .zero
                if let m = await Motivfinner.shared.kjent(b.motivId) { motiv = m } else if let lagret { motiv = await Motivfinner.shared.finn(b.motivId, lagret) }
            } else {
                guard let bilde = await b.last(side: 1600) else { continue }
                motiv = await Motivfinner.shared.finn(b.motivId, bilde)
                mål = bilde.size
                guard let d = await Task.detached(operation: { bilde.jpegData(compressionQuality: 0.82) }).value, (try? d.write(to: fil, options: .atomic)) != nil else { continue }
            }
            var o: [String: Any] = ["id": b.id, "adresse": fil.absoluteString, "midt": ["x": Double(motiv.midt.x), "y": Double(motiv.midt.y)],
                                    "motiv": ["ruter": motiv.ruter.map { [Double($0.minX), Double($0.minY), Double($0.width), Double($0.height)] }, "ansikter": motiv.ansikter, "viktig": motiv.viktig] as [String: Any]]
            if mål.width > 0, mål.height > 0 { o["maal"] = ["b": Double(mål.width), "h": Double(mål.height)] }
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
            let svar = try JSONSerialization.jsonObject(with: d) as? [String: Any], ny = svar?["posisjoner"] as? [[String: Any]] ?? []
            hjemsted = svar?["hjemsted"] as? [String: Any]
            let før = Dictionary(posisjoner.map { ($0["id"] as? String ?? "", $0["hjemme"] as? Bool) }, uniquingKeysWith: { a, _ in a })
            for p in ny {
                guard let id = p["id"] as? String, let sto = før[id] ?? nil, let nå = p["hjemme"] as? Bool, sto != nå else { continue }
                RNBro.shared.si(["type": "hendelse", "hva": nå ? "kom" : "dro", "id": id, "navn": p["navn"] ?? ""])
            }
            posisjoner = ny; feil["posisjoner"] = nil
        } catch { if !erAvbrutt(error) { feil["posisjoner"] = hjemFeiltekst(error) } }
    }

    private func hentEgen(_ n: String, _ k: RNTillatt.Kilde) async {
        let henne = k.vern == "elisabeth", sporring = k.valg.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        // Hennes hentes bare når de kan vises
        func kanVises() -> Bool { !henne || ElisabethOkt.shared.kanVise(n) }
        guard kanVises() else { return }
        do {
            let d = henne ? try await ElisabethOkt.shared.rest("GET", k.tabell, sporring, nil, nil) : try await API.shared.rest("GET", k.tabell, query: sporring)
            guard kanVises() else { return }
            egne[n] = try JSONSerialization.jsonObject(with: d); feil[n] = nil
        } catch {
            guard !erAvbrutt(error) else { return }
            feil[n] = (error as? RNHandlinger.Feil)?.tekst ?? hjemFeiltekst(error)
            if !henne, !(error is URLError) { Feillogg.logg("vegg.rn.kilde", "\(n): \(hjemFeilkode(error))") }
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

/// Husets enheter i formen React Native bruker. Serveren har alt tatt bort dører, låser og porter (supabase/functions/hjem/hus.ts).
enum RNHus {
    static func enhet(_ e: HAEntitet) -> [String: Any] {
        var attr: [String: Any] = [:]
        for (k, v) in e.attr ?? [:] { attr[k] = v.verdi }
        var o: [String: Any] = ["id": e.id, "navn": e.navn, "slag": e.slag ?? "maler", "tilstand": e.state, "attr": attr, "kan": e.kan ?? []]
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
