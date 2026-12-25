import SwiftUI
import Combine
import Felles

// Kursfakturering: kursene i Nettside Kalender, kostnadene i Fiken (konto 6864) og Fikens viderefakturering.
//
// Redesignet 7.12.2026 (0.23). Tor: «Monokront, likelydende, uoversiktlig, dårlig forklart, ikke-lesbart,
// ikke lett å se hva som er knapper og hva som er kontekst», appen krasjet på «Lag faktura», og lista viste
// langt flere kurs enn de 3–4 som faktisk manglet faktura.
// - Hver kostnad har én tydelig status med farge: Klar (blågrønn), I utkast (blå), Fakturert (grønn),
//   Ikke lagt til (oransje), Oslo dekker (grå). Kostnader som er fakturert med en vanlig faktura (ikke via
//   viderefakturering) eller som Tor har merket «Oslo dekker», regnes som ferdige – før ble de varslet for alltid.
// - Kursene står i kronologisk rekkefølge (eldste først).
// - «Lag faktura» lager et UTKAST i Fiken og går rett videre til Send (FakturaSend.swift) med kvitteringene
//   (0.27/0.27.3, Tor 7.12.2026). Ingenting sendes før Tor trykker Send.
// - Knapper ser ut som knapper (fylt eller med ramme), alt annet er tekst.
// - Krasjen: fakturasiden ble åpnet uten KursModell i miljøet. Nå er det et ark som får alt det trenger.

// MARK: - Data

/// Ett kjøp (linje) som står på Fikens liste over viderefakturering og ikke er fakturert ennå
struct Viderefakturering: Identifiable, Hashable, Codable {
    let id: Int          // dto.id – brukes som «kjopLinjer» når utkastet lages
    let handel: Int      // kjøpet
    let kundeId: Int
    let kundeNavn: String
    let dato: String
    let beskrivelse: String
    let netto: Double
    /// Fakturautkastet linja ligger i, hvis den alt er lagt i et utkast
    var utkastId: Int? = nil
    /// Fikens egen id for kjøpslinja (dto.kjop) – trengs for å legge linja inn igjen (Angre)
    var kjopLinje: Int? = nil
}

/// En kostnad i Fiken som hører til et kurs (konto 6864)
struct Kurskostnad: Identifiable, Hashable, Codable {
    let handel: Int
    let dato: String
    let leverandor: String?
    let tekst: String?
    let konto: String?
    let belop: Double
    /// Kjøpet har ingen kvittering i Fiken (fiken.kjop.purchaseAttachments tom)
    var uten_bilag: Bool? = nil
    /// Betalingsdatoen og forfallet i Fiken (regnskap_kurs, Tor 12.12.2026: datoen må si om den er kjøp, faktura eller betaling)
    var betalt: String? = nil
    var forfall: String? = nil
    /// Dagene kostnaden faktisk gjelder, lest fra bilaget (regnskap_kurs_gjelder, Tor 12.12.2026: «Datoene må jo matche
    /// eller være tydelige at de ikke er det!»). Hotellets opphold, «Listekurs 7-8 oktober», «Bompenger 7-8 okt».
    var gjelder_fra: String? = nil
    var gjelder_til: String? = nil
    var gjelder_kilde: String? = nil
    /// Filnavnet på første bilag i Fiken (regnskap_kurs, Tor 14.12.2026: stedet står ofte bare der –
    /// «2026-10-15 Tuk Tuk Thai Thaitec 3627 kr.jpg» på kjøpet «Listekurs lunsj»)
    var bilagnavn: String? = nil
    /// Kategorien Tor har bekreftet kostnaden til kurset med (regnskap_kurs_kjop_bekreftet, via regnskap_kurs).
    /// Går foran gjetningen fra teksten (Tor 18.12.2026: Banh Mi XO, bekreftet som Lunsj, ble vist som Snacks
    /// fordi kjøpet het «17.12.2026-12:25» og var et kontantkjøp).
    var kategori_satt: String? = nil
    /// Løpenummer når samme kjøp har flere linjer med lik tekst og beløp (to like overnattinger): uten det fikk
    /// radene samme id i ForEach og kunne hoppe eller vise feil rad (feiljakt gj-b34-04). Første linje har nil,
    /// så id-ene som alt er lagret (vfInfo) er de samme som før.
    var nr: Int? = nil
    var id: String { "\(handel)-\(tekst ?? "")-\(belop)" + (nr.map { "-\($0)" } ?? "") }
    /// Gir like linjer hvert sitt løpenummer, så alle id-ene er unike
    static func medUnikeIder(_ liste: [Kurskostnad]) -> [Kurskostnad] {
        var sett: [String: Int] = [:]
        return liste.map { k in
            var k = k
            k.nr = nil
            let n = sett[k.id, default: 0]
            sett[k.id] = n + 1
            if n > 0 { k.nr = n }
            return k
        }
    }
    /// Første og siste dag kostnaden gjelder, når bilaget sier det
    var gjelder: (fra: Date, til: Date)? {
        guard let f = dag(gjelder_fra) else { return nil }
        return (f, dag(gjelder_til) ?? f)
    }
    /// «7.–8. okt.», «14. okt.»
    var gjelderTekst: String? { gjelder.map { Kurs.dagerTekst($0.fra, $0.til) } }
    var venterPaKvittering: Bool { uten_bilag == true }
    var kategori: Kurs.Kategori {
        kategori_satt.flatMap(Kurs.Kategori.init(rawValue:)) ?? Kurs.kategori(tekst: tekst ?? "", leverandor: leverandor ?? "")
    }
    var leverandorNavn: String { leverandor == "cash_purchase" ? "Kontantkjøp" : (leverandor ?? "") }
    /// Teksten i Fiken når den sier noe mer enn kategori, kurs og dato («Ola Nordmann» på hotellet).
    /// «Lønnskurs 21.10 lunsj» og «Drikke lønnskurs» gir nil.
    var detalj: String? {
        guard let t = tekst?.trimmingCharacters(in: .whitespaces), !t.isEmpty else { return nil }
        let stopp: Set<String> = ["lønnskurs", "listekurs", "toglederkurs", "basiskurs", "kurs", "kurset", "lunsj", "middag", "drikke",
                                  "snacks", "kurssnacks", "hotell", "bespisning", "mat", "servering", "og", "til", "for", "på", "i",
                                  "jan", "feb", "mar", "apr", "mai", "jun", "jul", "aug", "sep", "okt", "nov", "des"]
        let ord = t.lowercased().split(whereSeparator: { !$0.isLetter })
            .filter { !stopp.contains(String($0)) && $0.count > 1 }
        return ord.isEmpty || t.lowercased() == kategori.rawValue.lowercased() ? nil : t
    }
    /// Stedet fra teksten i Fiken eller bilagets filnavn (Tor 14.12.2026, siste skisse): «Rema 1000 Torggata»
    var sted: String? { Self.stedFra(tekst) ?? Self.stedFra(bilagnavn) }
    /// «2026-10-15 Rema 1000 Torggata 119,13 kr(.jpg)» → «Rema 1000 Torggata». Bare tekst bygget som dato + sted + beløp
    /// regnes som et sted; «Listekurs lunsj» gir nil.
    static func stedFra(_ s: String?) -> String? {
        guard var t = s?.trimmingCharacters(in: .whitespaces), !t.isEmpty else { return nil }
        t = t.replacingOccurrences(of: #"\.(jpe?g|png|pdf|heic|xml|gif)$"#, with: "", options: [.regularExpression, .caseInsensitive])
        let utenDato = t.replacingOccurrences(of: #"^\d{4}-\d{2}-\d{2}\s+"#, with: "", options: .regularExpression)
        let utenBelop = utenDato.replacingOccurrences(of: #"\s+-?\d[\d .]*(,\d{1,2})?\s*(kr|nok)\.?$"#, with: "",
                                                      options: [.regularExpression, .caseInsensitive])
        guard utenDato != t || utenBelop != utenDato else { return nil }
        let ut = utenBelop.trimmingCharacters(in: .whitespaces)
        guard ut.count > 1, ut.contains(where: \.isLetter) else { return nil }
        let stopp: Set<String> = ["lønnskurs", "listekurs", "kurs", "lunsj", "middag", "drikke", "snacks", "hotell", "bespisning", "mat"]
        let ord = ut.lowercased().split(whereSeparator: { !$0.isLetter }).map(String.init)
        return ord.allSatisfy { stopp.contains($0) } ? nil : ut
    }
    /// Kort og lesbart navn: kategorien, eller teksten fra Fiken når kategorien er ukjent
    var tittel: String { kategori == .annet ? (tekst?.isEmpty == false ? tekst! : "Kostnad") : kategori.rawValue }
}

struct Kursepost: Identifiable, Hashable, Codable {
    let id: String
    let dato: String
    let fra: String?
    let emne: String?
    let tekst: String?
}

/// Ett innslag i Fikens viderefakturering for et kjøp (fra viderefaktureringAvKjop?handel=…&cmd=forHandel)
struct VfPost: Codable, Hashable {
    let id: Int
    let beskrivelse: String
    let netto: Double
    let kunde: String
    let fakturert: Bool
    let utkast: Int?
}

/// Status for én kurskostnad
enum KostnadStatus: Hashable, Codable {
    case klar(kunde: String)
    case iUtkast(kunde: String)
    case fakturert(kunde: String)
    case manuelt(nr: Int, kunde: String)
    case oslo
    case ikkeLagtTil
    /// Eldre enn det appen sjekker (regnes som ferdig)
    case ukjent

    var ferdig: Bool {
        switch self {
        case .fakturert, .manuelt, .oslo, .ukjent: true
        default: false
        }
    }
    /// Kunden linja står til (for kjøpssiden)
    var kunde: String? {
        switch self {
        case .klar(let k), .iUtkast(let k), .fakturert(let k), .manuelt(_, let k): k
        default: nil
        }
    }
    /// Status bare når den er noe annet enn «klar til forbundet» (Tor 11.12.2026)
    var avvik: String? {
        if case .klar(let k) = self, k.lowercased().contains("forbund") { return nil }
        return tekst
    }
    var tekst: String {
        switch self {
        case .klar(let k): "Klar – til \(k)"
        case .iUtkast(let k): "I fakturautkast til \(k)"
        case .fakturert(let k): "Fakturert \(k)"
        case .manuelt(let nr, let k): "Fakturert på faktura \(nr) til \(k)"
        case .oslo: "Oslo dekker selv"
        case .ikkeLagtTil: "Ikke lagt til viderefakturering"
        case .ukjent: "Eldre – ikke sjekket"
        }
    }
    var farge: Color {
        switch self {
        case .klar: .accentColor
        case .iUtkast: .blue
        case .fakturert, .manuelt: .green
        case .oslo, .ukjent: .secondary
        case .ikkeLagtTil: .orange
        }
    }
    var ikon: String {
        switch self {
        case .klar: "doc.text"
        case .iUtkast: "doc.badge.clock"
        case .fakturert, .manuelt: "checkmark.circle.fill"
        case .oslo: "house"
        case .ikkeLagtTil: "exclamationmark.triangle.fill"
        case .ukjent: "clock"
        }
    }
}

/// Et fakturautkast i Fiken
struct Fakturautkast: Identifiable, Hashable, Codable {
    let id: Int
    let uuid: String
    let til: String
    let sum: Double
    let tekst: String
    var lenke: URL? { URL(string: "https://fiken.no/foretak/\(FikenWeb.foretak)/fakturautkast/\(uuid)") }
}

struct Kurs: Identifiable, Hashable, Codable {
    /// Kostnaden bak en fakturalinje. Et kjøp kan ha flere linjer med samme beløp (to hotellrom på 4 078 kr til
    /// to påmeldte, Tor 15.12.2026): da må teksten i Fiken avgjøre, ellers fikk begge radene den første.
    func kostnad(for v: Viderefakturering) -> Kurskostnad? {
        let t = v.beskrivelse.trimmingCharacters(in: .whitespaces)
        let sammeBelop = kostnader.filter { $0.handel == v.handel }.filter { abs($0.belop - v.netto) < 0.01 }
        return sammeBelop.first { ($0.tekst ?? "").trimmingCharacters(in: .whitespaces) == t }
            ?? sammeBelop.first { !t.isEmpty && ($0.tekst ?? "").localizedCaseInsensitiveContains(t) }
            ?? sammeBelop.first
    }

    enum Kategori: String, CaseIterable {
        case snacks = "Snacks", lunsj = "Lunsj", middag = "Middag", hotell = "Hotell", lokale = "Lokale", annet = "Annet"
        var ikon: String {
            switch self {
            case .snacks: "cup.and.saucer.fill"
            case .lunsj: "fork.knife"
            case .middag: "wineglass.fill"
            case .hotell: "bed.double.fill"
            case .lokale: "building.2.fill"
            case .annet: "doc.text.fill"
            }
        }
        var farge: Color {
            switch self {
            case .snacks: .brown
            case .lunsj: .orange
            case .middag: .pink
            case .hotell: .indigo
            case .lokale: .teal
            case .annet: .gray
            }
        }
    }

    let id: String
    let tittel: String
    let start: Date
    let slutt: Date
    let fraKalender: Bool
    var kostnader: [Kurskostnad] = []
    var epost: [Kursepost] = []
    /// Kurset er eldre enn kjøpene appen har fra Fiken (fiken.kjop starter juni 2025). Da vet appen ikke om lunsj og
    /// middag kom inn, og skal ikke si at de mangler (Tor 10.12.2026: lønnskurset 8.1.2025 sa «Lunsj er ikke kommet inn»,
    /// men lunsjen var ført og fakturert).
    var foranData: Bool?

    var type: String { Self.type(tittel) ?? "kurs" }
    /// Siste kursdag (listekurs er to dager selv om kalenderen bare har én)
    var sisteDag: Date { Calendar.current.date(byAdding: .day, value: dager - 1, to: start) ?? slutt }
    /// Gjelder kostnaden andre dager enn kurset? Bilagets dager må overlappe kursdagene (± én dag for
    /// innsjekk kvelden før og snacks kjøpt dagen før). Uten dager i bilaget: nil (ukjent).
    func passer(_ k: Kurskostnad) -> Bool? {
        guard let g = k.gjelder else { return nil }
        // Fra midnatt: står kurset med klokkeslett i kalenderen (start kl. 09), falt «dagen før» ellers utenfor
        let c = Calendar.current
        let fra = c.date(byAdding: .day, value: -1, to: c.startOfDay(for: start))!
        let til = c.date(byAdding: .day, value: 1, to: c.startOfDay(for: sisteDag))!
        return g.til >= fra && g.fra <= til
    }
    static func dagerTekst(_ a: Date, _ b: Date) -> String {
        let c = Calendar.current
        let m = ["", "jan.", "feb.", "mars", "april", "mai", "juni", "juli", "aug.", "sep.", "okt.", "nov.", "des."]
        let (da, ma, db, mb) = (c.component(.day, from: a), c.component(.month, from: a), c.component(.day, from: b), c.component(.month, from: b))
        if c.isDate(a, inSameDayAs: b) { return "\(da). \(m[ma])" }
        if ma == mb { return "\(da).–\(db). \(m[ma])" }
        return "\(da). \(m[ma])–\(db). \(m[mb])"
    }
    /// «7.–8.10.2026» til linjeteksten på fakturaen
    static func dagerKort(_ a: Date, _ b: Date) -> String {
        let c = Calendar.current
        let (da, ma, ya, db, mb, yb) = (c.component(.day, from: a), c.component(.month, from: a), c.component(.year, from: a),
                                        c.component(.day, from: b), c.component(.month, from: b), c.component(.year, from: b))
        if c.isDate(a, inSameDayAs: b) { return "\(da).\(ma).\(ya)" }
        if ma == mb && ya == yb { return "\(da).–\(db).\(mb).\(yb)" }
        return "\(da).\(ma).–\(db).\(mb).\(yb)"
    }
    /// Antall kursdager. Listekurs er to dager selv om kalenderen bare har én.
    var dager: Int {
        let d = (Calendar.current.dateComponents([.day], from: start, to: slutt).day ?? 0) + 1
        return type == "listekurs" ? max(d, 2) : max(d, 1)
    }
    var datoTekst: String {
        let f = Date.FormatStyle().day().month(.wide).year().locale(Locale(identifier: "nb_NO"))
        // Siste kursdag, ikke kalenderens slutt: et listekurs som står som én dag ga «14.–14. oktober»
        let c = Calendar.current
        return c.isDate(start, inSameDayAs: sisteDag)
            ? start.formatted(f)
            : "\(c.component(.day, from: start)).–\(sisteDag.formatted(f))"
    }

    /// Det som pleier å komme inn (Tor 4.12.2026): lønnskurs = snacks, lunsj, hotell og middag; listekurs to dager med det samme
    var forventet: [(Kategori, Int)] {
        if foranData == true { return [] }
        switch type {
        case "lønnskurs", "listekurs":
            // Hotell bare når noen på kurset faktisk skulle ha det (Tor 8.12.2026): hotellregningene kommer som EHF,
            // og kursansvarliges e-post om kursdeltakerne sier om noen skal overnatte. Uten tegn på hotell er det ikke en mangel.
            // Middag er én per kurs, også på todagers listekurs (Fiken-historikken aug. 2025–okt. 2026, Tor 8.12.2026)
            return [(.snacks, dager), (.lunsj, dager), (.middag, 1)] + (trengerHotell ? [(.hotell, 1)] : [])
        case "pensjonskurs":
            return [(.lunsj, 1)]
        default:
            return []
        }
    }

    /// Kostnader kurstypen pleier å ha, uansett om e-postene nevner hotell (brukes når kostnader knyttes til kurs)
    static func pleierHa(_ type: String, _ kat: Kategori) -> Bool {
        switch type {
        case "lønnskurs", "listekurs": return [Kategori.snacks, .lunsj, .middag, .hotell].contains(kat)
        case "pensjonskurs": return kat == .lunsj
        default: return false
        }
    }

    /// Tegn på at noen på kurset skulle ha hotell: et hotellkjøp er alt ført på kurset, eller kurs-e-postene nevner overnatting
    var trengerHotell: Bool {
        if kostnader.contains(where: { $0.kategori == .hotell }) { return true }
        return hotellEpost != nil
    }

    /// Ord i kurs-e-postene som betyr at noen skulle overnatte (Tor 13.12.2026: studieutvalgets e-post sa at flere hadde hotell)
    static let hotellOrd = ["hotell", "overnatt", "radisson", "scandic", "thon hotel", "clarion", "comfort hotel", "quality hotel", "citybox"]

    /// Den første kurs-e-posten som nevner hotell eller overnatting – vises når Tor trykker på Hotell-merket
    var hotellEpost: Kursepost? {
        epost.sorted { $0.dato < $1.dato }.first { e in
            let t = ((e.emne ?? "") + " " + (e.tekst ?? "")).lowercased()
            return Self.hotellOrd.contains { t.contains($0) }
        }
    }

    /// Hotell sjekkes alltid på lønns- og listekurs (Tor 13.12.2026: «du bør alltid se etter hotell»).
    /// Uten tegn på hotell er det ikke en mangel – merket er grått, og arket sier om hotell skal være med.
    var sjekkHotell: Bool {
        foranData != true && (type == "lønnskurs" || type == "listekurs")
    }

    /// Snacks kjøpes ikke alltid inn (Tor 5.12.2026), så det regnes ikke som manglende
    var mangler: [String] {
        forventet.filter { $0.0 != .snacks }.compactMap { kat, antall in
            let har = kostnader.filter { $0.kategori == kat }.count
            guard har < antall else { return nil }
            return antall > 1 ? "\(kat.rawValue): \(har) av \(antall) (én per kursdag)" : "\(kat.rawValue) er ikke kommet inn"
        }
    }

    static func type(_ s: String) -> String? {
        let l = s.lowercased()
        for t in ["lønnskurs", "listekurs", "pensjonskurs", "basiskurs", "forbundskurs", "sikkerhetskurs"] where l.contains(t) { return t }
        if l.contains("organisasjon") { return "organisasjonskurs" }
        if l.contains("krise") || l.contains("togleder") || l.contains("samhandling") { return "samhandlingskurs" }
        return nil
    }

    static func kategori(tekst: String, leverandor: String) -> Kategori {
        let l = (tekst + " " + leverandor).lowercased()
        func har(_ ord: [String]) -> Bool { ord.contains { l.contains($0) } }
        if har(["hotell", "overnatting", "stay og fees", "hotelldrift", "scandic", "thon", "clarion"]) { return .hotell }
        if har(["middag", "olivia", "filetto", "asylet", "restaurant", "pasta", "tiramis", "peppes", "pizza"]) { return .middag }
        // Lunsjstedene kurskvitteringene kommer fra (lest på telefonen, Tor 7.12.2026)
        if har(["lunsj", "bespisning", "fehmab", "thaitec", "klasserommet", "rustiguette", "mat og drikke",
                "joe & the juice", "joe and the juice", "kebab", "grill", "bánh mì", "banh mi", "baguette", "sandwich"]) { return .lunsj }
        if har(["snacks", "premier", "drikke", "kiwi", "rema", "meny", "coop", "joker"]) { return .snacks }
        if har(["deichman", "leie", "lokale"]) { return .lokale }
        // Reise og kjøring er ikke snacks (Tor 11.12.2026: «Kursdekking med bil pga streik» sto som Snacks)
        if har(["med bil", "leiebil", "kjøring", "reiseregning", "taxi", "drosje", "flybillett", "bompenger", "parkering"]) { return .annet }
        if leverandor == "cash_purchase" { return .snacks }
        return .annet
    }
}

// MARK: - Modell

@MainActor
final class KursModell: ObservableObject {
    /// Én modell for hele appen, så kurssiden er ferdig hentet når Tor åpner den (Tor 10.12.2026: «Skulle ikke
    /// Regnskap oppdatere seg i bakgrunnen og være klar? Kjedelig å alltid måtte vente.»). Før ble modellen laget
    /// på nytt hver gang siden ble åpnet, og alt ble hentet fra Fiken og Google mens han så på «Oppdaterer …».
    static let delt = KursModell()

    init() {
        lesLager()
        // Bufferen tømmes ved hver endring i modellen (gjennomgang 21.12.2026, gk-regnskap-1-01)
        bufferVakt = objectWillChange.sink { [weak self] _ in MainActor.assumeIsolated { if self?.stille != true { self?.buffer = [:] } } }
        // Bekreftelsene lagres i databasen – hentes med en gang, også når lista kommer fra lageret (Tor 14.12.2026)
        Task { @MainActor in await self.hentBekreftetKjop(); await self.hentBekreftet(); await self.hentAvvist(); await self.hentValg(maksAlder: 60) }
    }

    // MARK: Buffer for tunge utregninger som listene leser (gjennomgang 21.12.2026, gk-regnskap-1-01)
    // Kurssidene hakket: hver kursrad kjørte hele forslagsfinneren i body, og «kjøp uten kvittering» ble regnet ut
    // på nytt i flere body-er hver gang lista tegnet. Nå regnes hver ting én gang og huskes til noe endrer seg i
    // denne modellen eller i Superføring-modellen (banklinjene og statusene) – da tømmes bufferen.
    private var buffer: [String: Any] = [:]
    private var bufferVakt: AnyCancellable?
    private var smVakt: AnyCancellable?
    private weak var bufferSm: SuperforingModell?

    func bufret<T>(_ nokkel: String, sm: SuperforingModell, _ lag: () -> T) -> T {
        if bufferSm !== sm {
            bufferSm = sm
            buffer = [:]
            smVakt = sm.objectWillChange.sink { [weak self] _ in MainActor.assumeIsolated { self?.buffer = [:] } }
        }
        if let v = buffer[nokkel] as? T { return v }
        let v = lag()
        buffer[nokkel] = v
        return v
    }

    /// Kursene, eldste først (Tor 7.12.2026: «kronologisk rekkefølge»)
    @Published var kurs: [Kurs] = []
    /// Alt som ligger på Fikens viderefakturering og ikke er fakturert, også det som ligger i et utkast
    @Published var ventende: [Viderefakturering] = []
    @Published var utkast: [Int: Fakturautkast] = [:]
    /// Status per kurskostnad (Kurskostnad.id)
    @Published var status: [String: KostnadStatus] = [:]
    /// Viderefaktureringslinja hver kostnad er koblet til (Kurskostnad.id) – brukes til å se om den hører til et annet kurs
    @Published var vfInfo: [String: VfPost] = [:] { didSet { alleVfIder = nil } }
    /// Alle viderefaktureringslinjene som er koblet til en kostnad – regnes én gang per endring i vfInfo (kursets())
    private var alleVfIder: Set<Int>?
    // laster og framdrift melder fra til skjermene som før, men tømmer ikke bufferen: de endrer ingenting bufferen bygger på.
    // Før tømte framdriften (én melding per kjøp) bufferen titalls ganger per omlasting, og hver synlige kursrad kjørte
    // forslagsfinneren på nytt hver gang (ytelse 2026-12-22-yt-regnskap-15).
    private var stille = false
    var laster = false { willSet { stille = true; objectWillChange.send(); stille = false } }
    var framdrift: (ferdig: Int, totalt: Int)? { willSet { stille = true; objectWillChange.send(); stille = false } }
    @Published var feil: String?
    @Published var kalenderFeil: String?
    /// Om kurslista ble bygget med Nettside Kalender. Uten den er kursene gjettet ut fra kostnadene alene,
    /// og det skal stå på hvert kurs (Tor 11.12.2026: alle kurs sto «ikke i kalenderen» uten forklaring)
    @Published var kalenderLest = true
    /// Bilag i innboksen og e-posten som trolig hører til hvert kurs (kurs-id → bilag)
    @Published var bilag: [String: [KursBilag]] = [:]
    /// Førte kjøp som ikke er kurskostnader, men kan være lunsj/middag/hotell (Tor 11.12.2026, KursTrolig.swift)
    @Published var kandidatKjop: [KandidatKjop] = []
    /// Kjøp som alt står på en faktura i Fiken, også fakturaer laget utenom kurssiden (regnskap_kjop_fakturert,
    /// Tor 13.12.2026: «i så fall skal ikke den vises igjen»)
    @Published var fakturerteKjop: Set<Int> = []
    /// Banklinjer Tor har bekreftet til et kurs uten bilag (Tor 13.12.2026, skisse godkjent): linje-id → kurset.
    /// Lagres i regnskap_kurs_linje_bekreftet – ingenting føres i Fiken.
    @Published private(set) var bekreftet: [Int: LinjeBekreftelse] = [:]
    struct LinjeBekreftelse: Hashable, Decodable { let linje: Int; let kurs: String; let tittel: String; let kategori: String?; let laget: String? }

    /// Kurskostnader Tor har bekreftet til et kurs én og én (Tor 14.12.2026, skisse valgt): «kjøp|beløp» → kurset.
    /// Lagres i regnskap_kurs_kjop_bekreftet. En bekreftet kostnad står bare på det kurset og vises ikke i andre kurs
    /// sine forslagslister. Ingenting føres i Fiken.
    @Published private(set) var bekreftetKjop: [String: KjopBekreftelse] = [:]
    struct KjopBekreftelse: Hashable, Decodable { let kjop: Int; let belop: Double; let kurs: String; let tittel: String; let kategori: String?; let laget: String? }
    static func kjopNokkel(_ handel: Int, _ belop: Double) -> String { "\(handel)|\(String(format: "%.2f", abs(belop)))" }
    /// Kurset kostnaden er bekreftet til, eller nil
    func bekreftetKurs(_ handel: Int, _ belop: Double) -> String? { bekreftetKjop[Self.kjopNokkel(handel, belop)]?.kurs }
    /// Kategorien kostnaden er bekreftet med, eller nil (Tor 18.12.2026: den går foran gjetningen fra teksten)
    func bekreftetKategori(_ handel: Int, _ belop: Double) -> Kurs.Kategori? {
        bekreftetKjop[Self.kjopNokkel(handel, belop)]?.kategori.flatMap(Kurs.Kategori.init(rawValue:))
    }

    /// Bekreftelsene kunne ikke hentes – uten dem står alle hakene grått (gjennomgang 21.12.2026, gk-regnskap-1-11).
    /// Vises som banner på kurssidene, med Prøv igjen.
    @Published var bekreftelseFeil: String?

    func hentBekreftetKjop() async {
        do {
            let d = try await API.rpc("regnskap_kurs_kjop_bekreftet")
            let liste = try JSONDecoder().decode([KjopBekreftelse].self, from: d)
            bekreftetKjop = Dictionary(liste.map { (Self.kjopNokkel($0.kjop, $0.belop), $0) }, uniquingKeysWith: { a, _ in a })
            if bekreftelseFeil != nil { bekreftelseFeil = nil }
        } catch where erAvbrutt(error) {
            return
        } catch {
            bekreftelseFeil = "Supabase: bekreftelsene på kurssiden ble ikke hentet (\(norskFeil(error))). Hakene kan stå grå."
        }
    }

    /// Bekrefter kostnaden til kurset (eller tar bekreftelsen bort). Vises med en gang, lagres i databasen.
    func bekreft(kjop handel: Int, belop: Double, kurs k: Kurs, kategori: Kurs.Kategori?, angre: Bool = false) async throws {
        let n = Self.kjopNokkel(handel, belop)
        let forrige = bekreftetKjop[n]
        withAnimation(.fjaer) {
            bekreftetKjop[n] = angre ? nil : KjopBekreftelse(kjop: handel, belop: abs(belop), kurs: k.id, tittel: k.tittel,
                                                             kategori: kategori?.rawValue, laget: isoTekst(Date()))
        }
        do {
            _ = try await API.rpc("regnskap_kurs_kjop_bekreft", ["p_kjop": handel, "p_belop": abs(belop), "p_kurs": k.id, "p_tittel": k.tittel,
                                                                 "p_kategori": kategori.map { $0.rawValue as Any } ?? NSNull(), "p_angre": angre])
        } catch {
            withAnimation { bekreftetKjop[n] = forrige }
            throw error
        }
    }

    /// Startdagen til et kurs (for «Bekreftet til pensjonskurset 12. nov» på andre kurs)
    func kursStart(_ id: String) -> Date? { kurs.first { $0.id == id }?.start }

    func hentBekreftet() async {
        do {
            let d = try await API.rpc("regnskap_kurs_linjer_bekreftet")
            let liste = try JSONDecoder().decode([LinjeBekreftelse].self, from: d)
            bekreftet = Dictionary(liste.map { ($0.linje, $0) }, uniquingKeysWith: { a, _ in a })
        } catch where erAvbrutt(error) {
            return
        } catch {
            bekreftelseFeil = "Supabase: bekreftede banklinjer på kurssiden ble ikke hentet (\(norskFeil(error))). Hakene kan stå grå."
        }
    }

    /// Bekrefter banklinja til kurset (eller angrer). Vises med en gang, lagres i databasen.
    func bekreft(_ l: Banklinje, kurs k: Kurs, kategori: Kurs.Kategori?, angre: Bool = false) async throws {
        let forrige = bekreftet[l.id]
        withAnimation(.fjaer) {
            bekreftet[l.id] = angre ? nil : LinjeBekreftelse(linje: l.id, kurs: k.id, tittel: k.tittel, kategori: kategori?.rawValue,
                                                            laget: isoTekst(Date()))
        }
        do {
            _ = try await API.rpc("regnskap_kurs_linje_bekreft", ["p_linje": l.id, "p_kurs": k.id, "p_tittel": k.tittel,
                                                                  "p_kategori": kategori.map { $0.rawValue as Any } ?? NSNull(), "p_belop": abs(l.kroner),
                                                                  "p_dato": l.dato, "p_angre": angre])
        } catch {
            withAnimation { bekreftet[l.id] = forrige }
            throw error
        }
    }
    /// Banklinjer som har et bilag klart i e-posten eller innboksen
    @Published var bilagLinjer: Set<Int> = []
    /// Viderefakturering for kandidatkjøpene (handel → linjer; tom liste = ikke merket)
    @Published var kandidatVf: [Int: [KandidatVf]] = [:]
    /// Kjøp Tor har knyttet til et kurs fra «Trolig denne» (handel → "kurs-id|Kategori"). Ligger i databasen (ValgLager) med en
    /// kopi på enheten, så iPhone og Mac setter kostnaden på samme kurs (feiljakt 2026-12-22-ko-regnskap-56)
    private static let knyttetNokkel = "kursKnyttet-v1"
    private(set) var knyttet: [Int: String] = (UserDefaults.standard.dictionary(forKey: KursModell.knyttetNokkel) as? [String: String] ?? [:])
        .reduce(into: [:]) { if let h = Int($1.key) { $0[h] = $1.value } } {
        didSet { buffer = [:] }   // ikke @Published: bufferen må tømmes her
    }

    private var kostnader: [Kurskostnad] = [] { didSet { buffer = [:] } }
    private var epost: [Kursepost] = []
    private var osloMerket: Set<String> = []
    /// Fikens viderefakturering per kjøp. Kjøp der alt er fakturert, huskes på telefonen (endrer seg ikke).
    private var poster: [Int: [VfPost]] = KursModell.lesHusket()
    /// Kjøp som bare står på Fikens viderefakturering (ikke på 6864), men som teksten eller kunden viser hører
    /// til et kurs. Tor 7.12.2026: «Lønnskurs deltaker fra Drammen» lå gjemt under Annen viderefakturering –
    /// «bruk kontekstclues og faktisk putt den på rett kurs».
    private var fraViderefakturering: Set<Int> = []

    /// Hvor langt tilbake appen sjekker kostnadene (eldre regnes som ferdige)
    static var grense: Date { Calendar.current.date(byAdding: .month, value: -13, to: Date())! }

    struct RPC: Decodable {
        let kostnader: [Kurskostnad]
        let epost: [Kursepost]
        let oslo: [Oslo]?
        struct Oslo: Decodable { let handel: Int; let tekst: String; let belop: Double }
    }

    nonisolated static func osloNokkel(_ handel: Int, _ tekst: String?, _ belop: Double) -> String {
        "\(handel)|\(tekst ?? "")|\(String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), belop))"
    }

    // MARK: Utvalg

    func tilstand(_ k: Kurskostnad) -> KostnadStatus { status[k.id] ?? .ukjent }

    /// Klar til utkast (ikke i et utkast ennå)
    func klar(_ k: Kurs) -> [Viderefakturering] { kursets(k).filter { $0.utkastId == nil } }
    func iUtkast(_ k: Kurs) -> [Viderefakturering] { kursets(k).filter { $0.utkastId != nil } }
    /// Viderefaktureringen som hører til kurset. Et kjøp kan ha linjer på to kurs: linja som er koblet til en kostnad
    /// på et annet kurs, telles ikke her også (feiljakt 13.12.2026 – før sto hele kjøpet på begge kursene).
    private func kursets(_ k: Kurs) -> [Viderefakturering] {
        let h = Set(k.kostnader.map(\.handel))
        let mine = Set(k.kostnader.compactMap { vfInfo[$0.id]?.id })
        let alleIder: Set<Int>
        if let kjent = alleVfIder { alleIder = kjent } else { alleIder = Set(vfInfo.values.map(\.id)); alleVfIder = alleIder }
        let andres = alleIder.subtracting(mine)
        return ventende.filter { h.contains($0.handel) && !andres.contains($0.id) }
    }
    func ikkeLagtTil(_ k: Kurs) -> [Kurskostnad] { k.kostnader.filter { tilstand($0) == .ikkeLagtTil } }
    func utkastene(_ k: Kurs) -> [Fakturautkast] {
        Set(iUtkast(k).compactMap(\.utkastId)).compactMap { utkast[$0] }.sorted { $0.id < $1.id }
    }
    /// Alt på kurset som skal faktureres – klart eller alt i et fakturautkast. For Tor er det det samme (11.12.2026)
    func tilFaktura(_ k: Kurs) -> [Viderefakturering] { klar(k) + iUtkast(k) }
    func ferdig(_ k: Kurs) -> Bool { klar(k).isEmpty && iUtkast(k).isEmpty && (ikkeLagtTil(k).isEmpty || sendt(k)) }
    /// Kurset er fakturert og sendt, og ingenting venter i en faktura (Tor 17.12.2026, skisse B): kostnader som dukker opp
    /// etterpå, gjør det ikke til et nytt kurs på Salg – de står grått som «Kom etter sending» inne på kurset.
    func sendt(_ k: Kurs) -> Bool {
        tilFaktura(k).isEmpty && k.kostnader.contains { k1 in
            switch tilstand(k1) { case .fakturert, .manuelt: return true; default: return false }
        }
    }
    /// Det som kom etter at kurset ble sendt (bare når kurset er sendt)
    func etterSending(_ k: Kurs) -> [Kurskostnad] { sendt(k) ? ikkeLagtTil(k) : [] }

    /// Viderefakturering som ikke hører til et kurs (programvare, gamle poster …), eldste først
    var annet: [Viderefakturering] {
        let kursHandler = Set(kurs.flatMap { $0.kostnader.map(\.handel) })
        return ventende.filter { !kursHandler.contains($0.handel) }
    }

    /// Merket på Salg-fanen (Tor 11.12.2026): fakturaer og viderefaktureringer som må lages eller sendes.
    /// Kurs klare til faktura (også i utkast) + annen viderefakturering (én per kunde, utkast hver for seg)
    /// + andre fakturautkast i Fiken + opprettede fakturaer som ikke er sendt.
    func maaFaktureres(utkast andre: [Fakturautkastene.Rad], usendte: Int) -> Int {
        let venter = Set((UserDefaults.standard.string(forKey: "vfVenter-v1") ?? "").split(separator: ",").compactMap { Int($0) })
        let kursKlare = kurs.filter { !tilFaktura($0).isEmpty }.count
        let annetKunder = Set(annet.filter { $0.utkastId == nil && !venter.contains($0.id) }.map(\.kundeId)).count
        let annetUtkast = Set(annet.compactMap(\.utkastId)).count
        let fraVf = Set(ventende.compactMap(\.utkastId))
        let vfUuid = Set(fraVf.compactMap { utkast[$0]?.uuid })
        let andreUtkast = andre.filter { !fraVf.contains($0.id) && !vfUuid.contains($0.uuid) }.count
        return kursKlare + annetKunder + annetUtkast + andreUtkast + usendte
    }

    /// Summen som er klar til fakturautkast (kurs og annet)
    var klarSum: Double { ventende.filter { $0.utkastId == nil }.reduce(0) { $0 + $1.netto } }

    // MARK: Henting

    // MARK: Bilagsforslag Tor har tatt bort
    // Tor 7.12.2026: «vakter.pdf» fra kursansvarlig ble foreslått på kurset, men var en urelatert e-post – «da må jeg
    // kunne checke den ut og fjerne den». Huskes per kurs og bilag, i databasen fra 14.12.2026.

    private static let avvistNokkel = "kursBilagAvvist-v1"
    @Published private(set) var avvist: Set<String> = Set(UserDefaults.standard.stringArray(forKey: KursModell.avvistNokkel) ?? [])

    /// Bilagsforslagene for kurset, uten dem Tor har sagt ikke hører til
    func bilagFor(_ k: Kurs) -> [KursBilag] { (bilag[k.id] ?? []).filter { !avvist.contains("\(k.id)|\($0.id)") } }

    func avvis(_ b: KursBilag, kurs k: Kurs, angre: Bool = false) {
        let n = "\(k.id)|\(b.id)"
        withAnimation(.fjaer) { if angre { avvist.remove(n) } else { avvist.insert(n) } }
        lagreAvvist([n], angre: angre)
    }

    // Tor 14.12.2026: det som er avvist lagres i databasen (regnskap_kurs_avvist, supabase/sql/kurs_avvist.sql), så
    // iPhone og Mac viser det samme. Telefonen har en kopi så lista ikke blinker før svaret kommer.
    private static let avvistFlyttetNokkel = "kursAvvistFlyttet-v1"

    /// Avvisninger (og angre) som ikke er lagret i databasen ennå: nøkkel → angre. Feiljakt 16.12.2026: før gikk
    /// kallet med `try?` uten kø, og uten nett kom forslaget tilbake ved neste henting uten at Tor fikk vite det.
    private static let avvistVenterNokkel = "kursAvvistVenter-v1"
    private var avvistVenter: [String: Bool] {
        get { (UserDefaults.standard.dictionary(forKey: Self.avvistVenterNokkel) as? [String: Bool]) ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: Self.avvistVenterNokkel) }
    }
    private var senderAvvist = false

    /// Lagrer lokalt med en gang, legger endringen i køen og sender den i bakgrunnen
    private func lagreAvvist(_ nokler: [String], angre: Bool) {
        UserDefaults.standard.set(Array(avvist), forKey: Self.avvistNokkel)
        var v = avvistVenter
        for n in nokler { v[n] = angre }
        avvistVenter = v
        Task { await sendVentendeAvvist() }
    }

    /// Sender køen. En nøkkel fjernes bare når kallet gikk (og den ikke er endret igjen i mellomtiden), eller når
    /// databasen avviste selve raden (4xx som ikke er innlogging eller «vent litt»). Nettfeil: blir liggende, ingen melding.
    private func sendVentendeAvvist() async {
        guard !senderAvvist else { return }
        senderAvvist = true
        defer { senderAvvist = false }
        let ko = avvistVenter
        guard !ko.isEmpty else { return }
        for angre in [false, true] {
            let nokler = ko.filter { $0.value == angre }.map(\.key)
            guard !nokler.isEmpty else { continue }
            do {
                _ = try await API.rpc("regnskap_kurs_avvis", ["p_nokler": nokler, "p_angre": angre])
                fjernFraAvvistKo(nokler, angre: angre)
            } catch {
                if erAvbrutt(error) || Self.erNettfeil(error) { continue }
                let kode = (error as? API.Feil)?.kode ?? 0
                let radenFeil = (400..<500).contains(kode) && ![401, 403, 408, 429].contains(kode)
                if radenFeil { fjernFraAvvistKo(nokler, angre: angre) }
                feil = (angre ? "Angre ble ikke lagret" : "Avvisningen ble ikke lagret")
                    + ": \(norskFeil(error))" + (radenFeil ? "" : " Prøver igjen neste gang kurssiden lastes.")
            }
        }
    }

    private func fjernFraAvvistKo(_ nokler: [String], angre: Bool) {
        var v = avvistVenter
        for n in nokler where v[n] == angre { v[n] = nil }
        avvistVenter = v
    }

    /// Uten nett eller brutt forbindelse – da ligger endringen i køen til neste gang, uten melding
    private static func erNettfeil(_ e: Error) -> Bool {
        if e is URLError { return true }
        return (e as NSError).domain == NSURLErrorDomain
    }

    /// Henter det avviste fra databasen. Først sendes det som venter i køen; det som fortsatt venter, legges oppå
    /// serverens liste så det ikke forsvinner. Første gang flyttes det som bare lå på denne enheten, opp dit.
    func hentAvvist() async {
        await sendVentendeAvvist()
        if !UserDefaults.standard.bool(forKey: Self.avvistFlyttetNokkel) {
            let lokale = Array(avvist)
            if !lokale.isEmpty {
                let svar = try? await API.rpc("regnskap_kurs_avvis", ["p_nokler": lokale, "p_angre": false])
                if svar == nil { return }
            }
            UserDefaults.standard.set(true, forKey: Self.avvistFlyttetNokkel)
        }
        guard let d = try? await API.rpc("regnskap_kurs_avvist"),
              let liste = try? JSONDecoder().decode([String].self, from: d) else { return }
        var ny = Set(liste)
        for (n, angre) in avvistVenter { if angre { ny.remove(n) } else { ny.insert(n) } }
        if ny != avvist { avvist = ny }
        UserDefaults.standard.set(Array(ny), forKey: Self.avvistNokkel)
    }

    /// «Aldri kurs» (Tor 14.12.2026: «aldri en del av et kurs … ikke ta den helt vekk, bare som standard krysset vekk
    /// for alt»): kjøpet eller banklinja står som avvist på alle kurs
    static func aldriNokkel(_ f: KursForslag) -> String {
        switch f.kilde {
        case .kostnad(let c): "*|kjop-\(c.handel)"
        case .kjop(let kj): "*|kjop-\(kj.handel)"
        case .linje(let l): "*|linje-\(l.id)"
        }
    }
    func aldriKurs(_ f: KursForslag) -> Bool { avvist.contains(Self.aldriNokkel(f)) }
    func settAldriKurs(_ f: KursForslag, angre: Bool = false) {
        let n = Self.aldriNokkel(f)
        withAnimation(.fjaer) { if angre { avvist.remove(n) } else { avvist.insert(n) } }
        lagreAvvist([n], angre: angre)
    }

    /// Står det noe i «Legg til» på kurset som Tor ikke har brukt, avvist eller merket «Aldri kurs»?
    /// (Tor 14.12.2026: «Alt er kommet inn» bare når alt der er krysset vekk)
    func harApneForslag(_ k: Kurs, sm: SuperforingModell) -> Bool {
        bufret("apne|\(k.id)", sm: sm) { !KursForslagFinner.finn(kurs: k, kat: nil, m: self, sm: sm, leggTil: true).andre.isEmpty }
    }

    /// Én bilagsleting om gangen (ytelse 2026-12-22-yt-regnskap-21): Salg og Kurs-siden starter den begge etter samme henting.
    /// Kommer det et nytt ønske mens en leting går, kjøres én runde til med de nyeste dataene – ingenting går tapt.
    private var finnerBilag = false
    private var finnBilagIgjen: RegnskapData?

    func finnBilag(data: RegnskapData) async {
        if finnerBilag { finnBilagIgjen = data; return }
        finnerBilag = true
        defer { finnerBilag = false }
        var d = data
        while true {
            let k = kurs
            guard !k.isEmpty else { finnBilagIgjen = nil; return }
            let sd = BilagInfoLager.delt.datoTabell
            let dd = d
            let nye = await Task.detached(priority: .userInitiated) { KursBilagFinner.finn(kurs: k, data: dd, tekster: KlareBilagTekst.alle(), serverDatoer: sd) }.value
            if nye != bilag { withAnimation(.fjaer) { bilag = nye } }
            guard let neste = finnBilagIgjen else { return }
            finnBilagIgjen = nil
            d = neste
        }
    }

    /// Samme e-post fra innsamleren og fra postkassen: likt emne og samme minutt
    private static func epostNokkel(_ e: Kursepost) -> String {
        let emne = (e.emne ?? "").lowercased().replacingOccurrences(of: #"^((fwd?|vs|sv|re)\s*:\s*)+"#, with: "", options: .regularExpression)
        return emne + "|" + String(e.dato.prefix(16))
    }

    /// Kursansvarliges/studieutvalgets e-poster om kursene, søkt i hele kasserer-postkassen (regnskap-mottak/kurs-epost).
    /// Feiler søket, brukes bare innsamlerens e-post – kurssiden virker som før.
    /// Huskes på telefonen i 12 timer, så kurssiden ikke venter på postkassesøket hver gang
    private static func kursEpostFraPostkassen() async -> [Kursepost] {
        struct Svar: Codable { let epost: [Kursepost]; var ufullstendig: Bool? }
        let fil = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("kursepost-v2.json")
        if let endret = (try? FileManager.default.attributesOfItem(atPath: fil.path))?[.modificationDate] as? Date,
           Date().timeIntervalSince(endret) < 12 * 3600,
           let d = try? Data(contentsOf: fil), let s = try? JSONDecoder().decode(Svar.self, from: d) { return s.epost }
        let fra = Calendar.current.date(byAdding: .day, value: -550, to: Date()) ?? Date()
        let dato = ISO8601DateFormatter.string(from: fra, timeZone: .current, formatOptions: [.withFullDate])
        guard let svar = try? await API.mottak("kurs-epost", ["fra": dato]), svar.1.statusCode == 200,
              let s = try? JSONDecoder().decode(Svar.self, from: svar.0) else { return [] }
        try? svar.0.write(to: fil, options: .atomic)
        // Rakk ikke serveren alle e-postene, søkes det på nytt om en time, ikke om tolv (yt-regnskap-09)
        if s.ufullstendig == true {
            try? FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(-11 * 3600)], ofItemAtPath: fil.path)
        }
        return s.epost
    }

