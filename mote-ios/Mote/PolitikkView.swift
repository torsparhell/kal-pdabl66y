import SwiftUI
import Observation
import UniformTypeIdentifiers
import PDFKit
import Felles

// MARK: - Politikk (Tor 14.12.2026, skisse godkjent: «ja bygg Politikk»)
// Artikler og innlegg Tor sender inn, og hans egen linje per tema. Brukes når han tar stilling i møtene:
// «Din politikk» dukker opp i saker som handler om temaet, og «Hjelp meg ta stilling» får linja og kildene med.
// Data: politikk_standpunkter (ett tema per rad) og politikk_kilder (én artikkel per rad, originalen i bøtta mote under politikk/).
// Nye kilder lagres med status «ny»; Claude lager sammendrag, punkter og tema i timekjøringen (abonnementet, ingen credits).

struct PolitikkTema: Codable, Identifiable, Hashable {
    var tema: String
    var id: String { tema }
    var beskrivelse: String?
    var min_linje: String?
    var sporsmal: [PolitikkSporsmal] = []
    var symbol: String?
    var rekkefolge: Int = 0
}

struct PolitikkSporsmal: Codable, Hashable {
    var sporsmal: String
    var fra: String?
    var svar: String?
}

struct PolitikkPunkt: Codable, Hashable {
    var punkt: String
    var tor: String?
}

struct PolitikkFakta: Codable, Hashable {
    var fakta: String
    var kilde: String?
}

struct PolitikkKilde: Codable, Identifiable, Hashable {
    let id: String
    var tema: [String] = []
    var tittel: String
    var forfatter: String?
    var medium: String?
    var publisert: String?
    var lenke: String?
    var min_holdning: String?
    var mine_ord: String?
    var mine_notater: String?
    var ingress: String?
    var sammendrag: String?
    var tekst_full: String?
    var fil_sti: String?
    var fil_mime: String?
    var fil_storrelse: Int?
    var punkter: [PolitikkPunkt] = []
    var fakta: [PolitikkFakta] = []
    var status: String = "ferdig"
    var opprettet: String?

    /// «Forfatter · Avis · 14.12.2026»
    var byline: String {
        var deler = [forfatter, medium].compactMap { $0 }.filter { !$0.isEmpty }
        if let p = publisert, let d = Dato.lesDag(p) { deler.append(d.formatted(.dateTime.day().month(.defaultDigits).year())) }
        return deler.joined(separator: " · ")
    }
    var holdning: Holdning? { min_holdning.flatMap(Holdning.init(rawValue:)) }
    var originalNavn: String {
        guard let sti = fil_sti else { return "Originalen" }
        let ext = (sti as NSString).pathExtension.lowercased()
        return ext == "pdf" ? "Originalen (PDF)" : "Originalen (bilde)"
    }
}

/// Tors holdning til en kilde, et punkt eller et spørsmål
enum Holdning: String, CaseIterable, Identifiable {
    case enig, delvis, usikker, uenig
    var id: String { rawValue }
    var navn: String {
        switch self { case .enig: "Enig"; case .delvis: "Delvis"; case .usikker: "Usikker"; case .uenig: "Uenig" }
    }
    var symbol: String {
        switch self {
        case .enig: "checkmark.circle.fill"
        case .delvis: "circle.lefthalf.filled"
        case .usikker: "questionmark.circle"
        case .uenig: "xmark.circle"
        }
    }
    var farge: Color {
        switch self { case .enig: .green; case .delvis: .indigo; case .usikker: .secondary; case .uenig: .orange }
    }
    /// «enig (helheten)» → .enig
    init?(tekst: String?) {
        guard let t = tekst?.lowercased() else { return nil }
        guard let h = Holdning.allCases.first(where: { t.hasPrefix($0.rawValue) }) else { return nil }
        self = h
    }
}

extension Dato {
    /// «2026-12-14» (date-kolonner)
    static func lesDag(_ s: String) -> Date? {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"
        return f.date(from: String(s.prefix(10)))
    }
}

