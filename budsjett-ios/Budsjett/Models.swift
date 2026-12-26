import Foundation

/// Lengste navn på en ny eller omdøpt kategori, så det får plass ved tallkolonnene (Tor 25.12.2026)
let maksKategorinavn = 24

struct Oversikt: Decodable {
    var maned: String
    var klar_til_fordeling: Double
    var inntekt_maned: Double?
    var ukategorisert: Int?
    var ikke_godkjent: Int?
    /// Transaksjonene i «Til gjennomgang», hver talt én gang (en ny uten kategori står både i ikke_godkjent og ukategorisert)
    var til_gjennomgang: Int?
    /// Tallet på innboksen, i sidemenyen på Mac og i widgeten
    var tilGjennomgang: Int { til_gjennomgang ?? (ikke_godkjent ?? 0) + (ukategorisert ?? 0) }
    var grupper: [Gruppe]
    var kontoer: [Konto]
    var pengealder: Int?
    var koblinger: [Kobling]?
    /// Penger noen i husholdningen skylder felles (vises på forsiden og i Plan)
    var til_gode: TilGode?
    var skylder_buffer: TilGode?
    /// Anslagene fra «Framover» som gjelder måneden, med forklaring (Tor 26.12.2026)
    var anslag: [Anslag]?
    struct Anslag: Codable, Hashable { var id: String; var belop: Double; var grunn: String }
    /// Det felles skylder Buffer, bare når det er noe igjen å betale. Feltet over står også når det er betalt ned uten
    /// nett, så «Angre» kan legge beløpet tilbake (kontroll 26.12.2026).
    var skylder: TilGode? { skylder_buffer.flatMap { $0.belop >= 0.5 ? $0 : nil } }
    struct TilGode: Codable, Hashable {
        var navn: String; var kategori_id: String; var belop: Double; var betalt: Double; var fast: Double?
        /// Første måned som teller som tilbakebetaling (bare «skylder Buffer»). nil fra en eldre server: alle måneder.
        var fra: String?
        /// Fordeling i måneden `maned` (ISO) regnes med av serveren
        func gjelder(_ maned: String) -> Bool { fra.map { maned.prefix(7) >= $0.prefix(7) } ?? true }
        /// Det som er igjen når kategorien går fra `gammel` til `ny` fordelt i en måned: bare det utover den faste sparingen teller
        func etter(fordelt gammel: Double, blir ny: Double) -> TilGode {
            var s = self
            let endring = max(0, ny - (fast ?? 0)) - max(0, gammel - (fast ?? 0))
            s.belop = max(0, belop - endring); s.betalt += endring
            return s
        }
    }

    /// Banker der tilgangen er gått ut eller går ut innen sju dager (varselet på iPhone og Mac)
    var bankerSomMaFornyes: [Kobling] { (koblinger ?? []).filter(\.maFornyes) }
}

struct Gruppe: Decodable, Identifiable {
    var id: String
    var navn: String
    var sortering: Int?
    var kategorier: [BudsjettKategori]?
}

struct BudsjettKategori: Decodable, Identifiable, Hashable {
    var id: String
    var navn: String
    var spesial: String?
    var kort_konto_id: String?
    var fordelt: Double
    var aktivitet: Double
    var tilgjengelig: Double
    var kreditt_over: Double?
    var mal_type: String?
    var mal_belop: Double?
    var mal_dato: String?
    var mal_behov: Double?
    /// Snitt brukt per måned de siste 12 månedene (før denne måneden).
    var snitt12: Double?
    var notat: String?

    var harMal: Bool { mal_type != nil && (mal_belop ?? 0) > 0 }
    /// Hvor langt målet er nådd denne måneden (0–1).
    var malFremdrift: Double? {
        guard harMal, let mb = mal_belop, mb > 0 else { return nil }
        switch mal_type {
        case "manedlig": return min(1, max(0, fordelt / mb))
        default: return min(1, max(0, tilgjengelig / mb))
        }
    }

    enum Status { case negativ, kreditt, underfinansiert, ok, null }
    var status: Status {
        if tilgjengelig < -0.004 { return (kreditt_over ?? 0) > 0 && spesial == nil ? .kreditt : .negativ }
        if let b = mal_behov, b > 0.5 { return .underfinansiert }
        if tilgjengelig > 0.004 { return .ok }
        return .null
    }
}

