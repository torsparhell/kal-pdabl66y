import Foundation

/// Alt appen viser, hentet med RPC-en `regnskap_data()` (kopier av Fiken som hentes hver time i Supabase).
struct RegnskapData: Codable {
    var hentet: String?
    var bank: [Bankkonto]
    var a_betale: [ABetale]
    var utestaende: [Utestaende]
    var innboks: [Bilag]
    var monstre: [Leverandormonster]
    var kontoer: [Konto]
    var kontakter: [Kontakt]
    var salg: [Faktura]
    var epost: [Epost]
    var laering: [Laering]?

    static let tom = RegnskapData(hentet: nil, bank: [], a_betale: [], utestaende: [], innboks: [], monstre: [],
                                  kontoer: [], kontakter: [], salg: [], epost: [], laering: [])
}

struct Bankkonto: Codable, Identifiable, Hashable {
    var navn: String?
    var kontokode: String
    var kontonr: String?
    var avstemt_saldo: Double?
    var avstemt_dato: String?
    var id: String { kontokode }
}

struct ABetale: Codable, Identifiable, Hashable {
    var purchase_id: Int
    var nummer: String?
    var leverandor: String?
    var belop: Double?
    var dato: String?
    var forfall: String?
    var dager_til_forfall: Int?
    var beskrivelse: String?
    var linjer: [ABetaleLinje]?
    var kid: String?
    var type: String?
    var bilag: [FilRef]?
    var id: Int { purchase_id }
}

struct ABetaleLinje: Codable, Hashable {
    var tekst: String?
    var konto: String?
    var belop: Double?
}

/// Et bilag som ligger i Fiken (åpnes med Fiken-innloggingen)
struct FilRef: Codable, Hashable {
    var navn: String?
    var sti: String
}

/// Det appen har lært av hvordan Tor registrerer (org.nr., mottaker, ord → konto)
struct Laering: Codable, Hashable {
    var nokkel: String
    var konto: String
    var tekst: String?
    var antall: Int
}

struct Utestaende: Codable, Identifiable, Hashable {
    var invoice_id: Int
    var fakturanr: Int?
    var kunde: String?
    var belop: Double?
    var utstedt: String?
    var forfall: String?
    var dager_forfalt: Int?
    var tekst: String?
    /// Det som faktisk gjenstår (kan være mindre enn beløpet etter delbetaling eller kreditering)
    var rest: Double?
    var kid: String?
    var sale_id: Int?
    var kunde_id: Int?
    var epost: String?
    var orgnr: String?
    /// Datoene fakturaen er sendt (første = opprinnelig, resten = påminnelser/ny sending)
    var sendt: [String]?
    var linjer: [String]?
    var bilag: [FilRef]?
    var tidligere: Tidligere?
    var id: Int { invoice_id }

    /// Hvordan kunden har betalt tidligere fakturaer
    struct Tidligere: Codable, Hashable {
        var antall: Int
        var betalt: Int
        var snitt_dager: Double?
    }

    var igjen: Double { rest ?? belop ?? 0 }
    var forfalt: Bool { (dager_forfalt ?? 0) > 0 }
    /// Hva fakturaen gjelder, kort
    var gjelder: String {
        if let l = linjer?.compactMap({ $0 }).filter({ !$0.isEmpty }), !l.isEmpty { return l.joined(separator: ", ") }
        return tekst ?? ""
    }
}

/// Bilag uten betaling fra foreningens kontoer (public.regnskap_uten_betaling, fylt av regnskap_koble() hver time).
/// type «utlegg» = noen har betalt selv (privat kort/utlegg), «regning» = ubetalt regning med forfall.
struct UtenBetaling: Codable, Hashable {
    var belop: Double
    var dato: String
    var person: String?
    var kontakt_id: Int?
    var grunn: String?
    var type: String?
    var erRegning: Bool { type == "regning" }
    var fornavn: String? { person?.split(separator: " ").first.map(String.init) }
}

/// Hvor et bilag i Fiken-innboksen kom fra (Tor 12.12.2026: «Jeg må se kilde. Altså hvor og når kom den til meg»).
/// Fikens egne opplysninger (EPOST/WEB/APP/API, når, av hvem) + e-posten med samme fil i Tors postkasser.
struct InnboksKilde: Codable, Hashable {
    var hvordan: String?
    var opprettet: String?
    var av: String?
    var av_epost: String?
    var fra_epost: String?
    var fra_navn: String?
    var emne: String?
    var epost: Opprinnelig?

    struct Opprinnelig: Codable, Hashable {
        var konto: String?
        var dato: String?
        var fra: String?
        var fra_navn: String?
        var emne: String?
    }

