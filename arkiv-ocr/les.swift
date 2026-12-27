// Leseren til arkivet (23.12.2026): får ÉN fil, skriver teksten side for side som JSON. Alt skjer på MacBooken med Apples egne
// rammeverk (Vision, PDFKit, textutil) – gratis, uten nett. Skriver aldri tekst, filnavn eller stier til loggen.
//   les <fil> <type> <ut.json> [fra] [sekunder]      type: pdf | bilde | doc | docx | rtf | pptx | xlsx
//        PDF: begynner på side «fra» og gir seg etter «sekunder» (alltid minst én side). «totalt» i svaret = antall sider i fila.
//   les selvtest <mappe>            prøver med oppdiktede sider
// Sluttkoder: 0 ok, 3 låst med passord, 4 kan ikke åpnes.
import AppKit
import CoreGraphics
import Foundation
import ImageIO
import PDFKit
import Vision

struct Side { var t: String; var ocr: Bool; var maal: [String: Double]? }

// ---------- OCR ----------
let sprak: [String] = {
    let r = VNRecognizeTextRequest(); r.recognitionLevel = .accurate
    let finnes = (try? r.supportedRecognitionLanguages()) ?? []
    let onsket = ["nb-NO", "no-NO", "nn-NO", "en-US"].filter { finnes.contains($0) }
    return onsket.isEmpty ? ["en-US"] : onsket
}()

struct Lesing { var tekst = ""; var tegn = 0; var konf = 0.0; var lav = 0.0; var linjer = 0; var felt = 0; var skjev = false
    var poeng: Double { Double(tegn) * konf } }

func lesEn(_ bilde: CGImage, _ retning: CGImagePropertyOrientation) -> Lesing {
    var l = Lesing()
    let tekst = VNRecognizeTextRequest(); tekst.recognitionLevel = .accurate; tekst.usesLanguageCorrection = true; tekst.recognitionLanguages = sprak
    let felt = VNDetectTextRectanglesRequest()
    let h = VNImageRequestHandler(cgImage: bilde, orientation: retning, options: [:])
    do { try h.perform([tekst, felt]) } catch { return l }
    l.felt = felt.results?.count ?? 0
    var linjer: [String] = [], sum = 0.0, lave = 0, skjeve = 0, talt = 0
    let snudd = [.left, .right].contains(retning)
    let b = Double(snudd ? bilde.height : bilde.width), hoy = Double(snudd ? bilde.width : bilde.height)
    for o in tekst.results ?? [] {
        guard let k = o.topCandidates(1).first else { continue }
        let n = k.string.filter { !$0.isWhitespace }.count
        if n == 0 { continue }
        linjer.append(k.string)
        l.tegn += n; sum += Double(k.confidence) * Double(n)
        if k.confidence < 0.5 { lave += n }
        if n >= 4 {   // hvilken vei går linja? rett = fra venstre mot høyre
            let dx = Double(o.topRight.x - o.topLeft.x) * b, dy = Double(o.topRight.y - o.topLeft.y) * hoy
            talt += n; if dx < abs(dy) { skjeve += n }
        }
    }
    l.linjer = linjer.count
    if l.tegn > 0 { l.konf = sum / Double(l.tegn); l.lav = Double(lave) / Double(l.tegn) }
    l.skjev = talt > 0 && skjeve * 2 > talt
    l.tekst = linjer.joined(separator: "\n")
    return l
}

/// Leser bildet, og prøver de andre retningene når teksten ligger på siden eller står på hodet, eller når det er tekst som ikke lot seg lese.
func ocr(_ bilde: CGImage, dokument: Bool) -> Side {
    var best = lesEn(bilde, .up), grader = 0.0
    if best.skjev || (best.tegn < 40 && best.felt >= 5) || (dokument && best.tegn > 0 && best.konf < 0.4) {
        for (r, g) in [(CGImagePropertyOrientation.right, 90.0), (.left, 270.0), (.down, 180.0)] {
            let n = lesEn(bilde, r)
            if (!n.skjev && best.skjev && n.poeng > best.poeng * 0.7) || n.poeng > best.poeng * 1.2 { best = n; grader = g }
        }
    }
    return Side(t: best.tekst, ocr: true, maal: ["konf": best.konf, "lav": best.lav, "linjer": Double(best.linjer), "felt": Double(best.felt), "blekk": blekk(bilde), "snudd": grader])
}

