import Foundation
import Security
import SwiftUI
#if canImport(ActivityKit)
import ActivityKit
#endif

// Felles for appen, widgetene, live-aktiviteten og klokka (Tor 7.12.2026).
// Én fil for alle fire målene (fra 21.12.2026): mappen JobbKlokkeFelles er med i Jobb, JobbWidgets,
// JobbKlokke og JobbKlokkeWidgets i Xcode-prosjektet. Før lå den i tre kopier som måtte holdes like for hånd.

// MARK: - Data

struct JobbWidgetTog: Codable, Hashable {
    var id: String
    var start: Date
    var slutt: Date
    var oppmote: Date?
    var fra: String
    var til: String
    var dv: String
    // Fra brief før jobb (kan mangle)
    var lok: String? = nil        // «lok 185-696 + 185-697»
    var lokSted: String? = nil    // «Alnabru, spor R52»
    var lengde: Int? = nil        // meter
    var vekt: Int? = nil          // tonn
}

/// Én oppgave i dagsverket (uttak, kjøring, innsett, pass …)
struct JobbWidgetOppg: Codable, Hashable {
    var tittel: String
    var sub: String
    var start: Date
    var slutt: Date
    var tog: String
}

/// Økta du er på eller skal på: fra oppmøte til slutt
struct JobbWidgetOkt: Codable, Hashable {
    var oppmote: Date
    var slutt: Date
    var sted: String
    var dv: String
    var oppg: [JobbWidgetOppg]

    /// Fra meldingen `okt` i TOPAS-skallet
    static func fra(_ d: [String: Any]?) -> JobbWidgetOkt? {
        guard let d, let o = iso(d["oppmote"]), let s = iso(d["slutt"]) else { return nil }
        let oppg = (d["oppg"] as? [[String: Any]] ?? []).compactMap { x -> JobbWidgetOppg? in
            guard let a = iso(x["start"]), let b = iso(x["slutt"]) else { return nil }
            return JobbWidgetOppg(tittel: x["tittel"] as? String ?? "", sub: x["sub"] as? String ?? "",
                                  start: a, slutt: b, tog: x["tog"] as? String ?? "")
        }
        return JobbWidgetOkt(oppmote: o, slutt: s, sted: d["sted"] as? String ?? "", dv: d["dv"] as? String ?? "", oppg: oppg)
    }

    private static func iso(_ v: Any?) -> Date? {
        guard let s = v as? String, !s.isEmpty else { return nil }
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.date(from: s) ?? ISO8601DateFormatter().date(from: s)
    }

    /// Oppgaven som pågår og den neste, ved tidspunktet `d`
    func naa(_ d: Date) -> (pagar: JobbWidgetOppg?, neste: JobbWidgetOppg?) {
        let pagar = oppg.last { $0.start <= d && $0.slutt > d }
        let neste = oppg.first { $0.start > d }
        return (pagar, neste)
    }

    func ferdige(_ d: Date) -> Int { oppg.filter { $0.slutt <= d }.count }
}

struct JobbWidgetData: Codable, Equatable {
    var tog: [JobbWidgetTog] = []
    var okt: JobbWidgetOkt? = nil

    static func les() -> JobbWidgetData {
        guard let d = JobbWidgetLager.les() else { return JobbWidgetData() }
        return fra(d)
    }

    static func fra(_ d: Data) -> JobbWidgetData {
        (try? JSONDecoder().decode(JobbWidgetData.self, from: d)) ?? JobbWidgetData()
    }

    /// Økta som gjelder ved `d`: den lagrede hvis den ikke er over, ellers en enkel økt ut fra neste tog
    func gjeldende(_ d: Date) -> JobbWidgetOkt? {
        if let o = okt, o.slutt > d { return o }
        guard let t = tog.filter({ $0.slutt > d }).sorted(by: { $0.start < $1.start }).first else { return nil }
        let opp = t.oppmote ?? t.start
        let oppg = JobbWidgetOppg(tittel: "Kjør \(t.id)", sub: "\(t.fra) → \(t.til)", start: t.start, slutt: t.slutt, tog: t.id)
        return JobbWidgetOkt(oppmote: opp, slutt: t.slutt, sted: t.fra, dv: t.dv, oppg: [oppg])
    }