    // Formaterne lages én gang, ikke per rad og tegning (kodegjennomgangen 21.12.2026)
    nonisolated(unsafe) private static let isoMedBrokdel: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]; return f
    }()
    nonisolated(unsafe) private static let isoUtenBrokdel: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime]; return f
    }()
    nonisolated(unsafe) private static let tidFormat: DateFormatter = {
        let u = DateFormatter()
        u.locale = Locale(identifier: "nb_NO")
        u.timeZone = TimeZone(identifier: "Europe/Oslo")
        u.dateFormat = "d.M.yyyy 'kl.' HH:mm"
        return u
    }()

    /// «9.10.2026 kl. 15:44» – året står alltid, så gamle bilag synes (Tor 11.12.2026)
    static func tid(_ iso: String?) -> String {
        guard let iso else { return "" }
        var d = Self.isoMedBrokdel.date(from: iso)
        if d == nil { d = Self.isoUtenBrokdel.date(from: iso) }
        guard let d else { return String(iso.prefix(10)) }
        return Self.tidFormat.string(from: d)
    }

    private var avDeg: Bool { (av_epost ?? "").hasPrefix("kasserer") }

    /// Linje 1: hvordan og når bilaget kom inn i Fiken
    var inn: String {
        let naar = Self.tid(opprettet)
        switch hvordan {
        case "EPOST":
            let fra = fra_navn ?? fra_epost ?? "ukjent avsender"
            return "Kom på e-post til Fiken fra \(fra) \(naar)" + (emne.map { " – «\($0)»" } ?? "")
        case "WEB": return "Lastet opp på Fiken-nettsiden \(naar)" + (avDeg ? " av deg" : av.map { " av \($0)" } ?? "")
        case "APP": return "Lastet opp med Fiken-appen \(naar)" + (avDeg ? " av deg" : av.map { " av \($0)" } ?? "")
        case "API": return "Lagt inn av Regnskap eller Claude \(naar)"
        default: return "Kom til Fiken \(naar)"
        }
    }

    /// Linje 2: e-posten filen opprinnelig kom med – eller at den ikke ble funnet når den ble lastet opp for hånd
    var opprinnelig: String? {
        if let e = epost {
            let fra = e.fra_navn ?? e.fra ?? "ukjent"
            let til = e.konto.map { " til \($0)" } ?? ""
            return "Opprinnelig: e-post fra \(fra)\(til) \(Self.tid(e.dato))" + (e.emne.map { " – «\($0)»" } ?? "")
        }
        return hvordan == "WEB" ? "Fant ikke e-posten den kom med – kan ha kommet i en melding eller fra en annen e-post" : nil
    }

    var linjer: [String] { [inn, opprinnelig].compactMap { $0 } }

    /// Kort utgave for rader (gjennomgang 21.12.2026, ingen grå tekstvegg): hvem i fet, når, uten e-postemnet.
    /// Hele teksten (`linjer`) står der bilaget åpnes.
    var korte: [KildeKort] {
        var ut: [KildeKort] = []
        let naar = Self.tid(opprettet)
        switch hvordan {
        case "EPOST": ut.append(.init(foran: "E-post til Fiken fra", hvem: fra_navn ?? fra_epost ?? "ukjent", naar: naar))
        case "WEB": ut.append(.init(foran: "Lastet opp i Fiken", hvem: avDeg ? "av deg" : (av ?? ""), naar: naar))
        case "APP": ut.append(.init(foran: "Fiken-appen", hvem: avDeg ? "av deg" : (av ?? ""), naar: naar))
        case "API": ut.append(.init(foran: "Lagt inn av", hvem: "Regnskap/Claude", naar: naar))
        default: ut.append(.init(foran: "Kom til Fiken", hvem: "", naar: naar))
        }
        if let e = epost { ut.append(.init(foran: "Opprinnelig fra", hvem: e.fra_navn ?? e.fra ?? "ukjent", naar: Self.tid(e.dato))) }
        return ut
    }
}

/// Én kort kildelinje i en rad: «E-post fra **Navn** 12.12 kl. 14.03»
struct KildeKort: Hashable {
    var foran: String
    var hvem: String
    var naar: String
}