    /// Blir det bedt om ny henting mens én pågår (etter en handling i Fiken), hentes det én gang til etterpå –
    /// ellers viste lista gammel status og fristet til å trykke på nytt (gjennomgang 12.12.2026).
    private var lastIgjen = false
    func last(web: FikenWeb, disk: GoogleDisk, data: RegnskapData) async {
        guard !laster else { lastIgjen = true; return }
        var runder = 0
        repeat {
            lastIgjen = false
            await lastEn(web: web, disk: disk, data: data)
            runder += 1
        } while lastIgjen && runder < 3
        // Sjekker at fakturaene som er sendt, har tatt linjene med seg (Sendingsvakt, Tor 15.12.2026)
        Task { await Sendingsvakt.delt.sjekk() }
    }

    private func lastEn(web: FikenWeb, disk: GoogleDisk, data: RegnskapData) async {
        guard !laster else { return }
        laster = true
        vfWeb = web
        defer { laster = false; framdrift = nil }
        feil = nil
        // Alt hentes i lokale variabler og legges ut samlet til slutt, så lista ikke hopper (Tor 6.12.2026)
        var nyVentende = ventende
        var nyeUtkast = utkast
        do {
            async let rpc = API.rpc("regnskap_kurs")
            async let vf = web.get("faktura/viderefakturering/oversiktOverViderefakturering")
            // Kurs-e-post fra hele kasserer-postkassen (Tor 8.12.2026: innsamleren har bare e-post fra 2.11.2026)
            async let gmail = Self.kursEpostFraPostkassen()
            async let kand = try? API.rpc("regnskap_kurs_kandidater")
            let r = try JSONDecoder().decode(RPC.self, from: try await rpc)
            kostnader = Kurskostnad.medUnikeIder(r.kostnader)
            let fraPostkassen = await gmail
            // Samtidig, ikke etter hverandre (gjennomgang 21.12.2026, gk-regnskap-1-02)
            async let b1: Void = hentBekreftet()
            async let b2: Void = hentBekreftetKjop()
            async let b3: Void = hentAvvist()
            async let b4: Void = hentValg()
            _ = await (b1, b2, b3, b4)
            struct Kand: Decodable { let kjop: [KandidatKjop]; let bilag: [Int] }
            if let d = await kand, let k = try? JSONDecoder().decode(Kand.self, from: d) {
                kandidatKjop = k.kjop.filter { !iLukketRegnskapsar($0.dato) }
                bilagLinjer = Set(k.bilag)
            }
            let kjente = Set(r.epost.map { Self.epostNokkel($0) })
            epost = r.epost + fraPostkassen.filter { !kjente.contains(Self.epostNokkel($0)) }
            osloMerket = Set((r.oslo ?? []).map { Self.osloNokkel($0.handel, $0.tekst, $0.belop) })
            let oversikt = try await vf
            // Det som venter på en kurskostnad, skjules ikke selv om året er lukket: ellers sto kostnaden som
            // «Ikke lagt til» med en knapp som la den til en gang til (feiljakt 13.12.2026, ville slått til 1.1.2027)
            let kursHandler = Set(r.kostnader.map(\.handel))
            nyVentende = (Self.les(oversikt["utenUtkastPerKunde"].v) + Self.les(oversikt["medUtkastPerUtkast"].v))
                .filter { !iLukketRegnskapsar($0.dato) || kursHandler.contains($0.handel) }
                .sorted { ($0.dato, $0.id) < ($1.dato, $1.id) }
            // Kreditert og frigjort i Fiken (Tor 12.12.2026): kjøpet venter på viderefakturering igjen, så det som
            // er husket som fakturert på telefonen, gjelder ikke lenger
            for h in Set(nyVentende.map(\.handel)) where poster[h]?.allSatisfy(\.fakturert) == true { poster[h] = nil }
            let ekstra = Self.kursLinjer(nyVentende, kjente: Set(r.kostnader.map(\.handel)))
            fraViderefakturering = Set(ekstra.map(\.handel))
            kostnader = Kurskostnad.medUnikeIder(r.kostnader + ekstra + knyttedeKostnader().filter { k in !ekstra.contains { $0.handel == k.handel } })
            if nyVentende.contains(where: { $0.utkastId != nil }) {
                nyeUtkast = await hentUtkast(web: web)
            } else {
                nyeUtkast = [:]
            }
        } catch where erAvbrutt(error) {
            return  // en nyere henting har tatt over – behold lista som den er
        } catch {
            feil = norskFeil(error)
        }

        var hendelser: [GoogleDisk.Hendelse] = []
        kalenderFeil = nil
        if disk.innlogget {
            do {
                let na = Date()
                // Les kalenderen tilbake til eldste kostnad (minst 15 mnd), ellers blir eldre kurs navnløse samlegrupper
                // (Tor 7.12.2026: «Kurskostnader 1.9.2025» fikk bilagsforslag «NLFs møteplan»)
                let femten = Calendar.current.date(byAdding: .month, value: -15, to: na)!
                let eldste = kostnader.compactMap { dag($0.dato) }.min() ?? femten
                // Viderefaktureringslinjer kan komme lenge etter kurset (se byggKurs), så les lenger tilbake for dem
                let eldsteVf = kostnader.filter { fraViderefakturering.contains($0.handel) }.compactMap { dag($0.dato) }.min() ?? femten
                let fra = min(Calendar.current.date(byAdding: .day, value: -14, to: min(eldste, femten))!,
                              Calendar.current.date(byAdding: .day, value: -130, to: eldsteVf)!)
                hendelser = try await disk.kurs(fra: fra, til: na)
            } catch where erAvbrutt(error) {
                return  // avbrutt, ikke feil: kalenderen er ikke «ulest»
            } catch {
                kalenderFeil = norskFeil(error)
            }
        }
        let lest = disk.innlogget && kalenderFeil == nil
        let nyeKurs = byggKurs(hendelser)
        await hentPoster(web: web, kurs: nyeKurs, ventende: nyVentende)
        let nyStatus = beregnStatus(kurs: nyeKurs, ventende: nyVentende, data: data)
        await hentKandidatVf(kurs: nyeKurs)
        // Feilet Fiken eller kalenderen, beholdes lista som var (fra forrige henting) i stedet for en halv liste
        if (feil != nil || kalenderFeil != nil) && !kurs.isEmpty { return }
        let sd = BilagInfoLager.delt.datoTabell
        let nyeBilag = await Task.detached(priority: .userInitiated) { KursBilagFinner.finn(kurs: nyeKurs, data: data, tekster: KlareBilagTekst.alle(), serverDatoer: sd) }.value
        withAnimation(.fjaer) {
            ventende = nyVentende
            utkast = nyeUtkast
            kurs = nyeKurs
            status = nyStatus
            bilag = nyeBilag
            kalenderLest = lest
        }
        sistHentet = Date()
        lagre()
    }

    // MARK: Klar i bakgrunnen (Tor 10.12.2026)

    /// Når kurssiden sist ble hentet ferdig
    private(set) var sistHentet: Date?

    /// Kalles fra hovedvisningen ved oppstart og hver gang appen henter data på nytt. Henter kurssiden i det stille
    /// når den er eldre enn 20 minutter, så den er klar når Tor åpner den. Trenger Fiken-innloggingen.
    func oppdaterIBakgrunnen(web: FikenWeb, disk: GoogleDisk, data: RegnskapData) async {
        // Bekreftelsene (grønne haker) ligger i databasen, ikke i lageret på telefonen: hent dem alltid ved oppstart.
        // Før ble de ikke hentet når lista var under 20 min gammel, og alt sto grått etter omstart (Tor 14.12.2026)
        if bekreftetKjop.isEmpty { await hentBekreftetKjop() }
        if bekreftet.isEmpty { await hentBekreftet() }
        guard web.innlogget == true, !laster else { return }
        if let s = sistHentet, Date().timeIntervalSince(s) < 20 * 60 {
            if bilag.isEmpty { await finnBilag(data: data) }
            return
        }
        await last(web: web, disk: disk, data: data)
    }

