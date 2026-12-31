import SwiftUI

/// Veggen som rutenett, 3 kolonner × 4 rader (Tor godkjente skissen 27.12.2026). Seks faste størrelser.
/// Hold på en flis: flytt (dra), endre størrelse, legg til og ta bort. Alt lagres med en gang.
enum FlisType: String, Codable, CaseIterable, Identifiable {
    case klokke, vaer, gjoremal, kalender, prikkalender, brev, handle, beskjed, bilder, jobb, sparemal, formue, budsjett, profil, husarbeid, smarthus, spotify, huske, smart, tomtfor
    var id: String { rawValue }
    var navn: String {
        switch self {
        case .klokke: "Klokke"
        case .vaer: "Vær"
        case .gjoremal: "Gjøreliste"
        case .kalender: "Almanakk"
        case .prikkalender: "Kalender"
        case .brev: "Brev"
        case .handle: "Handleliste"
        case .beskjed: "Beskjeder"
        case .bilder: "Bilder"
        case .jobb: "Jobb"
        case .sparemal: "Sparemål"
        case .formue: "Formue"
        case .budsjett: "Budsjett"
        case .profil: "Profil"
        case .husarbeid: "Husarbeid"
        case .smarthus: "Hjemmet"
        case .spotify: "Spotify"
        case .huske: "Huskeliste"
        case .smart: "Smartflis"
        case .tomtfor: "Tomt for noe?"
        }
    }
    /// Viser Tors egne ting. Elisabeths profil får dem ikke før hennes egen innhenting er satt opp (Tor 27.12.2026)
    var kunTor: Bool { [.gjoremal, .husarbeid, .kalender, .prikkalender, .brev, .jobb, .sparemal, .formue, .budsjett].contains(self) }
    /// Har flisa noe å stille inn? Uten det er det ingen blyant, og trykk i Rediger åpner ingenting (Tor 28.12.2026).
    /// Får en flis et valg i FlisInnstillinger, ta den bort her. Gjelder begge veggene (sendes til React Native i «typer»).
    var harInnstillinger: Bool { self != .profil }
    /// Flisa har en tittel som kan skjules («Vis tittel», Tor 28.12.2026)
    var harTittel: Bool { ![.klokke, .prikkalender, .bilder, .smart, .profil].contains(self) }
    var erPenger: Bool { self == .sparemal || self == .formue || self == .budsjett }
    /// Penger finnes bare i oppsettet for når Tor er nær (Tor 27.12.2026), til flisa har fått et annet valg (`kanVises`)
    var kunNær: Bool { erPenger }
}

enum FlisStr: String, CaseIterable, Identifiable {
    case liten = "Liten", medium = "Medium", lang = "Lang", bred = "Bred", stor = "Stor", full = "Full"
    var id: String { rawValue }
    var mål: (b: Int, h: Int) {
        switch self {
        case .liten: (1, 1)
        case .medium: (1, 2)
        case .lang: (1, 3)
        case .bred: (2, 2)
        case .stor: (2, 4)
        case .full: (3, 4)
        }
    }
}

struct VeggFlis: Codable, Identifiable, Equatable {
    var type: FlisType
    var x: Int, y: Int, b: Int, h: Int
    // Innstillinger for flisa
    var skjulte: [String]?
    var bareHus: Bool?
    var album: String?
    /// Bildeflisas kilde: nil = Bilder på iPaden, «google» = Google Foto
    var kilde: String?
    var sekunder: Int?
    var tilfeldig: Bool?
    var poster: [String]?
    var visning: String?
    var maneder: Int?
    /// Brev-flisa: antall e-poster, nil = 5
    var antall: Int?
    /// Jobb-flisa: hvor sluttiden står, nil = «nederst»
    var sluttid: String?
    /// Utseendet på pengeflisene: nil = stort (den første skissen), «kompakt»
    var stil: String?
    /// Profilflisa: flisa som ga fra seg en rad for å gi den plass
    var lånt: FlisType?
    /// «livlig» eller «tradisjonell» (Tor 27.12.2026). nil = flisas vanlige utseende
    var utseende: String?
    /// «Vis tittel»: nil = som før
    var visTittel: Bool?
    /// «Når veggen er låst»: «skjul», «litt» eller «alltid». Leses med `låsValg`.
    var laast: String?
    var smart: SmartOppsett?
    var inne: [VeggFlis]?
    /// Valg som React Native setter uten nytt bygg: «tekst», «luft», «rader», «tittel», «tittelIkon», «tittelFarge», «hjorne»,
    /// «lag» (se hjem-rn/README.md)
    var valg: [String: JSONValue]?
    /// Felt denne versjonen ikke kjenner. De ligger urørt når flisa lagres igjen.
    var annet: [String: JSONValue] = [:]

