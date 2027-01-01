import Foundation

// Det tjenesten på PC-en forteller (GET /api/tilstand og /api/hendelser). Ukjente felt og verdier skal aldri stoppe appen:
// tjenesten oppdateres oftere enn appen.

extension KeyedDecodingContainer {
    func verdi<T: Decodable>(_ k: Key, _ ellers: T) -> T { ((try? decodeIfPresent(T.self, forKey: k)) ?? nil) ?? ellers }
    func valgfri<T: Decodable>(_ k: Key, _ type: T.Type = T.self) -> T? { (try? decodeIfPresent(T.self, forKey: k)) ?? nil }
    /// Et ødelagt element hoppes over, resten av lista beholdes
    func liste<T: Decodable>(_ k: Key, _ type: T.Type = T.self) -> [T] {
        (valgfri(k, [Kanskje<T>].self) ?? []).compactMap(\.verdi)
    }
}
private struct Kanskje<T: Decodable>: Decodable {
    let verdi: T?
    init(from d: Decoder) { verdi = try? T(from: d) }
}
private func enumverdi<E: RawRepresentable>(_ d: Decoder, _ ellers: E) -> E where E.RawValue == String {
    guard let s = try? d.singleValueContainer().decode(String.self) else { return ellers }
    return E(rawValue: s) ?? ellers
}

/// En kodejobb Muse holder på med, bestilt fra en samtale
struct Kodejobb: Decodable, Equatable, Sendable, Identifiable {
    struct Milepael: Decodable, Equatable, Sendable { var tid: String; var tekst: String }
    var id: String
    var navn: String
    var samtale: String
    var startet: String
    var steg: Int
    var av: Int
    /// Hvor langt Muse er i sin egen plan, 0–1. Fyller stykket den holder på med
    var andel: Double?
    var gaar: Bool
    var feil: Bool
    var milepaler: [Milepael]
    /// Muse holder på nå (ferdig og til kontroll teller ikke)
    var arbeider: Bool { gaar && !feil && steg < 4 }
}

struct Tilstand: Decodable, Equatable, Sendable {
    var kodejobber: [Kodejobb] = []
    var gpu = Minne()
    var ram = Minne()
    var lastet: [LastetModell] = []
    var modeller: [Modell] = []
    var ko: [Koelement] = []
    /// Eldste først
    var logg: [Logglinje] = []
    var feil: Tjenestefeil?
    var innstillinger = Innstillinger()
    /// Flere modeller som lastes etter tur
    var flere: Flere?
    /// Tjenesten kan prøve og laste flere sammen. Eldre utgaver sender ikke feltet `flere`.
    var kanFlere = false
    /// Tjenesten kan søke på nettet
    var harNett = false
    /// Tjenesten skriver svaret ferdig selv om appen legges bort
    var kanFortsette = false
    /// En bildemodell (på Mac-en) kan lese bildet for modeller som ikke ser selv. nil: tjenesten har ikke dette.
    var bildehjelper: Bildehjelper?
    /// Tjenesten velger selv modell og maskin (POST /api/velg)
    var kanVelge = false
    /// En ny utgave ligger klar på PC-en og tas i bruk ved omstart
    var nyUtgave = false
    /// Usensurerte modeller som ber om å få lese en nettside. Bare i minnet: adressen skal aldri til disk eller feillogg.
    var nettforespoersler: [Nettforespoersel] = []
    /// Sunshine/Vibepollo og Parsec
    var strom: Stromtilstand?
    /// PC-en kan sende varsler til appen. nil: eldre tjeneste.
    var varsler: Varselstatus?
    /// Åpne inkognitosamtaler på PC-en, med utgavenummer. Ingen tekst. Tom hos en eldre tjeneste.
    var inkStand: [Inkstand] = []
    /// Øker når en vanlig samtale endres på PC-en
    var samtalerStand: Int?
    /// Domener som leses uten å spørre. nil: eldre tjeneste.
    var nettsteder: [String]?