/// Saken i et møte der et tema er oppe (fra databasefunksjonen politikk_saker)
struct PolitikkSak: Codable, Identifiable, Hashable {
    var sak_id: String
    var nr: String?
    var tittel: String
    var mote_id: String
    var mote_tittel: String
    var start: String?
    var mitt_standpunkt: String?
    /// Organet møtet hører til – vises på raden så vervene ikke blandes (feiljakt fl-mote-02)
    var organ: String?
    var id: String { sak_id }
    /// «Organ · møtetittel · dato». Organet gjentas ikke når møtetittelen alt sier det.
    var undertekst: String {
        let o = (organ ?? "").components(separatedBy: ",").first?.trimmingCharacters(in: .whitespaces) ?? ""
        let medOrgan = !o.isEmpty && !mote_tittel.localizedCaseInsensitiveContains(o)
        return [medOrgan ? o : nil, mote_tittel, Dato.kort(Dato.les(start))].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

// MARK: - Lageret

@MainActor @Observable
final class Politikk {
    static let shared = Politikk()
    var temaer: [PolitikkTema] = []
    var kilder: [PolitikkKilde] = []
    /// Banner øverst: hvilken tjeneste som feilet og feilen (designreglene: ingen popup)
    /// Setter du denne, vises den i det felles feilbanneret (tjeneste, feilkode-tekst, Prøv igjen) og logges i app_feil.
    var feil: String? {
        didSet {
            guard let f = feil else { return }
            let deler = f.components(separatedBy: ": ")
            let tjeneste = deler.count > 1 ? deler[0] : "Politikk"
            let melding = deler.count > 1 ? deler.dropFirst().joined(separator: ": ") : f
            Feilbanner.shared.vis(tjeneste: tjeneste, feil: nil, melding: melding, sted: "Politikk") { Task { await Politikk.shared.last() } }
        }
    }
    var laster = false
    private let api = API.shared
    private let json = JSONDecoder()

    func kilder(for tema: String) -> [PolitikkKilde] { kilder.filter { $0.tema.contains(tema) } }
    func kilde(_ id: String) -> PolitikkKilde? { kilder.first { $0.id == id } }
    func tema(_ navn: String) -> PolitikkTema? { temaer.first { $0.tema == navn } }

    /// Kolonnene i lista – uten tekst_full (hele artikkelteksten), som hentes først når kilden åpnes (feiljakt 16.12.2026)
    static let listeKolonner = "id,tema,tittel,forfatter,medium,publisert,lenke,min_holdning,mine_ord,mine_notater,ingress,sammendrag,fil_sti,fil_mime,fil_storrelse,punkter,fakta,status,opprettet"

    func last() async {
        laster = true
        defer { laster = false }
        await sendVentende()   // det som ble skrevet uten nett, først – ellers legger serverens gamle utgave seg over
        do {
            // limit gjør at API.select ikke legger til «order=id» (politikk_standpunkter har ingen id-kolonne)
            let t: [PolitikkTema] = try await api.select("politikk_standpunkter", [
                URLQueryItem(name: "order", value: "rekkefolge.asc,tema.asc"), URLQueryItem(name: "limit", value: "500")])
            // Uten limit henter API.select i sider på 1000, så ingen kilder forsvinner stille over 1000
            let k: [PolitikkKilde] = try await api.select("politikk_kilder", [
                URLQueryItem(name: "order", value: "opprettet.desc")], kolonner: Self.listeKolonner)
            let tekster = Dictionary(kilder.compactMap { g in g.tekst_full.map { (g.id, $0) } }, uniquingKeysWith: { a, _ in a })
            // Endringer som ikke har nådd serveren ennå, legges over serverens utgave (ellers var teksten Tor skrev borte)
            temaer = t.map { medVentende($0, tabell: "politikk_standpunkter", nokkel: $0.tema) }
            kilder = k.map { ny in
                var r = medVentende(ny, tabell: "politikk_kilder", nokkel: ny.id)
                if r.tekst_full == nil { r.tekst_full = tekster[ny.id] }
                return r
            }
            feil = nil
        } catch is CancellationError {
        } catch {
            if (error as? URLError)?.code != .cancelled { feil = "Supabase (politikk): \(Feiltekst.norsk(error))" }
        }
    }

    /// Hele artikkelteksten for én kilde – hentes når kilden åpnes, ikke for alle kildene i lista
    func hentTekst(_ id: String) async {
        struct Rad: Decodable { let tekst_full: String? }
        guard let d = try? await api.rest("GET", "politikk_kilder", query: [
                URLQueryItem(name: "select", value: "tekst_full"), URLQueryItem(name: "id", value: "eq.\(id)")]),
              let rad = (try? JSONDecoder().decode([Rad].self, from: d))?.first,
              let i = kilder.firstIndex(where: { $0.id == id }) else { return }
        if kilder[i].tekst_full != rad.tekst_full { kilder[i].tekst_full = rad.tekst_full }
    }

    // MARK: Endringer – lagres med en gang (autolagring), lokalt først
    // Går gjennom en kø på enheten, som Store.skriv (feiljakt 16.12.2026): uten nett blir endringen liggende og sendes
    // før neste henting. Den fjernes bare når den er lagret, eller når serveren avviser selve endringen (4xx).

    /// `basis`: teksten et fritekstfelt bygde på, så serveren fletter i stedet for å skrive over (som Store, 26.12.2026)
    private struct Ventende: Codable { var tabell: String; var kolonne: String; var nokkel: String; var felt: Data; var basis: [String: String]? = nil
        /// Kontoen endringen er gjort med. Sendes bare med den (29.12.2026).
        var konto: String? = nil
    }
    private static let venteNokkel = "mote-politikk-ventende"
    @ObservationIgnored private var ventende: [Ventende] = {
        guard let d = UserDefaults.standard.data(forKey: Politikk.venteNokkel) else { return [] }
        return (try? JSONDecoder().decode([Ventende].self, from: d)) ?? []
    }()
    @ObservationIgnored private var senderVentende = false
    /// Endringer gjort med en annen konto, som i Store
    @ObservationIgnored private var andresVentende: [Ventende] = []

    private func sorterKoen() {
        guard let konto = api.email else { return }
        let alle = andresVentende + ventende
        let andres = alle.filter { $0.konto != nil && $0.konto != konto }
        guard !andres.isEmpty || !andresVentende.isEmpty else { return }
        andresVentende = andres
        ventende = alle.filter { $0.konto == nil || $0.konto == konto }
        lagreVentende()
    }

    private func lagreVentende() {
        UserDefaults.standard.set(try? JSONEncoder().encode(andresVentende + ventende), forKey: Self.venteNokkel)
    }

    /// Legger endringen i køen (slått sammen med siste ventende endring for samme rad) og sender køen
    private func skriv(_ tabell: String, kolonne: String, _ nokkel: String, _ felt: [String: Any], basis: [String: String] = [:]) {
        if let i = ventende.lastIndex(where: { $0.tabell == tabell && $0.nokkel == nokkel }), !(i == 0 && senderVentende),
           var gamle = (try? JSONSerialization.jsonObject(with: ventende[i].felt)) as? [String: Any] {
            var b = ventende[i].basis ?? [:]
            for (k, v) in basis where gamle[k] == nil { b[k] = v }   // venter feltet alt usendt, gjelder den første basisen
            gamle.merge(felt) { _, ny in ny }
            guard let data = try? JSONSerialization.data(withJSONObject: gamle) else { return }
            ventende[i].felt = data
            ventende[i].basis = b.isEmpty ? nil : b
        } else {
            guard let data = try? JSONSerialization.data(withJSONObject: felt) else { return }
            ventende.append(Ventende(tabell: tabell, kolonne: kolonne, nokkel: nokkel, felt: data, basis: basis.isEmpty ? nil : basis, konto: api.email))
        }
        lagreVentende()
        Task { await sendVentende() }
    }

    /// Sender køen i rekkefølge. Stopper ved første feil som ikke skyldes selve endringen (nett, 401/408/429/5xx).
    func sendVentende() async {
        guard !senderVentende else { return }
        sorterKoen()
        guard !ventende.isEmpty else { return }
        senderVentende = true
        defer { senderVentende = false }
        while let e = ventende.first {
            do {
                // Fritekst flettes på serveren mot teksten den bygde på (mote_flett_tekst); resten lagres som før
                var felt = ((try? JSONSerialization.jsonObject(with: e.felt)) as? [String: Any]) ?? [:]
                var flettet: [(felt: String, sendt: String, svar: String)] = []
                for (k, b) in (e.basis ?? [:]).sorted(by: { $0.key < $1.key }) {
                    guard let ny = felt[k] as? String else { continue }
                    do {
                        if let svar = try await api.flett(e.tabell, id: e.nokkel, felt: k, basis: b, ny: ny) { flettet.append((k, ny, svar)) }
                        // Tomt svar er ikke «lagret» (som i Store)
                        else if try await !api.radenErBorte(e.tabell, kolonne: e.kolonne, id: e.nokkel) { throw IkkeLagret() }
                        felt[k] = nil
                    } catch APIError.http(404, _) {}   // funksjonen finnes ikke i databasen: lagres som før
                }
                if e.basis == nil {
                    _ = try await api.rest("PATCH", e.tabell, query: [URLQueryItem(name: e.kolonne, value: "eq.\(e.nokkel)")],
                                           body: e.felt, prefer: "return=minimal")
                } else if !felt.isEmpty {
                    _ = try await api.rest("PATCH", e.tabell, query: [URLQueryItem(name: e.kolonne, value: "eq.\(e.nokkel)")],
                                           body: try JSONSerialization.data(withJSONObject: felt), prefer: "return=minimal")
                }
                for f in flettet { taImotFlettet(e, f.felt, sendt: f.sendt, svar: f.svar) }
            } catch where Self.erAvvist(error) {
                feil = "Supabase (politikk): en endring ble ikke lagret – \(Feiltekst.norsk(error))"
            } catch { return }
            ventende.removeFirst(); lagreVentende()
        }
    }

    private static func erAvvist(_ e: Error) -> Bool {
        if case APIError.http(let kode, _) = e { return (400..<500).contains(kode) && ![401, 408, 429].contains(kode) }
        return false
    }

    /// Serveren flettet teksten med noe fra en annen enhet: vis den, men bare når ingenting nyere er skrevet her
    private func taImotFlettet(_ e: Ventende, _ felt: String, sendt: String, svar: String) {
        guard svar != sendt else { return }
        let nyere = ventende.dropFirst().contains { v in
            v.tabell == e.tabell && v.nokkel == e.nokkel && ((try? JSONSerialization.jsonObject(with: v.felt)) as? [String: Any])?[felt] != nil
        }
        guard !nyere else { return }
        if e.tabell == "politikk_standpunkter", let i = temaer.firstIndex(where: { $0.tema == e.nokkel }) {
            if felt == "min_linje", (temaer[i].min_linje ?? "") == sendt { temaer[i].min_linje = svar }
        } else if e.tabell == "politikk_kilder", let i = kilder.firstIndex(where: { $0.id == e.nokkel }) {
            if felt == "mine_ord", (kilder[i].mine_ord ?? "") == sendt { kilder[i].mine_ord = svar }
            if felt == "mine_notater", (kilder[i].mine_notater ?? "") == sendt { kilder[i].mine_notater = svar }
        }
    }

    /// Raden fra serveren med feltene som fortsatt venter i køen lagt over
    private func medVentende<T: Codable>(_ rad: T, tabell: String, nokkel: String) -> T {
        let egne = ventende.filter { $0.tabell == tabell && $0.nokkel == nokkel }
        guard !egne.isEmpty, let d = try? JSONEncoder().encode(rad),
              var obj = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] else { return rad }
        for v in egne {
            if let f = (try? JSONSerialization.jsonObject(with: v.felt)) as? [String: Any] { obj.merge(f) { _, ny in ny } }
        }
        guard let ny = try? JSONSerialization.data(withJSONObject: obj),
              let r = try? JSONDecoder().decode(T.self, from: ny) else { return rad }
        return r
    }

    func oppdaterKilde(_ id: String, _ felt: [String: Any], lokalt: (inout PolitikkKilde) -> Void) {
        var basis: [String: String] = [:]
        if let i = kilder.firstIndex(where: { $0.id == id }) {
            for k in ["mine_ord", "mine_notater"] where felt[k] is String {
                let for_ = (k == "mine_ord" ? kilder[i].mine_ord : kilder[i].mine_notater) ?? ""
                basis[k] = Flettegrunnlag.ta(Store.fletteNokkel("politikk_kilder", id, k), appenHar: for_) ?? for_
            }
            lokalt(&kilder[i])
        }
        skriv("politikk_kilder", kolonne: "id", id, felt, basis: basis)
    }

    func oppdaterTema(_ navn: String, _ felt: [String: Any], lokalt: (inout PolitikkTema) -> Void) {
        var basis: [String: String] = [:]
        if let i = temaer.firstIndex(where: { $0.tema == navn }) {
            if felt["min_linje"] is String {
                let for_ = temaer[i].min_linje ?? ""
                basis["min_linje"] = Flettegrunnlag.ta(Store.fletteNokkel("politikk_standpunkter", navn, "min_linje"), appenHar: for_) ?? for_
            }
            lokalt(&temaer[i])
        }
        skriv("politikk_standpunkter", kolonne: "tema", navn, felt, basis: basis)
    }

    func settHoldning(_ k: PolitikkKilde, _ h: Holdning?) {
        oppdaterKilde(k.id, ["min_holdning": h?.rawValue ?? NSNull()]) { $0.min_holdning = h?.rawValue }
    }

    func settPunkt(_ k: PolitikkKilde, indeks: Int, _ h: Holdning?) {
        var p = k.punkter
        guard p.indices.contains(indeks) else { return }
        p[indeks].tor = h?.rawValue
        let felt = p.map { pk -> [String: Any] in ["punkt": pk.punkt, "tor": pk.tor ?? NSNull()] }
        oppdaterKilde(k.id, ["punkter": felt]) { $0.punkter = p }
    }

    func settSvar(_ t: PolitikkTema, indeks: Int, _ h: Holdning?) {
        var s = t.sporsmal
        guard s.indices.contains(indeks) else { return }
        s[indeks].svar = h?.rawValue
        let felt = s.map { q -> [String: Any] in ["sporsmal": q.sporsmal, "fra": q.fra ?? NSNull(), "svar": q.svar ?? NSNull()] }
        oppdaterTema(t.tema, ["sporsmal": felt, "oppdatert": Dato.skriv(.now)]) { $0.sporsmal = s }
    }

    func settTemaer(_ k: PolitikkKilde, _ tema: [String]) {
        oppdaterKilde(k.id, ["tema": tema]) { $0.tema = tema }
    }

    func nyttTema(_ navn: String) async {
        let n = navn.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty, tema(n) == nil else { return }
        do {
            try await api.insert("politikk_standpunkter", ["tema": n, "rekkefolge": (temaer.map(\.rekkefolge).max() ?? 0) + 1])
            await last()
        } catch { feil = "Supabase (politikk): temaet ble ikke laget – \(Feiltekst.norsk(error))" }
    }

    /// Temaene en møtesak handler om (databasefunksjonen politikk_for_sak sjekker søkeordene mot saken)
    func temaer(forSak sakId: String) async -> [PolitikkTema] {
        guard let b = try? JSONSerialization.data(withJSONObject: ["p_sak": sakId]),
              let d = try? await api.rest("POST", "rpc/politikk_for_sak", body: b) else { return [] }
        return (try? json.decode([PolitikkTema].self, from: d)) ?? []
    }

    /// Møtesakene et tema har vært oppe i
    func saker(forTema tema: String) async -> [PolitikkSak] {
        guard let b = try? JSONSerialization.data(withJSONObject: ["p_tema": tema]),
              let d = try? await api.rest("POST", "rpc/politikk_saker", body: b) else { return [] }
        return (try? json.decode([PolitikkSak].self, from: d)) ?? []
    }

    // MARK: Ny kilde

    /// Lagrer en ny kilde: originalen (bilder krympet på enheten) i bøtta mote under politikk/, teksten lest av på enheten.
    /// Claude lager tittel, sammendrag, punkter og tema i timekjøringen.
    /// `id` er den samme for alle forsøk fra samme ark: fikk første forsøk tidsavbrudd, men serveren fikk det med seg,
    /// blir det ikke to like kilder (gk-mote-1-17).
    func leggTil(id: String, lenke: String?, fil: URL?, skannetTekst: String?, holdning: Holdning?, mineOrd: String) async throws {
        var rad: [String: Any] = ["id": id, "status": "ny"]
        var tittel = "Ny kilde"
        if let l = lenke?.trimmingCharacters(in: .whitespacesAndNewlines), !l.isEmpty {
            rad["lenke"] = l
            if let host = URL(string: l)?.host() { tittel = "Artikkel fra \(host.replacingOccurrences(of: "www.", with: ""))" }
        }
        if let fil {
            let opp = try await lastOppOriginal(fil, kildeId: id)
            rad["fil_sti"] = opp.sti; rad["fil_mime"] = opp.mime; rad["fil_storrelse"] = opp.storrelse
            // En skannet PDF gir "" (ikke nil) fra PDFKit – bruk da teksten fra skanningen (feiljakt 2026-12-16)
            if let t = [opp.tekst, skannetTekst].compactMap({ $0 }).first(where: { !$0.isEmpty }) { rad["tekst_full"] = t }
            tittel = opp.tittel ?? fil.deletingPathExtension().lastPathComponent
        }
        rad["tittel"] = tittel
        if let holdning { rad["min_holdning"] = holdning.rawValue }
        let ord = mineOrd.trimmingCharacters(in: .whitespacesAndNewlines)
        if !ord.isEmpty { rad["mine_ord"] = ord }
        try await api.insertEnGang("politikk_kilder", rad)
        await last()
    }

    /// Legger originalen til en kilde som mangler den (f.eks. artikkelen fra 14.12.2026)
    func leggTilOriginal(_ k: PolitikkKilde, fil: URL) async throws {
        let opp = try await lastOppOriginal(fil, kildeId: k.id)
        try await api.update("politikk_kilder", id: k.id, ["fil_sti": opp.sti, "fil_mime": opp.mime, "fil_storrelse": opp.storrelse], stamp: false)
        // Teksten fra PDF-en bare når kilden ikke har tekst fra før – sjekket på serveren, siden lista ikke har teksten
        if let t = opp.tekst, !t.isEmpty {
            _ = try await api.rest("PATCH", "politikk_kilder", query: [
                URLQueryItem(name: "id", value: "eq.\(k.id)"), URLQueryItem(name: "or", value: "(tekst_full.is.null,tekst_full.eq.)")],
                body: try JSONSerialization.data(withJSONObject: ["tekst_full": t]), prefer: "return=minimal")
        }
        await last()
        await hentTekst(k.id)
    }

    private struct Opplastet { let sti: String; let mime: String; let storrelse: Int; let tekst: String?; let tittel: String? }

    private func lastOppOriginal(_ fil: URL, kildeId: String) async throws -> Opplastet {
        // Lesing, krymping og PDF-tekst skjer utenfor hovedtråden, så arket ikke står stille ved lange PDF-er
        // (feiljakt 2026-12-22-yt-mote-9, samme grep som Store.lastOpp)
        let (data, navn, mime, tekst, tittel) = try await Task.detached(priority: .userInitiated) { () throws -> (Data, String, String, String?, String?) in
            let tilgang = fil.startAccessingSecurityScopedResource()
            defer { if tilgang { fil.stopAccessingSecurityScopedResource() } }
            var data = try Data(contentsOf: fil)
            let type = UTType(filenameExtension: fil.pathExtension)
            var navn = fil.lastPathComponent
            var mime = type?.preferredMIMEType ?? "application/octet-stream"
            var tekst: String?
            var tittel: String?
            if type?.conforms(to: .image) == true {
                // Bilder er bare illustrasjon (Tor 14.12.2026): høyst 1600 px, JPEG – teksten rundt beholdes uendret
                if let liten = Komprimering.bilde(data) {
                    data = liten
                    navn = fil.deletingPathExtension().lastPathComponent + ".jpg"
                    mime = "image/jpeg"
                }
            } else if type?.conforms(to: .pdf) == true, let pdf = PDFDocument(data: data) {
                tekst = pdf.string
                tittel = (pdf.documentAttributes?[PDFDocumentAttribute.titleAttribute] as? String).flatMap { $0.isEmpty ? nil : $0 }
            }
            return (data, navn, mime, tekst, tittel)
        }.value
        let trygt = navn.replacingOccurrences(of: "[^A-Za-z0-9._ -]", with: "_", options: .regularExpression)
        let sti = "politikk/\(kildeId)/\(trygt)"
        do {
            _ = try await api.raw("storage/v1/object/mote/\(sti)", body: data, contentType: mime, timeout: 300)
        } catch APIError.http(let kode, let svar) where (kode == 400 || kode == 409) && (svar.contains("exists") || svar.contains("Duplicate")) {
            // Fila ligger der fra et forsøk som fikk tidsavbrudd (samme kilde-id) – bruk den (gk-mote-1-17)
        }
        return Opplastet(sti: sti, mime: mime, storrelse: data.count, tekst: tekst, tittel: tittel)
    }
}

// MARK: - Fanen

enum PolitikkRute: Hashable {
    case tema(String)
    case kilde(String)
}

struct PolitikkView: View {
    @State private var p = Politikk.shared
    @State private var nyKilde = false
    @State private var nyttTema = false