struct Konto: Decodable, Identifiable, Hashable {
    var id: String
    var navn: String
    var type: String
    var pa_budsjett: Bool
    var bank: String?
    var saldo: Double
    var saldo_bank: Double?
    var saldo_tid: String?
    var koblet: Bool?
    var kobling_gyldig_til: String?

    var ikon: String {
        switch type {
        case "kredittkort": return "creditcard"
        case "sparekonto": return "banknote"
        case "lan": return "building.columns"
        case "kontanter": return "dollarsign.circle"
        default: return "wallet.bifold"
        }
    }
    var typeNavn: String { Self.typeNavn(type) }
    /// Kontotypene i den rekkefølgen de velges
    static let typer = ["brukskonto", "sparekonto", "kredittkort", "kontanter", "lan", "annet"]
    static func typeNavn(_ type: String) -> String {
        switch type {
        case "kredittkort": return "Kredittkort"
        case "sparekonto": return "Sparekonto"
        case "lan": return "Lån"
        case "kontanter": return "Kontanter"
        case "annet": return "Annet"
        default: return "Brukskonto"
        }
    }
}

struct Kobling: Decodable, Identifiable, Hashable {
    var id: String
    var aspsp: String
    var status: String
    var gyldig_til: String?
    var sist_synk: String?
    var feil: String?

    var maFornyes: Bool {
        status == "utlopt" || (Fmt.datoFraTid(gyldig_til).map { $0.timeIntervalSinceNow < 7 * 86400 } ?? false)
    }
    /// «Nordea: tilgangen går ut om 5 dager» – samme ord som i varselet (planleggSamtykkevarsler)
    var fornyTekst: String {
        guard status != "utlopt", let slutt = Fmt.datoFraTid(gyldig_til), slutt > Date() else { return "\(aspsp): tilgangen har gått ut" }
        let kal = Calendar.current
        let dager = kal.dateComponents([.day], from: kal.startOfDay(for: Date()), to: kal.startOfDay(for: slutt)).day ?? 0
        return dager <= 0 ? "\(aspsp): tilgangen går ut i dag" : "\(aspsp): tilgangen går ut om \(dager) \(dager == 1 ? "dag" : "dager")"
    }

    /// Status på norsk (iPhone og Mac)
    var statusTekst: String {
        switch status {
        case "aktiv": return "Aktiv"
        case "utlopt": return "Må fornyes"
        case "venter": return "Ikke fullført"
        case "feil": return "Feilet"
        default: return status
        }
    }

    /// Feilen fra siste henting eller kobling, på norsk – aldri rå tekst fra banken (feiljakt gk-budsjett-10).
    var feilTekst: String? {
        guard let f = feil?.trimmingCharacters(in: .whitespacesAndNewlines), !f.isEmpty else { return nil }
        if status == "utlopt" || f.hasPrefix("Enable Banking 401") || f.hasPrefix("Enable Banking 403") {
            return "Banken krever ny innlogging. Forny med BankID."
        }
        if status == "feil" { return "Koblingen ble avbrutt. Prøv igjen." }
        return "Siste henting fra banken feilet. Det prøves igjen ved neste henting."
    }
}

struct Transaksjon: Codable, Identifiable, Hashable {
    var id: String
    var konto_id: String
    var konto: String?
    var dato: String
    var belop: Double
    var motpart: String?
    var tekst: String?
    var notat: String?
    var kategori_id: String?
    var kategori: String?
    var overforing_konto_id: String?
    var overforing_konto: String?
    var godkjent: Bool
    var avstemt: Bool?
    var flagg: String?
    var kilde: String
    var deler: [Del]?
    var forslag: Forslag?
    var detalj: String?
    /// Ført midlertidig på antatte kategorier til fakturaen er gjennomgått (25.12.2026)
    var venter_faktura: Bool?

    var erForslag: Bool { !godkjent && forslag != nil && kategori_id != nil }