    enum N: String, CodingKey { case gpu, ram, lastet, modeller, ko, logg, feil, innstillinger, flere, nett, kanFortsette, bildehjelper, kanVelge, nyVersjon, kodejobber, nettforespoersler, strom, varsler, inkStand, samtalerStand, nettsteder }
    init() {}
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: N.self)
        // Uten lista over modeller er det ikke Lokal KI som svarer
        guard c.contains(.modeller) else { throw DecodingError.keyNotFound(N.modeller, .init(codingPath: [], debugDescription: "ikke Lokal KI")) }
        gpu = c.verdi(.gpu, Minne()); ram = c.verdi(.ram, Minne())
        kodejobber = c.liste(.kodejobber)
        nettsteder = c.valgfri(.nettsteder)
        nettforespoersler = c.liste(.nettforespoersler)
        strom = c.valgfri(.strom); varsler = c.valgfri(.varsler)
        inkStand = c.liste(.inkStand); samtalerStand = c.valgfri(.samtalerStand)
        lastet = c.liste(.lastet); modeller = c.liste(.modeller); ko = c.liste(.ko); logg = c.liste(.logg)
        feil = c.valgfri(.feil); innstillinger = c.verdi(.innstillinger, Innstillinger())
        kanFlere = c.contains(.flere); flere = c.valgfri(.flere)
        kanFortsette = c.verdi(.kanFortsette, false)
        bildehjelper = c.valgfri(.bildehjelper)
        kanVelge = c.verdi(.kanVelge, false)
        nyUtgave = c.contains(.nyVersjon) && (try? c.decodeNil(forKey: .nyVersjon)) == false
        harNett = c.contains(.nett) && (try? c.decodeNil(forKey: .nett)) == false
    }

    func modell(_ id: String) -> Modell? { modeller.first { $0.id == id } }
    func lastet(_ id: String) -> LastetModell? { lastet.first { $0.id == id } }
    func navn(_ id: String) -> String { modell(id)?.navn ?? lastet(id)?.navn ?? id }
}

struct Inkstand: Decodable, Equatable, Sendable { var id: String; var rev: Int; var tegn: Int; var aktiv: Bool }
struct Stromtilstand: Decodable, Equatable, Sendable { var navn: String; var tilkoblet: Bool?; var siden: String? }
struct Varselstatus: Decodable, Equatable, Sendable { var klar: Bool }

struct Nettforespoersel: Decodable, Equatable, Sendable {
    var id: String
    var samtale: String
    var url: String
    /// Domenet han kan godkjenne helt. Mangler for uvanlig lange adresser og hos en eldre tjeneste.
    var domene: String?
    /// Domenet er godkjent, men adressen er så lang at den spør likevel
    var lang: Bool?

    /// Adressen delt så verten kan vises tydelig. Alt vises; usynlige styretegn vises som koder.
    var deler: (foran: String, vert: String, bak: String) {
        let ren = url.unicodeScalars.map { s -> String in
            switch s.properties.generalCategory {
            case .control, .format, .lineSeparator, .paragraphSeparator, .spaceSeparator: String(s).utf8.map { String(format: "%%%02X", $0) }.joined()
            default: String(s)
            }
        }.joined()
        guard let skjema = ren.range(of: "://") else { return ("", "", ren) }
        let slutt = ren[skjema.upperBound...].firstIndex { "/?#\\".contains($0) } ?? ren.endIndex
        var start = skjema.upperBound
        if let krull = ren[start..<slutt].lastIndex(of: "@") { start = ren.index(after: krull) }
        let port = ren[start..<slutt].lastIndex(of: ":") ?? slutt
        return (String(ren[..<start]), String(ren[start..<port]), String(ren[port...]))
    }
}

struct Bildehjelper: Decodable, Equatable, Sendable { var klar: Bool }

