import SwiftUI
import WebKit
import Felles

/// Nettleser i Brev (Tor 3.12.2026): lenker fra e-post åpnes i et eget Brev-vindu, så du kan f.eks.
/// godkjenne en EHF-faktura i Fiken uten å forlate appen. Innloggingen huskes (Brevs egen nettleserlagring).
/// Verktøylinja som i Safari: tilbake, frem, last inn på nytt, adressen, del og «Åpne i Safari».
struct MacNettleser: View {
    let start: URL
    @StateObject private var side = NettleserSide()
    @Environment(\.openURL) private var openURL

    var body: some View {
        NettleserVisning(side: side, start: start)
            .navigationTitle(side.tittel.isEmpty ? (start.host ?? "Nettside") : side.tittel)
            .navigationSubtitle(side.url?.host ?? start.host ?? "")
            .toolbar {
                ToolbarItemGroup(placement: .navigation) {
                    Button { side.webView?.goBack() } label: { Label("Tilbake", systemImage: "chevron.left") }
                        .disabled(!side.kanTilbake)
                        .keyboardShortcut("[", modifiers: .command)
                    Button { side.webView?.goForward() } label: { Label("Frem", systemImage: "chevron.right") }
                        .disabled(!side.kanFrem)
                        .keyboardShortcut("]", modifiers: .command)
                }
                ToolbarItemGroup {
                    if side.laster {
                        ProgressView().controlSize(.small)
                    }
                    Button { side.webView?.reload() } label: { Label("Last inn på nytt", systemImage: "arrow.clockwise") }
                        .keyboardShortcut("r", modifiers: .command)
                    ShareLink(item: side.url ?? start) { Label("Del", systemImage: "square.and.arrow.up") }
                    // Passord-appen fyller ikke ut i nettlesere inne i andre apper. Har siden et passordfelt,
                    // blir knappen tydelig, så du kan logge inn i Safari med Passord (Tor 3.12.2026).
                    if side.harPassordfelt {
                        Button { openURL(side.url ?? start) } label: { Label("Logg inn i Safari", systemImage: "key.fill") }
                            .buttonStyle(.borderedProminent)
                            .help("Passord fyller ikke ut her. Åpne siden i Safari for å logge inn med Passord.")
                    } else {
                        Button { openURL(side.url ?? start) } label: { Label("Åpne i Safari", systemImage: "safari") }
                            .help("Åpne siden i nettleseren din")
                    }
                }
            }
            .frame(minWidth: 700, minHeight: 500)
    }
}

@MainActor
final class NettleserSide: NSObject, ObservableObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
    @Published var tittel = ""
    @Published var harPassordfelt = false
    @Published var url: URL?
    @Published var kanTilbake = false
    @Published var kanFrem = false
    @Published var laster = false
    weak var webView: WKWebView?
    private var observasjoner: [NSKeyValueObservation] = []
    /// Hvor hver nedlasting havner, så den kan vises i Finder når den er ferdig

    func koble(_ w: WKWebView) {
        webView = w
        observasjoner = [
            w.observe(\.title) { [weak self] w, _ in Task { @MainActor in self?.tittel = w.title ?? "" } },
            w.observe(\.url) { [weak self] w, _ in Task { @MainActor in self?.url = w.url } },
            w.observe(\.canGoBack) { [weak self] w, _ in Task { @MainActor in self?.kanTilbake = w.canGoBack } },
            w.observe(\.canGoForward) { [weak self] w, _ in Task { @MainActor in self?.kanFrem = w.canGoForward } },
            w.observe(\.isLoading) { [weak self] w, _ in Task { @MainActor in self?.laster = w.isLoading } },
        ]
    }

    /// Siden melder fra når den har (eller ikke lenger har) et passordfelt
    func userContentController(_ c: WKUserContentController, didReceive message: WKScriptMessage) {
        harPassordfelt = (message.body as? Bool) ?? false
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) { harPassordfelt = false }

    /// Lenker som vil åpne nytt vindu (target=_blank), åpnes i samme vindu
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = navigationAction.request.url { webView.load(URLRequest(url: url)) }
        return nil
    }

    /// mailto:, tel: og FaceTime går til systemet når du selv trykker på lenken. Andre skjema (file:, smb:, vnc:, ssh: …)
    /// åpnes aldri, så en nettside ikke kan starte programmer eller koble til fildelinger (gjennomgangen 7.12.2026).
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void) {
        if action.shouldPerformDownload { decisionHandler(.download); return }   // «Last ned bilde» o.l.
        if let url = action.request.url, let s = url.scheme?.lowercased(),
           !["http", "https", "about", "blob", "data"].contains(s) {
            if ["mailto", "tel", "facetime", "facetime-audio"].contains(s), action.navigationType == .linkActivated {
                NSWorkspace.shared.open(url)
            }
            decisionHandler(.cancel)
            return
        }
        decisionHandler(.allow)
    }

    /// Nedlastinger (f.eks. en PDF fra Fiken) lagres i Nedlastinger
    func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse,
                 decisionHandler: @escaping @MainActor (WKNavigationResponsePolicy) -> Void) {
        if navigationResponse.canShowMIMEType { decisionHandler(.allow); return }
        // Programmer og installasjonsfiler lastes aldri ned av seg selv fra en lenke i en e-post (gk-brev-4-06):
        // banner med beskjed i stedet. Dokumenter (PDF fra Fiken o.l.) lastes ned som før.
        let navn = (navigationResponse.response.suggestedFilename ?? navigationResponse.response.url?.lastPathComponent ?? "").lowercased()
        let endelse = (navn as NSString).pathExtension
        if Self.programEndelser.contains(endelse) {
            decisionHandler(.cancel)
            NotificationCenter.default.post(name: .brevNedlastingFeilet,
                                            object: "Brev laster ikke ned programfiler (\(navn)). Åpne lenken i Safari hvis du stoler på den.")
            return
        }
        decisionHandler(.download)
    }

    private static let programEndelser: Set<String> = ["dmg", "pkg", "mpkg", "app", "exe", "msi", "bat", "cmd", "com", "scr",
        "command", "sh", "zsh", "bash", "jar", "workflow", "action", "scpt", "applescript", "terminal", "tool", "dylib",
        "iso", "img", "deb", "rpm", "ps1", "vbs", "js", "jse", "wsf", "hta", "lnk", "reg"]

    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
        download.delegate = MacNedlaster.delt
    }

    func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
        download.delegate = MacNedlaster.delt
    }
}

