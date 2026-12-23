import Foundation
import WebKit
import CryptoKit
import SwiftMail
#if os(iOS)
import UIKit
#endif

/// Siste målte høyde per e-post, så kortet åpnes i full høyde neste gang (ingen «lavt kort» som vokser)
enum HTMLHeightCache {
    private static let key = "brev.html.hoyde"
    private static var memory: [String: Double] = UserDefaults.standard.dictionary(forKey: key) as? [String: Double] ?? [:]

    static func get(_ id: String) -> CGFloat? { memory[id].map { CGFloat($0) } }

    /// Med skjult historikk er e-posten lavere, så de to visningene huskes hver for seg
    static func nøkkel(_ id: String, skjul: Bool) -> String { skjul ? id + "|s" : id }

    /// Høyden kortet åpnes med: slik den sist sto på skjermen, ellers slik den ble målt da den ble gjort ferdig
    @MainActor static func start(_ id: String, skjul: Bool) -> CGFloat? {
        get(nøkkel(id, skjul: skjul))
            ?? BodyDisk.ferdigHøyde(id, skjul: skjul, versjon: Ferdigstiller.versjon, bredde: Double(Ferdigstiller.bredde)).map { CGFloat($0) }
    }

    /// Lagres bare når høyden faktisk er endret – før ble hele lista skrevet til UserDefaults ved hver
    /// måling, mange ganger per e-post (feiljakt 2026-12-07-gj-b11-01)
    static func set(_ id: String, _ h: CGFloat) {
        guard memory[id] != Double(h) else { return }
        memory[id] = Double(h)
        if memory.count > 800 { memory = Dictionary(uniqueKeysWithValues: memory.suffix(600).map { ($0.key, $0.value) }) }
        UserDefaults.standard.set(memory, forKey: key)
    }
}

/// E-posten gjøres ferdig FØR den åpnes (Tor 23.12.2026: «jeg kan se at den blir bygget live … må du ha gjort det
/// på forhånd før jeg i det hele tatt klikker på den»). Gjelder all e-post som er lagret på enheten. Før kjørte ryddeskriptene (Historikk) først når e-posten
/// sto på skjermen, og teksten flyttet seg. Nå ryddes hver e-post i en usynlig nettvisning når den er
/// hentet, og resultatet lagres ved siden av e-posten (`BodyDisk`, slettes sammen med den). Leseren åpner den ferdige
/// siden; ryddeskriptene ser at den er merket og gjør ingenting.
///
/// Nettet er sperret i den usynlige visningen: bildene hentes bare av `ImageInliner`, etter innstillingen
/// «Hent bilder på forhånd», så avsenderen ikke ser at e-posten er klargjort.
///
/// Kan en e-post ikke lagres nøyaktig (ødelagt HTML), eller er den ikke klargjort ennå, viser leseren den først når
/// ryddingen er ferdig. Da er den tom et lite øyeblikk, men flytter seg ikke. Høyst ett sekund (Coordinator.startVakt).
@MainActor
final class Ferdigstiller: NSObject, WKNavigationDelegate {
    static let delt = Ferdigstiller()

    /// Det som står rundt e-posten i siden (stil før, svarknapper på Mac etter)
    struct Ramme: Sendable { let start: String; let slutt: String }

    /// Leseren på iPhone og Mac er forskjellig: hver app legger inn sin ved oppstart
    struct Leser {
        /// Nøyaktig den HTML-en leseren får for e-posten; nil = vises som vanlig tekst
        var html: (MailItem, Message) async -> String?
        /// (e-posten, historikken skjules, e-posten har historikk)
        var ramme: (MailItem, Bool, Bool) -> Ramme
        /// Skriptene leseren kjører, i samme rekkefølge
        var skript: [String]
        /// Skriptet som måler høyden
        var mål: String
        /// Stilen i siden: endres den, gjøres alle e-postene ferdige på nytt
        var stil: String
    }
    static var leser: Leser?

    /// Endrer noen ryddeskriptene eller stilen, blir de gamle ferdige sidene ugyldige av seg selv
    static let versjon: String = {
        let alt = (leser?.skript.joined() ?? "") + (leser?.mål ?? "") + (leser?.stil ?? "") + pakkSkript
        return SHA256.hash(data: Data(alt.utf8)).prefix(6).map { String(format: "%02x", $0) }.joined()
    }()

