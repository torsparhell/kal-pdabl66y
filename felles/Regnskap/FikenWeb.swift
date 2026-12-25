import Foundation
import SwiftUI
import WebKit

/// Løs JSON fra Fiken-nettsiden. Strukturen er stor og udokumentert, så vi leser bare feltene vi trenger.
struct J: @unchecked Sendable {
    let v: Any?
    init(_ v: Any?) { self.v = v is NSNull ? nil : v }
    subscript(_ k: String) -> J { J((v as? [String: Any])?[k]) }
    subscript(_ i: Int) -> J { let a = v as? [Any] ?? []; return J(i < a.count ? a[i] : nil) }
    var s: String? { v as? String ?? (v as? NSNumber).map { $0.stringValue } }
    var d: Double? { (v as? NSNumber)?.doubleValue ?? (v as? String).flatMap(Double.init) }
    var i: Int? { (v as? NSNumber)?.intValue ?? (v as? String).flatMap { Int($0) } }
    var b: Bool { (v as? NSNumber)?.boolValue ?? false }
    var a: [J] { (v as? [Any] ?? []).map(J.init) }
    var finnes: Bool { v != nil }
}

/// Fikens egne nettside-kall (fiken.no/data/…), med Tors vanlige Fiken-innlogging lagret på telefonen.
/// Uoffisielt: Fiken kan endre dette. Oversikt over kallene: ctx «dok-fiken-web» i Supabase.
@MainActor
final class FikenWeb: ObservableObject {
    static let delt = FikenWeb()
    /// nil = ikke sjekket ennå
    @Published var innlogget: Bool?

    static let foretak = "lokomotivpersonalets-forening-oslo"
    private let rot = URL(string: "https://fiken.no")!

    struct Feil: LocalizedError {
        let errorDescription: String?
        /// HTTP-koden fra Fiken, når feilen er et svar fra Fiken
        var kode: Int? = nil
        /// Uvisst om kallet ble utført i Fiken (tidsavbrudd uten at appen fikk sjekket)
        var uvisst = false
    }

    /// Kan et skrivekall ha blitt utført i Fiken selv om appen fikk feil? Tidsavbrudd, brutt forbindelse
    /// eller serverfeil (5xx): Fiken kan ha ført det likevel (feiljakt 6.12.2026: dobbel føring ved nytt forsøk).
    nonisolated static func uklart(_ e: Error) -> Bool {
        if let f = e as? Feil { return (f.kode ?? 0) >= 500 }
        // Skrivekall via Edge-funksjonene: tidsavbrudd mot Fiken svarer 500, Fiken-feil 5xx pakkes som 502 «Fiken svarte 5xx»,
        // og 503/504/546 er Supabase som ga opp – i alle tilfellene kan Fiken ha utført kallet (gjennomgang 12.12.2026).
        if let f = e as? API.Feil, let k = f.kode {
            return k == 500 || k == 503 || k == 504 || k == 546 || (k == 502 && (f.errorDescription ?? "").hasPrefix("Fiken svarte 5"))
        }
        if e is URLError { return true }
        return (e as NSError).domain == NSURLErrorDomain
    }

    /// Samme identitet som Safari på iPhone, så Fiken behandler kallene som fra nettleseren
    static let nettleser = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"

    /// Kopierer informasjonskapslene fra innloggingsvinduet til appens nettverkskall
    func synkInformasjonskapsler() async {
        let alle = await WKWebsiteDataStore.default().httpCookieStore.allCookies()
        for c in alle where c.domain.contains("fiken.no") { HTTPCookieStorage.shared.setCookie(c) }
        // Nettvisningen kan ha fått nye kapsler (ny innlogging): neste svar kopieres uansett
        kapselAvtrykk = nil
    }

    /// Sjekker innloggingen med et kall vi vet finnes (bankkontoene). «/data/bruker» fantes ikke,
    /// så sjekken svarte alltid «ikke innlogget» selv etter vellykket innlogging (feil 5.12.2026).
    /// forny: prøv «Husk meg» i bakgrunnen hvis sesjonen er gått ut (ved oppstart)
    func sjekk(forny: Bool = false) async {
        await synkInformasjonskapsler()
        do {
            let svar = try await kall("GET", "/data/foretak/\(Self.foretak)/bank/bkbf/kontoer", fornye: forny)
            innlogget = svar.finnes
        } catch where Self.uklart(error) {
            // Uten nett (eller feil hos Fiken) vet vi ikke om innloggingen er borte: la den stå som den var,
            // så appen ikke ber Tor logge inn på nytt bare fordi telefonen er uten dekning (feiljakt gj-b33-12)
        } catch {
            innlogget = false
        }
    }


