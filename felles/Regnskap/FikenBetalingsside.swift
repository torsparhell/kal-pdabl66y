import SwiftUI
import WebKit
import Security
import Felles

/// Fikens egen side for kjøpet (Brev og Regnskap), der Tor legger kjøpet til utbetaling og godkjenner med SMS-koden.
/// Alle kall Fiken gjør her (unntatt GET) og sidene som åpnes, logges i fiken_kartlegging. Ser et kall ut som at
/// betalingen ble sendt til banken, settes regningen til «til_bank» og siden sier fra.
struct FikenBetalingsside: View {
    let kjopId: Int?
    let regningId: String?
    var registrertNa = false
    /// Hvilken app som logger i fiken_kartlegging
    var app = "brev"
    /// Sti under foretaket i stedet for kjøpet, f.eks. «utbetalingsoversikt/» for å godkjenne flere samtidig (Regnskap, 7.12.2026)
    var sti: String? = nil
    var ferdig: () -> Void
    @Environment(\.dismiss) private var lukk
    @State private var tilBank = false
    /// Aritma-innloggingen (Tor 12.12.2026): status i undertittelen og arket bak nøkkelen
    @State private var aritmaStatus: String?
    @State private var visAritma = false
    @State private var tilBankFeil: String?

    /// Merker regningen «lagt til utbetaling» i Supabase. Ikke stille (gjennomgang 21.12.2026): feiler det,
    /// står regningen som «ikke betalt» i Brev og Regnskap – da kommer banneret med Prøv igjen.
    private func merkTilBank(_ r: String) async {
        do { _ = try await API.rpc("regnskap_regning_til_bank", ["p_id": r]) }
        catch { tilBankFeil = "Regningen er lagt til utbetaling i Fiken, men statusen ble ikke lagret i Supabase (\(norskFeil(error)))." }
    }

    /// Siste sjekk før Fiken legger et kjøp til utbetaling: er samme regning betalt på et annet kjøp?
    /// (feiljakt 2026-12-22-ko4-regnskap-7) Er den det, eller går det ikke an å sjekke,
    /// stoppes kallet og banneret sier hvorfor. Er det andre kjøpet ubetalt, sier banneret fra, men betalingen går.
    private func kanBetales(_ id: Int) async -> Bool {
        struct Svar: Decodable {
            struct Dublett: Decodable { let id: Int; let betalt: Bool }
            let dublett: Dublett?
            let melding: String?
        }
        do {
            let (d, _) = try await API.funksjon("betaling_sjekk", ["kjop_id": id])
            let svar = try JSONDecoder().decode(Svar.self, from: d)
            if let m = svar.melding { tilBankFeil = m }
            return svar.dublett?.betalt != true
        } catch {
            tilBankFeil = "Fikk ikke sjekket om regningen er betalt fra før (\(norskFeil(error))). Ingenting er lagt til utbetaling."
            return false
        }
    }

