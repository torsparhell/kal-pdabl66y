import Foundation
import SwiftMail
#if canImport(UIKit)
import UIKit
private typealias Skrift = UIFont
#else
import AppKit
private typealias Skrift = NSFont
#endif

/// Formatert tekst i e-post (Tor 2.12.2026): fet, kursiv, understreket og lenker. Standard er ren tekst;
/// slår du på formatering, sendes e-posten både som ren tekst og som enkel HTML.
enum RikTekst {
    static func html(_ tekst: NSAttributedString) -> String { htmlOgBilder(tekst).html }

    /// HTML-en og bildene som ligger inni teksten (innlimte bilder, Tor 6.12.2026). Bildene sendes som
    /// inline-vedlegg med Content-ID, og HTML-en viser dem med <img src="cid:…">, som Apple Mail og Gmail.
    static func htmlOgBilder(_ tekst: NSAttributedString) -> (html: String, bilder: [Attachment]) {
        var ut = ""
        var bilder: [Attachment] = []
        let hele = NSRange(location: 0, length: tekst.length)
        tekst.enumerateAttributes(in: hele) { attrs, range, _ in
            if let vedlegg = attrs[.attachment] as? NSTextAttachment {
                if let bilde = InnlimtBilde.vedlegg(vedlegg, nummer: bilder.count + 1) {
                    bilder.append(bilde)
                    ut += "<img src=\"cid:\(bilde.contentID ?? "")\" alt=\"\(escape(bilde.filename))\" style=\"max-width:100%;height:auto\">"
                }
                // Resten av området er tegnet for vedlegget (U+FFFC); ta med eventuell tekst etter
                let rest = (tekst.string as NSString).substring(with: range)
                    .replacingOccurrences(of: "\u{FFFC}", with: "")
                if rest.isEmpty { return }
                ut += escape(rest).replacingOccurrences(of: "\n", with: "<br>")
                return
            }
            var del = escape((tekst.string as NSString).substring(with: range))
            del = del.replacingOccurrences(of: "\n", with: "<br>")
            var fet = false, kursiv = false
            if let font = attrs[.font] as? Skrift {
                #if canImport(UIKit)
                let t = font.fontDescriptor.symbolicTraits
                fet = t.contains(.traitBold); kursiv = t.contains(.traitItalic)
                #else
                let t = font.fontDescriptor.symbolicTraits
                fet = t.contains(.bold); kursiv = t.contains(.italic)
                #endif
            }
            let understrek = ((attrs[.underlineStyle] as? Int) ?? 0) != 0
            if understrek { del = "<u>\(del)</u>" }
            if kursiv { del = "<i>\(del)</i>" }
            if fet { del = "<b>\(del)</b>" }
            if let lenke = (attrs[.link] as? URL)?.absoluteString ?? (attrs[.link] as? String) {
                del = "<a href=\"\(escape(lenke))\">\(del)</a>"
            }
            ut += del
        }
        return ("<div style=\"font-family:-apple-system,Helvetica,Arial,sans-serif;font-size:14px;line-height:1.4\">\(ut)</div>", bilder)
    }

    static func escape(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }
}

/// Et bilde limt inn i teksten i skrivevinduet. Holder på originalfila (sendes som den er) og viser
/// et bilde skalert ned til tekstbredden.
final class InnlimtBilde: NSTextAttachment {
    let fil: Attachment

    init(_ fil: Attachment, bredde: CGFloat) {
        let cid = "brev-\(UUID().uuidString.lowercased())@sparhell.no"
        self.fil = Attachment(filename: fil.filename, mimeType: fil.mimeType, data: fil.data,
                              contentID: cid, isInline: true)
        super.init(data: nil, ofType: nil)
        #if canImport(UIKit)
        if let bilde = UIImage(data: fil.data) {
            image = bilde
            let w = min(bilde.size.width, max(bredde, 60))
            bounds = CGRect(x: 0, y: 0, width: w, height: bilde.size.height * w / max(bilde.size.width, 1))
        }
        #else
        if let bilde = NSImage(data: fil.data) {
            image = bilde
            let w = min(bilde.size.width, max(bredde, 60))
            bounds = CGRect(x: 0, y: 0, width: w, height: bilde.size.height * w / max(bilde.size.width, 1))
        }
        #endif
    }