    /// Fiken fornyer sesjonen med nye informasjonskapsler i svarene. De lagres også i nettvisningens lager,
    /// ellers ville neste oppstart kopiert gamle informasjonskapsler over de nye.
    private func lagreInformasjonskapsler() {
        let kapsler = (HTTPCookieStorage.shared.cookies ?? []).filter { $0.domain.contains("fiken.no") }
        // Bare når noe er endret (ytelse 2026-12-22-yt-regnskap-03): før ble alle kapslene kopiert én og én etter HVERT
        // kall – tusenvis av meldinger til WebKit når Superføring laster banklinjene. Utløpstiden er med i avtrykket,
        // så en fornyet sesjon alltid kopieres.
        var h = Hasher()
        for c in kapsler.sorted(by: { ($0.domain, $0.path, $0.name) < ($1.domain, $1.path, $1.name) }) {
            h.combine(c.domain); h.combine(c.path); h.combine(c.name); h.combine(c.value); h.combine(c.expiresDate)
        }
        let avtrykk = h.finalize()
        guard avtrykk != kapselAvtrykk else { return }
        kapselAvtrykk = avtrykk
        let lager = WKWebsiteDataStore.default().httpCookieStore
        for c in kapsler { lager.setCookie(c) }
    }
    /// Avtrykket av kapslene som sist ble kopiert til nettvisningens lager
    private var kapselAvtrykk: Int?

    private var fornyer: Task<Bool, Never>?

    /// Når et kall blir avvist: er innloggingen fortsatt gyldig? Hvis ikke, prøv å fornye den usynlig
    /// med «Husk meg» (åpner Fiken i en skjult nettvisning). Svarer true hvis innloggingen virker.
    func fornyHvisNodvendig() async -> Bool {
        if let f = fornyer { return await f.value }
        let t = Task<Bool, Never> { @MainActor in
            if (try? await self.kall("GET", "/data/foretak/\(Self.foretak)/bank/bkbf/kontoer", fornye: false))?.finnes == true { return true }
            await SkjultFornyelse().kjor()
            await self.synkInformasjonskapsler()
            return (try? await self.kall("GET", "/data/foretak/\(Self.foretak)/bank/bkbf/kontoer", fornye: false))?.finnes == true
        }
        fornyer = t
        let ok = await t.value
        fornyer = nil
        if ok { innlogget = true }
        return ok
    }