    var body: some View {
        // Parameteren het «sti» og skygget for egenskapen under, så «sti == nil» var alltid usant og regningen ble
        // aldri merket «lagt til utbetaling» (gjennomgang 12.12.2026)
        FikenNettside(start: start) { metode, adresse, body, status in
            Task {
                _ = try? await API.rpc("fiken_kartlegg", ["p_app": app, "p_metode": metode, "p_sti": adresse,
                                                         "p_body": body, "p_status": status])
            }
            if self.sti == nil, !tilBank, Self.lagtTilUtbetaling(metode: metode, adresse: adresse, status: status, kjopId: kjopId) {
                tilBank = true
                if let r = regningId { Task { await merkTilBank(r) } }
            }
        } aritma: { status in
            aritmaStatus = status
        } sjekk: { id in
            await kanBetales(id)
        }
        .ignoresSafeArea(edges: .bottom)
        .navigationTitle(sti != nil ? "Godkjenn utbetalinger" : tilBank ? "Lagt til utbetaling" : "Fiken")
        // Status i tittelfeltet, ikke en egen linje (designreglene): hva som skjedde, og hva Tor gjør nå
        .navigationSubtitle(aritmaStatus ?? (sti != nil ? "Kryss av og trykk «Godkjenn betalinger»" : tilBank ? "Godkjenn med SMS-koden i Fiken" : registrertNa ? "Registrert – trykk «Betal» på kjøpet" : "Trykk «Betal» på kjøpet"))
        .tittelInline()
        .feilBanner($tilBankFeil, sted: "fiken-betaling") {
            // Banneret kan også gjelde dobbeltsjekken – da er ingenting lagt til utbetaling, og regningen skal ikke merkes
            if tilBank, let r = regningId { Task { await merkTilBank(r) } }
        }
        #if os(macOS)
        .frame(minWidth: 900, minHeight: 680)
        #endif
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Ferdig") { ferdig(); lukk() }
            }
            ToolbarItem(placement: .primaryAction) {
                Button { visAritma = true } label: { Label("Aritma-innlogging", systemImage: "key") }
            }
        }
        .sheet(isPresented: $visAritma) {
            AritmaInnloggingArk { aritmaStatus = AritmaInnlogging.hent() == nil ? nil : "Fyller inn Aritma-innloggingen" }
        }
        .sensoryFeedback(.success, trigger: tilBank)
    }

    /// Bare Fikens eget kall for «Legg til utbetaling» på akkurat dette kjøpet teller (feiljakt 2026-12-12-gk-felles-13).
    /// Før holdt det med ord som «aritma», «betal» eller «godkjenn» hvor som helst i adressen – også sporingskall fra
    /// Google med sidetittelen i adressen. Kallet ser slik ut (fiken_kartlegging 12.12.2026):
    /// POST fiken.no/data/foretak/<foretak>/handel/<kjøp-id>/sendbetaling
    @MainActor static func lagtTilUtbetaling(metode: String, adresse: String, status: Int, kjopId: Int?) -> Bool {
        guard metode == "POST" || metode == "PUT", (200..<300).contains(status),
              let url = URL(string: adresse), let vert = url.host?.lowercased(),
              vert == "fiken.no" || vert == "www.fiken.no" else { return false }
        let deler = url.path.lowercased().split(separator: "/").map(String.init)
        guard let i = deler.lastIndex(of: "sendbetaling"), i >= 2, deler[i - 2] == "handel",
              deler.prefix(3) == ["data", "foretak", FikenWeb.foretak.lowercased()] else { return false }
        if let kjopId { return deler[i - 1] == String(kjopId) }
        return Int(deler[i - 1]) != nil
    }

    /// Kjøpet i Fiken (web-id = API-ets purchaseId), ellers forsiden
    private var start: URL {
        let rot = "https://fiken.no/foretak/\(FikenWeb.foretak)/"
        if let sti { return URL(string: rot + sti)! }
        if let kjopId { return URL(string: rot + "handel/kjop/\(kjopId)")! }
        return URL(string: rot)!
    }
}

/// Nettvisning av fiken.no med Brevs Fiken-innlogging, som melder fra om kall og sideskift (til kartleggingen)
#if os(iOS)
private typealias BetalRepresentable = UIViewRepresentable
#else
private typealias BetalRepresentable = NSViewRepresentable
#endif

private struct FikenNettside: BetalRepresentable {
    let start: URL
    /// metode («POST», «PUT», «DELETE» eller «NAV» for sideskift), sti, body, HTTP-status
    var logg: (String, String, String, Int) -> Void
    /// Ny status for Aritma-innloggingen (nil = ingen)
    var aritma: (String?) -> Void
    /// Kalles før Fiken legger et kjøp til utbetaling. false = kallet stoppes.
    var sjekk: @MainActor (Int) async -> Bool

