import CoreGraphics
import Felles
import Foundation
import ImageIO
import PDFKit
#if os(iOS)
import Vision
#endif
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
        func merket(_ antall: Int, _ les: (PDFPage) -> String) -> [String] {
            (0..<antall).compactMap { i -> String? in
                let t = (d.page(at: i).map(les) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                return t.isEmpty ? nil : "[Side \(i + 1)]\n\(t)"
            }
        }
        var sider = merket(d.pageCount) { $0.string ?? "" }
        #if os(iOS)
        // Et skjermbilde lagret som PDF har bare bilde: les teksten på enheten
        if sider.isEmpty { sider = merket(min(d.pageCount, 20), tekstIBildet) }
        #endif
        guard !sider.isEmpty else { throw Feil(tekst: "«\(navn)» har ingen tekst å lese. Den er trolig skannet. Legg den ved som bilde.") }
        return Vedlegg(type: .pdf, navn: navn, tekst: sider.joined(separator: "\n\n"), sider: d.pageCount)
    }

    #if os(iOS)
    private static func tekstIBildet(_ side: PDFPage) -> String {
        let r = side.bounds(for: .mediaBox)
        guard r.width > 0, r.height > 0 else { return "" }
        let s = min(3, 1500 / r.width, 12000 / r.height)
        guard let bilde = side.thumbnail(of: CGSize(width: r.width * s, height: r.height * s), for: .mediaBox).cgImage else { return "" }
        let sporsmaal = VNRecognizeTextRequest()
        sporsmaal.recognitionLevel = .accurate
        sporsmaal.automaticallyDetectsLanguage = true
        guard (try? VNImageRequestHandler(cgImage: bilde).perform([sporsmaal])) != nil else { return "" }
        return (sporsmaal.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
    }
    #endif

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

/// Lang innlimt tekst blir et tekstvedlegg (Tor 1.1.2027): skrivefeltet fryser med tusenvis av linjer
enum Innliming {
    static let navn = "Innlimt tekst"
    static func linjer(_ s: String) -> Int {
        var n = s.utf8.reduce(1) { $1 == 10 ? $0 + 1 : $0 }
        if s.utf8.last == 10 { n -= 1 }
        return n
    }
    static func erLang(_ s: String) -> Bool { s.utf8.count >= 200 && (s.count >= 2000 || linjer(s) >= 30) }
    static func vedlegg(_ s: String) -> Vedlegg { Vedlegg(type: .tekst, navn: navn, tekst: s) }
    /// For lang til å tegnes i skrivefeltet eller i en boble uten at appen står fast
    static func forLang(_ s: String) -> Bool { s.utf8.count > 8000 }
    /// Et lagret utkast med så lang tekst gjorde at appen ikke åpnet: teksten flyttes til et vedlegg
    static func trygt(_ u: Utkast) -> Utkast { forLang(u.tekst) ? Utkast(vedlegg: u.vedlegg + [vedlegg(u.tekst)]) : u }
    /// Det som kom inn i ett jafs mellom to utgaver av feltet. nil når det er vanlig skriving.
    static func skill(_ gammel: String, _ ny: String) -> (rest: String, innlimt: String)? {
        guard ny.utf8.count - gammel.utf8.count >= 200 else { return nil }
        let a = Array(gammel), b = Array(ny)
        var foran = 0, bak = 0
        while foran < a.count, foran < b.count, a[foran] == b[foran] { foran += 1 }
        while bak < a.count - foran, bak < b.count - foran, a[a.count - 1 - bak] == b[b.count - 1 - bak] { bak += 1 }
        let inn = String(b[foran..<(b.count - bak)])
        guard erLang(inn) else { return nil }
        return (String(b[..<foran]) + String(b[(b.count - bak)...]), inn)
    }
}