    func loggUt() async {
        let lager = WKWebsiteDataStore.default()
        let poster = await lager.dataRecords(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes())
        await lager.removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), for: poster.filter { $0.displayName.contains("fiken") })
        for c in HTTPCookieStorage.shared.cookies ?? [] where c.domain.contains("fiken.no") { HTTPCookieStorage.shared.deleteCookie(c) }
        innlogget = false
    }

    /// Sti under /data/foretak/<foretak>/
    @discardableResult func get(_ sti: String) async throws -> J { try await kall("GET", "/data/foretak/\(Self.foretak)/\(sti)") }
    @discardableResult func post(_ sti: String, _ body: Any? = nil) async throws -> J { try await kall("POST", "/data/foretak/\(Self.foretak)/\(sti)", body) }
    @discardableResult func delete(_ sti: String) async throws -> J { try await kall("DELETE", "/data/foretak/\(Self.foretak)/\(sti)") }

    @discardableResult
    func kall(_ metode: String, _ sti: String, _ body: Any? = nil, fornye: Bool = true) async throws -> J {
        guard let url = URL(string: sti, relativeTo: rot) else { throw Feil(errorDescription: "Ugyldig adresse") }
        var req = URLRequest(url: url)
        req.httpMethod = metode
        // Skrivekall får god tid: Fiken kan bruke lenge på å føre (opprettPosteringer, nyBetaling), og gir appen
        // opp for tidlig, kan kallet likevel være utført i Fiken (feiljakt 6.12.2026)
        req.timeoutInterval = metode == "GET" ? 20 : 60
        req.httpShouldHandleCookies = true
        req.setValue("application/json, text/plain, */*", forHTTPHeaderField: "Accept")
        req.setValue("XMLHttpRequest", forHTTPHeaderField: "X-Requested-With")
        // Fiken avviste POST fra appen med 403 selv med gyldig innlogging (5.12.2026, «Godkjenn» i Superføring).
        // Nettleseren sender Origin/Referer og nettleser-identitet; det gjør vi også, pluss XSRF-token hvis Fiken har satt et.
        req.setValue("https://fiken.no", forHTTPHeaderField: "Origin")
        req.setValue("https://fiken.no/foretak/\(Self.foretak)/", forHTTPHeaderField: "Referer")
        req.setValue(Self.nettleser, forHTTPHeaderField: "User-Agent")
        if let t = HTTPCookieStorage.shared.cookies?.first(where: { $0.domain.contains("fiken.no") && ["XSRF-TOKEN", "CSRF-TOKEN", "csrftoken"].contains($0.name) })?.value {
            req.setValue(t.removingPercentEncoding ?? t, forHTTPHeaderField: "X-XSRF-TOKEN")
        }
        if metode != "GET" {
            req.setValue("application/json;charset=UTF-8", forHTTPHeaderField: "Content-Type")
            if let body { req.httpBody = try JSONSerialization.data(withJSONObject: jsonRens(body)) }
        }
        let (data, resp) = try await URLSession.shared.data(for: req)
        let http = resp as? HTTPURLResponse
        let kode = http?.statusCode ?? 0
        // Uten innlogging sender Fiken oss videre til innloggingssiden (HTML), ikke en feilkode
        let html = (http?.value(forHTTPHeaderField: "Content-Type") ?? "").contains("text/html")
        let tilInnlogging = http?.url?.path.contains("logg-inn") == true
        if kode == 403 && metode != "GET" && fornye {
            // Innloggingen kan godt være gyldig selv om Fiken avviser et skrivekall herfra.
            // Gjør da kallet inne i Fikens egen side (skjult nettvisning), akkurat som nettleseren gjør det.
            if await fornyHvisNodvendig() {
                return try await SkjultKall.delt.kjor(metode, sti, body)
            }
        }
        if kode == 401 || kode == 403 || tilInnlogging || (html && (200..<400).contains(kode)) {
            // Ett avvist kall betyr ikke at innloggingen er borte (Tor ble kastet ut midt i arbeidet 5.12.2026).
            // Sjekk innloggingen for seg, prøv å fornye den i bakgrunnen, og logg bare ut hvis begge feiler.
            guard fornye else {
                let tekst = String(data: data, encoding: .utf8).map { html ? "" : ": " + $0.prefix(200) } ?? ""
                throw Feil(errorDescription: "Fiken avviste kallet (\(kode))\(tekst).")
            }
            if await fornyHvisNodvendig() {
                return try await kall(metode, sti, body, fornye: false)
            }
            innlogget = false
            throw Feil(errorDescription: "Fiken-innloggingen har gått ut. Logg inn på Fiken igjen.")
        }
        lagreInformasjonskapsler()
        guard (200..<300).contains(kode) else {
            var melding = String(data: data, encoding: .utf8) ?? ""
            if let j = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                melding = (j["melding"] ?? j["message"] ?? j["feilmelding"] ?? j["error"]).map { "\($0)" } ?? melding
            }
            throw Feil(errorDescription: "Fiken svarte \(kode): \(melding.prefix(300))", kode: kode)
        }
        if data.isEmpty { return J(nil) }
        return J(try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]))
    }

    /// Henter en fil (bilag) med innloggingen, til visning
    func fil(_ sti: String) async throws -> Data {
        guard let url = URL(string: sti, relativeTo: rot) else { throw Feil(errorDescription: "Ugyldig adresse") }
        let (data, resp) = try await URLSession.shared.data(from: url)
        guard ((resp as? HTTPURLResponse)?.statusCode ?? 0) == 200 else { throw Feil(errorDescription: "Kunne ikke hente bilaget") }
        return data
    }
}

