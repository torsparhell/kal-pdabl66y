import SwiftUI
#if os(iOS)
import QuickLook
#else
import Quartz
#endif

// MARK: Tall og datoer

private let kroneformat: NumberFormatter = {
    let f = NumberFormatter()
    f.locale = Locale(identifier: "nb_NO")
    f.numberStyle = .decimal
    f.minimumFractionDigits = 2
    f.maximumFractionDigits = 2
    return f
}()

/// «1 234,50 kr»
func kr(_ v: Double?) -> String {
    guard let v else { return "–" }
    return (kroneformat.string(from: NSNumber(value: v)) ?? String(format: "%.2f", v)) + " kr"
}

/// «1 234,50» (til tekstfelt)
func belopTekst(_ v: Double?) -> String {
    guard let v else { return "" }
    return kroneformat.string(from: NSNumber(value: v)) ?? String(format: "%.2f", v)
}

/// Tolker «1 234,50», «1234.5» og «kr 300»
func tolkBelop(_ s: String) -> Double? {
    let t = s.replacingOccurrences(of: "kr", with: "").replacingOccurrences(of: "\u{2212}", with: "-").trimmingCharacters(in: .whitespaces)
    // «1.250» er tusenskille: et beløp har aldri tre desimaler. Før ble det 1,25 kr (feiljakt 2026-12-22-ko-regnskap-32)
    if t.range(of: #"^-?[1-9]\d{0,2}\.\d{3}$"#, options: .regularExpression) != nil { return Tolker.tall(t.replacingOccurrences(of: ".", with: "")) }
    return Tolker.tall(t)
}

private let isoDag: DateFormatter = {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.timeZone = TimeZone(identifier: "Europe/Oslo")
    f.dateFormat = "yyyy-MM-dd"
    return f
}()

func dag(_ s: String?) -> Date? {
    guard let s, s.count >= 10 else { return nil }
    return isoDag.date(from: String(s.prefix(10)))
}

func isoTekst(_ d: Date) -> String { isoDag.string(from: d) }

/// Lukkede regnskapsår vises aldri (Tor 11.12.2026: et kjøp fra 2022 sto i viderefaktureringen –
/// «Ikke vis meg shit fra lukka regnskapsår!»). Åpne år = i år og i fjor (fjoråret lukkes etter nyttår).
/// Datoer som ikke kan leses, regnes som åpne.
func iLukketRegnskapsar(_ s: String?) -> Bool {
    guard let s, s.count >= 4, let ar = Int(s.prefix(4)) else { return false }
    return ar < Calendar.current.component(.year, from: Date()) - 1
}

// MARK: Datoer slik Tor ser dem – ÉN plass for hele Regnskap (13.12.2026: «datoer skrives på seks–sju måter»).
// Lag aldri en egen datoformatering i en skjerm; bruk disse. Tall-datoer, kort med måned eller lang med år.

private let nb = Locale(identifier: "nb_NO")

/// «20. okt. 2025»
func datoTekst(_ s: String?) -> String {
    guard let d = dag(s) else { return s ?? "" }
    return d.formatted(.dateTime.day().month(.abbreviated).year().locale(nb))
}

/// «9. des.» i år, ellers «9. des. 2025»
func kortDato(_ s: String?) -> String {
    guard let d = dag(s) else { return s ?? "" }
    return kortDato(d)
}

/// «9. des.» i år, ellers «9. des. 2025»
func kortDato(_ d: Date) -> String {
    Calendar.current.isDate(d, equalTo: Date(), toGranularity: .year)
        ? d.formatted(.dateTime.day().month(.abbreviated).locale(nb))
        : d.formatted(.dateTime.day().month(.abbreviated).year().locale(nb))
}

/// Datoen med tall: «9.12» i år, ellers «9.12.25». `nuller` gir «09.12» (kolonner som skal stå rett under hverandre).
/// `utenAar` dropper året også for andre år (der året står i overskriften).
func tallDato(_ s: String?, nuller: Bool = false, utenAar: Bool = false) -> String {
    guard let d = dag(s) else { return s ?? "" }
    let c = Calendar.current.dateComponents([.year, .month, .day], from: d)
    let dd = c.day ?? 0, mm = c.month ?? 0
    var t = nuller ? String(format: "%02d.%02d", dd, mm) : "\(dd).\(mm)"
    if !utenAar, !Calendar.current.isDate(d, equalTo: Date(), toGranularity: .year) {
        t += String(format: ".%02d", (c.year ?? 0) % 100)
    }
    return t
}

// MARK: Feiltekst på norsk

/// Avbrutt henting (ny oppdatering startet, eller Tor gikk videre) er ingen feil og skal aldri vises
/// (Tor 13.12.2026: «Avbrutt.» i rødt på kurssiden – kalenderen var lest, bare forrige henting ble stoppet).
func erAvbrutt(_ e: Error) -> Bool {
    if e is CancellationError { return true }
    if let u = e as? URLError { return u.code == .cancelled }
    let n = e as NSError
    return n.domain == NSURLErrorDomain && n.code == NSURLErrorCancelled
}

/// Teksten for et avbrudd. Bannerne viser den aldri alene (RegnskapFeil.swift).
let avbruttTekst = "Avbrutt."

/// Feilen slik Tor skal se den: norsk tekst, aldri rå «NSURLError …» (FEILJAKT: rå feiltekst).
/// Appens egne feil (Fiken, Supabase) har allerede norsk tekst og vises som de er.
func norskFeil(_ e: Error) -> String {
    if erAvbrutt(e) { return avbruttTekst }
    let u: URLError? = (e as? URLError) ?? {
        let n = e as NSError
        return n.domain == NSURLErrorDomain ? URLError(URLError.Code(rawValue: n.code)) : nil
    }()
    guard let u else { return e.localizedDescription }
    // Tor 13.12.2026: «sier meg absolutt nada» – si hva som ikke svarte, og feilkoden
    let hvem = tjenesteNavn(u.failingURL)
    let kode = " (feilkode \(u.code.rawValue))"
    switch u.code {
    case .timedOut:
        return "\(hvem) svarte ikke i tide\(kode)."
    case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed, .internationalRoamingOff:
        return "Mistet nettforbindelsen. Prøv igjen når du er på nett."
    case .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed:
        return "Fikk ikke kontakt med tjenesten. Prøv igjen om litt."
    default:
        return "Nettverksfeil mot \(hvem.lowercased())\(kode)."
    }
}

/// Hvem appen snakket med, i ord Tor kjenner: «Fiken», «Databasen (regnskap_data)», «Regnskap-tjenesten (kurs-epost)»
func tjenesteNavn(_ url: URL?) -> String {
    guard let url else { return "Tjenesten" }
    let host = url.host ?? ""
    let deler = url.path.split(separator: "/").map(String.init)
    if host.contains("fiken") { return "Fiken" }
    if let i = deler.firstIndex(of: "rpc"), i + 1 < deler.count { return "Databasen (\(deler[i + 1]))" }
    if let i = deler.firstIndex(of: "functions"), i + 2 < deler.count {
        return "Tjenesten \(deler[i + 2])" + (i + 3 < deler.count ? " (\(deler[i + 3]))" : "")
    }
    if deler.contains("rest") { return "Databasen" }
    return host.isEmpty ? "Tjenesten" : host
}

// MARK: Visning av bilag og vedlegg

/// Henter filen (fra Fiken-innboksen, e-postvedlegget eller et kjøp i Fiken) og viser den med `BilagFilVisning`
/// (EHFVisning.swift): EHF som lesbar faktura, alt annet i Hurtigvisning, og «Del» øverst i søylen. Samme visning i
/// Ventehjulet i Regnskap og Brev (Tor 17.12.2026: «jeg må ha en tydeligere forklaring på hva jeg venter på»).
/// Sier hvilket steg appen er på og hvor den henter fra; tar steget lenger enn det pleier, vises sekundene
/// og hvor lenge det pleier å ta. Klokka starter på nytt når steget bytter, så det synes hvilket steg som henger.
struct Venter: View {
    /// Hva appen gjør akkurat nå, f.eks. «Henter vedlegget fra Fiken». Aldri ellipser.
    let steg: String
    /// Sekunder steget vanligvis tar – først etter dette vises tiden
    var pleier: Int = 3
    @State private var start = Date()

    init(_ steg: String, pleier: Int = 3) { self.steg = steg; self.pleier = pleier }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { t in
            let s = max(0, Int(t.date.timeIntervalSince(start)))
            VStack(spacing: 8) {
                ProgressView()
                Text(steg).font(.callout).multilineTextAlignment(.center)
                if s >= pleier {
                    Text("\(s) sekunder · pleier å ta under \(pleier)")
                        .font(.caption).foregroundStyle(.secondary).monospacedDigit()
                }
            }
            .padding()
        }
        .onChange(of: steg) { _, _ in start = Date() }
        .accessibilityElement(children: .combine)
    }
}