    #if os(iOS)
    func makeUIView(context: Context) -> WKWebView { lag(context) }
    func updateUIView(_ w: WKWebView, context: Context) {}
    static func dismantleUIView(_ w: WKWebView, coordinator: Delegat) {
        w.configuration.userContentController.removeScriptMessageHandler(forName: "kart")
        w.configuration.userContentController.removeScriptMessageHandler(forName: "aritma")
        w.configuration.userContentController.removeScriptMessageHandler(forName: "betalsjekk", contentWorld: .page)
    }
    #else
    func makeNSView(context: Context) -> WKWebView { lag(context) }
    func updateNSView(_ w: WKWebView, context: Context) {}
    static func dismantleNSView(_ w: WKWebView, coordinator: Delegat) {
        w.configuration.userContentController.removeScriptMessageHandler(forName: "kart")
        w.configuration.userContentController.removeScriptMessageHandler(forName: "aritma")
        w.configuration.userContentController.removeScriptMessageHandler(forName: "betalsjekk", contentWorld: .page)
    }
    #endif

    private func lag(_ context: Context) -> WKWebView {
        let k = WKWebViewConfiguration()
        k.websiteDataStore = .default()
        // Fiken åpner godkjenningen (SMS-koden) i et nytt vindu – uten dette skjedde ingenting (Tor 7.12.2026)
        k.preferences.javaScriptCanOpenWindowsAutomatically = true
        let js = """
        (function(){
          // Innholdet sendes bare fra Fikens egne sider, og aldri fra innlogging/kode-kall – ellers kunne passord og
          // SMS-koder (også fra bankkoblingen i nytt vindu) havne i kartleggingstabellen. Adressen sendes som før.
          const hemmelig = (u) => !/(^|\\.)fiken\\.no$/i.test(location.hostname) || /logg-?inn|login|auth|passord|password|otp|token|kode/i.test(String(u));
          const send = (m,u,b,s) => { try { window.webkit.messageHandlers.kart.postMessage({m:m,u:String(u),b:(b==null||hemmelig(u))?'':String(b).slice(0,20000),s:s}); } catch(e){} };
          // «Legg til utbetaling» venter på svaret fra appen: er samme regning betalt på et annet kjøp? (ko4-regnskap-7)
          const kjop = (m,u) => { if (m==='GET' || !/(^|\\.)fiken\\.no$/i.test(location.hostname)) return null;
            const t = /\\/handel\\/(\\d+)\\/sendbetaling(?:[/?#]|$)/i.exec(String(u)); return t ? Number(t[1]) : null; };
          const kan = async (id) => { try { return (await window.webkit.messageHandlers.betalsjekk.postMessage({id:id})) === true; } catch(e){ return false; } };
          const f = window.fetch;
          window.fetch = async function(i, o){ const m=((o&&o.method)||(i&&i.method)||'GET').toUpperCase();
            const k = kjop(m, (i&&i.url)||i);
            if (k!==null && !(await kan(k))) throw new TypeError('Stoppet: regningen kan være betalt fra før');
            const r = await f.apply(this, arguments);
            if (m!=='GET') send(m, (i&&i.url)||i, o&&o.body, r.status); return r; };
          const op = XMLHttpRequest.prototype.open, sd = XMLHttpRequest.prototype.send;
          XMLHttpRequest.prototype.open = function(m,u){ this._m=String(m).toUpperCase(); this._u=u; return op.apply(this, arguments); };
          XMLHttpRequest.prototype.send = function(b){
            const k = kjop(this._m, this._u);
            if (k!==null && !this._sjekket) {
              kan(k).then(ok => { if (ok) { this._sjekket = true; try { this.send(b); return; } catch(e){} }
                this.dispatchEvent(new ProgressEvent('error')); this.dispatchEvent(new ProgressEvent('loadend')); });
              return;
            }
            this._sjekket = false;
            if (this._m!=='GET') this.addEventListener('loadend', ()=>send(this._m,this._u,b,this.status)); return sd.apply(this, arguments); };
          // Adresseendring meldes når den skjer (pushState/replaceState/popstate), ikke ved å spørre hvert 700. ms
          // (gjennomgang 21.12.2026: unødig batteribruk mens siden står åpen)
          let sist = location.href;
          const sjekk = () => { if (location.href!==sist){ sist=location.href; send('NAV', sist, '', 200); } };
          ['pushState','replaceState'].forEach(n => { const o = history[n]; history[n] = function(){ const r = o.apply(this, arguments); sjekk(); return r; }; });
          window.addEventListener('popstate', sjekk); window.addEventListener('hashchange', sjekk);
        })();
        """
        k.userContentController.addUserScript(WKUserScript(source: js, injectionTime: .atDocumentStart, forMainFrameOnly: false))
        k.userContentController.add(SvakKartHandterer(context.coordinator), name: "kart")
        k.userContentController.addScriptMessageHandler(BetalSjekk(sjekk), contentWorld: .page, name: "betalsjekk")
        // Aritma (bankkoblingen Fiken åpner i et nytt vindu): spør etter brukernavn/passord når feltene står tomme
        k.userContentController.addUserScript(WKUserScript(source: AritmaInnlogging.skript, injectionTime: .atDocumentEnd, forMainFrameOnly: false))
        k.userContentController.add(SvakKartHandterer(context.coordinator), name: "aritma")
        let w = WKWebView(frame: .zero, configuration: k)
        w.customUserAgent = FikenWeb.nettleser
        w.allowsBackForwardNavigationGestures = true
        w.uiDelegate = context.coordinator
        w.navigationDelegate = context.coordinator
        w.load(URLRequest(url: start, timeoutInterval: 20))
        return w
    }
    func makeCoordinator() -> Delegat { Delegat(logg, aritma) }

