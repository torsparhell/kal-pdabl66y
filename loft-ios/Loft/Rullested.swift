import SwiftUI
import UIKit

// Hvor langt ned hver fane var rullet, også etter at appen har vært helt lukket (Tor 13.12.2026). Stedet settes én gang per
// oppstart og fane, så snart innholdet er langt nok. Rører han skjermen før det, blir lista stående der den er.

extension View {
    /// Settes på lista eller rulleflata i fanen.
    func huskerRullested(_ fane: String) -> some View { background { Rullevakt(fane: fane).accessibilityHidden(true) } }
}

private struct Rullevakt: UIViewRepresentable {
    let fane: String
    func makeUIView(context: Context) -> RullevaktView { RullevaktView(fane: fane) }
    func updateUIView(_ v: RullevaktView, context: Context) {}
}

/// Usynlig visning bak lista: finner rulleflata og setter og leser stedet i den.
private final class RullevaktView: UIView {
    @MainActor private static var brukt: Set<String> = []
    private let nokkel: String
    private weak var liste: UIScrollView?
    private var skalTil: CGFloat?
    private var folger: NSKeyValueObservation?
    private var takt: CADisplayLink?
    private var frist = Date.distantFuture
    private var lagring: Task<Void, Never>?

    init(fane: String) {
        nokkel = "rullet." + fane
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        if Self.brukt.insert(fane).inserted { skalTil = (UserDefaults.standard.object(forKey: nokkel) as? Double).map { CGFloat($0) } }
        NotificationCenter.default.addObserver(self, selector: #selector(lagreNa), name: UIApplication.willResignActiveNotification, object: nil)
    }
    required init?(coder: NSCoder) { nil }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil else { takt?.invalidate(); takt = nil; return }
        finnLista()
        if skalTil != nil, takt == nil {
            frist = Date().addingTimeInterval(3)   // det som hentes fra nettet, får tre sekunder på seg
            takt = CADisplayLink(target: self, selector: #selector(bilde))
            takt?.add(to: .main, forMode: .common)
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        finnLista()
    }

    @objc private func bilde() {
        finnLista()
        if let y = skalTil, let l = liste, l.bounds.height > 0, l.contentSize.height > 0 {
            // Går så langt det går med en gang; står ikke og venter øverst til fristen
            if l.isTracking || l.isDecelerating || gaTil(y, i: l) || Date() > frist { skalTil = nil }
        }
        if skalTil == nil || Date() > frist { skalTil = nil; takt?.invalidate(); takt = nil }
    }

    /// Lista anslår høyden på rader den ikke har vist, så den virker kortere enn den er. Går så langt ned den kan nå;
    /// da måles radene der, lengden vokser, og vi går videre. Sant når stedet er nådd.
    private func gaTil(_ y: CGFloat, i l: UIScrollView) -> Bool {
        for _ in 0..<12 {
            let topp = -l.adjustedContentInset.top
            let maks = max(topp, l.contentSize.height + l.adjustedContentInset.bottom - l.bounds.height)
            let ny = min(max(y, topp), maks)
            if abs(l.contentOffset.y - ny) < 1 { break }
            l.contentOffset.y = ny
            // Radene i en liste får riktig høyde først på skjermen
            l.layoutIfNeeded()
        }
        return l.contentOffset.y >= y - 1
    }

    private func finnLista() {
        guard liste == nil, window != nil else { return }
        func sok(_ v: UIView, _ dybde: Int) -> UIScrollView? {
            // Tekstfelt over flere linjer ruller også, men er ikke lista
            if let s = v as? UIScrollView, !(s is UITextView) { return s }
            guard dybde > 0 else { return nil }
            for u in v.subviews { if let s = sok(u, dybde - 1) { return s } }
            return nil
        }
        var opp: UIView? = superview
        for _ in 0..<4 {
            guard let o = opp else { return }
            if let s = sok(o, 5) { liste = s; break }
            opp = o.superview
        }
        folger = liste?.observe(\.contentOffset) { [weak self] _, _ in MainActor.assumeIsolated { self?.rullet() } }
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
        guard skalTil == nil, let l = liste, l.window != nil, l.bounds.height > 0 else { return }
        if l.contentOffset.y + l.adjustedContentInset.top > 8 {
            UserDefaults.standard.set(Double(l.contentOffset.y), forKey: nokkel)
        } else {
            UserDefaults.standard.removeObject(forKey: nokkel)
        }
    }
}