    var body: some View {
        NavigationStack {
            List {
                Section("Temaene dine") {
                    ForEach(p.temaer) { t in
                        NavigationLink(value: PolitikkRute.tema(t.tema)) {
                            TemaRad(tema: t, antallKilder: p.kilder(for: t.tema).count)
                        }
                    }
                    Button("Nytt tema", systemImage: "plus.circle") { nyttTema = true }
                }
                if !p.kilder.isEmpty {
                    Section("Sist lagt inn") {
                        ForEach(p.kilder.prefix(10)) { k in
                            NavigationLink(value: PolitikkRute.kilde(k.id)) { KildeRad(kilde: k) }
                        }
                    }
                }
                if p.temaer.isEmpty && p.kilder.isEmpty && !p.laster && p.feil == nil {
                    ContentUnavailableView("Send inn din første artikkel", systemImage: "flag",
                                           description: Text("Trykk Ny kilde. Claude leser den og legger den under riktig tema."))
                }
            }
            .navigationTitle("Politikk")
            .navigationDestination(for: PolitikkRute.self) { r in
                switch r {
                case .tema(let t): TemaView(temaNavn: t)
                case .kilde(let id): KildeView(kildeId: id)
                }
            }
            .toolbar {
                ToolbarItem(placement: .nede) {
                    Button("Ny kilde", systemImage: "plus") { nyKilde = true }
                        .buttonStyle(.borderedProminent)
                }
            }
            .refreshable { await p.last() }
            .task { await p.last() }
            .sheet(isPresented: $nyKilde) { NyKildeArk() }
            .sheet(isPresented: $nyttTema) { NyttTemaArk() }
        }
    }
}

struct TemaRad: View {
    let tema: PolitikkTema
    let antallKilder: Int
    private var apne: Int { tema.sporsmal.filter { $0.svar == nil }.count }
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: tema.symbol ?? "flag")
                .foregroundStyle(.tint).frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(tema.tema).font(.body.weight(.semibold))
                if let l = tema.min_linje, !l.isEmpty {
                    Text(l).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
                }
                Text(undertekst).font(.footnote).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
    private var undertekst: String {
        var d = [antallKilder == 0 ? "Ingen kilder ennå" : antallKilder == 1 ? "1 kilde" : "\(antallKilder) kilder"]
        if apne > 0 { d.append(apne == 1 ? "1 spørsmål å ta stilling til" : "\(apne) spørsmål å ta stilling til") }
        return d.joined(separator: " · ")
    }
}