    var harStiler: Bool { ![.bilder, .kalender, .prikkalender, .profil, .smart].contains(type) }
    var tradisjonell: Bool { (utseende ?? ([.vaer, .jobb, .sparemal, .formue, .gjoremal, .husarbeid, .spotify].contains(type) ? "livlig" : "tradisjonell")) == "tradisjonell" }

    var id: FlisType { type }
    var full: Bool { b == 3 && h == 4 }
    func overlapper(_ o: VeggFlis) -> Bool { x < o.x + o.b && o.x < x + b && y < o.y + o.h && o.y < y + h }
}

extension VeggFlis {
    private enum Felt: String, CaseIterable, CodingKey {
        case type, x, y, b, h, skjulte, bareHus, album, kilde, sekunder, tilfeldig, poster, visning, maneder, antall, sluttid, stil, lånt, utseende,
             visTittel, laast, smart, inne, valg
    }
    private struct Navn: CodingKey {
        var stringValue: String
        var intValue: Int? { nil }
        init(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { nil }
    }
    /// Navnene på valgene appen kjenner. De som er nullstilt, sendes som null til React Native.
    static var kjenteFelt: [String] { Felt.allCases.map(\.rawValue) }

    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: Felt.self)
        self.init(type: try c.decode(FlisType.self, forKey: .type), x: try c.decode(Int.self, forKey: .x), y: try c.decode(Int.self, forKey: .y),
                  b: try c.decode(Int.self, forKey: .b), h: try c.decode(Int.self, forKey: .h))
        skjulte = try c.decodeIfPresent([String].self, forKey: .skjulte)
        bareHus = try c.decodeIfPresent(Bool.self, forKey: .bareHus)
        album = try c.decodeIfPresent(String.self, forKey: .album)
        kilde = try c.decodeIfPresent(String.self, forKey: .kilde)
        sekunder = try c.decodeIfPresent(Int.self, forKey: .sekunder)
        tilfeldig = try c.decodeIfPresent(Bool.self, forKey: .tilfeldig)
        poster = try c.decodeIfPresent([String].self, forKey: .poster)
        visning = try c.decodeIfPresent(String.self, forKey: .visning)
        maneder = try c.decodeIfPresent(Int.self, forKey: .maneder)
        antall = try c.decodeIfPresent(Int.self, forKey: .antall)
        sluttid = try c.decodeIfPresent(String.self, forKey: .sluttid)
        stil = try c.decodeIfPresent(String.self, forKey: .stil)
        lånt = try c.decodeIfPresent(FlisType.self, forKey: .lånt)
        utseende = try c.decodeIfPresent(String.self, forKey: .utseende)
        visTittel = try c.decodeIfPresent(Bool.self, forKey: .visTittel)
        laast = try? c.decodeIfPresent(String.self, forKey: .laast)
        // Regler fra en nyere versjon som ikke lar seg lese her, skal ikke ta med seg hele veggen
        smart = try? c.decodeIfPresent(SmartOppsett.self, forKey: .smart)
        inne = try? c.decodeIfPresent([VeggFlis].self, forKey: .inne)
        valg = try? c.decodeIfPresent([String: JSONValue].self, forKey: .valg)
        let alt = try d.container(keyedBy: Navn.self)
        for n in alt.allKeys where Felt(rawValue: n.stringValue) == nil && n.stringValue != "id" { annet[n.stringValue] = try? alt.decode(JSONValue.self, forKey: n) }
    }

    func encode(to e: Encoder) throws {
        var c = e.container(keyedBy: Felt.self)
        try c.encode(type, forKey: .type)
        try c.encode(x, forKey: .x); try c.encode(y, forKey: .y); try c.encode(b, forKey: .b); try c.encode(h, forKey: .h)
        try c.encodeIfPresent(skjulte, forKey: .skjulte)
        try c.encodeIfPresent(bareHus, forKey: .bareHus)
        try c.encodeIfPresent(album, forKey: .album)
        try c.encodeIfPresent(kilde, forKey: .kilde)
        try c.encodeIfPresent(sekunder, forKey: .sekunder)
        try c.encodeIfPresent(tilfeldig, forKey: .tilfeldig)
        try c.encodeIfPresent(poster, forKey: .poster)
        try c.encodeIfPresent(visning, forKey: .visning)
        try c.encodeIfPresent(maneder, forKey: .maneder)
        try c.encodeIfPresent(antall, forKey: .antall)
        try c.encodeIfPresent(sluttid, forKey: .sluttid)
        try c.encodeIfPresent(stil, forKey: .stil)
        try c.encodeIfPresent(lånt, forKey: .lånt)
        try c.encodeIfPresent(utseende, forKey: .utseende)
        try c.encodeIfPresent(visTittel, forKey: .visTittel)
        try c.encodeIfPresent(laast, forKey: .laast)
        try c.encodeIfPresent(smart, forKey: .smart)
        try c.encodeIfPresent(inne, forKey: .inne)
        try c.encodeIfPresent(valg, forKey: .valg)
        guard !annet.isEmpty else { return }
        var alt = e.container(keyedBy: Navn.self)
        for (n, v) in annet { try alt.encode(v, forKey: Navn(stringValue: n)) }
    }

    func tall(_ n: String, _ lov: ClosedRange<Double>) -> Double? {
        guard case .n(let v)? = valg?[n], v.isFinite else { return nil }
        return min(lov.upperBound, max(lov.lowerBound, v))
    }
    func tekst(_ n: String) -> String? { if case .s(let v)? = valg?[n] { return String(v.prefix(200)) }; return nil }
}