    final class Delegat: NSObject, WKScriptMessageHandler, WKUIDelegate, WKNavigationDelegate {
        let logg: (String, String, String, Int) -> Void
        let aritma: (String?) -> Void
        init(_ logg: @escaping (String, String, String, Int) -> Void, _ aritma: @escaping (String?) -> Void) {
            self.logg = logg; self.aritma = aritma
        }
        /// Hvor mange ganger hvert felt er fylt inn med den lagrede innloggingen. Spør Aritma igjen etter
        /// et innfylt passord, ble det avvist – da fylles ingenting mer inn før innloggingen er endret.
        private var fylt: [String: Int] = [:]
        private var sistBrukt: AritmaInnlogging.Data?

        // MARK: Hvor nettvisningen får gå (gjennomgang 21.12.2026)

        /// Bare vanlige nettsider (https, og about/blob/data for Fikens egne rammer og nedlastinger). Andre adresser
        /// – app-lenker, tel:, mailto: og ukryptert http – åpnes ikke fra Fiken-siden.
        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void) {
            let skjema = navigationAction.request.url?.scheme?.lowercased() ?? ""
            decisionHandler(["https", "about", "blob", "data"].contains(skjema) ? .allow : .cancel)
        }

        // MARK: Nye vinduer og dialoger fra Fiken