    var tittel: String { motpart ?? tekst ?? "Uten navn" }
    var trengerKategori: Bool {
        kategori_id == nil && overforing_konto_id == nil && kilde != "startsaldo" && ((deler ?? []).isEmpty || delUtenKategori)
    }
    /// Delt opp, men minst én del mangler kategori: beløpet teller da ikke i noen kategori
    var delUtenKategori: Bool { (deler ?? []).contains(where: \.manglerKategori) }
    /// Det av beløpet som hører til kategorien: hele, eller delene som står på den
    func belop(iKategori id: String) -> Double {
        guard let deler, !deler.isEmpty else { return belop }
        return deler.filter { $0.kategori_id == id }.reduce(0) { $0 + $1.belop }
    }
    var kategoriTekst: String {
        if let o = overforing_konto { return (belop < 0 ? "Til " : "Fra ") + o }
        if delUtenKategori { return "Del uten kategori" }
        if !(deler ?? []).isEmpty { return "Splittet (\(deler!.count))" }
        if kilde == "startsaldo" && kategori == nil { return "Startsaldo" }
        return kategori ?? "Trenger kategori"
    }
}

/// Claudes forslag til kategori: alternativer og et navn på en mulig ny kategori (undergruppe i Diverse).
struct Forslag: Codable, Hashable {
    struct Alternativ: Codable, Hashable, Identifiable { var id: String; var navn: String }
    var kilde: String?
    var ny_kategori: String?
    var alternativer: [Alternativ]?
}

struct Undergruppe: Decodable, Identifiable, Hashable {
    var detalj: String
    var antall: Int
    var sum: Double
    var snitt_mnd: Double?
    var id: String { detalj }
}
struct UndergruppeListe: Decodable { var undergrupper: [Undergruppe] }

struct Del: Codable, Hashable, Identifiable {
    var delId: String?
    var kategori_id: String?
    var belop: Double
    var notat: String?
    var id = UUID()
    /// Deler på null kroner lagres ikke og trenger ingen kategori
    var manglerKategori: Bool { kategori_id == nil && abs(belop) > 0.004 }
    enum CodingKeys: String, CodingKey { case delId = "id", kategori_id, belop, notat }
}

struct TransaksjonListe: Decodable { var transaksjoner: [Transaksjon] }

struct KategoriInfo: Decodable, Identifiable, Hashable {
    var id: String
    var navn: String
    var gruppe_id: String?
    var gruppe: String?
    var spesial: String?
    var skjult: Bool
    var mal_type: String?
    var mal_belop: Double?
    var mal_dato: String?
    var notat: String?
    var sortering: Int?
}
struct GruppeMedKategorier: Identifiable {
    var gruppe: GruppeInfo
    var kategorier: [KategoriInfo]
    var id: String { gruppe.id }
}
struct GruppeInfo: Decodable, Identifiable, Hashable {
    var id: String
    var navn: String
    var sortering: Int
    var skjult: Bool
}
struct KategoriListe: Decodable { var kategorier: [KategoriInfo]; var grupper: [GruppeInfo] }

struct Bank: Decodable, Identifiable, Hashable {
    var navn: String
    var land: String?
    var logo: String?
    var beta: Bool?
    var maks_dager: Int?
    var id: String { navn }
}
struct BankListe: Decodable { var banker: [Bank] }
struct KobleSvar: Decodable { var url: String }
struct SynkSvar: Decodable { var nye: Int; var koblinger: Int }

struct Regel: Decodable, Identifiable, Hashable {
    var id: String
    var monster: String
    var kategori: String?
}
struct RegelListe: Decodable { var regler: [Regel] }

/// En skjult (lukket) konto – det som trengs for å vise den igjen.
struct SkjultKonto: Decodable, Identifiable, Hashable {
    var id: String
    var navn: String
    var type: String
    var pa_budsjett: Bool
    var bank: String?
}
struct SkjulteKontoerListe: Decodable { var kontoer: [SkjultKonto] }

struct Plan: Decodable {
    struct Snitt: Decodable, Identifiable, Hashable { var id: String; var navn: String; var gruppe: String?; var spesial: String?; var snitt_mnd: Double }
    struct Gjeld: Decodable, Identifiable, Hashable { var id: String; var navn: String; var type: String; var rente: Double?; var saldo: Double }
    struct Mal: Decodable, Identifiable, Hashable {
        var id: String; var navn: String; var type: String; var malbelop: Double?; var dato: String?
        var konto_id: String?; var kategori_id: String?; var manedlig: Double?; var notat: String?; var ferdig: Bool
    }
    var snitt: [Snitt]
    var gjeld: [Gjeld]
    var mal: [Mal]
}

// MARK: - Formatering

