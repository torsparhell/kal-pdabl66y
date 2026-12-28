import AudioToolbox
import AVFoundation
import Felles
import HjemRNBibliotek
import SwiftUI

// Broen mellom React Native-veggen og appen (Tor 28.12.2026). Koden i React Native kan komme over nett, så den får bare det
// som står her: lese med Tors innlogging, skrive sine egne rader («hjem.prove.rn.…»), og be om de ekte flisene.
// Innloggingen blir i Swift. Meldingene går som JSON-tekst i feltet «json».

@MainActor
final class RNBro: ObservableObject {
    static let shared = RNBro()
    static let egne = "hjem.prove.rn."
    /// Tabellene koden over nett kan lese. Aldri hjem_innstillinger (sparemål), budsjett eller e-post.
    static let lesbare: Set<String> = ["hjem_liste", "hjem_beskjed", "hjem_fullfort"]

    static let apper: Set<String> = ["gjoreliste", "almanakk", "brev", "jobb", "budsjett", "moter", "regnskap", "loft"]
    static let husDomener: Set<String> = ["light", "vacuum", "climate", "media_player"]
    static let husTjenester: [String: Set<String>] = [
        "light": ["turn_on", "turn_off", "toggle"], "vacuum": ["start", "pause", "return_to_base", "locate"], "climate": ["turn_on", "turn_off"],
        "media_player": ["media_play_pause", "media_next_track", "media_previous_track", "volume_set", "volume_up", "volume_down"],
    ]