struct KildeRad: View {
    let kilde: PolitikkKilde
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: kilde.holdning?.symbol ?? "circle.dashed")
                .foregroundStyle(kilde.holdning?.farge ?? .secondary).frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                // Hele tittelen – aldri kuttet (Tor 11.12.2026)
                Text(kilde.tittel).font(.body.weight(.medium)).fixedSize(horizontal: false, vertical: true)
                Text([kilde.holdning?.navn, kilde.byline.isEmpty ? nil : kilde.byline,
                      kilde.status == "ny" ? "Claude leser den snart" : nil].compactMap { $0 }.joined(separator: " · "))
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Fire korte knapper på rad (som standpunktet i saken): trykk for å velge, trykk igjen for å fjerne
struct HoldningValg: View {
    let valgt: Holdning?
    let velg: (Holdning?) -> Void
    var body: some View {
        // Alle fire på én rad når det er plass, ellers to og to – teksten kuttes aldri
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                ForEach(Holdning.allCases) { h in knapp(h) }
            }
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    ForEach(Array(Holdning.allCases.prefix(2))) { h in knapp(h) }
                }
                HStack(spacing: 8) {
                    ForEach(Array(Holdning.allCases.dropFirst(2))) { h in knapp(h) }
                }
            }
        }
        .sensoryFeedback(.selection, trigger: valgt)
    }

    @ViewBuilder private func knapp(_ h: Holdning) -> some View {
        if valgt == h {
            Button { velg(nil) } label: { Text(h.navn).fixedSize() }
                .buttonStyle(.borderedProminent)
                .accessibilityValue("Valgt")
        } else {
            Button { velg(h) } label: { Text(h.navn).fixedSize() }
                .buttonStyle(.bordered)
        }
    }
}