enum Fmt {
    static let kr: NumberFormatter = {
        let f = NumberFormatter()
        f.locale = Locale(identifier: "nb_NO")
        f.numberStyle = .currency
        f.currencyCode = "NOK"
        f.maximumFractionDigits = 0
        f.minimumFractionDigits = 0
        // 50 øre rundes bort fra null, som i `kolonne`, så samme saldo står likt på alle skjermene
        f.roundingMode = .halfUp
        return f
    }()
    static let krPresis: NumberFormatter = {
        let f = NumberFormatter()
        f.locale = Locale(identifier: "nb_NO")
        f.numberStyle = .currency
        f.currencyCode = "NOK"
        f.maximumFractionDigits = 2
        f.minimumFractionDigits = 2
        return f
    }()
    static func belop(_ d: Double, presis: Bool = false) -> String {
        let v = abs(d) < 0.005 ? 0 : d
        return (presis ? krPresis : kr).string(from: NSNumber(value: v)) ?? "\(v)"
    }
    static let isoDag: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "Europe/Oslo")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()
    static func dag(_ s: String) -> Date? { isoDag.date(from: String(s.prefix(10))) }
    static func iso(_ d: Date) -> String { isoDag.string(from: d) }
    private static let manedFormat: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "nb_NO")
        f.timeZone = TimeZone(identifier: "Europe/Oslo")   // måneden er norsk tid (Date.forsteIManed)
        f.dateFormat = "LLLL yyyy"
        return f
    }()
    static func manedNavn(_ d: Date) -> String {
        manedFormat.string(from: d).capitalized(with: Locale(identifier: "nb_NO"))
    }
    /// «29. jan.», og med årstall når det ikke er i år («29. jan. 2028»)
    static func kortDato(_ s: String, naa: Date = .now) -> String {
        guard let d = dag(s) else { return s }
        let format = Date.FormatStyle.dateTime.day().month(.abbreviated).locale(Locale(identifier: "nb_NO"))
        return d.formatted(iso(d).prefix(4) == iso(naa).prefix(4) ? format : format.year())
    }
    /// Får navnet plass som tittel på den ytre skjermen uten å kuttes? Ellers står hele navnet øverst på siden.
    static func kortTittel(_ navn: String) -> Bool { navn.count <= 26 }
    static func tidspunkt(_ s: String?) -> String? {
        guard let s else { return nil }
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let d = f.date(from: s) ?? ISO8601DateFormatter().date(from: s)
        return d?.formatted(.relative(presentation: .named).locale(Locale(identifier: "nb_NO")))
    }
    static func datoFraTid(_ s: String?) -> Date? {
        guard let s else { return nil }
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.date(from: s) ?? ISO8601DateFormatter().date(from: s) ?? dag(s)
    }
}

extension Date {
    /// Budsjettmåneden er alltid norsk tid, som `Fmt.iso`. Med telefonens tidssone ble første i måneden i Finland eller lenger
    /// øst til siste dag i måneden før, og pengene ble fordelt i feil måned (testene 22.12.2026).
    private static let budsjettkalender: Calendar = {
        var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Europe/Oslo") ?? .current; return c
    }()
    var forsteIManed: Date {
        let c = Self.budsjettkalender
        return c.date(from: c.dateComponents([.year, .month], from: self))!
    }
    /// Hele måneder fram til måneden `d` ligger i. Samme kalender som forsteIManed: med telefonens tidssone ble desember–juli
    /// seks måneder i stedet for sju i utlandet, fordi sommertiden flytter midnatt (kontroll 2026-12-22-slutt-apper-2).
    func manederTil(_ d: Date) -> Int {
        Self.budsjettkalender.dateComponents([.month], from: forsteIManed, to: d.forsteIManed).month ?? 0
    }
    func leggTilManeder(_ n: Int) -> Date { Self.budsjettkalender.date(byAdding: .month, value: n, to: self)! }
}

// MARK: - Historikk (grafer i Plan)

struct Historikk: Decodable, Equatable {
    struct Utgift: Decodable, Hashable { var maned: String; var kategori_id: String; var kategori: String; var gruppe: String?; var sum: Double }
    struct Inntekt: Decodable, Hashable { var maned: String; var hvem: String; var sum: Double }
    struct Netto: Decodable, Hashable { var maned: String; var sum: Double }
    var maneder: [String]
    var utgifter: [Utgift]
    var inntekt: [Inntekt]
    var nettoformue: [Netto]
}

