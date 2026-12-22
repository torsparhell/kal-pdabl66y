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
        let fra = item.senderAddress.lowercased()
        guard fra.hasSuffix("@fiken.no") || fra.hasSuffix(".fiken.no") else { return false }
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
    private var pagar = false
    /// Siden lot seg ikke laste (utløpt lenke, uten nett): da skal det ikke lages PDF av feilsiden
    private var feilet = false

    /// PDF-en til fakturaen bak lenka. Svarer også om PDF-en ble laget av siden (fant ingen nedlastingslenke).
    func pdf(_ url: URL) async throws -> (data: Data, avSiden: Bool) {
        if let d = lager[url] { return (d, false) }
        // Én henting om gangen: `ferdig` og `w` er felles, og en ny henting ville latt den første henge for alltid (feiljakt 9.12.2026)
        // Avbrutt oppgave: gi opp. Med `try?` svarte sleep med en gang, og løkka spant på hovedtråden
        while pagar { try await Task.sleep(for: .milliseconds(300)) }
        if let d = lager[url] { return (d, false) }
        pagar = true
        defer { pagar = false }
        feilet = false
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
        // Fikens fakturaside: PDF-en ligger på /data/faktura/<faktura-uuid>/fil/<fil-uuid> (Tor 7.12.2026).
        // Fil-id-en står i dataene siden selv henter (/data/faktura/<uuid>), så de prøves først.
        const direkte = [];
        const m = location.pathname.match(/\\/faktura\\/([0-9a-f-]{36})/i);
        if (m) {
          const fra = m[1].toLowerCase();
          try {
            const r = await fetch('/data/faktura/' + fra, {credentials: 'include', headers: {'Accept': 'application/json'}});
            const t = await r.text();
            for (const s of (t.match(/\\/data\\/faktura\\/[0-9a-f-]{36}\\/fil\\/[0-9a-f-]{36}/gi) || [])) direkte.push(s);
            const uuider = (t.match(/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/gi) || [])
              .map(u => u.toLowerCase()).filter(u => u !== fra);
            for (const u of [...new Set(uuider)].slice(0, 8)) direkte.push('/data/faktura/' + fra + '/fil/' + u);
          } catch (e) {}
        }
        const kandidater = () => {
          const ut = [...direkte];
          for (const a of document.querySelectorAll('a[href], [download]')) {
            const href = a.href || a.getAttribute('href') || '';
            const t = ((a.textContent || '') + ' ' + (a.getAttribute('aria-label') || '') + ' ' + (a.getAttribute('title') || '')).toLowerCase();
            if (!href || href.startsWith('mailto:') || href.startsWith('javascript:')) continue;
            if (/pdf|\\/fil\\//i.test(href) || a.hasAttribute('download') || /pdf|last ned|nedlast|download/.test(t)) ut.push(href);
          }
          for (const e of document.querySelectorAll('iframe[src], embed[src], object[data]')) {
            const s = e.src || e.getAttribute('data') || '';
            if (s) ut.push(s);
          }
          return ut;
        };
        const prøvd = new Set();
        const prøv = async (u) => {
          if (prøvd.has(u)) return null;
          prøvd.add(u);
          try {
            const r = await fetch(u, {credentials: 'include'});
            if (!r.ok) return null;
            const b = new Uint8Array(await r.arrayBuffer());
            return erPdf(b) ? {b64: tilB64(b), url: u} : null;
          } catch (e) { return null; }
        };
        // Først fil-adressene fra Fikens data (raskest), så lenkene på siden når den er tegnet
        for (const u of direkte) { const f = await prøv(u); if (f) return f; }
        let liste = [];
        for (let i = 0; i < 24; i++) {
          liste = kandidater().filter(u => !prøvd.has(u));
          if (liste.length) break;
          await new Promise(r => setTimeout(r, 500));
        }
        const her = location.href.split('#')[0].split('?')[0].replace(/\\/$/, '');
        liste.push(her + '/pdf', her + '.pdf', her + '?format=pdf');
        for (const u of liste) { const f = await prøv(u); if (f) return f; }
        return {b64: '', antall: liste.length};
        """
        let svar = try? await w.callAsyncJavaScript(js, arguments: [:], contentWorld: .page) as? [String: Any]
        if let b64 = svar?["b64"] as? String, !b64.isEmpty, let data = Data(base64Encoded: b64) {
            lager[url] = data
            return (data, false)
        }

        // Ingen nedlastingslenke: PDF av selve fakturasiden (som «Skriv ut → Lagre som PDF») –
        // men aldri av en side som ikke lot seg laste, ellers ble feilsiden sendt til Fiken som bilag
        guard !feilet else { throw Feil.ingenPDF("Fikk ikke åpnet fakturasiden.") }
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

    /// Fiken svarte med en feilside (utløpt lenke gir 404): den ble «lastet» som en vanlig side, og PDF-en av feilsiden
    /// kunne gå til Fiken som bilag (kontroll 22.12.2026)
    func webView(_ w: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse,
                 decisionHandler: @escaping @MainActor @Sendable (WKNavigationResponsePolicy) -> Void) {
        if navigationResponse.isForMainFrame, let kode = (navigationResponse.response as? HTTPURLResponse)?.statusCode, kode >= 400 {
            feilet = true
        }
        decisionHandler(.allow)
    }

    nonisolated func webView(_ w: WKWebView, didFinish navigation: WKNavigation!) {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(800))   // skriptet på siden tegner fakturaen
            self.lastet()
        }
    }
    nonisolated func webView(_ w: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        let avbrutt = (error as NSError).code == NSURLErrorCancelled   // siden gikk videre selv – ikke en feil
        Task { @MainActor in if !avbrutt { self.feilet = true }; self.lastet() }
    }
    nonisolated func webView(_ w: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        let avbrutt = (error as NSError).code == NSURLErrorCancelled
        Task { @MainActor in if !avbrutt { self.feilet = true }; self.lastet() }
    }
}