/// Nedlastinger fra Brevs nettleser og fra e-posten selv (høyreklikk → «Last ned bilde»). Alt lagres i Nedlastinger
/// og vises i Finder. Felles, så e-postvisningen og nettleseren oppfører seg likt (Tor 21.12.2026: «Last ned bilde»
/// lastet ikke ned – e-postvisningen avbrøt nedlastingen).
@MainActor
final class MacNedlaster: NSObject, WKDownloadDelegate {
    static let delt = MacNedlaster()
    private var nedlastinger: [ObjectIdentifier: URL] = [:]

    func download(_ download: WKDownload, decideDestinationUsing response: URLResponse, suggestedFilename: String,
                  completionHandler: @escaping @MainActor (URL?) -> Void) {
        guard let mappe = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first else {
            completionHandler(nil)
            return
        }
        // Finnes fila fra før (samme PDF to ganger), får den « (2)» – ellers feilet nedlastingen stille (feiljakt b12-09)
        let forslag = suggestedFilename.isEmpty ? "Bilde" : suggestedFilename
        let navn = (forslag as NSString).deletingPathExtension
        let endelse = (forslag as NSString).pathExtension
        var mål = mappe.appendingPathComponent(forslag)
        var nr = 2
        while FileManager.default.fileExists(atPath: mål.path) {
            mål = mappe.appendingPathComponent(endelse.isEmpty ? "\(navn) (\(nr))" : "\(navn) (\(nr)).\(endelse)")
            nr += 1
        }
        nedlastinger[ObjectIdentifier(download)] = mål
        completionHandler(mål)
    }

    /// Ferdig: vis fila i Finder, så du ser at noe ble lastet ned
    func downloadDidFinish(_ download: WKDownload) {
        if let mål = nedlastinger.removeValue(forKey: ObjectIdentifier(download)) {
            NSWorkspace.shared.activateFileViewerSelecting([mål])
        }
    }

    /// Feilet: feilbanneret øverst sier fra (før bare et pip, gk-brev-4-05), og feilen lagres i app_feil
    func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        let mål = nedlastinger.removeValue(forKey: ObjectIdentifier(download))
        guard !KalenderFeil.avbrutt(error) else { return }
        Feillogg.logg("nettleser-nedlasting", "Nedlastingen feilet: " + MailStore.describe(error),
                      detaljer: ["fil": mål?.lastPathComponent ?? "", "feil": String(describing: error)])
        MailStore.aktiv?.actionError = "Nedlastingen feilet: " + MailStore.describe(error)
    }
}

private struct NettleserVisning: NSViewRepresentable {
    let side: NettleserSide
    let start: URL

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()   // innloggingen huskes mellom gangene
        // Ser etter passordfelt (også de som dukker opp senere), så «Logg inn i Safari» kan vises
        let js = """
        (function(){ let sist = null;
          function sjekk(){ const har = !!document.querySelector('input[type=password]');
            if (har !== sist) { sist = har; window.webkit.messageHandlers.passord.postMessage(har); } }
          sjekk(); new MutationObserver(sjekk).observe(document.documentElement, {childList:true, subtree:true}); })();
        """
        config.userContentController.addUserScript(WKUserScript(source: js, injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        config.userContentController.add(SvakMeldingsmottaker(side), name: "passord")
        let w = WKWebView(frame: .zero, configuration: config)
        w.navigationDelegate = side
        w.uiDelegate = side
        w.allowsBackForwardNavigationGestures = true
        w.allowsMagnification = true
        side.koble(w)
        w.load(URLRequest(url: start))
        return w
    }

    func updateNSView(_ nsView: WKWebView, context: Context) {}
}

/// WKUserContentController holder mottakeren sterkt; denne hindrer at nettleservinduet aldri frigjøres
@MainActor
private final class SvakMeldingsmottaker: NSObject, WKScriptMessageHandler {
    weak var mål: (any WKScriptMessageHandler)?
    init(_ mål: any WKScriptMessageHandler) { self.mål = mål }
    func userContentController(_ c: WKUserContentController, didReceive message: WKScriptMessage) {
        mål?.userContentController(c, didReceive: message)
    }
}


extension Notification.Name {
    /// En nedlasting på Mac ble stoppet (programfil); objektet er meldingen. MainView viser den i feilbanneret.
    static let brevNedlastingFeilet = Notification.Name("brevNedlastingFeilet")
}
