import Foundation
import UniformTypeIdentifiers
import SwiftMail
#if os(iOS)
import UIKit
private typealias Bilde = UIImage
#else
import AppKit
private typealias Bilde = NSImage
#endif

/// Lim inn et kopiert bilde i skrivevinduet (Tor 6.12.2026): bildet settes inn der markøren står, inni
/// teksten, som i Apple Mail og Gmail. Originalen beholdes; ved sending spør Brev om bildene skal krympes. Formatering slås på (bilder krever formatert e-post), og bildet
/// sendes som inline-vedlegg (`InnlimtBilde` i Services/RikTekst.swift). Vanlig tekst limes inn som før.
enum LimInnBilde {
    /// Tekst som bare er én lenke (Safari legger lenken ved når du kopierer et bilde) teller ikke som tekst
    static func erBareLenke(_ tekst: String?) -> Bool {
        guard let t = tekst?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else { return true }
        return !t.contains(where: \.isWhitespace) && (t.hasPrefix("http") || t.hasPrefix("file:"))
    }

    static func navn(_ nummer: Int, _ ext: String) -> String { "Bilde \(nummer).\(ext)" }

    /// Krympet utgave for sending (Tor 6.12.2026: spør ved sending): høyst 2048 punkter på lengste side,
    /// JPEG. nil hvis bildet allerede er lite nok (under ca. 1 MB og innenfor 2048), så det sendes som det er.
    static func krympet(_ fil: Attachment) -> Attachment? {
        guard fil.mimeType.hasPrefix("image/"), fil.mimeType != "image/gif",
              let bilde = Bilde(data: fil.data) else { return nil }
        let maks: CGFloat = 2048
        let lengst = max(bilde.size.width, bilde.size.height)
        guard fil.data.count > 1_000_000 || lengst > maks else { return nil }
        let skala = min(1, maks / max(lengst, 1))
        let ny = CGSize(width: (bilde.size.width * skala).rounded(), height: (bilde.size.height * skala).rounded())
        #if os(iOS)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let liten = UIGraphicsImageRenderer(size: ny, format: format).image { _ in bilde.draw(in: CGRect(origin: .zero, size: ny)) }
        guard let jpeg = liten.jpegData(compressionQuality: 0.8) else { return nil }
        #else
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(ny.width), pixelsHigh: Int(ny.height),
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSColor.white.setFill()
        CGRect(origin: .zero, size: ny).fill()
        bilde.draw(in: CGRect(origin: .zero, size: ny))
        NSGraphicsContext.restoreGraphicsState()
        guard let jpeg = rep.representation(using: .jpeg, properties: [.compressionFactor: 0.8]) else { return nil }
        #endif
        guard jpeg.count < fil.data.count * 9 / 10 else { return nil }
        let stamme = (fil.filename as NSString).deletingPathExtension
        return Attachment(filename: stamme + ".jpg", mimeType: "image/jpeg", data: jpeg,
                          contentID: fil.contentID, isInline: fil.isInline)
    }

    /// Spørsmålet ved sending: «Krymp bildene eller send i originalstørrelse?» (Tor 6.12.2026).
    /// nil når ingen bilder blir merkbart mindre, så Brev ikke spør unødig.
    struct Valg: Identifiable {
        let id = UUID()
        let tid: Date?
        let krympet: [Attachment]
        let original: Int
        let ny: Int

        static func mb(_ bytes: Int) -> String {
            ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
        }
    }

    static func valg(_ alle: [Attachment], tid: Date?) -> Valg? {
        var noe = false
        let krympet = alle.map { fil -> Attachment in
            guard let liten = krympet(fil) else { return fil }
            noe = true
            return liten
        }
        guard noe else { return nil }
        return Valg(tid: tid, krympet: krympet,
                    original: alle.reduce(0) { $0 + $1.data.count }, ny: krympet.reduce(0) { $0 + $1.data.count })
    }

    /// Kan noen av vedleggene bli krympet? Billig sjekk (bare MIME-typen), så Send uten bilder går rett videre.
    static func harBilder(_ alle: [Attachment]) -> Bool {
        alle.contains { $0.mimeType.hasPrefix("image/") && $0.mimeType != "image/gif" }
    }

    /// Vedleggene er uforanderlige verdier (Data er kopi-ved-skriving), så de kan trygt flyttes mellom tråder
    private struct Pakke<T>: @unchecked Sendable { let verdi: T }