        /// Nytt vindu (window.open / target=_blank): vises oppå siden i samme nettvisning, så Fiken-siden
        /// bak beholder koblingen til det (window.opener) og får svaret når godkjenningen er ferdig.
        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                     for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            let ny = WKWebView(frame: webView.bounds, configuration: configuration)
            ny.customUserAgent = webView.customUserAgent
            ny.uiDelegate = self
            ny.navigationDelegate = self
            #if os(iOS)
            ny.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            #else
            ny.autoresizingMask = [.width, .height]
            #endif
            webView.addSubview(ny)
            logg("NAV", navigationAction.request.url?.absoluteString ?? "nytt vindu", "", 200)
            return ny
        }

        /// Vinduet lukker seg selv (window.close) når godkjenningen er ferdig
        func webViewDidClose(_ webView: WKWebView) {
            if webView.superview is WKWebView { webView.removeFromSuperview(); aritma(nil) }
        }

        func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
                     initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
            Self.vis(message, avbryt: false) { _ in completionHandler() }
        }

        func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                     initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
            Self.vis(message, avbryt: true, svar: completionHandler)
        }

        private static func vis(_ tekst: String, avbryt: Bool, svar: @escaping (Bool) -> Void) {
            #if os(iOS)
            let a = UIAlertController(title: nil, message: tekst, preferredStyle: .alert)
            if avbryt { a.addAction(UIAlertAction(title: "Avbryt", style: .cancel) { _ in svar(false) }) }
            a.addAction(UIAlertAction(title: avbryt ? "Godkjenn i Fiken" : "Lukk meldingen", style: .default) { _ in svar(true) })
            let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first { $0.activationState == .foregroundActive }
            var topp = scene?.keyWindow?.rootViewController
            while let neste = topp?.presentedViewController { topp = neste }
            guard let topp else { svar(!avbryt); return }
            topp.present(a, animated: true)
            #else
            let a = NSAlert()
            a.messageText = tekst
            a.addButton(withTitle: avbryt ? "Godkjenn i Fiken" : "Lukk meldingen")
            if avbryt { a.addButton(withTitle: "Avbryt") }
            svar(a.runModal() == .alertFirstButtonReturn)
            #endif
        }

        func userContentController(_ c: WKUserContentController, didReceive message: WKScriptMessage) {
            guard let d = message.body as? [String: Any] else { return }
            if message.name == "aritma" { aritmaSporsmal(message, behov: d["behov"] as? String ?? ""); return }
            logg(d["m"] as? String ?? "", d["u"] as? String ?? "", d["b"] as? String ?? "", (d["s"] as? NSNumber)?.intValue ?? 0)
        }
    }
}

extension FikenNettside.Delegat {
    /// Aritma spør etter brukernavn eller passord: fyll inn fra nøkkelringen, bare i Aritmas egne sider
    fileprivate func aritmaSporsmal(_ message: WKScriptMessage, behov: String) {
        // Bare Aritmas egne domener over https – ikke alle verter der navnet inneholder «aritma» (gjennomgang 21.12.2026)
        let opphav = message.frameInfo.securityOrigin
        guard AritmaInnlogging.erAritma(vert: opphav.host, protokoll: opphav.protocol) else {
            if opphav.host.lowercased().contains("aritma") {
                Feillogg.logg("Aritma", "Ukjent Aritma-adresse – innloggingen ble ikke fylt inn", detaljer: ["vert": opphav.host])
                aritma("Ukjent Aritma-adresse – skriv innloggingen selv")
            }
            return
        }
        guard behov == "bruker" || behov == "passord", let w = message.webView else { return }
        guard let d = AritmaInnlogging.hent() else {
            aritma("Trykk nøkkelen for å lagre Aritma-innloggingen"); return
        }
        if d != sistBrukt { fylt = [:]; sistBrukt = d }
        let grense = behov == "passord" ? 1 : 2
        if fylt[behov, default: 0] >= grense {
            aritma(behov == "passord" ? "Aritma godtok ikke passordet – trykk nøkkelen" : "Aritma godtok ikke brukernavnet – trykk nøkkelen")
            return
        }
        fylt[behov, default: 0] += 1
        aritma("Fyller inn Aritma-innloggingen")
        w.callAsyncJavaScript("return window.__torAritma ? window.__torAritma(b, p) : 'ingen'",
                              arguments: ["b": d.bruker, "p": d.passord], in: message.frameInfo, in: .page) { [weak self] r in
            if case .success(let v) = r, (v as? String) == "ok" {
                if behov == "passord" { self?.aritma("Skriv koden fra SMS-en") }
            }
        }
    }
}

/// Aritma-innloggingen (Tor 12.12.2026). Ligger i nøkkelringen på denne enheten (ikke iCloud eller sikkerhetskopi),
/// og kan bare leses når telefonen er låst opp. Fylles inn når Aritma ber om den, så Tor bare skriver SMS-koden.
enum AritmaInnlogging {
    struct Data: Codable, Equatable { var bruker: String; var passord: String }
    private static let tjeneste = "no.sparhell.aritma"