// MARK: - Temaet

struct TemaView: View {
    let temaNavn: String
    @State private var p = Politikk.shared
    @Environment(Store.self) private var store
    @State private var linje = ""
    @State private var saker: [PolitikkSak] = []
    @State private var ki = false

    private var tema: PolitikkTema? { p.tema(temaNavn) }

    var body: some View {
        List {
            Section {
                NotatFelt("Skriv hva du mener om \(temaNavn)", tekst: $linje, minLinjer: 4)
                    .disabled(tema == nil)   // ikke hentet ennå: da vet vi ikke hva som står der fra før
                    .onChange(of: linje) { _, ny in
                        store.lagreSnart("politikk-\(temaNavn)") {
                            guard let t = Politikk.shared.tema(temaNavn), ny != (t.min_linje ?? "") else { return }
                            Politikk.shared.oppdaterTema(temaNavn, ["min_linje": ny, "oppdatert": Dato.skriv(.now)]) { $0.min_linje = ny }
                        }
                    }
                Button("Hjelp meg forme linja", systemImage: "sparkles") { ki = true }
            } header: { Text("Din linje") }

            if let t = tema, !t.sporsmal.isEmpty {
                Section {
                    ForEach(Array(t.sporsmal.enumerated()), id: \.offset) { i, q in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(q.sporsmal).fixedSize(horizontal: false, vertical: true)
                            if q.fra == "claude" {
                                Text("Spørsmål fra Claude").font(.caption).foregroundStyle(.secondary)
                            }
                            HoldningValg(valgt: Holdning(tekst: q.svar)) { p.settSvar(t, indeks: i, $0) }
                        }
                        .padding(.vertical, 2)
                    }
                } header: { Text("Ta stilling til (\(t.sporsmal.filter { $0.svar == nil }.count))") }
            }

            Section {
                let kk = p.kilder(for: temaNavn)
                ForEach(kk) { k in NavigationLink(value: PolitikkRute.kilde(k.id)) { KildeRad(kilde: k) } }
                if kk.isEmpty { Text("Ingen kilder ennå. Trykk Ny kilde på Politikk-siden.").foregroundStyle(.secondary) }
            } header: { Text("Kilder (\(p.kilder(for: temaNavn).count))") }

            Section {
                ForEach(saker) { s in
                    NavigationLink { SakFraPolitikk(sak: s) } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text([s.nr.map { "Sak \($0)" }, s.tittel].compactMap { $0 }.joined(separator: " "))
                                .font(.body.weight(.medium)).fixedSize(horizontal: false, vertical: true)
                            Text(s.undertekst).font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                }
                if saker.isEmpty { Text("Ingen møtesaker om \(temaNavn) ennå.").foregroundStyle(.secondary) }
            } header: { Text("Brukt i møter (\(saker.count))") }
        }
        .navigationTitle(temaNavn)
        .innebygdTittel()
        .scrollDismissesKeyboard(.interactively)
        .folgServer(tema?.min_linje ?? "", tekst: $linje, nokkel: Store.fletteNokkel("politikk_standpunkter", temaNavn, "min_linje"))
        .task {
            // Åpnet fra «Din politikk» i en sak uten at Politikk-fanen har vært åpen: temaene er ikke hentet. Før sto linja tom,
            // og skrev Tor noe der, erstattet det hele linja hans (kontroll 2026-12-22-ko-mote-20).
            if tema == nil { await p.last() }
            linje = tema?.min_linje ?? ""
            saker = await p.saker(forTema: temaNavn)
        }
        .onDisappear { store.lagreNa("politikk-\(temaNavn)") }
        .refreshable { await p.last(); saker = await p.saker(forTema: temaNavn) }
        .sheet(isPresented: $ki) {
            KIArk(moteId: nil, sakId: nil, tema: temaNavn, tittel: "Din linje om \(temaNavn)", forslag: [
                "Hjelp meg å skrive linja mi om \(temaNavn) ut fra kildene jeg har vært enig i",
                "Hva er de sterkeste motargumentene mot linja mi?",
                "Hvor er linja mi uklar eller selvmotsigende?",
                "Hvordan passer linja mi med det vi har vedtatt i møtene?",
            ], startSporsmal: nil).environment(store)
        }
    }
}

