import Foundation
import WebKit

/// EHF-fakturaer som skal videre til andre (Tor 5.12.2026): Fiken varsler «Mottatt EHF-faktura fra X» til
/// kasserer-adressen. For leverandører i tabellen `brev_ehf_regler` (f.eks. en strømleverandør → kassereren
/// som betaler den) henter Brev PDF-en Fiken alt har laget av EHF-en, foreslår å sende den til mottakeren,
/// og flytter EHF-en til papirkurven i Fiken når e-posten er sendt. Ingenting sendes før Tor trykker.
///
/// Kallene går til Fikens egne nettside-kall (fiken.no/data/…, uoffisielt – se ctx «dok-fiken-web»), gjort inne i
/// en skjult nettvisning på fiken.no med Tors vanlige Fiken-innlogging (samme lagring som nettleseren i Brev).
/// Gratis: ingen KI, ingen konvertering – Fiken har allerede PDF-en (innholdsPdf).
///   Liste:  GET  /data/foretak/<foretak>/ehf/inn?tilstander=NY&tilstander=LEST
///   PDF:    GET  /filer/<uuid>
///   Slett:  POST /data/foretak/<foretak>/ehf/<id>?cmd=slett   (til papirkurven i EHF-oversikten, kan hentes tilbake der)
struct EHFRegel: Decodable, Hashable, Sendable {
    let leverandor: String
    let orgnr: String?
    let mottaker: String
    let mottaker_navn: String?
    let gjelder: String?
}

/// Hyttekomiteen en regning for hytta foreslås sendt videre til (Tor 21.12.2026, tabellen brev_hytte_mottaker)
struct HytteMottaker: Decodable, Hashable, Sendable {
    let hytte: String
    let navn: String
    let mottaker: String
    let mottaker_navn: String?
}

struct EHFSendt: Decodable, Hashable, Sendable {
    let ehf_id: Int64
    let fakturanr: String?
    let leverandor: String?
    let sendt_til: String
    let sendt_at: String
    let slettet: Bool

    var dato: Date? {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.date(from: sendt_at) ?? ISO8601DateFormatter().date(from: sendt_at)
    }
}

/// En EHF i Fikens EHF-oversikt
struct FikenEHFFaktura: Hashable, Sendable {
    let id: Int64
    let leverandor: String
    let orgnr: String?
    let nummer: String
    let belop: Double
    let forfall: String?
    let kid: String?
    let kontonummer: String?
    let pdfSti: String?
    let tilstand: String

    /// «Gudbrandsdal Energi AS 734161430818.pdf»
    var filnavn: String {
        let rent = (leverandor + " " + nummer).components(separatedBy: CharacterSet(charactersIn: "/\\:*?\"<>|")).joined()
        return rent.trimmingCharacters(in: .whitespaces) + ".pdf"
    }
}

@MainActor
final class FikenEHF: NSObject, ObservableObject, WKNavigationDelegate {
    static let delt = FikenEHF()
    static let foretak = "lokomotivpersonalets-forening-oslo"

    @Published private(set) var regler: [EHFRegel] = []
    @Published private(set) var sendt: [Int64: EHFSendt] = [:]
    @Published private(set) var hytter: [HytteMottaker] = []
    @Published private(set) var oppsettLastet = false

    enum Feil: LocalizedError {
        case ikkeInnlogget, fiken(String)
        var errorDescription: String? {
            switch self {
            case .ikkeInnlogget: return "Brev er ikke logget inn på Fiken."
            case .fiken(let t): return t
            }
        }
    }

    // MARK: Varselet fra Fiken

    /// «Mottatt EHF-faktura fra Gudbrandsdal Energi AS» fra Fiken → leverandørnavnet
    nonisolated static func leverandor(i item: MailItem) -> String? {
        guard item.senderAddress.lowercased().hasSuffix("fiken.no") else { return nil }
        let emne = item.subject
        guard let r = emne.range(of: "EHF-faktura fra ", options: .caseInsensitive) else { return nil }
        let navn = emne[r.upperBound...].trimmingCharacters(in: .whitespaces)
        return navn.isEmpty ? nil : navn
    }