/// Andel mørke piksler i en liten gråtone-kopi: skiller en blank side fra en side med innhold.
func blekk(_ b: CGImage) -> Double {
    let w = 200, h = max(1, min(400, b.height * 200 / max(1, b.width)))
    guard let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return 0 }
    c.setFillColor(gray: 1, alpha: 1); c.fill(CGRect(x: 0, y: 0, width: w, height: h))
    c.draw(b, in: CGRect(x: 0, y: 0, width: w, height: h))
    guard let d = c.data?.assumingMemoryBound(to: UInt8.self) else { return 0 }
    var n = 0
    for i in 0..<(w * h) where d[i] < 128 { n += 1 }
    return Double(n) / Double(w * h)
}

// ---------- Filtypene ----------
func tegnI(_ s: String) -> Int { s.filter { !$0.isWhitespace }.count }

func tegnSide(_ s: PDFPage) -> CGImage? {
    let r = s.bounds(for: .cropBox), liggende = s.rotation % 180 != 0
    let b = liggende ? r.height : r.width, h = liggende ? r.width : r.height
    guard b > 1, h > 1 else { return nil }
    let skala = min(max(300.0 / 72.0, 2000 / max(b, h)), 4000 / max(b, h))   // 300 punkter per tomme, høyst 4000 piksler
    let bilde = s.thumbnail(of: NSSize(width: b * skala, height: h * skala), for: .cropBox)
    return bilde.cgImage(forProposedRect: nil, context: nil, hints: nil)
}

/// Sidene fra og med `fra`, til `sekunder` er brukt. Store PDF-er leses i flere omganger, så minnet frigjøres og ingenting går tapt ved avbrudd.
var pdfSider = 0
func lesPDF(_ fil: URL, fra: Int = 1, sekunder: Double = .infinity) -> [Side] {
    guard let d = PDFDocument(url: fil) else { exit(4) }
    if d.isLocked { exit(3) }
    pdfSider = d.pageCount
    if fra < 1 || fra > d.pageCount { exit(4) }
    var ut: [Side] = []
    let start = Date()
    for i in (fra - 1)..<d.pageCount {
        if !ut.isEmpty && -start.timeIntervalSinceNow > sekunder { break }
        autoreleasepool {
            guard let s = d.page(at: i) else { ut.append(Side(t: "", ocr: true, maal: ["feil": 1])); return }
            let lag = s.string ?? "", n = tegnI(lag)
            if n >= 150 { ut.append(Side(t: lag, ocr: false, maal: nil)); return }
            guard let bilde = tegnSide(s) else { ut.append(Side(t: lag, ocr: n == 0, maal: n == 0 ? ["feil": 1] : nil)); return }
            let o = ocr(bilde, dokument: true)
            // Lite tekstlag kan være bare et stempel eller en bunntekst oppå en skannet side: den som ga klart mest, vinner
            ut.append(n >= 25 && tegnI(o.t) < n * 2 ? Side(t: lag, ocr: false, maal: nil) : o)
        }
    }
    if ut.isEmpty { exit(4) }
    return ut
}

func lesBilde(_ fil: URL) -> [Side] {
    guard let k = CGImageSourceCreateWithURL(fil as CFURL, nil), CGImageSourceGetCount(k) > 0 else { exit(4) }
    let type = CGImageSourceGetType(k) as String? ?? ""
    let antall = type == "public.tiff" ? min(CGImageSourceGetCount(k), 500) : 1
    var ut: [Side] = []
    for i in 0..<antall {
        autoreleasepool {
            let valg: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: 4000]
            guard let b = CGImageSourceCreateThumbnailAtIndex(k, i, valg as CFDictionary) else { ut.append(Side(t: "", ocr: true, maal: ["feil": 1])); return }
            ut.append(ocr(b, dokument: false))
        }
    }
    if ut.allSatisfy({ $0.maal?["feil"] == 1 }) { exit(4) }
    return ut
}

@discardableResult func kjor(_ prog: String, _ arg: [String]) -> Data? {
    let p = Process(), r = Pipe()
    p.executableURL = URL(fileURLWithPath: prog); p.arguments = arg; p.standardOutput = r; p.standardError = FileHandle.nullDevice; p.standardInput = FileHandle.nullDevice
    guard (try? p.run()) != nil else { return nil }
    let d = r.fileHandleForReading.readDataToEndOfFile(); p.waitUntilExit()
    return p.terminationStatus == 0 ? d : nil
}

