import SwiftUI

// Hvor på handlelista Tor slapp (Tor 25.12.2026: «Lista åpner nøyaktig der du slapp»). Stedet lagres når rullingen har
// stått stille et øyeblikk, når appen legges bort og når lista lukkes, og settes tilbake i det lista tegnes. Rører han
// skjermen før det, blir lista stående der den er. Den hopper aldri foran øynene.

extension View {
    /// Settes på handlelista (List eller ScrollView).
    func huskerHandleSted() -> some View { background { HandleRullevakt().accessibilityHidden(true) } }
}

/// Den første varen som synes helt, og hvor langt lista er rullet i forhold til den, så stedet holder også når en rad over
/// lista (uten nett, logget ut) er kommet eller gått. En vare halvveis over kanten duger ikke: iOS anslår høyden for lavt til
/// raden er tegnet, så en vare over flere linjer flyttet lista. `y` er hele avstanden, og brukes når det ikke er en vare der.
private struct HandleRullested: Codable {
    var vare: String?
    var inn = 0.0
    var y: Double

    private static let nokkel = "handle.rullested"
    static func hent() -> HandleRullested? {
        UserDefaults.standard.data(forKey: nokkel).flatMap { try? JSONDecoder().decode(HandleRullested.self, from: $0) }
    }
    /// nil = øverst på lista
    static func lagre(_ s: HandleRullested?) {
        if let s, let d = try? JSONEncoder().encode(s) { UserDefaults.standard.set(d, forKey: nokkel) }
        else { UserDefaults.standard.removeObject(forKey: nokkel) }
    }
}

#if os(iOS)
import UIKit

private struct HandleRullevakt: UIViewRepresentable {
    func makeUIView(context: Context) -> HandleRullevaktView { HandleRullevaktView() }
    func updateUIView(_ v: HandleRullevaktView, context: Context) {}
}

/// Usynlig visning bak lista. Finner lista (SwiftUI bruker UICollectionView) og setter og leser stedet i den.
private final class HandleRullevaktView: UIView {
    private weak var liste: UICollectionView?
    private var skalTil = HandleRullested.hent()
    private var folger: NSKeyValueObservation?
    private var takt: CADisplayLink?
    private var frist = Date.distantFuture
    private var lagring: Task<Void, Never>?

