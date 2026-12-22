import Foundation
import Combine
import WebKit
import SwiftMail
#if canImport(UIKit)
import UIKit
#endif

// Avmelding i bakgrunnen (Tor 1.12.2026): trykker du på en avmeldingslenke i en e-post, åpnes ikke Safari.
// 1. Har e-posten «List-Unsubscribe» med ett-trykks avmelding (RFC 8058), sendes den med en gang.
// 2. Ellers åpnes lenken i en usynlig nettleser. Står det at du er avmeldt, er det ferdig;
//    ellers trykkes knappen for å bekrefte («Unsubscribe», «Meld av», «Bekreft» …), og siden sjekkes igjen.
// 3. Går ingen av delene, får du en knapp for å åpne siden selv.

@MainActor
final class Unsubscriber: NSObject, ObservableObject, WKNavigationDelegate {
    static let shared = Unsubscriber()

    enum Status: Equatable {
        case working
        case done(String)
        case needsPage(URL)
        /// Avmeldingen går til en adresse som ikke er avsenderens egen (utsendelsestjenesten): Tor sender den selv
        /// med ett trykk på knappen, som viser hele adressen (fe-brev-12)
        case bekreftAdresse(String, URL)
        case failed(String)
    }
    @Published private(set) var status: [String: Status] = [:]

    private var web: WKWebView?
    private var loaded: CheckedContinuation<Void, Never>?

    // MARK: Gjenkjenning

    static func headerLinks(_ info: MessageInfo) -> (https: [URL], mailto: [URL], oneClick: Bool) {
        let fields = info.additionalFields ?? [:]
        let raw = fields["list-unsubscribe"] ?? ""
        var https: [URL] = [], mailto: [URL] = []
        for part in raw.components(separatedBy: ",") {
            let value = part.trimmingCharacters(in: CharacterSet(charactersIn: " <>\t\r\n"))
            guard let url = URL(string: value) else { continue }
            if url.scheme == "https" || url.scheme == "http" { https.append(url) }
            if url.scheme == "mailto" { mailto.append(url) }
        }
        let oneClick = (fields["list-unsubscribe-post"] ?? "").lowercased().contains("one-click")
        return (https, mailto, oneClick)
    }

    private static let words = ["unsubscribe", "unsub", "avmeld", "avregistr", "meld-av", "meldav", "optout",
                                "opt-out", "opt_out", "remove-me", "abmelden", "afmeld", "avsluttabonnement"]

    /// Er lenken du trykket på en avmeldingslenke?
    static func isUnsubscribe(_ url: URL, info: MessageInfo) -> Bool {
        guard url.scheme == "https" || url.scheme == "http" else { return false }
        let s = url.absoluteString.lowercased()
        if words.contains(where: { s.contains($0) }) { return true }
        return headerLinks(info).https.contains { $0.absoluteString == url.absoluteString }
    }

    /// «nyhetsbrev.firma.no» → «firma.no», «mail.firma.co.uk» → «firma.co.uk» (godt nok til å sammenligne avsender og lenke)
    static func hovedDomene(_ host: String) -> String {
        let deler = host.lowercased().split(separator: ".").map(String.init)
        guard deler.count >= 2 else { return host.lowercased() }
        let to = deler.suffix(2)
        if deler.count >= 3, ["co", "com", "org", "net", "ac", "gov"].contains(to.first!), to.last!.count == 2 {
            return deler.suffix(3).joined(separator: ".")
        }
        return to.joined(separator: ".")
    }

    // MARK: Avmelding

    func unsubscribe(_ item: MailItem, info: MessageInfo, clicked: URL?) async {
        if case .working = status[item.id] { return }
        status[item.id] = .working
        let links = Self.headerLinks(info)
        let sender = item.senderName.isEmpty ? item.senderAddress : item.senderName

        // 1. Ett trykk (RFC 8058): POST «List-Unsubscribe=One-Click» til adressen i overskriften
        if links.oneClick, let target = links.https.first, await oneClick(target) {
            status[item.id] = .done("Du er meldt av \(sender)")
            Self.haptikk()
            return
        }

        // 2. Lenken (den du trykket på, ellers den i overskriften) i en usynlig nettleser.
        // Brev trykker bare på knapper på en https-side som hører til avsenderen eller står i List-Unsubscribe –
        // ellers åpner du siden selv (gk-brev-2-01: før kunne en lenke i e-posten få Brev til å sende skjema hvor som helst)
        if let page = clicked ?? links.https.first {
            let trygg = page.scheme == "https"
                && (links.https.contains { $0.absoluteString == page.absoluteString }
                    || Self.hovedDomene(page.host ?? "") == Self.hovedDomene(item.senderAddress.split(separator: "@").last.map(String.init) ?? ""))
            if !trygg {
                status[item.id] = .needsPage(page)
                return
            }
            if await viaPage(page) {
                status[item.id] = .done("Du er meldt av \(sender)")
                Self.haptikk()
            } else {
                status[item.id] = .needsPage(page)
            }
            return
        }
        // 3. Bare e-postadresse (mailto:) i overskriften: Brev sender avmeldingen for deg, som Gmail gjør (Tor 6.12.2026)
        // Av seg selv bare til en adresse hos avsenderen – en falsk e-post skal ikke kunne få Brev til å sende e-post
        // fra kontoen din til en fremmed (gk-brev-1-17). Nyhetsbrev fra en utsendelsestjeneste har nesten alltid
        // avmeldingsadressen hos tjenesten: da viser raden adressen, og Tor sender med ett trykk (fe-brev-12).
        if let adresse = links.mailto.first {
            let mottaker = (URLComponents(url: adresse, resolvingAgainstBaseURL: false)?.path ?? "").lowercased()
            let mDomene = Self.hovedDomene(mottaker.split(separator: "@").last.map(String.init) ?? "")
            let aDomene = Self.hovedDomene(item.senderAddress.lowercased().split(separator: "@").last.map(String.init) ?? "")
            if mDomene.isEmpty {
                status[item.id] = .failed("Avmeldingsadressen i e-posten er ugyldig. Brev sendte ingenting.")
                return
            }
            if mDomene != aDomene {
                status[item.id] = .bekreftAdresse(mottaker, adresse)
                return
            }
            await sendAvmelding(item, til: adresse)
            return
        }
        status[item.id] = .failed("Fant ingen måte å melde av på automatisk.")
    }