/// Regnskap og Brev (skisse «Del-knapp og lesbar EHF-faktura også her», Tor 13.12.2026). Erstattet `HentetBilagVisning`.
struct FilVisning: View {
    var bilag: Int?
    var vedlegg: Int?
    var navn: String
    /// Fil som alt ligger på telefonen (f.eks. PDF-en fra e-posten i Brev), registrert med FilHenter.registrer
    var lokal: String? = nil
    /// Vedlegg på et kjøp i Fiken (downloadUrl fra API-et, hentes via regnskap-faktura/fil) – Tor 11.12.2026
    var fikenUrl: String? = nil
    @State private var url: URL?
    @State private var feil: String?

    var body: some View {
        Group {
            if let url {
                BilagFilVisning(url: url)
            } else if let feil {
                ContentUnavailableView("Kunne ikke åpne fila", systemImage: "doc.questionmark", description: Text(feil))
            } else {
                Venter(fikenUrl != nil || bilag != nil ? "Henter bilaget fra Fiken" : lokal != nil ? "Åpner vedlegget" : "Henter vedlegget fra e-posten")
            }
        }
        .navigationTitle(navn)
        .tittelInline()
        .task {
            do { url = try await FilHenter.hent(bilag: bilag, vedlegg: vedlegg, navn: navn, lokal: lokal, fikenUrl: fikenUrl).url }
            catch where erAvbrutt(error) {}   // siden ble lukket: hentes neste gang
            catch { feil = norskFeil(error) }
        }
    }
}

