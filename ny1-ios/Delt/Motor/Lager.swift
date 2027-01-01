import Foundation
import SwiftUI
import CoreText
import UniformTypeIdentifiers

/// En samtale på enheten, med det som trengs for å holde den lik den på PC-en
struct Lagret: Equatable, Sendable {
    var samtale: Samtale
    /// Tiden samtalen hadde på PC-en sist de var like. nil = har aldri vært der
    var grunnlag: String?
    /// Endret her siden sist
    var skitten: Bool
}

/// Det appen husker mellom hver gang (ikke innhold)
struct Skjermvalg: Codable, Equatable, Sendable {
    struct Rull: Codable, Equatable, Sendable { var melding: Int; var bunn: Bool }
    struct Ventende: Codable, Equatable, Sendable { var samtale: String; var modell: String?; var tid: Date }
    /// Samtalen som er åpen. nil = startsiden
    var samtale: String?
    /// Utkastet på startsiden hører til denne samtalen, som ikke finnes ennå
    var ny: String = UUID().uuidString.lowercased()
    var skrivTil: String?
    /// Modellen han selv valgte sist. Automatisk bytter ikke bort fra den så lenge den er lastet.
    var valgtSelv: String?
    var kontekst: [String: Int] = [:]
    var rull: [String: Rull] = [:]
    var ventende: Ventende?
    /// Samtaler som er slettet her, men ikke ennå på PC-en
    var slettet: [String] = []
    /// Dag (2026-12-26) og antall svar den dagen
    var svarDag = ""
    var svarAntall = 0
    var startside = 0
    /// Samtaler han har festet øverst i oversikten
    var festet: [String] = []
    /// PC-en velger modell og maskin selv. Standard fra 30.12.2026 (Tor); av = manuell.
    var automatisk = true
    /// Samtaler som har fått svar mens de lå lukket
    var ulest: [String] = []
    /// Hvor mange milepæler han har fått varsel om, per kodejobb
    var jobbSett: [String: Int] = [:]
    /// Varsler når noe blir ferdig. Av til han slår det på.
    var varsler = false
    /// Det han har slått av eller på. Mangler typen, gjelder Varseltype.fraStart.
    var varselValg: [String: Bool] = [:]
    var varselInk = true
    var varselInkValg: [String: Bool] = [:]
    /// Kodejobber som arbeidet sist vi så, til varselet om at de er ferdige
    var jobbGaar: [String] = []
    var modus: Modus = .automatisk

    enum Modus: String, Codable, Equatable, Sendable {
        case automatisk, lys, mork
        var colorScheme: ColorScheme? {
            switch self {
            case .automatisk: nil
            case .lys: .light
            case .mork: .dark
            }
        }
    }

    init() {}
    enum N: String, CodingKey { case samtale, ny, skrivTil, valgtSelv, kontekst, rull, ventende, slettet, svarDag, svarAntall, startside, festet, automatisk = "velgSelv", ulest, modus, jobbSett, varsler, jobbGaar, varselValg, varselInk, varselInkValg }
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: N.self)
        samtale = c.valgfri(.samtale); ny = c.verdi(.ny, ny); skrivTil = c.valgfri(.skrivTil); valgtSelv = c.valgfri(.valgtSelv); kontekst = c.verdi(.kontekst, [:]); rull = c.verdi(.rull, [:])
        ventende = c.valgfri(.ventende); slettet = c.verdi(.slettet, []); svarDag = c.verdi(.svarDag, ""); svarAntall = c.verdi(.svarAntall, 0); startside = c.verdi(.startside, 0); festet = c.verdi(.festet, []); automatisk = c.verdi(.automatisk, true); ulest = c.verdi(.ulest, []); modus = c.verdi(.modus, .automatisk); jobbSett = c.verdi(.jobbSett, [:]); varsler = c.verdi(.varsler, false); jobbGaar = c.verdi(.jobbGaar, []); varselValg = c.verdi(.varselValg, [:]); varselInk = c.verdi(.varselInk, true); varselInkValg = c.verdi(.varselInkValg, [:])
    }
    func encode(to e: Encoder) throws {
        var c = e.container(keyedBy: N.self)
        try c.encodeIfPresent(samtale, forKey: .samtale); try c.encode(ny, forKey: .ny); try c.encodeIfPresent(skrivTil, forKey: .skrivTil); try c.encodeIfPresent(valgtSelv, forKey: .valgtSelv)
        try c.encode(kontekst, forKey: .kontekst); try c.encode(rull, forKey: .rull); try c.encodeIfPresent(ventende, forKey: .ventende)
        try c.encode(slettet, forKey: .slettet); try c.encode(svarDag, forKey: .svarDag); try c.encode(svarAntall, forKey: .svarAntall); try c.encode(startside, forKey: .startside); try c.encode(festet, forKey: .festet); try c.encode(automatisk, forKey: .automatisk); try c.encode(ulest, forKey: .ulest); try c.encode(modus, forKey: .modus); try c.encode(jobbSett, forKey: .jobbSett); try c.encode(varsler, forKey: .varsler); try c.encode(jobbGaar, forKey: .jobbGaar); try c.encode(varselValg, forKey: .varselValg); try c.encode(varselInk, forKey: .varselInk); try c.encode(varselInkValg, forKey: .varselInkValg)
    }
}

