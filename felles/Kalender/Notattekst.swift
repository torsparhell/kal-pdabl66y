// FELLES KALENDER (felles/Kalender) – se felles/README.md.
// Google lagrer ofte notatet som HTML (<br>, <a href>). Det vises som vanlig tekst i hendelseskortet,
// og lenkene plukkes ut én gang hver (Tor 15.12.2026: «Fiks br-koden», «2x lenke til nettsiden – unødvendig»).
import Foundation

enum Notattekst {
    /// Notatet som lesbar tekst: linjeskift for <br>/<p>, uten tagger, med vanlige tegn i stedet for &amp; osv.
    static func lesbar(_ notat: String) -> String {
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

    /// Nettadressene i notatet (bare http og https): lenkene bak tekst (href) og adressene i selve teksten.
    /// Samme side teller én gang, også når den står både som «www.x.no» og «http://www.x.no/».
    static func lenker(_ notat: String, maks: Int = 6) -> [URL] {
        var kandidater: [URL] = []
        if let re = try? NSRegularExpression(pattern: #"(?i)href\s*=\s*["']([^"']+)["']"#) {
            let ns = notat as NSString
            for m in re.matches(in: notat, range: NSRange(location: 0, length: ns.length)) {
                // Google lagrer & som &amp; i href (feiljakt 2026-12-16)
                if let u = URL(string: ns.substring(with: m.range(at: 1)).replacingOccurrences(of: "&amp;", with: "&")) { kandidater.append(u) }
            }
        }
        let tekst = lesbar(notat)
        if let detektor = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) {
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