/// Henter filer én gang og gjenbruker dem (de brukes både til visning og til forslaget)
@MainActor
enum FilHenter {
    /// Bufferen holder bare stien til fila på disk, ikke innholdet: før lå hele hver PDF og hvert bilde i minnet så
    /// lenge appen levde, og iOS kunne drepe appen etter mye bla i bilag (feiljakt gj-b33-13). Innholdet leses ved behov.
    struct Fil {
        let url: URL
        let type: String
        /// Bare når fila ikke kunne skrives til disk
        private let iMinnet: Data?
        init(url: URL, type: String, iMinnet: Data? = nil) { self.url = url; self.type = type; self.iMinnet = iMinnet }
        var data: Data { iMinnet ?? (try? Data(contentsOf: url)) ?? Data() }
        /// Innholdet lest utenfor hovedtråden (ytelse 2026-12-22-yt-regnskap-12: skannede PDF-er på flere MB)
        func lesData() async -> Data {
            if let iMinnet { return iMinnet }
            let u = url
            return await Task.detached(priority: .userInitiated) { (try? Data(contentsOf: u)) ?? Data() }.value
        }
        var finnes: Bool { iMinnet != nil || FileManager.default.fileExists(atPath: url.path) }
    }
    private static var lager: [String: Fil] = [:]
    /// Nedlastinger som pågår: to visninger som ber om samme fil samtidig, venter på den samme hentingen (yt-regnskap-12)
    private static var pagar: [String: Task<Fil, Error>] = [:]
    /// Øker ved utlogging
    private static var runde = 0

    /// Ved utlogging: alle bilagsfiler appen har lagt i tmp (gjennomgang 21.12.2026, gk-felles-3-15)
    static func slettAlt() {
        let fm = FileManager.default
        for f in lager.values { try? fm.removeItem(at: f.url.deletingLastPathComponent()) }
        lager = [:]
        // En nedlasting som pågår, skal ikke legge fila tilbake etter utloggingen
        runde += 1
        for t in pagar.values { t.cancel() }
        pagar = [:]
        // Bilag åpnet til visning (VisningsMappe i Regnskap)
        try? fm.removeItem(at: fm.temporaryDirectory.appendingPathComponent("visning", isDirectory: true))
        // Fiken-bilag og -vedlegg fra tidligere økter (mappene heter b<id> og v<id>)
        let tmp = fm.temporaryDirectory
        for navn in (try? fm.contentsOfDirectory(atPath: tmp.path)) ?? []
        where navn.count > 1 && (navn.hasPrefix("b") || navn.hasPrefix("v")) && navn.dropFirst().allSatisfy(\.isNumber) {
            try? fm.removeItem(at: tmp.appendingPathComponent(navn, isDirectory: true))
        }
    }

