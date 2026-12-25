import SwiftUI
import UIKit
import WebKit
import SwiftMail

/// Hele siden for en e-post gjøres ferdig før du trykker på den (Tor 23.12.2026 kl. 13:21: «jeg kan se boblene forme
/// og teksten flyte på plass»). `Ferdigstiller` rydder teksten på forhånd, men siden rundt ble fortsatt bygget etter
/// trykket: tomt kort med hjul, så teksten, så vedleggene, så eldre e-poster fra arkivet som skjøv på alt.
///
/// For e-postene som står på skjermen i lista er dette klart: samtalen (også de arkiverte e-postene, fra søkeindeksen på
/// telefonen), innholdet i alle kortene, og nettvisningen med teksten ferdig lastet, målt og tegnet. Leseren starter med alt
/// dette i første bilde. Ingenting hentes fra serveren her, ingen KI, og e-posten merkes ikke lest.
@MainActor
final class Apneklar {
    static let delt = Apneklar()

    struct Side {
        let fraSok: Bool
        let signatur: Int
        let thread: [MailItem]
        let messages: [String: Message]
        let expanded: Set<String>
        let mål: String
        let bareSvar: Bool
        /// Nettvisningene de åpne kortene trenger, og om de fikk lages på forhånd
        let nett: [String]
        let nettTillatt: Bool

        @MainActor var klar: Bool { nettTillatt && nett.allSatisfy { Nettbasseng.delt.harKlar($0) } }
    }

    private weak var mail: MailStore?
    private var sider: [String: Side] = [:]
    private var rekkefølge: [String] = []
    /// E-postene som står på skjermen nå, i den rekkefølgen de kom
    private var synlige: [(item: MailItem, fraSok: Bool)] = []
    private var kjører = false
    private var igjen = false

    private init() {
        let nc = NotificationCenter.default
        nc.addObserver(forName: UIApplication.didReceiveMemoryWarningNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { Nettbasseng.delt.tøm() }
        }
        nc.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { Nettbasseng.delt.tøm() }
        }
        nc.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { Apneklar.delt.kjør() }
        }
    }

    /// Raden kom på skjermen
    func synlig(_ item: MailItem, fraSok: Bool, mail: MailStore) {
        self.mail = mail
        synlige.removeAll { $0.item.id == item.id }
        synlige.append((item, fraSok))
        kjør()
    }

    #if DEBUG
    /// Lesertest: som en e-post som nettopp kom, ingenting er gjort klart
    func glem() { sider = [:]; rekkefølge = []; synlige = []; Nettbasseng.delt.tøm() }
    #endif

    func borte(_ item: MailItem) { synlige.removeAll { $0.item.id == item.id } }

    /// Den ferdige siden, når alt i den er klart
    func side(_ id: String, fraSok: Bool) -> Side? {
        guard let s = sider[id], s.fraSok == fraSok, s.klar else { return nil }
        return s
    }

    /// Venter til lista står stille, så rullingen ikke hakker, og tar så én og én
    func kjør() {
        igjen = true
        guard !kjører else { return }
        kjører = true
        Task { @MainActor in
            defer { kjører = false }
            while igjen {
                igjen = false
                try? await Task.sleep(for: .milliseconds(150))
                if igjen { continue }
                guard UIApplication.shared.applicationState == .active else { return }
                for s in synlige.prefix(Nettbasseng.høyst) {
                    if igjen { break }
                    await klargjør(s.item, fraSok: s.fraSok)
                }
            }
        }
    }

    /// Åpnes fra et varsel: siden gjøres ferdig før den vises, men aldri mer enn et halvt sekund ventetid
    func klargjørFør(_ item: MailItem, mail: MailStore) async {
        self.mail = mail
        let oppgave = Task { await self.klargjør(item, fraSok: false) }
        let slutt = Date().addingTimeInterval(0.5)
        while side(item.id, fraSok: false) == nil, Date() < slutt {
            try? await Task.sleep(for: .milliseconds(15))
        }
        _ = oppgave
    }

    private func klargjør(_ gammel: MailItem, fraSok: Bool) async {
        guard let mail else { return }
        let item = mail.item(gammel.id) ?? gammel
        let signatur = mail.samtaleSignatur()
        if let s = sider[item.id], s.signatur == signatur, s.fraSok == fraSok, s.klar || !s.nettTillatt { return }

        await mail.eldreFraIndeksen(item)
        let thread = mail.thread(for: item)
        var messages: [String: Message] = [:]
        for t in thread.suffix(30) { if let m = await mail.lagretMelding(for: t) { messages[t.id] = m } }
        let (åpne, mål, bareSvar) = Self.åpning(item, thread, fraSok: fraSok)
        // Er ikke teksten i de åpne kortene på telefonen, må den hentes når e-posten åpnes
        guard åpne.allSatisfy({ messages[$0] != nil }) else { return }

        let kort = Reaksjon.utenReaksjoner(thread)
        var nett: [String] = [], tillatt = true
        for id in åpne {
            guard let t = kort.first(where: { $0.id == id }), let m = messages[id] else { continue }
            await HTMLView.forvarm(t, m)
            guard let html = HTMLView.html(t, m) else { continue }
            nett.append(id)
            // Bilder fra nettet hentes ikke før du åpner, med mindre du har slått på «Hent bilder på forhånd»
            if !mail.bilderPaForhand(t) {
                let fraNett = await Task.detached(priority: .utility) { HTMLView.harNettbilder(html) }.value
                if fraNett { tillatt = false }
            }
        }
        sider[item.id] = Side(fraSok: fraSok, signatur: mail.samtaleSignatur(), thread: thread, messages: messages, expanded: åpne,
                              mål: mål, bareSvar: bareSvar, nett: nett, nettTillatt: tillatt)
        rekkefølge.removeAll { $0 == item.id }
        rekkefølge.append(item.id)
        while rekkefølge.count > 16 { sider[rekkefølge.removeFirst()] = nil }
        guard tillatt else { return }
        for id in nett {
            guard let t = kort.first(where: { $0.id == id }), let m = messages[id] else { continue }
            await Nettbasseng.delt.lag(t, m, skjul: kort.count > 1)
        }
    }

    /// Hvilke kort som står åpne, og hvilket samtalen åpnes på. Ett sted, så leseren og forberedelsen alltid er like
    static func åpning(_ current: MailItem, _ thread: [MailItem], fraSok: Bool) -> (åpne: Set<String>, mål: String, bareSvar: Bool) {
        let kort = Reaksjon.utenReaksjoner(thread)
        // Fra et søk er det treffet du skal se, ellers den nyeste i samtalen (Tor 23.12.2026)
        let newest = fraSok && !Reaksjon.utenReaksjoner([current]).isEmpty ? current : kort.last ?? current
        // Bare møtesvar: alle som korte linjer, ingen åpne kort (Tor 16.12.2026)
        let bareSvar = MailStore.svarOppsummering(kort) != nil
        return (bareSvar ? [] : Set([newest.id, current.id]).intersection(Set(kort.map(\.id))), newest.id, bareSvar)
    }
}