/// Et ubrukt bilag i Fiken-innboksen
struct Bilag: Codable, Identifiable, Hashable {
    var document_id: Int
    var navn: String?
    var beskrivelse: String?
    var filnavn: String?
    var opprettet: String?
    /// Kort forklaring på hvorfor bilaget ligger i innboksen (regnskap_innboks_forklaring, Tor 8.12.2026)
    var forklaring: String?
    /// Kjøpet bilaget bare skal festes på som ekstra vedlegg (regnskap_innboks_forklaring.fest_kjop_id, Tor 8.12.2026)
    var fest_kjop: FestKjop?
    /// Beløpet Tor har bekreftet eller rettet med den grønne rammen (regnskap_innboks_forklaring.belop, Regnskap 0.61)
    var belop: Double?
    /// Banklinja den felles koblingen på serveren fant (regnskap_kobling, Regnskap 0.83) – også innbetalinger/returer
    var bank_linje: Int?
    /// Ingen betaling fra foreningens kontoer (regnskap_uten_betaling, Tor 12.12.2026): utlegg, privat kort eller ubetalt regning
    var uten_betaling: UtenBetaling?
    /// Hvor og når bilaget kom til Fiken, og e-posten det opprinnelig kom med (regnskap_innboks_kilde_json, Tor 12.12.2026)
    var kilde_info: InnboksKilde?
    var id: Int { document_id }
    /// Navnet Tor har gitt bilaget i Regnskap, ellers Fikens navn
    var tittel: String { lokaltNavn ?? fikensNavn }
    var fikensNavn: String { [navn, filnavn].compactMap { $0 }.first { !$0.isEmpty } ?? "Bilag \(document_id)" }

    /// Tor 10.12.2026: bilag i innboksen kan få et eget navn som bare gjelder i Regnskap på denne telefonen.
    /// Fiken-API-et kan ikke endre innboksbilag, så navnet i Fiken står som før.
    static let lokaleNavnNokkel = "bilagsnavn-v1"
    static var lokaleNavn: [String: String] {
        (UserDefaults.standard.dictionary(forKey: lokaleNavnNokkel) as? [String: String]) ?? [:]
    }
    var lokaltNavn: String? { Self.lokaleNavn[String(document_id)] }
    /// Tomt navn eller samme som Fikens = tilbake til Fikens navn
    func settLokaltNavn(_ nytt: String) {
        var alle = Self.lokaleNavn
        let t = nytt.trimmingCharacters(in: .whitespacesAndNewlines)
        alle[String(document_id)] = (t.isEmpty || t == fikensNavn) ? nil : t
        UserDefaults.standard.set(alle, forKey: Self.lokaleNavnNokkel)
    }
}

/// Et ført kjøp et innboksbilag skal festes på
struct FestKjop: Codable, Hashable {
    var id: Int
    var dato: String?
    var tekst: String?
    var belop: Double?
    /// true = id er en ført postering i Fiken som ikke er et kjøp (innbetaling, fri føring – journalEntryId).
    /// Tor 10.12.2026: kontingenten fra forbundet var ført, men bilaget ble liggende i Innboks (Regnskap 0.81)
    var bilag: Bool?
}

/// Hva som pleier å bokføres for en leverandør (fra kjøpene de siste 18 månedene)
struct Leverandormonster: Codable, Identifiable, Hashable {
    var leverandor: String
    var kontakt_id: Int?
    var orgnr: String?
    var antall: Int
    var siste_dato: String?
    var konto: String?
    var mva: String?
    var siste_tekst: String?
    var typisk_belop: Double?
    var min_belop: Double?
    var max_belop: Double?
    var id: String { leverandor }
}

struct Konto: Codable, Identifiable, Hashable {
    var kode: String
    var navn: String?
    var id: String { kode }
    var visning: String { "\(kode) \(navn ?? "")" }
}

struct Kontakt: Codable, Identifiable, Hashable {
    var id: Int
    var navn: String
    var orgnr: String?
    var epost: String?
    var kunde: Bool
    var leverandor: Bool
    /// Kontonummeret Fiken har på leverandøren (bare sifre) – sammenlignes med fakturaen før Tor betaler
    var kontonr: String? = nil
}

struct Faktura: Codable, Identifiable, Hashable {
    var id: Int
    var nr: Int?
    var kunde: String?
    var kunde_id: Int?
    var kunde_epost: String?
    var utstedt: String?
    var forfall: String?
    var belop: Double?
    var netto: Double?
    var tekst: String?
    var oppgjort: Bool?
    var deres_ref: String?
    var var_ref: String?
    var ordre_ref: String?
    var sendt_via: String?
    var linjer: [Fakturalinje]
}

struct Fakturalinje: Codable, Hashable {
    var tekst: String?
    var antall: Double?
    var enhetspris: Double?
    var netto: Double?
    var mva: String?
    var konto: String?
    var produkt_id: Int?
}

struct Epost: Codable, Identifiable, Hashable {
    var id: String
    var dato: String?
    var fra_navn: String?
    var fra: String?
    var emne: String?
    var utdrag: String?
    var vedlegg: [EpostVedlegg]?
    var avsender: String { fra_navn?.isEmpty == false ? fra_navn! : (fra ?? "Ukjent") }
    /// Vedlegg som ennå ikke er sendt til Fiken eller bokført
    var ubehandlede: [EpostVedlegg] { (vedlegg ?? []).filter { $0.sendt == nil && $0.erBilag } }
}

