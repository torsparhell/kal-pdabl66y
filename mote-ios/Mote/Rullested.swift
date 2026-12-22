import SwiftUI

// Hvor langt ned i møtet Tor sto (feiljakt 2026-12-22-yt-mote-3). Når appen åpnes igjen etter at iOS har kastet den ut av
// minnet, åpnes det samme møtet – nå også på det samme stedet. Regelen: stedet settes FØR lista er tegnet første gang. Går
// ikke det (sakene kom først senere, eller han har alt rullet), blir lista stående der den er. Den hopper aldri foran øynene.

/// Stedet i ett møte. Bare det siste møtet huskes, for det er bare det som åpnes av seg selv.
struct Rullested: Codable, Equatable {
    var mote: String
    /// Raden øverst på skjermen, og hvor langt inn i den (iPhone). På Mac brukes bare `y`.
    var seksjon = 0
    var rad = 0
    var y: Double

    private static let nokkel = "moteRulletTil"
    /// Stedet brukes én gang per oppstart: åpner han møtet selv senere, åpner det på toppen som før.
    @MainActor static var brukt = false

    /// Stedet i møtet ved første åpning etter oppstart. nil ellers.
    @MainActor static func hent(_ mote: String) -> Rullested? {
        guard !brukt, let d = UserDefaults.standard.data(forKey: nokkel), let s = try? JSONDecoder().decode(Rullested.self, from: d),
              s.mote == mote else { return nil }
        return s
    }
    /// nil = øverst i møtet
    static func lagre(_ s: Rullested?) {
        if let s, let d = try? JSONEncoder().encode(s) { UserDefaults.standard.set(d, forKey: nokkel) }
        else { UserDefaults.standard.removeObject(forKey: nokkel) }
    }
}

#if os(iOS)
import UIKit

extension View {
    /// Settes på lista i møtet.
    func huskerRullested(_ mote: String) -> some View { background { Rullevakt(mote: mote).accessibilityHidden(true) } }
}

private struct Rullevakt: UIViewRepresentable {
    let mote: String
    func makeUIView(context: Context) -> RullevaktView { RullevaktView(mote: mote) }
    func updateUIView(_ v: RullevaktView, context: Context) {}
}

/// Usynlig visning bak lista. Finner lista (SwiftUI bruker UICollectionView) og setter og leser stedet i den.
final class RullevaktView: UIView {
    private let mote: String
    private weak var liste: UICollectionView?
    private var skalTil: Rullested?
    private var folger: NSKeyValueObservation?
    private var bilder = 0
    private var takt: CADisplayLink?
    private var lagring: Task<Void, Never>?

    init(mote: String) {
        self.mote = mote
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        skalTil = Rullested.hent(mote)
        Rullested.brukt = true
        NotificationCenter.default.addObserver(self, selector: #selector(lagreNa), name: UIApplication.willResignActiveNotification, object: nil)
    }
    required init?(coder: NSCoder) { nil }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil else { takt?.invalidate(); takt = nil; return }
        finnLista()
        if skalTil != nil, takt == nil {
            takt = CADisplayLink(target: self, selector: #selector(bilde))
            takt?.add(to: .main, forMode: .common)
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        finnLista()
        gaTilStedet()
    }

    /// Lista er tegnet uten at stedet lot seg sette: da blir den stående
    @objc private func bilde() {
        bilder += 1
        if skalTil == nil || (bilder > 1 && (liste?.contentSize.height ?? 0) > 0) { skalTil = nil; takt?.invalidate(); takt = nil }
    }

    private func finnLista() {
        guard liste == nil, window != nil else { return }
        func let_(_ v: UIView, _ dybde: Int) -> UICollectionView? {
            if let c = v as? UICollectionView { return c }
            guard dybde > 0 else { return nil }
            for u in v.subviews { if let c = let_(u, dybde - 1) { return c } }
            return nil
        }
        var opp: UIView? = superview
        for _ in 0..<4 {
            guard let o = opp else { return }
            if let c = let_(o, 5) { liste = c; break }
            opp = o.superview
        }
        guard let liste else { return }
        folger = liste.observe(\.contentOffset) { [weak self] _, _ in MainActor.assumeIsolated { self?.rullet() } }
        setNeedsLayout()
    }

    private func gaTilStedet() {
        guard let s = skalTil, let l = liste, l.window != nil, l.bounds.height > 0 else { return }
        guard !l.isTracking, !l.isDecelerating else { skalTil = nil; return }
        l.layoutIfNeeded()
        guard s.seksjon < l.numberOfSections, s.rad < l.numberOfItems(inSection: s.seksjon) else { return }
        skalTil = nil
        let ip = IndexPath(item: s.rad, section: s.seksjon)
        UIView.performWithoutAnimation {
            l.scrollToItem(at: ip, at: .top, animated: false)
            l.layoutIfNeeded()
            // Radene får riktig høyde først når de er på skjermen, så stedet rettes til det står stille
            for _ in 0..<5 {
                guard let r = l.layoutAttributesForItem(at: ip)?.frame else { return }
                let topp = l.adjustedContentInset.top
                let maks = max(-topp, l.contentSize.height + l.adjustedContentInset.bottom - l.bounds.height)
                let y = min(max(r.minY + s.y - topp, -topp), maks)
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
            try? await Task.sleep(for: .milliseconds(400))
            if !Task.isCancelled { self?.lagreNa() }
        }
    }

    @objc private func lagreNa() {
        lagring?.cancel()
        // Er en sak eller et annet ark åpnet over møtet, er stedet alt lagret
        guard skalTil == nil, let l = liste, l.window != nil, l.bounds.height > 0 else { return }
        let topp = l.contentOffset.y + l.adjustedContentInset.top
        guard topp > 8 else { Rullested.lagre(nil); return }
        let rader = l.indexPathsForVisibleItems.compactMap { ip in l.layoutAttributesForItem(at: ip).map { (ip, $0.frame) } }
        guard let (ip, r) = rader.filter({ $0.1.maxY > topp + 1 }).min(by: { $0.1.minY < $1.1.minY }) else { return }
        Rullested.lagre(Rullested(mote: mote, seksjon: ip.section, rad: ip.item, y: topp - r.minY))
    }
}
#endif

#if os(macOS)
import AppKit

extension View {
    /// Settes på rulleflata i møtet (Magasin).
    func huskerRullested(_ mote: String) -> some View { modifier(RullevaktMac(mote: mote)) }
}

private struct RullevaktMac: ViewModifier {
    let mote: String
    /// Stedet er med fra første tegning
    @State private var plass: ScrollPosition
    @State private var naa: Double?
    @State private var lagring: Task<Void, Never>?

    init(mote: String) {
        self.mote = mote
        _plass = State(initialValue: Rullested.hent(mote).map { ScrollPosition(y: $0.y) } ?? ScrollPosition())
    }

    func body(content: Content) -> some View {
        content
            .scrollPosition($plass)
            .onScrollGeometryChange(for: Double.self) { $0.contentOffset.y + $0.contentInsets.top } action: { _, y in
                naa = y
                lagring?.cancel()
                lagring = Task {
                    try? await Task.sleep(for: .milliseconds(400))
                    if !Task.isCancelled { lagre() }
                }
            }
            .onAppear { Rullested.brukt = true }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in lagre() }
    }

    private func lagre() {
        guard let naa else { return }
        Rullested.lagre(naa > 8 ? Rullested(mote: mote, y: naa) : nil)
    }
}
#endif