    /// Det som får gå videre til Home Assistant: en fast tjeneste, og bare navngitte enheter av samme slag. Alt annet
    /// (area_id, device_id, «all», lister med noe annet i, flere navn i én tekst) stopper hele kallet.
    static func trygtHuskall(_ o: [String: Any]) -> [String: Any]? {
        guard let domene = o["domene"] as? String, let tjeneste = o["tjeneste"] as? String, husTjenester[domene]?.contains(tjeneste) == true,
              let data = o["data"] as? [String: Any], Set(data.keys).isSubset(of: ["entity_id", "volume_level"]) else { return nil }
        let ider = data["entity_id"] as? [String] ?? (data["entity_id"] as? String).map { [$0] } ?? []
        guard !ider.isEmpty, ider.count <= 50, ider.allSatisfy({ $0.wholeMatch(of: #/[a-z_]+\.[a-z0-9_]+/#) != nil && $0.hasPrefix(domene + ".") }) else { return nil }
        var trygt: [String: Any] = ["entity_id": ider]
        if tjeneste == "volume_set" {
            guard let v = data["volume_level"] as? Double, (0...1).contains(v) else { return nil }
            trygt["volume_level"] = v
        }
        return ["domene": domene, "tjeneste": tjeneste, "data": trygt]
    }

    /// Lys, støvsuger, varme, musikk og målere. Aldri noe som sier om dører og porter er låst.
    static func synligForKoden(_ e: [String: Any]) -> Bool {
        let id = (e["id"] as? String ?? "").lowercased(), navn = (e["navn"] as? String ?? "").lowercased()
        let domene = id.split(separator: ".").first.map(String.init) ?? ""
        guard domene == "sensor" else { return husDomener.contains(domene) }
        return !["lock", "laas", "las_", "lås", "door", "dor", "dør", "port", "gate", "garage", "garasje"].contains { id.contains($0) || navn.contains($0) }
    }

    /// Systemets lyder
    static let lyder: [String: SystemSoundID] = ["ring": 1005, "pling": 1013, "ferdig": 1025, "tikk": 1104]
    private let stemme = AVSpeechSynthesizer()

    /// Ekte flis som React Native har satt av plass til
    struct Ramme: Decodable, Equatable { var flis: VeggFlis; var x: Double, y: Double, b: Double, h: Double
        /// Fargene bak flisa (hex, to eller flere), og hvor synlig den er (0–1). nil = som på den vanlige veggen
        var farger: [String]?, alfa: Double?
        /// Vuggingen i Rediger, i grader. nil = står stille
        var vugg: Double?
    }
    struct Dato_: Identifiable { var id: Int; var dato: Date }

    @Published private(set) var rammer: [Ramme] = []
    /// Teller opp når veggen bytter mellom Nær og Borte: da spiller åpningen
    @Published private(set) var runde = 0
    /// React Native tar alle trykk: redigering, eller noe som dekker hele skjermen
    @Published private(set) var fang = false
    /// Det React Native viser foran de ekte flisene (angre-boble, feilbanner)
    @Published private(set) var foran: [CGRect] = []
    /// Ekte flis som stilles inn nå, med den samme siden som på den vanlige veggen
    @Published var flisvalg: VeggFlis?
    /// Flis fra «Legg til» som skal få en størrelse, på den samme siden som på den vanlige veggen
    @Published var størrelse: FlisType?

    /// React Native tegner toppmenyen selv (koden over nett). Da vises ikke Swift-linja.
    @Published private(set) var egenTopp = false
    /// Det React Native ber om å få åpnet
    @Published var visInnstillinger = false
    @Published var visVegger = false
    @Published var visProfil: Profilvalg?
    struct Profilvalg: Identifiable { let id: String }

    /// Siste tilstand som ble sendt, så React Native bare får det som er nytt
    private var sistMeldt: Data?
    private var rader: [String: Any] = [:]
    /// Endret her, ikke sendt ennå. Overlever at appen lukkes.
    private var usendt: Set<String>
    /// Det serveren sist hadde, for innholdet i de nye flisene: med det kan endringer fra to skjermer slås sammen
    private var grunnlag: [String: Any] = [:]
    private static let innhold = egne + "innhold."
    private var sender = false
    /// Teller endringer her: en henting som gikk samtidig, kan ha lest det gamle (som i VeggSynk)
    private(set) var endringer = 0
    /// Tidsstemplene på det denne skjermen har skrevet: ekkoet fra sanntid skal ikke legge en eldre verdi tilbake
    private var egneTider: [String] = []
    private var klar = false
    /// Radene er lest fra serveren siden appen startet
    private(set) var lest = false
    private let lager = UserDefaults.standard

    private init() {
        usendt = Set(lager.stringArray(forKey: "hjem.rn.usendt") ?? [])
        if let d = lager.data(forKey: "hjem.rn.rader"), let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any] { rader = o }
        if let d = lager.data(forKey: "hjem.rn.grunnlag"), let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any] { grunnlag = o }
        else { grunnlag = rader.filter { $0.key.hasPrefix(Self.innhold) && !usendt.contains($0.key) } }
    }

    // MARK: Til React Native

    private func si(_ o: [String: Any]) {
        guard klar, let d = try? JSONSerialization.data(withJSONObject: o) else { return }
        BrownfieldMessaging.sendMessage(["json": String(decoding: d, as: UTF8.self)])
    }

    private func tilstand() -> [String: Any] {
        let v = Vegg.shared
        let start = (try? JSONEncoder().encode(v.fliser.filter { $0.type != .profil })).flatMap { try? JSONSerialization.jsonObject(with: $0) } ?? []
        let typer = FlisType.allCases.filter { $0 != .profil }.map { t in
            let f = VeggFlis(type: t, x: 0, y: 0, b: 1, h: 1)
            // stiler: kan bytte mellom livlig og tradisjonell. livlig: slik den er til noe er valgt.
            return ["type": t.rawValue, "navn": t.navn, "kunTor": t.kunTor, "kunNaer": t.kunNær, "innstillinger": t.harInnstillinger, "stiler": f.harStiler, "livlig": !f.tradisjonell] as [String: Any]
        }
        let profiler = Vegg.profiler.map { p in
            let f = ProfilUtseende.farge(p)
            return ["id": p, "navn": ProfilUtseende.navn(p), "ikon": ProfilUtseende.ikon(p), "bunn": Self.hex(f.bunn), "tekst": Self.hex(f.tekst)]
        }
        // naer: hvilket oppsett som vises. aapen: om e-post og penger er synlige nå.
        return ["type": "tilstand", "profil": v.profil, "naer": v.oppsett == .nær, "rediger": v.rediger, "start": start, "typer": typer,
                "besok": Naerhet.shared.besøk, "aapen": Naerhet.shared.nær, "profiler": profiler,
                "enhet": UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone",
                "vegg": Vegger.shared.rnId as Any? ?? NSNull(), "veggNavn": Vegger.shared.navn,
                "vegger": Vegger.shared.sortert.map { ["id": $0, "navn": Vegger.shared.alle[$0]?.navn ?? "", "vist": $0 == Vegger.shared.vist] as [String: Any] },
                "apning": UserDefaults.standard.string(forKey: Apning.nøkkel) ?? Apning.vend.rawValue,
                "versjon": Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "", "bro": RNKode.bro]
    }

    private static func hex(_ f: Color) -> String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(f).getRed(&r, green: &g, blue: &b, alpha: &a)
        let tall = [r, g, b].map { Int((min(1, max(0, $0)) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", tall[0], tall[1], tall[2])
    }

    func meldTilstand() {
        guard klar else { return }
        let t = tilstand()
        guard let d = try? JSONSerialization.data(withJSONObject: t, options: .sortedKeys), d != sistMeldt else { return }
        sistMeldt = d
        si(t)
    }
    func leggTil() { si(["type": "leggTil"]) }
    func ferdigMedDato(_ d: Dato_) {
        si(["type": "svar", "nr": d.id, "svar": d.dato.timeIntervalSince1970 * 1000])
    }

    /// Valg endret i flisas innstillinger. React Native eier oppsettet og lagrer det.
    func endret(_ f: VeggFlis) {
        flisvalg = f
        guard let d = try? JSONEncoder().encode(f), let o = try? JSONSerialization.jsonObject(with: d) else { return }
        si(["type": "flis", "flis": o])
    }
    func valgt(_ f: VeggFlis) { si(["type": "nyFlis", "flis": ["type": f.type.rawValue, "b": f.b, "h": f.h]]) }
    /// Et trykk i en ekte flis som ikke traff noe annet. React Native avgjør om det betyr noe (maksimer, Tor 28.12.2026).
    /// Punktet og størrelsen er i flisas egne mål.
    func trykk(_ t: FlisType, _ p: CGPoint, _ str: CGSize) {
        si(["type": "trykk", "id": t.rawValue, "x": Double(p.x), "y": Double(p.y), "b": Double(str.width), "h": Double(str.height)])
    }
    /// Hold på en ekte flis. React Native starter redigering, som på den vanlige veggen.
    func hold(_ t: FlisType) { si(["type": "hold", "id": t.rawValue]) }
    func taBort(_ t: FlisType) { si(["type": "taBort", "id": t.rawValue]) }

    /// Et nytt ark kommer ikke fram før det forrige er helt lukket. Venter høyst to sekunder.
    private func ingenArk() async {
        for _ in 0..<20 {
            let rot = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first?.rootViewController
            if rot?.presentedViewController == nil { return }
            try? await Task.sleep(for: .milliseconds(100))
        }
    }

    /// Åpnes oppå arket React Native viser. Et SwiftUI-ark fra veggen kommer ikke fram mens et annet ark er oppe.
    private func velgDato(_ d: Dato_) {
        var topp = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first?.rootViewController
        while let neste = topp?.presentedViewController, !neste.isBeingDismissed { topp = neste }
        guard let topp else { si(["type": "svar", "nr": d.id, "feil": "Fikk ikke åpnet datoen"]); return }
        let ark = UIHostingController(rootView: DatoArk(valg: d, lukk: { [weak topp] in topp?.dismiss(animated: true) }))
        ark.modalPresentationStyle = .pageSheet
        ark.sheetPresentationController?.detents = [.medium(), .large()]
        topp.present(ark, animated: true)
    }

    // MARK: Fra React Native

    /// Ny kode starter: den gamle siden får ikke mer
    func nyKode() { klar = false; runde = 0; rammer = []; foran = []; fang = false; flisvalg = nil; størrelse = nil; visProfil = nil; egenTopp = false; sistMeldt = nil }

    func ta(_ json: String) {
        guard let o = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any], let hva = o["type"] as? String else { return }
        let nr = o["nr"] as? Int ?? 0
        switch hva {
        case "start":
            klar = true
            var t = tilstand()
            sistMeldt = try? JSONSerialization.data(withJSONObject: t, options: .sortedKeys)
            t["rader"] = rader
            t["husk"] = lager.dictionary(forKey: "hjem.rn.husk") ?? [:]
            si(t)
        case "rammer":
            guard let r = o["rammer"], let d = try? JSONSerialization.data(withJSONObject: r), let ny = try? JSONDecoder().decode([Kanskje<Ramme>].self, from: d) else { return }
            let v = Vegg.shared
            // Elisabeth får aldri Tors fliser, og penger bare når han er nær – uansett hva koden ber om
            let lov = ny.compactMap(\.v).filter { r in
                [r.x, r.y, r.b, r.h].allSatisfy { $0.isFinite && abs($0) < 9999 } && r.b > 1 && r.h > 1
                    && (v.profil == "Tor" || !r.flis.type.kunTor) && (!r.flis.type.kunNær || v.oppsett == .nær)
            }
            if lov != rammer { rammer = lov }
            let f = (o["foran"] as? [[String: Double]] ?? []).map { CGRect(x: $0["x"] ?? 0, y: $0["y"] ?? 0, width: $0["b"] ?? 0, height: $0["h"] ?? 0) }
            if f != foran { foran = f }
            if let nr = o["runde"] as? Int, nr != runde { runde = nr }
        case "fang": fang = o["paa"] as? Bool ?? false
        case "lagre":
            guard let id = o["id"] as? String, id.hasPrefix(Self.egne), id.count < 120, let v = o["v"] else { return }
            // «grunn»: det React Native så da endringen ble gjort. Kom det noe fra den andre skjermen imens, beholdes begge.
            if id.hasPrefix(Self.innhold), let m = v as? [String: Any], let g = o["grunn"] as? [String: Any], let her = rader[id] as? [String: Any], !likt(g, her) {
                rader[id] = Self.flett(g, m, her)
                si(["type": "rad", "id": id, "v": rader[id] ?? v])
            } else {
                rader[id] = v
            }
            merk(id)
        case "slett":
            guard let id = o["id"] as? String, id.hasPrefix(Self.egne), id.count < 120 else { return }
            rader[id] = nil
            merk(id)
        case "husk":
            guard let n = o["navn"] as? String else { return }
            var h = lager.dictionary(forKey: "hjem.rn.husk") ?? [:]
            h[n] = o["verdi"] as? String
            lager.set(h, forKey: "hjem.rn.husk")
        case "les":
            // Bare det som ikke er e-post eller penger. Parenteser i «select» kan hente rader fra andre tabeller.
            let valg = (o["valg"] as? [String: String] ?? [:]).map { URLQueryItem(name: $0.key, value: $0.value) }
            guard let tabell = o["tabell"] as? String, Self.lesbare.contains(tabell),
                  !valg.contains(where: { $0.name == "select" && ($0.value ?? "").contains("\u{28}") }) else {
                si(["type": "svar", "nr": nr, "feil": "Ikke tillatt"])
                return
            }
            Task {
                do {
                    let d = try await API.shared.rest("GET", tabell, query: valg)
                    si(["type": "svar", "nr": nr, "svar": try JSONSerialization.jsonObject(with: d)])
                } catch {
                    si(["type": "svar", "nr": nr, "feil": hjemFeiltekst(error)])
                    if !erAvbrutt(error), !(error is URLError) { Feillogg.logg("vegg.rn.les", "\(tabell): \(error)") }
                }
            }
        case "dato":
            velgDato(Dato_(id: nr, dato: (o["verdi"] as? Double).map { Date(timeIntervalSince1970: $0 / 1000) } ?? .now))
        case "innstillinger":
            guard let f = o["flis"], let d = try? JSONSerialization.data(withJSONObject: f), let flis = try? JSONDecoder().decode(VeggFlis.self, from: d), flis.type.harInnstillinger,
                  Vegg.shared.profil == "Tor" || !flis.type.kunTor, !flis.type.kunNær || Vegg.shared.oppsett == .nær else { return }
            flisvalg = flis
        case "velgStorrelse":
            guard let t = (o["flis"] as? String).flatMap(FlisType.init(rawValue:)), t != .profil,
                  Vegg.shared.profil == "Tor" || !t.kunTor, !t.kunNær || Vegg.shared.oppsett == .nær else { return }
            Task { await ingenArk(); størrelse = t }
        case "rediger": Vegg.shared.rediger = o["paa"] as? Bool ?? false
        case "lyd": AudioServicesPlaySystemSound(Self.lyder[o["navn"] as? String ?? ""] ?? 1005)
        case "les_opp":
            guard let tekst = o["tekst"] as? String, !tekst.isEmpty, tekst.count <= 500 else { return }
            let u = AVSpeechUtterance(string: tekst)
            u.voice = AVSpeechSynthesisVoice(language: "nb-NO")
            stemme.usesApplicationAudioSession = false   // ellers stopper musikken
            stemme.stopSpeaking(at: .immediate)
            stemme.speak(u)
        case "lysstyrke":
            // Bare skjermen på veggen, aldri telefonen. Aldri helt svart.
            guard let v = o["v"] as? Double, v.isFinite, Store.shared.erFastVegg, UIDevice.current.userInterfaceIdiom == .pad else { return }
            UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first?.screen.brightness = min(1, max(0.05, v))
        case "aapneApp":
            // Bare forsiden i Tors egne apper, aldri en hel adresse
            guard let app = o["app"] as? String, Self.apper.contains(app), let url = URL(string: app + "://") else { return }
            UIApplication.shared.open(url) { [weak self] ok in self?.si(["type": "svar", "nr": nr, "svar": ok]) }
        case "leggPaaListe":
            guard let tekst = (o["tekst"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !tekst.isEmpty, tekst.count <= 200,
                  let liste = o["liste"] as? String, ["handle", "huske"].contains(liste) else { return }
            let frist = (o["frist"] as? String).flatMap { Dato.fraDag($0) == nil ? nil : $0 }
            Task { await Store.shared.leggTil(tekst, liste: liste, frist: frist); si(["type": "svar", "nr": nr, "svar": true]) }
        case "hjem":
            // Edge-funksjonen «hjem» har sin egen faste liste for Home Assistant (ingen låser, porter eller brytere)
            guard let hva = o["handling"] as? String, ["ha-status", "ha-tjeneste"].contains(hva) else {
                si(["type": "svar", "nr": nr, "feil": "Ikke tillatt"])
                return
            }
            guard let data = hva == "ha-status" ? [:] : Self.trygtHuskall(o["data"] as? [String: Any] ?? [:]) else {
                si(["type": "svar", "nr": nr, "feil": "Ikke tillatt"])
                return
            }
            Task {
                do {
                    let d = try await API.shared.funksjon(hva, data)
                    var svar = try JSONSerialization.jsonObject(with: d) as? [String: Any] ?? [:]
                    svar["r"] = nil   // hele svaret fra Home Assistant kan ha andre enheter i seg
                    if let alle = svar["entiteter"] as? [[String: Any]] { svar["entiteter"] = alle.filter(Self.synligForKoden) }
                    si(["type": "svar", "nr": nr, "svar": svar])
                } catch {
                    si(["type": "svar", "nr": nr, "feil": hjemFeiltekst(error)])
                    if !erAvbrutt(error), !(error is URLError) { Feillogg.logg("vegg.rn.hjem", "\(hva): \(error)") }
                }
            }
        case "topp": egenTopp = o["egen"] as? Bool ?? false
        case "profil": if let p = profil(o) { Vegg.shared.profil = p }
        case "aapneProfil": if let p = profil(o) { visProfil = Profilvalg(id: p) }
        case "velgVegg": if let id = o["id"] as? String { VeggSynk.shared.bytt(til: id) }   // bare på iPhone; iPaden har sin egen
        case "aapneVegger": if !Vegger.erPad { visVegger = true }
        case "aapneInnstillinger": visInnstillinger = true
        case "besok": if let på = o["paa"] as? Bool, på != Naerhet.shared.besøk { Naerhet.shared.besøk = på }
        case "laas": Naerhet.shared.lås()
        // Bare fingeren åpner herfra. Koden over nett kan aldri åpne Tors e-post og penger selv.
        case "laasOpp": if Vegg.shared.profil == "Tor" { Naerhet.shared.medFinger() }
        case "oppsett":
            // Som bryteren i Rediger: velger hvilket oppsett som redigeres. Innholdet er fortsatt låst til han er nær.
            guard Vegg.shared.rediger, Vegg.shared.profil == "Tor" else { return }
            Vegg.shared.oppsett = o["v"] as? String == "naer" ? .nær : .borte
        case "feil":
            // Menyen skal alltid finnes, også når koden har feilet. React Native slutter å tegne sin, så det ikke blir to.
            if egenTopp { egenTopp = false; si(["type": "topp", "egen": false]) }
            Feillogg.logg("vegg.rn.kode", String((o["tekst"] as? String ?? "").prefix(1500)))
        case "proevIgjen": Task { await send() }
        default: break
        }
    }

    private func profil(_ o: [String: Any]) -> String? { (o["id"] as? String).flatMap { Vegg.profiler.contains($0) ? $0 : nil } }

    private struct Kanskje<T: Decodable>: Decodable {
        var v: T?
        init(from d: Decoder) throws { v = try? T(from: d) }
    }

    // MARK: Radene

    private func lagreLokalt() {
        if let d = try? JSONSerialization.data(withJSONObject: rader) { lager.set(d, forKey: "hjem.rn.rader") }
        lager.set(Array(usendt), forKey: "hjem.rn.usendt")
        if let d = try? JSONSerialization.data(withJSONObject: grunnlag) { lager.set(d, forKey: "hjem.rn.grunnlag") }
    }

    private func merk(_ id: String) {
        endringer += 1
        usendt.insert(id)
        lagreLokalt()
        Task { await send() }
    }

    func send() async {
        guard !sender, API.shared.isLoggedIn else { return }
        sender = true
        defer { sender = false }
        while let id = usendt.first {
            let v = rader[id]
            do {
                if let v = v as? [String: Any], id.hasPrefix(Self.innhold) {
                    try await sendInnhold(id, v)
                    si(["type": "lagret"])
                    continue
                }
                if let v {
                    let tid = Dato.iso()
                    egneTider = egneTider.suffix(30) + [tid]
                    let body = try JSONSerialization.data(withJSONObject: ["id": id, "data": ["v": v], "updated_at": tid])
                    try await API.shared.rest("POST", "hjem_innstillinger", query: [URLQueryItem(name: "on_conflict", value: "id")],
                                              body: body, prefer: "resolution=merge-duplicates,return=minimal")
                } else {
                    try await API.shared.rest("DELETE", "hjem_innstillinger", query: [URLQueryItem(name: "id", value: "eq." + id)], prefer: "return=minimal")
                }
                // Endret igjen mens den ble sendt: da sendes den en gang til
                endringer += 1
                if likt(v, rader[id]) { usendt.remove(id); lagreLokalt() }
                si(["type": "lagret"])
            } catch {
                si(["type": "ikkeLagret", "tekst": hjemFeiltekst(error), "kode": hjemFeilkode(error)])
                if !erAvbrutt(error), !(error is URLError) { Feillogg.logg("vegg.rn.lagring", "\(id): \(error)") }
                return
            }
        }
    }

    /// Innholdet i en ny flis: leser det som ligger på serveren, slår sammen, og skriver bare hvis ingen har skrevet imens.
    /// Uten dette vant den siste skjermen hele lista når den andre hadde vært uten nett (Tor 28.12.2026).
    private func sendInnhold(_ id: String, _ mitt: [String: Any]) async throws {
        for _ in 0..<5 {
            let d = try await API.shared.rest("GET", "hjem_innstillinger", query: [URLQueryItem(name: "select", value: "data,updated_at"), URLQueryItem(name: "id", value: "eq." + id)])
            let rad = (try JSONSerialization.jsonObject(with: d) as? [[String: Any]])?.first
            let deres = (rad?["data"] as? [String: Any])?["v"] as? [String: Any]
            let ut = deres.map { Self.flett(grunnlag[id] as? [String: Any], mitt, $0) } ?? mitt
            let tid = Dato.iso()
            egneTider = egneTider.suffix(30) + [tid]
            let felt: [String: Any] = ["data": ["v": ut], "updated_at": tid]
            let svar: Data
            if let rad, let lest = rad["updated_at"] as? String {
                // «+» i en adresse leses som mellomrom, så tidssonen skrives som Z
                svar = try await API.shared.rest("PATCH", "hjem_innstillinger", query: [
                    URLQueryItem(name: "id", value: "eq." + id), URLQueryItem(name: "updated_at", value: "eq." + lest.replacingOccurrences(of: "+00:00", with: "Z")),
                    URLQueryItem(name: "select", value: "id")], body: try JSONSerialization.data(withJSONObject: felt), prefer: "return=representation")
            } else {
                svar = try await API.shared.rest("POST", "hjem_innstillinger", query: [URLQueryItem(name: "on_conflict", value: "id"), URLQueryItem(name: "select", value: "id")],
                                                 body: try JSONSerialization.data(withJSONObject: felt.merging(["id": id]) { a, _ in a }),
                                                 prefer: "resolution=ignore-duplicates,return=representation")
            }
            // Tomt svar: noen skrev imellom. Les på nytt og slå sammen igjen.
            guard (try JSONSerialization.jsonObject(with: svar) as? [Any])?.isEmpty == false else { continue }
            endringer += 1
            grunnlag[id] = ut
            if likt(mitt, rader[id]) {
                usendt.remove(id)
                rader[id] = ut
            } else if let nå = rader[id] as? [String: Any] {
                rader[id] = Self.flett(mitt, nå, ut)   // endret igjen imens: sendes en gang til
            }
            lagreLokalt()
            if let nå = rader[id], !likt(nå, mitt) { si(["type": "rad", "id": id, "v": nå]) }
            return
        }
        throw APIError.http(409, "Endret på en annen skjerm samtidig")
    }

    /// Slår sammen to utgaver av det samme innholdet. `b` er det begge startet med, `m` er endret her, `t` på den andre skjermen.
    /// Punktene i en liste slås sammen hver for seg. Er det samme feltet endret begge steder, vinner det som er endret her.
    /// Slettet ett sted og endret det andre: punktet blir stående.
    static func flett(_ b: [String: Any]?, _ m: [String: Any], _ t: [String: Any]) -> [String: Any] {
        func ulikt(_ x: Any?, _ y: Any?) -> Bool {
            let x = x is NSNull ? nil : x, y = y is NSNull ? nil : y
            guard let x, let y else { return x != nil || y != nil }
            return !(x as AnyObject).isEqual(y)
        }
        var ut = t
        for k in Set(m.keys).union(b?.keys.map { $0 } ?? []) where k != "rader" {
            if b == nil || ulikt(m[k], b?[k]) { ut[k] = m[k] }
        }
        func punkter(_ o: [String: Any]?) -> [[String: Any]] { o?["rader"] as? [[String: Any]] ?? [] }
        func id(_ p: [String: Any]) -> String { p["id"] as? String ?? "" }
        guard m["rader"] != nil || t["rader"] != nil else { return ut }
        let mine = punkter(m), deres = punkter(t)
        let før = Dictionary(punkter(b).map { (id($0), $0) }, uniquingKeysWith: { a, _ in a })
        let her = Dictionary(mine.map { (id($0), $0) }, uniquingKeysWith: { a, _ in a })
        let der = Set(deres.map(id))
        var rader: [[String: Any]] = []
        for p in deres {
            if let mitt = her[id(p)] { rader.append(flett(før[id(p)], mitt, p)) }
            else if før[id(p)] == nil || ulikt(p, før[id(p)]) { rader.append(p) }   // nytt der, eller slettet her og endret der
        }
        // Det som bare finnes her: nytt, eller slettet der og endret her. Settes etter det punktet det sto etter.
        for (i, p) in mine.enumerated() where !der.contains(id(p)) && (før[id(p)] == nil || ulikt(p, før[id(p)])) {
            let foran = mine[..<i].reversed().compactMap { q in rader.firstIndex { id($0) == id(q) } }.first
            rader.insert(p, at: foran.map { $0 + 1 } ?? (i == 0 ? 0 : rader.count))
        }
        ut["rader"] = rader
        return ut
    }

    private func likt(_ a: Any?, _ b: Any?) -> Bool {
        switch (a, b) {
        case (nil, nil): true
        case let (a?, b?): (a as AnyObject).isEqual(b)
        default: false
        }
    }

    /// En rad fra serveren
    func ta(_ id: String, _ raw: Data, tid: String? = nil) {
        if let d = tid.flatMap(Dato.tidspunkt), egneTider.contains(where: { Dato.tidspunkt($0) == d }) { return }
        guard id.hasPrefix(Self.egne), !usendt.contains(id), let o = try? JSONSerialization.jsonObject(with: raw) as? [String: Any], let v = o["v"],
              !likt(v, rader[id]) else { return }
        if id.hasPrefix(Self.innhold) { grunnlag[id] = v }
        rader[id] = v
        lagreLokalt()
        si(["type": "rad", "id": id, "v": v])
    }

    func har(_ id: String) -> Bool { rader[id] != nil }

    // MARK: Flere vegger

    private static let oppsettene = Vegg.profiler.flatMap { p in (p == "Tor" ? ["borte", "naer"] : ["borte"]).map { (p, $0) } }

    /// Oppsettene på en vegg, uten vegg-id i nøkkelen: «Tor.borte» → flisene
    func oppsett(_ vegg: String?) -> [String: Any] {
        var ut: [String: Any] = [:]
        for (p, o) in Self.oppsettene { ut[p + "." + o] = rader[VeggNokkel.rnRad(vegg, p, o)] }
        return ut
    }
    func tomt() -> [String: Any] { Dictionary(uniqueKeysWithValues: Self.oppsettene.map { ($0.0 + "." + $0.1, [Any]()) }) }

    /// Oppsettene legges på veggen. Et som mangler, tas bort, så standarden gjelder.
    func legg(_ nye: [String: Any], på vegg: String?) {
        for (p, o) in Self.oppsettene {
            let id = VeggNokkel.rnRad(vegg, p, o), v = nye[p + "." + o]
            guard !likt(v, rader[id]) else { continue }
            rader[id] = v
            si(v.map { ["type": "rad", "id": id, "v": $0] } ?? ["type": "borte", "id": id])
            merk(id)
        }
    }

    func kopier(fra: String?, til: String, bareNye: Bool) {
        var nye = oppsett(fra)
        if bareNye { nye.merge(oppsett(til)) { _, alt in alt } }
        legg(nye, på: til)
    }

    /// Flisene på en React Native-vegg, til miniatyrene
    func ruter(_ id: String) -> [Vegger.Rute]? {
        let farger = ["nedtelling": "#5E3AA8", "liste": "#1F7A4D", "notat": "#8A6A00", "timer": "#A8432A", "gjestenett": "#3A3A3C"]
        return (rader[id] as? [[String: Any]])?.compactMap { f in
            guard let x = f["x"] as? Double, let y = f["y"] as? Double, let b = f["b"] as? Double, let h = f["h"] as? Double, let type = f["type"] as? String else { return nil }
            let egen = (f["id"] as? String).flatMap { rader[Self.innhold + $0] as? [String: Any] }?["farge"] as? String
            let farge = FlisType(rawValue: type)?.miniFarge ?? Color(hex: egen ?? farger[type] ?? "#3A3A3C")
            return .init(x: x, y: y, b: b, h: h, farge: farge)
        }
    }

    /// Slettet på en annen skjerm eller av chatten
    func slettet(_ id: String) {
        if id == "hjem.prove.rn" { RNKode.shared.tilInnebygd(); return }
        guard id.hasPrefix(Self.egne), !usendt.contains(id), rader[id] != nil else { return }
        rader[id] = nil
        grunnlag[id] = nil
        lagreLokalt()
        si(["type": "borte", "id": id])
    }

    /// Alle radene er hentet: det som er slettet på en annen skjerm, blir borte her også
    func hentet(_ finnes: Set<String>) {
        lest = true
        if !finnes.contains("hjem.prove.rn") { RNKode.shared.tilInnebygd() }
        for id in rader.keys where !finnes.contains(id) && !usendt.contains(id) {
            rader[id] = nil
            grunnlag[id] = nil
            si(["type": "borte", "id": id])
        }
        lagreLokalt()
        Task { await send() }
    }
}

/// React Native over de ekte flisene. Trykk på en ekte flis går rett til den.
struct ReactFlate: UIViewControllerRepresentable {
    @ObservedObject private var bro = RNBro.shared
    @Environment(\.veggSkala) private var skala

    func makeUIViewController(context: Context) -> RNVert {
        var side = UIView()
        do {
            side = try ReactNativeHostManager.shared.loadView(moduleName: "main", initialProps: nil, launchOptions: nil)
        } catch {
            Feillogg.logg("vegg.rn.visning", "\(error)")
        }
        return RNVert(side: side, runde: bro.runde)
    }

    func updateUIViewController(_ v: RNVert, context: Context) { v.vis(bro.rammer, foran: bro.foran, fang: bro.fang, skala: skala, runde: bro.runde) }
}

/// Det som får en ekte flis til å bevege seg, uten at innholdet lages på nytt
@MainActor
private final class RNBevegelse: ObservableObject {
    @Published var runde = 0
    @Published var vugg = 0.0
}

/// Åpningen og vuggingen fra den vanlige veggen rundt en ekte flis i React Native-veggen
private struct RNFlisHylse: View {
    let plass: Int
    let midt: CGSize
    @ObservedObject var bevegelse: RNBevegelse
    let innhold: AnyView
    @AppStorage(Apning.nøkkel) private var åpning = Apning.vend.rawValue
    @Environment(\.accessibilityReduceMotion) private var roligere

    var body: some View {
        innhold
            .modifier(ApneFlis(stil: Apning(rawValue: åpning) ?? .vend, runde: bevegelse.runde, plass: plass, midt: midt))
            .modifier(Vugging(på: bevegelse.vugg > 0 && !roligere, grader: bevegelse.vugg))
    }
}

final class RNVert: UIViewController {
    private final class Flate: UIView {
        weak var vert: RNVert?
        override func hitTest(_ p: CGPoint, with event: UIEvent?) -> UIView? {
            guard let vert, bounds.contains(p) else { return nil }
            // Øverste flis først: en maksimert flis dekker de andre
            if !vert.fang, !vert.foran.contains(where: { $0.contains(p) }),
               let f = subviews.reversed().first(where: { $0 !== vert.side && !$0.isHidden && $0.frame.contains(p) }) {
                return f.hitTest(convert(p, to: f), with: event)
            }
            return vert.side.hitTest(convert(p, to: vert.side), with: event)
        }
    }

    fileprivate let side: UIView
    fileprivate var fang = false
    fileprivate var foran: [CGRect] = []
    fileprivate var fliser: [String: UIHostingController<AnyView>] = [:]
    private var sist: [String: VeggFlis] = [:]
    private var sisteFarger: [String: [String]] = [:]
    private var bevegelser: [String: RNBevegelse] = [:]
    private var sisteRunde: Int
    private var sisteSkala: CGFloat = 0

    /// `runde`: det som alt er spilt, så åpningen ikke går når telefonen brettes ut
    init(side: UIView, runde: Int) {
        self.side = side
        sisteRunde = runde
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError("brukes ikke") }

    override func loadView() {
        let f = Flate()
        f.vert = self
        f.backgroundColor = .clear
        side.backgroundColor = .clear
        side.isOpaque = false
        side.frame = f.bounds
        side.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        f.addSubview(side)
        view = f
    }

    func vis(_ rammer: [RNBro.Ramme], foran: [CGRect], fang: Bool, skala: CGFloat, runde: Int) {
        loadViewIfNeeded()
        self.fang = fang
        self.foran = foran
        let nå = Set(rammer.map { $0.flis.type.rawValue })
        // Én flis dekker hele veggen: de andre skjules, så de står ferdige når den minimeres. Ellers rives de.
        let maksimert = view.bounds.width > 1 && rammer.contains { $0.b * $0.h > 0.85 * view.bounds.width * view.bounds.height }
        for (n, v) in fliser where !nå.contains(n) {
            if maksimert { v.view.isHidden = true; continue }
            v.willMove(toParent: nil); v.view.removeFromSuperview(); v.removeFromParent()
            fliser[n] = nil; sist[n] = nil; sisteFarger[n] = nil; bevegelser[n] = nil
        }
        for r in rammer {
            let n = r.flis.type.rawValue
            let v = fliser[n] ?? {
                let ny = UIHostingController(rootView: AnyView(EmptyView()))
                ny.view.backgroundColor = .clear
                ny.safeAreaRegions = []
                addChild(ny)
                view.insertSubview(ny.view, belowSubview: side)
                ny.didMove(toParent: self)
                fliser[n] = ny
                return ny
            }()
            let bevegelse = bevegelser[n] ?? RNBevegelse()
            bevegelser[n] = bevegelse
            if bevegelse.vugg != r.vugg ?? 0 { bevegelse.vugg = min(3, max(0, r.vugg ?? 0)) }
            v.view.alpha = min(1, max(0, r.alfa ?? 1))
            if sist[n] != r.flis || sisteFarger[n] != r.farger || sisteSkala != skala {
                sist[n] = r.flis
                sisteFarger[n] = r.farger
                let type = r.flis.type
                let innhold = AnyView(VeggInnholdAlene(flis: r.flis)
                    .environment(\.flisFarger, r.farger?.map { Color(hex: $0) })
                    // Knapper, lister og rulling i flisa går foran. Mens React Native fanger trykkene, kommer ingen hit.
                    .contentShape(.rect)
                    .gesture(SpatialTapGesture().onEnded { [weak self] t in
                        RNBro.shared.trykk(type, t.location, self?.fliser[n]?.view.bounds.size ?? .zero)
                    })
                    .onLongPressGesture(minimumDuration: 0.6) { RNBro.shared.hold(type) }
                    .environmentObject(Store.shared).environmentObject(MacData.shared)
                    .environment(\.veggSkala, skala)
                    .dynamicTypeSize(.xxLarge ... .accessibility3))
                let midt = CGSize(width: view.bounds.midX - r.x - r.b / 2, height: view.bounds.midY - r.y - r.h / 2)
                v.rootView = AnyView(RNFlisHylse(plass: r.flis.y * 3 + r.flis.x, midt: midt, bevegelse: bevegelse, innhold: innhold))
            }
            let ramme = CGRect(x: r.x, y: r.y, width: r.b, height: r.h)
            let varSkjult = v.view.isHidden
            if varSkjult { v.view.isHidden = false }
            guard v.view.frame != ramme else { continue }
            // Maksimering og minimering glir. Under draing (fang) følger flisa fingeren, og en ny flis settes rett på plass.
            if fang || varSkjult || v.view.frame.isEmpty || UIAccessibility.isReduceMotionEnabled {
                v.view.frame = ramme
            } else {
                view.insertSubview(v.view, belowSubview: side)   // foran de andre mens den vokser og krymper
                UIView.animate(springDuration: 0.45, bounce: 0.15, options: [.allowUserInteraction, .beginFromCurrentState]) {
                    v.view.frame = ramme
                    v.view.layoutIfNeeded()
                }
            }
        }
        sisteSkala = skala
        // Etter at de nye flisene har fått plass og innhold, så de også er med i åpningen
        if runde != sisteRunde {
            sisteRunde = runde
            guard runde > 0 else { return }
            for (n, v) in fliser {
                v.view.layoutIfNeeded()
                bevegelser[n]?.runde += 1
            }
        }
    }
}
