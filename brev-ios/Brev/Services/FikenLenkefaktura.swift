import Foundation
import WebKit
import SwiftMail

/// Fakturaer som kommer som nettside med lenke, ikke som PDF-vedlegg (Tor 7.12.2026: «Fiken sender sine som nettside
/// med nedlastingslenke for pdfen så det må du støtte og la meg Sende til Fiken også»).
///
/// Eksempel: «Faktura 2013304 fra Fiken AS» fra ikke.svar@fiken.no med knappen «Åpne faktura» → fiken.no/faktura/<uuid>.
/// Brev åpner siden i en skjult nettvisning (ingen innlogging trengs – lenka er nøkkelen), finner nedlastingslenka for
/// PDF-en og henter den. Finnes ingen PDF-lenke, lages en PDF av selve fakturasiden, så noe alltid kan sendes til Fiken.
/// Gratis: ingen KI.
@MainActor
final class FikenLenkefaktura: NSObject, WKNavigationDelegate {
    static let delt = FikenLenkefaktura()

    enum Feil: LocalizedError {
        case ingenLenke, ingenPDF(String)
        var errorDescription: String? {
            switch self {
            case .ingenLenke: return "Fant ikke lenka til fakturaen i e-posten."
            case .ingenPDF(let t): return t
            }
        }
    }

    // MARK: Gjenkjenning (uten å lese teksten – brukes i lista og i leseren)

    /// Faktura fra Fiken som nettside: avsender @fiken.no, «faktura» i emnet, ikke EHF-varsel (de har eget kort)
    nonisolated static func gjelder(_ item: MailItem) -> Bool {
        guard item.senderAddress.lowercased().hasSuffix("fiken.no") else { return false }
        guard FikenEHF.leverandor(i: item) == nil else { return false }
        let emne = item.subject.lowercased()
        return emne.contains("faktura") || emne.contains("kreditnota") || emne.contains("purring")
    }

    /// «Faktura 2013304 fra Fiken AS.pdf»
    nonisolated static func filnavn(_ item: MailItem) -> String {
        var navn = Emne.rent(item.subject)
        navn = navn.components(separatedBy: CharacterSet(charactersIn: "/\\:*?\"<>|")).joined()
            .trimmingCharacters(in: .whitespaces)
        return (navn.isEmpty ? "Faktura" : String(navn.prefix(80))) + ".pdf"
    }

    /// Lenka til fakturasiden i e-posten (HTML først, så tekstversjonen)
    nonisolated static func lenke(i message: Message) -> URL? {
        let mønster = #"https://(?:www\.)?fiken\.no/(?:faktura|kreditnota|purring|f)/[A-Za-z0-9\-_/]+"#
        for kilde in [message.htmlBody, message.textBody].compactMap({ $0 }) {
            if let r = kilde.range(of: mønster, options: .regularExpression) {
                let s = String(kilde[r]).replacingOccurrences(of: "&amp;", with: "&")
                if let url = URL(string: s) { return url }
            }
        }
        return nil
    }

    // MARK: Henting

    private var lager: [URL: Data] = [:]
    private var w: WKWebView?
    private var ferdig: CheckedContinuation<Void, Never>?
    private var runde = 0

    /// PDF-en til fakturaen bak lenka. Svarer også om PDF-en ble laget av siden (fant ingen nedlastingslenke).
    func pdf(_ url: URL) async throws -> (data: Data, avSiden: Bool) {
        if let d = lager[url] { return (d, false) }
        let w = WKWebView(frame: CGRect(x: 0, y: 0, width: 820, height: 1160), configuration: {
            let k = WKWebViewConfiguration()
            k.websiteDataStore = .nonPersistent()   // lenka er nøkkelen; ingen innlogging trengs
            return k
        }())
        w.navigationDelegate = self
        self.w = w
        defer { self.w?.navigationDelegate = nil; self.w = nil }
        runde += 1
        let denne = runde
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
            ferdig = c
            w.load(URLRequest(url: url, timeoutInterval: 25))
            Task { try? await Task.sleep(for: .seconds(25)); if self.runde == denne { self.lastet() } }
        }

        // Siden lages med skript: vent på at en PDF-lenke dukker opp (maks ca. 12 s), og prøv kandidatene
        let js = """
        const erPdf = (b) => b.length > 4 && b[0] === 0x25 && b[1] === 0x50 && b[2] === 0x44 && b[3] === 0x46;
        const tilB64 = (b) => { let s = ''; for (let i = 0; i < b.length; i += 0x8000) s += String.fromCharCode.apply(null, b.subarray(i, i + 0x8000)); return btoa(s); };
        const kandidater = () => {
          const ut = [];
          for (const a of document.querySelectorAll('a[href], [download]')) {
            const href = a.href || a.getAttribute('href') || '';
            const t = ((a.textContent || '') + ' ' + (a.getAttribute('aria-label') || '') + ' ' + (a.getAttribute('title') || '')).toLowerCase();
            if (!href || href.startsWith('mailto:') || href.startsWith('javascript:')) continue;
            if (/pdf/i.test(href) || a.hasAttribute('download') || /pdf|last ned|nedlast|download/.test(t)) ut.push(href);
          }
          for (const e of document.querySelectorAll('iframe[src], embed[src], object[data]')) {
            const s = e.src || e.getAttribute('data') || '';
            if (s) ut.push(s);
          }
          return ut;
        };
        let liste = [];
        for (let i = 0; i < 24; i++) {
          liste = kandidater();
          if (liste.length) break;
          await new Promise(r => setTimeout(r, 500));
        }
        const her = location.href.split('#')[0].split('?')[0].replace(/\\/$/, '');
        liste.push(her + '/pdf', her + '.pdf', her + '?format=pdf');
        const prøvd = new Set();
        for (const u of liste) {
          if (prøvd.has(u)) continue;
          prøvd.add(u);
          try {
            const r = await fetch(u, {credentials: 'include'});
            if (!r.ok) continue;
            const b = new Uint8Array(await r.arrayBuffer());
            if (erPdf(b)) return {b64: tilB64(b), url: u};
          } catch (e) {}
        }
        return {b64: '', antall: liste.length};
        """
        let svar = try? await w.callAsyncJavaScript(js, arguments: [:], contentWorld: .page) as? [String: Any]
        if let b64 = svar?["b64"] as? String, !b64.isEmpty, let data = Data(base64Encoded: b64) {
            lager[url] = data
            return (data, false)
        }

        // Ingen nedlastingslenke: PDF av selve fakturasiden (som «Skriv ut → Lagre som PDF»)
        let h = (try? await w.evaluateJavaScript("document.documentElement.scrollHeight") as? NSNumber)?.doubleValue ?? 1160
        let k = WKPDFConfiguration()
        k.rect = CGRect(x: 0, y: 0, width: 820, height: max(400, min(h, 20000)))
        do {
            let data = try await w.pdf(configuration: k)
            guard data.count > 1000 else { throw Feil.ingenPDF("Fakturasiden var tom.") }
            lager[url] = data
            return (data, true)
        } catch let f as Feil {
            throw f
        } catch {
            throw Feil.ingenPDF("Fikk ikke laget PDF av fakturasiden.")
        }
    }

    private func lastet() {
        let c = ferdig; ferdig = nil
        c?.resume()
    }

    nonisolated func webView(_ w: WKWebView, didFinish navigation: WKNavigation!) {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(800))   // skriptet på siden tegner fakturaen
            self.lastet()
        }
    }
    nonisolated func webView(_ w: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        Task { @MainActor in self.lastet() }
    }
    nonisolated func webView(_ w: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        Task { @MainActor in self.lastet() }
    }
}