    /// Siste ferdige kursliste lagres på telefonen, så siden vises med en gang også rett etter at appen er startet
    private struct Lager: Codable {
        let tid: Date
        let kurs: [Kurs]
        let ventende: [Viderefakturering]
        let utkast: [Int: Fakturautkast]
        let status: [String: KostnadStatus]
        let kostnader: [Kurskostnad]
        let epost: [Kursepost]
        let osloMerket: [String]
        let fraViderefakturering: [Int]
        var kandidatKjop: [KandidatKjop]?
        var bilagLinjer: [Int]?
        var kandidatVf: [Int: [KandidatVf]]?
        var vfInfo: [String: VfPost]?
        var kalenderLest: Bool?
    }
    private static var lagerFil: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("kurssiden-v1.json")
    }
    private func lagre() {
        let l = Lager(tid: sistHentet ?? Date(), kurs: kurs, ventende: ventende, utkast: utkast, status: status,
                      kostnader: kostnader, epost: epost, osloMerket: Array(osloMerket),
                      fraViderefakturering: Array(fraViderefakturering),
                      kandidatKjop: kandidatKjop, bilagLinjer: Array(bilagLinjer), kandidatVf: kandidatVf, vfInfo: vfInfo,
                      kalenderLest: kalenderLest)
        if let d = try? JSONEncoder().encode(l) { try? d.write(to: Self.lagerFil, options: .atomic) }
    }
    private func lesLager() {
        guard let d = try? Data(contentsOf: Self.lagerFil), let l = try? JSONDecoder().decode(Lager.self, from: d) else { return }
        let kursHandler = Set(l.kostnader.map(\.handel))
        kurs = l.kurs; ventende = l.ventende.filter { !iLukketRegnskapsar($0.dato) || kursHandler.contains($0.handel) }; utkast = l.utkast; status = l.status
        kostnader = l.kostnader; epost = l.epost; osloMerket = Set(l.osloMerket)
        fraViderefakturering = Set(l.fraViderefakturering)
        kandidatKjop = l.kandidatKjop ?? []; bilagLinjer = Set(l.bilagLinjer ?? []); kandidatVf = l.kandidatVf ?? [:]; vfInfo = l.vfInfo ?? [:]
        kalenderLest = l.kalenderLest ?? true
        sistHentet = l.tid
    }

    /// Leser en av listene i Fikens oversikt (per kunde eller per utkast – begge er lister av samme slag)
    private static func les(_ v: Any?) -> [Viderefakturering] {
        guard let gruppert = v as? [String: Any] else { return [] }
        var ut: [Viderefakturering] = []
        for (_, liste) in gruppert {
            for x in J(liste).a {
                guard let id = x["dto"]["id"].i, let handel = x["handel"].i, let kunde = x["kunde"]["id"].i else { continue }
                ut.append(Viderefakturering(id: id, handel: handel, kundeId: kunde, kundeNavn: x["kunde"]["navn"].s ?? "",
                                            dato: x["dato"].s ?? "", beskrivelse: x["beskrivelse"].s ?? "",
                                            netto: x["netto"].d ?? 0, utkastId: x["dto"]["fakturautkast"].i,
                                            kjopLinje: x["dto"]["kjop"].i))
            }
        }
        return ut
    }

    /// Henter flere sider fra Fiken samtidig, høyst fire om gangen (gjennomgang 21.12.2026, gk-regnskap-1-02): før gikk
    /// kallene ett og ett, og kurssiden ventet på summen av alle. Svarer med det som kom (nøkkel → svar); et kall som
    /// feiler, mangler i svaret – som før, da løkkene hoppet over det. `ferdig` får antallet som er ferdige så langt.
    private func hentSamtidig<K: Hashable & Sendable>(_ kall: [(K, String)], web: FikenWeb, ferdig: ((Int) -> Void)? = nil) async -> [K: J] {
        var ut: [K: J] = [:]
        guard !kall.isEmpty else { return ut }
        await withTaskGroup(of: (K, J?).self) { g in
            var neste = 0
            while neste < min(4, kall.count) {
                let (k, sti) = kall[neste]
                neste += 1
                g.addTask { (k, try? await web.get(sti)) }
            }
            var antall = 0
            while let r = await g.next() {
                if let svar = r.1 { ut[r.0] = svar }
                antall += 1
                ferdig?(antall)
                if neste < kall.count {
                    let (k2, sti2) = kall[neste]
                    neste += 1
                    g.addTask { (k2, try? await web.get(sti2)) }
                }
            }
        }
        return ut
    }

    /// Fakturautkastene i Fiken (lista har bare uuid, id-en står i selve utkastet)
    private func hentUtkast(web: FikenWeb) async -> [Int: Fakturautkast] {
        guard let liste = try? await web.get("fakturautkast") else { return utkast }
        let salg = liste.a.filter { ($0["type"].s ?? "SALG") == "SALG" }
        let svar = await hentSamtidig(salg.compactMap { u in u["uuid"].s.map { ($0, "fakturautkast/\($0)") } }, web: web)
        var ut: [Int: Fakturautkast] = [:]
        for u in salg {
            guard let uuid = u["uuid"].s, let d = svar[uuid], let id = d["id"].i else { continue }
            ut[id] = Fakturautkast(id: id, uuid: uuid, til: u["til"].s ?? "", sum: u["bruttoNok"].d ?? 0, tekst: d["kommentar"].s ?? "")
        }
        return ut
    }

    /// Linjer på viderefaktureringen som ikke er kurskostnader i Fiken (6864), men som hører til et kurs:
    /// teksten nevner kurs («Lønnskurs deltaker fra Drammen», «kurssnacks», «premier lønnskurs»), eller kunden er
    /// en annen lokal forening (deltakere derfra faktureres for hotellet, Tor 5.12.2026).
    nonisolated static func kursLinjer(_ ventende: [Viderefakturering], kjente: Set<Int>) -> [Kurskostnad] {
        ventende.filter { v in
            guard !kjente.contains(v.handel) else { return false }
            let t = v.beskrivelse.lowercased()
            let kunde = v.kundeNavn.lowercased()
            let annenForening = kunde.contains("forening") && !kunde.contains("forbund") && !kunde.contains("oslo")
            return Kurs.type(t) != nil || t.contains("kurs") || annenForening
        }
        .map { Kurskostnad(handel: $0.handel, dato: $0.dato, leverandor: nil, tekst: $0.beskrivelse, konto: nil, belop: $0.netto) }
    }

    /// Knytter kostnadene til nærmeste kurs: fra 10 dager før til 45 dager etter, og samme kurstype hvis teksten sier det.
    /// Linjer hentet fra viderefaktureringen (kursLinjer) kan komme opptil 120 dager etter kurset.
    private func byggKurs(_ hendelser: [GoogleDisk.Hendelse]) -> [Kurs] {
        // Bare kurs som har startet: kostnader til et kommende kurs (hotell betalt på forskudd) ble før lagt på
        // kurset og så filtrert bort sammen med det, og havnet uten kursnavn (feiljakt 2026-12-07-gj-b34-02).
        // Nå blir de en egen gruppe for kurstypen og måneden.
        var liste = hendelser.filter { $0.start <= Date() }
            .map { Kurs(id: $0.id, tittel: $0.tittel, start: $0.start, slutt: $0.slutt, fraKalender: true) }
        var rest: [Kurskostnad] = []
        for k in kostnader {
            // Bekreftet av Tor (14.12.2026): står bare på det kurset, uansett dato. Går foran «Hører ikke til kurset»
            // (lagret bare på telefonen): «Stay og Fees» ble tatt ut av lønnskurset og bekreftet til pensjonskurset,
            // men havnet under «Viderefakturering uten kurs»
            if let kid = bekreftetKurs(k.handel, k.belop), let i = liste.firstIndex(where: { $0.id == kid }) {
                liste[i].kostnader.append(k)
                continue
            }
            // Tor 12.12.2026: «Hører ikke til kurset» – kostnaden står ikke på noe kurs (viderefakturering går til Annen)
            if knyttetKurs(k.handel) == Self.ingenKurs { continue }
            if let v = knyttet[k.handel], let kid = v.split(separator: "|").first.map(String.init),
               let i = liste.firstIndex(where: { $0.id == kid }) {
                liste[i].kostnader.append(k)
                continue
            }
            guard let d = dag(k.dato) else { continue }
            let ktype = Kurs.type(k.tekst ?? "")
            // Tor 12.12.2026: dagene i bilaget går foran datoen kjøpet er ført på (hotellet fra 7.–8. okt. ble ført 30.10
            // og havnet på kurset 14.–15. okt.)
            // Tor 13.12.2026: lunsj 12.11 havnet på lønnskurset 11.11 (som bare varte én dag) fordi ± én dag slapp den inn
            // og lønnskurset sto først – pensjonskurset var 12.11. Kurset som faktisk holdes på dagen vinner over
            // slingringsmonnet, så kurs som pleier å ha kostnaden, så nærmeste dato.
            if let g = k.gjelder {
                let passer = liste.indices.filter { liste[$0].passer(k) == true && (ktype == nil || ktype == liste[$0].type) }
                func rangG(_ i: Int) -> (Int, Int, Double) {
                    let c = Calendar.current
                    let eksakt = c.startOfDay(for: g.til) >= c.startOfDay(for: liste[i].start)
                        && c.startOfDay(for: g.fra) <= c.startOfDay(for: liste[i].sisteDag)
                    let forventes = k.kategori == .annet || Kurs.pleierHa(liste[i].type, k.kategori)
                    return (eksakt ? 0 : 1, forventes ? 0 : 1, abs(c.startOfDay(for: liste[i].start).timeIntervalSince(c.startOfDay(for: g.fra))))
                }
                if let i = passer.min(by: { rangG($0) < rangG($1) }) {
                    liste[i].kostnader.append(k)
                    continue
                }
            }
            let kandidater = liste.indices.filter { i in
                let fra = Calendar.current.date(byAdding: .day, value: -10, to: liste[i].start)!
                let etterDager = fraViderefakturering.contains(k.handel) ? 120 : 45
                let til = Calendar.current.date(byAdding: .day, value: etterDager, to: liste[i].slutt)!
                return d >= fra && d <= til && (ktype == nil || ktype == liste[i].type)
            }
            // Rekkefølge (Tor 7.12.2026: middag og hotell fra lønnskurset 11.11 havnet på pensjonskurset 12.11):
            // 1) kurs som pleier å ha denne kostnaden (middag/hotell hører til lønns- og listekurs, ikke pensjonskurs),
            // 2) kurs som startet før kostnaden (regningen kommer etter kurset), 3) nærmeste dato.
            let kat = k.kategori
            func rang(_ i: Int) -> (Int, Int, Double) {
                let forventes = kat == .annet || Kurs.pleierHa(liste[i].type, kat)
                let etter = liste[i].start > Calendar.current.date(byAdding: .day, value: 1, to: d)!
                return (forventes ? 0 : 1, etter ? 1 : 0, abs(liste[i].start.timeIntervalSince(d)))
            }
            // Kjøpt inn i god tid (Tor 10.12.2026: «Premier til lønnskurs» 30.10.2025 ble et eget «Lønnskurs» uten
            // lunsj og middag – kurset var i slutten av november): nærmeste kurs av samme type de neste 45 dagene.
            let iForveien = ktype == nil ? [] : liste.indices.filter { i in
                liste[i].type == ktype && liste[i].start > d
                    && liste[i].start <= Calendar.current.date(byAdding: .day, value: 45, to: d)!
            }
            if let i = kandidater.min(by: { rang($0) < rang($1) }) {
                liste[i].kostnader.append(k)
            } else if let i = iForveien.min(by: { liste[$0].start < liste[$1].start }) {
                liste[i].kostnader.append(k)
            } else {
                rest.append(k)
            }
        }
        // Kostnader uten kurs i kalenderen (eller når kalenderen ikke kunne leses): samles til kurs ut fra datoene,
        // ikke bare per kurstype og måned (Tor 11.12.2026: hotellet fra lønnskurset 21.10 havnet i en egen
        // «Kurskostnader»-gruppe fordi teksten bare hadde navnene, og lunsjen ble «Lønnskurs 12. oktober» etter drikken)
        liste += Self.grupperUtenKalender(rest)
        // Kjøpene fra Fiken starter et sted; kurs før det kan ikke sjekkes for lunsj og middag
        let datastart = kostnader.filter { !fraViderefakturering.contains($0.handel) }.compactMap { dag($0.dato) }.min()
        for i in liste.indices {
            if let ds = datastart, liste[i].start < ds { liste[i].foranData = true }
            liste[i].kostnader.sort { ($0.dato, $0.handel) < ($1.dato, $1.handel) }
            let fra = Calendar.current.date(byAdding: .day, value: -30, to: liste[i].start)!
            let til = Calendar.current.date(byAdding: .day, value: 30, to: liste[i].slutt)!
            let ord = liste[i].type
            liste[i].epost = epost.filter { e in
                guard let d = dag(e.dato), d >= fra, d <= til else { return false }
                let t = ((e.emne ?? "") + " " + (e.tekst ?? "")).lowercased()
                // E-post om en annen kurstype hører ikke til (Tor 11.12.2026: «Basiskurs 5-26» sto på lønnskurs-hotellet)
                let emneType = Kurs.type(e.emne ?? "")
                if let et = emneType, et != ord { return false }
                if ord == "kurs" { return t.contains("kurs") }
                return t.contains(ord) || t.contains(liste[i].tittel.lowercased())
            }
        }
        // Eldste først
        return liste.filter { $0.start <= Date() }.sorted { ($0.start, $0.id) < ($1.start, $1.id) }
    }

    /// Kurs bygget av kostnadene alene, for kostnader som ikke fant et kurs i kalenderen.
    /// 1) Mat og snacks med kurstype i teksten («lunsj lønnskurs 21 okt», «Drikke lønnskurs») er kursdagene:
    ///    de som ligger innen 10 dager fra hverandre, er samme kurs. Kursdatoen er første lunsj (snacks kjøpes før).
    /// 2) Hotell og annet med kurstype går til kurset av samme type som var før regningen (innen 45 dager).
    /// 3) Kostnader uten kurstype (hotellregning med bare navnene) går til nærmeste kurs som pleier å ha den
    ///    kostnaden, med samme rangering som kurs fra kalenderen. Bare det som ikke passer noe sted, blir
    ///    «Kurskostnader» for måneden.
    static func grupperUtenKalender(_ rest: [Kurskostnad]) -> [Kurs] {
        struct Klynge { var type: String; var ankre: [Date]; var kostnader: [Kurskostnad] }
        let medDato = rest.compactMap { k in dag(k.dato).map { (k, $0) } }.sorted { ($0.1, $0.0.handel) < ($1.1, $1.0.handel) }
        func erAnker(_ k: Kurskostnad) -> Bool { [Kurs.Kategori.lunsj, .middag, .snacks].contains(k.kategori) }
        let dagS: Double = 86_400
        var klynger: [Klynge] = []
        var senere: [(Kurskostnad, Date)] = []
        // 1) Kursdagene
        for (k, d) in medDato {
            guard let t = Kurs.type(k.tekst ?? ""), erAnker(k) else { senere.append((k, d)); continue }
            if let i = klynger.lastIndex(where: { $0.type == t }), let siste = klynger[i].ankre.max(),
               d.timeIntervalSince(siste) <= 10 * dagS {
                klynger[i].ankre.append(d); klynger[i].kostnader.append(k)
            } else {
                klynger.append(Klynge(type: t, ankre: [d], kostnader: [k]))
            }
        }
        func kursdag(_ k: Klynge) -> Date {
            let lunsj = zip(k.kostnader, k.ankre).filter { $0.0.kategori == .lunsj }.map(\.1).min()
            return lunsj ?? k.ankre.min()!
        }
        // Til hvilket kurs en kostnad hører: kurset før regningen (innen 45 dager etter siste kursdag) eller
        // like etter (kjøpt inn inntil 10 dager før); kurs som pleier å ha kostnaden først, så kurs før, så nærmest
        func beste(_ d: Date, _ kat: Kurs.Kategori, type: String?) -> Int? {
            let kand = klynger.indices.filter { i in
                let start = kursdag(klynger[i]), slutt = klynger[i].ankre.max()!
                return (type == nil || klynger[i].type == type)
                    && d >= start.addingTimeInterval(-10 * dagS) && d <= slutt.addingTimeInterval(45 * dagS)
            }
            func rang(_ i: Int) -> (Int, Int, Double) {
                let start = kursdag(klynger[i])
                let forventes = kat == .annet || Kurs.pleierHa(klynger[i].type, kat)
                return (forventes ? 0 : 1, start > d.addingTimeInterval(dagS) ? 1 : 0, abs(start.timeIntervalSince(d)))
            }
            return kand.min { rang($0) < rang($1) }
        }
        // 2) og 3) Hotell og annet med kurstype, så kostnader uten kurstype
        var uten: [Kurskostnad] = []
        for (k, d) in senere.sorted(by: { (Kurs.type($0.0.tekst ?? "") == nil ? 1 : 0) < (Kurs.type($1.0.tekst ?? "") == nil ? 1 : 0) }) {
            let t = Kurs.type(k.tekst ?? "")
            if let i = beste(d, k.kategori, type: t) {
                klynger[i].kostnader.append(k)
            } else if let t {
                klynger.append(Klynge(type: t, ankre: [d], kostnader: [k]))
            } else {
                uten.append(k)
            }
        }
        var ut: [Kurs] = []
        var brukt: Set<String> = []
        for k in klynger {
            let start = kursdag(k)
            let dato = isoTekst(start)
            // Samme id som før (type og måned), så avvisninger og knytninger beholdes; dato bare ved to i samme måned
            var id = "uten-\(k.type)|\(dato.prefix(7))"
            if brukt.contains(id) { id = "uten-\(k.type)|\(dato)" }
            brukt.insert(id)
            var kurs = Kurs(id: id, tittel: k.type.prefix(1).uppercased() + k.type.dropFirst(), start: start,
                            slutt: max(start, k.ankre.max()!), fraKalender: false)
            kurs.kostnader = k.kostnader
            ut.append(kurs)
        }
        for (mnd, ks) in Dictionary(grouping: uten, by: { String($0.dato.prefix(7)) }) {
            guard let d = dag(ks.map(\.dato).min()) else { continue }
            var kurs = Kurs(id: "uten-kurs|\(mnd)", tittel: "Kurskostnader", start: d, slutt: d, fraKalender: false)
            kurs.kostnader = ks
            ut.append(kurs)
        }
        return ut
    }

    /// Henter Fikens viderefakturering for kjøp appen ikke kjenner fra før. Kjøp der alle linjene står som
    /// ventende i oversikten, trenger ikke eget kall.
    private func hentPoster(web: FikenWeb, kurs: [Kurs], ventende: [Viderefakturering]) async {
        let grense = Self.grense
        let alle = kurs.flatMap(\.kostnader).filter { (dag($0.dato) ?? .distantPast) > grense }
        let linjerPerHandel = Dictionary(grouping: alle, by: \.handel).mapValues(\.count)
        let ventendePerHandel = Dictionary(grouping: ventende, by: \.handel).mapValues(\.count)
        // Husket liste er gammel når en linje der står som ventende/i utkast, men ikke venter lenger i Fiken – da er den
        // fakturert siden (Tor 15.12.2026: Drammen-fakturaen ble sendt etter forbundets, og hotellene sto som «ikke lagt til»)
        let ventendeIder = Set(ventende.map(\.id))
        let mangler = linjerPerHandel.keys.filter { h in
            guard (ventendePerHandel[h] ?? 0) < (linjerPerHandel[h] ?? 0) else { return false }
            guard let p = poster[h] else { return true }
            return p.contains { !$0.fakturert && !ventendeIder.contains($0.id) }
        }.sorted()
        if !mangler.isEmpty { framdrift = (0, mangler.count) }
        let totalt = mangler.count
        let svarene = await hentSamtidig(mangler.map { ($0, "viderefaktureringAvKjop?handel=\($0)&cmd=forHandel") }, web: web) { [weak self] n in
            self?.framdrift = (n, totalt)
        }
        for h in mangler {
            guard let svar = svarene[h] else { continue }
            poster[h] = svar.a.compactMap { x in
                guard let id = x["dto"]["id"].i else { return nil }
                return VfPost(id: id, beskrivelse: x["beskrivelse"].s ?? "", netto: x["netto"].d ?? x["dto"]["netto"].d ?? 0,
                              kunde: x["kunde"]["navn"].s ?? "", fakturert: x["dto"]["faktura"].finnes,
                              utkast: x["dto"]["fakturautkast"].i)
            }
        }
        husk()
    }

    /// Status for hver kostnad: Fikens viderefakturering først, så vanlige fakturaer med samme beløp, så «Oslo dekker»
    private func beregnStatus(kurs: [Kurs], ventende: [Viderefakturering], data: RegnskapData) -> [String: KostnadStatus] {
        var ut: [String: KostnadStatus] = [:]
        var info: [String: VfPost] = [:]
        defer { vfInfo = info }
        let grense = Self.grense
        let ventendePerHandel = Dictionary(grouping: ventende, by: \.handel)
        var rest: [(l: Kurskostnad, sjekket: Bool)] = []
        for k in kurs {
            for (handel, linjer) in Dictionary(grouping: k.kostnader, by: \.handel) {
                // Ventende fra oversikten er ferskest; fakturerte fra kjøpets egen liste
                var ledige: [VfPost] = (ventendePerHandel[handel] ?? []).map {
                    VfPost(id: $0.id, beskrivelse: $0.beskrivelse, netto: $0.netto, kunde: $0.kundeNavn, fakturert: false, utkast: $0.utkastId)
                }
                let ventendeIder = Set(ledige.map(\.id))
                ledige += (poster[handel] ?? []).filter { $0.fakturert && !ventendeIder.contains($0.id) }
                let sjekket = poster[handel] != nil || ventendePerHandel[handel] != nil
                for l in linjer {
                    let i = ledige.firstIndex { abs($0.netto - l.belop) < 0.01 && $0.beskrivelse == (l.tekst ?? "") }
                        ?? ledige.firstIndex { abs($0.netto - l.belop) < 0.01 }
                        ?? (linjer.count == 1 && ledige.count == 1 ? 0 : nil)
                    if let i {
                        let p = ledige.remove(at: i)
                        info[l.id] = p
                        let st: KostnadStatus
                        if p.fakturert { st = .fakturert(kunde: p.kunde) } else if p.utkast != nil { st = .iUtkast(kunde: p.kunde) } else { st = .klar(kunde: p.kunde) }
                        ut[l.id] = st
                    } else if osloMerket.contains(Self.osloNokkel(handel, l.tekst, l.belop)) {
                        ut[l.id] = .oslo
                    } else {
                        rest.append((l, sjekket))
                    }
                }
            }
        }
        // Vanlige fakturaer til slutt og i fast rekkefølge: én fakturalinje forklarer bare én kostnad. Før kunde to
        // kostnader med samme beløp begge stå som «Fakturert på faktura N», og den ene ble aldri fakturert.
        var brukt = Set<String>()
        // Og bare fakturaer til en kunde som faktisk får viderefakturering (kjent fra Fiken): en faktura til en helt
        // annen kunde med samme beløp forklarer ikke kostnaden. Kjennes ingen slike kunder, gjelder regelen som før.
        let kunder = Set((ventende.map(\.kundeNavn) + poster.values.flatMap { $0.map(\.kunde) })
            .map { $0.trimmingCharacters(in: .whitespaces).lowercased() }.filter { !$0.isEmpty })
        for (l, sjekket) in rest.sorted(by: { ($0.l.dato, $0.l.id) < ($1.l.dato, $1.l.id) }) {
            if let f = Self.manueltFakturert(l, data: data, kunder: kunder, brukt: &brukt) {
                ut[l.id] = .manuelt(nr: f.nr ?? 0, kunde: f.kunde ?? "")
            } else if !sjekket || (dag(l.dato) ?? .distantPast) <= grense {
                ut[l.id] = .ukjent
            } else {
                ut[l.id] = .ikkeLagtTil
            }
        }
        return ut
    }

    /// En vanlig faktura (laget for hånd i Fiken) med en linje på samme beløp, utstedt etter kostnaden
    static func manueltFakturert(_ k: Kurskostnad, data: RegnskapData, kunder: Set<String> = [], brukt: inout Set<String>) -> Faktura? {
        guard k.belop > 0, let d = dag(k.dato) else { return nil }
        let fra = Calendar.current.date(byAdding: .day, value: -10, to: d)!
        for f in data.salg {
            guard let u = dag(f.utstedt), u >= fra else { continue }
            if !kunder.isEmpty, !kunder.contains((f.kunde ?? "").trimmingCharacters(in: .whitespaces).lowercased()) { continue }
            for (i, linje) in f.linjer.enumerated() where abs((linje.netto ?? 0) - k.belop) < 0.01 && !brukt.contains("\(f.id)|\(i)") {
                brukt.insert("\(f.id)|\(i)")
                return f
            }
        }
        return nil
    }

    // MARK: Huske fakturerte kjøp på telefonen

    private static let huskNokkel = "kursFakturerteKjop-v1"
    nonisolated private static func lesHusket() -> [Int: [VfPost]] {
        guard let d = UserDefaults.standard.data(forKey: huskNokkel),
              let m = try? JSONDecoder().decode([String: [VfPost]].self, from: d) else { return [:] }
        return Dictionary(uniqueKeysWithValues: m.compactMap { k, v in Int(k).map { ($0, v) } })
    }
    private func husk() {
        let ferdige = poster.filter { !$0.value.isEmpty && $0.value.allSatisfy(\.fakturert) }
        let m = Dictionary(uniqueKeysWithValues: ferdige.map { (String($0.key), $0.value) })
        if let d = try? JSONEncoder().encode(m) { UserDefaults.standard.set(d, forKey: Self.huskNokkel) }
    }

    // MARK: Trolige kjøp (Tor 11.12.2026)

    /// Førte kjøp som trolig hører til det som mangler på kurset (uten dem Tor har sagt nei til)
    /// Alle kurskostnadene fra Fiken, også de som ikke står på noe kurs (forslagslista, KursForslag.swift)
    var alleKostnader: [Kurskostnad] { kostnader }

    /// Tor 12.12.2026: «Ikke aktuell» i forslagslista – huskes per kurs, sammen med de gamle «Hører ikke til»-merkene
    func forslagAvvist(_ f: KursForslag, kurs k: Kurs) -> Bool { f.avvistNokler(k).contains { avvist.contains($0) } }
    func avvisForslag(_ f: KursForslag, kurs k: Kurs, angre: Bool = false) {
        withAnimation(.fjaer) {
            if angre { for n in f.avvistNokler(k) { avvist.remove(n) } } else { avvist.insert("\(k.id)|f-\(f.id)") }
        }
        lagreAvvist(angre ? f.avvistNokler(k) : ["\(k.id)|f-\(f.id)"], angre: angre)
    }
    // MARK: «Ingen middag» o.l. (Tor 15.12.2026: «Jeg må ha en måte å krysse av på om det ikke er noen middag eller
    // evt andre ting som skal faktureres før jeg sender fakturaen.») Lagres som avvist-nøkkel «<kurs>|ingen-<kategori>».
    func ingen(_ kat: Kurs.Kategori, kurs k: Kurs) -> Bool { avvist.contains("\(k.id)|ingen-\(kat.rawValue)") }
    func settIngen(_ kat: Kurs.Kategori, kurs k: Kurs, angre: Bool = false) {
        let n = "\(k.id)|ingen-\(kat.rawValue)"
        withAnimation(.fjaer) { if angre { avvist.remove(n) } else { avvist.insert(n) } }
        lagreAvvist([n], angre: angre)
    }
    /// Kategoriene som står oransje («mangler») eller grått (hotell uten tegn) på kurssiden – samme regel som merkene
    func manglerKategorier(_ k: Kurs) -> [(kat: Kurs.Kategori, tekst: String)] {
        let forventet = Dictionary(k.forventet.map { ($0.0, $0.1) }, uniquingKeysWith: max)
        return [Kurs.Kategori.lunsj, .middag, .hotell, .lokale, .annet].compactMap { kat in
            let har = k.kostnader.filter { $0.kategori == kat && tilstand($0) != .oslo }
            let skal = forventet[kat] ?? 0
            if kat == .hotell && har.isEmpty && skal == 0 && k.sjekkHotell { return (kat, "Hotell ikke sjekket") }
            if har.count < skal { return (kat, skal > 1 ? "\(kat.rawValue) \(har.count) av \(skal)" : "\(kat.rawValue) mangler") }
            return nil
        }
    }

    /// Angre «Knytt til kurset» for et ført kjøp
    func fjernKnytting(_ handel: Int) {
        knyttet[handel] = nil
        lagreKnyttet()
    }

    func trolige(_ k: Kurs) -> [Kurs.Kategori: [Trolig]] {
        let brukt = Set(kurs.flatMap { $0.kostnader.map(\.handel) })
        return TroligFinner.kjop(kandidatKjop, kurs: k, brukt: brukt).mapValues { liste in liste.filter { t in !erAvvist(t, kurs: k) } }
    }
    func erAvvist(_ t: Trolig, kurs k: Kurs) -> Bool { avvist.contains("\(k.id)|t-\(t.id)") }
    /// En ikke-ført banklinje Tor har sagt ikke hører til kurset (Tor 11.12.2026: «helt umulig å fjerne disse»)
    func erAvvist(linje l: Banklinje, kurs k: Kurs) -> Bool { avvist.contains("\(k.id)|l-\(l.id)") }
    func avvisLinje(_ l: Banklinje, kurs k: Kurs, angre: Bool = false) {
        let n = "\(k.id)|l-\(l.id)"
        withAnimation(.fjaer) { if angre { avvist.remove(n) } else { avvist.insert(n) } }
        lagreAvvist([n], angre: angre)
    }
    func avvisTrolig(_ t: Trolig, kurs k: Kurs, angre: Bool = false) {
        let n = "\(k.id)|t-\(t.id)"
        withAnimation(.fjaer) { if angre { avvist.remove(n) } else { avvist.insert(n) } }
        lagreAvvist([n], angre: angre)
    }

    /// Kjøpene Tor har knyttet til et kurs, som kurskostnader med kategorien de ble knyttet som
    private func knyttedeKostnader() -> [Kurskostnad] {
        knyttet.compactMap { h, v in
            guard let k = kandidatKjop.first(where: { $0.handel == h }) else { return nil }
            let kat = v.split(separator: "|").dropFirst().first.map(String.init) ?? ""
            return Kurskostnad(handel: h, dato: k.dato, leverandor: k.leverandor,
                               tekst: kat.isEmpty ? k.tekst : "\(kat): \(k.tekst ?? "")", konto: k.konto, belop: k.belop)
        }
    }

    /// Knytter et ført kjøp til kurset (huskes på telefonen) og merker det til viderefakturering hvis det ikke er det
    func knytt(_ t: Trolig, til k: Kurs, merkTil kunde: Int?, web: FikenWeb) async throws {
        guard case .kjop(let kj) = t.kilde else { return }
        if let kunde {
            try await web.viderefakturer(handel: kj.handel, kunde: kunde, belop: kj.belop)
            poster[kj.handel] = nil
            kandidatVf[kj.handel] = nil
        }
        knyttet[kj.handel] = "\(k.id)|\(t.kategori.rawValue)"
        lagreKnyttet()
    }

    /// Henter Fikens viderefakturering for de kjøpene som foreslås, så kortet kan si om de er merket og fakturert
    private func hentKandidatVf(kurs alle: [Kurs]) async {
        do {
            let d = try await API.rpc("regnskap_kjop_fakturert")
            fakturerteKjop = Set(try JSONDecoder().decode([Int].self, from: d))
        } catch {
            // Bakgrunnsarbeid: lista over fakturerte kjøp beholdes som den var. Ikke stille – lagres i app_feil (21.12.2026)
            if !erAvbrutt(error) { API.loggFeil("Kurs: fakturerte kjøp ble ikke hentet fra Supabase: \(norskFeil(error))", sted: "kurs") }
        }
        let grense = Self.grense
        let brukt = Set(alle.flatMap { $0.kostnader.map(\.handel) })
        let handler = Set(alle.filter { $0.start > grense }.flatMap { k in
            TroligFinner.kjop(kandidatKjop, kurs: k, brukt: brukt).values.flatMap { $0 }.compactMap { t -> Int? in
                if case .kjop(let kj) = t.kilde { return kj.handel } else { return nil }
            }
        }).filter { h in !(kandidatVf[h]?.contains(where: { v in v.fakturert }) ?? false) }
        guard let web = vfWeb else { return }
        let sortert = handler.sorted()
        let svarene = await hentSamtidig(sortert.map { ($0, "viderefaktureringAvKjop?handel=\($0)&cmd=forHandel") }, web: web)
        // Samles lokalt og legges ut én gang – før ga hvert kjøp sin egen melding til skjermene (yt-regnskap-15)
        var ny = kandidatVf
        for h in sortert {
            guard let svar = svarene[h] else { continue }
            ny[h] = svar.a.map { x in
                KandidatVf(kunde: x["kunde"]["navn"].s ?? "", fakturert: x["dto"]["faktura"].finnes,
                           utkast: x["dto"]["fakturautkast"].i != nil,
                           faktura: x["dto"]["faktura"].i ?? x["dto"]["faktura"]["id"].i,
                           id: x["dto"]["id"].i, kundeId: x["kunde"]["id"].i, kjopLinje: x["dto"]["kjop"].i,
                           utkastId: x["dto"]["fakturautkast"].i, beskrivelse: x["beskrivelse"].s,
                           netto: x["netto"].d ?? x["dto"]["netto"].d)
            }
        }
        kandidatVf = ny
    }
    private var vfWeb: FikenWeb?

    // MARK: Lagt til feil kurs eller annet utkast (Tor 11.12.2026)

    /// Kurset Tor selv har knyttet kjøpet til, om noe
    func knyttetKurs(_ handel: Int) -> String? { knyttet[handel]?.split(separator: "|").first.map(String.init) }

    /// Kurset hver kostnad står på (handel → kurs-id)
    private var kursAv: [Int: String] {
        var ut: [Int: String] = [:]
        for k in kurs { for c in k.kostnader where ut[c.handel] == nil { ut[c.handel] = k.id } }
        return ut
    }

    /// Ser ut fra teksten i viderefaktureringen, eller de andre linjene i samme utkast, om linja hører til et annet kurs
    func annetKurs(beskrivelse: String?, utkast: Int?, fakturert: Bool, handel: Int, dato: Date, her: Kurs) -> AnnetKurs? {
        if knyttetKurs(handel) == her.id { return nil }
        let hvordan = fakturert ? "Fakturert" : (utkast != nil ? "I fakturautkast" : "Merket")
        if let b = beskrivelse, let k = KursHenvisning.kurs(tekst: b, dato: dato, alle: kurs, her: her) {
            return AnnetKurs(kurs: k, hvordan: hvordan, grunn: "Teksten i Fiken: «\(b)»", fakturert: fakturert)
        }
        if let u = utkast, !fakturert {
            let av = kursAv
            let andre = ventende.filter { $0.utkastId == u && $0.handel != handel }.compactMap { av[$0.handel] }
            if !andre.isEmpty, !andre.contains(her.id) {
                let flest = Dictionary(grouping: andre, by: { $0 }).max { a, b in a.value.count < b.value.count }?.key
                if let id = flest, let k = kurs.first(where: { $0.id == id }) {
                    return AnnetKurs(kurs: k, hvordan: hvordan, grunn: "De andre linjene i utkastet hører til det kurset", fakturert: false)
                }
            }
        }
        return nil
    }

    func annetKurs(_ k: Kurskostnad, her: Kurs) -> AnnetKurs? {
        guard let p = vfInfo[k.id], let d = dag(k.dato) else { return nil }
        return annetKurs(beskrivelse: p.beskrivelse, utkast: p.utkast, fakturert: p.fakturert, handel: k.handel, dato: d, her: her)
    }

    private func lagreKnyttet() {
        let gammel = UserDefaults.standard.dictionary(forKey: Self.knyttetNokkel) as? [String: String] ?? [:]
        let ny = Dictionary(uniqueKeysWithValues: knyttet.map { (String($0.key), $0.value) })
        UserDefaults.standard.set(ny, forKey: Self.knyttetNokkel)
        ValgLager.delt.endret(.knyttet, fra: gammel, til: ny)
    }

    /// Valgene fra databasen (også fra den andre enheten). Svarer den ikke, gjelder kopien på enheten.
    func hentValg(maksAlder: TimeInterval = 0) async {
        guard let v = await ValgLager.delt.hent(maksAlder: maksAlder) else { return }
        let k = v[.knyttet] ?? [:]
        let nye = k.reduce(into: [Int: String]()) { if let h = Int($1.key) { $0[h] = $1.value } }
        if nye != knyttet {
            objectWillChange.send()
            knyttet = nye
            UserDefaults.standard.set(k, forKey: Self.knyttetNokkel)
        }
        let venter = (v[.vfVenter] ?? [:]).keys.compactMap { Int($0) }.sorted().map(String.init).joined(separator: ",")
        if venter != UserDefaults.standard.string(forKey: ValgLager.Slag.vfVenter.lokalNokkel) ?? "" {
            UserDefaults.standard.set(venter, forKey: ValgLager.Slag.vfVenter.lokalNokkel)
        }
    }

    /// Flytter kostnaden til kurset: tas ut av et annet utkast (linja legges inn igjen til samme kunde) og knyttes hit
    /// Samme som flyttTil (én kode for begge, gjennomgang 21.12.2026). Knyttes hit også når «inn igjen» feiler, så
    /// kostnaden står på riktig kurs (som «ikke lagt til»), men ikke når selve uttaket feilet (feiljakt 13.12.2026).
    func flyttHit(_ k: Kurskostnad, kurs her: Kurs, web: FikenWeb) async throws {
        try await flyttTil(k, til: her, web: web)
    }

    /// Ut og inn igjen av viderefaktureringen (feiljakt 12.12, K4): feiler «inn», prøves det én gang til (ikke ved uklar
    /// feil), og ellers sies det nøyaktig hva som mangler – før ble linja stående ute med bare en generell feilmelding.
    private func utOgInn(belop: Double, ut: () async throws -> Void, inn: () async throws -> Void, etterUt: () -> Void = {}) async throws {
        try await ut()
        etterUt()
        do { try await inn() } catch {
            if FikenWeb.uklart(error) {
                throw FikenWeb.Feil(errorDescription: "Uvisst om linja på \(kr(belop)) ble lagt inn igjen i viderefaktureringen. Sjekk kjøpet i Fiken.")
            }
            try? await Task.sleep(for: .seconds(1))
            do { try await inn() } catch {
                throw FikenWeb.Feil(errorDescription: "Linja på \(kr(belop)) ble tatt ut av viderefaktureringen, men Fiken tok den ikke inn igjen (\(norskFeil(error))). Legg kjøpet til viderefakturering på nytt.")
            }
        }
    }

    // MARK: Feil datoer (Tor 12.12.2026: to listekurs gikk ut på én faktura – hotellet og bilen fra 7.–8. okt.
    // lå på kurset 14.–15. okt. fordi appen bare så på datoen kjøpet var ført)

    /// Kostnader på kurset der bilaget sier andre dager enn kurset. «Riktig her» (knyttet til kurset) teller ikke.
    func feilDato(_ kurs: Kurs) -> [Kurskostnad] {
        kurs.kostnader.filter { kurs.passer($0) == false && knyttetKurs($0.handel) != kurs.id }
    }

    /// Kurset bilagets dager peker på (annet enn `unntatt`), om appen kjenner det
    func kursFor(_ k: Kurskostnad, unntatt: Kurs) -> Kurs? {
        kurs.first { $0.id != unntatt.id && $0.passer(k) == true && $0.type == unntatt.type }
            ?? kurs.first { $0.id != unntatt.id && $0.passer(k) == true }
    }

    /// Flytter kostnaden fra dette kurset til kurset datoene peker på (ut av utkastet her, inn igjen til samme kunde)
    func flyttTil(_ k: Kurskostnad, til ny: Kurs, web: FikenWeb) async throws {
        let knytt = { self.knyttet[k.handel] = "\(ny.id)|"; self.lagreKnyttet() }   // ikke når uttaket feilet (feiljakt 13.12.2026)
        if let p = vfInfo[k.id], !p.fakturert, p.utkast != nil, let v = ventende.first(where: { $0.id == p.id }) {
            try await utOgInn(belop: v.netto, ut: { try await self.fjernFraUtkast(vf: v.id, utkastId: v.utkastId, web: web); try await self.taUt(v, web: web) }, inn: { try await self.leggInnIgjen(v, web: web) }, etterUt: knytt)
        } else { knytt() }
    }

    /// Samme for et foreslått kjøp («Trolig denne») som står merket til et annet kurs
    func flyttHit(_ t: Trolig, kurs her: Kurs, web: FikenWeb) async throws {
        guard case .kjop(let kj) = t.kilde else { return }
        for v in kandidatVf[kj.handel] ?? [] where !v.fakturert && v.utkastId != nil {
            guard let id = v.id, let linje = v.kjopLinje, let kunde = v.kundeId else { continue }
            // Linjas eget beløp, ikke hele kjøpets (kjøp med flere linjer ble lagt inn med hele summen på hver)
            let belop = v.netto ?? kj.belop
            try await utOgInn(belop: belop,
                              ut: { try await self.fjernFraUtkast(vf: id, utkastId: v.utkastId, web: web); _ = try await web.delete("viderefaktureringAvKjop/\(id)") },
                              inn: { _ = try await web.post("viderefaktureringAvKjop", ["kjop": kj.handel, "kunde": kunde, "linjer": [["linje": linje, "belop": belop]]]) })
        }
        kandidatVf[kj.handel] = nil
        try await knytt(t, til: her, merkTil: nil, web: web)
    }

    /// Merke i `knyttet` for en kostnad som ikke hører til noe kurs
    static let ingenKurs = "ingen"

    /// Tor 12.12.2026: kostnaden hører ikke til kurset (angre = tilbake til der datoene plasserer den)
    func ikkeKurs(_ k: Kurskostnad, angre: Bool = false) {
        knyttet[k.handel] = angre ? nil : "\(Self.ingenKurs)|"
        lagreKnyttet()
    }

    /// Tor 12.12.2026: kostnaden skal ikke viderefaktureres likevel – ut av fakturautkastet og viderefaktureringen,
    /// og foreningen dekker den selv. Svarer med linja som ble tatt ut (til Angre), nil når den ikke lå på viderefakturering.
    func ikkeViderefakturer(_ k: Kurskostnad, web: FikenWeb) async throws -> Viderefakturering? {
        if let p = vfInfo[k.id], !p.fakturert, let v = ventende.first(where: { $0.id == p.id }) {
            try await dekkSelv(v, web: web)
            return v
        }
        try await merkOslo(k, dekker: true)
        return nil
    }

    /// Angre for ikkeViderefakturer: linja legges inn igjen til samme kunde, og Oslo-merket fjernes
    func angreIkkeViderefakturer(_ k: Kurskostnad, _ v: Viderefakturering?, web: FikenWeb) async throws {
        if let v { try await leggInnIgjen(v, web: web) }
        try await merkOslo(k, dekker: false)
    }

    /// Tor sier kostnaden hører til det andre kurset (nil = angre)
    func horerTil(_ k: Kurskostnad, kurs: Kurs?) {
        knyttet[k.handel] = kurs.map { "\($0.id)|" }
        lagreKnyttet()
    }

    // MARK: Handlinger

    /// Legger en kostnad til viderefakturering til en kunde
    func viderefakturer(_ k: Kurskostnad, til kunde: Int, web: FikenWeb) async throws {
        try await web.viderefakturer(handel: k.handel, kunde: kunde, belop: k.belop)
        poster[k.handel] = nil
    }

    /// Tar en linje ut av viderefaktureringen (f.eks. gamle poster som aldri skal faktureres)
    func taUt(_ v: Viderefakturering, web: FikenWeb) async throws {
        try await web.delete("viderefaktureringAvKjop/\(v.id)")
        poster[v.handel] = nil
    }

    /// Legger en linje som er tatt ut, inn igjen til samme kunde (Angre-boblen)
    func leggInnIgjen(_ v: Viderefakturering, web: FikenWeb) async throws {
        guard let linje = v.kjopLinje else { throw FikenWeb.Feil(errorDescription: "Fant ikke kjøpslinja – legg den til igjen i Fiken.") }
        try await web.post("viderefaktureringAvKjop", ["kjop": v.handel, "kunde": v.kundeId, "linjer": [["linje": linje, "belop": v.netto]]])
        poster[v.handel] = nil
    }

    /// Merker en kostnad «Oslo dekker selv» (unntak – forbundet dekker normalt alt ved kurs) – eller angrer det
    func merkOslo(_ k: Kurskostnad, dekker: Bool) async throws {
        _ = try await API.rpc("regnskap_kurs_oslo_sett", ["p_handel": k.handel, "p_tekst": k.tekst ?? "", "p_belop": k.belop, "p_dekker": dekker])
        let n = Self.osloNokkel(k.handel, k.tekst, k.belop)
        if dekker { osloMerket.insert(n) } else { osloMerket.remove(n) }
        withAnimation(.fjaer) { status[k.id] = dekker ? .oslo : .ikkeLagtTil }
    }

    /// Viser kostnaden som lagt til viderefakturering med en gang – hentingen etterpå gir Fikens egen status
    func merkLagtTil(_ k: Kurskostnad, kunde: String) {
        withAnimation(.fjaer) { status[k.id] = .klar(kunde: kunde) }
    }

    /// Lager et fakturautkast i Fiken av linjene, slik Fiken gjør det fra viderefaktureringen.
    /// Bare et utkast: ingenting føres i regnskapet og ingenting sendes. Svarer med utkastets uuid.
    func lagUtkast(_ valgte: [Viderefakturering], kundeId: Int, fakturatekst: String,
                   linjetekster: [Int: String], web: FikenWeb) async throws -> String {
        guard !valgte.isEmpty else { throw FikenWeb.Feil(errorDescription: "Ingen linjer valgt.") }
        let svar = try await web.post("fakturautkast?kunde=\(kundeId)&cmd=tilKunde")
        guard let uuid = svar["uuid"].s else { throw FikenWeb.Feil(errorDescription: "Fiken laget ikke noe fakturautkast.") }
        do {
            try await opprettVarelinjer(valgte, uuid: uuid, web: web)
            guard var dto = try await web.get("fakturautkast/\(uuid)").v as? [String: Any] else {
                throw FikenWeb.Feil(errorDescription: "Fant ikke fakturautkastet igjen i Fiken.")
            }
            dto["kommentar"] = fakturatekst
            if var linjer = dto["varelinjer"] as? [[String: Any]] {
                for i in linjer.indices {
                    let vf = (linjer[i]["viderefakturering"] as? NSNumber)?.intValue
                        ?? (linjer[i]["viderefaktureringAvKjop"] as? NSNumber)?.intValue
                    if let vf, let ny = linjetekster[vf]?.trimmingCharacters(in: .whitespacesAndNewlines), !ny.isEmpty {
                        linjer[i]["beskrivelse"] = ny
                    }
                }
                dto["varelinjer"] = linjer
            }
            try await web.post("fakturautkast/\(uuid)", dto)
        } catch {
            // Rydd opp: et halvferdig utkast skal ikke bli liggende og holde på linjene
            try? await web.delete("fakturautkast/\(uuid)")
            throw error
        }
        for v in valgte { poster[v.handel] = nil }
        return uuid
    }

    /// Legger viderefaktureringslinjer inn i et fakturautkast som finnes fra før (samme kall som lagUtkast bruker)
    func leggIUtkast(_ valgte: [Viderefakturering], uuid: String, web: FikenWeb) async throws {
        try await opprettVarelinjer(valgte, uuid: uuid, web: web)
        for v in valgte { poster[v.handel] = nil }
    }

    /// Fikens «opprett varelinjer fra viderefaktureringen» – brukt av både lagUtkast og leggIUtkast (én kopi, 21.12.2026).
    /// Prøver uten mva-behandling når Fiken avviser «fritatt»; ikke når det er uklart om første forsøk gikk.
    private func opprettVarelinjer(_ valgte: [Viderefakturering], uuid: String, web: FikenWeb) async throws {
        var body: [String: Any] = [
            "fakturautkastUuid": uuid,
            "kjopLinjer": valgte.map(\.id),
            "kjoreturLinjer": [Int](),
            "ansattReiseGodtgjorelseLinjer": [Int](),
            "kontoOgMvaKode": ["kontokode": "3291", "mvaKode": "SALG_FRITATT_FOR_MVA_UTENFOR_AVGIFTSOMRÅDET"],
            "kommentarMedStrekning": false,
            "kommentarMedDatoOgKm": false,
        ]
        do {
            try await web.post("fakturautkast/viderefaktureringTilKundeOversikt/opprettFakturautkastVarelinjer", body)
        } catch {
            // Uklart om første forsøk gikk (tidsavbrudd): ikke send linjene en gang til
            if FikenWeb.uklart(error) { throw error }
            body["kontoOgMvaKode"] = ["kontokode": "3291", "mvaKode": "SALG_INNTEKTER_UTEN_MVABEHANDLING"]
            try await web.post("fakturautkast/viderefaktureringTilKundeOversikt/opprettFakturautkastVarelinjer", body)
        }
    }

    /// Sletter et fakturautkast i Fiken. Linjene går tilbake til viderefaktureringen.
    /// «Tapt»: linja tas ut av fakturautkastet og av viderefaktureringen, og foreningen dekker kostnaden selv
    /// (Tor 11.12.2026: middagen 8.1.2025 ble aldri fakturert – «for lenge siden», vi dekker den selv).
    /// Var den eneste linja i utkastet, slettes utkastet.
    func dekkSelv(_ v: Viderefakturering, web: FikenWeb) async throws {
        try await fjernFraUtkast(vf: v.id, utkastId: v.utkastId, web: web)
        try await web.delete("viderefaktureringAvKjop/\(v.id)")
        poster[v.handel] = nil
        // Bare linja som ble tatt ut merkes – kjøpet kan ha flere kurslinjer (gjennomgang 12.12.2026).
        // Finnes ingen linje med samme beløp, merkes kjøpet som før.
        let samme = kostnader.filter { $0.handel == v.handel }
        let treff = samme.filter { abs($0.belop - v.netto) < 0.01 }
        // Samme beløp to ganger (to hotellrom): teksten avgjør hvilken, ellers ble feil rom merket (feiljakt 2026-12-22-ko-regnskap-36)
        let rett = treff.first { ($0.tekst ?? "").trimmingCharacters(in: .whitespaces) == v.beskrivelse.trimmingCharacters(in: .whitespaces) } ?? treff.first
        for k in (rett.map { [$0] } ?? samme) {
            // Ikke stille (gjennomgang 21.12.2026, gk-regnskap-1-11): linja er alt tatt ut i Fiken, så det kastes ikke
            // en feil her (da ville resten stoppet) – merket prøves igjen fra banneret på kurssiden
            do { try await merkOslo(k, dekker: true) } catch {
                osloIgjen.append(k)
                osloFeil = "Linja er tatt ut av viderefaktureringen i Fiken, men Supabase lagret ikke «Oslo dekker» (\(norskFeil(error))). Uten merket står kostnaden som «ikke lagt til»."
            }
        }
    }

    /// «Oslo dekker» som ikke ble lagret etter at linja var tatt ut av viderefaktureringen (vises som banner på kurset)
    @Published var osloFeil: String?
    private var osloIgjen: [Kurskostnad] = []

    /// Prøv igjen fra banneret: lagrer merkene som manglet
    func provOsloIgjen() async {
        let liste = osloIgjen
        osloIgjen = []
        var sisteFeil: Error?
        for k in liste {
            do { try await merkOslo(k, dekker: true) } catch { osloIgjen.append(k); sisteFeil = error }
        }
        if let sisteFeil {
            osloFeil = "Supabase lagret fortsatt ikke «Oslo dekker» for \(osloIgjen.count) \(osloIgjen.count == 1 ? "kostnad" : "kostnader") (\(norskFeil(sisteFeil)))."
        }
    }

    /// Tar varelinja for en viderefakturering ut av fakturautkastet den ligger i (sletter utkastet når den var den eneste)
    private func fjernFraUtkast(vf: Int, utkastId: Int?, web: FikenWeb) async throws {
        guard let uid = utkastId else { return }
        // Utkastet er ikke hentet (et kall feilet under lasting): da ville linja blitt slettet uten å tas ut av utkastet
        guard let u = utkast[uid] else {
            throw FikenWeb.Feil(errorDescription: "Fant ikke fakturautkastet linja ligger i. Oppdater kurssiden og prøv igjen.")
        }
        guard var dto = try await web.get("fakturautkast/\(u.uuid)").v as? [String: Any] else {
            // Ikke stille: linja ville blitt slettet fra viderefaktureringen, men stått igjen i utkastet og blitt fakturert
            throw FikenWeb.Feil(errorDescription: "Fikk ikke lest fakturautkastet linja ligger i. Prøv igjen.")
        }
        let vl = (dto["varelinjer"] as? [[String: Any]] ?? []).filter {
            (($0["viderefakturering"] ?? $0["viderefaktureringAvKjop"]) as? NSNumber)?.intValue != vf
        }
        if vl.isEmpty {
            try await web.delete("fakturautkast/\(u.uuid)")
        } else {
            dto["varelinjer"] = vl
            try await web.post("fakturautkast/\(u.uuid)", dto)
        }
    }

    func slettUtkast(_ u: Fakturautkast, web: FikenWeb) async throws {
        try await web.delete("fakturautkast/\(u.uuid)")
        for v in ventende where v.utkastId == u.id { poster[v.handel] = nil }
    }
}