/// PDF med systemets tekstsetting: hele ord, sideskift og alle tegn
enum TekstPDF {
    static func data(for tekst: String) -> Data {
        let ut = NSMutableData()
        var side = CGRect(x: 0, y: 0, width: 595, height: 842)
        guard let mottaker = CGDataConsumer(data: ut), let c = CGContext(consumer: mottaker, mediaBox: &side, nil) else { return Data() }
        let font = CTFontCreateUIFontForLanguage(.system, 11, nil) ?? CTFontCreateWithName("Helvetica" as CFString, 11, nil)
        let a = NSAttributedString(string: tekst, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font])
        let setter = CTFramesetterCreateWithAttributedString(a)
        var fra = 0
        repeat {
            c.beginPDFPage(nil)
            let ramme = CTFramesetterCreateFrame(setter, CFRange(location: fra, length: 0), CGPath(rect: side.insetBy(dx: 48, dy: 48), transform: nil), nil)
            CTFrameDraw(ramme, c)
            let synlig = CTFrameGetVisibleStringRange(ramme).length
            c.endPDFPage()
            if synlig == 0 { break }
            fra += synlig
        } while fra < a.length
        c.closePDF()
        return ut as Data
    }
}

/// Samtalen som PDF i delingsarket. Lages først når han velger den.
struct SamtalePDF: Transferable {
    var tittel: String
    var tekst: String
    /// Filen heter det samtalen heter
    var filnavn: String {
        let n = String(tittel.map { $0.isLetter || $0.isNumber || " -_.".contains($0) ? $0 : " " })
            .split(separator: " ").joined(separator: " ")
        return (n.isEmpty ? "Samtale" : String(n.prefix(60))) + ".pdf"
    }
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .pdf) { TekstPDF.data(for: $0.tekst) }.suggestedFileName { $0.filnavn }
    }
}

/// Filene på enheten. Skriving skjer i rekkefølge på en egen kø, så skjermen aldri venter på den. Ligger ikke i
/// sikkerhetskopien: samtalene finnes på PC-en.
final class Lager: @unchecked Sendable {
    let mappe: URL
    private let ko = DispatchQueue(label: "no.sparhell.ny1.lager", qos: .utility)

    init(mappe: URL? = nil) {
        var m = mappe ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("lokal-ki", isDirectory: true)
        for u in ["samtaler", "utkast", "lyd", "bilder"] { try? FileManager.default.createDirectory(at: m.appendingPathComponent(u), withIntermediateDirectories: true) }
        var v = URLResourceValues()
        v.isExcludedFromBackup = true
        try? m.setResourceValues(v)
        self.mappe = m
    }

    private func fil(_ m: String, _ id: String) -> URL { mappe.appendingPathComponent(m).appendingPathComponent(id + ".json") }
    private func skriv(_ u: URL, _ j: @escaping @Sendable () -> Data?) {
        ko.async { if let d = j() { try? d.write(to: u, options: .atomic) } }
    }
    private func les(_ u: URL) -> JSONVerdi? { (try? Data(contentsOf: u)).flatMap { try? JSONDecoder().decode(JSONVerdi.self, from: $0) } }
    /// Venter til alt er skrevet (appen legges bort)
    func ferdig() { ko.sync {} }

    func lagre(_ l: Lagret) {
        guard Samtale.gyldig(l.samtale.id) else { return }
        skriv(fil("samtaler", l.samtale.id)) {
            try? JSONEncoder().encode(JSONVerdi.objekt(["samtale": l.samtale.json, "grunnlag": .av(l.grunnlag), "skitten": .bool(l.skitten)]))
        }
    }
    func hent(_ id: String) -> Lagret? { ko.sync { lagret(id) } }
    private func lagret(_ id: String) -> Lagret? {
        guard Samtale.gyldig(id), let o = les(fil("samtaler", id))?.somObjekt, let j = o["samtale"], let s = Samtale(j, id: id) else { return nil }
        return Lagret(samtale: s, grunnlag: o["grunnlag"]?.somTekst, skitten: o["skitten"]?.somBool ?? true)
    }
    func slett(_ id: String) { ko.async { [self] in
        // Bildene i samtalen går med den. Angrer han, hentes de fra PC-en igjen.
        for m in lagret(id)?.samtale.meldinger ?? [] { for v in m.varianter { if let b = v.bilde { try? FileManager.default.removeItem(at: bildefil(b)) } } }
        for m in ["samtaler", "utkast"] { try? FileManager.default.removeItem(at: fil(m, id)) } } }
    func alle() async -> [Lagret] {
        await withCheckedContinuation { k in
            ko.async { [self] in
                let navn = (try? FileManager.default.contentsOfDirectory(atPath: mappe.appendingPathComponent("samtaler").path)) ?? []
                k.resume(returning: navn.filter { $0.hasSuffix(".json") }.compactMap { lagret(String($0.dropLast(5))) })
            }
        }
    }

    func lagreUtkast(_ u: Utkast, _ id: String) {
        guard Samtale.gyldig(id) else { return }
        let f = fil("utkast", id)
        if u.tomt { ko.async { try? FileManager.default.removeItem(at: f) } } else { skriv(f) { try? JSONEncoder().encode(u.json) } }
    }
    func utkast(_ id: String) -> Utkast { ko.sync { Samtale.gyldig(id) ? les(fil("utkast", id)).map { Innliming.trygt(Utkast($0)) } ?? Utkast() : Utkast() } }

    func lagre<T: Encodable & Sendable>(_ v: T, som navn: String) { skriv(mappe.appendingPathComponent(navn + ".json")) { try? JSONEncoder().encode(v) } }
    func les<T: Decodable>(_ navn: String, _ type: T.Type = T.self) -> T? {
        ko.sync { (try? Data(contentsOf: mappe.appendingPathComponent(navn + ".json"))).flatMap { try? JSONDecoder().decode(T.self, from: $0) } }
    }
    /// Hurtiglageret for bildene PC-en har laget, så de vises etter omstart og uten PC-en
    func bildefil(_ id: String) -> URL { mappe.appendingPathComponent("bilder").appendingPathComponent(id + ".png") }
    var lydmappe: URL { mappe.appendingPathComponent("lyd", isDirectory: true) }
}