    /// Fil som appen alt har (Brev: vedlegget i e-posten). Hentes siden med `lokal: id`.
    static func registrer(id: String, data: Data, navn: String, type: String) {
        lagre(nokkel: "l" + id, data: data, type: type, navn: navn)
    }

    static func hent(bilag: Int?, vedlegg: Int?, navn: String, lokal: String? = nil, fikenUrl: String? = nil) async throws -> Fil {
        let nokkel: String
        if let fikenUrl {
            nokkel = "f" + String(UInt(bitPattern: fikenUrl.hashValue), radix: 36)
        } else {
            nokkel = lokal.map { "l" + $0 } ?? bilag.map { "b\($0)" } ?? "v\(vedlegg ?? 0)"
        }
        if let f = lager[nokkel], f.finnes { return f }
        if fikenUrl == nil, lokal != nil { throw API.Feil(errorDescription: "Filen er ikke lenger tilgjengelig. Åpne e-posten på nytt.") }
        if let t = pagar[nokkel] { return try await t.value }
        let t = Task { @MainActor () throws -> Fil in
            let svar: (Data, String)
            if let fikenUrl { svar = try await API.fikenFil(url: fikenUrl) }
            else { svar = try await API.fil(bilag: bilag, vedlegg: vedlegg) }
            return await lagreIBakgrunnen(nokkel: nokkel, data: svar.0, type: svar.1, navn: navn)
        }
        pagar[nokkel] = t
        let min = runde
        defer { if runde == min { pagar[nokkel] = nil } }
        return try await t.value
    }

    /// Hvor fila skal ligge. Filtypen avgjøres av innholdet, ikke navnet. Tor 7.12.2026: bildet «15.10.2026-13:14» ble vist som
    /// «15.10 data 347 kB» – navnet så ut til å ha filendelsen «2026-13:14», så Hurtigvisning skjønte ikke at det var et bilde.
    private static func plass(nokkel: String, data: Data, type: String, navn: String) -> (mappe: URL, url: URL) {
        var filnavn = navn.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: ".")
        let ext = filendelse(data, type: type)
        let navnExt = (filnavn as NSString).pathExtension.lowercased()
        if !["pdf", "jpg", "jpeg", "png", "heic", "xml", "gif", "tif", "tiff", "txt", "html"].contains(navnExt) || navnExt != ext && !(navnExt == "jpeg" && ext == "jpg") {
            filnavn += "." + ext
        }
        let mappe = FileManager.default.temporaryDirectory.appendingPathComponent(nokkel, isDirectory: true)
        return (mappe, mappe.appendingPathComponent(filnavn))
    }

    @discardableResult
    private static func lagre(nokkel: String, data: Data, type: String, navn: String) -> Fil {
        let (mappe, url) = plass(nokkel: nokkel, data: data, type: type, navn: navn)
        try? FileManager.default.createDirectory(at: mappe, withIntermediateDirectories: true)
        let skrevet = (try? data.write(to: url)) != nil
        let f = Fil(url: url, type: type, iMinnet: skrevet ? nil : data)
        lager[nokkel] = f
        return f
    }

    /// Som lagre, men fila skrives utenfor hovedtråden (yt-regnskap-12)
    private static func lagreIBakgrunnen(nokkel: String, data: Data, type: String, navn: String) async -> Fil {
        let (mappe, url) = plass(nokkel: nokkel, data: data, type: type, navn: navn)
        let min = runde
        let skrevet = await Task.detached(priority: .userInitiated) { () -> Bool in
            try? FileManager.default.createDirectory(at: mappe, withIntermediateDirectories: true)
            return (try? data.write(to: url)) != nil
        }.value
        guard min == runde, !Task.isCancelled else {
            try? FileManager.default.removeItem(at: mappe)
            return Fil(url: url, type: type, iMinnet: data)
        }
        let f = Fil(url: url, type: type, iMinnet: skrevet ? nil : data)
        lager[nokkel] = f
        return f
    }

    /// Filendelse ut fra de første bytene (magiske tall), ellers ut fra typen serveren oppga
    static func filendelse(_ d: Data, type: String) -> String {
        let b = [UInt8](d.prefix(12))
        if b.starts(with: [0x25, 0x50, 0x44, 0x46]) { return "pdf" }
        if b.starts(with: [0xFF, 0xD8, 0xFF]) { return "jpg" }
        if b.starts(with: [0x89, 0x50, 0x4E, 0x47]) { return "png" }
        if b.starts(with: [0x47, 0x49, 0x46]) { return "gif" }
        if b.count >= 12, b[4...7].elementsEqual(Array("ftyp".utf8)) { return "heic" }
        if b.starts(with: Array("<?xml".utf8)) || b.starts(with: [0xEF, 0xBB, 0xBF, 0x3C]) { return "xml" }
        return type.contains("pdf") ? "pdf" : type.contains("png") ? "png" : type.contains("xml") ? "xml" : type.contains("heic") ? "heic" : "jpg"
    }
}

