import CoreGraphics
import Felles
import Foundation
import ImageIO
import PDFKit
import UniformTypeIdentifiers

/// Gjør filer om til vedlegg på enheten. Ingenting sendes noe sted herfra.
enum Vedleggsleser {
    /// Feilen sier hva som var galt, og hva Tor kan gjøre
    struct Feil: Error, Equatable { var tekst: String }

    static func erLyd(_ navn: String, _ type: UTType? = nil) -> Bool { slag(navn, type)?.conforms(to: .audio) ?? false }
    private static func slag(_ navn: String, _ type: UTType?) -> UTType? { type ?? UTType(filenameExtension: (navn as NSString).pathExtension.lowercased()) }

    /// Bilder fra Bilder-appen og kameraet kommer uten filetternavn: se på innholdet
    private static func erBilde(_ data: Data) -> Bool {
        guard let k = CGImageSourceCreateWithData(data as CFData, nil), let t = CGImageSourceGetType(k) else { return false }
        return UTType(t as String)?.conforms(to: .image) == true
    }

    static func les(_ data: Data, navn: String, type: UTType? = nil) throws -> Vedlegg {
        let t = slag(navn, type)
        if t?.conforms(to: .pdf) == true || data.starts(with: Data("%PDF-".utf8)) { return try pdf(data, navn: navn) }
        if t?.conforms(to: .image) == true || (t == nil && erBilde(data)) { return try bilde(data, navn: navn) }
        guard data.count <= 8_000_000 else { throw Feil(tekst: "«\(navn)» er for stor. Tekstfiler kan være opptil 8 MB.") }
        guard let s = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .windowsCP1252), !s.contains("\0") else {
            throw Feil(tekst: "«\(navn)» kan ikke leses her. Bruk PDF, tekst, bilde eller lyd.")
        }
        guard !s.allSatisfy(\.isWhitespace) else { throw Feil(tekst: "«\(navn)» er tom.") }
        return Vedlegg(type: .tekst, navn: navn, tekst: s)
    }

    static func pdf(_ data: Data, navn: String) throws -> Vedlegg {
        guard let d = PDFDocument(data: data) else { throw Feil(tekst: "«\(navn)» lot seg ikke lese. Fila kan være skadet.") }
        guard !d.isLocked else { throw Feil(tekst: "«\(navn)» er låst med passord.") }
        let sider = (0..<d.pageCount).compactMap { i -> String? in
            let t = (d.page(at: i)?.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return t.isEmpty ? nil : "[Side \(i + 1)]\n\(t)"
        }
        guard !sider.isEmpty else { throw Feil(tekst: "«\(navn)» har ingen tekst å lese. Den er trolig skannet. Legg den ved som bilde.") }
        return Vedlegg(type: .pdf, navn: navn, tekst: sider.joined(separator: "\n\n"), sider: d.pageCount)
    }

    /// Alltid JPEG, for tjenesten tar ikke HEIC. Hvit bunn, så gjennomsiktige bilder ikke blir svarte.
    static func bilde(_ data: Data, navn: String) throws -> Vedlegg {
        let feil = Feil(tekst: "«\(navn)» lot seg ikke lese. Fila kan være skadet.")
        guard let k = CGImageSourceCreateWithData(data as CFData, nil), let b = Komprimering.nedskalert(k),
              let c = CGContext(data: nil, width: b.width, height: b.height, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { throw feil }
        let r = CGRect(x: 0, y: 0, width: b.width, height: b.height)
        c.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        c.fill(r)
        c.draw(b, in: r)
        guard let ferdig = c.makeImage(), let j = Komprimering.jpeg(ferdig, kvalitet: 0.8) else { throw feil }
        return Vedlegg(type: .bilde, navn: navn, data: "data:image/jpeg;base64," + j.base64EncodedString())
    }
}