/// To oppsett (Tor 27.12.2026): ett for når han er nær, ett ellers
enum VeggOppsett: String, CaseIterable, Identifiable {
    case nær = "Nær", borte = "Borte"
    var id: String { rawValue }
}

@MainActor
final class Vegg: ObservableObject {
    static let shared = Vegg()
    /// «Borte» beholder nøkkelen fra før, så veggen han alt har satt opp står. Elisabeth har egne nøkler.
    private static let nøkkel = "hjem.vegg.fliser", nærNøkkel = "hjem.vegg.fliser.naer", profilNøkkel = "hjem.vegg.profil"
    static let profiler = ["Tor", "Elisabeth"]
    private static func nøkkel(_ grunn: String, _ profil: String) -> String { profil == "Tor" ? grunn : "\(grunn).\(profil)" }
    /// Hvem sine fliser veggen viser. Endrer ikke hvem enheten varsler; «Fra» på en ny beskjed følger med.
    @Published var profil: String {
        didSet {
            guard profil != oldValue else { return }
            UserDefaults.standard.set(profil, forKey: Self.profilNøkkel)
            UserDefaults.standard.set(profil, forKey: "sisteFra")
            if profil != "Tor" { oppsett = .borte }
            borte = Self.les(Self.nøkkel(Self.nøkkel, profil)) ?? Self.startFor(profil)
            nære = Self.lesNære(profil)
            angre = nil
            // Nærheten gjelder enhetene til den nye kontoen, med en gang, og fingeren må brukes på nytt
            Naerhet.shared.byttetProfil()
        }
    }
    @Published private var borte: [VeggFlis] { didSet { Self.lagre(borte, Self.nøkkel(Self.nøkkel, profil)) } }
    @Published private var nære: [VeggFlis] { didSet { Self.lagre(nære, Self.nøkkel(Self.nærNøkkel, profil)) } }
    /// Oppsettet som vises (og redigeres) nå
    @Published var oppsett: VeggOppsett = .borte { didSet { if oppsett != oldValue { angre = nil } } }
    var fliser: [VeggFlis] {
        get { oppsett == .nær ? nære : borte }
        set { if oppsett == .nær { nære = newValue } else { borte = newValue } }
    }
    /// Oppsettet før siste endring som tok bort en flis: angre-boblen
    @Published var angre: [VeggFlis]?
    /// Flisene rister og kan flyttes. Slås av og på fra toppmenyen eller ved å holde på en flis.
    @Published var rediger = false
    @Published var visLeggTil = false