    // Kopier/klipp ut inne i teksten arkiverer bildet – ta med fila, så det ikke krasjer eller blir borte
    override class var supportsSecureCoding: Bool { true }

    override func encode(with coder: NSCoder) {
        super.encode(with: coder)
        coder.encode(fil.data as NSData, forKey: "brev.data")
        coder.encode(fil.filename as NSString, forKey: "brev.navn")
        coder.encode(fil.mimeType as NSString, forKey: "brev.type")
    }

    required init?(coder: NSCoder) {
        let data = (coder.decodeObject(of: NSData.self, forKey: "brev.data") as Data?) ?? Data()
        let navn = (coder.decodeObject(of: NSString.self, forKey: "brev.navn") as String?) ?? "Bilde.png"
        let type = (coder.decodeObject(of: NSString.self, forKey: "brev.type") as String?) ?? "image/png"
        fil = Attachment(filename: navn, mimeType: type, data: data,
                         contentID: "brev-\(UUID().uuidString.lowercased())@sparhell.no", isInline: true)
        super.init(coder: coder)
    }

    /// Vedlegget for et bilde i teksten. Bilder som er flyttet med klipp ut/lim inn inne i teksten
    /// kan ha blitt vanlige NSTextAttachment – de tas med som PNG.
    static func vedlegg(_ a: NSTextAttachment, nummer: Int) -> Attachment? {
        if let egen = a as? InnlimtBilde { return egen.fil }
        let cid = "brev-\(UUID().uuidString.lowercased())@sparhell.no"
        if let data = a.contents ?? a.fileWrapper?.regularFileContents {
            #if canImport(UIKit)
            guard UIImage(data: data) != nil else { return nil }
            #else
            guard NSImage(data: data) != nil else { return nil }
            #endif
            return Attachment(filename: "Bilde \(nummer).png", mimeType: "image/png", data: data, contentID: cid, isInline: true)
        }
        #if canImport(UIKit)
        guard let png = a.image?.pngData() else { return nil }
        #else
        guard let tiff = a.image?.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else { return nil }
        #endif
        return Attachment(filename: "Bilde \(nummer).png", mimeType: "image/png", data: png, contentID: cid, isInline: true)
    }
}

/// HTML for å skrive ut eller lagre en e-post som PDF (Tor 2.12.2026)
enum Utskrift {
    static func html(_ item: MailItem, _ message: Message?) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "nb_NO")
        f.dateFormat = "EEEE d. MMMM yyyy 'kl.' HH:mm"
        let til = MailItem.all(item.info.toAddresses).map { NameBook.display($0) }.joined(separator: ", ")
        let kopi = MailItem.all(item.info.ccAddresses).map { NameBook.display($0) }.joined(separator: ", ")
        var hode = "<h2 style=\"margin:0 0 8px\">\(RikTekst.escape(item.subject))</h2>"
        hode += "<div><b>Fra:</b> \(RikTekst.escape(item.senderName)) &lt;\(RikTekst.escape(item.senderAddress))&gt;</div>"
        if !til.isEmpty { hode += "<div><b>Til:</b> \(RikTekst.escape(til))</div>" }
        if !kopi.isEmpty { hode += "<div><b>Kopi:</b> \(RikTekst.escape(kopi))</div>" }
        hode += "<div><b>Dato:</b> \(f.string(from: item.date))</div>"
        let innhold: String
        if let html = message?.htmlBody, !html.isEmpty {
            innhold = html
        } else {
            innhold = "<pre style=\"white-space:pre-wrap;font-family:inherit\">\(RikTekst.escape(message?.textBody ?? item.preview ?? ""))</pre>"
        }
        return """
        <!doctype html><html><head><meta charset="utf-8">
        <style>body{font-family:-apple-system,Helvetica,Arial,sans-serif;font-size:12pt;color:#111;margin:0}
        img{max-width:100%;height:auto} table{max-width:100%} .hode{border-bottom:1px solid #ccc;padding-bottom:10px;margin-bottom:14px}</style>
        </head><body><div class="hode">\(hode)</div>\(innhold)</body></html>
        """
    }
}