#if os(iOS)
struct Hurtigvisning: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> QLPreviewController {
        let c = QLPreviewController()
        c.dataSource = context.coordinator
        return c
    }
    func updateUIViewController(_ c: QLPreviewController, context: Context) {}
    func makeCoordinator() -> Datakilde { Datakilde(url: url) }
    final class Datakilde: NSObject, QLPreviewControllerDataSource {
        let url: URL
        init(url: URL) { self.url = url }
        func numberOfPreviewItems(in controller: QLPreviewController) -> Int { 1 }
        func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem { url as NSURL }
    }
}
#else
/// Hurtigvisning på Mac (Quick Look-visningen fra Finder)
struct Hurtigvisning: NSViewRepresentable {
    let url: URL
    func makeNSView(context: Context) -> QLPreviewView {
        let v = QLPreviewView(frame: .zero, style: .normal)!
        v.previewItem = url as NSURL
        return v
    }
    func updateNSView(_ v: QLPreviewView, context: Context) { v.previewItem = url as NSURL }
}
#endif

extension String {
    /// Fiken leser filnavn og beskrivelse ved opplasting som Latin-1, så «møte» blir «mÃ¸te» (Tor 7.12.2026).
    /// Navn og tekst vi laster opp gjøres derfor om til vanlige tegn: æ→ae, ø→o, å→a, «·», «–» og «/» → «-».
    /// Samme regel ligger i edge-funksjonen regnskap (fikenTrygg i supabase/index.ts).
    var fikenTrygg: String {
        let bytt: [Character: String] = ["æ": "ae", "Æ": "Ae", "ø": "o", "Ø": "O", "å": "a", "Å": "A",
                                         "·": "-", "–": "-", "—": "-", "/": "-", "«": "\"", "»": "\""]
        var ut = ""
        for c in self {
            if let b = bytt[c] { ut += b; continue }
            if c.isASCII { ut.append(c); continue }
            // é → e osv.; tegn uten vanlig motstykke tas bort
            let enkel = String(c).folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
            if c.isUppercase { ut += enkel.uppercased().filter(\.isASCII) } else { ut += enkel.filter(\.isASCII) }
        }
        return ut.replacingOccurrences(of: "  ", with: " ").trimmingCharacters(in: .whitespaces)
    }
}

/// Autolagring av det Tor skriver og velger på en føring (Tor 7.12.2026: «Hvis jeg skriver noe nytt her eller andre
/// steder må du autolagre. Jeg kom borti tilbakeknappen og da var endringen tapt.»).
/// Feltene lagres på telefonen per skjerm og linje mens han jobber, hentes inn igjen når han åpner den samme linja,
/// og slettes når føringen er registrert (eller lagret som utkast i Fiken). Gamle utkast (over 30 dager) ryddes bort.
enum Autolagring {
    private static let nokkel = "autolagring-v1"

    /// Alle autolagrede føringer holdes også i minnet (ytelse 2026-12-22-yt-regnskap-19): før ble hele ordboka lest ut av
    /// UserDefaults og pakket om for hvert tegn Tor skrev. Hver endring skrives fortsatt til UserDefaults med en gang,
    /// så ingenting går tapt.
    private static let las = NSLock()
    nonisolated(unsafe) private static var minne: [String: [String: String]]?
    /// Kalles med låsen holdt
    private static func alleLast() -> [String: [String: String]] {
        if let m = minne { return m }
        let m = UserDefaults.standard.dictionary(forKey: nokkel) as? [String: [String: String]] ?? [:]
        minne = m
        return m
    }

