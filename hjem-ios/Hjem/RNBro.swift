import AVFoundation
import Combine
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
    /// Aldri herfra, uansett hva koden ber om. Bilen har sin egen vei (`Bilnøkkel`).
    private static let husAldri: Set<String> = ["lock", "cover", "alarm_control_panel", "homeassistant", "hassio", "shell_command", "python_script", "button", "persistent_notification", "notify", "rest_command"]

    /// Første sjekk av det som skal til Home Assistant: et navngitt slag, bare navngitte enheter av det samme slaget, og enkle
    /// verdier. Hele lista over tjenester, felt og grenser ligger i Edge-funksjonen «hjem» (hus.ts), så noe nytt der ikke
    /// trenger et nytt bygg av appen. Alt annet (area_id, «all», lister med noe annet i) stopper hele kallet her.
    static func trygtHuskall(_ o: [String: Any]) -> [String: Any]? {
        guard let domene = o["domene"] as? String, let tjeneste = o["tjeneste"] as? String, domene.wholeMatch(of: #/[a-z_]{2,30}/#) != nil, tjeneste.wholeMatch(of: #/[a-z_]{2,40}/#) != nil,
              // Automatikk kan bare slås av og på, aldri settes i gang
              !husAldri.contains(domene), domene != "automation" || ["turn_on", "turn_off"].contains(tjeneste), let data = o["data"] as? [String: Any] else { return nil }
        let ider = data["entity_id"] as? [String] ?? (data["entity_id"] as? String).map { [$0] } ?? []
        guard !ider.isEmpty, ider.count <= 50, ider.allSatisfy({ $0.wholeMatch(of: #/[a-z_]+\.[a-z0-9_]+/#) != nil && $0.hasPrefix(domene + ".") && !sperret($0, "") }) else { return nil }
        guard !data.keys.contains(where: { ["area_id", "device_id", "floor_id", "label_id", "target"].contains($0) }) else { return nil }
        var trygt = data
        trygt["entity_id"] = ider
        guard JSONSerialization.isValidJSONObject(trygt), let d = try? JSONSerialization.data(withJSONObject: trygt), d.count < 4000 else { return nil }
        return ["domene": domene, "tjeneste": tjeneste, "data": trygt]
    }

    private let stemme = AVSpeechSynthesizer()

    /// Ekte flis som React Native har satt av plass til
    struct Ramme: Decodable, Equatable {
        /// Flisa på veggen. To av samme slag har hver sin. nil: som typen.
        var id: String?
        var flis: VeggFlis; var x: Double, y: Double, b: Double, h: Double
        /// Maksimert
        var stor: Bool?
        /// Størrelse (1 = vanlig) og vridning i grader
        var skala: Double?, vri: Double?
        /// Hvordan endringen skal gå: varighet og ventetid i ms, og sprett (0–1)
        struct Anim: Decodable, Equatable { var ms: Double?; var sprett: Double?; var vent: Double? }
        var anim: Anim?
        /// Hvordan flisa kommer og går: «ton», «skaler», «gli»
        var inn: String?, ut: String?
        var nøkkel: String { id ?? flis.type.rawValue }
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
    enum Side: Identifiable {
        case tilganger, spillelister, hendelse(String), nyHendelse(Date, String), rediger(String), dupliser(String), del(String), slett(String)
        case nyVare, nyttAHuske, sparing, elisabeth, kamera
        var id: String {
            switch self {
            case .rediger(let i): "r" + i
            case .dupliser(let i): "k" + i
            case .del(let i): "d" + i
            case .slett(let i): "s" + i
            case .nyVare: "nyVare"
            case .nyttAHuske: "nyttAHuske"
            case .sparing: "sparing"
            case .elisabeth: "elisabeth"
            case .kamera: "kamera"
            case .tilganger: "tilganger"
            case .spillelister: "spillelister"
            case .hendelse(let i): "h" + i
            case .nyHendelse(let d, _): "n\(d.timeIntervalSince1970)"
            }
        }
    }
    @Published var visSide: Side?
    struct Profilvalg: Identifiable { let id: String }

    /// Flisene på oppsettet som vises, også dem som ikke tegnes akkurat nå (en annen er maksimert)
    @Published private(set) var typer: Set<FlisType> = []
    /// Oppsettet React Native viser: «borte», «naer» eller et eget navn
    private(set) var oppsettNavn: String?
    /// Bakgrunnen på hele veggen, bak flisene
    struct Bakgrunn: Equatable { var farger: [String] = []; var bilde: String?; var lag = false; var modus: String? }
    @Published private(set) var bakgrunn = Bakgrunn()
    /// Bevegelser over de ekte flisene som React Native har bedt om. Tom: ingenting lytter.
    @Published private(set) var bevegelser: Set<String> = []

    /// Siste tilstand som ble sendt, så React Native bare får det som er nytt
    private var sistMeldt: Data?
    private var rader: [String: Any] = [:]
    /// Endret her, ikke sendt ennå. Overlever at appen lukkes.
    private var usendt: Set<String>
    /// Det serveren sist hadde, for innholdet i de nye flisene: med det kan endringer fra to skjermer slås sammen
    private var grunnlag: [String: Any] = [:]
    static let innhold = egne + "innhold."
    /// Innholdet i flisene og det de lagrer selv: her slås endringer fra to skjermer sammen
    static func flettes(_ id: String) -> Bool { id.hasPrefix(VeggNokkel.rn) || id.hasPrefix(innhold) || id.hasPrefix(egne + "lager.") }
    /// Fritt lager for valg koden over nett finner på selv, felles for skjermene. Trenger aldri nytt bygg.
    static let valg = "hjem.rn.valg."
    static func egen(_ id: String) -> Bool { (id.hasPrefix(egne) || id.hasPrefix(valg)) && id.count < 160 }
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
        else { grunnlag = rader.filter { Self.flettes($0.key) && !usendt.contains($0.key) } }
    }

    // MARK: Til React Native

    /// Et trykk på et varsel eller en lenke som startet appen: sendes når React Native er klar
    private var venter: [[String: Any]] = []
    /// Samleplakaten etter knappetrykk tegnes i React Native (Tor 30.12.2026). Bare når koden har sagt at den gjør det,
    /// skjules den grønne helskjermen; ellers står den som før. Aldri begge.
    @Published var egenPlakat = false

    /// Nye trykk på de fysiske knappene, sendt til plakaten. Den kjenner igjen dem den alt har.
    func sendTrykk() async {
        guard egenPlakat else { return }
        let fra = ISO8601DateFormatter().string(from: Date().addingTimeInterval(-90))
        do {
            let d = try await API.shared.rest("GET", "chore_log", query: [URLQueryItem(name: "select", value: "id,label,feires"), URLQueryItem(name: "feires", value: "gt.0"),
                                                                          URLQueryItem(name: "at", value: "gte." + fra), URLQueryItem(name: "order", value: "at.asc"), URLQueryItem(name: "limit", value: "30")])
            si(["type": "hendelse", "hva": "trykk", "rader": try JSONSerialization.jsonObject(with: d)])
        } catch { if !erAvbrutt(error), !(error is URLError) { Feillogg.logg("vegg.rn.plakat", hjemFeilkode(error)) } }
    }

    func siNår(_ o: [String: Any]) { if klar { si(o) } else { venter = venter.suffix(4) + [o] } }

    func si(_ o: [String: Any]) {
        guard klar, let d = try? JSONSerialization.data(withJSONObject: o) else { return }
        BrownfieldMessaging.sendMessage(["json": String(decoding: d, as: UTF8.self)])
    }

    private func tilstand() -> [String: Any] {
        let v = Vegg.shared
        let start = (try? JSONEncoder().encode(v.fliser.filter { $0.type != .profil })).flatMap { try? JSONSerialization.jsonObject(with: $0) } ?? []
        let typer = FlisType.allCases.filter { $0 != .profil }.map { t in
            let f = VeggFlis(type: t, x: 0, y: 0, b: 1, h: 1)
            // stiler: kan bytte mellom livlig og tradisjonell. livlig: slik den er til noe er valgt.
            return ["type": t.rawValue, "navn": t.navn, "tittel": t.harTittel, "kunTor": t.kunTor, "kunNaer": t.kunNær, "innstillinger": t.harInnstillinger, "stiler": f.harStiler, "livlig": !f.tradisjonell] as [String: Any]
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
                "vegger": Vegger.shared.sortert.map { i -> [String: Any] in
                    // Målet på skjermen (punkter) og hva den viser, så fliser kan lages og sendes dit fra telefonen
                    let mål = Vegger.shared.mål(i)
                    return ["id": i, "navn": Vegger.shared.alle[i]?.navn ?? "", "vist": i == Vegger.shared.vist, "b": mål.width, "h": mål.height, "viser": Vegger.shared.viser(i)]
                },
                "apning": UserDefaults.standard.string(forKey: Apning.nøkkel) ?? Apning.vend.rawValue,
                "aktivModus": modus?.navn as Any? ?? NSNull(),
                "innstillinger": RNInnstillinger.json(), "kan": Self.kan, "kall": RNHandlinger.kall, "kilder": RNData.navn,
                "innlogget": Store.shared.innlogget, "frakoblet": Store.shared.frakoblet as Any? ?? NSNull(),
                "laas": ["finger": Naerhet.shared.regel.finger, "husk": Naerhet.shared.regel.husk], "naerhet": Naerhet.shared.nivå, "hvem": Naerhet.shared.hvem as Any? ?? NSNull(), "mork": mørk, "lytter": Lytter.shared.paa, "tale": Tale.shared.paa,
                "kode": RNKode.shared.info,
                "kant": kant, "versjon": Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "", "bro": RNKode.bro]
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
    private var flisvalgId: String?
    func endret(_ f: VeggFlis) {
        flisvalg = f
        guard let d = try? JSONEncoder().encode(f), let o = try? JSONSerialization.jsonObject(with: d) else { return }
        // Valg som er nullstilt, må sendes som null: React Native fletter det inn i det den alt har
        var felt = o as? [String: Any] ?? [:]
        for n in VeggFlis.kjenteFelt where felt[n] == nil { felt[n] = NSNull() }
        si(["type": "flis", "id": flisvalgId ?? f.type.rawValue, "flis": felt])
    }
    func valgt(_ f: VeggFlis) { si(["type": "nyFlis", "flis": ["type": f.type.rawValue, "b": f.b, "h": f.h]]) }
    /// Et trykk i en ekte flis som ikke traff noe annet. React Native avgjør om det betyr noe (maksimer, Tor 28.12.2026).
    /// Punktet og størrelsen er i flisas egne mål.
    func trykk(_ t: String, _ p: CGPoint, _ str: CGSize) {
        si(["type": "trykk", "id": t, "x": Double(p.x), "y": Double(p.y), "b": Double(str.width), "h": Double(str.height)])
    }
    /// Hold på en ekte flis. React Native starter redigering, som på den vanlige veggen.
    func hold(_ t: String) { si(["type": "hold", "id": t]) }
    func taBort(_ t: FlisType) { si(["type": "taBort", "id": flisvalgId ?? t.rawValue]) }

    private var sistRørt = Date.distantPast
    /// Noen rører skjermen, også inne i en ekte flis. Høyst hvert femte sekund.
    func rørt() {
        guard klar, Date().timeIntervalSince(sistRørt) > 5 else { return }
        sistRørt = Date()
        si(["type": "aktivitet", "tid": sistRørt.timeIntervalSince1970 * 1000])
        RNData.shared.rørt()
    }
    /// Tall fra mikrofonen til et lysshow. Går utenom JSON og tilstanden, ca. 30 ganger i sekundet.
    func lyd(_ tall: [Double]) { if klar { BrownfieldMessaging.sendMessage(["lyd": tall]) } }
    func tale(_ tekst: String?, ferdig: Bool) { si(["type": "tale", "tekst": tekst as Any? ?? NSNull(), "ferdig": ferdig]) }
    var mørk: Bool { UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first?.traitCollection.userInterfaceStyle == .dark }

    /// Hvor kamera, klokke og systemets søyle ligger på en vanlig side på telefonen, i punkter
    var kant: [String: Any] = [:] { didSet { if !NSDictionary(dictionary: oldValue).isEqual(to: kant) { meldTilstand() } } }
    /// Hvor mange steg inn siden er. Systemets tilbakesveip virker bare på det første.
    @Published var dybde = 0
    let lukkSide = PassthroughSubject<Void, Never>()

    /// Et nytt ark kommer ikke fram før det forrige er helt lukket. Venter høyst to sekunder.
    func ingenArk() async {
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
    func nyKode() { klar = false; RNRest.lestAnnet = false; runde = 0; rammer = []; foran = []; fang = false; flisvalg = nil; størrelse = nil; visProfil = nil; egenTopp = false; tarGjort = false; sistMeldt = nil
        bakgrunn = Bakgrunn(); bevegelser = []; oppsettNavn = nil
        Lytter.shared.stopp(); Tale.shared.stopp(); RNLyd.shared.stopp(); RNData.shared.ønsk([])
    }

    func ta(_ json: String) {
        guard let o = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any], let hva = o["type"] as? String else { return }
        let nr = o["nr"] as? Int ?? 0
        switch hva {
        case "start":
            klar = true
            var t = tilstand()
            sistMeldt = try? JSONSerialization.data(withJSONObject: t, options: .sortedKeys)
            // Bare det som gjelder: post og penger er aldri med her
            t["rader"] = rader
            RNData.shared.nyStart()
            t["husk"] = lager.dictionary(forKey: "hjem.rn.husk") ?? [:]
            si(t)
            for m in venter { si(m) }
            venter = []
        case "rammer":
            guard let r = o["rammer"], let d = try? JSONSerialization.data(withJSONObject: r), let ny = try? JSONDecoder().decode([Kanskje<Ramme>].self, from: d) else { return }
            let v = Vegg.shared
            // Elisabeth får aldri Tors fliser, og penger bare når han er nær – uansett hva koden ber om
            let lov = ny.compactMap(\.v).filter { r in
                [r.x, r.y, r.b, r.h].allSatisfy { $0.isFinite && abs($0) < 9999 } && r.b > 1 && r.h > 1
                    && r.flis.kanVises
            }
            let navn = (o["oppsett"] as? String).flatMap { $0.count <= 40 ? $0 : nil }
            if navn != oppsettNavn { oppsettNavn = navn }
            oppdaterTyper()
            if lov != rammer { rammer = lov }
            let f = (o["foran"] as? [[String: Double]] ?? []).map { CGRect(x: $0["x"] ?? 0, y: $0["y"] ?? 0, width: $0["b"] ?? 0, height: $0["h"] ?? 0) }
            if f != foran { foran = f }
            if let nr = o["runde"] as? Int, nr != runde { runde = nr }
            if tarGjort { SwiftGjort.shared.start() }   // Gjøreliste er ofte klar først nå
        case "fang": fang = o["paa"] as? Bool ?? false
        case "lagre":
            guard let id = o["id"] as? String, Self.egen(id), var v = o["v"], id != Self.hennesRad || Self.kanGiTilgang else { return svarFeil(nr, "Ikke tillatt") }
            // Plass til valg og innhold, ikke til filer
            guard let d = try? JSONSerialization.data(withJSONObject: ["v": v]), d.count < (id.hasPrefix(Self.valg) ? 60_000 : 250_000) else { return svarFeil(nr, "For stort") }
            if id.hasPrefix(VeggNokkel.rn) { v = medLåsvalg(v, id) }
            if id.hasPrefix(Self.innhold) || id.hasPrefix(Self.egne + "minstd.") { v = medLåstInnhold(v, id) }
            if nr != 0 { si(["type": "svar", "nr": nr, "svar": true]) }
            // «grunn»: det React Native så da endringen ble gjort. Kom det noe fra den andre skjermen imens, beholdes begge.
            if Self.flettes(id), let g = o["grunn"], let her = rader[id], !likt(g, her), let ny = Self.slåSammen(id, g, v, her) {
                rader[id] = ny
                si(["type": "rad", "id": id, "v": rader[id] ?? v])
            } else {
                rader[id] = v
            }
            merk(id)
        case "slett":
            guard let id = o["id"] as? String, Self.egen(id), id != Self.hennesRad || Self.kanGiTilgang else { return svarFeil(nr, "Ikke tillatt") }
            if nr != 0 { si(["type": "svar", "nr": nr, "svar": true]) }
            rader[id] = nil
            merk(id)
        case "husk":
            guard let n = o["navn"] as? String, n.count <= 120, (o["verdi"] as? String ?? "").count < 60_000 else { return }
            var h = lager.dictionary(forKey: "hjem.rn.husk") ?? [:]
            h[n] = o["verdi"] as? String
            lager.set(h, forKey: "hjem.rn.husk")
        case "les":
            // Bare det som ikke er e-post eller penger. Parenteser i «select» kan hente rader fra andre tabeller.
            let valg = (o["valg"] as? [String: String] ?? [:]).map { URLQueryItem(name: $0.key, value: $0.value) }
            guard let tabell = o["tabell"] as? String, kanBrukeTabell(tabell), Self.lesbare.contains(tabell) || RNTillatt.shared.tabeller.contains(tabell),
                  !valg.contains(where: { $0.name == "select" && ($0.value ?? "").contains("\u{28}") }) else {
                si(["type": "svar", "nr": nr, "feil": "Ikke tillatt"])
                return
            }
            if !Self.lesbare.contains(tabell) { RNRest.lestAnnet = true }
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
                  Vegg.shared.profil == "Tor" || !flis.type.kunTor, flis.kanVises else { return svarFeil(nr, "Ikke tillatt") }
            flisvalgId = (f as? [String: Any])?["id"] as? String
            flisvalg = flis
        case "velgStorrelse":
            guard let t = (o["flis"] as? String).flatMap(FlisType.init(rawValue:)), t != .profil,
                  Vegg.shared.profil == "Tor" || !t.kunTor, !t.kunNær || Vegg.shared.oppsett == .nær else { return }
            Task { await ingenArk(); størrelse = t }
        case "rediger": Vegg.shared.rediger = o["paa"] as? Bool ?? false
        case "les_opp":
            guard let tekst = o["tekst"] as? String, !tekst.isEmpty, tekst.count <= 500 else { return }
            let u = AVSpeechUtterance(string: tekst)
            u.voice = (o["stemme"] as? String).flatMap { AVSpeechSynthesisVoice(identifier: $0) } ?? AVSpeechSynthesisVoice(language: "nb-NO")
            stemme.usesApplicationAudioSession = false   // ellers stopper musikken
            stemme.stopSpeaking(at: .immediate)
            stemme.speak(u)
        case "lysstyrke":
            // Bare skjermen på veggen, aldri telefonen. Aldri helt svart.
            guard let v = o["v"] as? Double, v.isFinite, Store.shared.erFastVegg, UIDevice.current.userInterfaceIdiom == .pad else { return }
            UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first?.screen.brightness = min(1, max(0.05, v))
        case "aapneApp":
            // Bare forsiden i Tors egne apper, aldri en hel adresse
            guard let app = o["app"] as? String, Self.apper.contains(app) || RNTillatt.shared.apper.contains(app), let url = RNTillatt.adresse(app, o["maal"] as? [String: Any] ?? [:]) else {
                return svarFeil(nr, "Ikke tillatt")
            }
            UIApplication.shared.open(url) { [weak self] ok in self?.si(["type": "svar", "nr": nr, "svar": ok]) }
        case "leggPaaListe":
            guard let tekst = (o["tekst"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !tekst.isEmpty, tekst.count <= 200,
                  let liste = o["liste"] as? String, ["handle", "huske"].contains(liste) else { return svarFeil(nr, "Ugyldig") }
            let frist = (o["frist"] as? String).flatMap { Dato.fraDag($0) == nil ? nil : $0 }
            Task { await Store.shared.leggTil(tekst, liste: liste, frist: frist); si(["type": "svar", "nr": nr, "svar": true]) }
        case "hjem":
            // Edge-funksjonen «hjem» har sin egen faste liste for Home Assistant (ingen låser, porter eller brytere)
            guard let hva = o["handling"] as? String, ["ha-status", "ha-tjeneste"].contains(hva) else {
                si(["type": "svar", "nr": nr, "feil": "Ikke tillatt"])
                return
            }
            guard kanBruke("hus") else { return svarFeil(nr, "Ikke tillatt") }
            guard let data = hva == "ha-status" ? [:] : Self.trygtHuskall(o["data"] as? [String: Any] ?? [:]) else {
                si(["type": "svar", "nr": nr, "feil": "Ikke tillatt"])
                return
            }
            Task {
                do {
                    let d = try await API.shared.funksjon(hva, data.merging(["v": 2]) { a, _ in a })
                    var svar = try JSONSerialization.jsonObject(with: d) as? [String: Any] ?? [:]
                    svar["r"] = nil   // hele svaret fra Home Assistant kan ha andre enheter i seg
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
        case "plakat": egenPlakat = o["paa"] as? Bool ?? false
        case "laas": Naerhet.shared.lås()
        // Bare fingeren åpner herfra, eller et ekte trykk på telefonen (LåsRegel). Koden over nett kan aldri åpne Tors e-post og penger selv.
        case "laasOpp": if Vegg.shared.profil == "Tor" || ElisabethOkt.shared.innlogget { Naerhet.shared.medFinger() }
        case "oppsett":
            // Som bryteren i Rediger: velger hvilket oppsett som redigeres. Innholdet er fortsatt låst til han er nær.
            guard Vegg.shared.rediger, Vegg.shared.profil == "Tor" else { return }
            Vegg.shared.oppsett = o["v"] as? String == "naer" ? .nær : .borte
        case "feil":
            // Menyen skal alltid finnes, også når koden har feilet. React Native slutter å tegne sin, så det ikke blir to.
            menyenTilbake()
            RNKode.shared.feilet()
            Feillogg.logg("vegg.rn.kode", String((o["tekst"] as? String ?? "").prefix(1500)))
        case "proevIgjen": avvist = [:]; Task { await send() }
        default: if !taMer(hva, o, nr) { svarFeil(nr, "ukjent") }
        }
    }

    /// React Native slutter å tegne sin, så det ikke blir to
    /// React Native viser bobla og «Nylig gjort» også for det som gjøres i fliser Swift tegner
    @Published var tarGjort = false
    func menyenTilbake() { tarGjort = false; egenPlakat = false; if egenTopp { egenTopp = false; si(["type": "topp", "egen": false]) } }

    func svarFeil(_ nr: Int, _ hva: String) { if nr != 0 { si(["type": "svar", "nr": nr, "feil": hva]) } }

    func settBakgrunn(_ b: Bakgrunn) { if b != bakgrunn { bakgrunn = b } }
    func settBevegelser(_ b: Set<String>) { if b != bevegelser { bevegelser = b } }

    /// Oppsettet som vises, slik det er lagret
    func fliserNå() -> [[String: Any]] {
        let v = Vegg.shared, navn = oppsettNavn ?? (v.profil == "Tor" && v.oppsett == .nær ? "naer" : "borte"), vegg = Vegger.shared.rnId
        let rad = rader[VeggNokkel.rnRad(vegg, v.profil, navn)] ?? (vegg == VeggNokkel.første ? rader[VeggNokkel.rnRad(nil, v.profil, navn)] : nil)
        if let f = rad as? [[String: Any]] { return f }
        return (try? JSONEncoder().encode(v.fliser)).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [[String: Any]] } ?? []
    }
    /// Valgene bak blyanten på en React Native-flis: standarden han har valgt for typen, og det som er valgt på flisa
    func valg(_ f: [String: Any]) -> [String: Any] {
        guard let id = f["id"] as? String, let type = f["type"] as? String else { return [:] }
        let rad = id == type ? "\(type)@\(Vegger.shared.rnId ?? VeggNokkel.første).\(Vegg.shared.profil)" : id
        let egne = rader[Self.innhold + rad] as? [String: Any] ?? rader[Self.innhold + id] as? [String: Any] ?? [:]
        return (rader[Self.egne + "minstd." + type] as? [String: Any] ?? [:]).merging(egne) { _, b in b }
    }
    /// Flisene på veggen nå, også et midlertidig oppsett («Fest», «vis på den andre veggen»), med valgene
    func flisvalgNå() -> [(flis: [String: Any], valg: [String: Any])] {
        let v = rader[Self.egne + "vis." + (Vegger.shared.rnId ?? VeggNokkel.første)] as? [String: Any]
        let til = v?["til"] as? Double ?? .infinity
        let midlertidig = til > Date().timeIntervalSince1970 * 1000 ? v?["fliser"] as? [[String: Any]] : nil
        return (midlertidig ?? fliserNå()).map { ($0, valg($0)) }
    }
    /// «Når veggen er låst» på flisa. nil: ikke valgt.
    static func låst(_ f: [String: Any], _ valg: [String: Any]) -> Låst? {
        let v = Naerhet.shared.besøk ? valg["naarBesok"] as? String ?? valg["naarLaast"] as? String : valg["naarLaast"] as? String
        return (v ?? f["laast"] as? String).flatMap(Låst.init(rawValue:))
    }
    /// Hva Elisabeths profil kan bruke (Tor 28.12.2026: «La meg bestemme via min iphone»). {fliser: {type: ja}, paa: [kilder],
    /// av: [kilder]}. Bare Tors profil kan endre raden. Hennes egne apper er ikke med: dem styrer hun selv.
    static let hennesRad = valg + "elisabeth"
    /// Av til han slår det på: e-post, penger, jobb og forening, huset og bilen
    private static let hennesAv: Set<String> = RNData.tors.union(["hus", "biler", "bilag", "loft", "okter", "frikjop", "avvik", "seogse", "printer", "romstasjon", "stovsugerkart", "ki", "bil", "regnskap"])
    /// Bare på Tors egen telefon, aldri på veggen, der alle kan velge profilen hans
    static var kanGiTilgang: Bool { Vegg.shared.profil == "Tor" && Naerhet.erTelefon }
    func kanBruke(_ kilde: String) -> Bool {
        if Vegg.shared.profil == "Tor" { return true }
        // Helse er bare Tors, uansett valg
        if kilde.hasPrefix(RNHelse.foran) { return false }
        let r = rader[Self.hennesRad] as? [String: Any]
        if (r?["av"] as? [String])?.contains(kilde) == true { return false }
        if (r?["paa"] as? [String])?.contains(kilde) == true { return true }
        // «loft.okter» følger «loft». En kilde fra serveren som ikke er vurdert, er av når den bare er for Tor.
        let grunn = String(kilde.prefix { $0 != "." && $0 != ":" })
        if grunn != kilde, !kilde.hasPrefix("elisabeth."), !kanBruke(grunn) { return false }
        return !(Self.hennesAv.contains(kilde) || kilde.hasPrefix("epost:") || RNTillatt.shared.kilder[kilde]?.kunTor == true)
    }
    /// Kilden en tabell hører til. En ukjent tabell er bare for Tor.
    func kanBrukeTabell(_ t: String) -> Bool {
        if Vegg.shared.profil == "Tor" || t.hasPrefix("gjory_") || Self.lesbare.contains(t) { return true }
        let navn = RNTillatt.shared.kilder.filter { $0.value.tabell == t }.map(\.key)
        return !navn.isEmpty && navn.allSatisfy(kanBruke)
    }
    func kanHa(_ type: FlisType) -> Bool { Vegg.shared.profil == "Tor" || ((rader[Self.hennesRad] as? [String: Any])?["fliser"] as? [String: Bool])?[type.rawValue] ?? !type.kunTor }

    /// Flisene han har laget selv («Lag din egen»), på alle veggene, til widgeten
    func egneFliser() -> [(id: String, valg: [String: Any])] {
        rader.compactMap { k, v -> (id: String, valg: [String: Any])? in
            guard k.hasPrefix(Self.innhold), let o = v as? [String: Any], o["type"] as? String == "egen", o["beskrivelse"] is [String: Any] else { return nil }
            return (String(k.dropFirst(Self.innhold.count)), o)
        }.sorted { $0.id < $1.id }
    }
    /// Trykk fra widgeten inn i loggen til flisa. Hvert trykk har sin id, så det aldri telles to ganger.
    func tell(_ id: String, _ trykk: [EgenFlisData.Trykk]) {
        let rad = Self.innhold + id
        guard !trykk.isEmpty, var v = rader[rad] as? [String: Any] else { return }
        var logg = v["logg"] as? [[String: Any]] ?? []
        let finnes = Set(logg.compactMap { $0["id"] as? String })
        for t in trykk where !finnes.contains(t.id) { logg.append(["id": t.id, "t": t.t, "n": t.n, "tid": t.tid]) }
        v["logg"] = logg
        rader[rad] = v
        si(["type": "rad", "id": rad, "v": v])
        merk(rad)
    }

    /// Noe er sendt hit fra en telefon (raden «hjem.rn.valg.sendt.<vegg>» = {id, tid, …}): si fra at det er mottatt. Formatet
    /// er det samme for iPhone og Android.
    /// Radene kan komme i en annen rekkefølge enn de ble skrevet, så svaret venter til flisene faktisk ligger her:
    /// `venter` = {rad: [flis-id]} som skal stå på veggen, `borte` = {rad: [flis-id]} som ikke skal det.
    private func kvitter() {
        guard Store.shared.erFastVegg, Vegger.erPad, let vegg = Vegger.shared.rnId, let o = rader[Self.valg + "sendt." + vegg] as? [String: Any], let sending = o["id"] as? String else { return }
        let rad = Self.valg + "mottatt." + vegg
        guard (rader[rad] as? [String: Any])?["id"] as? String != sending else { return }
        func står(_ rad: String) -> Set<String> { Set((rader[rad] as? [[String: Any]] ?? []).compactMap { $0["id"] as? String ?? $0["type"] as? String }) }
        guard (o["venter"] as? [String: [String]] ?? [:]).allSatisfy({ står($0.key).isSuperset(of: $0.value) }),
              (o["borte"] as? [String: [String]] ?? [:]).allSatisfy({ står($0.key).isDisjoint(with: $0.value) }) else { return }
        rader[rad] = ["id": sending, "tid": (Date().timeIntervalSince1970 * 1000).rounded(), "framme": UIApplication.shared.applicationState == .active, "viser": ProveData.shared.ipad]
        si(["type": "rad", "id": rad, "v": rader[rad] ?? NSNull()])
        merk(rad)
    }

    /// Veggene slik de er på serveren akkurat nå, så telefonen bygger på det som faktisk henger der
    func ferske(_ id: [String]) async throws -> [String: Any] {
        guard !id.isEmpty, id.count <= 12, id.allSatisfy({ $0.hasPrefix(VeggNokkel.rn) && $0.count < 120 && $0.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "." || $0 == "-" || $0 == "_") } }) else { throw RNHandlinger.Feil("Ugyldig") }
        await send()
        guard usendt.isDisjoint(with: id) else { throw RNHandlinger.Feil("Fikk ikke sendt det som er endret her") }
        let d = try await API.shared.rest("GET", "hjem_innstillinger", query: [URLQueryItem(name: "select", value: "id,data"), URLQueryItem(name: "id", value: "in.(" + id.map { "\"" + $0 + "\"" }.joined(separator: ",") + ")")])
        let funnet = Dictionary((try JSONSerialization.jsonObject(with: d) as? [[String: Any]] ?? []).compactMap { r in (r["id"] as? String).map { ($0, r["data"] ?? NSNull()) } }, uniquingKeysWith: { a, _ in a })
        var ut: [String: Any] = [:]
        for n in id {
            if let data = funnet[n], let raw = try? JSONSerialization.data(withJSONObject: data) { ta(n, raw); ut[n] = (data as? [String: Any])?["v"] ?? NSNull() } else { ut[n] = NSNull() }
        }
        return ut
    }

    /// En e-post han har festet på veggen, med «Vis alltid» på akkurat den flisa
    /// E-postene som er festet og vises også når veggen er låst
    var festede: [String] {
        flisvalgNå().compactMap { f, valg in
            Self.låst(f, valg) == .alltid ? (valg["post"] as? [String: Any])?["id"] as? String ?? valg["epostId"] as? String ?? f["epostId"] as? String : nil
        }.sorted()
    }
    func erFestet(_ id: String) -> Bool {
        flisvalgNå().contains { f, valg in
            guard Self.låst(f, valg) == .alltid else { return false }
            return (valg["post"] as? [String: Any])?["id"] as? String == id || valg["epostId"] as? String == id || f["epostId"] as? String == id
        }
    }

    private func oppdaterTyper() {
        let ny = Set(fliserNå().compactMap { ($0["type"] as? String).flatMap(FlisType.init(rawValue:)) })
        if ny != typer { typer = ny }
        RNData.shared.vurderLåsen()
    }
    /// Valgene i flisa, fra oppsettet som vises, ellers et av de andre
    func flis(_ t: FlisType) -> VeggFlis? {
        let andre = rader.filter { $0.key.hasPrefix(VeggNokkel.rn) }.sorted { $0.key < $1.key }.compactMap { $0.value as? [[String: Any]] }.flatMap { $0 }
        return (fliserNå() + andre).first { $0["type"] as? String == t.rawValue }.flatMap { try? JSONSerialization.data(withJSONObject: $0) }
            .flatMap { try? JSONDecoder().decode(VeggFlis.self, from: $0) }
    }

    /// Det samme for valgene bak blyanten: låst kan ingen slå på «Vis alltid», eller bytte hvilken e-post en slik flis viser
    private func medLåstInnhold(_ ny: Any, _ id: String) -> Any {
        guard !Naerhet.shared.nær, var v = ny as? [String: Any] else { return ny }
        let sto = rader[id] as? [String: Any]
        for n in ["naarLaast", "naarBesok"] where v[n] as? String != sto?[n] as? String {
            // Å skjule mer er alltid lov
            if v[n] as? String != Låst.skjul.rawValue { v[n] = sto?[n] }
        }
        if [v["naarLaast"], v["naarBesok"]].contains(where: { $0 as? String == Låst.alltid.rawValue }) {
            for n in ["post", "epostId", "kilder", "beskrivelse"] where v[n] != nil || sto?[n] != nil { v[n] = sto?[n] }
        }
        return v
    }

    /// Hva flisene viser når veggen er låst, kan bare endres mens den er åpen. Ellers beholdes det som sto.
    private func medLåsvalg(_ ny: Any, _ id: String) -> Any {
        guard !Naerhet.shared.nær, var fliser = ny as? [[String: Any]] else { return ny }
        let alle = rader.filter { $0.key.hasPrefix(VeggNokkel.rn) && $0.key != id }.compactMap { $0.value as? [[String: Any]] }.flatMap { $0 }
        let før = (rader[id] as? [[String: Any]] ?? []) + alle
        for i in fliser.indices {
            let sto = før.first { $0["id"] as? String == fliser[i]["id"] as? String && $0["id"] != nil }
            fliser[i]["laast"] = sto?["laast"]
        }
        return fliser
    }

    /// Modusen som er slått på («Festen»), til den går ut. Tiden holdes her, så veggen går tilbake selv om siden sover.
    struct Modus { let navn: String; let til: Date?; let skjul: Bool }
    var modus: Modus? {
        guard let m = rader[Self.valg + "modus." + (Vegger.shared.rnId ?? "alle")] as? [String: Any], let navn = m["navn"] as? String, !navn.isEmpty else { return nil }
        let til = (m["til"] as? Double).map { Date(timeIntervalSince1970: $0 / 1000) }
        if let til, til <= .now { return nil }
        return Modus(navn: navn, til: til, skjul: m["skjul"] as? Bool ?? false)
    }

    private func profil(_ o: [String: Any]) -> String? { (o["id"] as? String).flatMap { Vegg.profiler.contains($0) ? $0 : nil } }

    private struct Kanskje<T: Decodable>: Decodable {
        var v: T?
        init(from d: Decoder) throws { v = try? T(from: d) }
    }

    // MARK: Radene

    private func lagreLokalt() {
        oppdaterTyper()
        if let d = try? JSONSerialization.data(withJSONObject: rader) { lager.set(d, forKey: "hjem.rn.rader") }
        lager.set(Array(usendt), forKey: "hjem.rn.usendt")
        if let d = try? JSONSerialization.data(withJSONObject: grunnlag) { lager.set(d, forKey: "hjem.rn.grunnlag") }
    }

    private func merk(_ id: String) {
        endringer += 1
        usendt.insert(id)
        avvist[id] = nil
        lagreLokalt()
        Task { await send() }
    }

    /// Rader serveren har sagt nei til, med grunnen
    private var avvist: [String: [String: String]] = [:]

    func send() async {
        guard !sender else { return }
        guard API.shared.isLoggedIn else {
            if !usendt.isEmpty { si(["type": "ikkeLagret", "tekst": "Hjemme er ikke logget inn", "kode": "innlogging"]) }
            return
        }
        sender = true
        defer { sender = false }
        // Det serveren har sagt nei til, ligger til raden endres eller han prøver igjen. Resten sendes.
        while let id = usendt.subtracting(avvist.keys).sorted().first {
            let v = rader[id]
            do {
                if let v, Self.flettes(id) {
                    try await sendInnhold(id, v)
                    if avvist.isEmpty { si(["type": "lagret"]) }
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
                if avvist.isEmpty { si(["type": "lagret"]) }
            } catch {
                if !erAvbrutt(error), !(error is URLError) { Feillogg.logg("vegg.rn.lagring", "\(id): \(error)") }
                if case APIError.http(let k, _) = error, (400..<500).contains(k), ![401, 408, 409, 429].contains(k) { avvist[id] = ["tekst": hjemFeiltekst(error), "kode": hjemFeilkode(error)]; continue }
                si(["type": "ikkeLagret", "tekst": hjemFeiltekst(error), "kode": hjemFeilkode(error)])
                return
            }
        }
        if let f = avvist.sorted(by: { $0.key < $1.key }).first?.value { si(["type": "ikkeLagret"].merging(f) { a, _ in a }) }
    }

    /// Innholdet i en ny flis: leser det som ligger på serveren, slår sammen, og skriver bare hvis ingen har skrevet imens.
    /// Uten dette vant den siste skjermen hele lista når den andre hadde vært uten nett (Tor 28.12.2026).
    /// Slår sammen to utgaver av en rad: fliser på en vegg etter id, innhold felt for felt. nil: formene passer ikke sammen.
    private static func slåSammen(_ id: String, _ g: Any?, _ m: Any, _ t: Any) -> Any? {
        if let m = m as? [[String: Any]], let t = t as? [[String: Any]] {
            return id.hasPrefix(VeggNokkel.rn) ? Fletting.flettVegg(g as? [[String: Any]], m, t) : nil
        }
        guard let m = m as? [String: Any], let t = t as? [String: Any] else { return nil }
        return Fletting.flett(g as? [String: Any], m, t)
    }
    private func sendInnhold(_ id: String, _ mitt: Any) async throws {
        for _ in 0..<5 {
            let d = try await API.shared.rest("GET", "hjem_innstillinger", query: [URLQueryItem(name: "select", value: "data,updated_at"), URLQueryItem(name: "id", value: "eq." + id)])
            let rad = (try JSONSerialization.jsonObject(with: d) as? [[String: Any]])?.first
            let deres = (rad?["data"] as? [String: Any])?["v"]
            // Uten kjent grunnlag for en vegg gjelder det han ser her, ellers kom flisene han har tatt bort tilbake
            let ut = id.hasPrefix(VeggNokkel.rn) && grunnlag[id] == nil ? mitt : deres.flatMap { Self.slåSammen(id, grunnlag[id], mitt, $0) } ?? mitt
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
            } else if let nå = rader[id] {
                rader[id] = Self.slåSammen(id, mitt, nå, ut) ?? nå   // endret igjen imens: sendes en gang til
            }
            lagreLokalt()
            if let nå = rader[id], !likt(nå, mitt) { si(["type": "rad", "id": id, "v": nå]) }
            return
        }
        throw APIError.http(409, "Endret på en annen skjerm samtidig")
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
        guard Self.egen(id), !usendt.contains(id), let o = try? JSONSerialization.jsonObject(with: raw) as? [String: Any], let v = o["v"] else { return }
        // Også når innholdet er likt: ellers bygger neste sammenslåing på noe serveren hadde før
        if Self.flettes(id), !likt(v, grunnlag[id]) { grunnlag[id] = v; if likt(v, rader[id]) { lagreLokalt() } }
        guard !likt(v, rader[id]) else { return }
        rader[id] = v
        if id.hasPrefix(Self.valg + "sendt.") || id.hasPrefix(VeggNokkel.rn) { kvitter() }
        if id == Self.hennesRad { RNData.shared.tillatelserEndret() }
        lagreLokalt()
        si(["type": "rad", "id": id, "v": v])
    }

    func har(_ id: String) -> Bool { rader[id] != nil }

    /// Kalenderne i det private settet i Almanakk, også dem som er delt med ham (Tor 30.12.2026). Databasen skriver raden når settet
    /// endres. Uten den: hans egne.
    func paaVeggen(_ k: GCalendar) -> Bool {
        guard let mine = rader["hjem.prove.rn.kalender.mine"] as? [String], !mine.isEmpty else { return k.eier == true && !k.erAnnens }
        return mine.contains(k.calendarID)
    }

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
        guard Self.egen(id), !usendt.contains(id), rader[id] != nil else { return }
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

    func updateUIViewController(_ v: RNVert, context: Context) {
        v.vis(bro.rammer, foran: bro.foran, fang: bro.fang, skala: skala, runde: bro.runde)
        v.visBak(bro.bakgrunn.lag)
        v.lytt(bro.bevegelser)
    }
}

/// Større eller mindre skrift i en ekte flis: innholdet legges ut i en annen størrelse og skaleres
private struct TekstSkala<Innhold: View>: View {
    let skala: Double
    @ViewBuilder var innhold: Innhold
    var body: some View {
        if skala == 1 { innhold } else {
            GeometryReader { g in
                innhold.frame(width: g.size.width / skala, height: g.size.height / skala).scaleEffect(skala, anchor: .topLeading)
            }
        }
    }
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
    private var sisteStor: [String: Bool] = [:]
    private var utgang: [String: String] = [:]
    private var bevegelser: [String: RNBevegelse] = [:]
    private var bak: UIView?
    private var lyttere: [String: [UIGestureRecognizer]] = [:]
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

    /// Slik ser flisa ut når den ikke er kommet, eller er på vei bort
    private static func borte(_ v: UIView, _ hvordan: String) {
        v.alpha = 0
        if hvordan == "skaler" { v.transform = v.transform.scaledBy(x: 0.8, y: 0.8) }
        if hvordan == "gli" { v.transform = v.transform.translatedBy(x: 0, y: 40) }
    }

    /// En egen React Native-side bak de ekte flisene, bare når koden ber om den (levende bakgrunn)
    func visBak(_ på: Bool) {
        loadViewIfNeeded()
        if på, bak == nil, let v = try? ReactNativeHostManager.shared.loadView(moduleName: "main", initialProps: ["lag": "bak"], launchOptions: nil) {
            v.backgroundColor = .clear
            v.isUserInteractionEnabled = false
            v.frame = view.bounds
            v.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            view.insertSubview(v, at: 0)
            bak = v
        } else if !på { bak?.removeFromSuperview(); bak = nil }
    }

    /// Bevegelser med to fingre og dobbelttrykk, også over de ekte flisene. Bare de React Native har bedt om, finnes.
    func lytt(_ navn: Set<String>) {
        loadViewIfNeeded()
        for (n, g) in lyttere where !navn.contains(n) { g.forEach(view.removeGestureRecognizer); lyttere[n] = nil }
        for n in navn where lyttere[n] == nil {
            var nye: [UIGestureRecognizer] = []
            switch n {
            case "knip": nye = [UIPinchGestureRecognizer(target: self, action: #selector(kjent))]
            case "sveip2":
                nye = [UISwipeGestureRecognizer.Direction.left, .right, .up, .down].map { r in
                    let g = UISwipeGestureRecognizer(target: self, action: #selector(kjent)); g.direction = r; g.numberOfTouchesRequired = 2; return g
                }
            case "dobbelt": let g = UITapGestureRecognizer(target: self, action: #selector(kjent)); g.numberOfTapsRequired = 2; nye = [g]
            default: continue
            }
            for g in nye { g.cancelsTouchesInView = false; view.addGestureRecognizer(g) }
            lyttere[n] = nye
        }
    }
    @objc private func kjent(_ g: UIGestureRecognizer) {
        let p = g.location(in: view)
        var o: [String: Any] = ["type": "bevegelse", "x": Double(p.x), "y": Double(p.y)]
        switch g {
        case let k as UIPinchGestureRecognizer: guard k.state == .ended else { return }; o["hva"] = "knip"; o["skala"] = Double(k.scale)
        case let s as UISwipeGestureRecognizer: o["hva"] = "sveip2"; o["retning"] = [1: "hoyre", 2: "venstre", 4: "opp", 8: "ned"][s.direction.rawValue] ?? ""
        default: o["hva"] = "dobbelt"
        }
        RNBro.shared.si(o)
    }

    func vis(_ rammer: [RNBro.Ramme], foran: [CGRect], fang: Bool, skala: CGFloat, runde: Int) {
        loadViewIfNeeded()
        self.fang = fang
        self.foran = foran
        let nå = Set(rammer.map(\.nøkkel))
        // Én flis dekker hele veggen: de andre skjules, så de står ferdige når den minimeres. Ellers rives de.
        let maksimert = view.bounds.width > 1 && rammer.contains { $0.b * $0.h > 0.85 * view.bounds.width * view.bounds.height }
        for (n, v) in fliser where !nå.contains(n) {
            if maksimert { v.view.isHidden = true; continue }
            let ut = utgang[n]
            fliser[n] = nil; sist[n] = nil; sisteFarger[n] = nil; sisteStor[n] = nil; bevegelser[n] = nil; utgang[n] = nil
            func fjern() { v.willMove(toParent: nil); v.view.removeFromSuperview(); v.removeFromParent() }
            guard let ut, !UIAccessibility.isReduceMotionEnabled else { fjern(); continue }
            UIView.animate(withDuration: 0.3, animations: { Self.borte(v.view, ut) }, completion: { _ in fjern() })
        }
        for r in rammer {
            let n = r.nøkkel
            utgang[n] = r.ut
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
            if sist[n] != r.flis || sisteFarger[n] != r.farger || sisteStor[n] != r.stor || sisteSkala != skala {
                sist[n] = r.flis
                sisteFarger[n] = r.farger
                sisteStor[n] = r.stor
                let tekst = r.flis.tall("tekst", 0.6...1.8) ?? 1
                let innhold = AnyView(TekstSkala(skala: tekst) { VeggInnholdAlene(flis: r.flis) }
                    .environment(\.flisId, n).environment(\.flisStor, r.stor ?? r.flis.full).environment(\.iReactNative, true)
                    .environment(\.flisFarger, r.farger?.map { Color(hex: $0) })
                    // Knapper, lister og rulling i flisa går foran. Mens React Native fanger trykkene, kommer ingen hit.
                    .contentShape(.rect)
                    .gesture(SpatialTapGesture().onEnded { [weak self] t in
                        RNBro.shared.trykk(n, t.location, self?.fliser[n]?.view.bounds.size ?? .zero)
                    })
                    .onLongPressGesture(minimumDuration: HjemValg.tall(.holdTid)) { RNBro.shared.hold(n) }
                    .environmentObject(Store.shared).environmentObject(MacData.shared)
                    .environment(\.veggSkala, skala)
                    .dynamicTypeSize(.xxLarge ... .accessibility3))
                let midt = CGSize(width: view.bounds.midX - r.x - r.b / 2, height: view.bounds.midY - r.y - r.h / 2)
                v.rootView = AnyView(RNFlisHylse(plass: r.flis.y * 3 + r.flis.x, midt: midt, bevegelse: bevegelse, innhold: innhold))
            }
            let ramme = CGRect(x: r.x, y: r.y, width: r.b, height: r.h)
            let varSkjult = v.view.isHidden
            if varSkjult { v.view.isHidden = false }
            // Midtpunkt og størrelse, ikke «frame»: den gjelder ikke når flisa er vridd eller skalert
            let midten = CGPoint(x: ramme.midX, y: ramme.midY), vridd = CGAffineTransform(rotationAngle: (r.vri ?? 0) * .pi / 180)
                .scaledBy(x: min(3, max(0.1, r.skala ?? 1)), y: min(3, max(0.1, r.skala ?? 1)))
            guard v.view.center != midten || v.view.bounds.size != ramme.size || v.view.transform != vridd else { continue }
            let ny = v.view.bounds.isEmpty
            func plasser() { v.view.bounds.size = ramme.size; v.view.center = midten; v.view.transform = vridd }
            // Maksimering og minimering glir. Under draing (fang) følger flisa fingeren, og en ny flis settes rett på plass.
            if fang || varSkjult || ny || UIAccessibility.isReduceMotionEnabled {
                plasser()
                if ny, let inn = r.inn, !UIAccessibility.isReduceMotionEnabled {
                    let alfa = v.view.alpha
                    Self.borte(v.view, inn)
                    UIView.animate(withDuration: 0.35) { v.view.alpha = alfa; v.view.transform = vridd }
                }
            } else {
                view.insertSubview(v.view, belowSubview: side)   // foran de andre mens den vokser og krymper
                UIView.animate(springDuration: min(3, max(0, (r.anim?.ms ?? 450) / 1000)), bounce: min(1, max(0, r.anim?.sprett ?? 0.15)),
                               delay: min(3, max(0, (r.anim?.vent ?? 0) / 1000)), options: [.allowUserInteraction, .beginFromCurrentState]) {
                    plasser()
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