/// Åpner en sak fra Politikk: henter møtet først, så SakView finner saken
struct SakFraPolitikk: View {
    @Environment(Store.self) private var store
    let sak: PolitikkSak
    @State private var klar = false
    var body: some View {
        Group {
            if klar { SakView(sakId: sak.sak_id) }
            else { ProgressView("Henter saken") }
        }
        .task {
            if store.sak(sak.sak_id) == nil { await store.lastMote(sak.mote_id) }
            klar = true
        }
    }
}

// MARK: - Kilden

struct KildeView: View {
    let kildeId: String
    @State private var p = Politikk.shared
    @Environment(Store.self) private var store
    @State private var mineOrd = ""
    @State private var notater = ""
    @State private var velgOriginal = false
    @State private var lasterOpp = false

    private var k: PolitikkKilde? { p.kilde(kildeId) }

    var body: some View {
        List {
            if let k {
                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(k.tittel).font(.title3.bold()).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                        if let i = k.ingress, !i.isEmpty { Text(i).italic().foregroundStyle(.secondary) }
                        if !k.byline.isEmpty { Text(k.byline).font(.footnote).foregroundStyle(.secondary) }
                    }
                    if k.status == "ny" {
                        Label("Claude leser kilden i neste timekjøring og lager sammendrag, punkter og tema.", systemImage: "hourglass")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }

                Section {
                    HoldningValg(valgt: k.holdning) { p.settHoldning(k, $0) }
                } header: { Text("Din holdning") }

                Section {
                    NotatFelt("Hva du tenker om den", tekst: $mineOrd, minLinjer: 2)
                        .onChange(of: mineOrd) { _, ny in lagre("mine_ord", ny) { $0.mine_ord = ny } }
                } header: { Text("Mine ord") }

                Section {
                    NotatFelt("Notater, f.eks. hvem som står bak", tekst: $notater, minLinjer: 2)
                        .onChange(of: notater) { _, ny in lagre("mine_notater", ny) { $0.mine_notater = ny } }
                } header: { Text("Mine notater") }

                if let s = k.sammendrag, !s.isEmpty {
                    Section("Kort fortalt") { OppdeltTekst(tekst: s) }
                }

                if !k.punkter.isEmpty {
                    Section {
                        ForEach(Array(k.punkter.enumerated()), id: \.offset) { i, pk in
                            let h = Holdning(tekst: pk.tor)
                            Menu {
                                ForEach(Holdning.allCases) { v in
                                    Button(v.navn, systemImage: v.symbol) { p.settPunkt(k, indeks: i, v) }
                                }
                                Button("Ikke sagt", systemImage: "circle.dashed") { p.settPunkt(k, indeks: i, nil) }
                            } label: {
                                HStack(alignment: .top, spacing: 12) {
                                    Image(systemName: h?.symbol ?? "circle.dashed").foregroundStyle(h?.farge ?? .secondary).frame(width: 28)
                                    Text(pk.punkt).foregroundStyle(Color.primary).multilineTextAlignment(.leading)
                                        .fixedSize(horizontal: false, vertical: true)
                                    Spacer(minLength: 0)
                                }
                            }
                            .accessibilityValue(h?.navn ?? "Ikke sagt")
                        }
                    } header: { Text("Punktene") } footer: { Text("Trykk på et punkt for å si hva du mener om akkurat det.") }
                }

                if !k.fakta.isEmpty {
                    Section("Verdt å vite") {
                        ForEach(k.fakta, id: \.self) { f in
                            Label {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(f.fakta).fixedSize(horizontal: false, vertical: true)
                                    if let kk = f.kilde { Text(kk).font(.caption).foregroundStyle(.secondary) }
                                }
                            } icon: { Image(systemName: "info.circle").foregroundStyle(.tint) }
                        }
                    }
                }

                Section {
                    if let t = k.tekst_full, !t.isEmpty {
                        NavigationLink { HeleTekstenView(tittel: k.tittel, tekst: t) } label: {
                            Label("Hele teksten", systemImage: "doc.plaintext")
                        }
                    }
                    if let sti = k.fil_sti {
                        OriginalKnapp(kildeId: k.id, sti: sti, navn: k.originalNavn)
                    } else {
                        Button(lasterOpp ? "Laster opp originalen" : "Legg til originalen", systemImage: "paperclip") { velgOriginal = true }
                            .disabled(lasterOpp)
                    }
                    if let l = k.lenke, let u = URL(string: l) {
                        Link(destination: u) { Label("Åpne artikkelen på nett", systemImage: "safari") }
                    }
                }

                Section {
                    ForEach(p.temaer) { t in
                        Button {
                            var ny = k.tema
                            if let i = ny.firstIndex(of: t.tema) { ny.remove(at: i) } else { ny.append(t.tema) }
                            p.settTemaer(k, ny)
                        } label: {
                            HStack {
                                Text(t.tema).foregroundStyle(Color.primary)
                                Spacer()
                                if k.tema.contains(t.tema) { Image(systemName: "checkmark").foregroundStyle(.tint) }
                            }
                        }
                    }
                } header: { Text("Tema") }
            } else {
                ContentUnavailableView("Fant ikke kilden", systemImage: "questionmark.folder")
            }
        }
        .navigationTitle("Kilde")
        .innebygdTittel()
        .scrollDismissesKeyboard(.interactively)
        .folgServer(k?.mine_ord ?? "", tekst: $mineOrd, nokkel: Store.fletteNokkel("politikk_kilder", kildeId, "mine_ord"))
        .folgServer(k?.mine_notater ?? "", tekst: $notater, nokkel: Store.fletteNokkel("politikk_kilder", kildeId, "mine_notater"))
        .task {
            mineOrd = k?.mine_ord ?? ""
            notater = k?.mine_notater ?? ""
            await p.hentTekst(kildeId)   // hele teksten hentes først her, ikke for alle kildene i lista
        }
        .onDisappear {
            store.lagreNa("politikk-kilde-\(kildeId)-mine_ord")
            store.lagreNa("politikk-kilde-\(kildeId)-mine_notater")
        }
        .refreshable { await p.last() }
        .fileImporter(isPresented: $velgOriginal, allowedContentTypes: [.pdf, .image]) { res in
            guard case .success(let fil) = res, let k else { return }
            Task {
                lasterOpp = true
                defer { lasterOpp = false }
                do { try await p.leggTilOriginal(k, fil: fil) }
                catch { p.feil = "Supabase (lagring): originalen ble ikke lastet opp – \(Feiltekst.norsk(error))" }
            }
        }
    }

    private func lagre(_ felt: String, _ verdi: String, _ lokalt: @escaping (inout PolitikkKilde) -> Void) {
        let id = kildeId
        store.lagreSnart("politikk-kilde-\(id)-\(felt)") {
            // Bare når Tor har skrevet noe – ikke når feltet fylles ved åpning eller fra en annen enhet (kontroll 2026-12-22-ko-mote-12)
            guard let k = Politikk.shared.kilde(id), verdi != ((felt == "mine_ord" ? k.mine_ord : k.mine_notater) ?? "") else { return }
            Politikk.shared.oppdaterKilde(id, [felt: verdi], lokalt: lokalt)
        }
    }
}

