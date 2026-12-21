import SwiftUI
import AppKit

// Broer fra iPhone-koden til Mac. Skjermene i regnskap-ios/Regnskap er skrevet for iPhone; her får Macen de få
// UIKit-navnene de bruker, så skjermene kan være de samme i begge utgavene uten #if rundt hver linje.

typealias UIFont = NSFont
typealias UIColor = NSColor

extension NSImage {
    /// Som på iPhone: bildet som JPEG
    func jpegData(compressionQuality: CGFloat) -> Data? {
        guard let tiff = tiffRepresentation, let rep = NSBitmapImageRep(data: tiff) else { return nil }
        return rep.representation(using: .jpeg, properties: [.compressionFactor: compressionQuality])
    }
}

/// Systemfargene iPhone-skjermene bruker med `Color(.label)` og lignende
extension NSColor {
    static var label: NSColor { .labelColor }
    static var secondaryLabel: NSColor { .secondaryLabelColor }
    static var systemBackground: NSColor { .windowBackgroundColor }
    static var secondarySystemBackground: NSColor { .underPageBackgroundColor }
    static var secondarySystemGroupedBackground: NSColor { .controlBackgroundColor }
    static var systemGray3: NSColor { .tertiaryLabelColor }
    static var systemGray4: NSColor { .quaternaryLabelColor }
}

/// Utklippstavla med samme navn som på iPhone («Kopier KID», «Kopier kontonummeret»)
final class UIPasteboard {
    static let general = UIPasteboard()
    var string: String? {
        get { NSPasteboard.general.string(forType: .string) }
        set {
            NSPasteboard.general.clearContents()
            if let newValue { NSPasteboard.general.setString(newValue, forType: .string) }
        }
    }
}

/// PDF-tegning med samme navn som på iPhone (protokollutdrag, internt bilag, e-post som PDF).
/// Sidene tegnes med origo øverst til venstre, som på iPhone.
final class UIGraphicsPDFRendererContext {
    fileprivate let cg: CGContext
    private let side: CGRect
    private var apen = false

    fileprivate init(cg: CGContext, side: CGRect) {
        self.cg = cg
        self.side = side
    }

    func beginPage() {
        avsluttSide()
        cg.beginPDFPage(nil)
        cg.translateBy(x: 0, y: side.height)
        cg.scaleBy(x: 1, y: -1)
        NSGraphicsContext.current = NSGraphicsContext(cgContext: cg, flipped: true)
        apen = true
    }

    fileprivate func avsluttSide() {
        guard apen else { return }
        cg.endPDFPage()
        apen = false
    }
}

struct UIGraphicsPDFRenderer {
    let bounds: CGRect
    init(bounds: CGRect) { self.bounds = bounds }

    func pdfData(_ tegn: (UIGraphicsPDFRendererContext) -> Void) -> Data {
        let data = NSMutableData()
        var boks = bounds
        guard let mottak = CGDataConsumer(data: data as CFMutableData),
              let cg = CGContext(consumer: mottak, mediaBox: &boks, nil) else { return Data() }
        let forrige = NSGraphicsContext.current
        let ctx = UIGraphicsPDFRendererContext(cg: cg, side: bounds)
        tegn(ctx)
        ctx.avsluttSide()
        cg.closePDF()
        NSGraphicsContext.current = forrige
        return data as Data
    }
}

// MARK: Lesbar tekst på Mac

/// De små tekststilene er 10–11 pt på Mac. Regelen er minst 12 pt (Tor 10.12.2026: «for liten og uleselig tekst»).
/// Skjermene skriver `.font(.footnote)`, `.caption`, `.caption2` og `.subheadline` som på iPhone; på Mac treffer de
/// `font(_:)` under og blir `.callout` (12 pt på Mac, tekststil i stedet for fast størrelse – gk-regnskap-3-19).
/// Alle andre stiler (body, headline, title og de andre) går til SwiftUI som før.
struct MacSkrift {
    let font: Font

    static let footnote = MacSkrift(font: .callout)
    static let caption = MacSkrift(font: .callout)
    static let caption2 = MacSkrift(font: .callout)
    static let subheadline = MacSkrift(font: .callout)

    func weight(_ w: Font.Weight) -> MacSkrift { MacSkrift(font: font.weight(w)) }
    func bold() -> MacSkrift { MacSkrift(font: font.bold()) }
    func italic() -> MacSkrift { MacSkrift(font: font.italic()) }
    func monospacedDigit() -> MacSkrift { MacSkrift(font: font.monospacedDigit()) }
    func monospaced() -> MacSkrift { MacSkrift(font: font.monospaced()) }
}

extension View {
    func font(_ skrift: MacSkrift) -> some View { font(Optional(skrift.font)) }
}

extension Text {
    func font(_ skrift: MacSkrift) -> Text { font(Optional(skrift.font)) }
}