extension Fmt {
    /// Tall uten «kr» – til tette kolonner som i et regneark.
    static let tall: NumberFormatter = {
        let f = NumberFormatter()
        f.locale = Locale(identifier: "nb_NO")
        f.numberStyle = .decimal
        f.maximumFractionDigits = 0
        return f
    }()
    static func kolonne(_ d: Double) -> String {
        let v = abs(d) < 0.5 ? 0 : d
        return tall.string(from: NSNumber(value: v.rounded())) ?? "\(Int(v))"
    }
}

/// Tolker beløp som «1 200,50», «1.500», «1.234,56», «-300» eller «+500». `relativTil` gir regning som i YNAB («+500» legger til).
/// Punktum som tusenskille leses riktig (før ble «1.500» til 1,5 kr, gk-budsjett-08). Felles for iPhone og Mac.
func tolkBelop(_ s: String, relativTil: Double? = nil) -> Double? {
    var t = s.replacingOccurrences(of: "kr", with: "")
        .replacingOccurrences(of: "\u{00a0}", with: "")
        .replacingOccurrences(of: "\u{202f}", with: "")
        .replacingOccurrences(of: "\u{2212}", with: "-")
        .replacingOccurrences(of: " ", with: "")
        .replacingOccurrences(of: "'", with: "")
        .trimmingCharacters(in: .whitespaces)
    guard !t.isEmpty else { return nil }
    var relativ = 0.0
    if let r = relativTil, t.hasPrefix("+") {
        relativ = r
        t.removeFirst()
    }
    let harKomma = t.contains(","), harPunktum = t.contains(".")
    if harKomma && harPunktum {
        // Det siste skilletegnet er desimaltegnet, det andre er tusenskille
        let lastKomma = t.lastIndex(of: ",")!, lastPunktum = t.lastIndex(of: ".")!
        if lastKomma > lastPunktum { t = t.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".") }
        else { t = t.replacingOccurrences(of: ",", with: "") }
    } else if harKomma {
        // Flere komma = tusenskille («1,500,000»); ett = desimaltegn
        t = t.filter { $0 == "," }.count > 1 ? t.replacingOccurrences(of: ",", with: "") : t.replacingOccurrences(of: ",", with: ".")
    } else if harPunktum, t.range(of: #"^[-+]?\d{1,3}(\.\d{3})+$"#, options: .regularExpression) != nil {
        // «1.500» og «-30.000» er tusenskille, ikke desimaler
        t = t.replacingOccurrences(of: ".", with: "")
    }
    guard let v = Double(t) else { return nil }
    return relativ + v
}

/// Rente i prosent: punktum og komma er alltid desimaltegn («5.125» er 5,125 %, ikke 5125 – feiljakt 2026-12-22-fe-budsjett-4).
/// Tall under 0 og over 100 avvises.
func tolkRente(_ s: String) -> Double? {
    let t = s.replacingOccurrences(of: "%", with: "").replacingOccurrences(of: ",", with: ".")
        .replacingOccurrences(of: "\u{00a0}", with: "").replacingOccurrences(of: " ", with: "")
    guard let v = Double(t), v >= 0, v <= 100 else { return nil }
    return v
}

extension Historikk {
    /// Hvem inntekten er fra, slik databasen sier det – «Annet» sist
    var inntektHvem: [String] {
        let alle = Set(inntekt.map(\.hvem))
        return alle.filter { $0 != "Annet" }.sorted() + (alle.contains("Annet") ? ["Annet"] : [])
    }
    /// Navnet på serien: «Annen inntekt» eller «<navn>s lønn»
    static func inntektNavn(_ hvem: String) -> String { hvem == "Annet" ? "Annen inntekt" : "\(hvem)s lønn" }
}

// MARK: - Over tid (felles for iPhone og Mac, gk-budsjett-37 og -38)
// Grafene regnes ut én gang når valgene eller tallene endres – ikke flere ganger per tegning, og ikke i to kopier.

enum OverTidVisning: String, CaseIterable, Identifiable {
    case inntekt = "Inntekt", utgifter = "Utgifter", netto = "Nettoformue"
    var id: String { rawValue }
}

struct OverTidPunkt: Identifiable, Equatable {
    let maned: Date; let serie: String; let sum: Double
    var id: String { "\(serie)\(maned.timeIntervalSince1970)" }
}