/// Åpner originalen (PDF/bilde) i Kvikkvisning – samme henting og lagring som dokumentene i møtene (Store.apneFil)
struct OriginalKnapp: View {
    @Environment(Store.self) private var store
    let kildeId: String
    let sti: String
    let navn: String
    @State private var forhand: URL?
    @State private var henter = false
    @State private var feil: String?

    var body: some View {
        Button {
            guard !henter else { return }
            Task {
                henter = true
                defer { henter = false }
                do {
                    forhand = try await store.apneFil(sti: sti, filnavn: (sti as NSString).lastPathComponent, mappe: "politikk-\(kildeId)")
                    feil = nil
                } catch { feil = "Supabase (lagring): \(Feiltekst.norsk(error))" }
            }
        } label: {
            HStack {
                Label(navn, systemImage: sti.lowercased().hasSuffix(".pdf") ? "doc.richtext" : "photo")
                Spacer()
                if henter { ProgressView() }
            }
        }
        .quickLookPreview($forhand)
        if let feil { Text(feil).font(.footnote).foregroundStyle(.secondary) }
    }
}

struct HeleTekstenView: View {
    let tittel: String
    let tekst: String
    var body: some View {
        ScrollView {
            MarkdownTekst(tekst: tekst)
                .textSelection(.enabled)
                .frame(maxWidth: 680, alignment: .leading)
                .padding()
        }
        .navigationTitle("Hele teksten")
        .innebygdTittel()
    }
}

// MARK: - Ny kilde