// MARK: - Små byggeklosser

/// Farget firkant med hvitt symbol, som i Innstillinger
struct Ikonboks: View {
    let symbol: String
    let farge: Color
    var body: some View {
        Image(systemName: symbol)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.white)
            .frame(width: 30, height: 30)
            .background(farge.gradient, in: .rect(cornerRadius: 7))
            .accessibilityHidden(true)
    }
}

/// Status som liten farget tekst med symbol
struct StatusMerke: View {
    let status: KostnadStatus
    var body: some View {
        Label(status.tekst, systemImage: status.ikon)
            .font(.footnote.weight(.medium))
            .foregroundStyle(status.farge)
            .labelStyle(.titleAndIcon)
    }
}

/// Én kurskostnad: kategori i farge, kort tittel, leverandør og dato, beløp, status og teksten fra Fiken
struct KostnadRad: View {
    let k: Kurskostnad
    let status: KostnadStatus?
    /// Tor 14.12.2026 (siste skisse): liten grønn hake = bekreftet til kurset, grå = ikke ennå, nil = ingen hake
    var bekreftet: Bool? = nil
    @ObservedObject private var navn = BilagInfoLager.delt

    /// Tor 14.12.2026 (siste skisse): navnet Tor har gitt kjøpet, ellers leverandøren, ellers stedet fra teksten i Fiken
    /// eller bilaget, ellers teksten i Fiken. Kategorien står bare liten under (og som ikon) – aldri som tittel når noe
    /// annet finnes. «Kontantkjøp» vises ikke.
    private var egetNavn: String? { navn.navn["kjop:\(k.handel)"].flatMap { $0.isEmpty ? nil : $0 } }
    private var tittel: String {
        if let n = egetNavn { return n }
        let lev = k.leverandor == "cash_purchase" ? "" : (k.leverandor ?? "")
        if !lev.isEmpty { return lev }
        if let s = k.sted { return s }
        if let t = k.tekst?.trimmingCharacters(in: .whitespaces), !t.isEmpty { return t }
        return k.tittel
    }
    private var underlinje: String {
        [k.kategori == .annet ? "" : k.kategori.rawValue, datoTekst(k.dato)].filter { !$0.isEmpty }.joined(separator: " · ")
    }
    /// Teksten i Fiken bare når den sier noe tittelen ikke sier (navnet Tor ga, eller detaljer som navn på hotellet)
    private var iFiken: String? {
        guard let t = k.tekst, !t.isEmpty, t != tittel, k.sted == nil || egetNavn != nil else { return nil }
        return egetNavn != nil ? t : k.detalj.flatMap { $0 == tittel ? nil : $0 }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Ikonboks(symbol: k.kategori.ikon, farge: k.kategori.farge)
            VStack(alignment: .leading, spacing: 3) {
                // Beløpet ved siden av tittelen så lenge tittelen får minst 110 pt (Tor 13.12.2026: 170 ga unødvendige linjeskift)
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(tittel).font(.headline)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(minWidth: 0, idealWidth: 110, maxWidth: .infinity, alignment: .leading)
                        Text(kr(k.belop)).font(.headline).monospacedDigit().fixedSize()
                        hake
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(tittel).font(.headline).fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: 6) { Text(kr(k.belop)).font(.headline).monospacedDigit().fixedSize(); hake }
                    }
                }
                Text(underlinje).font(.subheadline).foregroundStyle(.secondary)
                if let status { StatusMerke(status: status) }
                if let t = iFiken {
                    Text("I Fiken: \(t)").font(.caption).foregroundStyle(.tertiary)
                }
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
        .accessibilityValue(bekreftet == true ? "Bekreftet til kurset" : bekreftet == false ? "Ikke bekreftet" : "")
    }

    @ViewBuilder private var hake: some View {
        if let b = bekreftet {
            Image(systemName: "checkmark.circle.fill")
                .font(.subheadline)
                .foregroundStyle(b ? Color.green : Color.secondary.opacity(0.45))
                .accessibilityHidden(true)
        }
    }
}

/// Grønn hake for en utgift som er klar (lagt til viderefakturering, i utkast eller fakturert)
struct SjekkRad: View {
    let k: Kurskostnad
    let status: KostnadStatus
    var body: some View {
        HStack(spacing: 12) {
            // Utkast er ikke ferdig (Tor 11.12.2026): blå klokke, ikke samme grønne hake som det som er fakturert
            Image(systemName: { if case .iUtkast = status { return "clock.fill" }; return "checkmark.circle.fill" }())
                .font(.title2).foregroundStyle({ if case .iUtkast = status { return Color.blue }; return Color.green }())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(k.tittel).font(.headline)
                // Tor 11.12.2026: dato, «Klar», forbundet og «Kontantkjøp» er unødvendig. Vis bare det som skiller linjene:
                // hvem/hva teksten i Fiken gjelder (navnene på hotellregningen), ellers leverandøren, og status bare når
                // den er noe annet enn «klar til forbundet» (haken sier det).
                let under = [k.detalj ?? (k.leverandor == "cash_purchase" ? "" : (k.leverandor ?? "")), status.avvik ?? ""]
                    .filter { !$0.isEmpty }.joined(separator: " · ")
                if !under.isEmpty {
                    Text(under).font(.subheadline).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 8)
            Text(kr(k.belop)).font(.headline).monospacedDigit()
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}

/// Oransje kort for noe som mangler: hva det er, hvorfor appen tror det, og knappen som løser det
struct ManglerKort<Knapper: View>: View {
    let symbol: String
    let tittel: String
    let under: String
    /// Oransje: noe Tor skal gjøre. Rødt bare for det han selv har avvist (Tor 12.12.2026, gjennomgang 21.12.2026)
    var farge: Color = .orange
    /// Lyser kort opp når man går tilbake fra en side åpnet herfra (samme merke i `.apnetFra`, SistApnet.swift)
    var merke: String? = nil
    @ViewBuilder let knapper: () -> Knapper
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: symbol)
                    .font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                    .frame(width: 30, height: 30)
                    .background(farge.gradient, in: Circle())
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(tittel).font(.headline).foregroundStyle(farge).fixedSize(horizontal: false, vertical: true)
                    Text(under).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            knapper()
                .font(.subheadline.weight(.semibold))
                .padding(.leading, 42)
        }
        .padding(.vertical, 4)
        .listRowBackground(ZStack { farge.opacity(farge == .red ? 0.18 : 0.10); SistApnetLys(merke: merke) })
    }
}

/// Et steg som ikke er aktivt ennå (grått nummer), i kortene for kjøp uten kvittering (Tor 11.12.2026)
struct KvitteringSteg: View {
    let nr: Int
    let tekst: String
    var body: some View {
        Label(tekst, systemImage: "\(nr).circle").foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
    }
}

/// «10.9.»
/// «9.12.» – felles tallDato (13.12.2026)
func datoKort(_ s: String) -> String {
    guard dag(s) != nil else { return "" }
    return tallDato(s, utenAar: true) + "."
}

extension KvitteringForesporsel {
    /// For et kjøp som er ført uten kvittering
    static func lag(_ k: Kurskostnad) -> KvitteringForesporsel {
        let l = Banklinje(J(["id": k.handel, "tittel": k.tittel, "tekst": k.tekst ?? k.tittel, "dato": k.dato, "linjeBelop": -k.belop]))
        return lag(l, mottaker: k.leverandor == "cash_purchase" ? nil : k.leverandor, epost: nil)
    }
}

/// En linje på viderefakturering som ikke hører til en kurskostnad appen kjenner
/// En viderefaktureringslinje: samme rad som kostnadene på kurssiden (KostnadRad), ikke en egen variant
/// (Tor 13.12.2026: «ikke bygg den på nytt – bruk samme kode så en retting ett sted blir lik andre steder»)
struct VfRad: View {
    let v: Viderefakturering
    var body: some View {
        KostnadRad(k: Kurskostnad(handel: v.handel, dato: v.dato, leverandor: nil, tekst: v.beskrivelse, konto: nil, belop: v.netto),
                   status: nil)
    }
}

/// Stor, tydelig knapp i en liste (fylt = hovedhandling)
struct ListeKnapp: View {
    let tittel: String
    let symbol: String
    var fylt = true
    let handling: () -> Void
    var body: some View {
        Group {
            if fylt {
                Button(action: handling) { HStack(spacing: 6) { Image(systemName: symbol); Text(tittel).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true) }.frame(maxWidth: .infinity, minHeight: 34) }
                    .buttonStyle(.borderedProminent)
            } else {
                Button(action: handling) { HStack(spacing: 6) { Image(systemName: symbol); Text(tittel).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true) }.frame(maxWidth: .infinity, minHeight: 34) }
                    .buttonStyle(.bordered)
            }
        }
        .font(.body.weight(.semibold))
        .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
    }
}

// MARK: - Oversikten

/// Kursene og viderefaktureringen som seksjoner – brukt både i Salg (Tor 11.12.2026: «ikke ha viderefaktureringer
/// i en undermeny», samme side som fakturautkastene, i egne kort) og på Kurs-siden fra Superføring. Én kode, samme design.
struct KursSeksjoner: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var sm: SuperforingModell
    @EnvironmentObject var web: FikenWeb
    @EnvironmentObject var disk: GoogleDisk
    @ObservedObject private var m = KursModell.delt
    @Binding var butikkSide: ButikkValg?
    var visFerdige = true

    var undertittel: String { Self.undertittel(m) }
    static func undertittel(_ m: KursModell) -> String {
        if m.laster {
            if let f = m.framdrift, f.totalt > 0 { return "Sjekker Fiken: \(f.ferdig) av \(f.totalt) kjøp" }
            return "Oppdaterer"
        }
        let klare = m.kurs.filter { !m.tilFaktura($0).isEmpty }
        let sum = klare.flatMap { m.tilFaktura($0) }.reduce(0) { $0 + $1.netto }
        return klare.isEmpty ? "Ingen kurs venter på faktura" : "\(medTall(klare.count, "kurs klart", "kurs klare")) til faktura · \(kr(sum))"
    }

    private struct AnnetUtkast { let id: Int; let tittel: String }
    /// Fakturautkast med viderefakturering som ikke hører til et kurs (f.eks. Make), med fakturateksten som navn
    private var annetUtkast: [AnnetUtkast] {
        Set(m.annet.compactMap(\.utkastId)).sorted().map { id in
            let u = m.utkast[id]
            let tekst = (u?.tekst ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return AnnetUtkast(id: id, tittel: !tekst.isEmpty ? tekst : (u.map { Fakturautkastene.kortNavn($0.til) } ?? "i Fiken"))
        }
    }

    var body: some View {
        // Klare og de som ligger i fakturautkast er én liste, eldste først (Tor 11.12.2026: «For meg er det det samme»)
        let klare = m.kurs.filter { !m.tilFaktura($0).isEmpty }
        let mangler = m.kurs.filter { m.tilFaktura($0).isEmpty && !m.ikkeLagtTil($0).isEmpty && !m.sendt($0) }
        let butikker = m.manglerKvittering(sm: sm)

        Group {
            if web.innlogget != true {
                Section {
                    Label("Logg inn på Fiken i Superføring for å se viderefaktureringen", systemImage: "person.crop.circle.badge.exclamationmark")
                        .foregroundStyle(.orange)
                }
            }
            // Kritisk (Tor 11.12.2026): uten kalenderen er kursene gjettet ut fra kostnadene, og kostnader havner på
            // feil kurs. Det skal ikke gå an å overse – kort øverst, med grunnen og knappen som retter det.
            // Oransje, ikke rødt: rødt er bare for det Tor selv har avvist (gjennomgang 21.12.2026)
            if !disk.innlogget || m.kalenderFeil != nil {
                Section {
                    ManglerKort(symbol: "calendar.badge.exclamationmark",
                                tittel: "Kalenderen er ikke lest – kursene under er gjettet",
                                under: [m.kalenderFeil ?? disk.utloggetGrunn ?? "Appen er ikke logget inn med Google.",
                                        "Ikke lag fakturaer før dette er rettet."]
                                    .joined(separator: "\n"),
                                farge: .orange) {
                        Button {
                            Task {
                                do { try await disk.loggInn() } catch { if !erAvbrutt(error) { m.kalenderFeil = norskFeil(error) }; return }
                                await m.last(web: web, disk: disk, data: store.data)
                            }
                        } label: {
                            HStack(spacing: 6) { Image(systemName: "person.crop.circle.badge.checkmark"); Text("Logg inn med Google (kasserer-kontoen)").multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true) }
                        }
                        .buttonStyle(.borderedProminent).tint(.orange)
                    }
                }
            }
            // m.feil står som banner øverst på siden som viser seksjonene (KursOversikt, Salg), ikke som rød rad

            if m.laster && m.kurs.isEmpty {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(undertittel).foregroundStyle(.secondary)
                        if let f = m.framdrift, f.totalt > 0 {
                            ProgressView(value: Double(f.ferdig), total: Double(f.totalt))
                        } else {
                            ProgressView().frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
            }

            // Øverst, med linjene synlige (Tor 7.12.2026: «alt for bortgjemt … kunne fort ha sendt fakturaer til
            // forbundet og glemt noe fordi denne lå for langt nede»). Linjer som hører til et kurs, ligger på kurset.
            // 1.01 (Tor 11.12.2026: «Laget ikke jeg et utkast med disse?»): linjer som alt ligger i et fakturautkast,
            // står under sitt utkast – ikke blandet med det som fortsatt venter
            let annetVenter = m.annet.filter { $0.utkastId == nil }
            if !annetVenter.isEmpty {
                Section {
                    ForEach(annetVenter) { v in NavigationLink { KjopSide(v: v) } label: { VfRad(v: v) } }
                    NavigationLink {
                        AnnenViderefakturering()
                            .environmentObject(m).environmentObject(web).environmentObject(store)
                    } label: {
                        Label("Lag faktura eller ta ut linjer", systemImage: "doc.badge.plus")
                            .font(.body.weight(.semibold)).foregroundStyle(.tint)
                    }
                } header: {
                    HStack {
                        Text("Viderefakturering uten kurs")
                        Spacer()
                        Text(kr(annetVenter.reduce(0) { $0 + $1.netto })).monospacedDigit()
                    }
                } footer: {
                    Text("Ligger på viderefaktureringen i Fiken, men verken tekst, dato eller kunde knytter dem til et kurs. Se gjennom før du fakturerer forbundet.")
                }
            }
            ForEach(annetUtkast, id: \.id) { u in
                let linjer = m.annet.filter { $0.utkastId == u.id }
                Section {
                    ForEach(linjer) { v in NavigationLink { KjopSide(v: v) } label: { VfRad(v: v) } }
                    if let lenke = m.utkast[u.id]?.lenke {
                        Link(destination: lenke) {
                            Label("Åpne utkastet i Fiken", systemImage: "arrow.up.right.square")
                                .font(.body.weight(.semibold))
                        }
                    }
                } header: {
                    HStack(alignment: .firstTextBaseline) {
                        Text("Fakturautkast · \(u.tittel)")
                        Spacer()
                        Text(kr(linjer.reduce(0) { $0 + $1.netto })).monospacedDigit()
                    }
                }
            }

            // «Mangler kvittering» som egen seksjon er fjernet (Tor 11.12.2026, skisse A): det står på hvert kurs
            // som en oransje merkelapp som åpner den samme butikksiden (én e-post for alle kjøpene i butikken).
            // Én seksjon per år med stort årstall (Tor 11.12.2026), eldste først som før
            ForEach(Dictionary(grouping: klare, by: \.aar).sorted { $0.key < $1.key }, id: \.key) { par in
                let aar = par.key, liste = par.value
                Section {
                    ForEach(liste) { kurs in KursRad(k: kurs, butikker: butikker, visButikk: { navn in butikkSide = ButikkValg(navn: navn) }) }
                } header: {
                    AarOverskrift(aar: aar, hva: "Til faktura")
                }
            }

            ForEach(Dictionary(grouping: mangler, by: \.aar).sorted { $0.key < $1.key }, id: \.key) { par in
                let aar = par.key, liste = par.value
                Section {
                    ForEach(liste) { kurs in KursRad(k: kurs, butikker: butikker, visButikk: { navn in butikkSide = ButikkValg(navn: navn) }) }
                } header: {
                    AarOverskrift(aar: aar, hva: "Ikke lagt til")
                } footer: {
                    Text("Kostnader på kurset som verken er viderefakturert, fakturert eller merket «Oslo dekker».")
                }
            }

            // Salg viser lenken nederst i stedet, etter fakturautkastene (Tor 14.12.2026: «rart at det står midt i»)
            if visFerdige { FerdigeKursLenke() }

            if !m.laster && m.feil == nil && klare.isEmpty && mangler.isEmpty && m.annet.isEmpty && !m.kurs.isEmpty {
                ContentUnavailableView("Alt er fakturert", systemImage: "checkmark.circle",
                                       description: Text("Ingen kurskostnader venter på faktura."))
                    .listRowBackground(Color.clear)
            }
        }
    }
}

/// Lenken til «Ferdige kurs» – historikken. Står nederst på Salg (Tor 14.12.2026) og under kursene på Kurs-siden.
struct FerdigeKursLenke: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var sm: SuperforingModell
    @EnvironmentObject var web: FikenWeb
    @EnvironmentObject var disk: GoogleDisk
    @ObservedObject private var m = KursModell.delt

    var body: some View {
        let ferdige = m.kurs.filter { m.ferdig($0) }
        if !ferdige.isEmpty {
            Section {
                NavigationLink {
                    FerdigeKurs(kurs: ferdige, butikker: m.manglerKvittering(sm: sm))
                        .environmentObject(m).environmentObject(sm).environmentObject(web).environmentObject(store).environmentObject(disk)
                } label: {
                    HStack(spacing: 12) {
                        Ikonboks(symbol: "checkmark", farge: .green)
                        Text("Ferdige kurs").font(.headline)
                        Spacer()
                        Text("\(ferdige.count)").foregroundStyle(.secondary).monospacedDigit()
                    }
                }
            }
        }
    }
}

struct KursOversikt: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var sm: SuperforingModell
    @EnvironmentObject var web: FikenWeb
    @EnvironmentObject var disk: GoogleDisk
    @ObservedObject private var m = KursModell.delt
    @State private var butikkSide: ButikkValg?
    /// Fra Ny faktura → forbundet (Tor 13.12.2026): samme kursliste, pluss en tom faktura til forbundet for det som ikke er kurs
    var tomFakturaTil: Int? = nil
    @State private var tomFaktura: FakturaMal?

    var body: some View {
        List {
            KursSeksjoner(butikkSide: $butikkSide)
            if let id = tomFakturaTil {
                Section {
                    Button { tomFaktura = FakturaMal(kundeId: id) } label: {
                        Label("Annet enn kurs – tom faktura", systemImage: "square.and.pencil")
                    }
                }
            }
        }
        .background(HuskRulling())  // samme sted i lista når appen kommer tilbake (Tor 13.12.2026, gjennomgang 21.12.2026)
        .feilBanner($m.feil, sted: "kurs") { Task { await m.last(web: web, disk: disk, data: store.data) } }
        .feilBanner($m.bekreftelseFeil, sted: "kurs") { Task { await m.hentBekreftetKjop(); await m.hentBekreftet() } }
        .sheet(item: $tomFaktura) { FakturaEditor(mal: $0).arkStorrelse() }
        .navigationTitle("Kurs")
        .navigationSubtitle(KursSeksjoner.undertittel(m))
        .navigationDestination(item: $butikkSide) { b in
            KvitteringButikkView(navn: b.navn)
                .environmentObject(m).environmentObject(sm).environmentObject(web).environmentObject(store).environmentObject(disk)
        }
        .oppdaterbar { await m.last(web: web, disk: disk, data: store.data) }
        // Lista er lagret og hentes i bakgrunnen (se Hovedvisning); her bare når den er gammel eller mangler
        .task {
            if m.kurs.isEmpty { await m.last(web: web, disk: disk, data: store.data) }
            else { await m.oppdaterIBakgrunnen(web: web, disk: disk, data: store.data) }
        }
        .onChange(of: store.sistHentet) { if !m.laster { Task { await m.finnBilag(data: store.data) } } }
        .environmentObject(m)
    }
}

struct ButikkValg: Identifiable, Hashable {
    let navn: String
    var id: String { navn }
}

/// Året skal synes (Tor 11.12.2026: «ekstremt vanskelig å se at det er 2025»)
extension Kurs {
    var aar: Int { Calendar.current.component(.year, from: start) }
    /// Fra et tidligere regnskapsår
    var gammelt: Bool { aar < Calendar.current.component(.year, from: Date()) }
    /// «Onsdag 26. november 2025» (flere dager: «Onsdag 26.–27. november 2025»)
    var datoMedUkedag: String {
        let u = start.formatted(Date.FormatStyle().weekday(.wide).locale(Locale(identifier: "nb_NO")))
        return u.prefix(1).uppercased() + u.dropFirst() + " " + datoTekst
    }
    /// «over ett år siden» / «i fjor» for gamle kurs, ellers nil
    var alderTekst: String? {
        guard gammelt else { return nil }
        return Date().timeIntervalSince(start) > 365 * 86_400 ? "over ett år siden" : "i fjor"
    }
    static func aarMerke(_ aar: Int) -> String {
        let n = Calendar.current.component(.year, from: Date()) - aar
        return n <= 0 ? "i år" : n == 1 ? "i fjor" : "\(n) år siden"
    }
}

/// Stort årstall over kursene fra det året, med merkelapp (gul for tidligere år)
struct AarOverskrift: View {
    let aar: Int
    let hva: String
    var body: some View {
        let gammelt = aar < Calendar.current.component(.year, from: Date())
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(String(aar)).font(.title2.weight(.bold)).foregroundStyle(.primary)
            Text(Kurs.aarMerke(aar)).font(.caption.weight(.semibold))
                .padding(.horizontal, 7).padding(.vertical, 2)
                .background((gammelt ? Color.orange : Color.green).opacity(0.18), in: .capsule)
                .foregroundStyle(gammelt ? Color.orange : Color.green)
            Spacer(minLength: 8)
            Text(hva).font(.subheadline).foregroundStyle(.secondary)
        }
        .textCase(nil)
    }
}

struct KursRad: View {
    let k: Kurs
    /// Butikker med kjøp uten kvittering (KursModell.manglerKvittering), regnet ut én gang for hele lista
    var butikker: [KvitteringButikk] = []
    /// Trykk på «Kvittering mangler: <butikk>» – åpner butikksiden (samme side som før)
    var visButikk: ((String) -> Void)? = nil
    @EnvironmentObject var m: KursModell
    @EnvironmentObject var sm: SuperforingModell
    @EnvironmentObject var web: FikenWeb
    @EnvironmentObject var store: Store
    @EnvironmentObject var disk: GoogleDisk