    private static func startFor(_ profil: String) -> [VeggFlis] {
        profil == "Tor" ? [
            VeggFlis(type: .klokke, x: 0, y: 0, b: 1, h: 1), VeggFlis(type: .vaer, x: 0, y: 1, b: 1, h: 3),
            VeggFlis(type: .gjoremal, x: 1, y: 0, b: 1, h: 3), VeggFlis(type: .beskjed, x: 1, y: 3, b: 1, h: 1),
            VeggFlis(type: .kalender, x: 2, y: 0, b: 1, h: 2), VeggFlis(type: .brev, x: 2, y: 2, b: 1, h: 2),
        ] : [
            VeggFlis(type: .klokke, x: 0, y: 0, b: 1, h: 2), VeggFlis(type: .vaer, x: 1, y: 0, b: 2, h: 2),
            VeggFlis(type: .handle, x: 0, y: 2, b: 1, h: 2), VeggFlis(type: .beskjed, x: 1, y: 2, b: 1, h: 2),
            VeggFlis(type: .bilder, x: 2, y: 2, b: 1, h: 2),
        ]
    }
    private static func nærStartFor(_ profil: String) -> [VeggFlis] {
        profil == "Tor" ? [
            VeggFlis(type: .jobb, x: 0, y: 0, b: 1, h: 2), VeggFlis(type: .formue, x: 0, y: 2, b: 1, h: 1),
            VeggFlis(type: .sparemal, x: 0, y: 3, b: 1, h: 1), VeggFlis(type: .gjoremal, x: 1, y: 0, b: 1, h: 3),
            VeggFlis(type: .budsjett, x: 1, y: 3, b: 1, h: 1), VeggFlis(type: .kalender, x: 2, y: 0, b: 1, h: 3),
            VeggFlis(type: .brev, x: 2, y: 3, b: 1, h: 1),
        ] : startFor(profil)
    }
    /// Standarden før 27.12 kl. 16. Står den urørt, byttes den med den nye.
    private static let forrigeNære = [
        VeggFlis(type: .jobb, x: 0, y: 0, b: 1, h: 2), VeggFlis(type: .sparemal, x: 1, y: 0, b: 1, h: 2),
        VeggFlis(type: .formue, x: 2, y: 0, b: 1, h: 2), VeggFlis(type: .budsjett, x: 0, y: 2, b: 2, h: 2),
        VeggFlis(type: .brev, x: 2, y: 2, b: 1, h: 2),
    ]
    private static func lesNære(_ profil: String) -> [VeggFlis] {
        guard let f = les(nøkkel(nærNøkkel, profil)), f != forrigeNære else { return nærStartFor(profil) }
        return f
    }

    private static func les(_ nøkkel: String) -> [VeggFlis]? {
        // iPhone: første gang etter oppdateringen ligger den gamle veggen under det gamle navnet
        guard let d = UserDefaults.standard.data(forKey: Vegger.lokal(nøkkel))
                ?? (Vegger.lokal(nøkkel) == "v.\(VeggNokkel.første).\(nøkkel)" ? UserDefaults.standard.data(forKey: nøkkel) : nil) else { return nil }
        // En flis denne versjonen ikke kjenner, faller ut alene. Før falt hele oppsettet tilbake til standarden.
        struct Kanskje: Decodable {
            var flis: VeggFlis?
            init(from d: Decoder) throws { flis = try? VeggFlis(from: d) }
        }
        guard let alle = try? JSONDecoder().decode([Kanskje].self, from: d) else { return nil }
        let kjente = alle.compactMap(\.flis)
        return kjente.isEmpty && !alle.isEmpty ? nil : kjente
    }
    private static func lagre(_ f: [VeggFlis], _ nøkkel: String) {
        UserDefaults.standard.set(try? JSONEncoder().encode(f), forKey: Vegger.lokal(nøkkel))
        VeggSynk.shared.endret()
    }

    // MARK: Felles for iPaden og iPhone Duo (VeggSynk)

    /// Alle oppsettene, for begge profilene
    static let alleNøkler: [String] = profiler.flatMap { [Vegg.nøkkel(Vegg.nøkkel, $0), Vegg.nøkkel(Vegg.nærNøkkel, $0)] }

    func fliser(for n: String) -> [VeggFlis] {
        if n == Self.nøkkel(Self.nøkkel, profil) { return borte }
        if n == Self.nøkkel(Self.nærNøkkel, profil) { return nære }
        let p = Self.profiler.first { n.hasSuffix(".\($0)") } ?? "Tor"
        return n.hasPrefix(Self.nærNøkkel) ? Self.lesNære(p) : Self.les(n) ?? Self.startFor(p)
    }

    /// iPhone viser en annen vegg
    func lesPåNytt() {
        withAnimation(.snappy) {
            borte = Self.les(Self.nøkkel(Self.nøkkel, profil)) ?? Self.startFor(profil)
            nære = Self.lesNære(profil)
        }
        angre = nil
    }

    /// Fliser flyttet på den andre skjermen
    func bruk(_ nye: [VeggFlis], for n: String) {
        if n == Self.nøkkel(Self.nøkkel, profil) {
            withAnimation(.spring) { borte = nye }
            if oppsett == .borte { angre = nil }
        } else if n == Self.nøkkel(Self.nærNøkkel, profil) {
            withAnimation(.spring) { nære = nye }
            if oppsett == .nær { angre = nil }
        } else {
            Self.lagre(nye, n)
        }
    }