/// Fikens egen innloggingsside i appen. Logg inn med e-post og passord (+ kode).
/// Google-innlogging virker ikke inne i apper (Google sperrer det), så bruk passord her.
struct FikenInnlogging: View {
    var ferdig: () -> Void
    @Environment(\.dismiss) var lukk
    @EnvironmentObject var web: FikenWeb
    @State private var lukket = false
    @State private var sjekker = false

    private func sjekkOgLukk() async {
        guard !lukket, !sjekker else { return }
        sjekker = true
        defer { sjekker = false }
        await web.sjekk()
        if web.innlogget == true && !lukket {
            lukket = true
            ferdig()
            lukk()
        }
    }

    var body: some View {
        NavigationStack {
            FikenNettvisning { Task { await sjekkOgLukk() } }
                .ignoresSafeArea(edges: .bottom)
                .onDisappear { if !lukket { Task { await web.sjekk() } } }
                .navigationTitle("Logg inn på Fiken")
                .tittelInline()
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Avbryt") { lukk() } }
                }
        }
    }
}

#if os(iOS)
private typealias NettRepresentable = UIViewRepresentable
#else
private typealias NettRepresentable = NSViewRepresentable
#endif

private struct FikenNettvisning: NettRepresentable {
    var innePaaForetak: () -> Void

    #if os(iOS)
    func makeUIView(context: Context) -> WKWebView { lag(context) }
    func updateUIView(_ w: WKWebView, context: Context) {}
    static func dismantleUIView(_ w: WKWebView, coordinator: Delegat) { rydd(w, coordinator) }
    #else
    func makeNSView(context: Context) -> WKWebView { lag(context) }
    func updateNSView(_ w: WKWebView, context: Context) {}
    static func dismantleNSView(_ w: WKWebView, coordinator: Delegat) { rydd(w, coordinator) }
    #endif

    private func lag(_ context: Context) -> WKWebView {
        let k = WKWebViewConfiguration()
        k.websiteDataStore = .default()
        let w = WKWebView(frame: .zero, configuration: k)
        w.navigationDelegate = context.coordinator
        w.allowsBackForwardNavigationGestures = true
        // Fiken bytter side uten full sidelasting etter innlogging (didFinish kommer ikke alltid),
        // så vi reagerer også når adressen eller informasjonskapslene endrer seg
        context.coordinator.adresse = w.observe(\.url, options: [.new]) { [weak c = context.coordinator] w, _ in
            DispatchQueue.main.async { c?.vurder(w.url) }
        }
        k.websiteDataStore.httpCookieStore.add(context.coordinator)
        w.load(URLRequest(url: URL(string: "https://fiken.no/logg-inn/")!, timeoutInterval: 20))
        return w
    }
    private static func rydd(_ w: WKWebView, _ coordinator: Delegat) {
        coordinator.adresse = nil
        w.configuration.websiteDataStore.httpCookieStore.remove(coordinator)
    }
    func makeCoordinator() -> Delegat { Delegat(innePaaForetak) }

    final class Delegat: NSObject, WKNavigationDelegate, WKHTTPCookieStoreObserver {
        let inne: () -> Void
        var adresse: NSKeyValueObservation?
        init(_ inne: @escaping () -> Void) { self.inne = inne }
        func vurder(_ url: URL?) {
            if let url, url.host?.contains("fiken.no") == true, !url.path.contains("logg-inn") { inne() }
        }
        func webView(_ w: WKWebView, didFinish navigation: WKNavigation!) { vurder(w.url) }
        func cookiesDidChange(in cookieStore: WKHTTPCookieStore) {
            DispatchQueue.main.async { self.inne() }
        }
    }
}

/// Åpner Fiken i en usynlig nettvisning, så «Husk meg» kan logge inn på nytt uten at Tor merker det
@MainActor
private final class SkjultFornyelse: NSObject, WKNavigationDelegate {
    private var w: WKWebView?
    private var ferdig: CheckedContinuation<Void, Never>?

    func kjor() async {
        let k = WKWebViewConfiguration()
        k.websiteDataStore = .default()
        let w = WKWebView(frame: .zero, configuration: k)
        w.navigationDelegate = self
        self.w = w
        await withCheckedContinuation { c in
            ferdig = c
            w.load(URLRequest(url: URL(string: "https://fiken.no/foretak/\(FikenWeb.foretak)/")!, timeoutInterval: 15))
            Task { try? await Task.sleep(for: .seconds(15)); self.slutt() }
        }
        self.w = nil
    }