    /// `valg` utenfor hovedtråden (feiljakt 6.12.2026): å dekode og gjøre om store bilder til JPEG tok
    /// sekunder, og Send hang så lenge. Svaret kommer tilbake på hovedtråden når det er ferdig.
    static func valgIBakgrunnen(_ alle: [Attachment], tid: Date?) async -> Valg? {
        let inn = Pakke(verdi: alle)
        let ut = await Task.detached(priority: .userInitiated) {
            Pakke(verdi: valg(inn.verdi, tid: tid))
        }.value
        return ut.verdi
    }

    /// Setter bildene inn i teksten der markøren står og returnerer hvor markøren skal stå etterpå
    static func settInn(_ bilder: [Attachment], i lager: NSTextStorage, ved område: NSRange,
                        attributter: [NSAttributedString.Key: Any]) -> Int {
        let ut = NSMutableAttributedString()
        for fil in bilder {
            ut.append(NSAttributedString(attachment: InnlimtBilde(fil)))
        }
        // Linjeskift etter bildet, så du kan skrive videre under det
        ut.append(NSAttributedString(string: "\n", attributes: attributter))
        lager.replaceCharacters(in: område, with: ut)
        return område.location + ut.length
    }

    /// Teksten med bildene på plass igjen (kladd, minimert utkast): hvert U+FFFC i teksten byttes med
    /// neste bilde (teksten og bildene lagres alltid sammen, så antallet stemmer).
    static func gjenoppbygd(_ tekst: String, bilder: [Attachment], attributter: [NSAttributedString.Key: Any]) -> NSAttributedString {
        let ut = NSMutableAttributedString()
        var rest = bilder[...]
        for (n, del) in tekst.components(separatedBy: "\u{FFFC}").enumerated() {
            if n > 0, let fil = rest.popFirst() { ut.append(NSAttributedString(attachment: InnlimtBilde(fil))) }
            ut.append(NSAttributedString(string: del, attributes: attributter))
        }
        return ut
    }

    #if os(iOS)
    /// Skal Lim inn gi bilde i stedet for tekst?
    static var harBilde: Bool {
        let tavle = UIPasteboard.general
        return tavle.hasImages && (!tavle.hasStrings || erBareLenke(tavle.string))
    }

    /// Bildene på utklippstavla. PNG (skjermbilder) beholdes, HEIC gjøres om til JPEG så mottakeren kan åpne det.
    static func bilder(start nummer: Int) -> [Attachment] {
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
    /// Det ⌘V skal gjøre: bilder settes inn i teksten, andre filer fra Finder legges ved.
    /// Begge tomme = lim inn tekst som vanlig.
    static func innhold(start nummer: Int) -> (bilder: [Attachment], filer: [Attachment]) {
        let tavle = NSPasteboard.general
        // Filer fra Finder (tavla har også filnavnet som tekst, så sjekk filene først)
        if let urls = tavle.readObjects(forClasses: [NSURL.self],
                                        options: [.urlReadingFileURLsOnly: true]) as? [URL], !urls.isEmpty {
            var bilder: [Attachment] = [], filer: [Attachment] = []
            for url in urls {
                guard let data = try? Data(contentsOf: url) else { continue }
                let type = UTType(filenameExtension: url.pathExtension)
                let fil = Attachment(filename: url.lastPathComponent,
                                     mimeType: type?.preferredMIMEType ?? "application/octet-stream", data: data)
                if type?.conforms(to: .image) == true, NSImage(data: data) != nil { bilder.append(fil) } else { filer.append(fil) }
            }
            return (bilder, filer)
        }
        guard erBareLenke(tavle.string(forType: .string)) else { return ([], []) }
        if let data = tavle.data(forType: .png) {
            return ([Attachment(filename: navn(nummer, "png"), mimeType: "image/png", data: data)], [])
        }
        if let data = tavle.data(forType: NSPasteboard.PasteboardType(UTType.jpeg.identifier)) {
            return ([Attachment(filename: navn(nummer, "jpg"), mimeType: "image/jpeg", data: data)], [])
        }
        if let data = tavle.data(forType: .tiff), let rep = NSBitmapImageRep(data: data),
           let png = rep.representation(using: .png, properties: [:]) {
            return ([Attachment(filename: navn(nummer, "png"), mimeType: "image/png", data: png)], [])
        }
        return ([], [])
    }
    #endif
}