struct OverTidInndata: Equatable {
    var data: Historikk?
    var visning: OverTidVisning
    var skjulteHvem: Set<String>
    var valgteKategorier: Set<String>
    /// De fem største kategoriene og resten samlet; ellers én samlet linje
    var femStorste: Bool
}

struct OverTid {
    var alleKategorier: [String] = []
    var punkter: [OverTidPunkt] = []
    /// Seriene i grafen, i den rekkefølgen de får farge og står i forklaringen under
    var serier: [String] = []
    /// Glidende snitt over 12 måneder (eller så mange som finnes) – viser trenden uten månedsstøy.
    var trend: [OverTidPunkt] = []
    /// Snitt per måned, eller siste måned for nettoformue
    var snitt: Double = 0

    init() {}

    init(_ i: OverTidInndata, naa: Date = .now) {
        guard let d = i.data else { return }
        alleKategorier = Array(Set(d.utgifter.map(\.kategori))).sorted()
        switch i.visning {
        case .inntekt:
            punkter = d.inntekt.filter { !i.skjulteHvem.contains($0.hvem) }.compactMap { r in
                Fmt.dag(r.maned).map { OverTidPunkt(maned: $0, serie: Historikk.inntektNavn(r.hvem), sum: r.sum) }
            }
        case .utgifter:
            let valgte = i.valgteKategorier.isEmpty ? Set(alleKategorier) : i.valgteKategorier
            let rader = d.utgifter.filter { valgte.contains($0.kategori) }.compactMap { r in
                Fmt.dag(r.maned).map { OverTidPunkt(maned: $0, serie: r.kategori, sum: r.sum) }
            }
            if i.femStorste {
                // Fem største i hele perioden, resten samlet: flere linjer enn det kan ikke skilles fra hverandre
                let storst = Dictionary(grouping: rader, by: \.serie).mapValues { $0.reduce(0) { $0 + $1.sum } }
                    .sorted { ($1.value, $0.key) < ($0.value, $1.key) }.prefix(5).map(\.key)
                punkter = Self.perManed(rader.map { storst.contains($0.serie) ? $0 : OverTidPunkt(maned: $0.maned, serie: Self.resten, sum: $0.sum) })
                serier = storst + (punkter.contains { $0.serie == Self.resten } ? [Self.resten] : [])
            } else {
                // Samlet: én sum per måned (ellers ett punkt per kategori i samme serie, og grafen ble en sagtann).
                punkter = Self.perManed(rader.map { OverTidPunkt(maned: $0.maned, serie: "Valgte kategorier", sum: $0.sum) })
                serier = ["Valgte kategorier"]
            }
        case .netto:
            punkter = d.nettoformue.compactMap { r in Fmt.dag(r.maned).map { OverTidPunkt(maned: $0, serie: "Nettoformue", sum: r.sum) } }
        }
        if i.visning == .inntekt { serier = d.inntektHvem.filter { !i.skjulteHvem.contains($0) }.map(Historikk.inntektNavn) }
        let total = Dictionary(grouping: punkter, by: \.maned).mapValues { $0.reduce(0) { $0 + $1.sum } }.sorted { $0.key < $1.key }
        // Måneden som ikke er ferdig, holdes utenfor snitt og trend, som i «Inntekt mot utgift»
        let ferdige = total.filter { $0.key < naa.forsteIManed }
        let hele = i.visning == .netto || ferdige.isEmpty ? total : ferdige
        trend = hele.indices.map { n in
            let vindu = hele[max(0, n - 11)...n].map(\.value)
            return OverTidPunkt(maned: hele[n].key, serie: "Trend (12 mnd snitt)", sum: vindu.reduce(0, +) / Double(vindu.count))
        }
        let v = hele.map(\.value)
        // Nettoformue: den siste måneden (før kunne iPhone vise en tilfeldig måned som «Nå»)
        snitt = v.isEmpty ? 0 : (i.visning == .netto ? (v.last ?? 0) : v.reduce(0, +) / Double(v.count))
    }

    static let resten = "Øvrige"

    /// Ett punkt per serie og måned
    private static func perManed(_ p: [OverTidPunkt]) -> [OverTidPunkt] {
        Dictionary(grouping: p, by: \.id).values
            .map { OverTidPunkt(maned: $0[0].maned, serie: $0[0].serie, sum: $0.reduce(0) { $0 + $1.sum }) }
            .sorted { ($0.maned, $0.serie) < ($1.maned, $1.serie) }
    }
}