    var body: some View {
        let klar = m.tilFaktura(k)
        let bareKlar = m.klar(k)
        let utkast = m.iUtkast(k)
        let etter = m.etterSending(k)
        let ikke = etter.isEmpty ? m.ikkeLagtTil(k) : []
        // Utkast er ikke det samme som klart (Tor 11.12.2026): blå klokke når alt som venter ligger i utkast
        let stil = KursRad.stil(klar: !bareKlar.isEmpty, ikke: !ikke.isEmpty, utkast: !utkast.isEmpty)
        // Lenke med innhold, ikke verdi-lenke: Kurs åpnes med lenke med innhold fra Salg, og en verdi-lenke
        // etter det får iOS til å hoppe rett tilbake (Tor 5.12.2026). Miljøet sendes med eksplisitt.
        NavigationLink {
            KursView(kurs: k)
                .environmentObject(m).environmentObject(web).environmentObject(store).environmentObject(disk)
        } label: {
            HStack(alignment: .top, spacing: 12) {
                Ikonboks(symbol: stil.symbol, farge: stil.farge)
                VStack(alignment: .leading, spacing: 3) {
                    // Ingen «…» (Tor 11.12.2026): tittelen brytes, beløpet holder seg helt
                    HStack(alignment: .firstTextBaseline) {
                        Text(k.tittel).font(.headline).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 8)
                        if !klar.isEmpty {
                            Text(kr(klar.reduce(0) { $0 + $1.netto })).font(.headline).monospacedDigit().foregroundStyle(.tint)
                                .fixedSize()
                        }
                    }
                    Text(k.datoTekst + (k.fraKalender ? "" : m.kalenderLest ? " · ikke i kalenderen" : " · kalenderen ble ikke lest"))
                        .font(.subheadline).foregroundStyle(k.gammelt ? Color.orange : Color.secondary)
                    // Tor 12.12.2026: kostnader fra et annet kurs skal synes med en gang – rødt med vilje (godkjent skisse, unntak
                    // i DESIGN-kurs-salg.md «Feil datoer»). Sto oransje 21.–22.12.2026 etter kodegjennomgangen, uten at Tor var spurt.
                    let feilD = m.feilDato(k)
                    if !feilD.isEmpty {
                        let dager = Set(feilD.compactMap(\.gjelderTekst)).sorted().joined(separator: ", ")
                        Label("\(feilD.count) \(feilD.count == 1 ? "kostnad" : "kostnader") gjelder \(dager)", systemImage: "calendar.badge.exclamationmark")
                            .font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                            .padding(.horizontal, 10).padding(.vertical, 6)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.red, in: .rect(cornerRadius: 8))
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.vertical, 2)
                    }
                    if !bareKlar.isEmpty {
                        let kunder = Set(bareKlar.map { Fakturautkastene.kortNavn($0.kundeNavn) }).sorted()
                        Text("\(bareKlar.count) klar til faktura · \(kunder.joined(separator: ", "))")
                            .font(.footnote.weight(.medium)).foregroundStyle(.tint)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if !utkast.isEmpty {
                        Text("\(utkast.count) i utkast, ikke sendt")
                            .font(.footnote.weight(.medium)).foregroundStyle(.blue)
                    }
                    if !ikke.isEmpty {
                        Text("\(ikke.count) ikke lagt til · \(kr(ikke.reduce(0) { $0 + $1.belop }))")
                            .font(.footnote.weight(.medium)).foregroundStyle(.orange)
                    }
                    if !etter.isEmpty {
                        Text("\(etter.count) kom etter sending · \(kr(etter.reduce(0) { $0 + $1.belop }))")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    KursMerker(k: k, butikker: butikker, visButikk: visButikk, apneForslag: m.harApneForslag(k, sm: sm))
                        .padding(.top, 3)
                }
            }
            .padding(.vertical, 2)
        }
    }
}

extension KursRad {
    static func stil(klar: Bool, ikke: Bool, utkast: Bool) -> (symbol: String, farge: Color) {
        if klar { return ("doc.text.fill", Color.accentColor) }
        if ikke { return ("exclamationmark.triangle.fill", Color.orange) }
        if utkast { return ("clock.fill", Color.blue) }
        return ("checkmark", Color.green)
    }
}

/// Kurs der alt er fakturert, eldste først
struct FerdigeKurs: View {
    let kurs: [Kurs]
    var butikker: [KvitteringButikk] = []
    @EnvironmentObject var m: KursModell
    @EnvironmentObject var sm: SuperforingModell
    @EnvironmentObject var web: FikenWeb
    @EnvironmentObject var store: Store
    @EnvironmentObject var disk: GoogleDisk
    @State private var butikkSide: ButikkValg?
    var body: some View {
        List {
            Section {
                ForEach(kurs) { kurs in KursRad(k: kurs, butikker: butikker, visButikk: { navn in butikkSide = ButikkValg(navn: navn) }) }
            } footer: {
                Text("Alt på disse kursene er fakturert, ligger i et utkast, eller dekkes av Oslo. Kostnader eldre enn 13 måneder sjekkes ikke.")
            }
        }
        .background(HuskRulling())  // samme sted i lista når appen kommer tilbake (gjennomgang 21.12.2026)
        .navigationTitle("Ferdige kurs")
        .tittelInline()
        .navigationDestination(item: $butikkSide) { b in
            KvitteringButikkView(navn: b.navn)
                .environmentObject(m).environmentObject(sm).environmentObject(web).environmentObject(store).environmentObject(disk)
        }
    }
}

/// Hva som er kommet inn og hva som mangler på et kurs, som merkelapper på kursraden (Tor 11.12.2026, skisse A:
/// «list opp hva vi har og hva vi mangler så jeg slipper trykke meg inn»). Grønt = kommet inn, oransje = mangler.
/// Snacks vises bare når det er kjøpt (kjøpes ikke alltid, Tor 5.12.2026). Kvittering som mangler åpner butikksiden.
struct KursMerker: View {
    let k: Kurs
    let butikker: [KvitteringButikk]
    var visButikk: ((String) -> Void)?
    /// Står det noe i «Legg til» som ikke er brukt eller krysset vekk? Da står det ikke «Alt er kommet inn»
    /// (Tor 14.12.2026: «plutselig er det jo ting som premier eller annet som også skal med»)
    var apneForslag = false

    private struct Merke: Identifiable {
        let id: String
        let tekst: String
        let mangler: Bool
        var butikk: String? = nil
        /// Hake som SF Symbol foran teksten, ikke tegnet «✓» (gjennomgang 21.12.2026)
        var hake = false
    }

    private var merker: [Merke] {
        var ut: [Merke] = []
        if k.foranData == true {
            ut.append(Merke(id: "foran", tekst: "Eldre enn Fiken-dataene", mangler: false))
        }
        let forventet = Dictionary(k.forventet.map { ($0.0, $0.1) }, uniquingKeysWith: max)
        var manglerNoe = false
        for kat in [Kurs.Kategori.lunsj, .middag, .hotell, .snacks, .lokale] {
            let har = k.kostnader.filter { $0.kategori == kat }.count
            let skal = forventet[kat] ?? 0
            if har == 0 {
                if skal > 0 && kat != .snacks {
                    manglerNoe = true
                    ut.append(Merke(id: kat.rawValue, tekst: "\(kat.rawValue) mangler", mangler: true))
                }
                continue
            }
            if skal > 1 && kat != .snacks && kat != .hotell {
                if har < skal { manglerNoe = true }
                ut.append(Merke(id: kat.rawValue, tekst: "\(kat.rawValue) \(har)/\(skal)", mangler: har < skal, hake: har >= skal))
            } else if kat == .hotell && har > 1 {
                ut.append(Merke(id: kat.rawValue, tekst: "Hotell \(har)", mangler: false, hake: true))
            } else {
                ut.append(Merke(id: kat.rawValue, tekst: kat.rawValue, mangler: false, hake: true))
            }
        }
        for b in butikker {
            let antall = b.kjop.filter { $0.kursId == k.id }.count
            guard antall > 0 else { continue }
            manglerNoe = true
            ut.append(Merke(id: "kv-\(b.navn)", tekst: "Kvittering mangler: \(b.navn) \(antall)", mangler: true, butikk: b.navn))
        }
        if !manglerNoe && !apneForslag && k.foranData != true && !k.forventet.isEmpty {
            ut.append(Merke(id: "alt", tekst: "Alt er kommet inn", mangler: false, hake: true))
        }
        return ut
    }

    var body: some View {
        let liste = merker
        if !liste.isEmpty {
            MerkeFlyt(mellomrom: 4) {
                ForEach(liste) { m in
                    if let b = m.butikk, let visButikk {
                        Button { visButikk(b) } label: { merke(m, pil: true) }
                            .buttonStyle(.borderless)
                            .accessibilityLabel("\(m.tekst). Åpne butikken og be om kvitteringene")
                    } else {
                        merke(m, pil: false)
                    }
                }
            }
        }
    }

    private func merke(_ m: Merke, pil: Bool) -> some View {
        let farge: Color = m.mangler ? .orange : (m.id == "foran" ? .secondary : .green)
        return HStack(spacing: 2) {
            if m.hake { Image(systemName: "checkmark").font(.caption2.weight(.bold)) }
            Text(m.tekst)
            if pil { Image(systemName: "chevron.right").font(.caption2.weight(.semibold)) }
        }
        .font(.caption.weight(.medium))
        .foregroundStyle(farge)
        .padding(.horizontal, 7).padding(.vertical, 3)
        .background(farge.opacity(0.14), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        // Bare høyden er låst: et langt butikknavn må få brytes når MerkeFlyt gir merket radens bredde (25.12.2026)
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// Legger merkelappene etter hverandre og bryter til ny linje når raden er full (ingen «…»)
struct MerkeFlyt: Layout {
    var mellomrom: CGFloat = 4

    /// Et merke som er bredere enn hele raden, får høyst radens bredde, så teksten brytes i stedet for å gå ut over kanten
    /// (feiljakt 2026-12-25-skjerm-regnskap-salg-brikke-kuttes). Alle andre merker beholder sin naturlige størrelse.
    static func mal(_ v: LayoutSubview, bredde: CGFloat) -> CGSize {
        let s = v.sizeThatFits(.unspecified)
        return s.width > bredde ? v.sizeThatFits(ProposedViewSize(width: bredde, height: nil)) : s
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let bredde = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, linje: CGFloat = 0, maks: CGFloat = 0
        for v in subviews {
            let s = Self.mal(v, bredde: bredde)
            if x > 0 && x + s.width > bredde { x = 0; y += linje + mellomrom; linje = 0 }
            x += s.width + mellomrom
            maks = max(maks, x - mellomrom)
            linje = max(linje, s.height)
        }
        return CGSize(width: proposal.width ?? maks, height: y + linje)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, linje: CGFloat = 0
        for v in subviews {
            let s = Self.mal(v, bredde: bounds.width)
            if x > bounds.minX && x + s.width > bounds.maxX { x = bounds.minX; y += linje + mellomrom; linje = 0 }
            v.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(s))
            x += s.width + mellomrom
            linje = max(linje, s.height)
        }
    }
}

// MARK: - Ett kurs

struct KursView: View {
    let kurs: Kurs
    @EnvironmentObject var m: KursModell
    @EnvironmentObject var web: FikenWeb
    @EnvironmentObject var store: Store
    @EnvironmentObject var disk: GoogleDisk
    @State private var feil: String?
    @State private var leggTil: Kurskostnad?
    @State private var utkastFor: KundeGruppe?
    @State private var slett: Fakturautkast?
    /// Linja Tor vil at foreningen skal dekke selv («tapt», ikke viderefakturert)
    @State private var dekkSelv: Viderefakturering?
    /// «For gammelt – foreningen tar det selv» (Tor 11.12.2026): alle linjene ut av faktureringen, og det huskes
    @State private var forGammelt: [Viderefakturering] = []
    /// «Be om kvitteringen» for et kjøp som er ført uten (steg 3)
    @State private var kvittering: KvitteringForesporsel?
    @State private var sendFaktura: SendFakturaKilde?
    /// Tor 15.12.2026: når den siste fakturaen på kurset er sendt, tilbake til oversikten (toasten vises der)
    @State private var fakturaSendt = false
    @Environment(\.dismiss) private var tilbake
    @State private var jobber = false
    /// Nummeret på den siste handlingen (se gjor)
    @State private var jobbNr = 0
    /// Satt når Tor går til kjøpet/banklinja fra sjekklisten – da hentes kurset på nytt når han kommer tilbake
    @State private var apnet = false
    @EnvironmentObject var sm: SuperforingModell
    /// Forslagslista for det som mangler (Tor 12.12.2026, KursForslag.swift)
    @State private var forslagFor: ForslagValg?
    /// Kjøpet bak et grønt merke
    @State private var visKost: Kurskostnad?
    /// Banklinja som åpnes fra et banklinjekort. To NavigationLink i samme listerad åpnet begge sidene oppå hverandre
    /// (Tor 13.12.2026: «haken er grå … trykker Tilbake og siden dukker opp igjen, men den er grønn»): knapper + én destinasjon.
    @State private var apneLinje: ApneLinje?
    private struct ApneLinje: Hashable { let linje: Banklinje; let utenKvittering: Bool; let merke: String }

    struct ForslagValg: Identifiable {
        let kat: Kurs.Kategori?
        var leggTil = false
        var id: String { leggTil ? "legg-til" : (kat?.rawValue ?? "avvist") }
    }

    struct KundeGruppe: Identifiable {
        let id: Int
        let navn: String
        let linjer: [Viderefakturering]
        var sum: Double { linjer.reduce(0) { $0 + $1.netto } }
    }

    private var kunder: [KundeGruppe] {
        // Klart og alt i et fakturautkast er det samme for Tor – én liste per mottaker (11.12, igjen 14.12.2026)
        // Huskes til kursmodellen eller banklinjene endres (ytelse 2026-12-22-yt-regnskap-16): verktøylinja og tallene
        // regnet mottakerne fire ganger per tegning
        m.bufret("kunder|\(kurs.hashValue)", sm: sm) {
            Dictionary(grouping: m.tilFaktura(kurs), by: \.kundeId)
                .map { KundeGruppe(id: $0.key, navn: $0.value.first?.kundeNavn ?? "", linjer: $0.value.sorted { $0.dato < $1.dato }) }
                .sorted { $0.sum > $1.sum }
        }
    }
    /// Kurs faktureres til Lokomotivførerforbundet; andre foreninger bare for sin del (hotell)
    private var forbundet: Kontakt? { store.kunder.first { $0.navn.localizedCaseInsensitiveContains("lokomotivførerforbund") } }

    /// Tallene kurssiden regnes ut fra – én gang per tegning, delt mellom bitene under
    private struct KursTall {
        let kostnadPerVf: [Int: Kurskostnad]
        let ikke: [Kurskostnad]
        let sum: Double
        let mangler: [Mangel]
        let klareAntall: Int
        let feilKurs: [Kurskostnad]
        let feilD: [Kurskostnad]
        let altKlart: Bool
        let ferdigeK: [Kurskostnad]
        let aktive: [Kurskostnad]
        /// Kom etter at kurset ble sendt (skisse B, 17.12.2026) – vises grått i egen seksjon
        var etter: [Kurskostnad] = []
        /// Mottakerne, regnet én gang per tegning (før fire ganger, gjennomgang 21.12.2026)
        var kunder: [KundeGruppe] = []
    }

    /// Huskes til kursmodellen eller banklinjene endres (ytelse 2026-12-22-yt-regnskap-16)
    private var tall: KursTall { m.bufret("tall|\(kurs.hashValue)", sm: sm) { regnTall() } }

    private func regnTall() -> KursTall {
        let kostnadPerVf = Dictionary(kurs.kostnader.map { k in (k.handel, k) }, uniquingKeysWith: { a, _ in a })
        let etter = m.etterSending(kurs)
        let ikke = etter.isEmpty ? m.ikkeLagtTil(kurs) : []
        let sum = kurs.kostnader.reduce(0) { $0 + $1.belop }

        let mangler = sjekk(ikke: ikke)
        let klareAntall = kurs.kostnader.count - ikke.count - etter.count
        let feilKurs = kurs.kostnader.filter { m.tilstand($0) != .ikkeLagtTil && m.annetKurs($0, her: kurs) != nil }
        let feilD = m.feilDato(kurs)
        let altKlart = mangler.isEmpty && ikke.isEmpty && feilKurs.isEmpty && feilD.isEmpty
        // Tor 11.12.2026: ferdig fakturerte linjer og utkast skal ikke blandes med samme hake. Utkastet står i sin
        // egen seksjon under, det ferdige samlet i «Ferdig – N kostnader» nederst (foldet sammen).
        let venterKvittering: (Kurskostnad) -> Bool = { $0.venterPaKvittering && m.tilstand($0) != .oslo }
        let iUtkastK: (Kurskostnad) -> Bool = { if case .iUtkast = m.tilstand($0) { return true }; return false }
        let ferdigeK = kurs.kostnader.filter { m.tilstand($0).ferdig && m.annetKurs($0, her: kurs) == nil && !venterKvittering($0) }
            .sorted { $0.dato < $1.dato }
        let aktive = kurs.kostnader.filter { k in
            m.tilstand(k) != .ikkeLagtTil && !ferdigeK.contains(k)
                && !(iUtkastK(k) && m.annetKurs(k, her: kurs) == nil && !venterKvittering(k))
        }.sorted { $0.dato < $1.dato }

        return KursTall(kostnadPerVf: kostnadPerVf, ikke: ikke, sum: sum, mangler: mangler, klareAntall: klareAntall, feilKurs: feilKurs, feilD: feilD, altKlart: altKlart, ferdigeK: ferdigeK, aktive: aktive, etter: etter, kunder: kunder)
    }

    // Kurssiden er delt i biter så kompilatoren klarer den (Tor 15.12.2026: én body på 434 linjer).
    // Rekkefølgen på seksjonene og modifikatorene er den samme som før.
    var body: some View {
        kursSide
    }

    private func kursListe(_ d: KursTall) -> some View {
        List {
            feilDatoSeksjon(d)
            sjekklisteSeksjon(d)
            utgifterSeksjon(d)
            fakturaSeksjoner(d)
            etterSendingSeksjon(d)
            sisteSeksjoner(d)
        }
    }

    @ViewBuilder private func feilDatoSeksjon(_ d: KursTall) -> some View {
        let ikke = d.ikke
        let feilD = d.feilD
        // Feil datoer øverst (Tor 12.12.2026, skisse godkjent): rødt banner og hver kostnad med dagene bilaget sier
        if !feilD.isEmpty {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Label("Feil kurs: \(kr(feilD.reduce(0) { $0 + $1.belop }))", systemImage: "exclamationmark.triangle.fill")
                        .font(.headline)
                    Text("Datoene matcher ikke \(Kurs.dagerTekst(kurs.start, kurs.sisteDag))")
                        .font(.subheadline)
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, alignment: .leading)
                .listRowBackground(Color.red)
                ForEach(feilD) { k in feilDatoRad(k) }
            }
        }
    }