func lesTekstfil(_ fil: URL, _ type: String) -> [Side] {
    guard let d = kjor("/usr/bin/textutil", ["-convert", "txt", "-encoding", "UTF-8", "-format", type, "-stdout", fil.path]), let t = String(data: d, encoding: .utf8) else { exit(4) }
    return [Side(t: t, ocr: false, maal: nil)]
}

/// Henter tekst ut av XML-en i nyere kontorfiler: `tekst` er elementene med tekst, `linje` gir linjeskift når de slutter.
final class XML: NSObject, XMLParserDelegate {
    let tekst: Set<String>, linje: Set<String>; var ut = "", inne = 0
    init(_ d: Data, tekst: Set<String>, linje: Set<String>) { self.tekst = tekst; self.linje = linje; super.init(); let p = XMLParser(data: d); p.delegate = self; p.parse() }
    func parser(_ p: XMLParser, didStartElement e: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String]) { if tekst.contains(e) { inne += 1 } }
    func parser(_ p: XMLParser, didEndElement e: String, namespaceURI: String?, qualifiedName: String?) { if tekst.contains(e) { inne -= 1 }; if linje.contains(e) { ut += "\n" } }
    func parser(_ p: XMLParser, foundCharacters s: String) { if inne > 0 { ut += s } }
}
final class Ark: NSObject, XMLParserDelegate {
    let felles: [String]; var rader: [String] = [], rad: [String] = [], type = "", verdi = "", inne = false
    init(_ d: Data, _ felles: [String]) { self.felles = felles; super.init(); let p = XMLParser(data: d); p.delegate = self; p.parse() }
    func parser(_ p: XMLParser, didStartElement e: String, namespaceURI: String?, qualifiedName: String?, attributes a: [String: String]) {
        if e == "row" { rad = [] } else if e == "c" { type = a["t"] ?? ""; verdi = "" } else if e == "v" || e == "t" { inne = true }
    }
    func parser(_ p: XMLParser, foundCharacters s: String) { if inne { verdi += s } }
    func parser(_ p: XMLParser, didEndElement e: String, namespaceURI: String?, qualifiedName: String?) {
        if e == "v" || e == "t" { inne = false }
        else if e == "c" { let v = type == "s" ? (Int(verdi).flatMap { $0 < felles.count ? felles[$0] : nil } ?? "") : verdi; if !v.isEmpty { rad.append(v) } }
        else if e == "row", !rad.isEmpty { rader.append(rad.joined(separator: ",")) }
    }
}

func pakkUt(_ fil: URL, _ hva: [String]) -> URL {
    let m = fil.deletingLastPathComponent().appendingPathComponent("pakket-ut")
    try? FileManager.default.removeItem(at: m)
    kjor("/usr/bin/unzip", ["-o", "-qq", fil.path] + hva + ["-d", m.path])
    return m
}
func nummerert(_ mappe: URL, _ start: String) -> [URL] {
    let alle = (try? FileManager.default.contentsOfDirectory(at: mappe, includingPropertiesForKeys: nil)) ?? []
    func nr(_ u: URL) -> Int { Int(u.deletingPathExtension().lastPathComponent.dropFirst(start.count)) ?? 0 }
    return alle.filter { $0.lastPathComponent.hasPrefix(start) && $0.pathExtension == "xml" }.sorted { nr($0) < nr($1) }
}
func lesPptx(_ fil: URL) -> [Side] {
    let ut = nummerert(pakkUt(fil, ["ppt/slides/*.xml"]).appendingPathComponent("ppt/slides"), "slide").map { u in
        Side(t: (try? Data(contentsOf: u)).map { XML($0, tekst: ["a:t"], linje: ["a:p", "a:br"]).ut } ?? "", ocr: false, maal: nil) }
    if ut.isEmpty { exit(4) }
    return ut
}
func lesXlsx(_ fil: URL) -> [Side] {
    let m = pakkUt(fil, ["xl/sharedStrings.xml", "xl/worksheets/*.xml"])
    let felles = (try? Data(contentsOf: m.appendingPathComponent("xl/sharedStrings.xml"))).map { d in
        XML(d, tekst: ["t"], linje: []).ut.isEmpty ? [] : Strenger(d).alle } ?? []
    let ark = nummerert(m.appendingPathComponent("xl/worksheets"), "sheet")
    if ark.isEmpty { exit(4) }
    return [Side(t: ark.compactMap { u in (try? Data(contentsOf: u)).map { Ark($0, felles).rader.joined(separator: "\n") } }.joined(separator: "\n\n"), ocr: false, maal: nil)]
}
final class Strenger: NSObject, XMLParserDelegate {
    var alle: [String] = [], naa = "", inne = false
    init(_ d: Data) { super.init(); let p = XMLParser(data: d); p.delegate = self; p.parse() }
    func parser(_ p: XMLParser, didStartElement e: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String]) { if e == "si" { naa = "" } else if e == "t" { inne = true } }
    func parser(_ p: XMLParser, foundCharacters s: String) { if inne { naa += s } }
    func parser(_ p: XMLParser, didEndElement e: String, namespaceURI: String?, qualifiedName: String?) { if e == "t" { inne = false } else if e == "si" { alle.append(naa) } }
}