    /// Lok og vogner for toget til en oppgave
    func togTil(_ o: JobbWidgetOppg?) -> JobbWidgetTog? {
        guard let id = o?.tog, !id.isEmpty else { return nil }
        return tog.first { $0.id == id }
    }

    /// Første kjøring i økta (for lok, lengde og vekt)
    func forsteTog(i okt: JobbWidgetOkt) -> JobbWidgetTog? {
        for o in okt.oppg where !o.tog.isEmpty { if let t = togTil(o) { return t } }
        return nil
    }
}

/// Lagres i den delte nøkkelringen (samme gruppe som Almanakk bruker), ikke i en app-gruppe:
/// Jobb signeres i skyen ved opplasting, og det tåler ikke app-grupper (Tor 1.12.2026).
enum JobbWidgetLager {
    static let gruppe = "58JTXHRBED.no.sparhell.almanakk.shared"
    static let konto = "jobb.widget"
    private static var sok: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "no.sparhell.jobb.widget",
         kSecAttrAccount as String: konto, kSecAttrAccessGroup as String: gruppe]
    }
    static func les() -> Data? {
        var q = sok; q[kSecReturnData as String] = true; q[kSecMatchLimit as String] = kSecMatchLimitOne
        var r: AnyObject?
        return SecItemCopyMatching(q as CFDictionary, &r) == errSecSuccess ? r as? Data : nil
    }
    static func skriv(_ d: Data) {
        let st = SecItemUpdate(sok as CFDictionary, [kSecValueData as String: d] as CFDictionary)
        if st == errSecItemNotFound {
            var q = sok; q[kSecValueData as String] = d; q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            SecItemAdd(q as CFDictionary, nil)
        }
    }
    /// Brukes av «Slett alt på denne telefonen».
    static func slett() { SecItemDelete(sok as CFDictionary) }
}

// MARK: - Toget Jobb følger («Varsle når toget går herfra»)

struct JobbFolgTog: Codable, Hashable {
    var tog: String
    /// «Står på Hove», «Gått fra Hove», «Ved Fåberg»
    var status: String
    /// «i rute · ved Lillehammer 13:17»
    var info: String
    /// Avgang fra stasjonen (planlagt/beregnet), eller ankomst til neste når toget har gått
    var kl: Date?
    var fra: String
    var til: String
    /// 0–1: hvor langt toget har kommet mellom «fra» og «til» (etter stasjonene, ikke GPS)
    var andel: Double
}

/// Toget Tor kjører nå (Tor 7.12.2026): siste stasjon og avviket der, for Smart Stack på klokka
struct JobbKjoring: Codable, Hashable {
    var tog: String
    /// Siste stasjon toget har vært ved (eller står på)
    var stasjon: String
    /// Minutter forsinket (+) eller før ruta (−) ved stasjonen; nil når TOPAS ikke har det ennå
    var avvik: Int?
    /// Avgangstid når toget står på stasjonen, ellers nil
    var avgang: Date?
}

// MARK: - Live-aktiviteten under vakta

#if canImport(ActivityKit) && os(iOS)
struct JobbAktivitet: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var okt: JobbWidgetOkt
        var tog: [JobbWidgetTog]
        /// Oppgaven som pågår eller er neste da appen sist oppdaterte (live-aktiviteter tegnes bare på nytt ved oppdatering)
        var indeks: Int
        /// «Varsle når toget går herfra» står på: vis toget i stedet for oppgaven (Tor 7.12.2026)
        var folg: JobbFolgTog? = nil
        /// Tor kjører et tog: siste stasjon og avvik (Tor 7.12.2026)
        var kjorer: JobbKjoring? = nil
    }
    var dv: String
}
#endif

