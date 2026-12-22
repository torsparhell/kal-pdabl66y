import SwiftUI
import WebKit

/// «Forsinkelser tog / Lok til stamme» (Microsoft Forms): fylles ut under klargjøring, 40 min før avgang.
/// Ja/Nei i Dagsverk fyller ut og sender skjemaet i bakgrunnen (SkjemaSender) og melder tilbake.
/// Går noe galt, kan du åpne det utfylte skjemaet i et ark og trykke Send selv.
struct SkjemaRequest: Identifiable {
    let id = UUID()
    let svar: String   // "ja" / "nei"
    let tog: String
    let dato: String   // ÅÅÅÅ-MM-DD
    var auto = false   // true: trykk Send og meld tilbake
    var vent = false   // true (med auto): fyll ut, men trykk ikke Send før `__jobbSkjemaSend` er satt

    var key: String { "\(tog)|\(dato)" }

    /// Lenken legges inn under Innstillinger → Interne adresser (står ikke i koden)
    static var url: URL { Oppsett.skjemaURL ?? URL(string: "about:blank")! }

    @MainActor
    func makeWebView(handler: WKScriptMessageHandler?) -> WKWebView {
        let cfg = WKWebViewConfiguration()
        cfg.websiteDataStore = .default()   // samme Microsoft-innlogging som SharePoint-fanen
        cfg.applicationNameForUserAgent = "Version/26.0 Mobile/15E148 Safari/604.1"
        let data = (try? JSONSerialization.data(withJSONObject: ["svar": svar, "tog": tog, "dato": dato, "auto": auto, "vent": vent])) ?? Data("{}".utf8)
        let ucc = cfg.userContentController
        ucc.addUserScript(WKUserScript(source: "window.__jobbSkjema = \(String(decoding: data, as: UTF8.self));",
                                       injectionTime: .atDocumentStart, forMainFrameOnly: true))
        if let url = Bundle.main.url(forResource: "skjema-utfyll", withExtension: "js") ?? Bundle.main.url(forResource: "skjema-utfyll", withExtension: "js", subdirectory: "Scripts"),
           let js = try? String(contentsOf: url, encoding: .utf8) {
            ucc.addUserScript(WKUserScript(source: js, injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        }
        if let handler { ucc.add(handler, name: "jobbSkjema") }
        let v = WKWebView(frame: CGRect(x: 0, y: 0, width: 393, height: 852), configuration: cfg)
        v.load(URLRequest(url: Self.url))
        return v
    }
}

/// Sender skjemaet i et usynlig nettvindu og gir svaret tilbake.
@MainActor
final class SkjemaSender: NSObject, WKScriptMessageHandler {
    private var web: WKWebView?
    private var done: ((Bool, String, String, Bool) -> Void)?
    private var timeout: Task<Void, Never>?

    /// Åpne og fyll ut skjemaet uten å sende det, mens angrefristen går. Etterpå kommer enten `send` eller `avbryt`.
    func klargjor(_ req: SkjemaRequest) { apne(req, vent: true) }

    /// Tor angret: ingenting er sendt
    func avbryt() { lukk() }

    /// `usikker`: Send kan være trykket uten at bekreftelsen kom – skjemaet kan alt være sendt (kodegjennomgang 21.12.2026)
    func send(_ req: SkjemaRequest, done: @escaping (_ ok: Bool, _ melding: String, _ oppsummering: String, _ usikker: Bool) -> Void) {
        self.done = done
        if let web {
            // Klargjort: si fra at det kan sendes. Skriptet legges også inn for neste side, i tilfelle skjemaet laster ennå.
            let js = "window.__jobbSkjemaSend = true;"
            web.configuration.userContentController.addUserScript(WKUserScript(source: js, injectionTime: .atDocumentStart, forMainFrameOnly: true))
            web.evaluateJavaScript(js, in: nil, in: .page, completionHandler: nil)
        } else {
            // Ikke klargjort, eller klargjøringen gikk ikke (da er ingenting sendt): åpne og send fra start, som før
            apne(req, vent: false)
        }
        timeout = Task { [weak self] in
            try? await Task.sleep(for: .seconds(60))
            guard !Task.isCancelled else { return }
            self?.finish(false, "Fikk ikke svar fra skjemaet i tide – det kan likevel være sendt", "", usikker: true)
        }
    }

    private func apne(_ req: SkjemaRequest, vent: Bool) {
        var r = req; r.auto = true; r.vent = vent
        let v = r.makeWebView(handler: WeakHandler(self))
        // Siden må ligge i et vindu for at nedtrekkslisten skal få plass og tegnes
        v.alpha = 0.01
        v.isUserInteractionEnabled = false
        if let win = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first {
            win.insertSubview(v, at: 0)
        }
        web = v
    }

    private func lukk() {
        timeout?.cancel()
        web?.configuration.userContentController.removeScriptMessageHandler(forName: "jobbSkjema")
        web?.removeFromSuperview()
        web = nil
    }

    nonisolated func userContentController(_ ucc: WKUserContentController, didReceive message: WKScriptMessage) {
        let d = message.body as? [String: Any] ?? [:]
        let ok = d["ok"] as? Bool ?? false, sendt = d["sendt"] as? Bool ?? false
        let msg = d["msg"] as? String ?? "", sum = d["oppsummering"] as? String ?? ""
        let usikker = d["usikker"] as? Bool ?? false
        Task { @MainActor in self.finish(ok && sendt, msg, sum, usikker: usikker) }
    }

    private func finish(_ ok: Bool, _ msg: String, _ sum: String, usikker: Bool = false) {
        // Klargjøringen gikk ikke, og fristen er ikke ute: ingenting er sendt. `send` prøver fra start.
        guard let done else { lukk(); return }
        self.done = nil
        lukk()
        done(ok, msg, sum, usikker)
    }
}

/// Unngår at nettvinduet holder på avsenderen.
final class WeakHandler: NSObject, WKScriptMessageHandler {
    weak var target: WKScriptMessageHandler?
    init(_ t: WKScriptMessageHandler) { target = t }
    func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage) { target?.userContentController(c, didReceive: m) }
}

/// Arket: skjemaet ferdig utfylt, du trykker Send selv.
struct SkjemaSheet: View {
    let req: SkjemaRequest
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            SkjemaWeb(req: req)
                .ignoresSafeArea(edges: .bottom)
                .navigationTitle("Lok til stamme – \(req.tog)")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Ferdig") { dismiss() } } }
        }
        .presentationDragIndicator(.visible)
    }
}

private struct SkjemaWeb: UIViewRepresentable {
    let req: SkjemaRequest
    func makeUIView(context: Context) -> WKWebView {
        var r = req; r.auto = false
        let v = r.makeWebView(handler: nil)
        v.allowsBackForwardNavigationGestures = true
        return v
    }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