func les(_ fil: URL, _ type: String, fra: Int = 1, sekunder: Double = .infinity) -> [Side] {
    // Mange gamle filer har feil endelse: innholdet avgjør
    let hode = (try? FileHandle(forReadingFrom: fil))?.readData(ofLength: 8) ?? Data()
    if hode.isEmpty { exit(4) }
    if hode.starts(with: Array("%PDF".utf8)) { return lesPDF(fil, fra: fra, sekunder: sekunder) }
    switch type {
    case "pdf": return lesPDF(fil, fra: fra, sekunder: sekunder)
    case "bilde": return lesBilde(fil)
    case "pptx": return lesPptx(fil)
    case "xlsx": return lesXlsx(fil)
    case "doc", "docx", "rtf": return lesTekstfil(fil, hode.starts(with: Array("{\\rtf".utf8)) ? "rtf" : hode.starts(with: Array("PK".utf8)) ? "docx" : type)
    default: exit(4)
    }
}

func skriv(_ sider: [Side], _ medSidetall: Bool, _ ut: URL) throws {
    let o: [String: Any] = ["medSidetall": medSidetall, "totalt": max(pdfSider, sider.count), "sider": sider.map { s -> [String: Any] in
        var d: [String: Any] = ["t": s.t, "ocr": s.ocr]; if let m = s.maal { d["maal"] = m.mapValues { ($0 * 1000).rounded() / 1000 } }; return d }]
    try JSONSerialization.data(withJSONObject: o).write(to: ut)
}