    private func slutt() { ferdig?.resume(); ferdig = nil }

    nonisolated func webView(_ w: WKWebView, didFinish navigation: WKNavigation!) {
        Task { @MainActor in
            // La Fikens egen side få tid til å fornye sesjonen
            try? await Task.sleep(for: .seconds(2))
            self.slutt()
        }
    }
    nonisolated func webView(_ w: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        Task { @MainActor in self.slutt() }
    }
    nonisolated func webView(_ w: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        Task { @MainActor in self.slutt() }
    }
}

/// Gjør et Fiken-kall inne i Fikens egen side i en skjult nettvisning (fetch med nettleserens innlogging,
/// Origin og eventuelle sikkerhetstokens). Reserve når Fiken avviser skrivekall fra appen med 403 (5.12.2026).
@MainActor
final class SkjultKall: NSObject, WKNavigationDelegate {
    static let delt = SkjultKall()
    private var w: WKWebView?
    private var klar = false
    /// Fiken har begynt å sende siden: da kan kallene gjøres selv om resten av siden er treg
    private var begynt = false
    private var venter: [CheckedContinuation<Bool, Never>] = []

    /// Fikens side, ferdig lastet. Lastes den ikke, kastes det en feil og neste forsøk laster den på nytt – før ble den regnet som
    /// lastet, og alle senere kall feilet til appen ble startet på nytt (feiljakt 25.12.2026)
    private func side() async throws -> WKWebView {
        if let w, klar { return w }
        let w = self.w ?? {
            let k = WKWebViewConfiguration()
            k.websiteDataStore = .default()
            let n = WKWebView(frame: .zero, configuration: k)
            n.navigationDelegate = self
            n.customUserAgent = FikenWeb.nettleser
            self.w = n
            begynt = false
            n.load(URLRequest(url: URL(string: "https://fiken.no/foretak/\(FikenWeb.foretak)/")!, timeoutInterval: 20))
            Task { try? await Task.sleep(for: .seconds(20)); self.ferdigLastet(n, ok: self.begynt) }
            return n
        }()
        guard await withCheckedContinuation({ venter.append($0) }) else {
            // Uten kode: ingenting er sendt, så det er ikke uvisst om kallet ble utført
            throw FikenWeb.Feil(errorDescription: "Fikk ikke åpnet Fiken, så ingenting ble sendt. Prøv igjen.")
        }
        return w
    }

    /// `side` må være den som lastes nå: en gammel tidsgrense skal ikke avgjøre noe for en ny side
    private func ferdigLastet(_ side: WKWebView, ok: Bool) {
        guard side === w, !klar else { return }
        if ok { klar = true } else { w = nil }
        let v = venter; venter = []
        v.forEach { $0.resume(returning: ok) }
    }

    /// Siden lastes på nytt ved neste kall
    private func glem(_ side: WKWebView) {
        guard side === w else { return }
        klar = false; w = nil
    }

    nonisolated func webView(_ w: WKWebView, didCommit navigation: WKNavigation!) {
        Task { @MainActor in if w === self.w { self.begynt = true } }
    }
    nonisolated func webView(_ w: WKWebView, didFinish navigation: WKNavigation!) {
        Task { @MainActor in self.ferdigLastet(w, ok: true) }
    }
    nonisolated func webView(_ w: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        lastingFeilet(w, error)
    }
    nonisolated func webView(_ w: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        lastingFeilet(w, error)
    }
    private nonisolated func lastingFeilet(_ w: WKWebView, _ error: Error) {
        // Avbrutt fordi Fiken sender videre til en annen side: vent på den
        if (error as NSError).code == NSURLErrorCancelled { return }
        Task { @MainActor in self.ferdigLastet(w, ok: false) }
    }