    private init() {
        let p = UserDefaults.standard.string(forKey: Self.profilNøkkel) ?? "Tor"
        profil = p
        borte = Self.les(Self.nøkkel(Self.nøkkel, p)) ?? Self.startFor(p)
        nære = Self.lesNære(p)
    }

    /// Profilflisa er borte (bytte skjer i toppmenyen, Tor 27.12.2026). Ligger den i et lagret oppsett,
    /// tas den bort, og flisa som ga fra seg en rad får den tilbake.
    func fjernProfilflis() {
        guard let p = fliser.first(where: { $0.type == .profil }) else { return }
        var alle = fliser.filter { $0.type != .profil }
        if let i = alle.firstIndex(where: { $0.type == p.lånt }) {
            var f = alle[i]; f.h += 1
            if f.y + f.h <= 4, !alle.contains(where: { $0.type != f.type && !$0.full && $0.overlapper(f) }) { alle[i] = f }
        }
        fliser = alle
    }

    /// Setter flisa på plass. De den havner oppå flyttes til første ledige sted; får de ikke plass, tas de bort (kan angres).
    func sett(_ flis: VeggFlis) {
        var f = flis
        f.x = max(0, min(f.x, 3 - f.b)); f.y = max(0, min(f.y, 4 - f.h))
        let før = fliser
        // Fullskjerm dekker bare over: de andre blir stående og kommer tilbake
        if f.full { fliser = fliser.map { $0.type == f.type ? f : $0 }; return }
        var andre = fliser.filter { $0.type != f.type && !$0.full }
        let truffet = andre.filter { $0.overlapper(f) }.sorted { $0.b * $0.h > $1.b * $1.h }
        andre.removeAll { $0.overlapper(f) }
        andre.append(f)
        var tapt = false
        for t in truffet {
            if let plass = ledig(t, andre) { andre.append(plass) } else { tapt = true }
        }
        fliser = andre
        angre = tapt ? før : nil
    }

    func ledig(_ flis: VeggFlis, _ andre: [VeggFlis]) -> VeggFlis? {
        for y in 0...(4 - flis.h) {
            for x in 0...(3 - flis.b) {
                var f = flis; f.x = x; f.y = y
                if !andre.contains(where: { $0.overlapper(f) }) { return f }
            }
        }
        return nil
    }

    /// Nye fliser får største ledige av Medium og Liten
    func plassFor(_ type: FlisType) -> VeggFlis? {
        let andre = fliser.filter { !$0.full }
        for s in [FlisStr.medium, .liten] {
            if let f = ledig(VeggFlis(type: type, x: 0, y: 0, b: s.mål.b, h: s.mål.h), andre) { return f }
        }
        return nil
    }

    /// Bildeflisene i begge oppsettene, til forhåndslasting
    var alleBildefliser: [VeggFlis] { (borte + nære).filter { $0.type == .bilder } }

    /// Flisa i et av oppsettene, med valgene sine
    func flis(_ t: FlisType) -> VeggFlis? { (fliser + borte + nære).first { $0.type == t } }

    func taBort(_ type: FlisType) {
        angre = fliser
        fliser.removeAll { $0.type == type }
    }
}

struct VeggRutenett<Innhold: View>: View {
    @ObservedObject private var vegg = Vegg.shared
    @State private var valgt: FlisType?
    @State private var full: VeggFlis?
    /// Teller opp når oppsettet bytter: da spiller åpningen
    @State private var runde = 0
    @AppStorage(Apning.nøkkel) private var åpning = Apning.vend.rawValue
    @EnvironmentObject private var store: Store
    @State private var dra: (type: FlisType, hvor: CGSize)?
    /// Hjørnet som dras: bare omrisset følger fingeren, så innholdet ikke tegnes på nytt underveis
    @State private var strekk: (type: FlisType, str: FlisStr)?
    @ViewBuilder var innhold: (VeggFlis) -> Innhold
    @ObservedObject private var nærhet = Naerhet.shared
    @Environment(\.accessibilityReduceMotion) private var roligere
    /// Fingeren måles på skjermen, flisene i veggens mål. Ulikt bare i speilet på iPhone Duo.
    @Environment(\.veggSkala) private var skala
    private let luft: CGFloat = 10