    /// Bredden e-posten sist ble vist i. Nettvisningen starter i den, så teksten ikke brytes på nytt når den vises
    static var bredde: CGFloat {
        get {
            let b = UserDefaults.standard.double(forKey: "brev.leserbredde")
            if b > 200 { return CGFloat(b) }
            #if os(iOS)
            return 366
            #else
            return 700
            #endif
        }
        set {
            guard newValue > 200, abs(newValue - bredde) > 0.5 else { return }
            UserDefaults.standard.set(Double(newValue), forKey: "brev.leserbredde")
        }
    }

    // MARK: Køen

    private var sist: Task<Void, Never>?

    /// Gjør én e-post ferdig. Én om gangen; gjør ingenting når den alt er ferdig.
    func gjørFerdig(_ item: MailItem, _ message: Message? = nil) async {
        let forrige = sist
        let ny = Task { @MainActor in
            await forrige?.value
            await self.ferdig(item, message)
        }
        sist = ny
        await ny.value
    }

    private func ferdig(_ item: MailItem, _ kjent: Message?) async {
        guard let leser = Self.leser, Self.iForgrunn else { return }
        let id = item.id, versjon = Self.versjon
        guard await Task.detached(priority: .utility, operation: { BodyDisk.trengerFerdig(id, versjon: versjon) }).value else { return }
        var hentet = kjent
        if hentet == nil { hentet = await Task.detached(priority: .utility) { BodyDisk.lagretId(item).flatMap { BodyDisk.load($0) } }.value }
        guard let message = hentet else { return }

        guard let html = await leser.html(item, message), html.utf8.count < 8_000_000 else {
            // Ren tekst (eller for stor): merkes, så den ikke leses på nytt ved hver oppdatering
            await Task.detached(priority: .utility) {
                BodyDisk.lagreFerdig("", id: id, skjul: false, versjon: versjon, bytes: 0, slutt: 0, historikk: false)
            }.value
            return
        }
        let (historikk, bilderFraNett) = await Task.detached(priority: .utility) {
            (Historikk.finnes(i: html), html.contains("src=\"http") || html.contains("src='http"))
        }.value
        // Den vanlige sist: finnes den, er alt gjort
        for skjul in historikk ? [true, false] : [false] {
            let ramme = leser.ramme(item, skjul, historikk)
            let side = await Task.detached(priority: .utility) {
                ramme.start + (skjul ? Historikk.skjult(html) : html) + ramme.slutt
            }.value
            guard let svar = await kjør(side, leser) else { return }   // prøves igjen neste gang
            // Mangler bilder fra nettet, er høyden ikke riktig ennå
            let høyde = bilderFraNett ? 0 : Double(svar.høyde), bredde = Double(svar.bredde)
            let bytes = html.utf8.count, slutt = ramme.slutt.utf8.count
            await Task.detached(priority: .utility) {
                BodyDisk.lagreFerdig(svar.html, id: id, skjul: skjul, versjon: versjon, bytes: bytes, slutt: slutt, historikk: historikk,
                                     høyde: høyde, bredde: bredde)
            }.value
        }
    }

    private static var iForgrunn: Bool {
        #if os(iOS)
        UIApplication.shared.applicationState != .background
        #else
        true
        #endif
    }

    // MARK: Den usynlige nettvisningen

    private var web: WKWebView?
    private var venter: CheckedContinuation<Bool, Never>?
    private var navigasjon: WKNavigation?

    private static let sperre = #"[{"trigger":{"url-filter":"^https?://"},"action":{"type":"block"}}]"#

    private func nettvisning(_ leser: Leser) async -> WKWebView? {
        if let web { return web }
        guard let regler = try? await WKContentRuleListStore.default()?
            .compileContentRuleList(forIdentifier: "brev-ferdig", encodedContentRuleList: Self.sperre) else { return nil }
        let oppsett = WKWebViewConfiguration()
        oppsett.defaultWebpagePreferences.allowsContentJavaScript = false
        oppsett.websiteDataStore = .nonPersistent()
        oppsett.userContentController.add(regler)
        for s in leser.skript {
            oppsett.userContentController.addUserScript(WKUserScript(source: s, injectionTime: .atDocumentEnd,
                                                                     forMainFrameOnly: true, in: .defaultClient))
        }
        let ny = WKWebView(frame: CGRect(x: 0, y: 0, width: Self.bredde, height: 800), configuration: oppsett)
        ny.navigationDelegate = self
        web = ny
        return ny
    }

