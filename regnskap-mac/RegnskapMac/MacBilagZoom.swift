import SwiftUI
import AppKit

// Mac-utgaven av BilagZoom (iPhone-utgaven med UIScrollView ligger i regnskap-ios/Regnskap/BelopIBilag.swift).
// Samme navn og samme tall ut (`ZoomStatus.skala` og `.forskyvning`), så haken og Endre i `BelopVisning` følger
// beløpet på samme måte. Zoom med to fingre på styreflaten.

struct BilagZoom: NSViewRepresentable {
    let sider: [NSImage]
    /// Området som skal vises når sidene er nye (beløpet appen tror er totalen)
    var fokus: CGRect?
    let status: ZoomStatus

    static let bredde: CGFloat = 1000
    static let mellomrom: CGFloat = 16

    /// Sidenes plass i innholdet
    static func rammer(_ sider: [NSImage]) -> [CGRect] {
        var y: CGFloat = 0
        return sider.map { s in
            let h = bredde * s.size.height / max(s.size.width, 1)
            defer { y += h + mellomrom }
            return CGRect(x: 0, y: y, width: bredde, height: h)
        }
    }

    func makeNSView(context: Context) -> ZoomFlate {
        let s = ZoomFlate(status: status)
        s.sett(sider)
        if let fokus { s.vis(fokus) }
        return s
    }

    func updateNSView(_ s: ZoomFlate, context: Context) {
        if s.sider.count != sider.count || zip(s.sider, sider).contains(where: { $0 !== $1 }) {
            s.sett(sider)
            if let fokus { s.vis(fokus) }
        }
    }
}

/// Innholdet med origo øverst til venstre, som på iPhone
private final class VendtFlate: NSView {
    override var isFlipped: Bool { true }
}

final class ZoomFlate: NSScrollView {
    private let innhold = VendtFlate()
    private(set) var sider: [NSImage] = []
    private let status: ZoomStatus
    private var bredde: CGFloat = 0
    private var venter: CGRect?

    init(status: ZoomStatus) {
        self.status = status
        super.init(frame: .zero)
        documentView = innhold
        hasVerticalScroller = true
        hasHorizontalScroller = true
        autohidesScrollers = true
        allowsMagnification = true
        drawsBackground = true
        backgroundColor = .underPageBackgroundColor
        contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(flyttet),
                                               name: NSView.boundsDidChangeNotification, object: contentView)
    }
    required init?(coder: NSCoder) { fatalError() }

    func sett(_ nye: [NSImage]) {
        sider = nye
        innhold.subviews.forEach { $0.removeFromSuperview() }
        let rammer = BilagZoom.rammer(nye)
        for (s, r) in zip(nye, rammer) {
            let v = NSImageView(image: s)
            v.imageScaling = .scaleAxesIndependently
            v.frame = r
            v.wantsLayer = true
            v.layer?.backgroundColor = NSColor.white.cgColor
            innhold.addSubview(v)
        }
        innhold.frame = CGRect(x: 0, y: 0, width: BilagZoom.bredde, height: max(rammer.last?.maxY ?? 0, 1))
        bredde = 0
        needsLayout = true
    }

    override func layout() {
        super.layout()
        guard bounds.width > 0, bounds.width != bredde else { return }
        bredde = bounds.width
        let minst = max(contentSize.width, 1) / BilagZoom.bredde
        minMagnification = minst
        maxMagnification = minst * 8
        magnification = minst
        if let r = venter { venter = nil; vis(r) }
        flyttet()
    }

    /// Ruller så området står midt i ruta
    func vis(_ r: CGRect) {
        guard bredde > 0 else { venter = r; return }
        let synlig = contentView.bounds.size
        let p = CGPoint(x: max(0, min(r.midX - synlig.width / 2, innhold.frame.width - synlig.width)),
                        y: max(0, min(r.midY - synlig.height / 2, innhold.frame.height - synlig.height)))
        contentView.scroll(to: p)
        reflectScrolledClipView(contentView)
    }

    @objc private func flyttet() {
        let k = magnification
        let o = contentView.bounds.origin
        let ny = CGPoint(x: o.x * k, y: o.y * k)
        // Utenfor visningsoppdateringen, så SwiftUI ikke får endringer midt i en tegning
        DispatchQueue.main.async { [status] in
            if status.skala != k { status.skala = k }
            if status.forskyvning != ny { status.forskyvning = ny }
        }
    }
}