    var body: some View {
        VStack(spacing: 10) {
            GeometryReader { g in
                let cb = (g.size.width - luft * 2) / 3, ch = (g.size.height - luft * 3) / 4
                let vis = vegg.fliser.first(where: \.full).map { [$0] } ?? vegg.fliser
                ZStack(alignment: .topLeading) {
                    // Hold på en tom plass virker også, så veggen kan redigeres når alle flisene er borte
                    Color.clear.contentShape(.rect)
                        .onLongPressGesture(minimumDuration: 0.6) { vegg.rediger = true }
                    ForEach(vis) { f in
                        let dratt = dra?.type == f.type ? (dra?.hvor ?? .zero) : .zero
                        let b = cb * CGFloat(f.b) + luft * CGFloat(f.b - 1), h = ch * CGFloat(f.h) + luft * CGFloat(f.h - 1)
                        innhold(f)
                            .frame(width: b, height: h, alignment: .top)
                            // Innholdet holdes inne i ruta, så flis og redigeringsmerker alltid treffer
                            .clipShape(.rect(cornerRadius: 28))
                            .overlay { if vegg.rediger { redigerLag(f, cb: cb, ch: ch) } }
                            .modifier(ApneFlis(stil: Apning(rawValue: åpning) ?? .vend, runde: runde,
                                               plass: f.y * 3 + f.x,
                                               midt: CGSize(width: g.size.width / 2 - (CGFloat(f.x) * (cb + luft) + b / 2),
                                                            height: g.size.height / 2 - (CGFloat(f.y) * (ch + luft) + h / 2))))
                            .contentShape(.rect)
                            .onLongPressGesture(minimumDuration: 0.6) { vegg.rediger = true }
                            .modifier(Vugging(på: vegg.rediger && !roligere && dra?.type != f.type, grader: f.b * f.h > 2 ? 0.35 : 0.8))
                            .overlay(alignment: .topLeading) { if let s = strekk, s.type == f.type { omriss(s.str, cb: cb, ch: ch) } }
                            .offset(x: CGFloat(f.x) * (cb + luft) + dratt.width, y: CGFloat(f.y) * (ch + luft) + dratt.height)
                            .zIndex(dra?.type == f.type || strekk?.type == f.type ? 1 : 0)
                    }
                }
                .frame(width: g.size.width, height: g.size.height, alignment: .topLeading)
            }
            if let før = vegg.angre {
                Button { vegg.fliser = før; vegg.angre = nil } label: { KnappEtikett(tekst: "Angre", symbol: "arrow.uturn.backward") }
                    .buttonStyle(.bordered)
                    .task(id: før.map(\.id)) { try? await Task.sleep(for: .seconds(8)); if !Task.isCancelled { vegg.angre = nil } }
            }
        }
        .sheet(item: $valgt) { type in
            FlisInnstillinger(type: type, flis: Binding(
                get: { vegg.fliser.first { $0.type == type } },
                set: { ny in if let ny, let i = vegg.fliser.firstIndex(where: { $0.type == type }) { vegg.fliser[i] = ny } }
            )) { vegg.taBort(type) }
        }
        .sheet(isPresented: $vegg.visLeggTil) { LeggTilArk(innhold: innhold).environmentObject(store).environmentObject(MacData.shared) }
        .fullScreenCover(item: $full) { f in
            FullFlis(flis: f) { innhold(f) }.environmentObject(store).environmentObject(MacData.shared)
        }
        .onChange(of: vegg.oppsett) { runde += 1; full = nil }
        .onChange(of: nærhet.besøk) { full = nil }
        .task { await BildeForrad.hent(vegg.alleBildefliser) }
        .animation(roligere ? .easeInOut : .spring, value: vegg.oppsett)
        // Oppsettet bytter av seg selv, men aldri midt i en redigering
        .onChange(of: nærhet.nær, initial: true) { følgNærhet() }
        .onChange(of: vegg.rediger) { følgNærhet() }
        .onChange(of: vegg.profil) { følgNærhet() }
        .onChange(of: vegg.oppsett, initial: true) { vegg.fjernProfilflis() }
    }

    private func følgNærhet() {
        if !vegg.rediger && valgt == nil { vegg.oppsett = nærhet.nær && vegg.profil == "Tor" ? .nær : .borte }
    }