    private func kjør(_ side: String, _ leser: Leser) async -> (html: String, høyde: CGFloat, bredde: CGFloat)? {
        guard let web = await nettvisning(leser) else { return nil }
        let bredde = Self.bredde
        web.frame.size.width = bredde
        let lastet = await withCheckedContinuation { (k: CheckedContinuation<Bool, Never>) in
            venter = k
            let nå = web.loadHTMLString(side, baseURL: nil)
            navigasjon = nå
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(8))
                if let self, self.navigasjon === nå { self.svar(false) }
            }
        }
        guard lastet else { return nil }
        let høyde: Double = await withCheckedContinuation { k in
            web.evaluateJavaScript(leser.mål, in: nil, in: .defaultClient) { r in
                k.resume(returning: ((try? r.get()) as? NSNumber)?.doubleValue ?? 0)
            }
        }
        let html: String? = await withCheckedContinuation { k in
            web.evaluateJavaScript(Self.pakkSkript, in: nil, in: .defaultClient) { r in
                k.resume(returning: (try? r.get()) as? String)
            }
        }
        guard let html else { return nil }
        return (html, CGFloat(høyde), bredde)
    }

    private func svar(_ ok: Bool) {
        let k = venter
        venter = nil
        navigasjon = nil
        k?.resume(returning: ok)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        if navigation === navigasjon { svar(true) }
    }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        if navigation === navigasjon { svar(false) }
    }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        web = nil
        svar(false)
    }
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void) {
        let skjema = action.request.url?.scheme?.lowercased() ?? "about"
        decisionHandler(["about", "data"].contains(skjema) ? .allow : .cancel)
    }

    /// Den ryddede siden som tekst, eller tom når den ikke blir nøyaktig den samme når den leses inn igjen.
    /// HTML tillater ikke blokker inne i `<p>`, men ryddingen legger «Navn · dato» der: slike avsnitt gjøres om til
    /// `<div>` med samme avstand og skrift, ellers ville teksten hoppet ut av avsnittet.
    static let pakkSkript = """
    (function () {
      var d = document.documentElement, b = document.body; if (!b) return '';
      b.style.zoom = '';
      if (!b.getAttribute('style')) b.removeAttribute('style');
      var felt = ['marginTop', 'marginRight', 'marginBottom', 'marginLeft', 'fontFamily', 'fontSize', 'fontWeight',
                  'fontStyle', 'lineHeight', 'color', 'textAlign', 'textIndent'];
      var avsnitt = Array.prototype.slice.call(b.querySelectorAll('p')).filter(function (p) {
        return p.querySelector('details,div,p,table,blockquote,ul,ol,pre,hr,h1,h2,h3,h4,h5,h6');
      });
      var stiler = avsnitt.map(function (p) { var c = getComputedStyle(p); return felt.map(function (f) { return c[f]; }); });
      avsnitt.forEach(function (p, i) {
        var n = document.createElement('div');
        Array.prototype.slice.call(p.attributes).forEach(function (a) { try { n.setAttribute(a.name, a.value); } catch (e) {} });
        felt.forEach(function (f, j) { n.style[f] = stiler[i][j]; });
        while (p.firstChild) n.appendChild(p.firstChild);
        p.parentNode.replaceChild(n, p);
      });
      b.normalize();
      var ut = d.outerHTML;
      var igjen = new DOMParser().parseFromString('<!doctype html>' + ut, 'text/html');
      return igjen.documentElement.outerHTML === ut ? ut : '';
    })();
    """
}

extension Invitation {
    /// Den første kalenderfilen i e-posten som lar seg tolke
    static func første(i message: Message) -> Invitation? {
        for part in message.attachments
        where part.contentType.lowercased().contains("calendar") || (part.filename ?? "").lowercased().hasSuffix(".ics") {
            if let data = part.decodedData(), let text = String(data: data, encoding: .utf8),
               let inv = Invitation.parse(text) { return inv }
        }
        return nil
    }
}