struct Flere: Decodable, Equatable, Sendable {
    var gaar: Bool, steg: String, id: String?, ferdig: [String], igjen: [String]
    enum N: String, CodingKey { case gaar, steg, id, ferdig, igjen }
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: N.self)
        gaar = c.verdi(.gaar, false); steg = c.verdi(.steg, ""); id = c.valgfri(.id); ferdig = c.verdi(.ferdig, []); igjen = c.verdi(.igjen, [])
    }
}

struct Minne: Decodable, Equatable, Sendable {
    var totalt = 0.0, ledig = 0.0
    /// Hvor opptatt skjermkortet er, i prosent. Bare for skjermkortet, og bare fra ny tjeneste.
    var last: Double?
    var deler: [Minnedel] = []
    enum N: String, CodingKey { case totalt, ledig, deler, last }
    init() {}
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: N.self)
        totalt = c.verdi(.totalt, 0); ledig = c.verdi(.ledig, 0); deler = c.liste(.deler); last = c.valgfri(.last)
    }
}

struct Minnedel: Decodable, Equatable, Sendable, Identifiable {
    enum Slag: String, Decodable, Sendable { case modell, bluestacks, annet, windows
        init(from d: Decoder) throws { self = enumverdi(d, .annet) } }
    var type: Slag
    var navn: String
    var gb: Double
    var modell: String?
    var kanLukkes: Bool
    /// «lukker» eller «lukket-seg-ikke»
    var lukking: String?
    var merknad: String?
    var id: String { type.rawValue + "|" + (modell ?? navn) }
    enum N: String, CodingKey { case type, navn, gb, modell = "id", kanLukkes, lukking, merknad }
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: N.self)
        type = c.verdi(.type, .annet); navn = try c.decode(String.self, forKey: .navn); gb = c.verdi(.gb, 0)
        modell = c.valgfri(.modell); kanLukkes = c.verdi(.kanLukkes, false); lukking = c.valgfri(.lukking); merknad = c.valgfri(.merknad)
    }
}

enum Modelltype: String, Decodable, Sendable { case tekst, tale, bilde
    init(from d: Decoder) throws { self = enumverdi(d, .tekst) } }

struct LastetModell: Decodable, Equatable, Sendable, Identifiable {
    enum Status: String, Decodable, Sendable { case laster, klar, svarer, trapper, lasterUt = "laster-ut", ukjent
        init(from d: Decoder) throws { self = enumverdi(d, .ukjent) } }
    var id: String, navn: String
    var type: Modelltype
    var status: Status
    /// 0–1, eller nil når tjenesten ikke vet
    var framdrift: Double?
    var gpuGb: Double, ramGb: Double
    var prosentPaaKort: Double
    var trappetNed: Bool, holdLastet: Bool
    var kontekst: Int?
    var fart: Double?
    var kanFaaMer: Double
    var lastetidSek: Double?
    var bilder: Bool
    /// Kjører på MacBooken. I inkognito bare når PC-en sier `inkognito`.
    var mac = false
    var inkognito = false
    /// Kan ta imot en melding nå
    var erKlar: Bool { status == .klar || status == .svarer }

    enum N: String, CodingKey { case id, navn, type, status, framdrift, gpuGb, ramGb, prosentPaaKort, trappetNed, holdLastet, kontekst, fart, kanFaaMer, lastetidSek, bilder, mac, inkognito }
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: N.self)
        id = try c.decode(String.self, forKey: .id); navn = c.verdi(.navn, id); type = c.verdi(.type, .tekst); status = c.verdi(.status, .ukjent); mac = c.verdi(.mac, false); inkognito = c.verdi(.inkognito, false)
        framdrift = c.valgfri(.framdrift); gpuGb = c.verdi(.gpuGb, 0); ramGb = c.verdi(.ramGb, 0); prosentPaaKort = c.verdi(.prosentPaaKort, 0)
        trappetNed = c.verdi(.trappetNed, false); holdLastet = c.verdi(.holdLastet, false); kontekst = c.valgfri(.kontekst); fart = c.valgfri(.fart)
        kanFaaMer = c.verdi(.kanFaaMer, 0); lastetidSek = c.valgfri(.lastetidSek); bilder = c.verdi(.bilder, false)
    }
}