    func kjor(_ metode: String, _ sti: String, _ body: Any?) async throws -> J {
        let w = try await side()
        var tekst: String? = nil
        if let body { tekst = String(data: try JSONSerialization.data(withJSONObject: jsonRens(body)), encoding: .utf8) }
        let js = """
        const c = document.cookie.split('; ').find(x => /^(XSRF-TOKEN|CSRF-TOKEN|csrftoken)=/.test(x));
        const m = document.querySelector('meta[name="_csrf"], meta[name="csrf-token"]');
        const h = {'Accept': 'application/json, text/plain, */*', 'X-Requested-With': 'XMLHttpRequest'};
        if (c) h['X-XSRF-TOKEN'] = decodeURIComponent(c.split('=').slice(1).join('='));
        if (m) h[document.querySelector('meta[name="_csrf_header"]')?.content || 'X-CSRF-TOKEN'] = m.content;
        if (body !== null) h['Content-Type'] = 'application/json;charset=UTF-8';
        // Tidsgrense: henger forbindelsen, ventet appen for alltid med spinner (feiljakt gj-b33-09)
        const ac = new AbortController();
        const tid = setTimeout(() => ac.abort(), 60000);
        try {
            const r = await fetch(sti, {method: metode, headers: h, body: body, credentials: 'include', signal: ac.signal});
            return {kode: r.status, tekst: await r.text()};
        } catch (e) {
            return {kode: 0, avbrutt: true, tekst: String(e)};
        } finally {
            clearTimeout(tid);
        }
        """
        let svar: Any?
        do {
            svar = try await w.callAsyncJavaScript(js, arguments: ["metode": metode, "sti": sti, "body": tekst ?? NSNull()], contentWorld: .page)
        } catch {
            // Nettvisningen stoppet midt i kallet: et skrivekall kan være utført i Fiken likevel
            glem(w)
            guard metode != "GET" else { throw error }
            throw FikenWeb.Feil(errorDescription: "Fiken svarte ikke. Sjekk i Fiken om det ble utført før du prøver igjen.", kode: 504, uvisst: true)
        }
        let d = svar as? [String: Any]
        let kode = (d?["kode"] as? NSNumber)?.intValue ?? 0
        let innhold = d?["tekst"] as? String ?? ""
        if (d?["avbrutt"] as? Bool) == true {
            // Tidsavbrudd eller brutt forbindelse: Fiken kan ha utført kallet likevel
            glem(w)
            throw FikenWeb.Feil(errorDescription: "Fiken svarte ikke. Sjekk i Fiken om det ble utført før du prøver igjen.", kode: 504, uvisst: true)
        }
        guard (200..<300).contains(kode) else {
            if kode == 401 || kode == 403 { glem(w) }
            // Koden følger med: uten den så en 5xx herfra ut som en sikker avvisning, og et nytt trykk kunne føre to ganger
            // (feiljakt 2026-12-22-ko-regnskap-11)
            throw FikenWeb.Feil(errorDescription: "Fiken avviste kallet (\(kode))\(innhold.isEmpty || innhold.hasPrefix("<") ? "" : ": " + innhold.prefix(200)).", kode: kode)
        }
        if innhold.isEmpty { return J(nil) }
        return J(try? JSONSerialization.jsonObject(with: Data(innhold.utf8), options: [.fragmentsAllowed]))
    }
}

/// Gjør om desimaltall før de sendes som JSON. JSONSerialization skriver
/// Double med flyttallsstøy (186377.52 → 186377.51999999999), og Fiken
/// avviser det som «Ugyldig beløp». Tallene rundes til 6 desimaler, unødvendige
/// nuller fjernes, og de sendes som NSDecimalNumber (skrives nøyaktig).
func jsonRens(_ v: Any) -> Any {
    if let d = v as? [String: Any] { return d.mapValues { jsonRens($0) } }
    if let a = v as? [Any] { return a.map { jsonRens($0) } }
    if v is Bool || v is Int || v is String { return v }
    if let n = v as? NSNumber, CFGetTypeID(n) == CFBooleanGetTypeID() { return v }
    if let n = v as? NSNumber, let t = String(validatingUTF8: n.objCType), t != "d" && t != "f" { return v }
    if let d = v as? Double, d.isFinite {
        var s = String(format: "%.6f", locale: Locale(identifier: "en_US_POSIX"), d)
        while s.hasSuffix("0") { s.removeLast() }
        if s.hasSuffix(".") { s.removeLast() }
        if s == "-0" { s = "0" }
        return NSDecimalNumber(string: s, locale: Locale(identifier: "en_US_POSIX"))
    }
    return v
}