    /// Flisa i fullskjerm. Ikke vist nå (Tor 27.12.2026 kl. 20.37: «bare fjern ikonet for nå»)
    private func fullKnapp(_ f: VeggFlis) -> some View {
        Button {
            var stor = f; stor.x = 0; stor.y = 0; stor.b = 3; stor.h = 4
            full = stor
        } label: {
            Image(systemName: "arrow.up.left.and.arrow.down.right")
                .font(.caption.weight(.bold))
                .frame(width: 28, height: 28)
                .background(.thinMaterial, in: .circle)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Vis \(f.type.navn) i fullskjerm")
    }

    private func rundKnapp(_ symbol: String, _ navn: String, _ gjør: @escaping () -> Void) -> some View {
        Button(action: gjør) {
            Image(systemName: symbol)
                .font(.headline.weight(.bold))
                .foregroundStyle(.primary)
                .frame(width: 34, height: 34)
                .background(.regularMaterial, in: .circle)
                .shadow(radius: 2)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(navn)
    }

    /// Minus oppe til venstre, rediger oppe til høyre, stil nede til venstre, dra-hjørne nede til høyre (Tor 27.12.2026)
    private func redigerLag(_ f: VeggFlis, cb: CGFloat, ch: CGFloat) -> some View {
        Button { if f.type.harInnstillinger { valgt = f.type } } label: { Color.clear.contentShape(.rect) }
            .buttonStyle(.plain)
            .accessibilityLabel(f.type.navn)
            .highPriorityGesture(DragGesture(minimumDistance: 8, coordinateSpace: .global)
                .onChanged { dra = (f.type, veggmål($0.translation)) }
                .onEnded { v in
                    dra = nil
                    guard !f.full else { return }
                    var ny = f
                    let t = veggmål(v.translation)
                    ny.x += Int((t.width / (cb + luft)).rounded())
                    ny.y += Int((t.height / (ch + luft)).rounded())
                    vegg.sett(ny)
                })
            .overlay(alignment: .topLeading) { rundKnapp("minus", "Fjern \(f.type.navn)") { vegg.taBort(f.type) }.padding(4) }
            .overlay(alignment: .topTrailing) {
                if f.type.harInnstillinger { rundKnapp("pencil", "Rediger \(f.type.navn)") { valgt = f.type }.padding(4) }
            }
            .overlay(alignment: .bottomLeading) {
                if f.harStiler {
                    rundKnapp(f.tradisjonell ? "paintpalette" : "paintpalette.fill",
                              f.tradisjonell ? "Bytt til livlig" : "Bytt til tradisjonell") {
                        if let i = vegg.fliser.firstIndex(where: { $0.type == f.type }) {
                            vegg.fliser[i].utseende = f.tradisjonell ? "livlig" : "tradisjonell"
                        }
                    }
                    .padding(4)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                UnevenRoundedRectangle(bottomTrailingRadius: 22)
                    .trim(from: 0, to: 0.25)
                    .stroke(Color.secondary, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .frame(width: 44, height: 44)
                    .padding(6)
                    .contentShape(.rect)
                    .highPriorityGesture(DragGesture(minimumDistance: 4, coordinateSpace: .global)
                        .onChanged { v in
                            let str = nærmeste(f, veggmål(v.translation), cb: cb, ch: ch)
                            if strekk?.str != str { strekk = (f.type, str) }
                        }
                        .onEnded { v in
                            strekk = nil
                            var ny = f
                            (ny.b, ny.h) = nærmeste(f, veggmål(v.translation), cb: cb, ch: ch).mål
                            vegg.sett(ny)
                        })
                    .accessibilityHidden(true)
            }
    }

    private func veggmål(_ t: CGSize) -> CGSize { CGSize(width: t.width / skala, height: t.height / skala) }

    private func nærmeste(_ f: VeggFlis, _ t: CGSize, cb: CGFloat, ch: CGFloat) -> FlisStr {
        let b = CGFloat(f.b) + t.width / (cb + luft), h = CGFloat(f.h) + t.height / (ch + luft)
        func avstand(_ s: FlisStr) -> CGFloat { abs(CGFloat(s.mål.b) - b) + abs(CGFloat(s.mål.h) - h) }
        return FlisStr.allCases.min { avstand($0) < avstand($1) } ?? .medium
    }

    private func omriss(_ s: FlisStr, cb: CGFloat, ch: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 28)
            .strokeBorder(Color.accentColor, lineWidth: 3)
            .frame(width: cb * CGFloat(s.mål.b) + luft * CGFloat(s.mål.b - 1), height: ch * CGFloat(s.mål.h) + luft * CGFloat(s.mål.h - 1))
            .allowsHitTesting(false)
    }

}

/// Vuggingen fra hjemskjermen. Bare den ferdige flisa vris; innholdet tegnes ikke på nytt.
/// Gjentas bare mens `på` er sann – en «repeatForever»-animasjon stoppet aldri (feil 27.12.2026).
struct Vugging: ViewModifier {
    var på: Bool
    var grader: Double

    func body(content: Content) -> some View {
        content.keyframeAnimator(initialValue: 0.0, repeating: på) { flis, vinkel in
            // Stoppes vuggingen midt i en runde, ble flisa stående skjevt
            flis.rotationEffect(.degrees(på ? vinkel : 0))
        } keyframes: { _ in
            CubicKeyframe(grader, duration: 0.07)
            CubicKeyframe(-grader, duration: 0.14)
            CubicKeyframe(0, duration: 0.07)
        }
    }
}

/// Siden bak blyanten. Den samme på den vanlige veggen og i React Native-veggen (RNBro.flisvalg).
struct FlisInnstillinger: View {
    let type: FlisType
    @Binding var flis: VeggFlis?
    /// nil: flisa står i en Smartflis og tas bort der
    var taBort: (() -> Void)?
    @ObservedObject private var kalendere = VeggKalender.shared.lager
    @ObservedObject private var nærhet = Naerhet.shared
    @Environment(\.dismiss) private var dismiss

    private func felt<V>(_ sti: WritableKeyPath<VeggFlis, V?>, _ standard: V) -> Binding<V> {
        Binding(get: { flis?[keyPath: sti] ?? standard },
                set: { flis?[keyPath: sti] = $0 })
    }

    var body: some View {
        NavigationStack {
            Form {
                switch type {
                case .kalender, .prikkalender:
                    Section("Kalendere") {
                        ForEach(kalendere.calendars.filter { RNBro.shared.paaVeggen($0) }) { k in
                            Toggle(k.name, isOn: Binding(
                                get: { !(flis?.skjulte ?? []).contains(k.id) },
                                set: { på in
                                    var s = Set(flis?.skjulte ?? [])
                                    if på { s.remove(k.id) } else { s.insert(k.id) }
                                    felt(\.skjulte, []).wrappedValue = Array(s)
                                }))
                        }
                    }
                case .brev:
                    Section("Antall e-poster") {
                        Picker("Antall e-poster", selection: felt(\.antall, 5)) {
                            ForEach([3, 4, 5, 6, 8, 10], id: \.self) { Text("\($0)").tag($0) }
                        }
                        .pickerStyle(.segmented)
                    }
                case .jobb:
                    Section("Sluttid") {
                        Picker("Sluttid", selection: felt(\.sluttid, "nederst")) {
                            Text("Nederst").tag("nederst")
                            Text("Skjul").tag("skjul")
                            Text("På samme linje").tag("linje")
                        }
                        .pickerStyle(.segmented)
                    }
                case .smart: SmartValg(oppsett: felt(\.smart, .standard), inne: felt(\.inne, []))
                case .smarthus: SmarthusRekkefolge(poster: felt(\.poster, SmarthusFlisInnhold.standard))
                case .gjoremal:
                    Section { Toggle("Bare husarbeid og hjemmeoppgaver", isOn: felt(\.bareHus, false)) }
                case .bilder:
                    BilderValg(kilde: felt(\.kilde, "ipad"), album: felt(\.album, ""), sekunder: felt(\.sekunder, 20), tilfeldig: felt(\.tilfeldig, true))
                case .sparemal: SparemalValg(skjulte: felt(\.skjulte, []), visning: felt(\.visning, "prosent"))
                case .formue:
                    Section("Periode") {
                        Picker("Periode", selection: felt(\.maneder, 12)) {
                            ForEach([6, 12, 24], id: \.self) { Text("\($0) måneder").tag($0) }
                        }
                        .pickerStyle(.segmented)
                    }
                case .budsjett: BudsjettValg(poster: felt(\.poster, VeggBudsjett.standard), visning: felt(\.visning, "igjen"))
                case .tomtfor: TomtForValg(varer: felt(\.poster, TomtFor.standard))
                default: EmptyView()
                }
                if type == .sparemal || type == .formue || type == .budsjett {
                    Section("Utseende") {
                        Picker("Utseende", selection: felt(\.stil, "stor")) {
                            Text("Stort").tag("stor")
                            Text("Kompakt").tag("kompakt")
                        }
                        .pickerStyle(.segmented)
                    }
                }
                if type != .smart {
                    Section {
                        if type.harTittel { Toggle("Vis tittel", isOn: felt(\.visTittel, true)) }
                        Picker("Når veggen er låst", selection: Binding(get: { flis?.låsValg ?? .skjul }, set: { flis?.laast = $0.rawValue })) {
                            ForEach(Låst.allCases, id: \.self) { Text($0.navn).tag($0) }
                        }
                        .disabled(!nærhet.nær)
                    } footer: {
                        Text(nærhet.nær ? "Gjelder også når Besøk er på." : "Lås opp veggen for å endre hva som vises når den er låst.")
                    }
                }
                if let taBort {
                    Section { Button("Ta bort fra veggen", role: .destructive) { dismiss(); taBort() } }
                }
            }
            .navigationTitle(type.navn)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Ferdig") { dismiss() } } }
        }
    }
}