    /// Sender avmeldings-e-posten. Kalles direkte når adressen er avsenderens egen, og fra knappen
    /// «Send avmelding til …» når Tor har sett adressen (fe-brev-12).
    func sendAvmelding(_ item: MailItem, til adresse: URL) async {
        if case .working = status[item.id] { return }
        status[item.id] = .working
        let sender = item.senderName.isEmpty ? item.senderAddress : item.senderName
        if let send = Self.sendMailto, await send(item, adresse) {
            status[item.id] = .done("Avmeldingen er sendt til \(sender)")
            Self.haptikk()
        } else {
            status[item.id] = .failed("Fikk ikke sendt avmeldingen. Prøv igjen.")
        }
    }

    /// Sender avmeldings-e-posten (settes av MailStore, som vet hvilken konto som skal sende)
    static var sendMailto: ((MailItem, URL) async -> Bool)?

    func dismiss(_ item: MailItem) { status[item.id] = nil }

    private func oneClick(_ url: URL) async -> Bool {
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data("List-Unsubscribe=One-Click".utf8)
        guard let (_, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse else { return false }
        return (200..<300).contains(http.statusCode)
    }

    private static let checkScript = """
    (function () {
      var t = (document.body ? document.body.innerText : '').toLowerCase();
      // Bare hele bekreftelser – løse ord som «successfully» eller «unsubscribed» står også på sider som bare har en knapp
      var ok = /(you('|’)?ve been (successfully )?(unsubscribed|removed)|you have been (successfully )?(unsubscribed|removed)|(successfully|now) unsubscribed|unsubscribed successfully|you are (now )?unsubscribed|you('|’)ll no longer (receive|get)|du er (nå )?(meldt av|avmeldt|fjernet)|avmeldingen er (registrert|gjennomført|fullført|bekreftet|mottatt)|er nå avmeldt|du vil ikke (lenger )?motta|erfolgreich abgemeldet|wurden abgemeldet)/.test(t);
      return ok ? 'ferdig' : 'nei';
    })();
    """

    private static let clickScript = """
    (function () {
      var re = /(unsubscribe|meld (meg )?av|avmeld|avslutt|bekreft|confirm|opt.?out|ja,|yes|remove|stopp|abmelden)/i;
      var els = Array.prototype.slice.call(document.querySelectorAll('button, input[type=submit], input[type=button], a[role=button], [role=button]'));
      for (var i = 0; i < els.length; i++) {
        var e = els[i], t = (e.innerText || e.value || e.getAttribute('aria-label') || '').trim();
        if (t && t.length < 60 && re.test(t)) { e.click(); return 'trykket'; }
      }
      var f = document.querySelector('form'); if (f) { f.submit(); return 'sendt'; }
      return 'ingen';
    })();
    """

    /// Én side om gangen: to avmeldinger samtidig delte `loaded` og `web`, og den første kunne henge for alltid (gk-brev-2-02)
    private var sideKø: Task<Bool, Never>?
    private func viaPage(_ url: URL) async -> Bool {
        let forrige = sideKø
        let ny = Task { @MainActor [weak self] () -> Bool in
            _ = await forrige?.value
            return await self?.viaPageEnGang(url) ?? false
        }
        sideKø = ny
        return await ny.value
    }

    private func viaPageEnGang(_ url: URL) async -> Bool {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        let view = WKWebView(frame: CGRect(x: 0, y: 0, width: 390, height: 800), configuration: config)
        view.navigationDelegate = self
        web = view
        defer { web = nil }
        await load { view.load(URLRequest(url: url, timeoutInterval: 20)) }
        if await check(view) { return true }
        let clicked = (try? await view.evaluateJavaScript(Self.clickScript)) as? String ?? "ingen"
        guard clicked != "ingen" else { return false }
        await load(waitOnly: true)
        try? await Task.sleep(for: .seconds(1.5))   // sider som bekrefter uten ny lasting
        return await check(view)
    }

    private func check(_ view: WKWebView) async -> Bool {
        ((try? await view.evaluateJavaScript(Self.checkScript)) as? String) == "ferdig"
    }

    /// Venter til siden er lastet (eller 15 sekunder)
    private func load(waitOnly: Bool = false, _ start: (() -> Void)? = nil) async {
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
            loaded = c
            start?()
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(waitOnly ? 6 : 15))
                self?.finishLoad()
            }
        }
    }

    private func finishLoad() {
        loaded?.resume()
        loaded = nil
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { finishLoad() }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { finishLoad() }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { finishLoad() }

    private static func haptikk() {
        #if canImport(UIKit)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        #endif
    }
}