// MARK: Viderefakturering av et kjøp

extension FikenWeb {
    /// Linje-id-ene Fikens nettside bruker for et kjøp. API-ets lineId er for kjøp ført via utkast (Superføring)
    /// id-en til utkastlinja, som Fiken sletter når kjøpet opprettes – derfor svarte Fiken 400
    /// «Du forsøker å bruke et element som har blitt slettet» på viderefakturering (5.12.2026, en butikk-kvittering).
    func kjopslinjer(_ handel: Int) async -> [(id: Int, belop: Double?)] {
        for sti in ["handel/\(handel)", "handel/kjop/\(handel)", "kjop/\(handel)"] {
            guard let svar = try? await get(sti), svar.finnes else { continue }
            let funnet = Self.linjerIHandel(svar.v)
            if !funnet.isEmpty { return funnet }
        }
        return []
    }

    /// Leter i Fikens svar etter lista med handelslinjer: objekter med id og beløp (brutto/netto/belop)
    nonisolated static func linjerIHandel(_ v: Any?, dybde: Int = 0) -> [(id: Int, belop: Double?)] {
        guard dybde < 6 else { return [] }
        if let d = v as? [String: Any] {
            // Linjene først, ikke betalinger/posteringer som også har id og beløp
            for nokkel in ["linjer", "handelslinjer", "kjopLinjer", "varelinjer"] {
                if let a = d[nokkel] as? [Any] {
                    let l = linjeliste(a)
                    if !l.isEmpty { return l }
                }
            }
            for (k, verdi) in d where !k.lowercased().contains("betaling") && !k.lowercased().contains("postering") {
                let l = linjerIHandel(verdi, dybde: dybde + 1)
                if !l.isEmpty { return l }
            }
        }
        return []
    }

    nonisolated private static func linjeliste(_ a: [Any]) -> [(id: Int, belop: Double?)] {
        a.compactMap { e -> (id: Int, belop: Double?)? in
            guard let o = e as? [String: Any], let id = (o["id"] as? NSNumber)?.intValue else { return nil }
            let b = ["brutto", "bruttoBelop", "belop", "netto"].lazy.compactMap { (o[$0] as? NSNumber)?.doubleValue }.first
            return (id, b)
        }
    }

    /// Legger et kjøp til viderefakturering til en kunde. belop: bare linja med dette beløpet (nil = alle linjene).
    /// Prøver Fikens egne linje-id-er først, så API-ets (riktige for kjøp ført direkte via API-et).
    func viderefakturer(handel: Int, kunde: Int, belop: Double?) async throws {
        func utvalg(_ l: [(id: Int, belop: Double?)]) -> [(id: Int, belop: Double?)] {
            guard let belop else { return l }
            let like = l.filter { abs(abs($0.belop ?? 0) - abs(belop)) < 0.01 }
            return like.isEmpty ? l : Array(like.prefix(1))
        }
        func send(_ l: [(id: Int, belop: Double?)]) async throws {
            try await post("viderefaktureringAvKjop", [
                "kjop": handel, "kunde": kunde,
                "linjer": l.map { ["linje": $0.id, "belop": abs($0.belop ?? belop ?? 0)] as [String: Any] },
            ])
        }
        var forste: Error?
        let web = utvalg(await kjopslinjer(handel))
        if !web.isEmpty {
            do { try await send(web); return } catch {
                // Uvisst om Fiken tok imot (tidsavbrudd/5xx): ikke prøv med andre linje-id-er – det kunne gitt
                // viderefaktureringen to ganger (gjennomgang 12.12.2026)
                if Self.uklart(error) { throw error }
                forste = error
            }
        }
        if let (data, _) = try? await API.funksjon("kjop_linjer", ["kjop_id": handel]) {
            let api = utvalg(J(try? JSONSerialization.jsonObject(with: data))["linjer"].a.compactMap { l in
                l["id"].i.map { (id: $0, belop: l["belop"].d) }
            }).filter { a in !web.contains { $0.id == a.id } }
            if !api.isEmpty {
                do { try await send(api); return } catch { if forste == nil { forste = error } }
            }
        }
        throw forste ?? Feil(errorDescription: "Fant ikke linjene i kjøpet hos Fiken.")
    }
}
