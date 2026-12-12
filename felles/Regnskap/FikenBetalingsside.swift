import SwiftUI
import WebKit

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

    var body: some View {
        // Parameteren het «sti» og skygget for egenskapen under, så «sti == nil» var alltid usant og regningen ble
        // aldri merket «lagt til utbetaling» (gjennomgang 12.12.2026)
        FikenNettside(start: start) { metode, adresse, body, status in
            Task {
                _ = try? await API.rpc("fiken_kartlegg", ["p_app": app, "p_metode": metode, "p_sti": adresse,
                                                         "p_body": body, "p_status": status])
            }
            let s = adresse.lowercased()
            if self.sti == nil, metode != "NAV", status > 0, status < 400, !tilBank,
               ["betal", "utbetal", "remitt", "betalingsfil", "aritma", "bankoverf", "tilbank", "godkjenn"].contains(where: { s.contains($0) }) {
                tilBank = true
                if let r = regningId { Task { _ = try? await API.rpc("regnskap_regning_til_bank", ["p_id": r]) } }
            }
        }
        .ignoresSafeArea(edges: .bottom)
        .navigationTitle(sti != nil ? "Godkjenn utbetalinger" : tilBank ? "Lagt til utbetaling" : "Fiken")
        // Status i tittelfeltet, ikke en egen linje (designreglene): hva som skjedde, og hva Tor gjør nå
        .navigationSubtitle(sti != nil ? "Kryss av og trykk «Godkjenn betalinger»" : tilBank ? "Godkjenn med SMS-koden i Fiken" : registrertNa ? "Registrert – trykk «Betal» på kjøpet" : "Trykk «Betal» på kjøpet")
        .tittelInline()
        #if os(macOS)
        .frame(minWidth: 900, minHeight: 680)
        #endif
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Ferdig") { ferdig(); lukk() }
            }
        }
        .sensoryFeedback(.success, trigger: tilBank)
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

    #if os(iOS)
    func makeUIView(context: Context) -> WKWebView { lag(context) }
    func updateUIView(_ w: WKWebView, context: Context) {}
    static func dismantleUIView(_ w: WKWebView, coordinator: Delegat) {
        w.configuration.userContentController.removeScriptMessageHandler(forName: "kart")
    }
    #else
    func makeNSView(context: Context) -> WKWebView { lag(context) }
    func updateNSView(_ w: WKWebView, context: Context) {}
    static func dismantleNSView(_ w: WKWebView, coordinator: Delegat) {
        w.configuration.userContentController.removeScriptMessageHandler(forName: "kart")
    }
    #endif

    private func lag(_ context: Context) -> WKWebView {
        let k = WKWebViewConfiguration()
        k.websiteDataStore = .default()
        // Fiken åpner godkjenningen (SMS-koden) i et nytt vindu – uten dette skjedde ingenting (Tor 7.12.2026)
        k.preferences.javaScriptCanOpenWindowsAutomatically = true
        let js = """
        (function(){
          const send = (m,u,b,s) => { try { window.webkit.messageHandlers.kart.postMessage({m:m,u:String(u),b:b==null?'':String(b).slice(0,20000),s:s}); } catch(e){} };
          const f = window.fetch;
          window.fetch = async function(i, o){ const m=((o&&o.method)||(i&&i.method)||'GET').toUpperCase(); const r = await f.apply(this, arguments);
            if (m!=='GET') send(m, (i&&i.url)||i, o&&o.body, r.status); return r; };
          const op = XMLHttpRequest.prototype.open, sd = XMLHttpRequest.prototype.send;
          XMLHttpRequest.prototype.open = function(m,u){ this._m=String(m).toUpperCase(); this._u=u; return op.apply(this, arguments); };
          XMLHttpRequest.prototype.send = function(b){ if (this._m!=='GET') this.addEventListener('loadend', ()=>send(this._m,this._u,b,this.status)); return sd.apply(this, arguments); };
          let sist = location.href; setInterval(()=>{ if (location.href!==sist){ sist=location.href; send('NAV', sist, '', 200); } }, 700);
        })();
        """
        k.userContentController.addUserScript(WKUserScript(source: js, injectionTime: .atDocumentStart, forMainFrameOnly: false))
        k.userContentController.add(SvakKartHandterer(context.coordinator), name: "kart")
        let w = WKWebView(frame: .zero, configuration: k)
        w.customUserAgent = FikenWeb.nettleser
        w.allowsBackForwardNavigationGestures = true
        w.uiDelegate = context.coordinator
        w.load(URLRequest(url: start, timeoutInterval: 20))
        return w
    }
    func makeCoordinator() -> Delegat { Delegat(logg) }

    final class Delegat: NSObject, WKScriptMessageHandler, WKUIDelegate {
        let logg: (String, String, String, Int) -> Void
        init(_ logg: @escaping (String, String, String, Int) -> Void) { self.logg = logg }

        // MARK: Nye vinduer og dialoger fra Fiken

        /// Nytt vindu (window.open / target=_blank): vises oppå siden i samme nettvisning, så Fiken-siden
        /// bak beholder koblingen til det (window.opener) og får svaret når godkjenningen er ferdig.
        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                     for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            let ny = WKWebView(frame: webView.bounds, configuration: configuration)
            ny.customUserAgent = webView.customUserAgent
            ny.uiDelegate = self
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
            if webView.superview is WKWebView { webView.removeFromSuperview() }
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
            a.addAction(UIAlertAction(title: "OK", style: .default) { _ in svar(true) })
            let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first { $0.activationState == .foregroundActive }
            var topp = scene?.keyWindow?.rootViewController
            while let neste = topp?.presentedViewController { topp = neste }
            guard let topp else { svar(!avbryt); return }
            topp.present(a, animated: true)
            #else
            let a = NSAlert()
            a.messageText = tekst
            a.addButton(withTitle: "OK")
            if avbryt { a.addButton(withTitle: "Avbryt") }
            svar(a.runModal() == .alertFirstButtonReturn)
            #endif
        }

        func userContentController(_ c: WKUserContentController, didReceive message: WKScriptMessage) {
            guard let d = message.body as? [String: Any] else { return }
            logg(d["m"] as? String ?? "", d["u"] as? String ?? "", d["b"] as? String ?? "", (d["s"] as? NSNumber)?.intValue ?? 0)
        }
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