    init() {
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        NotificationCenter.default.addObserver(self, selector: #selector(lagreNa), name: UIApplication.willResignActiveNotification, object: nil)
    }
    required init?(coder: NSCoder) { nil }

    override func willMove(toWindow ny: UIWindow?) {
        // Arket i Gjøreliste og Hjem lukkes: ta vare på stedet før lista er borte
        if ny == nil, window != nil { lagreNa() }
        super.willMove(toWindow: ny)
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil else { takt?.invalidate(); takt = nil; return }
        finnLista()
        if skalTil != nil, takt == nil {
            // Navigasjonslinja og radhøydene legger seg til rette de første bildene; stedet holdes så lenge
            frist = Date().addingTimeInterval(0.5)
            takt = CADisplayLink(target: self, selector: #selector(bilde))
            takt?.add(to: .main, forMode: .common)
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        finnLista()
        gaTilStedet()
    }

    @objc private func bilde() {
        finnLista()
        gaTilStedet()
        if Date() > frist { skalTil = nil }
        if skalTil == nil { takt?.invalidate(); takt = nil }
    }

    private func finnLista() {
        guard liste == nil, window != nil else { return }
        func sok(_ v: UIView, _ dybde: Int) -> UICollectionView? {
            if let c = v as? UICollectionView { return c }
            guard dybde > 0 else { return nil }
            for u in v.subviews { if let c = sok(u, dybde - 1) { return c } }
            return nil
        }
        var opp: UIView? = superview
        for _ in 0..<4 {
            guard let o = opp else { return }
            if let c = sok(o, 5) { liste = c; break }
            opp = o.superview
        }
        folger = liste?.observe(\.contentOffset) { [weak self] _, _ in MainActor.assumeIsolated { self?.rullet() } }
    }

    /// Første del av lista der varene står (én per butikk): under radene om innlogging, feil og nett. nil når lista ikke
    /// er tegnet med varene ennå.
    private func vareseksjon(_ l: UICollectionView) -> Int? {
        let lager = HandleLager.felles
        var s = 0
        if lager.utlogget, HandleOppsett.loggInnArk != nil { s += 1 }
        if lager.feil != nil { s += 1 }
        if lager.frakoblet != nil { s += 1 }
        // iPhone: navnet og middagsflisene er første del, og forslag og avkryssede ligger etter varene
        if HandleOppsett.telefon { s += 1 }
        let deler = vareDeler()
        guard !deler.isEmpty, s + deler.count <= l.numberOfSections,
              deler.indices.allSatisfy({ l.numberOfItems(inSection: s + $0) >= deler[$0].count }) else { return nil }
        return s
    }

    /// Varene i hver del av lista, slik den tegnes.
    private func vareDeler() -> [[HandleVare]] {
        let lager = HandleLager.felles
        return HandleOppsett.telefon ? lager.telefonDeler.map(\.varer) : lager.seksjoner.map(\.varer)
    }

    private func gaTilStedet() {
        guard let sted = skalTil, let l = liste, l.window != nil, l.bounds.height > 0, l.contentSize.height > 0 else { return }
        guard !l.isTracking, !l.isDecelerating else { skalTil = nil; return }
        var rad: IndexPath?
        let deler = vareDeler()
        if let vare = sted.vare, let d = deler.firstIndex(where: { $0.contains { $0.id == vare } }),
           let nr = deler[d].firstIndex(where: { $0.id == vare }) {
            guard let s = vareseksjon(l) else { return }
            rad = IndexPath(item: nr, section: s + d)
        }
        UIView.performWithoutAnimation {
            // Radene får riktig høyde først når de er på skjermen, så stedet rettes til det står stille
            for _ in 0..<5 {
                let topp = -l.adjustedContentInset.top
                let maks = max(topp, l.contentSize.height + l.adjustedContentInset.bottom - l.bounds.height)
                let onsket = rad.flatMap { l.layoutAttributesForItem(at: $0) }.map { $0.frame.minY + sted.inn } ?? sted.y
                let y = min(max(onsket, topp), maks)
                if abs(l.contentOffset.y - y) < 0.5 { break }
                l.contentOffset.y = y
                l.layoutIfNeeded()
            }
        }
    }

    private func rullet() {
        guard skalTil == nil else { return }
        lagring?.cancel()
        lagring = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(300))
            if !Task.isCancelled { self?.lagreNa() }
        }
    }

    @objc private func lagreNa() {
        lagring?.cancel()
        guard skalTil == nil, let l = liste, l.window != nil, l.bounds.height > 0 else { return }
        let y = l.contentOffset.y, topp = y + l.adjustedContentInset.top
        guard topp > 1 else { HandleRullested.lagre(nil); return }
        var sted = HandleRullested(y: y)
        let rader = l.indexPathsForVisibleItems.compactMap { ip in l.layoutAttributesForItem(at: ip).map { (ip, $0.frame) } }
        let hele = rader.filter { $0.1.minY >= topp }
        if let (ip, r) = (hele.isEmpty ? rader : hele).min(by: { $0.1.minY < $1.1.minY }), let s = vareseksjon(l), vareDeler().indices.contains(ip.section - s),
           vareDeler()[ip.section - s].indices.contains(ip.item) {
            sted.vare = vareDeler()[ip.section - s][ip.item].id
            sted.inn = y - r.minY
        }
        HandleRullested.lagre(sted)
    }
}
#endif

#if os(macOS)
import AppKit

private struct HandleRullevakt: NSViewRepresentable {
    func makeNSView(context: Context) -> HandleRullevaktView { HandleRullevaktView() }
    func updateNSView(_ v: HandleRullevaktView, context: Context) {}
}

/// Usynlig visning bak lista. Finner rulleflata og setter og leser stedet i den (punkter fra toppen).
private final class HandleRullevaktView: NSView {
    private weak var flate: NSScrollView?
    private var skalTil = HandleRullested.hent()
    private var takt: Timer?
    private var frist = Date.distantFuture
    private var lagring: Task<Void, Never>?

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewWillMove(toWindow ny: NSWindow?) {
        if ny == nil, window != nil { lagreNa() }
        super.viewWillMove(toWindow: ny)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard window != nil else { takt?.invalidate(); takt = nil; return }
        finnFlata()
        guard takt == nil else { return }
        frist = Date().addingTimeInterval(0.5)
        let t = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.bilde() } }
        RunLoop.main.add(t, forMode: .common)
        takt = t
    }

    override func layout() {
        super.layout()
        finnFlata()
        gaTilStedet()
    }

    private func bilde() {
        finnFlata()
        gaTilStedet()
        if Date() > frist { skalTil = nil }
        if skalTil == nil, flate != nil || Date() > frist { takt?.invalidate(); takt = nil }
    }

    private func finnFlata() {
        guard flate == nil, window != nil else { return }
        func sok(_ v: NSView, _ dybde: Int) -> NSScrollView? {
            if let s = v as? NSScrollView, !(s.documentView is NSTextView) { return s }
            guard dybde > 0 else { return nil }
            for u in v.subviews { if let s = sok(u, dybde - 1) { return s } }
            return nil
        }
        var opp: NSView? = superview
        for _ in 0..<4 {
            guard let o = opp else { return }
            if let s = sok(o, 5) { flate = s; break }
            opp = o.superview
        }
        guard let flate else { return }
        flate.contentView.postsBoundsChangedNotifications = true
        let nc = NotificationCenter.default
        nc.addObserver(self, selector: #selector(rullet), name: NSView.boundsDidChangeNotification, object: flate.contentView)
        nc.addObserver(self, selector: #selector(rorte), name: NSScrollView.willStartLiveScrollNotification, object: flate)
        nc.addObserver(self, selector: #selector(lagreNa), name: NSApplication.willResignActiveNotification, object: nil)
        nc.addObserver(self, selector: #selector(lagreNa), name: NSApplication.willTerminateNotification, object: nil)
    }

    @objc private func rorte() { skalTil = nil }

    private func gaTilStedet() {
        guard let sted = skalTil, let f = flate, let innhold = f.documentView, f.contentView.bounds.height > 0,
              innhold.frame.height > 0 else { return }
        let k = f.contentView
        let topp = -f.contentInsets.top
        let maks = max(topp, innhold.frame.height + f.contentInsets.bottom - k.bounds.height)
        let y = min(max(sted.y, topp), maks)
        guard abs(k.bounds.origin.y - y) > 0.5 else { return }
        k.scroll(to: NSPoint(x: k.bounds.origin.x, y: y))
        f.reflectScrolledClipView(k)
    }

    @objc private func rullet() {
        guard skalTil == nil else { return }
        lagring?.cancel()
        lagring = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(300))
            if !Task.isCancelled { self?.lagreNa() }
        }
    }

    @objc private func lagreNa() {
        lagring?.cancel()
        guard skalTil == nil, let f = flate, f.window != nil, f.contentView.bounds.height > 0 else { return }
        let y = f.contentView.bounds.origin.y
        HandleRullested.lagre(y + f.contentInsets.top > 1 ? HandleRullested(y: y) : nil)
    }
}
#endif