struct EpostVedlegg: Codable, Identifiable, Hashable {
    var id: Int
    var filnavn: String?
    var mime: String?
    var storrelse: Int?
    var tekst: String?
    var sendt: String?
    /// false: den daglige gjennomgangen har ikke vurdert om vedlegget hører til regnskapet ennå (Tor 16.12.2026)
    var vurdert: Bool?
    var erBilag: Bool {
        let n = (filnavn ?? "").lowercased()
        let m = (mime ?? "").lowercased()
        return m.hasPrefix("application/pdf") || m.hasPrefix("image/") || n.hasSuffix(".pdf") || n.hasSuffix(".xml")
            || n.hasSuffix(".jpg") || n.hasSuffix(".jpeg") || n.hasSuffix(".png")
    }
}

/// MVA-typene i Fiken, med norske navn
enum MVA: String, CaseIterable, Identifiable {
    case NONE, HIGH, MEDIUM, LOW, EXEMPT, OUTSIDE
    var id: String { rawValue }
    var navn: String {
        switch self {
        case .NONE: "Ingen mva"
        case .HIGH: "25 %"
        case .MEDIUM: "15 % (mat)"
        case .LOW: "12 %"
        case .EXEMPT: "Fritatt"
        case .OUTSIDE: "Utenfor mva-loven"
        }
    }
    static func navn(_ s: String?) -> String { MVA(rawValue: s ?? "NONE")?.navn ?? (s ?? "") }
}

// Flyttet hit fra Superforing.swift og Soknad.swift (7.12.2026), så Store og føringssiden kan deles med Brev

/// En banklinje i Superføring
/// Kortkjøp i utenlandsk valuta: banken skriver originalbeløpet i teksten («VISA VARE *0443 01.12 EUR 124.10 GOOGLE …»).
/// Fakturaen står i den valutaen (124,10 €), så bilag må sammenlignes med den – ikke med kronebeløpet (Tor 8.12.2026:
/// Google Workspace ble aldri «klar» fordi appen bare sammenlignet 1 362,40 kr med 124,10 €).
extension Banklinje {
    var valutaBelop: (kode: String, belop: Double)? {
        let re = #/\b(EUR|USD|GBP|SEK|DKK|CHF)\s+(\d{1,7}[.,]\d{2})\b/#
        guard let m = tekst.firstMatch(of: re),
              let b = Double(String(m.2).replacingOccurrences(of: ",", with: ".")) else { return nil }
        return (String(m.1), b)
    }
    /// Valutategnene et bilag i samme valuta inneholder
    static func valutaTegn(_ kode: String) -> [String] {
        switch kode { case "EUR": ["EUR", "€"]; case "USD": ["USD", "$"]; case "GBP": ["GBP", "£"]; default: [kode] }
    }
}

struct Banklinje: Identifiable, Hashable {
    let id: Int
    let tittel: String
    let tekst: String
    let dato: String
    /// Fikens besteBelop: for kortkjøp i valuta er dette valutabeløpet (EUR 121,85), ikke kronene
    let belop: Double
    /// Kronebeløpet banken trakk (Fikens linjeBelop). Det er dette som vises med «kr» (Tor 13.12.2026:
    /// Google Workspace sto som «−121,85 kr» øverst, mens banken trakk 1 290,16 kr)
    let kroner: Double
    var ignorert: Bool
    let mottaker: String?
    let linjetype: String

    init(_ j: J) {
        id = j["id"].i ?? 0
        tittel = j["tittel"].s ?? ""
        tekst = j["tekst"].s ?? ""
        dato = j["besteDato"].s ?? j["dato"].s ?? ""
        belop = j["besteBelop"].d ?? j["linjeBelop"].d ?? 0
        kroner = j["linjeBelop"].d ?? j["besteBelop"].d ?? 0
        ignorert = j["ignorert"].b
        mottaker = j["motpartInfo"]["tekst"].s
        linjetype = j["linjetype"].s ?? "overforing"
    }
}

struct Bankkontovalg: Identifiable, Hashable {
    let id: Int
    let navn: String
    let kontokode: String
    let nye: Int
}

/// En e-post Brev har sendt til Fiken som søknad (RPC `regnskap_soknader`)
struct Soknad: Codable, Identifiable, Hashable {
    var message_id: String
    var epost_id: String?
    var emne: String?
    var person: String?
    var filnavn: [String]
    var sendt_at: String?
    var dato: String?
    var belop: Double?
    var id: String { message_id }
    var tittel: String { person?.isEmpty == false ? person! : (emne ?? "Søknad") }
}