    /// «Fakturanummer\n734161430818» i teksten fra Fiken
    nonisolated static func fakturanummer(_ tekst: String) -> String? {
        guard let r = tekst.range(of: #"Fakturanummer\s*([0-9A-Za-z\-]+)"#, options: .regularExpression) else { return nil }
        return String(tekst[r]).replacingOccurrences(of: "Fakturanummer", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Regelen for leverandøren (navnet i regelen er en del av Fikens navn, store/små bokstaver likegyldig)
    func regel(for leverandor: String, orgnr: String? = nil) -> EHFRegel? {
        let navn = leverandor.lowercased()
        if let orgnr, let r = regler.first(where: { $0.orgnr == orgnr }) { return r }
        return regler.first { navn.contains($0.leverandor.lowercased()) }
    }

    /// Er e-posten et EHF-varsel fra en leverandør vi har regel for? (Laster reglene første gang.)
    func gjelder(_ item: MailItem) -> Bool {
        guard let navn = Self.leverandor(i: item) else { return false }
        // Høyst ett forsøk i minuttet når oppsettet ikke kan hentes – før startet hver tegning et nytt nettkall (gk-brev-1-13)
        if !oppsettLastet, Date().timeIntervalSince(sistForsøkt) > 60 {
            sistForsøkt = Date()
            Task { await lastOppsett() }
        }
        return regel(for: navn) != nil
    }

    func sendtFor(fakturanr: String?, leverandor: String) -> EHFSendt? {
        guard let fakturanr else { return nil }
        let navn = leverandor.lowercased()
        // Samme sammenligning som `finn`: navnet i varselet og i Fiken kan være litt ulikt. Et likt nummer fra en helt
        // annen leverandør (f.eks. «1001») er ikke samme faktura – kortet sa da «PDF sendt» (kontroll 22.12.2026)
        func samme(_ s: EHFSendt) -> Bool {
            let l = (s.leverandor ?? "").lowercased()
            return l.isEmpty || navn.isEmpty || l == navn || l.contains(navn) || navn.contains(l)
        }
        return sendt.values.first { $0.fakturanr == fakturanr && samme($0) }
    }

    // MARK: Supabase (reglene og hva som er sendt – felles for iPhone og Mac)

    private var laster: Task<Void, Never>?
    private var sistForsøkt = Date.distantPast

    private static let køNøkkel = "brev.ehfSendtKø"

    private static func lagreSendt(_ params: [String: Any]) async -> Bool {
        for forsøk in 0..<3 {
            if (try? await PushAPI.rpc("brev_ehf_sendt", params)) != nil { return true }
            try? await Task.sleep(for: .seconds(forsøk == 0 ? 2 : 5))
        }
        return false
    }

    /// Merkingene som ikke nådde serveren, sendes nå
    private static var senderKø = false
    private static func sendKøen() async {
        guard !senderKø else { return }
        senderKø = true
        defer { senderKø = false }
        guard let kø = UserDefaults.standard.array(forKey: køNøkkel) as? [[String: Any]], !kø.isEmpty else { return }
        var igjen: [[String: Any]] = []
        for p in kø {
            var params = p
            if (params["p_merknad"] as? String) == "" { params["p_merknad"] = NSNull() }
            if (try? await PushAPI.rpc("brev_ehf_sendt", params)) == nil { igjen.append(p) }
        }
        // Det som ble lagt i køen mens den ble sendt, beholdes (kontroll 22.12.2026)
        let nå = UserDefaults.standard.array(forKey: køNøkkel) as? [[String: Any]] ?? []
        UserDefaults.standard.set(igjen + Array(nå.dropFirst(kø.count)), forKey: køNøkkel)
    }

    func lastOppsett() async {
        await Self.sendKøen()
        if let laster { return await laster.value }
        let t = Task { @MainActor in
            struct Svar: Decodable { let regler: [EHFRegel]; let sendt: [EHFSendt]; let hytter: [HytteMottaker]? }
            guard let data = try? await PushAPI.rpc("brev_ehf_oppsett"),
                  let svar = try? JSONDecoder().decode(Svar.self, from: data) else { return }
            self.regler = svar.regler
            self.hytter = svar.hytter ?? []
            self.sendt = Dictionary(svar.sendt.map { ($0.ehf_id, $0) }, uniquingKeysWith: { a, _ in a })
            self.oppsettLastet = true
        }
        laster = t
        await t.value
        laster = nil
    }

    // EHF-er som ligger i utboksen: merkes som sendt på serveren idet de er levert, ikke først når kortet åpnes igjen på
    // denne enheten. Før kunne den andre enheten tilby «Send PDF» for en faktura som alt var sendt (kontroll 22.12.2026)
    private static let ventNøkkel = "brev.ehfVenterUtboks"

    static func venterIUtboks(_ f: FikenEHFFaktura, til: String) {
        var alle = UserDefaults.standard.dictionary(forKey: ventNøkkel) as? [String: [String: Any]] ?? [:]
        alle[emne(f)] = ["p_ehf_id": f.id, "p_leverandor": f.leverandor, "p_fakturanr": f.nummer, "p_belop": f.belop,
                         "p_til": til, "p_slettet": false, "p_merknad": ""]
        UserDefaults.standard.set(alle, forKey: ventNøkkel)
    }

    static func levertFraUtboks(emne: String) {
        var alle = UserDefaults.standard.dictionary(forKey: ventNøkkel) as? [String: [String: Any]] ?? [:]
        guard let params = alle.removeValue(forKey: emne) else { return }
        // I køen først, så merkingen ikke går tapt om appen legges ned
        var kø = UserDefaults.standard.array(forKey: køNøkkel) as? [[String: Any]] ?? []
        kø.append(params)
        UserDefaults.standard.set(kø, forKey: køNøkkel)
        UserDefaults.standard.set(alle, forKey: ventNøkkel)
        Task { await delt.lastOppsett() }   // sender køen og henter «sendt» på nytt
    }

    func merkSendt(_ f: FikenEHFFaktura, til: String, slettet: Bool, merknad: String? = nil) async {
        let params: [String: Any] = [
            "p_ehf_id": f.id, "p_leverandor": f.leverandor, "p_fakturanr": f.nummer, "p_belop": f.belop,
            "p_til": til, "p_slettet": slettet, "p_merknad": merknad.map { $0 as Any } ?? NSNull(),
        ]
        // Må nå serveren, ellers vet ikke den andre enheten at fakturaen er sendt (gk-brev-1-15): tre forsøk, så
        // legges den i en kø på enheten som sendes neste gang oppsettet lastes.
        if !(await Self.lagreSendt(params)) {
            var kø = UserDefaults.standard.array(forKey: Self.køNøkkel) as? [[String: Any]] ?? []
            kø.append(params.mapValues { $0 is NSNull ? "" : $0 })
            UserDefaults.standard.set(kø, forKey: Self.køNøkkel)
            NotificationCenter.default.post(name: .brevLagringFeilet,
                object: "EHF-en er sendt, men ikke merket som sendt på serveren ennå. Brev prøver igjen.")
        }
        let iso = ISO8601DateFormatter().string(from: Date())
        let forrige = sendt[f.id]
        sendt[f.id] = EHFSendt(ehf_id: f.id, fakturanr: f.nummer, leverandor: f.leverandor, sendt_til: til,
                               sendt_at: forrige?.sendt_at ?? iso, slettet: slettet || (forrige?.slettet ?? false))
    }

    // MARK: Fiken

    /// Finner EHF-en blant de ubehandlede i Fiken (leverandør + fakturanummer)
    func finn(leverandor: String, fakturanr: String?) async throws -> FikenEHFFaktura? {
        let svar = try await kall("GET", "/data/foretak/\(Self.foretak)/ehf/inn?tilstander=NY&tilstander=LEST")
        let liste = ((svar as? [String: Any])?["data"] as? [[String: Any]] ?? []).compactMap(Self.faktura)
        let navn = leverandor.lowercased()
        let samme = liste.filter { $0.leverandor.lowercased() == navn || $0.leverandor.lowercased().contains(navn) || navn.contains($0.leverandor.lowercased()) }
        if let fakturanr { return samme.first { $0.nummer == fakturanr } }
        return samme.count == 1 ? samme.first : nil
    }

    nonisolated private static func faktura(_ d: [String: Any]) -> FikenEHFFaktura? {
        guard let id = (d["id"] as? NSNumber)?.int64Value else { return nil }
        let lev = d["leverandor"] as? [String: Any]
        let pdf = d["innholdsPdf"] as? [String: Any]
        return FikenEHFFaktura(
            id: id,
            leverandor: (d["leverandorNavn"] as? String) ?? (lev?["navn"] as? String) ?? "",
            orgnr: (d["leverandorOrgno"] as? String) ?? (lev?["orgno"] as? String),
            nummer: (d["nummer"] as? String) ?? (d["nummer"] as? NSNumber)?.stringValue ?? "",
            belop: (d["totaltTilBetaling"] as? NSNumber)?.doubleValue ?? (d["totalBrutto"] as? NSNumber)?.doubleValue ?? 0,
            forfall: d["forfallsdato"] as? String,
            kid: d["kid"] as? String,
            kontonummer: d["kontonummer"] as? String,
            pdfSti: pdf?["url"] as? String,
            tilstand: (d["tilstand"] as? String) ?? ""
        )
    }

    /// PDF-en Fiken har laget av EHF-en
    func pdf(_ f: FikenEHFFaktura) async throws -> Data {
        guard let sti = f.pdfSti, sti.hasPrefix("/") else { throw Feil.fiken("Fiken har ingen PDF av denne EHF-en.") }
        let js = """
        const r = await fetch(sti, {credentials: 'include'});
        const type = r.headers.get('content-type') || '';
        if (!r.ok || !type.includes('pdf')) return {kode: r.status, type: type, b64: ''};
        const b = new Uint8Array(await r.arrayBuffer());
        let s = '';
        for (let i = 0; i < b.length; i += 0x8000) s += String.fromCharCode.apply(null, b.subarray(i, i + 0x8000));
        return {kode: r.status, type: type, b64: btoa(s)};
        """
        let w = try await side()
        let svar = try await w.callAsyncJavaScript(js, arguments: ["sti": sti], contentWorld: .page) as? [String: Any]
        let kode = (svar?["kode"] as? NSNumber)?.intValue ?? 0
        if let b64 = svar?["b64"] as? String, !b64.isEmpty, let data = Data(base64Encoded: b64) { return data }
        if kode == 401 || kode == 403 || ((svar?["type"] as? String) ?? "").contains("html") { nullstill(); throw Feil.ikkeInnlogget }
        throw Feil.fiken("Fikk ikke hentet PDF-en fra Fiken (\(kode)).")
    }

    /// Flytter EHF-en til papirkurven i Fikens EHF-oversikt (kan gjenopprettes der)
    func slett(_ f: FikenEHFFaktura) async throws {
        _ = try await kall("POST", "/data/foretak/\(Self.foretak)/ehf/\(f.id)?cmd=slett")
    }

    // MARK: Skjult nettvisning på fiken.no

    private var w: WKWebView?
    private var klar = false
    /// Siden lot seg ikke laste (uten nett): før ble det vist som «ikke logget inn»
    private var lasteFeil = false
    private var venter: [CheckedContinuation<Void, Never>] = []

    /// Etter innlogging: last siden på nytt, så kallene bruker den nye innloggingen
    func nullstill() {
        w?.navigationDelegate = nil
        w = nil
        klar = false
        // De som ventet på den gamle visningen, skal ikke henge: de ser selv at den ikke er innlogget
        let v = venter; venter = []
        v.forEach { $0.resume() }
    }

    private func side() async throws -> WKWebView {
        if let w, klar { return w }
        let w = self.w ?? {
            let k = WKWebViewConfiguration()
            k.websiteDataStore = .default()   // samme innlogging som Fiken-innloggingen i Brev
            let n = WKWebView(frame: CGRect(x: 0, y: 0, width: 400, height: 400), configuration: k)
            n.navigationDelegate = self
            self.w = n
            lasteFeil = false
            n.load(URLRequest(url: URL(string: "https://fiken.no/foretak/\(Self.foretak)/ehf/")!, timeoutInterval: 20))
            Task { try? await Task.sleep(for: .seconds(20)); self.ferdigLastet(n) }
            return n
        }()
        if !klar { await withCheckedContinuation { venter.append($0) } }
        if lasteFeil {
            if self.w === w { nullstill() }
            throw Feil.fiken(Self.httpFeil(0))
        }
        // Uten innlogging havner siden på innloggingssiden
        if w.url?.path.contains("logg-inn") == true || w.url?.host?.contains("fiken.no") != true {
            nullstill()
            throw Feil.ikkeInnlogget
        }
        return w
    }

    /// `side`: visningen beskjeden gjelder. En gammel visning (før innlogging) skal ikke melde den nye som ferdig.
    private func ferdigLastet(_ side: WKWebView, feil: Bool = false) {
        guard side === w, !klar else { return }
        if feil { lasteFeil = true }
        klar = true
        let v = venter; venter = []
        v.forEach { $0.resume() }
    }

    nonisolated func webView(_ w: WKWebView, didFinish navigation: WKNavigation!) {
        Task { @MainActor in
            // Fikens side bytter adresse med skript etter lasting; vent litt så vi ser hvor den havnet
            try? await Task.sleep(for: .milliseconds(600))
            self.ferdigLastet(w)
        }
    }
    nonisolated func webView(_ w: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        let avbrutt = (error as NSError).code == NSURLErrorCancelled   // siden gikk videre selv
        Task { @MainActor in self.ferdigLastet(w, feil: !avbrutt) }
    }
    nonisolated func webView(_ w: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        let avbrutt = (error as NSError).code == NSURLErrorCancelled
        Task { @MainActor in self.ferdigLastet(w, feil: !avbrutt) }
    }

    /// Fiken-kall med nettleserens innlogging, fra Fikens egen side (Origin og informasjonskapsler som i nettleseren)
    private func kall(_ metode: String, _ sti: String) async throws -> Any? {
        let w = try await side()
        let js = """
        const h = {'Accept': 'application/json, text/plain, */*', 'X-Requested-With': 'XMLHttpRequest'};
        const c = document.cookie.split('; ').find(x => /^(XSRF-TOKEN|CSRF-TOKEN|csrftoken)=/.test(x));
        if (c) h['X-XSRF-TOKEN'] = decodeURIComponent(c.split('=').slice(1).join('='));
        if (metode !== 'GET') h['Content-Type'] = 'application/json;charset=UTF-8';
        const r = await fetch(sti, {method: metode, headers: h, credentials: 'include'});
        return {kode: r.status, type: r.headers.get('content-type') || '', url: r.url, tekst: await r.text()};
        """
        let svar = try await w.callAsyncJavaScript(js, arguments: ["metode": metode, "sti": sti], contentWorld: .page) as? [String: Any]
        let kode = (svar?["kode"] as? NSNumber)?.intValue ?? 0
        let type = svar?["type"] as? String ?? ""
        let tekst = svar?["tekst"] as? String ?? ""
        let url = svar?["url"] as? String ?? ""
        if kode == 401 || kode == 403 || url.contains("logg-inn") || (type.contains("html") && (200..<400).contains(kode)) {
            nullstill()
            throw Feil.ikkeInnlogget
        }
        guard (200..<300).contains(kode) else {
            // Kort norsk tekst, ikke Fikens rå svar (feiljakt 6.12.2026)
            throw Feil.fiken(Self.httpFeil(kode))
        }
        if tekst.isEmpty { return nil }
        return try? JSONSerialization.jsonObject(with: Data(tekst.utf8), options: [.fragmentsAllowed])
    }

    /// HTTP-feil fra Fiken på norsk
    static func httpFeil(_ kode: Int) -> String {
        switch kode {
        case 404: return "Fiken fant ikke EHF-en. Den kan være slettet."
        case 409: return "Fiken kunne ikke gjøre det nå (EHF-en er endret). Prøv igjen."
        case 429: return "Fiken har fått for mange forespørsler. Prøv igjen om litt."
        case 500...599: return "Fiken har problemer akkurat nå. Prøv igjen litt senere."
        case 0: return "Fikk ikke kontakt med Fiken. Prøv igjen."
        default: return "Fiken svarte ikke som ventet (feil \(kode)). Prøv igjen."
        }
    }

    // MARK: E-posten som sendes

    static func emne(_ f: FikenEHFFaktura) -> String { "Faktura fra \(f.leverandor) – \(f.nummer)" }

    static func tekst(_ f: FikenEHFFaktura) -> String {
        var linjer = ["Hei,", "", "Vedlagt er faktura fra \(f.leverandor), mottatt som EHF i foreningens Fiken.", ""]
        linjer.append("Beløp: kr " + belop(f.belop))
        if let forfall = f.forfall { linjer.append("Forfall: " + dato(forfall)) }
        if let k = f.kontonummer, !k.isEmpty { linjer.append("Kontonummer: " + kontonummer(k)) }
        if let kid = f.kid, !kid.isEmpty { linjer.append("KID: " + kid) }
        linjer.append("Fakturanummer: " + f.nummer)
        linjer += ["", "Hilsen", "Tor Sparhell", "Kasserer, Lokomotivpersonalets Forening Oslo"]
        return linjer.joined(separator: "\n")
    }

    nonisolated static func belop(_ b: Double) -> String {
        let f = NumberFormatter()
        f.locale = Locale(identifier: "nb_NO")
        f.numberStyle = .decimal
        f.minimumFractionDigits = 2
        f.maximumFractionDigits = 2
        return f.string(from: NSNumber(value: b)) ?? String(format: "%.2f", b)
    }

    /// 2026-12-18 → 18.12.2026
    nonisolated static func dato(_ s: String) -> String {
        let d = s.prefix(10).split(separator: "-")
        return d.count == 3 ? "\(d[2]).\(d[1]).\(d[0])" : s
    }

    /// 15200465951 → 1520 04 65951
    nonisolated static func kontonummer(_ k: String) -> String {
        let t = k.filter(\.isNumber)
        guard t.count == 11 else { return k }
        let a = t.startIndex
        return "\(t[a..<t.index(a, offsetBy: 4)]) \(t[t.index(a, offsetBy: 4)..<t.index(a, offsetBy: 6)]) \(t[t.index(a, offsetBy: 6)...])"
    }
}