    @ViewBuilder private func sjekklisteSeksjon(_ d: KursTall) -> some View {
        let sum = d.sum
        let mangler = d.mangler
        let altKlart = d.altKlart
        let kunder = d.kunder
        // Sjekkliste (Tor 7.12.2026): alt er skannet når kurset åpnes – grønne haker for det som er klart,
        // oransje kort for det som mangler, med vei rett til kjøpet eller banklinja som løser det.
        if altKlart && !kunder.isEmpty {
            Section {
                VStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.largeTitle).imageScale(.large).foregroundStyle(.green)
                        .symbolEffect(.bounce, value: altKlart)
                    Text("Alt er klart og trygt å sende").font(.title3.weight(.semibold))
                    Text("\(kurs.kostnader.count) av \(kurs.kostnader.count) utgifter klare · \(kr(kunder.reduce(0) { $0 + $1.sum }))")
                        .font(.subheadline).foregroundStyle(.secondary).monospacedDigit()
                    if let g = kunder.first {
                        Button { utkastFor = g } label: {
                            HStack(spacing: 6) { Image(systemName: "paperplane.fill"); Text(kunder.count > 1 ? "Lag faktura til \(g.navn)" : "Lag faktura til \(g.navn)").multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true) }
                                .frame(maxWidth: .infinity, minHeight: 40)
                        }
                        .buttonStyle(.borderedProminent).tint(.green)
                        .font(.body.weight(.semibold))
                        .padding(.top, 4)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            }
        } else if altKlart && m.ferdig(kurs) && !kurs.kostnader.isEmpty {
            Section {
                Label("Alt er fakturert", systemImage: "checkmark.circle.fill").font(.headline).foregroundStyle(.green)
            }
        }

    }

    @ViewBuilder private func utgifterSeksjon(_ d: KursTall) -> some View {
        let ikke = d.ikke
        let sum = d.sum
        let mangler = d.mangler
        let klareAntall = d.klareAntall
        let altKlart = d.altKlart
        let aktive = d.aktive
        if !kurs.kostnader.isEmpty || !ikke.isEmpty || !mangler.isEmpty {
        Section {
            // Kort sjekk øverst (Tor 12.12.2026: «boblene på toppen tar veldig mye plass, dette er jo egentlig bare en kort sjekk»)
            sjekkMerker
            ForEach(aktive.filter { m.annetKurs($0, her: kurs) != nil || ($0.venterPaKvittering && m.tilstand($0) != .oslo) }) { k in
                aktivKort(k, d)
            }

            // Ført, men ikke lagt til viderefakturering
            ForEach(ikke) { k in
                ikkeKort(k, d)
            }

            ForEach(mangler) { mk in
                manglerKortVis(mk, d)
            }
        } header: {
            HStack {
                Text(altKlart ? "Utgiftene" : "\(klareAntall) av \(kurs.kostnader.count + mangler.filter(\.teller).count) klare")
                    .font(.headline).textCase(nil)
                    .foregroundStyle(altKlart ? Color.green : Color.orange)
                Spacer()
                Text(kr(sum)).monospacedDigit().font(.subheadline).foregroundStyle(.secondary).textCase(nil)
            }
        }

        }

    }

    /// Skisse B (Tor 17.12.2026): kostnader som kom etter at kurset ble sendt – grått, med de vanlige valgene på hver
    @ViewBuilder private func etterSendingSeksjon(_ d: KursTall) -> some View {
        if !d.etter.isEmpty {
            Section {
                ForEach(d.etter) { k in ikkeKort(k, d) }
            } header: {
                Text("Kom etter sending").font(.headline).textCase(nil).foregroundStyle(.secondary)
            } footer: {
                Text("Kurset er sendt. Disse trenger ikke sendes – legg dem til bare hvis du vil.")
            }
        }
    }

    @ViewBuilder private func fakturaSeksjoner(_ d: KursTall) -> some View {
        let kostnadPerVf = d.kostnadPerVf
        let ikke = d.ikke
        let sum = d.sum
        let kunder = d.kunder
        // Klart til faktura, per kunde
        ForEach(kunder) { g in
            Section {
                // Trykk på en linje åpner kjøpet med konto, leverandør og vedlegget (Tor 11.12.2026),
                // samme side som under «Annen viderefakturering»
                ForEach(g.linjer) { v in
                    let er = erBekreftet(v)
                    NavigationLink {
                        // Samme kjøpsside med «Hører ikke til kurset» / «Ikke viderefakturer» (Tor 12.12.2026), nå med
                        // Bekreft i søylen og videre til neste ubekreftede i samme faktura (Tor 14.12.2026, siste skisse)
                        KjopFlyt(linjer: g.linjer, kurs: kurs, start: v.id) { vv, b in
                            if let k = kurs.kostnad(for: vv) {
                                kjopSide(k, bekreft: b)
                            } else {
                                KjopSide(v: vv, bekreft: b)
                            }
                        }
                        .environmentObject(m).environmentObject(web).environmentObject(store).environmentObject(disk)
                    } label: {
                        if let k = kurs.kostnad(for: v) ?? kostnadPerVf[v.handel] {
                            KostnadRad(k: k, status: nil, bekreftet: er)
                        } else {
                            KostnadRad(k: Kurskostnad(handel: v.handel, dato: v.dato, leverandor: nil, tekst: v.beskrivelse, konto: nil, belop: v.netto),
                                       status: nil, bekreftet: er)
                        }
                    }
                    // Sveip til høyre bekrefter (Tor 14.12.2026); synlig vei: Bekreft på kjøpssiden
                    .swipeActions(edge: .leading, allowsFullSwipe: true) {
                        Button { bekreftLinje(v) } label: {
                            Label(er ? "Fjern" : "Bekreft", systemImage: er ? "xmark" : "checkmark")
                        }
                        .tint(er ? .gray : .green)
                    }
                }
                LabeledContent {
                    Text(kr(g.sum)).monospacedDigit().font(.headline)
                } label: {
                    Text("Sum").font(.headline)
                }
                ListeKnapp(tittel: "Lag faktura", symbol: "doc.badge.plus") { lagFaktura(g) }
                if kurs.gammelt {
                    ListeKnapp(tittel: "For gammelt – foreningen tar \(kr(g.sum)) selv", symbol: "archivebox", fylt: false) { forGammelt = g.linjer }
                }
                if let u = finnesUtkast(g), let lenke = u.lenke {
                    Link(destination: lenke) { Label("Åpne utkastet i Fiken", systemImage: "arrow.up.forward.app").font(.footnote) }
                }
            } header: {
                VStack(alignment: .leading, spacing: 2) {
                    Label(kunder.count > 1 ? "Faktura \((kunder.firstIndex { $0.id == g.id } ?? 0) + 1) av \(kunder.count) – \(g.navn)" : "Klart til faktura – \(g.navn)", systemImage: "doc.text.fill")
                        .font(.headline).foregroundStyle(.tint)
                    Text("\(g.linjer.filter { erBekreftet($0) }.count) av \(g.linjer.count) bekreftet til kurset")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                .textCase(nil)
            } footer: {
                Text("Ingenting sendes før du trykker Send.")
            }
        }

        // «Ikke sendt ennå – utkast i Fiken» er slått sammen med «Klart til faktura» (Tor 14.12.2026: «samme kurs
        // til samme mottaker så det må jo stå i samme liste»). Lag faktura legger de nye linjene i utkastet som finnes.

        // «Ferdig – N kostnader» er tatt bort (Tor 12.12.2026): fakturert står i merkene øverst, det avviste i forslagslista

    }

    @ViewBuilder private func sisteSeksjoner(_ d: KursTall) -> some View {
        if !kurs.epost.isEmpty {
            Section("E-post om kurset") {
                ForEach(kurs.epost) { e in
                    DisclosureGroup {
                        Text(e.tekst ?? "").font(.footnote).textSelection(.enabled)
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(e.emne ?? "(uten emne)")
                            Text("\(e.fra ?? "") · \(datoTekst(e.dato))").font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }

        // Feilen står som banner øverst (feilBanner i kursSideKjerne), ikke som rød rad nederst (gjennomgang 21.12.2026)
    }

    @ViewBuilder private func aktivKort(_ k: Kurskostnad, _ d: KursTall) -> some View {
        let ikke = d.ikke
        let mangler = d.mangler
        if let a = m.annetKurs(k, her: kurs) {
            annetKursRad(k, a)
        } else if k.venterPaKvittering && m.tilstand(k) != .oslo {
            // Steg 3 (Tor 11.12.2026): ført og lagt til fakturaen, kvitteringen følges opp til den er funnet
            ManglerKort(symbol: k.kategori.ikon, tittel: "\(datoKort(k.dato)) \(k.tittel.lowercased()): venter på kvittering",
                        under: "Ført i Fiken og lagt til fakturaen (\(kr(k.belop))). Kvitteringen mangler.", merke: "k-\(k.id)") {
                VStack(alignment: .leading, spacing: 8) {
                    NavigationLink { kjopSide(k) } label: {
                        Label("Ført i Fiken – åpne kjøpet", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                    }
                    Label(m.tilstand(k).tekst, systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                    // Samme side som «Mangler kvittering» på oversikten: alle kjøp i butikken i én e-post
                    if let b = m.manglerKvittering(sm: sm).first(where: { $0.kjop.contains { $0.id == "k-\(k.id)" } }) {
                        NavigationLink { KvitteringButikkView(navn: b.navn).apnetFra("k-\(k.id)") } label: {
                            HStack(spacing: 6) { Image(systemName: "3.circle.fill"); Text(b.kjop.count == 1 ? "Be om kvitteringen" : "Be om kvitteringene fra \(b.navn) (\(b.kjop.count))").multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true) }.frame(maxWidth: .infinity, minHeight: 34)
                        }
                        .buttonStyle(.borderedProminent)
                    } else {
                        Button { kvittering = .lag(k) } label: {
                            KnappEtikett(tekst: "Be om kvitteringen", symbol: "3.circle.fill", hoyde: 34, fyll: true)
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
            }
        }
        // Tor 12.12.2026: klare kostnader står ikke som egne rader her lenger – de er grønne merker øverst
        // og står under «Klart til faktura»
    }

    @ViewBuilder private func ikkeKort(_ k: Kurskostnad, _ d: KursTall) -> some View {
        let ikke = d.ikke
        // Kom etter sending (skisse B): grått, ikke oransje – det er ikke noe Tor må gjøre
        let farge: Color = d.etter.contains(k) ? .secondary : .orange
        if k.venterPaKvittering {
            ManglerKort(symbol: k.kategori.ikon, tittel: "\(datoKort(k.dato)) \(k.tittel.lowercased()): \(kr(k.belop))",
                        under: "Ført i Fiken uten kvittering. Ikke lagt til fakturaen ennå.", farge: farge, merke: "k-\(k.id)") {
                VStack(alignment: .leading, spacing: 8) {
                    NavigationLink { kjopSide(k) } label: {
                        Label("Ført i Fiken – åpne kjøpet", systemImage: "checkmark.circle.fill").foregroundStyle(.green)   // sjekk-ok: lenkerad uten ramme
                    }
                    kategoriMeny(k)
                    Button { leggTil = k } label: {
                        KnappEtikett(tekst: "Legg til fakturaen til forbundet", symbol: "2.circle.fill", hoyde: 34, fyll: true)
                    }
                    .buttonStyle(.borderedProminent)
                    KvitteringSteg(nr: 3, tekst: "Følg opp kvitteringen")
                    Button { Task { await gjor(frigi: true) { try await m.merkOslo(k, dekker: true); angreOslo(k) } } } label: {
                        HStack(spacing: 6) { Image(systemName: "house"); Text("Ikke fakturer – foreningen dekker \(kr(k.belop)) selv").multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true) }.frame(maxWidth: .infinity, minHeight: 34)
                    }
                    .buttonStyle(.bordered)
                }
            }
        } else {
        ManglerKort(symbol: k.kategori.ikon,
                    tittel: "\(k.tittel) er ikke lagt til viderefakturering",
                    under: [k.leverandorNavn, datoTekst(k.dato), kr(k.belop)].filter { !$0.isEmpty }.joined(separator: " · "),
                    farge: farge, merke: "k-\(k.id)") {
          VStack(alignment: .leading, spacing: 8) {
            // Tor 12.12.2026: «Jeg må, igjen, kunne trykke på vedleggene for å verifisere»
            // – samme kjøpsside (med vedlegget) som de andre kortene
            NavigationLink { kjopSide(k) } label: {
                Label("Ført i Fiken – åpne kjøpet og vedlegget", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
            }
            kategoriMeny(k)
            HStack(spacing: 10) {
                Button { leggTil = k } label: {
                    KnappEtikett(tekst: "Viderefakturer", symbol: "arrowshape.turn.up.right.fill", hoyde: 34, fyll: true)
                }
                .buttonStyle(.borderedProminent)
                Button { Task { await gjor(frigi: true) { try await m.merkOslo(k, dekker: true); angreOslo(k) } } } label: {
                    KnappEtikett(tekst: "Oslo dekker", symbol: "house", hoyde: 34, fyll: true)
                }
                .buttonStyle(.bordered)
            }
          }
        }
        }
    }

    @ViewBuilder private func manglerKortVis(_ mk: Mangel, _ d: KursTall) -> some View {
        let ikke = d.ikke
        switch mk.hva {
        case .bilag(let b):
            // Tor 12.12.2026: «alt er fylt ut» bare når bilaget har en betaling. Uten betaling fra foreningens
            // kontoer (serverens regnskap_uten_betaling) → utlegg/privat kort/ubetalt regning, samme knapper som flisen.
            if let ub = utenBetaling(b) {
                ManglerKort(symbol: mk.symbol,
                            tittel: UtenBetalingTekst.tittel(ub.1, kategori: Kurs.kategori(tekst: b.tittel + " " + b.grunn, leverandor: "").rawValue),
                            under: UtenBetalingTekst.under(ub.1, navn: b.tittel, kilde: ub.0.kilde_info)) {
                    UtenBetalingKnapper(bilag: ub.0, u: ub.1, kursTekst: kurs.tittel, viderefakturerTil: forbundet,
                                        ikkeKursetTekst: "Hører ikke til \(kurs.type)et", ikkeKurset: { taBort(b) },
                                        apnet: { apnet = true })
                }
            } else {
            ManglerKort(symbol: mk.symbol, tittel: mk.tittel, under: ([mk.under] + kildeLinjer(b)).joined(separator: "\n"), merke: "b-\(b.id)") {
              VStack(alignment: .leading, spacing: 8) {
                if let l = klarLinje(b) {
                    // Kvittering og banklinje stemmer (serverens kobling): samme banklinjeside som flisen i Superføring
                    NavigationLink {
                        BanklinjeView(linje: l, forvalgtBilag: b.kilde.bilagId, kursTekst: kurs.tittel)
                            .onAppear { apnet = true }
                            .apnetFra("b-\(b.id)")
                    } label: {
                        HStack(spacing: 6) { Image(systemName: "checkmark.circle"); Text("Ligger klar i Superføring – åpne banklinja").multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true) }
                            .frame(maxWidth: .infinity, minHeight: 34)
                    }
                    .buttonStyle(.borderedProminent)
                } else {
                NavigationLink {
                    BokforView(kilde: b.kilde, kursTekst: kurs.tittel, viderefakturerTil: forbundet)
                        .environmentObject(store).environmentObject(web)
                        .onAppear { apnet = true }
                        .apnetFra("b-\(b.id)")
                } label: {
                    KnappEtikett(tekst: "Se kjøpet og finn betalingen", symbol: "doc.text.magnifyingglass", hoyde: 34, fyll: true)
                }
                .buttonStyle(.bordered)
                }
                Button { taBort(b) } label: {
                    KnappEtikett(tekst: "Hører ikke til \(kurs.type)et", symbol: "xmark.circle", hoyde: 34, fyll: true)
                }
                .buttonStyle(.bordered).tint(.secondary)
              }
            }
            }
        case .banklinje(let l) where mk.bekreftet:
            // Tor 13.12.2026 (skisse godkjent): bekreftet uten bilag – grønt, ikke «trolig»
            ManglerKort(symbol: mk.symbol, tittel: mk.tittel, under: mk.under, farge: .green, merke: "l-\(mk.id)") {
                VStack(alignment: .leading, spacing: 8) {
                    Button { apneLinje = ApneLinje(linje: l, utenKvittering: true, merke: "l-\(mk.id)") } label: {
                        KnappEtikett(tekst: "Før i Fiken uten kvittering", symbol: "1.circle.fill", hoyde: 34, fyll: true)
                    }
                    .buttonStyle(.borderedProminent)
                    KvitteringSteg(nr: 2, tekst: "Legg til fakturaen til forbundet")
                    KvitteringSteg(nr: 3, tekst: "Følg opp kvitteringen")
                    Button { apneLinje = ApneLinje(linje: l, utenKvittering: false, merke: "l-\(mk.id)") } label: {
                        KnappEtikett(tekst: "Åpne banklinja", symbol: "building.columns", hoyde: 34, fyll: true)
                    }
                    .buttonStyle(.bordered)
                    Button { angreBekreftelse(l) } label: {
                        KnappEtikett(tekst: "Angre bekreftelsen", symbol: "arrow.uturn.backward", hoyde: 34, fyll: true)
                    }
                    .buttonStyle(.bordered).tint(.secondary)
                }
            }
        case .banklinje(let l):
            // Tor 14.12.2026 (skisse godkjent): først «Hører den til kurset?» med to like knapper.
            // Stegene (Før i Fiken uten kvittering osv.) kommer på det grønne kortet etter «Hører til».
            ManglerKort(symbol: mk.symbol, tittel: mk.tittel, under: "Bare en banklinje – ikke ført i Fiken. " + mk.under, merke: "l-\(mk.id)") {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Hører den til \(kurs.type)et?")
                        .font(.subheadline).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 8) {
                        Button { bekreftLinje(l) } label: {
                            KnappEtikett(tekst: "Hører til", symbol: "checkmark", hoyde: 34, fyll: true)
                        }
                        .buttonStyle(.borderedProminent).tint(.green)
                        // Synlig knapp, ikke bare sveip (Tor 11.12.2026)
                        Button { ikkeKurset(l) } label: {
                            KnappEtikett(tekst: "Hører ikke til", symbol: "xmark", hoyde: 34, fyll: true)
                        }
                        .buttonStyle(.bordered).tint(.secondary)
                    }
                    Button { apneLinje = ApneLinje(linje: l, utenKvittering: false, merke: "l-\(mk.id)") } label: {
                        KnappEtikett(tekst: "Åpne banklinja", symbol: "building.columns", hoyde: 34, fyll: true)
                    }
                    .buttonStyle(.bordered)
                }
            }
        case .ingenting:
            // Står som oransje merke øverst; forslagene ligger i lista bak merket
            EmptyView()
        }
    }

    private var kursSideKjerne: some View {
        let d = tall
        return kursListe(d)
        .background(HuskRulling())  // samme sted i lista når appen kommer tilbake (Tor 13.12.2026)
        // Dra ned for å oppdatere, også på kurssiden (Tor 14.12.2026: «Dra ned her? Ingen refresh da»)
        .oppdaterbar {
            await m.hentBekreftetKjop()
            await m.hentBekreftet()
            await m.last(web: web, disk: disk, data: store.data)
        }
        .navigationTitle(kurs.tittel)
        .tittelStor()
        .navigationSubtitle(Text(kurs.datoMedUkedag + (kurs.alderTekst.map { " · \($0)" } ?? ""))
            .foregroundStyle(kurs.gammelt ? Color.orange : Color.secondary))
        .onAppear {
            guard apnet else { return }
            apnet = false
            Task { await m.last(web: web, disk: disk, data: store.data) }
        }
        .disabled(jobber)
        .overlay { if jobber { ProgressView().controlSize(.large) } }
        // Prøv igjen henter kurset på nytt – gjør ikke handlingen en gang til (kan ha gått i Fiken etter tidsavbrudd)
        .feilBanner($feil, sted: "kurs") { Task { await m.last(web: web, disk: disk, data: store.data) } }
        .feilBanner($m.osloFeil, sted: "kurs") { Task { await m.provOsloIgjen() } }
        .feilBanner($m.bekreftelseFeil, sted: "kurs") { Task { await m.hentBekreftetKjop(); await m.hentBekreftet() } }
            .toolbar { lagFakturaKnapp }
    }

    @ToolbarContentBuilder private var lagFakturaKnapp: some ToolbarContent {
        if let g = kunder.first, kunder.count == 1 {
            ToolbarItem(placement: .confirmationAction) {
                Button { lagFaktura(g) } label: { Label("Lag faktura", systemImage: "doc.badge.plus") }
            }
        } else if kunder.count > 1 {
            ToolbarItem(placement: .confirmationAction) {
                Menu {
                    ForEach(kunder) { g in Button("Til \(g.navn) (\(kr(g.sum)))") { lagFaktura(g) } }
                } label: {
                    Label("Lag faktura", systemImage: "doc.badge.plus")
                }
            }
        }
    }

    private var kursSideMedArk: some View {
        kursSideKjerne
        .sheet(item: $leggTil) { k in
            VelgKundeView(tittel: "Viderefakturer \(kr(k.belop))", forslag: forbundet) { kunde in
                Task { await gjor(frigi: true) { try await m.viderefakturer(k, til: kunde.id, web: web); m.merkLagtTil(k, kunde: kunde.navn) } }
            }
            .environmentObject(store).arkStorrelse()
        }
        .sheet(item: $utkastFor, onDismiss: tilbakeEtterSisteFaktura) { g in
            KursUtkastView(kurs: kurs, kundeId: g.id, kundeNavn: g.navn, linjer: g.linjer,
                           ferdig: { Task { await m.last(web: web, disk: disk, data: store.data) } },
                           sendtTil: { fakturaSendt = true })
            .environmentObject(m).environmentObject(web).environmentObject(store).arkStorrelse()
        }
        .sheet(item: $sendFaktura, onDismiss: tilbakeEtterSisteFaktura) { k in
            SendFakturaView(kilde: k, ferdig: { Task { await m.last(web: web, disk: disk, data: store.data) } },
                            sendtTil: { fakturaSendt = true },
                            foran: AnyView(ForDuSender(kurs: kurs).environmentObject(m)))
                .environmentObject(store).environmentObject(web).arkStorrelse()
        }
        .sheet(item: $kvittering) { KvitteringArk(f: $0) }
        .sheet(item: $forslagFor) { v in
            KursForslagView(kurs: kurs, kat: v.kat, forbundet: forbundet, leggTil: v.leggTil)
                .environmentObject(m).environmentObject(sm).environmentObject(web).environmentObject(store).environmentObject(disk).arkStorrelse()
        }
        .navigationDestination(item: $visKost) { kjopSide($0) }
        .navigationDestination(item: $apneLinje) { a in
            BanklinjeView(linje: a.linje, kursTekst: kurs.tittel, utenKvittering: a.utenKvittering,
                          bekreftTilKurs: (tittel: "\(kurs.tittel.lowercased()) \(KursForslagFinner.kort(kurs.start))", gjor: { bekreftLinje(a.linje) }),
                          kursErBekreftet: m.bekreftet[a.linje.id]?.kurs == kurs.id)
                .onAppear { apnet = true }
                .apnetFra(a.merke)
        }
    }

    private var kursSide: some View {
        kursSideMedArk
        .confirmationDialog("", isPresented: Binding(get: { !forGammelt.isEmpty }, set: { if !$0 { forGammelt = [] } }), titleVisibility: .hidden) {
            Button("Ta \(forGammelt.count == 1 ? "kjøpet" : "de \(forGammelt.count) kjøpene") ut av faktureringen for godt – foreningen tar \(kr(forGammelt.reduce(0) { $0 + $1.netto })) selv",
                   role: .destructive) {
                let liste = forGammelt
                Task { await gjor { for v in liste { try await m.dekkSelv(v, web: web) } } }
            }
            Button("Avbryt", role: .cancel) {}
        }
        .confirmationDialog("", isPresented: Binding(get: { dekkSelv != nil }, set: { if !$0 { dekkSelv = nil } }), titleVisibility: .hidden) {
            if let v = dekkSelv {
                Button("Ta den ut av fakturaen – foreningen dekker \(kr(v.netto)) selv", role: .destructive) {
                    Task { await gjor { try await m.dekkSelv(v, web: web) } }
                }
            }
            Button("Avbryt", role: .cancel) {}
        }
        .confirmationDialog("Slette fakturautkastet til \(slett?.til ?? "")?", isPresented: Binding(get: { slett != nil }, set: { if !$0 { slett = nil } }),
                            titleVisibility: .visible) {
            Button("Slett utkastet", role: .destructive) {
                if let u = slett { Task { await gjor { try await m.slettUtkast(u, web: web) } } }
            }
            Button("Avbryt", role: .cancel) {}
        } message: {
            Text("Linjene går tilbake til viderefaktureringen, så du kan lage et nytt utkast.")
        }
    }

    // MARK: Merkene øverst (Tor 12.12.2026)

    /// Grønt merke per kategori som er kommet inn, oransje «Finn» for det som mangler, rødt for det Tor har avvist
    @ViewBuilder private var sjekkMerker: some View {
        let forventet = Dictionary(kurs.forventet.map { ($0.0, $0.1) }, uniquingKeysWith: max)
        MerkeFlyt(mellomrom: 6) {
            ForEach([Kurs.Kategori.snacks, .lunsj, .middag, .hotell, .lokale, .annet], id: \.self) { kat in
                let har = kurs.kostnader.filter { $0.kategori == kat && m.tilstand($0) != .oslo }
                let skal = forventet[kat] ?? 0
                let mangler = (kat == .hotell && har.isEmpty && skal == 0 && kurs.sjekkHotell) || (kat != .snacks && har.count < skal)
                if mangler && m.ingen(kat, kurs: kurs) {
                    // Krysset av i Send faktura (Tor 15.12.2026) – trykk angrer avkryssingen
                    Button { m.settIngen(kat, kurs: kurs, angre: true) } label: {
                        merke("Ingen \(kat.rawValue.lowercased())", symbol: "checkmark", farge: .green, pil: false, ramme: false)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityHint("Angrer avkryssingen")
                } else if kat == .hotell && har.isEmpty && skal == 0 && kurs.sjekkHotell {
                    // Fast sjekk (Tor 13.12.2026): grått uten tegn på hotell – trykk viser om hotell skal være med
                    Button { forslagFor = ForslagValg(kat: kat) } label: {
                        merke("Hotell · Finn", symbol: kat.ikon, farge: .secondary, pil: true, ramme: true)
                    }
                    .buttonStyle(.borderless)
                } else if kat != .snacks && har.count < skal {
                    Button { forslagFor = ForslagValg(kat: kat) } label: {
                        merke(skal > 1 ? "\(kat.rawValue) \(har.count) av \(skal) · Finn" : "\(kat.rawValue) mangler · Finn",
                              symbol: kat.ikon, farge: .orange, pil: true, ramme: true)
                    }
                    .buttonStyle(.borderless)
                } else if !har.isEmpty {
                    let fakturert = har.allSatisfy { if case .fakturert = m.tilstand($0) { return true }; if case .manuelt = m.tilstand($0) { return true }; return false }
                    let tekst = kat.rawValue + (skal > 1 ? " \(har.count) av \(skal)" : (har.count > 1 ? " \(har.count)" : "")) + (fakturert ? " · fakturert" : "")
                    if har.count == 1, let k = har.first {
                        Button { visKost = k } label: { merke(tekst, symbol: "checkmark", farge: .green, pil: false, ramme: false) }
                            .buttonStyle(.borderless)
                    } else {
                        Menu {
                            ForEach(har) { k in
                                Button("\(datoKort(k.dato)) \(k.detalj ?? k.leverandorNavn) · \(kr(k.belop))") { visKost = k }
                            }
                        } label: { merke(tekst, symbol: "checkmark", farge: .green, pil: false, ramme: false) }
                    }
                }
            }
            // «Avvist N» er slått sammen med «Legg til» (Tor 14.12.2026): én liste med forslagene øverst
            // og det du har avvist nederst i rødt
            // Tor 13.12.2026: «hvor er knappen for å legge til?» – også når alt er kommet inn
            Button { forslagFor = ForslagValg(kat: nil, leggTil: true) } label: {
                merke("Legg til", symbol: "plus", farge: .accentColor, pil: true, ramme: false)
            }
            .buttonStyle(.borderless)
        }
        .padding(.vertical, 2)
    }

    private func merke(_ tekst: String, symbol: String, farge: Color, pil: Bool, ramme: Bool) -> some View {
        HStack(spacing: 4) {
            Image(systemName: symbol).font(.caption.weight(.bold))
            Text(tekst)
            if pil { Image(systemName: "chevron.right").font(.caption2.weight(.semibold)) }
        }
        .font(.subheadline.weight(.medium))
        .foregroundStyle(farge)
        .padding(.horizontal, 10).padding(.vertical, 5)
        .background(farge.opacity(0.14), in: Capsule())
        .overlay { if ramme { Capsule().strokeBorder(farge.opacity(0.6), lineWidth: 1) } }
        .fixedSize()
    }

    // MARK: Sjekklisten

    struct Mangel: Identifiable {
        enum Hva { case bilag(KursBilag), banklinje(Banklinje), ingenting }
        let id: String
        let hva: Hva
        let symbol: String
        let tittel: String
        let under: String
        var teller = true
        /// Tor har bekreftet banklinja til dette kurset uten bilag (grønt kort, «Angre bekreftelsen»)
        var bekreftet = false
        /// Banklinjer og førte kjøp som trolig er det som mangler (Tor 11.12.2026)
        var trolige: [Trolig] = []
    }

    /// Det som mangler før kurset kan faktureres: bilag som er funnet men ikke ført, utbetalinger rundt kurset
    /// uten kvittering, og kategorier som pleier å komme (lunsj, middag, hotell) men ikke finnes noe sted.
    private func sjekk(ikke: [Kurskostnad]) -> [Mangel] {
        var ut: [Mangel] = []
        var dekket: Set<Kurs.Kategori> = []
        let fp = Date.FormatStyle().day().month(.defaultDigits).locale(Locale(identifier: "nb_NO"))

        for b in m.bilagFor(kurs) {
            let kat = Kurs.kategori(tekst: b.tittel + " " + b.grunn, leverandor: "")
            dekket.insert(kat)
            ut.append(Mangel(id: "b-\(b.id)", hva: .bilag(b), symbol: kat.ikon,
                             tittel: kat == .annet ? "Et bilag er ikke ført" : "\(kat.rawValue) er ikke ført",
                             under: [b.dato.map { datoTekst($0) }, b.tittel, b.grunn].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")))
        }

        // «Trolig denne» (Tor 11.12.2026): banklinjer som ikke er ført og kjøp som er ført et annet sted, samme dag/kveld
        let uforte = sm.samlet.filter { l -> Bool in
            if case .trenger = sm.status(l) { return true } else { return false }
        }
        // Linjer Tor har bekreftet til et annet kurs, foreslås ikke her (Tor 13.12.2026)
        let annetKurs: (Int) -> Bool = { id in self.m.bekreftet[id].map { $0.kurs != self.kurs.id } ?? false }
        var trolige = TroligFinner.linjer(uforte.filter { m.bekreftet[$0.id] == nil }, kurs: kurs)
            .mapValues { liste in liste.filter { t in !m.erAvvist(t, kurs: kurs) } }
        for (kat, liste) in m.trolige(kurs) { trolige[kat, default: []] += liste }
        let troligLinjer = Set(trolige.values.flatMap { $0 }.compactMap { t -> Int? in
            if case .linje(let l) = t.kilde { return l.id } else { return nil }
        })

        // Grovt utvalg – kurs.iKursvinduet avgjør per kategori (fakturaer kan komme inntil 35 dager etter)
        let fra = Calendar.current.date(byAdding: .day, value: -2, to: kurs.start) ?? kurs.start
        let til = Calendar.current.date(byAdding: .day, value: 36, to: kurs.slutt) ?? kurs.slutt
        for l in sm.samlet where !l.ignorert && l.belop < 0 && !troligLinjer.contains(l.id) && !annetKurs(l.id) {
            guard case .trenger = sm.status(l), let d = dag(l.dato) else { continue }
            let mottaker = l.mottaker ?? l.tittel
            // Bekreftet hit av Tor: står på kurset uansett vindu og kategori, grønt (Tor 13.12.2026)
            if let b = m.bekreftet[l.id], b.kurs == kurs.id {
                let kat = b.kategori.flatMap { Kurs.Kategori(rawValue: $0) } ?? Kurs.kategori(tekst: l.tekst + " " + l.tittel, leverandor: l.mottaker ?? "")
                dekket.insert(kat)
                let naar = dag(b.laget).map { " · av deg \(Calendar.current.component(.day, from: $0)).\(Calendar.current.component(.month, from: $0))" } ?? ""
                ut.append(Mangel(id: "l-\(l.id)", hva: .banklinje(l), symbol: kat.ikon,
                                 tittel: "\(d.formatted(fp)) \(kurs.type): \(kr(abs(l.kroner))) til \(mottaker)",
                                 under: "Bekreftet \(kat.rawValue.lowercased())\(naar). Ikke ført i Fiken. Ingen kvittering.",
                                 bekreftet: true))
                continue
            }
            guard d >= fra, d <= til else { continue }
            let kat = Kurs.kategori(tekst: l.tekst + " " + l.tittel, leverandor: l.mottaker ?? "")
            guard kat != .annet && kat != .lokale, kurs.iKursvinduet(l, kategori: kat), !m.erAvvist(linje: l, kurs: kurs) else { continue }
            dekket.insert(kat)
            ut.append(Mangel(id: "l-\(l.id)", hva: .banklinje(l), symbol: kat.ikon,
                             tittel: "\(d.formatted(fp)) \(kurs.type): \(kr(abs(l.kroner))) til \(mottaker)",
                             under: "Trolig \(kat.rawValue.lowercased()). Ingen kvittering er lastet opp."))
        }

        if !kurs.kostnader.isEmpty {
            for (kat, antall) in kurs.forventet where kat != .snacks && !dekket.contains(kat) {
                let har = kurs.kostnader.filter { $0.kategori == kat }.count
                guard har < antall else { continue }
                let t = (trolige[kat] ?? []).sorted { $0.dato < $1.dato }
                ut.append(Mangel(id: "k-\(kat.rawValue)", hva: .ingenting, symbol: kat.ikon,
                                 tittel: antall > 1 ? "\(kat.rawValue): \(har) av \(antall) kursdager" : "\(kat.rawValue) er ikke kommet inn",
                                 under: t.isEmpty ? "Ingen kvittering eller utbetaling funnet i innboksen, e-posten eller banken."
                                     : (t.count == 1 ? "Fant én linje som trolig hører til." : "Fant \(t.count) linjer som trolig hører til."),
                                 trolige: t))
            }
        }
        return ut
    }

    // MARK: Feil datoer (Tor 12.12.2026)

    @ViewBuilder
    private func feilDatoRad(_ k: Kurskostnad) -> some View {
        let mal = m.kursFor(k, unntatt: kurs)
        let fakturert = m.vfInfo[k.id]?.fakturert == true
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(k.tittel).font(.body.weight(.semibold))
                Spacer()
                Text(kr(k.belop)).monospacedDigit()
            }
            Text("\(k.leverandorNavn.isEmpty ? "Kjøp" : k.leverandorNavn) · ført \(datoKort(k.dato))")
                .font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if let g = k.gjelderTekst {
                Label("Gjelder \(g)", systemImage: "calendar")
                    .font(.footnote.weight(.semibold)).foregroundStyle(.red)
            }
            if let kilde = k.gjelder_kilde {
                Text("Fra \(kilde)").font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            if fakturert {
                Text("Er alt fakturert på dette kurset – krediter linja i Fiken og fakturer den på riktig kurs.")
                    .font(.footnote.weight(.medium)).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 8) {
                if let mal, !fakturert {
                    Button {
                        Task { await gjor { try await m.flyttTil(k, til: mal, web: web) } }
                    } label: {
                        HStack(spacing: 6) { Image(systemName: "arrow.left.arrow.right"); Text("Flytt til \(Kurs.dagerTekst(mal.start, mal.sisteDag))").multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true) }
                            .frame(maxWidth: .infinity, minHeight: 30)
                    }
                    .buttonStyle(.bordered).tint(.red)
                }
                Button {
                    horerTil(k, kurs)
                } label: {
                    Text("Riktig her").frame(maxWidth: .infinity, minHeight: 30)
                }
                .buttonStyle(.bordered)
            }
            .font(.subheadline.weight(.semibold))
        }
        .padding(.vertical, 4)
        .listRowBackground(Color.red.opacity(0.10))
    }

    // MARK: Hører til et annet kurs (Tor 11.12.2026)

    /// Oransje rad for en kostnad som er merket, ligger i utkast eller er fakturert for et annet kurs
    private func annetKursRad(_ k: Kurskostnad, _ a: AnnetKurs) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "exclamationmark.circle.fill")
                .font(.title2).foregroundStyle(.orange).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline) {
                    Text(k.tittel).font(.headline)
                    Spacer(minLength: 8)
                    Text(kr(k.belop)).font(.headline).monospacedDigit()
                }
                Text([k.leverandorNavn, datoTekst(k.dato)].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.subheadline).foregroundStyle(.secondary)
                Text("\(a.hvordan) for \(a.navn)").font(.subheadline.weight(.medium)).foregroundStyle(.orange)
                Text(a.grunn).font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                if !a.fakturert {
                    HStack(spacing: 10) {
                        Button {
                            Task { await gjor { try await m.flyttHit(k, kurs: kurs, web: web) } }
                        } label: {
                            Text("Flytt til dette kurset").frame(maxWidth: .infinity, minHeight: 30)
                        }
                        .buttonStyle(.borderedProminent).tint(.orange)
                        Button { horerTil(k, a.kurs) } label: {
                            Text("Hører til \(a.kurs.tittel)").frame(maxWidth: .infinity, minHeight: 30)
                        }
                        .buttonStyle(.bordered)
                    }
                    .font(.subheadline.weight(.semibold))
                    .padding(.top, 6)
                }
            }
        }
        .padding(.vertical, 4)
        .listRowBackground(Color.orange.opacity(0.10))
    }

    private func horerTil(_ k: Kurskostnad, _ annet: Kurs) {
        let modell = m, w = web, dk = disk, data = store.data
        modell.horerTil(k, kurs: annet)
        store.vis(.init(tekst: "«\(k.tittel)» flyttet til \(annet.tittel)") {
            await MainActor.run { modell.horerTil(k, kurs: nil) }
            await modell.last(web: w, disk: dk, data: data)
        })
        Task { await m.last(web: web, disk: disk, data: store.data) }
    }

    // MARK: Trolig denne

    private typealias Status = (String, String, String?, Color)
    private func st(_ n: String, _ v: String, _ sym: String?, _ c: Color) -> Status { (n, v, sym, c) }

    @ViewBuilder private func troligKort(_ t: Trolig) -> some View {
        let kat = t.kategori.rawValue.lowercased()
        switch t.kilde {
        case .linje(let l):
            TroligKort(t: t, statuser: [
                st("I Fiken", "Uregistrert banklinje", "exclamationmark.circle", Color.orange),
                m.bilagLinjer.contains(l.id) ? st("Vedlegg", "Funnet i e-posten", "paperclip", Color.green) : st("Vedlegg", "Ingen", "xmark", Color.orange),
                st("Viderefakturering", "–", nil, Color.secondary),
                st("Fakturert", "–", nil, Color.secondary),
            ]) {
                NavigationLink {
                    BanklinjeView(linje: l, kursTekst: kurs.tittel)
                        .onAppear { apnet = true }
                } label: {
                    KnappEtikett(tekst: "Før som \(kat) og merk til NLF", symbol: "building.columns", hoyde: 34, fyll: true)
                }
                .buttonStyle(.borderedProminent).tint(.teal)
                ikkeDenneKnapp(t)
            }
        case .kjop(let kj):
            let vf = m.kandidatVf[kj.handel]
            let merket = vf?.first
            let annet = merket.flatMap { v in
                m.annetKurs(beskrivelse: v.beskrivelse, utkast: v.utkastId, fakturert: v.fakturert, handel: kj.handel, dato: t.dato, her: kurs)
            }
            let faktura = vf?.first(where: { v in v.fakturert })
            let fakturaInfo = faktura.flatMap { f in store.data.salg.first { $0.id == f.faktura } }
            let fakturert: Status = {
                guard let faktura else { return st("Fakturert", vf == nil ? "–" : "Nei", nil, vf == nil ? Color.secondary : Color.orange) }
                guard let fi = fakturaInfo else { return st("Fakturert", "Ja, til \(faktura.kunde)", "checkmark", Color.green) }
                let nr = fi.nr.map { "Faktura \($0)" } ?? "Faktura"
                return fi.oppgjort == true ? st("Fakturert", "\(nr) · betalt", "checkmark", Color.green) : st("Fakturert", "\(nr) · ikke betalt", "clock", Color.orange)
            }()
            TroligKort(t: t, statuser: [
                st("I Fiken", "Ført · «\(kj.tekst ?? kj.navn)»", "checkmark", Color.green),
                kj.vedlegg > 0 ? st("Vedlegg", kj.vedlegg == 1 ? "1 fil" : "\(kj.vedlegg) filer", "paperclip", Color.green) : st("Vedlegg", "Ingen", "xmark", Color.orange),
                annet != nil ? st("Viderefakturering", "\(annet!.hvordan) til \(merket!.kunde) · \(annet!.navn)", "exclamationmark.circle", Color.orange)
                    : vf == nil ? st("Viderefakturering", "Ikke sjekket ennå", nil, Color.secondary)
                    : merket == nil ? st("Viderefakturering", "Ikke merket", "exclamationmark.circle", Color.orange)
                    : merket!.utkast ? st("Viderefakturering", "I fakturautkast til \(merket!.kunde)", "doc.badge.clock", Color.blue)
                    : st("Viderefakturering", "Merket til \(merket!.kunde)", "checkmark", Color.green),
                fakturert,
            ]) {
                let merk = merket == nil
                if let annet, annet.fakturert {
                    Text("Fakturert på \(annet.navn) – kan ikke flyttes herfra.").font(.footnote).foregroundStyle(.secondary)
                } else if annet != nil {
                    Button {
                        Task { await gjor { try await m.flyttHit(t, kurs: kurs, web: web) } }
                    } label: {
                        KnappEtikett(tekst: "Flytt til dette kurset", symbol: "arrow.right.circle", hoyde: 34, fyll: true)
                    }
                    .buttonStyle(.borderedProminent).tint(.teal)
                } else {
                Button {
                    Task { await gjor { try await m.knytt(t, til: kurs, merkTil: merk ? forbundet?.id : nil, web: web) } }
                } label: {
                    KnappEtikett(tekst: merk ? "Knytt til kurset og merk til NLF" : "Knytt kjøpet til kurset", symbol: "link", hoyde: 34, fyll: true)
                }
                .buttonStyle(.borderedProminent).tint(.teal)
                }
                ikkeDenneKnapp(t)
            }
        }
    }

    /// Synlig i stedet for sveip (Tor 11.12.2026: «Sveiping bare gjør noe rart jeg ikke skjønner»)
    private func ikkeDenneKnapp(_ t: Trolig) -> some View {
        Button { ikkeDenne(t) } label: {
            KnappEtikett(tekst: "Hører ikke til \(kurs.type)et", symbol: "xmark.circle", hoyde: 34, fyll: true)
        }
        .buttonStyle(.bordered).tint(.secondary)
    }

    private func ikkeDenne(_ t: Trolig) {
        let modell = m, k = kurs
        modell.avvisTrolig(t, kurs: k)
        store.vis(.init(tekst: "«\(t.sted)» tatt bort fra \(t.kategori.rawValue.lowercased())") { await MainActor.run { modell.avvisTrolig(t, kurs: k, angre: true) } })
    }

    /// Bekrefter banklinja til dette kurset uten bilag (fra banklinja), med Angre i boblen
    private func bekreftLinje(_ l: Banklinje) {
        let modell = m, k = kurs
        let kat = Kurs.kategori(tekst: l.tekst + " " + l.tittel, leverandor: l.mottaker ?? "")
        Task {
            do {
                try await modell.bekreft(l, kurs: k, kategori: kat == .annet ? nil : kat)
                store.vis(.init(tekst: "Bekreftet til \(k.tittel.lowercased()) \(KursForslagFinner.kort(k.start))") {
                    try? await modell.bekreft(l, kurs: k, kategori: nil, angre: true)
                })
            } catch { feil = "Bekreftelsen ble ikke lagret: \(norskFeil(error))" }
        }
    }

    private func angreBekreftelse(_ l: Banklinje) {
        let modell = m, k = kurs
        let gammel = m.bekreftet[l.id]
        Task {
            do {
                try await modell.bekreft(l, kurs: k, kategori: nil, angre: true)
                store.vis(.init(tekst: "Bekreftelsen er tatt bort") {
                    try? await modell.bekreft(l, kurs: k, kategori: gammel?.kategori.flatMap { Kurs.Kategori(rawValue: $0) })
                })
            } catch { feil = "Bekreftelsen ble ikke tatt bort: \(norskFeil(error))" }
        }
    }

    private func ikkeKurset(_ l: Banklinje) {
        let modell = m, k = kurs
        modell.avvisLinje(l, kurs: k)
        store.vis(.init(tekst: "\(kr(abs(l.kroner))) til \(l.mottaker ?? l.tittel) tatt bort fra kurset") { await MainActor.run { modell.avvisLinje(l, kurs: k, angre: true) } })
    }

    private func taBort(_ b: KursBilag) {
        let modell = m, k = kurs
        modell.avvis(b, kurs: k)
        store.vis(.init(tekst: "«\(b.tittel)» tatt bort fra kurset") { await MainActor.run { modell.avvis(b, kurs: k, angre: true) } })
    }

    /// Bytt kategori på kostnaden (Tor 18.12.2026: «Hvordan kan jeg endre kategorien?»). Lagres som bekreftelse
    /// til dette kurset med den valgte kategorien, med Angre i boblen.
    private func kategoriMeny(_ k: Kurskostnad) -> some View {
        Menu {
            ForEach(Kurs.Kategori.allCases, id: \.self) { kat in
                Button { byttKategori(k, til: kat) } label: { Label(kat.rawValue, systemImage: kat.ikon) }
                    .disabled(kat == k.kategori)
            }
        } label: {
            Label("Kategori: \(k.kategori.rawValue)", systemImage: k.kategori.ikon)
                .font(.subheadline)
        }
        .accessibilityLabel("Endre kategori, nå \(k.kategori.rawValue)")
    }

    private func byttKategori(_ k: Kurskostnad, til kat: Kurs.Kategori) {
        let forrige = k.kategori, modell = m, kk = kurs, w = web, dk = disk, data = store.data
        // Var kostnaden ikke bekreftet fra før, skal Angre heller ikke la den stå bekreftet (feiljakt 2026-12-22-ko-regnskap-37)
        let varBekreftet = m.bekreftetKurs(k.handel, k.belop) != nil
        Task {
            await gjor { try await modell.bekreft(kjop: k.handel, belop: k.belop, kurs: kk, kategori: kat) }
            guard feil == nil else { return }
            store.vis(.init(tekst: "Kategori: \(kat.rawValue)") {
                try? await modell.bekreft(kjop: k.handel, belop: k.belop, kurs: kk, kategori: forrige, angre: !varBekreftet)
                await modell.last(web: w, disk: dk, data: data)
            })
        }
    }

    private func angreOslo(_ k: Kurskostnad) {
        let modell = m
        store.vis(.init(tekst: "«\(k.tittel)» dekkes av Oslo") { try? await modell.merkOslo(k, dekker: false) })
    }

    /// Kjøpssiden bak en kurskostnad (samme side som viderefaktureringen bruker)
    private func kjopSide(_ k: Kurskostnad, bekreft: KjopBekreft? = nil) -> some View {
        let st = m.tilstand(k)
        let kanTasUt: Bool = { if case .fakturert = st { return false }; if case .manuelt = st { return false }; return st != .oslo }()
        let ut: (() async -> Void)? = kanTasUt ? { await ikkeViderefakturer(k) } : nil
        return KjopSide(v: Viderefakturering(id: 0, handel: k.handel, kundeId: 0, kundeNavn: st.kunde ?? "",
                                               dato: k.dato, beskrivelse: k.tekst ?? k.tittel, netto: k.belop),
                          kursType: kurs.type,
                          ikkeKurset: { ikkeKursetKost(k) },
                          ikkeViderefakturer: ut,
                          godkjenn: st == .ikkeLagtTil ? { kunde in Task { await gjor(frigi: true) { try await m.viderefakturer(k, til: kunde.id, web: web); m.merkLagtTil(k, kunde: kunde.navn) } } } : nil,
                          godkjennForslag: forbundet,
                          bekreft: bekreft)
            .apnetFra("k-\(k.id)")
    }

    /// Bilaget slik serveren sist så det (store.data.innboks), med «uten betaling» når foreningens kontoer ikke har betalingen
    private func utenBetaling(_ b: KursBilag) -> (Bilag, UtenBetaling)? {
        guard case .fiken(let bil) = b.kilde else { return nil }
        let fersk = store.data.innboks.first { $0.document_id == bil.document_id } ?? bil
        return fersk.uten_betaling.map { (fersk, $0) }
    }

    /// Hvor og når bilaget kom til Fiken (Tor 12.12.2026)
    private func kildeLinjer(_ b: KursBilag) -> [String] {
        guard case .fiken(let bil) = b.kilde else { return [] }
        return (store.data.innboks.first { $0.document_id == bil.document_id } ?? bil).kilde_info?.linjer ?? []
    }

    /// Banklinja serverens kobling fant for bilaget (samme som flisen «Bilag er klare» bruker)
    private func klarLinje(_ b: KursBilag) -> Banklinje? {
        guard case .fiken(let bil) = b.kilde,
              let lid = (store.data.innboks.first { $0.document_id == bil.document_id } ?? bil).bank_linje else { return nil }
        return sm.samlet.first { $0.id == lid }
    }

    private func erBekreftet(_ v: Viderefakturering) -> Bool { m.bekreftetKurs(v.handel, v.netto) == kurs.id }

    /// Sveip på en linje i fakturaen: bekreft til kurset (eller ta bort), med Angre i boblen (Tor 14.12.2026)
    private func bekreftLinje(_ v: Viderefakturering) {
        let angre = erBekreftet(v)
        let kat = m.bekreftetKategori(v.handel, v.netto) ?? Kurs.kategori(tekst: v.beskrivelse, leverandor: "")
        let modell = m, k = kurs, s = store
        Task {
            do {
                try await modell.bekreft(kjop: v.handel, belop: v.netto, kurs: k, kategori: kat == .annet ? nil : kat, angre: angre)
                s.vis(.init(tekst: angre ? "Bekreftelsen er tatt bort" : "\(kat == .annet ? "Kostnaden" : kat.rawValue) \(KursForslagFinner.kort(dag(v.dato) ?? Date())) bekreftet") {
                    try? await modell.bekreft(kjop: v.handel, belop: v.netto, kurs: k, kategori: kat == .annet ? nil : kat, angre: !angre)
                })
            } catch {
                s.feil = "Bekreftelsen ble ikke lagret: \(norskFeil(error))"
            }
        }
    }

    /// Tor 12.12.2026: kostnaden hører ikke til kurset – med Angre i boblen
    private func ikkeKursetKost(_ k: Kurskostnad) {
        let modell = m, w = web, dk = disk, data = store.data
        modell.ikkeKurs(k)
        store.vis(.init(tekst: "«\(k.tittel)» tatt bort fra kurset") {
            await MainActor.run { modell.ikkeKurs(k, angre: true) }
            await modell.last(web: w, disk: dk, data: data)
        })
        Task { await m.last(web: web, disk: disk, data: store.data) }
    }

    /// Tor 12.12.2026: ikke viderefakturer likevel – foreningen dekker selv, med Angre i boblen
    private func ikkeViderefakturer(_ k: Kurskostnad) async {
        let modell = m, w = web, dk = disk, data = store.data
        await gjor {
            let v = try await modell.ikkeViderefakturer(k, web: w)
            store.vis(.init(tekst: "\(kr(k.belop)) viderefaktureres ikke") {
                // Feiler Angre, skal det synes – før skjedde ingenting, og linja sto fortsatt utenfor viderefaktureringen
                do { try await modell.angreIkkeViderefakturer(k, v, web: w) }
                catch { await MainActor.run { store.feil = "Angre gikk ikke: \(norskFeil(error))" } }
                await modell.last(web: w, disk: dk, data: data)
            })
        }
    }

    /// Fakturautkastet som alt finnes i Fiken for denne mottakeren på kurset
    /// Etter sendt faktura: er det ingen flere fakturaer å lage på kurset, gå tilbake til oversikten
    /// (Tor 15.12.2026: «ikke bare dump meg her igjen» – også når noe annet, som hotell, fortsatt mangler)
    private func tilbakeEtterSisteFaktura() {
        guard fakturaSendt else { return }
        fakturaSendt = false
        // Tor 15.12.2026: «ta meg tilbake til hovedoversikten istedenfor å dumpe meg hit igjen» – alltid etter sending,
        // ikke bare når kurset ikke har flere linjer (det slo ikke til når Fiken ennå ikke hadde merket linjene fakturert)
        tilbake()
        Task { await m.last(web: web, disk: disk, data: store.data) }
    }

    private func finnesUtkast(_ g: KundeGruppe) -> Fakturautkast? {
        g.linjer.lazy.compactMap(\.utkastId).compactMap { m.utkast[$0] }.first
    }
    /// «Lag faktura» for hele lista (Tor 14.12.2026): finnes det et utkast fra før, legges de nye linjene i det,
    /// og Send åpnes med alle linjene. Ellers lages utkastet som før.
    private func lagFaktura(_ g: KundeGruppe) {
        guard let u = finnesUtkast(g) else {
            utkastFor = KundeGruppe(id: g.id, navn: g.navn, linjer: g.linjer.filter { $0.utkastId == nil })
            return
        }
        // Sperre før Task: to raske trykk la linjene dobbelt i utkastet (feiljakt 2026-12-16)
        guard !jobber else { return }
        jobber = true
        let nye = g.linjer.filter { $0.utkastId == nil }
        let alle = g.linjer
        Task {
            await gjor { if !nye.isEmpty { try await m.leggIUtkast(nye, uuid: u.uuid, web: web) } }
            guard feil == nil else { return }
            let ny = Fakturautkast(id: u.id, uuid: u.uuid, til: u.til, sum: alle.reduce(0) { $0 + $1.netto }, tekst: u.tekst)
            sendFaktura = SendFakturaKilde(hva: .utkast(ny, kundeId: g.id, linjer: alle))
        }
    }

    /// frigi: siden låses bare mens selve handlingen går, og hentes så på nytt i bakgrunnen uten hjul (ytelse
    /// 2026-12-22-yt-regnskap-04 – før var siden låst i flere sekunder etter hvert trykk). Brukes BARE der handlingen
    /// selv viser resultatet på raden med en gang («Oslo dekker», «Viderefakturer»), så knappen ikke kan trykkes en gang
    /// til mens den gamle tilstanden står. De andre handlingene (flytt, knytt, utkast) viser først resultatet etter
    /// hentingen og holder derfor låsen – ellers kunne et nytt trykk gjøre det samme to ganger i Fiken.
    private func gjor(frigi: Bool = false, _ f: () async throws -> Void) async {
        // Bare den siste handlingen slipper låsen: en tidligere som bare henter i bakgrunnen (frigi), låste før opp siden mens
        // den neste holdt på i Fiken – da kunne samme knapp trykkes to ganger (feiljakt 2026-12-22-ko-regnskap-5)
        jobbNr += 1
        let min = jobbNr
        jobber = true
        defer { if jobbNr == min { jobber = false } }
        feil = nil
        // En handling starter aldri mens forrige henting ennå går: da kunne den bygge på tilstanden fra før hentingen
        // (f.eks. «viderefaktureres ikke» på en linje som nettopp ble lagt til). Høyst 20 s, så siden aldri henger.
        var ventet = 0
        while m.laster && ventet < 200 { try? await Task.sleep(for: .milliseconds(100)); ventet += 1 }
        var gikk = true
        do {
            try await f()
        } catch { feil = norskFeil(error); gikk = false }
        if frigi && gikk && jobbNr == min { jobber = false }
        // Hent på nytt også ved feil, så siden viser det som faktisk står i Fiken (feiljakt gj-b34-06)
        await m.last(web: web, disk: disk, data: store.data)
    }
}