/// Nettvisningene som er lastet på forhånd. De ligger bak hele appen i vinduet, i riktig bredde, så teksten er tegnet når
/// leseren overtar dem. Få om gangen, og alle slippes når telefonen mangler minne eller Brev går i bakgrunnen.
@MainActor
final class Nettbasseng {
    static let delt = Nettbasseng()
    static let høyst = 8

    private struct Post { let id: String; let nøkkel: String; let bredde: CGFloat; let view: WKWebView; let coordinator: HTMLView.Coordinator }
    private var poster: [Post] = []
    private var vert: UIView?

    func harKlar(_ id: String) -> Bool {
        poster.contains { $0.id == id && $0.coordinator.vist && $0.bredde == Ferdigstiller.bredde }
    }

    func tøm() {
        for p in poster { p.view.removeFromSuperview() }
        poster = []
    }

    private func finnVert() -> UIView? {
        let vindu = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }?.keyWindow
        guard let vindu else { return nil }
        let v = vert ?? UIView()
        vert = v
        v.isUserInteractionEnabled = false
        v.accessibilityElementsHidden = true
        v.clipsToBounds = true
        v.frame = CGRect(x: 0, y: 0, width: Ferdigstiller.bredde, height: vindu.bounds.height)
        if v.superview !== vindu { vindu.insertSubview(v, at: 0) }
        vindu.sendSubviewToBack(v)
        return v
    }

    /// Laster e-posten ferdig, og er tilbake når den er klar (eller etter to sekunder)
    func lag(_ item: MailItem, _ message: Message, skjul: Bool) async {
        guard let vert = finnVert(), let html = HTMLView.html(item, message) else { return }
        let visning = HTMLView(html: html, dark: vert.traitCollection.userInterfaceStyle == .dark, hideHistory: skjul,
                               cacheKey: HTMLHeightCache.nøkkel(item.id, skjul: skjul), ferdigID: item.id,
                               innholdsID: item.id + "|v",
                               height: .constant(HTMLHeightCache.start(item.id, skjul: skjul) ?? 400))
        let nøkkel = visning.nøkkel, bredde = Ferdigstiller.bredde
        if poster.contains(where: { $0.nøkkel == nøkkel && $0.bredde == bredde }) { return }
        fjern { $0.id == item.id }
        let c = HTMLView.Coordinator(visning)
        let v = visning.bygg(c)
        c.iBasseng = v
        vert.addSubview(v)
        poster.append(Post(id: item.id, nøkkel: nøkkel, bredde: bredde, view: v, coordinator: c))
        while poster.count > Self.høyst { poster.removeFirst().view.removeFromSuperview() }
        c.loaded = nøkkel
        visning.last(v)
        c.startVakt(v)
        let slutt = Date().addingTimeInterval(2)
        while !c.vist, Date() < slutt { try? await Task.sleep(for: .milliseconds(20)) }
    }

    /// Leseren overtar nettvisningen
    func ta(_ nøkkel: String) -> (WKWebView, HTMLView.Coordinator)? {
        guard let i = poster.firstIndex(where: { $0.nøkkel == nøkkel && $0.coordinator.vist && $0.bredde == Ferdigstiller.bredde })
        else { return nil }
        let p = poster.remove(at: i)
        return (p.view, p.coordinator)
    }

    private func fjern(_ hvor: (Post) -> Bool) {
        for p in poster where hvor(p) { p.view.removeFromSuperview() }
        poster.removeAll(where: hvor)
    }
}