    static func hent(_ id: String) -> [String: String]? {
        las.lock()
        let f = alleLast()[id]
        las.unlock()
        guard let f else { return nil }
        if let t = f["_tid"].flatMap(Double.init), Date().timeIntervalSince1970 - t > 30 * 86_400 { slett(id); return nil }
        return f
    }

    static func lagre(_ id: String, _ felt: [String: String]) {
        var f = felt
        f["_tid"] = String(Date().timeIntervalSince1970)
        las.lock()
        var alle = alleLast()
        alle[id] = f
        minne = alle
        UserDefaults.standard.set(alle, forKey: nokkel)
        las.unlock()
    }

    static func slett(_ id: String) {
        las.lock()
        defer { las.unlock() }
        var alle = alleLast()
        guard alle.removeValue(forKey: id) != nil else { return }
        minne = alle
        UserDefaults.standard.set(alle, forKey: nokkel)
    }

    /// Ved utlogging: alle autolagrede føringer og de lokale bilagsnavnene (gjennomgang 21.12.2026)
    static func slettAlt() {
        las.lock()
        minne = [:]
        UserDefaults.standard.removeObject(forKey: nokkel)
        las.unlock()
        UserDefaults.standard.removeObject(forKey: Bilag.lokaleNavnNokkel)
    }
}

/// Teksten i bilagene (Fiken-innboksen og e-postvedlegg), lest på telefonen og husket på disk.
/// Leses i bakgrunnen fra appen åpnes (Tor 8.12.2026: «kan ikke dette arbeidet starte når appen åpnes»),
/// så føringssiden er klar med en gang i stedet for å laste ned og lese filen når Tor trykker.
/// Fiken-bilag ligger i samme mappe som før (klarebilag-tekst-v1/<id>.txt), e-postvedlegg som v<id>.txt.
enum BilagTekstLager {
    /// Stien regnes én gang. Mappa lages når noe skrives (og finnes igjen etter utlogging), ikke ved hvert oppslag
    /// (ytelse 2026-12-22-yt-regnskap-12).
    private static let mappe: URL = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("klarebilag-tekst-v1", isDirectory: true)
    private static func url(bilag: Int?, vedlegg: Int?) -> URL? {
        if let bilag { return mappe.appendingPathComponent("\(bilag).txt") }
        if let vedlegg { return mappe.appendingPathComponent("v\(vedlegg).txt") }
        return nil
    }

    static func lagret(bilag: Int? = nil, vedlegg: Int? = nil) -> String? {
        guard let u = url(bilag: bilag, vedlegg: vedlegg) else { return nil }
        return try? String(contentsOf: u, encoding: .utf8)
    }

    static func lagre(_ tekst: String, bilag: Int? = nil, vedlegg: Int? = nil) {
        guard let u = url(bilag: bilag, vedlegg: vedlegg) else { return }
        try? FileManager.default.createDirectory(at: mappe, withIntermediateDirectories: true)
        try? tekst.write(to: u, atomically: true, encoding: .utf8)
    }

    /// Henter filen og leser teksten (PDF-tekst eller Apples tekstgjenkjenning, gratis på telefonen).
    /// Lagres også når teksten er tom (bilde uten tekst), så den ikke leses om og om igjen.
    static func les(bilag: Int? = nil, vedlegg: Int? = nil, qos: DispatchQoS.QoSClass = .utility) async -> String? {
        if let t = lagret(bilag: bilag, vedlegg: vedlegg) { return t }
        guard let (data, type) = try? await API.fil(bilag: bilag, vedlegg: vedlegg) else {
            await MainActor.run { BilagTekstLager.mislyktes[url(bilag: bilag, vedlegg: vedlegg)?.lastPathComponent ?? ""] = Date() }
            return nil
        }
        let tekst = await Tolker.tekst(fra: data, type: type, qos: qos)
        lagre(tekst, bilag: bilag, vedlegg: vedlegg)
        return tekst
    }