struct NyKildeArk: View {
    @Environment(\.dismiss) private var lukk
    @State private var lenke = ""
    @State private var fil: URL?
    @State private var skannetTekst: String?
    @State private var holdning: Holdning?
    @State private var mineOrd = ""
    @State private var velgFil = false
    @State private var skann = false
    @State private var sender = false
    @State private var feil: String?
    /// Samme id for alle forsøk fra dette arket (gk-mote-1-17)
    @State private var forsokId = UUID().uuidString.lowercased()

    private var kanLeggeTil: Bool { !lenke.trimmingCharacters(in: .whitespaces).isEmpty || fil != nil }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Lim inn lenke", text: $lenke)
                        .autocorrectionDisabled()
                        #if os(iOS)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        #endif
                    if let fil {
                        Label(fil.lastPathComponent, systemImage: "doc")
                    }
                    Button(fil == nil ? "Velg fil (PDF eller bilde)" : "Velg en annen fil", systemImage: "folder") { velgFil = true }
                    #if os(iOS)
                    if DokumentSkanner.kanSkanne {
                        Button("Skann papir", systemImage: "doc.viewfinder") { skann = true }
                    }
                    #endif
                } header: { Text("Hva") }

                Section {
                    HoldningValg(valgt: holdning) { holdning = $0 }
                    TextField("Hva tenker du? Skriv eller snakk det inn", text: $mineOrd, axis: .vertical)
                        .lineLimit(2...6)
                } header: { Text("Hva mener du?") } footer: {
                    Text("Teksten leses av på telefonen, og bilder krympes. Claude lager sammendrag, punkter og tema i timekjøringen.")
                }

                if let feil { Section { Label(feil, systemImage: "exclamationmark.triangle").foregroundStyle(.orange) } }
            }
            .navigationTitle("Ny kilde")
            .innebygdTittel()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Avbryt") { lukk() } }
                ToolbarItem(placement: .confirmationAction) {
                    if sender { ProgressView() } else {
                        Button("Legg til") { Task { await leggTil() } }.disabled(!kanLeggeTil)
                    }
                }
            }
            .fileImporter(isPresented: $velgFil, allowedContentTypes: [.pdf, .image]) { res in
                if case .success(let f) = res { fil = f; skannetTekst = nil }
            }
            #if os(iOS)
            .fullScreenCover(isPresented: $skann) {
                DokumentSkanner { skanning in
                    skann = false
                    guard let skanning else { return }
                    Task {
                        if let r = await skanning.lagPDFogTekst() { fil = r.fil; skannetTekst = r.tekst }
                    }
                }
                .ignoresSafeArea()
            }
            #endif
        }
        // Et sveip ned mister ikke det han har skrevet – bare «Avbryt» forkaster (som i Almanakk og Hjem)
        .interactiveDismissDisabled(kanLeggeTil || !mineOrd.isEmpty || sender)
        .macArk()
    }

    private func leggTil() async {
        sender = true
        defer { sender = false }
        do {
            try await Politikk.shared.leggTil(id: forsokId, lenke: lenke, fil: fil, skannetTekst: skannetTekst, holdning: holdning, mineOrd: mineOrd)
            lukk()
        } catch {
            feil = "Kilden ble ikke lagret. \(Feiltekst.norsk(error))"
        }
    }
}

struct NyttTemaArk: View {
    @Environment(\.dismiss) private var lukk
    @State private var navn = ""
    @State private var lager = false   // sperre mot dobbelttrykk (feiljakt 2026-12-16)
    var body: some View {
        NavigationStack {
            Form {
                TextField("For eksempel Jernbanepolitikk", text: $navn)
            }
            .navigationTitle("Nytt tema")
            .innebygdTittel()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Avbryt") { lukk() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Lag temaet") { lager = true; Task { await Politikk.shared.nyttTema(navn); lukk() } }
                        .disabled(lager || navn.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .presentationDetents([.medium])
        .interactiveDismissDisabled(!navn.isEmpty)
        .macArk()
    }
}

// MARK: - I saken

/// «Din politikk» i en møtesak: temaene saken handler om, med linja di (skisse 5, 14.12.2026)
struct DinPolitikkSeksjon: View {
    let sakId: String
    @State private var temaer: [PolitikkTema] = []
    var body: some View {
        Group {
            if !temaer.isEmpty {
                Section {
                    ForEach(temaer) { t in
                        NavigationLink { TemaView(temaNavn: t.tema) } label: {
                            Label {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(t.tema).font(.body.weight(.semibold))
                                    Text(t.min_linje.flatMap { $0.isEmpty ? nil : "Din linje: \($0)" } ?? "Du har ikke skrevet linja di ennå.")
                                        .font(.subheadline).foregroundStyle(.secondary).lineLimit(3)
                                }
                            } icon: { Image(systemName: "flag").foregroundStyle(.tint) }
                        }
                    }
                } header: { Text("Din politikk") } footer: { Text("«Hjelp meg ta stilling» bruker dette.") }
            }
        }
        .task(id: sakId) { temaer = await Politikk.shared.temaer(forSak: sakId) }
    }
}

#if os(macOS)
/// Mac (Klassisk og Magasin): «Din politikk» som blokk i den åpne saken. Knappen åpner Politikk-fanen.
struct DinPolitikkBlokk: View {
    let sakId: String
    @State private var temaer: [PolitikkTema] = []
    var body: some View {
        Group {
            if !temaer.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Din politikk").font(.caption.weight(.semibold)).foregroundStyle(.secondary).textCase(.uppercase)
                    ForEach(temaer) { t in
                        VStack(alignment: .leading, spacing: 2) {
                            Label(t.tema, systemImage: t.symbol ?? "flag").font(.body.weight(.semibold)).foregroundStyle(.tint)
                            Text(t.min_linje.flatMap { $0.isEmpty ? nil : $0 } ?? "Du har ikke skrevet linja di ennå.")
                                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                        }
                    }
                    Button("Åpne i Politikk", systemImage: "flag") {
                        NotificationCenter.default.post(name: .visFane, object: "politikk")
                    }
                    .buttonStyle(.link)
                }
            }
        }
        .task(id: sakId) { temaer = await Politikk.shared.temaer(forSak: sakId) }
    }
}
#endif