    private static var sok: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: tjeneste,
         kSecAttrAccount as String: "aritma"]
    }

    static func hent() -> Data? {
        if ProcessInfo.processInfo.arguments.contains("-skjermbilde") { return nil }
        var q = sok
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var svar: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &svar) == errSecSuccess, let data = svar as? Foundation.Data else { return nil }
        return try? JSONDecoder().decode(Data.self, from: data)
    }

    @discardableResult static func lagre(_ d: Data) -> Bool {
        if ProcessInfo.processInfo.arguments.contains("-skjermbilde") { return true }
        guard let data = try? JSONEncoder().encode(d) else { return false }
        SecItemDelete(sok as CFDictionary)
        var q = sok
        q[kSecValueData as String] = data
        #if os(iOS)
        q[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        #endif
        return SecItemAdd(q as CFDictionary, nil) == errSecSuccess
    }

    static func slett() { if !ProcessInfo.processInfo.arguments.contains("-skjermbilde") { SecItemDelete(sok as CFDictionary) } }

    /// Aritmas egne domener. Innloggingen fylles bare inn her, og bare over https.
    static let domener = ["aritma.no", "aritma.com", "aritma.io", "aritma.net"]
    static func erAritma(vert: String, protokoll: String) -> Bool {
        let v = vert.lowercased()
        return protokoll.lowercased() == "https" && domener.contains { v == $0 || v.hasSuffix("." + $0) }
    }

    /// Kjøres i alle sider og rammer, men gjør bare noe på Aritmas sider. Meldingen inneholder bare hvilket felt
    /// som mangler – brukernavn og passord sendes inn fra appen til Aritma-rammen og ligger aldri i skriptet.
    static let skript = #"""
    (function(){
      if (location.protocol !== 'https:' || !/(^|\.)aritma\.(no|com|io|net)$/i.test(location.hostname)) return;
      const synlig = e => e && e.offsetParent !== null && !e.disabled && !e.readOnly;
      const kode = /otp|one-time|kode|code|sms|token|pin/i;
      const tekst = i => [i.name, i.id, i.autocomplete, i.placeholder, i.getAttribute('aria-label'),
        (i.labels && i.labels[0] && i.labels[0].textContent)].filter(Boolean).join(' ');
      const finn = () => {
        const ins = Array.from(document.querySelectorAll('input')).filter(synlig);
        const pw = ins.find(i => i.type === 'password' && !kode.test(tekst(i)));
        const bruker = ins.find(i => ['text', 'email', ''].includes(i.type) && !kode.test(tekst(i)) &&
          (i.autocomplete === 'username' || /user|bruker|login|ident|e-?post|email/i.test(tekst(i))));
        ins.forEach(i => { if (i !== pw && i !== bruker && i.type !== 'checkbox' && kode.test(tekst(i))) {
          i.setAttribute('autocomplete', 'one-time-code'); i.setAttribute('inputmode', 'numeric'); } });
        return { pw: pw, bruker: bruker };
      };
      let sist = 0;
      const se = () => {
        const f = finn();
        const behov = f.pw && !f.pw.value ? 'passord' : (f.bruker && !f.bruker.value && !f.pw ? 'bruker' : null);
        if (!behov || Date.now() - sist < 2500) return;
        sist = Date.now();
        try { window.webkit.messageHandlers.aritma.postMessage({ behov: behov }); } catch (e) {}
      };
      // Ser etter feltene når siden endrer seg, ikke hvert 600. ms (gjennomgang 21.12.2026)
      let venter = false;
      new MutationObserver(() => { if (venter) return; venter = true; setTimeout(() => { venter = false; se(); }, 300); })
        .observe(document.documentElement, { childList: true, subtree: true, attributes: true, attributeFilter: ['style', 'class', 'hidden'] });
      se();
      window.__torAritma = function(b, p) {
        const f = finn();
        const sett = (el, v) => {
          const s = Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set;
          el.focus(); s.call(el, v);
          el.dispatchEvent(new Event('input', { bubbles: true }));
          el.dispatchEvent(new Event('change', { bubbles: true }));
        };
        if (f.bruker && !f.bruker.value) sett(f.bruker, b);
        if (f.pw && !f.pw.value) sett(f.pw, p);
        const felt = f.pw || f.bruker;
        if (!felt) return 'ingen';
        setTimeout(() => {
          const form = felt.form;
          const knapp = (form && form.querySelector('button[type=submit],input[type=submit]')) ||
            Array.from(document.querySelectorAll('button')).filter(synlig)
              .find(x => /fortsett|logg inn|neste|continue|log in|sign in/i.test(x.textContent));
          if (knapp) knapp.click(); else if (form) { form.requestSubmit ? form.requestSubmit() : form.submit(); }
        }, 400);
        return 'ok';
      };
    })();
    """#
}

/// Arket bak nøkkelen på Fiken-siden: brukernavn og passord til Aritma
struct AritmaInnloggingArk: View {
    var lagret: () -> Void
    @Environment(\.dismiss) private var lukk
    @State private var bruker = ""
    @State private var passord = ""
    @State private var finnes = false
    @State private var ferdig = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Brukernavn", text: $bruker)
                        .textContentType(.username)
                        .autocorrectionDisabled()
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        #endif
                    SecureField("Passord", text: $passord)
                        .textContentType(.password)
                } footer: {
                    Text("Fylles inn hver gang Aritma spør. Du skriver bare SMS-koden.")
                }
                Section {
                    if finnes {
                        Button("Slett innloggingen", role: .destructive) {
                            AritmaInnlogging.slett(); ferdig = true; lagret(); lukk()
                        }
                    }
                } footer: {
                    #if os(iOS)
                    Text("Ligger i nøkkelringen på denne iPhonen.")
                    #else
                    Text("Ligger i nøkkelringen på denne Macen.")
                    #endif
                }
            }
            .navigationTitle("Aritma-innlogging")
            .tittelInline()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Avbryt") { ferdig = true; lukk() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Lagre") { lagre(); lukk() }
                        .disabled(bruker.isEmpty || passord.isEmpty)
                }
            }
        }
        .onAppear {
            if let d = AritmaInnlogging.hent() { bruker = d.bruker; passord = d.passord; finnes = true }
        }
        // Lukket ved å dra arket ned: det som er skrevet, lagres (autolagring). «Avbryt» lagrer ikke.
        .onDisappear { if !ferdig { lagre() } }
    }

    private func lagre() {
        guard !ferdig else { return }
        ferdig = true
        let b = bruker.trimmingCharacters(in: .whitespaces)
        guard !b.isEmpty, !passord.isEmpty else { return }
        AritmaInnlogging.lagre(.init(bruker: b, passord: passord))
        lagret()
    }
}

/// Nettvisningen holder på håndtereren; denne hindrer at den aldri frigjøres
private final class SvakKartHandterer: NSObject, WKScriptMessageHandler {
    weak var mal: WKScriptMessageHandler?
    init(_ mal: WKScriptMessageHandler) { self.mal = mal }
    func userContentController(_ c: WKUserContentController, didReceive message: WKScriptMessage) {
        mal?.userContentController(c, didReceive: message)
    }
}

/// Svarer nettsiden på om et kjøp kan legges til utbetaling. Bare Fikens egne sider får spørre.
private final class BetalSjekk: NSObject, WKScriptMessageHandlerWithReply {
    let sjekk: @MainActor (Int) async -> Bool
    init(_ sjekk: @escaping @MainActor (Int) async -> Bool) { self.sjekk = sjekk }
    func userContentController(_ c: WKUserContentController, didReceive message: WKScriptMessage) async -> (Any?, String?) {
        let vert = message.frameInfo.securityOrigin.host.lowercased()
        guard vert == "fiken.no" || vert.hasSuffix(".fiken.no"),
              let id = ((message.body as? [String: Any])?["id"] as? NSNumber)?.intValue, id > 0 else { return (false, nil) }
        return (await sjekk(id), nil)
    }
}