// ---------- Selvtest (oppdiktet tekst) ----------
func selvtest(_ mappe: URL) -> Int32 {
    let tekst = "Protokoll fra årsmøtet\n\nLokomotivførerne på Østlandet møttes på Hønefoss.\nSak 7: Økonomi og lønn. Vedtaket var enstemmig.\nStyret følger opp forslaget før påske."
    func side(_ b: Int, _ h: Int, _ grader: Double, _ t: String) -> CGImage {
        let c = CGContext(data: nil, width: b, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.setFillColor(.white); c.fill(CGRect(x: 0, y: 0, width: b, height: h))
        let liggende = abs(grader) == 90, tb = Double(liggende ? h : b), th = Double(liggende ? b : h)
        c.translateBy(x: Double(b) / 2, y: Double(h) / 2); c.rotate(by: grader * .pi / 180); c.translateBy(x: -tb / 2, y: -th / 2)
        NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
        NSAttributedString(string: t, attributes: [.font: NSFont(name: "Times New Roman", size: 50) ?? NSFont.systemFont(ofSize: 50), .foregroundColor: NSColor.black]).draw(in: NSRect(x: 200, y: 200, width: tb - 400, height: th - 400))
        NSGraphicsContext.restoreGraphicsState()
        return c.makeImage()!
    }
    var feil = 0
    func sjekk(_ navn: String, _ ok: Bool, _ mer: String = "") { print((ok ? "ok    " : "FEIL  ") + navn + (mer.isEmpty ? "" : "  " + mer)); if !ok { feil += 1 } }
    print("Språk: \(sprak.joined(separator: ", "))")
    for g in [0.0, 90, -90, 180] {
        let start = Date(), s = ocr(side(2480, 3508, g, tekst), dokument: true)
        sjekk("Skannet side, snudd \(Int(g)) grader", s.t.contains("Lokomotivførerne på Østlandet") && s.t.contains("årsmøtet") && s.t.contains("påske"),
              "sikkerhet \(String(format: "%.2f", s.maal?["konf"] ?? 0)), \(String(format: "%.1f", -start.timeIntervalSinceNow)) s")
    }
    let blank = ocr(side(2480, 3508, 0, ""), dokument: true)
    sjekk("Blank side gir ingen tekst", blank.t.isEmpty && (blank.maal?["felt"] ?? 9) == 0)
    // PDF: side 1 er et bilde, side 2 har tekstlag, side 3 er et bilde på en side som er merket som snudd
    let pdf = mappe.appendingPathComponent("prove.pdf"), d = PDFDocument()
    d.insert(PDFPage(image: NSImage(cgImage: side(1240, 1754, 0, tekst), size: NSSize(width: 595, height: 842)))!, at: 0)
    let data = NSMutableData(), forbruker = CGDataConsumer(data: data)!; var boks = CGRect(x: 0, y: 0, width: 595, height: 842)
    let c = CGContext(consumer: forbruker, mediaBox: &boks, nil)!; c.beginPDFPage(nil)
    NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
    NSAttributedString(string: tekst + "\n" + tekst, attributes: [.font: NSFont.systemFont(ofSize: 11)]).draw(in: NSRect(x: 50, y: 50, width: 495, height: 742))
    c.endPDFPage(); c.closePDF()
    d.insert(PDFDocument(data: data as Data)!.page(at: 0)!, at: 1)
    let snudd = PDFPage(image: NSImage(cgImage: side(1754, 1240, 90, tekst), size: NSSize(width: 842, height: 595)))!; snudd.rotation = 90; d.insert(snudd, at: 2)
    d.write(to: pdf)
    let s = lesPDF(pdf)
    sjekk("PDF: tre sider", s.count == 3)
    if s.count == 3 {
        sjekk("PDF: skannet side leses med OCR", s[0].ocr && s[0].t.contains("Lokomotivførerne"))
        sjekk("PDF: tekstlaget brukes når det finnes", !s[1].ocr && s[1].t.contains("årsmøtet"))
        sjekk("PDF: snudd side", s[2].ocr && s[2].t.contains("Lokomotivførerne"))
    }
    let del = lesPDF(pdf, fra: 2, sekunder: 0)
    sjekk("PDF: fortsetter fra side 2 og gir seg når tiden er ute", del.count == 1 && !del[0].ocr && pdfSider == 3)
    let heic = mappe.appendingPathComponent("prove.heic")
    if let m = CGImageDestinationCreateWithURL(heic as CFURL, "public.heic" as CFString, 1, nil) {
        CGImageDestinationAddImage(m, side(2000, 1500, 0, tekst), [kCGImagePropertyOrientation: 1] as CFDictionary); CGImageDestinationFinalize(m)
        sjekk("HEIC-bilde", les(heic, "bilde").first?.t.contains("Hønefoss") == true)
    }
    let rtf = mappe.appendingPathComponent("prove.doc")
    try? Data("{\\rtf1\\ansi Godkjent av \\'e5rsm\\'f8tet}".utf8).write(to: rtf)
    sjekk("RTF med endelsen .doc", les(rtf, "doc").first?.t.contains("årsmøtet") == true)
    return feil == 0 ? 0 : 1
}

let arg = CommandLine.arguments
if arg.count == 3, arg[1] == "selvtest" { exit(selvtest(URL(fileURLWithPath: arg[2]))) }
guard arg.count == 4 || arg.count == 6 else { print("bruk: les <fil> <type> <ut.json> [fra] [sekunder]"); exit(2) }
let fraSide = arg.count == 6 ? Int(arg[4]) ?? 0 : 1, sekunder = arg.count == 6 ? Double(arg[5]) ?? 0 : Double.infinity
do { try skriv(les(URL(fileURLWithPath: arg[1]), arg[2], fra: fraSide, sekunder: sekunder), ["pdf", "pptx"].contains(arg[2]), URL(fileURLWithPath: arg[3])) } catch { exit(4) }
// balanse-ok: «{\rtf» i tekststrenger er åpnet uten makker med vilje (23.12.2026)
