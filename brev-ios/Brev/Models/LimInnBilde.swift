import Foundation
import UniformTypeIdentifiers
import SwiftMail
#if os(iOS)
import UIKit
#else
import AppKit
#endif

/// Lim inn et kopiert bilde i skrivevinduet (Tor 6.12.2026): bildet legges ved e-posten og vises
/// i vedleggsraden over teksten, som bilder valgt fra Bilder. Er det vanlig tekst på utklippstavla,
/// limes teksten inn som før.
enum LimInnBilde {
    /// Tekst som bare er én lenke (Safari legger lenken ved når du kopierer et bilde) teller ikke som tekst
    static func erBareLenke(_ tekst: String?) -> Bool {
        guard let t = tekst?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else { return true }
        return !t.contains(where: \.isWhitespace) && (t.hasPrefix("http") || t.hasPrefix("file:"))
    }

    /// Navnet «Bilde N.ext», som når bilder velges fra Bilder
    static func navn(_ nummer: Int, _ ext: String) -> String { "Bilde \(nummer).\(ext)" }

    #if os(iOS)
    /// Skal Lim inn gi et vedlegg i stedet for tekst?
    static var harBilde: Bool {
        let tavle = UIPasteboard.general
        return tavle.hasImages && (!tavle.hasStrings || erBareLenke(tavle.string))
    }

    /// Bildene på utklippstavla som vedlegg. PNG (skjermbilder) beholdes, HEIC gjøres om til JPEG
    /// så mottakeren kan åpne det.
    static func vedlegg(start nummer: Int) -> [Attachment] {
        let tavle = UIPasteboard.general
        var ut: [Attachment] = []
        for item in tavle.items {
            let n = nummer + ut.count
            if let data = item[UTType.png.identifier] as? Data {
                ut.append(Attachment(filename: navn(n, "png"), mimeType: "image/png", data: data))
            } else if let data = item[UTType.jpeg.identifier] as? Data {
                ut.append(Attachment(filename: navn(n, "jpg"), mimeType: "image/jpeg", data: data))
            } else if let data = item[UTType.gif.identifier] as? Data {
                ut.append(Attachment(filename: navn(n, "gif"), mimeType: "image/gif", data: data))
            } else if let bilde = item.values.lazy.compactMap({ $0 as? UIImage ?? ($0 as? Data).flatMap(UIImage.init(data:)) }).first,
                      let data = bilde.jpegData(compressionQuality: 0.85) {
                ut.append(Attachment(filename: navn(n, "jpg"), mimeType: "image/jpeg", data: data))
            }
        }
        if ut.isEmpty, let bilde = tavle.image, let data = bilde.jpegData(compressionQuality: 0.85) {
            ut.append(Attachment(filename: navn(nummer, "jpg"), mimeType: "image/jpeg", data: data))
        }
        return ut
    }
    #else
    /// Filer kopiert i Finder, eller bilder kopiert fra en app. Tom liste = lim inn tekst som vanlig.
    static func vedlegg(start nummer: Int) -> [Attachment] {
        let tavle = NSPasteboard.general
        // Filer fra Finder (tavla har også filnavnet som tekst, så sjekk filene først)
        if let urls = tavle.readObjects(forClasses: [NSURL.self],
                                        options: [.urlReadingFileURLsOnly: true]) as? [URL], !urls.isEmpty {
            return urls.compactMap { url in
                guard let data = try? Data(contentsOf: url) else { return nil }
                let type = UTType(filenameExtension: url.pathExtension)
                return Attachment(filename: url.lastPathComponent,
                                  mimeType: type?.preferredMIMEType ?? "application/octet-stream", data: data)
            }
        }
        guard erBareLenke(tavle.string(forType: .string)) else { return [] }
        if let data = tavle.data(forType: .png) {
            return [Attachment(filename: navn(nummer, "png"), mimeType: "image/png", data: data)]
        }
        if let data = tavle.data(forType: NSPasteboard.PasteboardType(UTType.jpeg.identifier)) {
            return [Attachment(filename: navn(nummer, "jpg"), mimeType: "image/jpeg", data: data)]
        }
        if let data = tavle.data(forType: .tiff), let rep = NSBitmapImageRep(data: data),
           let png = rep.representation(using: .png, properties: [:]) {
            return [Attachment(filename: navn(nummer, "png"), mimeType: "image/png", data: png)]
        }
        return []
    }
    #endif
}