struct Modell: Decodable, Equatable, Sendable, Identifiable {
    enum Status: String, Decodable, Sendable { case ikkeNedlastet = "ikke-lastet-ned", lasterNed = "laster-ned", nedlastet
        init(from d: Decoder) throws { self = enumverdi(d, .ikkeNedlastet) } }
    enum Passer: String, Decodable, Sendable { case ja, delvis, nei
        init(from d: Decoder) throws { self = enumverdi(d, .nei) } }
    struct Kontekstvalg: Decodable, Equatable, Sendable, Identifiable { var id: String; var tokens: Int; var gb: Double }
    struct Nedlasting: Decodable, Equatable, Sendable {
        var prosent: Double, mbs: Double, steg: String?
        enum N: String, CodingKey { case prosent, mbs, steg }
        init(from d: Decoder) throws { let c = try d.container(keyedBy: N.self); prosent = c.verdi(.prosent, 0); mbs = c.verdi(.mbs, 0); steg = c.valgfri(.steg) }
    }
    var id: String, navn: String
    var type: Modelltype
    var kort: String, anbefaling: String, plass: String
    /// Usensurerte modeller svarer bare i inkognito (Inkognito.swift)
    var bareInkognito: Bool
    /// PC-en kan bruke den i inkognito. Mangler hos en eldre tjeneste.
    var inkognito: Bool
    var gb: Double
    /// Kan lese bilder nå (støtten er lastet ned)
    var kanSeBilder: Bool
    var kontekstvalg: [Kontekstvalg]
    var status: Status
    var nedlasting: Nedlasting?
    var delvisNedlastet: Bool, iPapirkurv: Bool
    var passer: Passer
    /// Modellene som må lastes ut først. Tom = kan legges til ved siden av
    var bytt: [String]
    var byttOpptatt: Bool
    var mangler: Double
    var prosentPaaKort: Double
    var lastetidSek: Double?

    enum N: String, CodingKey { case id, navn, type, kort, anbefaling, plass, gb, bilder, manglerBilder, kontekstvalg, status, nedlasting, delvisNedlastet, iPapirkurv, passer, bytt, byttOpptatt, mangler, prosentPaaKort, lastetidSek, kategori, bareInkognito, inkognito }
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: N.self)
        bareInkognito = c.verdi(.bareInkognito, false) || c.valgfri(.kategori, String.self) == "usensurert"
        inkognito = c.verdi(.inkognito, false)
        id = try c.decode(String.self, forKey: .id); navn = c.verdi(.navn, id); type = c.verdi(.type, .tekst)
        kort = c.verdi(.kort, ""); anbefaling = c.verdi(.anbefaling, ""); plass = c.verdi(.plass, ""); gb = c.verdi(.gb, 0)
        kanSeBilder = c.verdi(.bilder, false) && !c.verdi(.manglerBilder, false)
        kontekstvalg = c.liste(.kontekstvalg); status = c.verdi(.status, .ikkeNedlastet); nedlasting = c.valgfri(.nedlasting)
        delvisNedlastet = c.verdi(.delvisNedlastet, false); iPapirkurv = c.verdi(.iPapirkurv, false)
        passer = c.verdi(.passer, .nei); bytt = c.verdi(.bytt, []); byttOpptatt = c.verdi(.byttOpptatt, false)
        mangler = c.verdi(.mangler, 0); prosentPaaKort = c.verdi(.prosentPaaKort, 0); lastetidSek = c.valgfri(.lastetidSek)
    }
}