/// Velg kunde (foreslår forbundet først)
/// Velg kunde for viderefakturering fra kurssiden: det samme kundevalget som resten av appen (KontaktVelger i
/// felles/Regnskap/BokforView.swift), med forbundet som forslag øverst. Tor 13.12.2026: ikke egne kopier av lister.
struct VelgKundeView: View {
    let tittel: String
    let forslag: Kontakt?
    let valgt: (Kontakt) -> Void
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var lukk

    var body: some View {
        NavigationStack {
            KontaktVelger(tittel: tittel, kontakter: store.kunder,
                          valgt: Binding(get: { nil }, set: { if let k = $0 { valgt(k) } }),
                          leverandor: false, forslag: forslag)
                .tittelInline()
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Avbryt") { lukk() } } }
        }
        .presentationDetents([.medium, .large])
    }
}

/// Viderefakturering som ikke hører til et kurs, per kunde, eldste først
struct AnnenViderefakturering: View {
    @EnvironmentObject var m: KursModell
    @EnvironmentObject var web: FikenWeb
    @EnvironmentObject var store: Store
    @State private var utkastFor: KursView.KundeGruppe?
    @State private var feil: String?
    @State private var jobber = false
    /// Linja Tor sveipet på – valgboksen spør hva som skal skje
    @State private var fjern: Viderefakturering?
    @State private var sendFaktura: SendFakturaKilde?
    /// Linjer som venter til neste faktura (i databasen, med kopi på enheten; ligger fortsatt på viderefakturering i Fiken)
    @AppStorage("vfVenter-v1") private var venterLagret = ""

    private var venterIder: Set<Int> { Set(venterLagret.split(separator: ",").compactMap { Int($0) }) }
    private func settVenter(_ ny: Set<Int>) {
        let gammel = venterIder
        venterLagret = ny.sorted().map(String.init).joined(separator: ",")
        ValgLager.delt.endret(.vfVenter, fra: ValgLager.ider(gammel), til: ValgLager.ider(ny))
    }
    private var venter: [Viderefakturering] {
        m.annet.filter { $0.utkastId == nil && venterIder.contains($0.id) }.sorted { $0.dato < $1.dato }
    }

    private var venterGrupper: [KursView.KundeGruppe] {
        Dictionary(grouping: venter, by: \.kundeId)
            .map { KursView.KundeGruppe(id: $0.key, navn: $0.value.first?.kundeNavn ?? "", linjer: $0.value) }
            .sorted { $0.navn < $1.navn }
    }

    private var grupper: [KursView.KundeGruppe] {
        Dictionary(grouping: m.annet.filter { $0.utkastId == nil && !venterIder.contains($0.id) }, by: \.kundeId)
            .map { KursView.KundeGruppe(id: $0.key, navn: $0.value.first?.kundeNavn ?? "", linjer: $0.value.sorted { $0.dato < $1.dato }) }
            .sorted { $0.navn < $1.navn }
    }

    var body: some View {
        List {
            ForEach(grupper) { g in
                Section {
                    ForEach(g.linjer) { v in
                        // Tor 9.12.2026: «Jeg må kunne trykke på de for å faktisk se hva de er»
                        // Synlig knapp på raden i tillegg til sveip og langt trykk (gjennomgang 21.12.2026: sveip er usynlig)
                        HStack(spacing: 4) {
                            NavigationLink { KjopSide(v: v) } label: { VfRad(v: v) }
                            Menu {
                                Button("Fjern", systemImage: "minus.circle") { fjern = v }
                            } label: { flereValgEtikett }
                            .buttonStyle(.borderless)
                            .accessibilityLabel("Flere valg")
                        }
                        .swipeActions(edge: .trailing) {
                            // Tor 9.12.2026 (skissen): valgboks uten tittel, knappene sier hva som skjer
                            Button("Fjern", systemImage: "minus.circle") { fjern = v }.tint(.red)
                        }
                        .contextMenu { Button("Fjern", systemImage: "minus.circle") { fjern = v } }
                    }
                    LabeledContent {
                        Text(kr(g.sum)).monospacedDigit().font(.headline)
                    } label: {
                        Text("Sum").font(.headline)
                    }
                    ListeKnapp(tittel: "Lag faktura", symbol: "doc.badge.plus") { utkastFor = g }
                } header: {
                    Text(g.navn).textCase(nil)
                }
            }
            if !venter.isEmpty {
                Section {
                    ForEach(venter) { v in
                        HStack(spacing: 4) {
                            NavigationLink { KjopSide(v: v) } label: { VfRad(v: v) }
                            Menu {
                                Button("Flytt til Lag faktura", systemImage: "arrow.up") { taMed([v.id]) }
                            } label: { flereValgEtikett }
                            .buttonStyle(.borderless)
                            .accessibilityLabel("Flere valg")
                        }
                        .swipeActions(edge: .leading) {
                            Button("Flytt til Lag faktura", systemImage: "arrow.up") { taMed([v.id]) }.tint(.blue)
                        }
                        .contextMenu { Button("Flytt til Lag faktura", systemImage: "arrow.up") { taMed([v.id]) } }
                    }
                    // Tor 11.12.2026: «Ta med på fakturaen igjen» hørtes ut som noe annet enn å lage en ny faktura.
                    // Knappen sier nå hva som skjer, og lager fakturaen med en gang (én per kunde).
                    ForEach(venterGrupper) { g in
                        ListeKnapp(tittel: "Lag ny faktura til \(Fakturautkastene.kortNavn(g.navn))",
                                   symbol: "doc.badge.plus", fylt: false) { utkastFor = g }
                    }
                } header: {
                    Text("Venter til neste faktura")
                }
            }
            // Tor 11.12.2026: «Dette ligger jo på 1 fakturautkast, kan det da vises som 1 linje?»
            // Én rad per utkast; trykk åpner Send faktura (samme side som på kurssiden), der linjene og kvitteringene står.
            let iUtkast = m.annet.filter { $0.utkastId != nil }
            if !iUtkast.isEmpty {
                Section("Ligger i fakturautkast i Fiken") {
                    ForEach(Dictionary(grouping: iUtkast, by: { $0.utkastId ?? 0 }).sorted { $0.key < $1.key }, id: \.key) { id, linjer in
                        let u = m.utkast[id]
                        Button {
                            if let u, let kunde = linjer.first?.kundeId {
                                sendFaktura = SendFakturaKilde(hva: .utkast(u, kundeId: kunde, linjer: linjer))
                            }
                        } label: {
                            HStack(alignment: .top, spacing: 12) {
                                Ikonboks(symbol: "doc.badge.clock.fill", farge: .blue)
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(alignment: .firstTextBaseline) {
                                        Text(u.map { $0.tekst.isEmpty ? "Fakturautkast" : $0.tekst } ?? "Fakturautkast").font(.headline)
                                        Spacer(minLength: 8)
                                        Text(kr(u?.sum ?? linjer.reduce(0) { $0 + $1.netto })).font(.headline).monospacedDigit().fixedSize()
                                    }
                                    Text("\(Fakturautkastene.kortNavn(linjer.first?.kundeNavn ?? u?.til ?? "")) · \(linjer.count) \(linjer.count == 1 ? "linje" : "linjer")")
                                        .font(.subheadline).foregroundStyle(.secondary)
                                }
                                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            // Forklaringen om sveip er borte: hver linje har nå en synlig knapp (gjennomgang 21.12.2026)
        }
        .navigationTitle("Annen viderefakturering")
        .tittelInline()
        // Prøv igjen henter lista på nytt – tar ikke ut en gang til
        .feilBanner($feil, sted: "annen viderefakturering") { Task { await m.last(web: web, disk: GoogleDisk.delt, data: store.data) } }
        .disabled(jobber)
        .confirmationDialog("", isPresented: Binding(get: { fjern != nil }, set: { if !$0 { fjern = nil } }), titleVisibility: .hidden) {
            if let v = fjern {
                Button("Fjern kjøpet fra denne fakturaen") { utsett(v) }
                Button("Fjern kjøpet fra all viderefakturering", role: .destructive) { taUt(v) }
            }
            Button("Avbryt", role: .cancel) {}
        }
        .onChange(of: m.annet) { _, ny in
            // Linjer som er fakturert eller borte fra viderefaktureringen, venter ikke lenger
            let finnes = Set(ny.filter { $0.utkastId == nil }.map(\.id))
            let rensket = venterIder.intersection(finnes)
            // Bare kopien på enheten: lista her kan være eldre enn det den andre enheten nettopp satte på vent
            if !ny.isEmpty, rensket != venterIder { venterLagret = rensket.sorted().map(String.init).joined(separator: ",") }
        }
        .sheet(item: $utkastFor) { g in
            KursUtkastView(kurs: nil, kundeId: g.id, kundeNavn: g.navn, linjer: g.linjer) {
                Task { await m.last(web: web, disk: GoogleDisk.delt, data: store.data) }
            }
            .environmentObject(m).environmentObject(web).environmentObject(store).arkStorrelse()
        }
        .sheet(item: $sendFaktura) { k in
            SendFakturaView(kilde: k) { Task { await m.last(web: web, disk: GoogleDisk.delt, data: store.data) } }
                .environmentObject(store).environmentObject(web).arkStorrelse()
        }
    }

    /// Tre prikker på raden, som Salg (Tor 12.12.2026: aldri «Mer»)
    private var flereValgEtikett: some View {
        Image(systemName: "ellipsis")
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
    }

    /// «Fjern kjøpet fra denne fakturaen»: linja venter til neste faktura (fortsatt viderefakturering i Fiken)
    private func utsett(_ v: Viderefakturering) {
        withAnimation { settVenter(venterIder.union([v.id])) }
        store.vis(.init(tekst: "Venter til neste faktura") { withAnimation { settVenter(venterIder.subtracting([v.id])) } })
    }

    private func taMed(_ ider: Set<Int>) {
        withAnimation { settVenter(venterIder.subtracting(ider)) }
    }

    /// «Fjern kjøpet fra all viderefakturering»: tas ut i Fiken, med Angre i boblen nederst
    private func taUt(_ v: Viderefakturering) {
        if venterIder.contains(v.id) { settVenter(venterIder.subtracting([v.id])) }
        Task {
            jobber = true
            defer { jobber = false }
            do {
                try await m.taUt(v, web: web)
                store.vis(.init(tekst: "Ikke viderefakturert: \(kr(v.netto))") {
                    do {
                        try await m.leggInnIgjen(v, web: web)
                        await m.last(web: web, disk: GoogleDisk.delt, data: store.data)
                    } catch { feil = norskFeil(error) }
                })
                await m.last(web: web, disk: GoogleDisk.delt, data: store.data)
            } catch { feil = norskFeil(error) }
        }
    }
}

/// Bekreft på kjøpssiden (Tor 14.12.2026, siste skisse): hvilket kurs, hvor i fakturaen, og om den alt er bekreftet
struct KjopBekreft {
    let kursTekst: String
    let nr: Int
    let antall: Int
    let bekreftet: Bool
    let gjor: () -> Void
}

/// Kjøpssidene i én faktura etter hverandre (Tor 14.12.2026, siste skisse): Bekreft i søylen bekrefter kostnaden til kurset
/// og går rett til neste som ikke er bekreftet, så ingen blir glemt. Når alle er bekreftet, går den tilbake til kurset.
/// Hver side er den vanlige kjøpssiden (KjopSide) – ingen ny side.
struct KjopFlyt<Side: View>: View {
    let linjer: [Viderefakturering]
    let kurs: Kurs
    let side: (Viderefakturering, KjopBekreft) -> Side
    @State private var valgt: Int
    @State private var bekreftelser = 0
    // Den delte modellen direkte: en NavigationLink-side arver ikke KursModell fra kurssiden,
    // og @EnvironmentObject uten den krasjet appen ved trykk på kortene (Tor 14.12.2026)
    @ObservedObject private var m = KursModell.delt
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var lukk

    init(linjer: [Viderefakturering], kurs: Kurs, start: Int, @ViewBuilder side: @escaping (Viderefakturering, KjopBekreft) -> Side) {
        self.linjer = linjer
        self.kurs = kurs
        self.side = side
        _valgt = State(initialValue: start)
    }

    private func erBekreftet(_ v: Viderefakturering) -> Bool { m.bekreftetKurs(v.handel, v.netto) == kurs.id }

    var body: some View {
        let i = linjer.firstIndex { $0.id == valgt } ?? 0
        if linjer.indices.contains(i) {
            let v = linjer[i]
            side(v, KjopBekreft(kursTekst: "\(kurs.tittel) \(Kurs.dagerTekst(kurs.start, kurs.sisteDag))", nr: i + 1, antall: linjer.count,
                                bekreftet: erBekreftet(v), gjor: { bekreft(v, nr: i) }))
                .id(v.id)
                .transition(Animation.reduserBevegelse ? .opacity : .push(from: .trailing))
                .sensoryFeedback(.success, trigger: bekreftelser)
        }
    }

    private func bekreft(_ v: Viderefakturering, nr i: Int) {
        let angre = erBekreftet(v)
        let kat = m.bekreftetKategori(v.handel, v.netto) ?? Kurs.kategori(tekst: v.beskrivelse, leverandor: "")
        let modell = m, k = kurs
        Task {
            do {
                try await modell.bekreft(kjop: v.handel, belop: v.netto, kurs: k, kategori: kat == .annet ? nil : kat, angre: angre)
                bekreftelser += 1
                guard !angre else { return }
                store.vis(.init(tekst: "\(kat == .annet ? "Kostnaden" : kat.rawValue) \(KursForslagFinner.kort(dag(v.dato) ?? Date())) bekreftet") {
                    try? await modell.bekreft(kjop: v.handel, belop: v.netto, kurs: k, kategori: nil, angre: true)
                })
                // Neste som ikke er bekreftet, etter denne og så fra starten
                let rekke = Array(linjer[(i + 1)...]) + Array(linjer[..<i])
                if let neste = rekke.first(where: { !erBekreftet($0) }) {
                    withAnimation(.fjaerRaskt) { valgt = neste.id }
                } else {
                    lukk()
                }
            } catch {
                store.feil = "Bekreftelsen ble ikke lagret: \(norskFeil(error))"
            }
        }
    }
}

/// Kjøpet bak en viderefaktureringslinje: hva det er, konto, betaling og bilaget (Tor 9.12.2026, skissen)
/// DEN ene kjøpssiden (Tor 13.12.2026, skisse godkjent: «Ja lag felles side»). Åpnes fra kurssiden, viderefaktureringen,
/// Oppfølging og Superføring. Beløp og bilag øverst, så konto/leverandør/gjelder, så bare de delene som passer:
/// «Betaling» når kjøpet ikke er betalt (`ubetalt`), «Viderefakturering» når kjøpet er på et kurs eller skal faktureres videre.
/// Lag aldri en ny side for et kjøp – utvid denne.
struct KjopSide: View {
    let v: Viderefakturering
    /// Fra kurssiden (Tor 12.12.2026): kurstypen og handlingene for å ta kjøpet ut av kurset eller viderefaktureringen
    var kursType: String? = nil
    var ikkeKurset: (() -> Void)? = nil
    var ikkeViderefakturer: (() async -> Void)? = nil
    /// Tor 13.12.2026: «Jeg ønsker en OK/Godkjenn knapp direkte herfra hvis det ser rett ut» – ✓ i søylen gjør det
    /// samme som «Viderefakturer» på kurskortet: det samme kundevalget (VelgKundeView), så lukkes siden. Bare for kjøp som ikke er lagt til.
    var godkjenn: ((Kontakt) -> Void)? = nil
    var godkjennForslag: Kontakt? = nil
    @State private var velgKunde = false
    @State private var valgtKunde = false
    /// Registrert, ikke betalt (fra Oppfølging/Superføring): forfall, KID og «Legg til utbetaling i Fiken»
    var ubetalt: ABetale? = nil
    /// Banklinja som kanskje er betalingen, og hvorfor appen tror det
    var kanskjeBetalt: (linje: Banklinje, hvorfor: String)? = nil
    /// Fra fakturalista på kurssiden (Tor 14.12.2026): Bekreft i søylen og «Listekurs 14.–15. okt · 6 av 8» øverst
    var bekreft: KjopBekreft? = nil
    @State private var betalSide: KjopBetaling?
    @State private var henterRegning = false
    @EnvironmentObject var web: FikenWeb
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var lukk
    @State private var handel: J?
    /// Grunnlaget for at kostnaden hører til kunden (regnskap_kjop_hvorfor)
    @State private var hvorfor: J?
    @State private var visDetaljer = false
    @State private var feil: String?
    @State private var jobber = false
    /// Kontoen Tor velger når han trykker på Konto (flyttes med internt bilag, Tor 12.12.2026)
    @State private var nyKonto: Konto?
    @State private var flyttet: KontoFlytting.Flytt?
    /// En flytting venter på at Angre-boblen går ut – bare én om gangen (feiljakt 12.12, K3: to raske valg ga to føringer)
    @State private var flytterNa = false
    /// Dagene kjøpet gjelder, lest fra bilaget eller e-posten (regnskap_kurs_gjelder) – tittelen øverst (Tor 13.12.2026:
    /// hotellet fra listekurset skal vise oppholdet, ikke datoen fakturaen ble ført)
    @State private var gjelderFra: Date?
    @State private var gjelderTil: Date?
    /// Tittelen: dagene kjøpet gjelder når de er kjent, ellers kjøpsdatoen
    private var gjelder: String? {
        guard let f = gjelderFra else { return nil }
        let t = gjelderTil ?? f
        return "\(Kurs.dagerTekst(f, t)) \(Calendar.current.component(.year, from: t))"
    }
    /// Tor 13.12.2026: «Du må gi meg mulighet til å endre … eller et eget datofelt» – trykk på datoen for å rette den.
    /// Lagres med en gang (regnskap_kurs_gjelder_sett) og vinner over det appen leste fra bilaget.
    private func gjelderBinding(_ til: Bool) -> Binding<Date> {
        Binding(get: { (til ? (gjelderTil ?? gjelderFra) : gjelderFra) ?? dag(v.dato) ?? Date() },
                set: { ny in
                    if til { gjelderTil = ny; if gjelderFra == nil { gjelderFra = dag(v.dato) ?? ny } }
                    else { gjelderFra = ny; if let t = gjelderTil, t < ny { gjelderTil = ny } }
                    let fra = gjelderFra ?? ny, tilDag = max(gjelderTil ?? fra, fra)
                    Task {
                        do { _ = try await API.rpc("regnskap_kurs_gjelder_sett", ["p_kjop": v.handel, "p_fra": isoTekst(fra), "p_til": isoTekst(tilDag)]) }
                        catch { feil = "Datoen ble ikke lagret: \(norskFeil(error))" }
                    }
                })
    }

    private struct Bilag: Identifiable, Equatable { let id: String; let navn: String }

    /// Kategorien, kurset og plassen i fakturaen i én liten grå linje øverst (Tor 14.12.2026, siste skisse)
    private var toppLinje: String? {
        let kat = Kurs.kategori(tekst: v.beskrivelse, leverandor: "")
        if hvorforVist != nil {
            let deler = [bekreft?.kursTekst, tilForbundet ? nil : kundeKort, bekreft.map { "\($0.nr) av \($0.antall)" }].compactMap { $0 }
            return deler.joined(separator: " · ")
        }
        let deler = [kat == .annet ? nil : kat.rawValue, bekreft?.kursTekst, bekreft.map { "\($0.nr) av \($0.antall)" }].compactMap { $0 }
        return deler.isEmpty ? nil : deler.joined(separator: " · ")
    }
    /// Navnet appen finner: leverandøren, ellers stedet fra teksten i Fiken eller bilaget, ellers teksten i Fiken
    private var autoNavn: String {
        // Kostnaden gjelder én påmeldt: «Hotell <navnet på den påmeldte>» (Tor 14.12.2026, skisse)
        if hvorforVist != nil, let n = hvorfor?["navn"].s {
            let kat = Kurs.kategori(tekst: v.beskrivelse, leverandor: leverandor)
            return kat == .annet ? n : "\(kat.rawValue) \(n)"
        }
        if !leverandor.isEmpty, leverandor != "Kontantkjøp", leverandor != "Ukjent" { return leverandor }
        if let s = sted { return s }
        return v.beskrivelse.isEmpty ? "Kjøp" : v.beskrivelse
    }
    private var sted: String? { Kurskostnad.stedFra(v.beskrivelse) ?? bilag.lazy.compactMap { Kurskostnad.stedFra($0.navn) }.first }
    /// Leverandøren slik den vises: «Kontantkjøp» byttes med stedet når det er kjent
    private var leverandorVist: String {
        if leverandor == "Kontantkjøp", let s = sted { return s }
        return leverandor
    }

    /// Henter datoene kjøpet gjelder, «hvorfor» og selve kjøpet. Egen funksjon så body holder seg kort nok for kompilatoren.
    private func hentAlt() async {
        flyttet = KontoFlytting.les(v.handel)
        // De tre hentingene går samtidig (ytelse 2026-12-22-yt-regnskap-20): før ventet kjøpet fra Fiken på to databasekall,
        // for hvert kjøp i «Bekreft og neste». Svarene legges inn i samme rekkefølge som før.
        let kjop = v.handel
        let netto = abs(v.netto)
        let medHvorfor = bekreft != nil
        func hentHandel() async -> Result<J, Error> {
            do { return .success(try await web.get("handel/\(kjop)")) } catch { return .failure(error) }
        }
        func hentHvorfor() async -> Data? {
            guard medHvorfor else { return nil }
            return try? await API.rpc("regnskap_kjop_hvorfor", ["p_kjop": kjop, "p_belop": netto])
        }
        func hentGjelder() async -> Data? { try? await API.rpc("regnskap_kurs_gjelder_for", ["p_kjop": [kjop]]) }
        // Kan være flyttet på den andre enheten (feiljakt 2026-12-22-ko-regnskap-56)
        func hentFlyttet() async { _ = await ValgLager.delt.hent(maksAlder: 60) }
        async let flyttetHentet: Void = hentFlyttet()
        async let handelSvar: Result<J, Error> = hentHandel()
        async let hvorforSvar: Data? = hentHvorfor()
        async let gjelderSvar: Data? = hentGjelder()
        let gjelderData = await gjelderSvar
        if let d = gjelderData,
           let x = J(try? JSONSerialization.jsonObject(with: d)).a.first(where: { $0["kjop"].i == kjop }),
           let fra = dag(x["fra"].s) {
            gjelderFra = fra
            gjelderTil = dag(x["til"].s) ?? fra
        }
        let hvorforData = await hvorforSvar
        if let d = hvorforData {
            hvorfor = J(try? JSONSerialization.jsonObject(with: d))
        }
        let svar = await handelSvar
        if case .success(let h) = svar { handel = h }
        if case .failure(let e) = svar, !erAvbrutt(e) { feil = norskFeil(e) }
        await flyttetHentet
        if !flytterNa { flyttet = KontoFlytting.les(v.handel) }
    }

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    if let toppLinje {
                        Text(toppLinje).font(.footnote).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    BilagNavnKnapp(nokkel: "kjop:\(v.handel)", tittel: autoNavn)
                    // Beløpet og datoene på én linje når det er plass (Tor 14.12.2026, siste skisse)
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            belopTekst
                            Spacer(minLength: 8)
                            if hvorforVist == nil { betalingTekst }
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            belopTekst
                            if hvorforVist == nil { betalingTekst }
                        }
                    }
                }
                .padding(.vertical, 4)
            }
            if let h = hvorforVist {
                hvorforSeksjon(h)
                // Detaljene i én grå linje (Tor 14.12.2026: «mye mer effektivt og mindre i fokus»)
                Section {
                    DisclosureGroup(isExpanded: $visDetaljer) {
                        detaljRader
                    } label: {
                        Text(detaljSammendrag).font(.footnote).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            } else {
                bilagSeksjon
                Section {
                    detaljRader
                }
            }
            if let u = ubetalt {
                Section {
                    if let t = kanskjeBetalt {
                        NavigationLink(value: t.linje) {
                            Label("Kanskje betalt: banklinje \(kr(abs(t.linje.kroner))) \(kortDato(t.linje.dato))", systemImage: "checkmark.circle")
                                .foregroundStyle(.green)
                        }
                    }
                    Button { Task { await betal(u) } } label: {
                        Label("Legg til utbetaling i Fiken", systemImage: "creditcard")
                    }
                    .disabled(henterRegning)
                } header: {
                    Text("Betaling")
                } footer: {
                    Text(kanskjeBetalt.map { "\($0.hvorfor). Banklinja er ikke ført, derfor står kjøpet som ubetalt. Trykk på den for å koble den i Superføring." }
                         ?? "Fikens side for kjøpet åpnes her i appen: trykk «Betal», så godkjenner du med SMS-koden.")
                }
            }
            Section {
                if let ikkeKurset, let t = kursType {
                    Button { ikkeKurset(); lukk() } label: {
                        Label("Hører ikke til \(t)et", systemImage: "arrow.uturn.backward")
                    }
                }
                if let ikkeViderefakturer {
                    Button {
                        Task {
                            jobber = true
                            await ikkeViderefakturer()
                            jobber = false
                            lukk()
                        }
                    } label: {
                        Label("Foreningen dekker \(kr(v.netto)) selv", systemImage: "building.columns")
                    }
                }
                if let url = URL(string: "https://fiken.no/foretak/\(FikenWeb.foretak)/handel/kjop/\(v.handel)") {
                    Link(destination: url) { Label("Åpne i Fiken", systemImage: "arrow.up.forward.app") }
                }
            } header: {
                if ikkeKurset != nil || ikkeViderefakturer != nil { Text("Hører ikke hit?") }
            }
        }
        .navigationTitle("")
        .tittelInline()
        // Feilen som banner øverst (gjennomgang 21.12.2026). Prøv igjen henter kjøpet på nytt – fører ikke noe igjen.
        .feilBanner($feil, sted: "kjøp") {
            Task { do { handel = try await web.get("handel/\(v.handel)") } catch { feil = norskFeil(error) } }
        }
        .toolbar {
            if let godkjenn {
                ToolbarItem(placement: .confirmationAction) {
                    Button { velgKunde = true } label: {
                        Label("Viderefakturer", systemImage: "checkmark")
                    }
                    .disabled(jobber)
                    .keyboardShortcut(.return, modifiers: .command)
                }
            } else if let bekreft {
                // Tor 14.12.2026 (siste skisse): grønn Bekreft øverst i søylen – kostnaden hører til kurset, så neste
                ToolbarItem(placement: .confirmationAction) {
                    Button { bekreft.gjor() } label: {
                        Label(bekreft.bekreftet ? "Bekreftet" : "Bekreft", systemImage: bekreft.bekreftet ? "checkmark.circle.fill" : "checkmark")
                    }
                    .tint(.green)
                    .disabled(jobber)
                    .keyboardShortcut(.return, modifiers: .command)
                    .accessibilityHint(bekreft.bekreftet ? "Tar bekreftelsen bort" : "Bekrefter kostnaden til kurset og går til neste")
                }
            }
        }
        .sheet(isPresented: $velgKunde, onDismiss: { if valgtKunde { lukk() } }) {
            VelgKundeView(tittel: "Viderefakturer \(kr(v.netto))", forslag: godkjennForslag) { kunde in
                valgtKunde = true
                godkjenn?(kunde)
            }
            .environmentObject(store).arkStorrelse()
        }
        .sheet(item: $betalSide, onDismiss: { Task { await store.last() } }) { b in
            NavigationStack {
                FikenBetalingsside(kjopId: b.id, regningId: b.regning, app: "regnskap") {}
            }
        }
        .overlay { if (handel == nil && feil == nil) || jobber { ProgressView() } }
        .disabled(jobber)
        .task { await hentAlt() }
        .onChange(of: nyKonto) { _, ny in
            guard let ny, let gammel = linjer.first?.2 else { return }
            let naa = flyttet?.kode ?? gammel
            nyKonto = nil
            guard ny.kode != naa, !flytterNa else { return }
            flyttKonto(fra: naa, til: ny)
        }
    }

    /// Flytter kjøpet til en annen konto med et internt bilag (fri postering) på kjøpsdatoen.
    /// Venter til Angre-boblen er borte før noe føres, så Angre ikke trenger et motbilag.
    private func flyttKonto(fra: String, til ny: Konto) {
        let forrige = flyttet
        let dato = v.dato, belop = v.netto, handelId = v.handel
        let tekst = "Kjøp \(datoTekst(dato)) \(v.beskrivelse): flyttet fra \(fra) til \(ny.kode)"
        withAnimation { flyttet = .init(kode: ny.kode, navn: ny.navn, dato: dato) }
        flytterNa = true
        // Føringen henger på boblen (som slettingen i Innboks): den kjøres når boblen går ut eller erstattes, aldri etter
        // Angre – og med en gang appen går i bakgrunnen (RegnskapApp), så flyttingen ikke forsvinner om appen lukkes
        // i angrefristen (gjennomgang 21.12.2026, gk-regnskap-1-12). Før ventet en egen oppgave 6,5 s.
        store.vis(.init(tekst: "Flyttes til \(ny.kode) \(ny.navn ?? "")", handling: {
            await MainActor.run { withAnimation { flyttet = forrige }; flytterNa = false }
        }, utfor: {
            var feilen: Error?
            // kjop_id: serveren reserverer flyttingen før den fører, og sier nei når den andre enheten alt har flyttet kjøpet
            do { _ = try await API.handling("omfor", ["debet": ny.kode, "kredit": fra, "dato": dato, "belop": belop, "tekst": tekst,
                                                      "kjop_id": handelId, "navn": ny.navn ?? ""]) }
            catch { feilen = error }
            if (feilen as? API.Feil)?.kode == 409 { _ = await ValgLager.delt.hent() }   // vis kontoen den faktisk står på
            await MainActor.run {
                flytterNa = false
                guard let error = feilen else {
                    KontoFlytting.lagre(handelId, .init(kode: ny.kode, navn: ny.navn, dato: dato))
                    ValgLager.delt.nyttFraEnheten()
                    return
                }
                if FikenWeb.uklart(error) {
                    // Kan være ført: husk flyttingen, så et nytt valg ikke fører den to ganger
                    KontoFlytting.lagre(handelId, .init(kode: ny.kode, navn: ny.navn, dato: dato))
                    feil = "Uvisst om flyttingen til \(ny.kode) ble ført i Fiken. Sjekk i Fiken før du flytter igjen."
                } else {
                    let naa = (error as? API.Feil)?.kode == 409 ? KontoFlytting.les(handelId) : nil
                    withAnimation { flyttet = naa ?? forrige }
                    feil = naa == nil ? "Fiken førte ikke flyttingen til \(ny.kode): \(norskFeil(error))"
                                      : "Flyttingen til \(ny.kode) ble ikke ført: \(norskFeil(error))"
                }
            }
        }))
    }

    @ObservedObject private var bilagLager = BilagInfoLager.delt
    @State private var endrerBilag: Bilag?
    @State private var nyttBilagNavn = ""
    private func bilagNokkel(_ b: Bilag) -> String { "kjopbilag:\(v.handel):\(b.navn)" }
    /// Logisk navn (Tor 11.12.2026: aldri filnavn): det Tor har gitt, ellers «Kvittering <sted> <dag>», ellers det lesbare navnet
    private func bilagNavn(_ b: Bilag) -> String {
        if let n = bilagLager.navn[bilagNokkel(b)], !n.isEmpty { return n }
        let hvem = Kurskostnad.stedFra(b.navn) ?? (leverandorVist == "Kontantkjøp" || leverandorVist == "Ukjent" ? nil : leverandorVist)
        if let hvem, let d = dag(v.dato) {
            let c = Calendar.current
            return "\(leverandor == "Kontantkjøp" ? "Kvittering" : "Faktura") \(hvem) \(c.component(.day, from: d)).\(c.component(.month, from: d))"
        }
        return VedleggNavn.lesbart(b.navn, pent: nil, leverandor: leverandor, dato: v.dato)
    }
    private func lagreBilagNavn(_ b: Bilag, _ n: String) {
        let k = bilagNokkel(b)
        Task {
            do { try await bilagLager.settNavn(k, n) }
            catch { feil = "Fikk ikke lagret navnet: \(norskFeil(error))" }
        }
    }

    @ViewBuilder private var bilagSeksjon: some View {
            if !bilag.isEmpty {
                Section {
                    ForEach(bilag) { b in
                        // Trykk på raden åpner bilaget; blyanten endrer navnet (Tor 14.12.2026, siste skisse)
                        HStack(spacing: 10) {
                            NavigationLink { FikenBilagVisning(sti: b.id, navn: bilagNavn(b)) } label: {
                                Label(bilagNavn(b), systemImage: "doc.text.magnifyingglass")
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Button { nyttBilagNavn = bilagNavn(b); endrerBilag = b } label: {
                                Image(systemName: "pencil").font(.footnote).foregroundStyle(.tint)
                            }
                            .buttonStyle(.borderless)
                            .accessibilityLabel("Endre navnet på bilaget")
                        }
                    }
                }
                .modifier(EndreBilagsnavn(vis: Binding(get: { endrerBilag != nil }, set: { if !$0 { endrerBilag = nil } }),
                                          navn: $nyttBilagNavn,
                                          tilbake: endrerBilag.flatMap { bilagLager.navn[bilagNokkel($0)] != nil ? "Bruk navnet appen fant" : nil },
                                          lagre: { n in if let b = endrerBilag { lagreBilagNavn(b, n) } }))
            } else if handel != nil {
                Section { Label("Kjøpet har ikke noe bilag i Fiken", systemImage: "doc.badge.ellipsis").foregroundStyle(.orange) }
            }
    }

    /// Regningsraden (regnskap_regninger) hentes eller lages først, så siden kan merke den «sendt til banken»
    /// og Gjøreliste slutter å minne om forfallet. Feiler det, åpnes Fiken likevel.
    private func betal(_ k: ABetale) async {
        henterRegning = true
        defer { henterRegning = false }
        var r: String?
        if let d = try? await API.rpc("regnskap_regning_for_kjop", [
            "p_kjop": k.purchase_id, "p_leverandor": k.leverandor ?? NSNull(),
            "p_belop": k.belop ?? NSNull(), "p_forfall": k.forfall ?? NSNull()]) {
            r = try? JSONDecoder().decode(String.self, from: d)
        }
        betalSide = KjopBetaling(id: k.purchase_id, regning: r)
    }

    /// Gjelder, konto, leverandør, tekst i Fiken, faktureres og KID
    @ViewBuilder private var detaljRader: some View {
        LabeledContent("Gjelder") {
            HStack(spacing: 4) {
                DatePicker("Fra", selection: gjelderBinding(false), displayedComponents: .date).labelsHidden()
                // Til-datoen bare når kjøpet gjelder flere dager (hotellet), så raden er kort ellers
                if Kurs.kategori(tekst: v.beskrivelse, leverandor: "") == .hotell
                    || (gjelderFra.flatMap { f in gjelderTil.map { !Calendar.current.isDate(f, inSameDayAs: $0) } } ?? false) {
                    Text("–").foregroundStyle(.secondary)
                    DatePicker("Til", selection: gjelderBinding(true), displayedComponents: .date).labelsHidden()
                }
            }
        }
        if linjer.count == 1, let gammel = linjer.first?.2 {
            // Tor 12.12.2026: trykk på kontoen for å bytte den – føres som internt bilag i Fiken
            NavigationLink {
                KontoVelger(kontoer: store.kostnadskontoer.isEmpty ? store.data.kontoer : store.kostnadskontoer, valgt: $nyKonto)
            } label: {
                KontoRadKompakt(konto: Konto(kode: flyttet?.kode ?? gammel, navn: flyttet?.navn ?? linjer.first?.3))
            }
            .disabled(flytterNa)
            if let f = flyttet {
                Label("Flyttet fra \(gammel) med internt bilag \(datoTekst(f.dato))", systemImage: "arrow.left.arrow.right")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        } else {
            // Tor 14.12.2026: kjøp med flere linjer viste «Konto» tre ganger uten forklaring.
            // Samme konto på alle: én Konto-rad. Så linjene med tekst og beløp, så det synes hva de er.
            let kontoer = Array(Set(linjer.map(\.1)))
            if kontoer.count == 1 { LabeledContent("Konto", value: kontoer[0]) }
            ForEach(Array(linjeInfo.enumerated()), id: \.offset) { i, l in
                LabeledContent {
                    if let b = l.belop { Text(kr(abs(b))).monospacedDigit() }
                } label: {
                    Text(l.tekst.isEmpty ? "Linje \(i + 1) av \(linjeInfo.count)" : l.tekst)
                        .fixedSize(horizontal: false, vertical: true)
                    if kontoer.count > 1 { Text(l.konto) }
                }
            }
        }
        if !leverandorVist.isEmpty { LabeledContent("Leverandør", value: leverandorVist) }
        // Fiken lar ikke appen endre teksten på et kjøp – den vises, navnet øverst er det som endres
        if !v.beskrivelse.isEmpty, v.beskrivelse != autoNavn {
            LabeledContent("Tekst i Fiken") {
                Text(v.beskrivelse).multilineTextAlignment(.trailing).fixedSize(horizontal: false, vertical: true)
            }
        }
        if !v.kundeNavn.isEmpty { LabeledContent("Faktureres", value: v.kundeNavn) }
        if let kid = ubetalt?.kid, !kid.isEmpty {
            LabeledContent("KID", value: kid)
                .contextMenu { Button("Kopier KID", systemImage: "doc.on.doc") { UIPasteboard.general.string = kid } }
        }
    }

    // MARK: Hvorfor kunden (Tor 14.12.2026, skisse «Hvorfor Drammen» godkjent)
    /// Grunnlaget fra regnskap_kjop_hvorfor: linja i kjøpet og den påmeldte som står i den. Vises bare fra fakturalista.
    private var hvorforVist: J? {
        guard bekreft != nil, let h = hvorfor, h["navn"].s != nil else { return nil }
        return h
    }
    private var kundeKort: String {
        if let f = hvorfor?["forening"].s, v.kundeNavn.localizedCaseInsensitiveContains(f) { return f }
        return v.kundeNavn
    }
    private var tilForbundet: Bool {
        v.kundeNavn.localizedCaseInsensitiveContains("forbund")
    }
    private var detaljSammendrag: String {
        let konto = linjer.first?.2
        let n = hvorfor?["linjer"].i ?? linjer.count
        return [konto, betalt, n > 1 ? "\(n) linjer i kjøpet" : nil].compactMap { $0 }.joined(separator: " · ")
    }
    @ViewBuilder private func hvorforSeksjon(_ h: J) -> some View {
        let forening = h["forening"].s ?? ""
        Section {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "checkmark.circle").foregroundStyle(.green)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Påmeldt fra \(forening)")
                    Text(pameldtTekst(h)).font(.footnote).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if let id = h["ark_id"].s, let url = URL(string: "https:/" + "/docs.google.com/spreadsheets/d/\(id)") {
                        Link(destination: url) { Label("Åpne arket", systemImage: "tablecells") }
                            .font(.footnote).buttonStyle(.borderless)
                    }
                }
            }
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "checkmark.circle").foregroundStyle(.green)
                VStack(alignment: .leading, spacing: 3) {
                    Text((h["linjer"].i ?? 1) > 1 ? "Egen linje på fakturaen" : "Fakturaen")
                    Text(fakturaTekst(h)).font(.footnote).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if let b = bilag.first {
                        NavigationLink { FikenBilagVisning(sti: b.id, navn: bilagNavn(b)) } label: {
                            Label("Åpne fakturaen", systemImage: "doc.text.magnifyingglass")
                        }
                        .font(.footnote)
                    }
                }
            }
            Label(tilForbundet ? "Forbundet dekker alle kurskostnadene." : "Deltakere fra andre foreninger: deres forening betaler hotellet.",
                  systemImage: "info.circle")
                .font(.footnote).foregroundStyle(.secondary)
        } header: {
            Text("Hvorfor \(tilForbundet ? "forbundet" : kundeKort)")
        }
    }
    private func pameldtTekst(_ h: J) -> String {
        var deler = ["Påmeldingsarket"]
        if let d = dag(h["pameldt"].s) { deler[0] += ", \(KursForslagFinner.kort(d))" }
        var hva = ["forening \(h["forening"].s ?? "")"]
        if let o = h["overnatting"].s, !o.isEmpty { hva.append(o.prefix(1).lowercased() + o.dropFirst()) }
        return deler[0] + ": " + hva.joined(separator: ", ")
    }
    private func fakturaTekst(_ h: J) -> String {
        let lev = h["leverandor"].s ?? leverandor
        let dato = dag(h["dato"].s) != nil ? tallDato(h["dato"].s ?? "", utenAar: true) : ""
        let linje = h["linje"].s.map { "«\($0)» " } ?? ""
        return "\(lev) \(dato): \(linje)\(kr(v.netto))" + (gjelder.map { ", \($0)" } ?? "")
    }

    private var belopTekst: some View {
        Text(kr(v.netto)).font(.largeTitle.weight(.semibold)).monospacedDigit().fixedSize()
    }
    @ViewBuilder private var betalingTekst: some View {
        if let u = ubetalt {
            Text(["Ikke betalt", forfallTekst(u.dager_til_forfall, u.forfall)].joined(separator: " · "))
                .font(.subheadline).foregroundStyle(.orange)
        } else {
            Text(betalt).font(.subheadline).foregroundStyle(.secondary)
        }
    }
    /// «kjøpt og betalt 15 okt», «kjøpt 21 okt · betalt 27 okt», «kjøpt 15 okt · ikke betalt»
    private var betalt: String {
        let kd = dag(v.dato).map { KursForslagFinner.kort($0) } ?? datoTekst(v.dato)
        guard let h = handel else { return "kjøpt \(kd)" }
        guard let b = h["betalinger"].a.first else { return "kjøpt \(kd) · ikke betalt" }
        let dato = b["dato"].s ?? ""
        if dato == v.dato { return "kjøpt og betalt \(kd)" }
        return "kjøpt \(kd) · betalt \(dag(dato).map { KursForslagFinner.kort($0) } ?? datoTekst(dato))"
    }
    private var linjer: [(String, String, String?, String?)] {
        (handel?["linjer"].a ?? []).enumerated().map { i, l in
            ("\(i)", [l["konto"]["kontonummer"].s, l["konto"]["navn"].s].compactMap { $0 }.joined(separator: " "),
             l["konto"]["kontonummer"].s, l["konto"]["navn"].s)
        }
    }
    /// Linjene i kjøpet med tekst, beløp og konto (for kjøp med flere linjer)
    private var linjeInfo: [(tekst: String, belop: Double?, konto: String)] {
        (handel?["linjer"].a ?? []).map { l in
            (l["beskrivelse"].s ?? "",
             ["brutto", "bruttoBelop", "belop", "netto"].lazy.compactMap { l[$0].d }.first,
             [l["konto"]["kontonummer"].s, l["konto"]["navn"].s].compactMap { $0 }.joined(separator: " "))
        }
    }
    private var leverandor: String {
        guard let h = handel else { return "" }
        if let n = h["kontakt"]["navn"].s ?? h["kontakt"].s, !n.isEmpty { return n }
        return h["kontant"].v as? Bool == true ? "Kontantkjøp" : "Ukjent"
    }
    private var bilag: [Bilag] {
        (handel?["bilag"].a ?? []).compactMap { b in
            guard let url = b["url"].s else { return nil }
            return Bilag(id: url, navn: b["name"].s ?? "Bilag")
        }
    }
}