    @MainActor private static var pagar = false
    /// Bilag der nedlastingen feilet: prøves ikke på nytt ved hver oppdatering, først etter en time
    /// (gjennomgang 21.12.2026: før ble de lastet ned og forsøkt igjen hver gang, i løkke)
    @MainActor static var mislyktes: [String: Date] = [:]
    @MainActor private static func nylig(bilag: Int?, vedlegg: Int?) -> Bool {
        guard let n = url(bilag: bilag, vedlegg: vedlegg)?.lastPathComponent, let t = mislyktes[n] else { return false }
        return Date().timeIntervalSince(t) < 3600
    }

    /// Ved utlogging: all lest bilagstekst
    @MainActor static func slettAlt() {
        try? FileManager.default.removeItem(at: mappe)
        mislyktes = [:]
    }

    /// Leser alle bilag som ikke er lest før, to om gangen, i bakgrunnen. Kalles når appen åpnes og etter hver oppdatering.
    @MainActor
    static func forhandsles(bilag: [Int], vedlegg: [Int]) async {
        guard !pagar else { return }
        pagar = true
        defer { pagar = false }
        // Om et bilag er lest fra før, ses på om fila finnes – i bakgrunnen, uten å lese innholdet (yt-regnskap-12:
        // før ble hele teksten i hver fil lest på hovedtråden etter hver henting)
        let kanB = bilag.filter { !nylig(bilag: $0, vedlegg: nil) }
        let kanV = vedlegg.filter { !nylig(bilag: nil, vedlegg: $0) }
        let m = mappe
        let ko: [(Int?, Int?)] = await Task.detached(priority: .utility) { () -> [(Int?, Int?)] in
            let fm = FileManager.default
            let b: [(Int?, Int?)] = kanB.filter { !fm.fileExists(atPath: m.appendingPathComponent("\($0).txt").path) }.map { ($0, nil) }
            let v: [(Int?, Int?)] = kanV.filter { !fm.fileExists(atPath: m.appendingPathComponent("v\($0).txt").path) }.map { (nil, $0) }
            return b + v
        }.value
        var i = 0
        while i < ko.count, !Task.isCancelled {
            let del = Array(ko[i..<min(i + 2, ko.count)])
            i += del.count
            await withTaskGroup(of: Void.self) { g in
                for (b, v) in del { g.addTask(priority: .utility) { _ = await BilagTekstLager.les(bilag: b, vedlegg: v) } }
            }
        }
    }
}

/// Lesbart navn på et vedlegg (Tor 11.12.2026: «Hadde vært fint å kunne se når tittelen er shit»).
/// Navnet KI-sjekken har laget (regnskap_vedlegg_navn) går først; ellers byttes maskinnavn ut med leverandør og dato.
enum VedleggNavn {
    static func lesbart(_ navn: String, pent: String?, leverandor: String?, dato: String?) -> String {
        if let p = pent?.trimmingCharacters(in: .whitespacesAndNewlines), !p.isEmpty { return p }
        // «Protokollutdrag FU-mÃ¸te» → «møte», og «Vs: Reiseregning» → «Reiseregning» (Tor 13.12.2026: logiske navn)
        var navn = navn
        if navn.contains("Ã"), let d = navn.data(using: .isoLatin1), let r = String(data: d, encoding: .utf8) { navn = r }
        while let r = navn.range(of: #"^\s*(vs|sv|fw|fwd|re|videresendt)\s*:\s*"#, options: [.regularExpression, .caseInsensitive]) {
            navn.removeSubrange(r)
        }
        guard erStygt(navn) else { return navn }
        let deler = [leverandor.map { "Bilag fra \($0)" } ?? "Bilag", dato.map { datoTekst($0) }].compactMap { $0 }
        return deler.joined(separator: " · ")
    }

    /// Maskinlagde filnavn: langt uten mellomrom, mange punktum, eller bare tall og koder
    static func erStygt(_ navn: String) -> Bool {
        let stamme = (navn as NSString).deletingPathExtension
        let ord = stamme.split(whereSeparator: { $0 == " " || $0 == "_" || $0 == "-" })
        if stamme.count > 28 && !stamme.contains(" ") { return true }
        if stamme.filter({ $0 == "." }).count >= 2 { return true }
        if ord.contains(where: { $0.count > 22 }) { return true }
        let bokstaver = stamme.filter(\.isLetter).count
        return stamme.count >= 8 && bokstaver * 3 < stamme.count
    }
}