// MARK: - Visning

enum JobbTekst {
    static let nb = Locale(identifier: "nb_NO")

    static func kl(_ d: Date) -> String {
        d.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits).locale(nb))
    }

    /// «i dag», «i morgen» eller ukedagen
    static func dag(_ d: Date, fra naa: Date = .now) -> String {
        let c = Calendar.current
        if c.isDate(d, inSameDayAs: naa) { return "i dag" }
        if let m = c.date(byAdding: .day, value: 1, to: naa), c.isDate(d, inSameDayAs: m) { return "i morgen" }
        return d.formatted(.dateTime.weekday(.wide).locale(nb))
    }

    /// jobb://dagsverk?dato=… – åpner Dagsverk på riktig dag
    static func lenke(_ okt: JobbWidgetOkt?) -> URL {
        guard let okt else { return URL(string: "jobb://dagsverk")! }
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; f.locale = Locale(identifier: "en_US_POSIX")
        return URL(string: "jobb://dagsverk?dato=\(f.string(from: okt.oppmote))")!
    }

    /// «lok 185-696 · R52» – loket og hvor det står, kort
    static func lok(_ t: JobbWidgetTog?) -> String? {
        guard let t, let l = t.lok, !l.isEmpty else { return nil }
        let kort = l.replacingOccurrences(of: "lok ", with: "Lok ")
        guard let s = t.lokSted?.split(separator: "\n").first.map(String.init), !s.isEmpty else { return kort }
        let spor = s.range(of: #"\b[RG]\d+\b"#, options: .regularExpression).map { String(s[$0]) }
        return "\(kort) · \(spor ?? s)"
    }

    /// «640 m · 1 450 t»
    static func vogner(_ t: JobbWidgetTog?) -> String? {
        guard let t else { return nil }
        let deler = [t.lengde.map { "\($0) m" }, t.vekt.map { "\($0.formatted(.number.locale(nb))) t" }].compactMap { $0 }
        return deler.isEmpty ? nil : deler.joined(separator: " · ")
    }
}

/// Tekst i widgeter og live-aktivitet som aldri kuttes med prikker (Tor: aldri ellipser):
/// den fyldigste formen som får plass på en linje – hele, så med «gt.»/«st.», så bare stedsnavnet –
/// og til slutt brutt over flere linjer.
struct HelTekst: View {
    let tekst: String

    init(_ tekst: String) { self.tekst = tekst }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            Text(tekst).lineLimit(1) // kutt-ok: ViewThatFits velger den bare når hele får plass
            Text(JobbTekst.forkortet(tekst)).lineLimit(1) // kutt-ok: ViewThatFits velger den bare når hele får plass
            Text(JobbTekst.stedsnavn(tekst)).lineLimit(1) // kutt-ok: ViewThatFits velger den bare når hele får plass
            Text(JobbTekst.stedsnavn(tekst)).minimumScaleFactor(0.5).fixedSize(horizontal: false, vertical: true)
        }
    }
}

extension JobbTekst {
    private static let stedsord = [("sentralstasjon", "S"), ("godsterminalen", "gt."), ("godsterminal", "gt."),
                                   ("godsstasjon", "gst."), ("skiftestasjon", "skst."), ("terminalen", "term."),
                                   ("terminal", "term."), ("stasjonen", "st."), ("stasjon", "st.")]

    /// «Alnabru godsterminal» → «Alnabru gt.»
    static func forkortet(_ s: String) -> String {
        stedsord.reduce(s) { $0.replacingOccurrences(of: " " + $1.0, with: " " + $1.1, options: .caseInsensitive) }
    }

    /// «Alnabru godsterminal» → «Alnabru»
    static func stedsnavn(_ s: String) -> String {
        stedsord.reduce(s) { $0.replacingOccurrences(of: " " + $1.0, with: "", options: .caseInsensitive) }
    }
}