struct KjopBetaling: Identifiable { let id: Int; var regning: String? }

// MARK: - Fakturautkastet

/// Arket der utkastet settes opp: hvilke linjer, tekst øverst på fakturaen og tekst på hver linje.
/// «Lag faktura» lager utkastet i Fiken uten å spørre (det kan slettes) og går rett til Send faktura, der den ene
/// bekreftelsen står – før selve sendingen (Tor 12.12.2026).
struct KursUtkastView: View {
    let kurs: Kurs?
    let kundeId: Int
    let kundeNavn: String
    let linjer: [Viderefakturering]
    var ferdig: () -> Void = {}
    /// Fakturaen er sendt (sendes videre fra SendFakturaView)
    var sendtTil: () -> Void = {}

    @EnvironmentObject var m: KursModell
    @EnvironmentObject var web: FikenWeb
    @Environment(\.dismiss) var lukk

    @State private var valgt: Set<Int> = []
    @State private var tekster: [Int: String] = [:]
    @State private var fakturatekst = ""
    @State private var laget: String?
    @State private var jobber = false
    @State private var feil: String?
    /// Tor 7.12.2026: «skulle jeg ikke også her nå kunne sende med en gang?» – etter utkastet går arket rett videre til Send
    @State private var sendKilde: SendFakturaKilde?

    private var sum: Double { linjer.filter { valgt.contains($0.id) }.reduce(0) { $0 + $1.netto } }
    private var lenke: URL? { laget.flatMap { URL(string: "https://fiken.no/foretak/\(FikenWeb.foretak)/fakturautkast/\($0)") } }

    var body: some View {
        NavigationStack {
            Form {
                if laget != nil {
                    Section {
                        VStack(spacing: 10) {
                            Image(systemName: "checkmark.circle.fill").font(.largeTitle).foregroundStyle(.green)
                            Text("Utkastet ligger i Fiken").font(.title3.weight(.semibold))
                            Text("\(kr(sum)) til \(kundeNavn). Ikke sendt ennå.")
                                .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        Button { Task { await tilSend() } } label: {
                            HStack(spacing: 6) { Image(systemName: "paperplane.fill"); Text("Send faktura med kvitteringene").multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true) }.frame(maxWidth: .infinity, minHeight: 34)
                        }
                        .buttonStyle(.borderedProminent).font(.body.weight(.semibold))
                        if let lenke {
                            Link(destination: lenke) {
                                Label("Åpne utkastet i Fiken", systemImage: "arrow.up.forward.app").frame(maxWidth: .infinity, minHeight: 34)
                            }
                            .buttonStyle(.bordered).font(.body.weight(.semibold))
                        }
                    } footer: {
                        Text("**Send faktura** viser fakturaen og kvitteringene før noe går.")
                    }
                } else {
                    Section {
                        FastFelt(etikett: "Til", verdi: kundeNavn)
                        LabeledContent("Sum") {
                            Text(kr(sum)).monospacedDigit().font(.headline).foregroundStyle(.tint)
                        }
                    }

                    Section {
                        VStack(alignment: .leading, spacing: 4) {
                            Label("Tekst øverst på fakturaen", systemImage: "pencil").font(.caption).foregroundStyle(.secondary)
                            TextField("F.eks. «Lønnskurs 11. november 2026, 12 deltakere»", text: $fakturatekst, axis: .vertical)
                                .foregroundStyle(.tint)
                        }
                        .padding(.vertical, 2)
                    }

                    Section {
                        ForEach(linjer) { v in linjeRad(v) }
                    } header: {
                        Text("Linjer – \(valgt.count) av \(linjer.count) med")
                    } footer: {
                        Text("Trykk på sirkelen for å ta en linje med eller ut. Teksten i blått står på fakturaen og kan endres.")
                    }

                    Section {
                        ListeKnapp(tittel: jobber ? "Lager fakturaen" : "Lag faktura", symbol: "doc.badge.plus") { Task { await lag() } }
                            .disabled(valgt.isEmpty || jobber)
                    } footer: {
                        Text("Lages som utkast i Fiken (konto 3291).\nSendes bare når du trykker **Send** på neste side.")
                    }
                }
            }
            // Feilen som banner øverst (gjennomgang 21.12.2026). Er utkastet laget, finner Prøv igjen det i Fiken;
            // ellers lages det ikke på nytt herfra (kan finnes alt etter et tidsavbrudd) – trykk Lag faktura selv.
            .feilBanner($feil, sted: "fakturautkast") { if laget != nil { Task { await tilSend() } } }
            .navigationTitle(laget == nil ? "Fakturautkast" : "Utkast laget")
            .tittelInline()
            .toolbar {
                if laget == nil {
                    ToolbarItem(placement: .cancellationAction) { Button("Avbryt") { lukk() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button { Task { await lag() } } label: {
                            if jobber { ProgressView() } else { Label("Lag faktura", systemImage: "doc.badge.plus") }
                        }
                        .disabled(valgt.isEmpty || jobber)
                    }
                } else {
                    ToolbarItem(placement: .confirmationAction) { Button("Ferdig") { lukk() } }
                }
            }
            .navigationDestination(item: $sendKilde) { k in
                SendFakturaView(kilde: k, ferdig: { ferdig(); lukk() }, sendtTil: sendtTil,
                                foran: kurs.map { AnyView(ForDuSender(kurs: $0).environmentObject(m)) })
            }
            .disabled(jobber)
            .interactiveDismissDisabled(jobber)
            .sensoryFeedback(.success, trigger: laget)
        }
        .onAppear(perform: forbered)
        .onDisappear { if laget != nil { ferdig() } }
    }

    private func linjeRad(_ v: Viderefakturering) -> some View {
        let med = valgt.contains(v.id)
        return HStack(alignment: .top, spacing: 8) {
            Button {
                if med { valgt.remove(v.id) } else { valgt.insert(v.id) }
            } label: {
                Image(systemName: med ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(med ? Color.accentColor : .secondary)
                    .frame(minWidth: 44, minHeight: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(med ? "Med på fakturaen, trykk for å ta ut" : "Ikke med, trykk for å ta med")
            VStack(alignment: .leading, spacing: 3) {
                TextField("Tekst på fakturaen", text: Binding(get: { tekster[v.id] ?? v.beskrivelse }, set: { tekster[v.id] = $0 }), axis: .vertical)
                    .font(.headline)
                    .foregroundStyle(med ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                Text("\(datoTekst(v.dato)) · i Fiken: \(v.beskrivelse)").font(.caption).foregroundStyle(.secondary)
            }
            .padding(.top, 10)
            Spacer(minLength: 6)
            Text(kr(v.netto)).monospacedDigit().font(.headline)
                .foregroundStyle(med ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
                .padding(.top, 10)
        }
    }

    private func forbered() {
        guard valgt.isEmpty, laget == nil else { return }
        valgt = Set(linjer.map(\.id))
        if let kurs {
            if fakturatekst.isEmpty { fakturatekst = "\(kurs.tittel) \(kurs.datoTekst)" }
            // Lesbar tekst på hver linje med dato og sted (Tor 12.12.2026: «Listekurs» og «Listekurs lunsj» er
            // jævla lite beskrivende): «Hotell listekurs 7.–8.10.2026 – Karl Johan», «Middag listekurs 14.10.2026 – Olivia»
            for v in linjer where tekster[v.id] == nil {
                let kost = kurs.kostnad(for: v) ?? kurs.kostnader.first { $0.handel == v.handel }
                tekster[v.id] = Self.linjetekst(v, kost: kost, kurs: kurs)
            }
        }
    }

    /// «<Kategori> <kurstype> <dager> – <leverandør>». Dagene fra bilaget, ellers kjøpsdatoen for mat, ellers kursdagene.
    static func linjetekst(_ v: Viderefakturering, kost: Kurskostnad?, kurs: Kurs) -> String {
        let kat = kost?.kategori ?? Kurs.kategori(tekst: v.beskrivelse, leverandor: "")
        let type = kurs.type == "kurs" ? "kurs" : kurs.type
        let dager: String
        if let g = kost?.gjelder {
            dager = Kurs.dagerKort(g.fra, g.til)
        } else if [Kurs.Kategori.lunsj, .middag, .snacks].contains(kat), let d = dag(kost?.dato ?? v.dato) {
            dager = Kurs.dagerKort(d, d)
        } else {
            dager = Kurs.dagerKort(kurs.start, kurs.sisteDag)
        }
        var lev = kost?.leverandorNavn ?? ""
        for slutt in [" Norge AS", " ASA", " AS"] where lev.hasSuffix(slutt) { lev = String(lev.dropLast(slutt.count)); break }
        if lev.hasPrefix("Hotelldrift ") { lev = String(lev.dropFirst("Hotelldrift ".count)) }
        if lev == "Kontantkjøp" { lev = "" }
        let hva = kat == .annet ? v.beskrivelse.trimmingCharacters(in: .whitespaces) : "\(kat.rawValue) \(type)"
        return [hva + " " + dager, lev].filter { !$0.isEmpty }.joined(separator: " – ")
    }

    /// Åpner Send for utkastet som nettopp ble laget (id-en står bare i selve utkastet)
    private func tilSend() async {
        guard let uuid = laget else { return }
        jobber = true
        defer { jobber = false }
        guard let id = try? await web.get("fakturautkast/\(uuid)")["id"].i else {
            feil = "Fiken fant ikke utkastet igjen – send det fra kurssiden."
            return
        }
        let u = Fakturautkast(id: id, uuid: uuid, til: kundeNavn, sum: sum, tekst: fakturatekst)
        sendKilde = SendFakturaKilde(hva: .utkast(u, kundeId: kundeId, linjer: linjer.filter { valgt.contains($0.id) }))
    }

    private func lag() async {
        // Ingen bekreftelse lenger: et dobbelttrykk skal ikke lage to utkast
        guard !jobber else { return }
        jobber = true
        defer { jobber = false }
        feil = nil
        do {
            let valgte = linjer.filter { valgt.contains($0.id) }
            let uuid = try await m.lagUtkast(valgte, kundeId: kundeId, fakturatekst: fakturatekst, linjetekster: tekster, web: web)
            withAnimation(.fjaer) { laget = uuid }
            await tilSend()
        } catch {
            feil = norskFeil(error)
        }
    }
}

// MARK: Hvilke banklinjer kan høre til et kurs (Tor 11.12.2026: «Du kjøper jo ikke inn snacks til et møte fire
// dager etter møtet er ferdig» – Rema 9.5 ble lagt på listekurset 5.–6.5, men det var Holmenkollstafetten)
extension Kurs {
    /// Kjøpsdatoen fra kortteksten («VARER 09.05 …», «VISA VARE *0443 01.10 …»), ellers bankdatoen
    static func kjopsdato(_ l: Banklinje) -> Date? { kortdato(l) ?? dag(l.dato) }

    /// Datoen kortet ble brukt («VARER 09.05 …», «VISA VARE *0443 01.10 …») – nil for overføringer og fakturaer
    static func kortdato(_ l: Banklinje) -> Date? {
        guard let bank = dag(l.dato) else { return nil }
        let t = l.tekst.uppercased()
        guard t.hasPrefix("VARER ") || t.hasPrefix("VISA "),
              let r = t.treff(#"(?<![\d.])(\d{2})\.(\d{2})(?![\d.])"#) else { return nil }
        let deler = t[r].split(separator: ".").compactMap { Int($0) }
        guard deler.count == 2 else { return nil }
        let kal = Calendar.current
        var c = kal.dateComponents([.year], from: bank)
        c.day = deler[0]; c.month = deler[1]
        guard var d = kal.date(from: c) else { return bank }
        if d > bank.addingTimeInterval(86_400 * 2) { d = kal.date(byAdding: .year, value: -1, to: d) ?? d }
        return d
    }

    /// Kortkjøp (datoen står i kortteksten): snacks fra dagen før kurset til siste kursdag, lunsj og middag
    /// til dagen etter siste kursdag, hotell/annet to dager før til tre dager etter.
    /// Faktura/overføring (ingen kortdato – Tor 11.12.2026: «Noen sender faktura på slutten av måneden»):
    /// lunsj, middag og hotell inntil 35 dager etter kurset; snacks bare til tre dager etter (de kjøpes med kort).
    func iKursvinduet(_ l: Banklinje, kategori kat: Kategori) -> Bool {
        let kal = Calendar.current
        let start = kal.startOfDay(for: self.start), slutt = kal.startOfDay(for: self.slutt)
        func dager(_ n: Int, _ fra: Date) -> Date { kal.date(byAdding: .day, value: n, to: fra) ?? fra }
        if let kort = Self.kortdato(l) {
            switch kat {
            case .snacks: return kort >= dager(-1, start) && kort <= slutt
            case .lunsj, .middag: return kort >= start && kort <= dager(1, slutt)
            default: return kort >= dager(-2, start) && kort <= dager(3, slutt)
            }
        }
        guard let bank = dag(l.dato) else { return false }
        switch kat {
        case .snacks: return bank >= dager(-1, start) && bank <= dager(3, slutt)
        default: return bank >= start && bank <= dager(35, slutt)
        }
    }
}


/// Kjøp som er flyttet til en annen konto med internt bilag (Tor 12.12.2026). Fiken viser fortsatt den gamle kontoen
/// på selve kjøpet, så flyttingen huskes og kjøpssiden viser den nye kontoen. Fasiten er regnskap_konto_flyttet i databasen,
/// som serveren skriver når den fører flyttingen (feiljakt 2026-12-22-ko-regnskap-56); dette er kopien på enheten.
enum KontoFlytting {
    struct Flytt: Codable, Hashable { let kode: String; let navn: String?; let dato: String }
    private static let nokkel = "konto-flyttet-v1"
    private static var alle: [String: Flytt] {
        guard let d = UserDefaults.standard.data(forKey: nokkel) else { return [:] }
        return (try? JSONDecoder().decode([String: Flytt].self, from: d)) ?? [:]
    }
    static func les(_ handel: Int) -> Flytt? { alle[String(handel)] }
    static func lagre(_ handel: Int, _ f: Flytt) {
        var a = alle; a[String(handel)] = f
        skriv(a)
    }
    private static func skriv(_ a: [String: Flytt]) {
        if let d = try? JSONEncoder().encode(a) { UserDefaults.standard.set(d, forKey: nokkel) }
    }
    /// Første gang: det enheten husket, slik databasen tar imot det
    static var forFlyttingOpp: [String: [String: String]] {
        alle.mapValues { f in
            var r = ["kode": f.kode, "dato": f.dato]
            r["navn"] = f.navn
            return r
        }
    }
    static func fraDatabasen(_ nye: [String: Flytt]) { if nye != alle { skriv(nye) } }
}


// MARK: - Før du sender (Tor 15.12.2026)

/// Øverst i Send faktura fra et kurs: det kurset fortsatt mangler, med «Ingen middag» o.l. å krysse av.
/// Avkrysset blir grønt her og på kurssiden; kommer kostnaden senere, kommer den inn på kurset som vanlig.
struct ForDuSender: View {
    let kurs: Kurs
    @EnvironmentObject var m: KursModell

    var body: some View {
        let mangler = m.manglerKategorier(kurs)
        if !mangler.isEmpty {
            Section {
                ForEach(mangler, id: \.kat) { x in
                    let av = m.ingen(x.kat, kurs: kurs)
                    HStack(spacing: 10) {
                        Image(systemName: av ? "checkmark.circle.fill" : x.kat.ikon)
                            .foregroundStyle(av ? Color.green : Color.orange)
                            .frame(width: 24)
                        Text(av ? "Ingen \(x.kat.rawValue.lowercased())" : x.tekst)
                            .foregroundStyle(av ? Color.green : Color(.label))
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 8)
                        if av {
                            Button { m.settIngen(x.kat, kurs: kurs, angre: true) } label: {
                                Label("Angre", systemImage: "arrow.uturn.backward").labelStyle(.titleAndIcon).fixedSize()
                            }
                            .buttonStyle(.borderless).font(.subheadline)
                        } else {
                            Button { m.settIngen(x.kat, kurs: kurs) } label: {
                                KnappEtikett(tekst: "Ingen \(x.kat.rawValue.lowercased())", symbol: "checkmark", hoyde: 24)
                            }
                            .buttonStyle(.bordered).controlSize(.small).fixedSize()
                        }
                    }
                }
            } header: {
                Text("Før du sender")
            } footer: {
                Text("Dukker det opp noe senere, kommer det inn på kurset som vanlig.")
            }
        }
    }
}
