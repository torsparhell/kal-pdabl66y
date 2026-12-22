// FELLES KALENDER (felles/Kalender) – se felles/README.md.
// Google lagrer ofte notatet som HTML (<br>, <a href>). Det vises som vanlig tekst i hendelseskortet,
// og lenkene plukkes ut én gang hver (Tor 15.12.2026: «Fiks br-koden», «2x lenke til nettsiden – unødvendig»).
import Foundation

enum Notattekst {
    // Hendelseskortet tegnes ofte på nytt, og før ble notatet tolket hver gang (opptil seks regex-erstatninger,
    // nytt mønster og ny lenkefinner). Nå regnes hvert notat ut én gang (ytelse 22.12.2026).
    private final class Boks<T>: NSObject { let verdi: T; init(_ v: T) { verdi = v } }
    nonisolated(unsafe) private static let lesbarLager: NSCache<NSString, Boks<String>> = { let c = NSCache<NSString, Boks<String>>(); c.countLimit = 60; return c }()
    nonisolated(unsafe) private static let lenkeLager: NSCache<NSString, Boks<[URL]>> = { let c = NSCache<NSString, Boks<[URL]>>(); c.countLimit = 60; return c }()
    private static let hrefMønster = try? NSRegularExpression(pattern: #"(?i)href\s*=\s*["']([^"']+)["']"#)
    /// Delt lenkefinner (også Mac-kortet bruker den)
    static let lenkefinner = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)

    /// Notatet som lesbar tekst: linjeskift for <br>/<p>, uten tagger, med vanlige tegn i stedet for &amp; osv.
    static func lesbar(_ notat: String) -> String {
        if let b = lesbarLager.object(forKey: notat as NSString) { return b.verdi }
        let ut = regnLesbar(notat)
        lesbarLager.setObject(Boks(ut), forKey: notat as NSString)
        return ut
    }

    private static func regnLesbar(_ notat: String) -> String {
        guard notat.range(of: #"<[a-zA-Z/][^>]*>"#, options: .regularExpression) != nil || notat.contains("&") else { return notat }
        var t = notat.replacingOccurrences(of: #"(?is)<(style|script)[^>]*>.*?</\1>"#, with: "", options: .regularExpression)
        t = t.replacingOccurrences(of: #"(?i)<br\s*/?>|</p>|</div>|</li>|</tr>"#, with: "\n", options: .regularExpression)
        t = t.replacingOccurrences(of: #"<[^>]+>"#, with: "", options: .regularExpression)
        for (a, b) in [("&nbsp;", " "), ("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&#39;", "'"),
                       ("&aring;", "å"), ("&Aring;", "Å"), ("&oslash;", "ø"), ("&Oslash;", "Ø"),
                       ("&aelig;", "æ"), ("&AElig;", "Æ"), ("&amp;", "&")] {
            t = t.replacingOccurrences(of: a, with: b)
        }
        t = t.replacingOccurrences(of: #"[ \t]+\n"#, with: "\n", options: .regularExpression)
        t = t.replacingOccurrences(of: #"\n{3,}"#, with: "\n\n", options: .regularExpression)
        return t.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Lenke fra en hendelse andre kan ha laget (vedlegg, videomøte): bare https. En invitasjon skal ikke kunne starte
    /// andre apper med en app-lenke (gk-felles-1-22).
    static func trygg(_ tekst: String) -> URL? {
        guard let u = URL(string: tekst.trimmingCharacters(in: .whitespacesAndNewlines)),
              u.scheme?.lowercased() == "https", u.host()?.isEmpty == false else { return nil }
        return u
    }

    /// Nettadressene i notatet (bare http og https): lenkene bak tekst (href) og adressene i selve teksten.
    /// Samme side teller én gang, også når den står både som «www.x.no» og «http://www.x.no/».
    static func lenker(_ notat: String, maks: Int = 6) -> [URL] {
        let nøkkel = ("\(maks)|" + notat) as NSString
        if let b = lenkeLager.object(forKey: nøkkel) { return b.verdi }
        let ut = regnLenker(notat, maks: maks)
        lenkeLager.setObject(Boks(ut), forKey: nøkkel)
        return ut
    }

    private static func regnLenker(_ notat: String, maks: Int) -> [URL] {
        var kandidater: [URL] = []
        if let re = hrefMønster {
            let ns = notat as NSString
            for m in re.matches(in: notat, range: NSRange(location: 0, length: ns.length)) {
                // Google lagrer & som &amp; i href (feiljakt 2026-12-16)
                if let u = URL(string: ns.substring(with: m.range(at: 1)).replacingOccurrences(of: "&amp;", with: "&")) { kandidater.append(u) }
            }
        }
        let tekst = lesbar(notat)
        if let detektor = lenkefinner {
            let ns = tekst as NSString
            for m in detektor.matches(in: tekst, range: NSRange(location: 0, length: ns.length)) {
                if let u = m.url { kandidater.append(u) }
            }
        }
        var sett = Set<String>()
        var ut: [URL] = []
        for u in kandidater {
            guard let skjema = u.scheme?.lowercased(), skjema == "http" || skjema == "https",
                  sett.insert(nøkkel(u)).inserted else { continue }
            ut.append(u)
            if ut.count == maks { break }
        }
        return ut
    }

    /// Lik side uansett http/https, www. og skråstrek til slutt
    private static func nøkkel(_ u: URL) -> String {
        var vert = (u.host() ?? "").lowercased()
        if vert.hasPrefix("www.") { vert.removeFirst(4) }
        var sti = u.path(percentEncoded: false)
        while sti.hasSuffix("/") { sti.removeLast() }
        return vert + sti + (u.query().map { "?" + $0 } ?? "")
    }
}