struct Koelement: Decodable, Equatable, Sendable, Identifiable {
    var id: String, tittel: String, modell: String?, status: String, ferdig: Int, av: Int, grunn: String?
    enum N: String, CodingKey { case id, tittel, modell, status, ferdig, av, grunn }
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: N.self)
        id = try c.decode(String.self, forKey: .id); tittel = c.verdi(.tittel, ""); modell = c.valgfri(.modell); status = c.verdi(.status, "")
        ferdig = c.verdi(.ferdig, 0); av = c.verdi(.av, 0); grunn = c.valgfri(.grunn)
    }
}

struct Logglinje: Decodable, Equatable, Hashable, Sendable {
    var tid: String, hvem: String, tekst: String
    enum N: String, CodingKey { case tid, hvem, tekst }
    init(from d: Decoder) throws { let c = try d.container(keyedBy: N.self); tid = c.verdi(.tid, ""); hvem = c.verdi(.hvem, "auto"); tekst = c.verdi(.tekst, "") }
    var dato: Date? { Tid.tolk(tid) }
}

struct Innstillinger: Decodable, Equatable, Sendable {
    /// Minutter uten bruk før modellen lastes ut. 0 = aldri
    var utlastMin = 15
    var tilpass = true
    /// Timer etter siste melding før en inkognito-samtale slettes. nil = tjenesten har ikke inkognito
    var inkognitoTimer: Int?
    enum N: String, CodingKey { case utlastMin, tilpass, inkognitoTimer }
    init() {}
    init(from d: Decoder) throws { let c = try d.container(keyedBy: N.self); utlastMin = c.verdi(.utlastMin, 15); tilpass = c.verdi(.tilpass, true); inkognitoTimer = c.valgfri(.inkognitoTimer) }
}

/// Feilen tjenesten selv viser. Handlingen brukes bare når det er en av de to appen kjenner (Motor.provIgjen).
struct Tjenestefeil: Decodable, Equatable, Sendable {
    struct Handling: Decodable, Equatable, Sendable {
        struct Kropp: Decodable, Equatable, Sendable { var id: String?; var kontekst: Int?; var utvalg: Utvalg?
            enum N: String, CodingKey { case id, kontekst, modeller, uten }
            init(from d: Decoder) throws {
                let c = try d.container(keyedBy: N.self)
                id = c.valgfri(.id); kontekst = c.valgfri(.kontekst)
                if c.contains(.modeller) || c.contains(.uten) { utvalg = Utvalg(modeller: c.liste(.modeller), uten: c.verdi(.uten, [])) }
            } }
        var navn: String, sti: String, kropp: Kropp?
    }
    var tjeneste: String, kode: String, tekst: String
    var handling: Handling?
    var bytt: [String]
    enum N: String, CodingKey { case tjeneste, kode, tekst, handling, bytt }
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: N.self)
        tjeneste = c.verdi(.tjeneste, "Lokal KI"); kode = c.verdi(.kode, "UKJENT"); tekst = c.verdi(.tekst, "Tjenesten svarte med en feil.")
        handling = c.valgfri(.handling); bytt = c.verdi(.bytt, [])
    }
}

enum Tid {
    private static let stil = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
    /// Samme form som nettsiden skriver (2026-12-26T22:04:34.491Z), så tidene kan sammenlignes som tekst
    static func naa(_ d: Date = Date()) -> String { d.formatted(stil) }
    static func tolk(_ s: String) -> Date? { (try? stil.parse(s)) ?? (try? Date.ISO8601FormatStyle().parse(s)) }
}

enum Norsk {
    static func liste(_ l: [String]) -> String { l.count < 2 ? l.first ?? "" : l.dropLast().joined(separator: ", ") + " og " + l[l.count - 1] }
    /// «15,9» – høyst én desimal
    static func tall(_ d: Double) -> String { d.formatted(.number.precision(.fractionLength(0...1)).locale(Locale(identifier: "nb_NO"))) }
}
