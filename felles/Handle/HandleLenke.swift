import Foundation
import SwiftUI

// MARK: - Varer som er (eller inneholder) en lenke (Tor 30.12.2026)
//
// «Lag smart støtte for lenker i Handle-appene så den istedenfor bare viser kort hva dette er og at linken funker».
// Varen i databasen endres aldri – bare visningen: et kort navn, domenet i lenkefargen og et trykk som åpner adressen.
// Samme regler for Android i felles/HandleAndroid/.../HandleLenke.kt.

/// Det en varetekst består av: lenkene i den og det som står utenom. Ren tekstbehandling uten nett.
struct HandleLenke: Equatable {
    var adresser: [URL]
    /// Det han skrev ved siden av lenken («Pute https://…»). Tom når varen bare er en lenke.
    var egenTekst: String

    private static let tegnRundt = CharacterSet(charactersIn: ".,;:!?()[]<>«»\"'")

    init?(_ tekst: String) {
        var adresser: [URL] = [], resten: [String] = []
        for ord in tekst.split(whereSeparator: \.isWhitespace).map(String.init) {
            var k = ord.trimmingCharacters(in: Self.tegnRundt)
            // En parentes som hører til adressen («…/Mars_(planet)»), beholdes
            // balanse-ok: parentesene her står i tekststrenger
            if k.contains("("), !k.hasSuffix(")"), ord.contains(k + ")") { k += ")" }
            let liten = k.lowercased()
            if liten.hasPrefix("http://") || liten.hasPrefix("https://") || liten.hasPrefix("www."),
               let url = URL(string: liten.hasPrefix("www.") ? "https://" + k : k), url.host()?.contains(".") == true {
                adresser.append(url)
            } else {
                resten.append(ord)
            }
        }
        guard !adresser.isEmpty else { return nil }
        self.adresser = adresser
        egenTekst = resten.joined(separator: " ").trimmingCharacters(in: CharacterSet(charactersIn: " :-–|"))
    }

    static func domene(_ url: URL) -> String {
        let h = (url.host() ?? "").lowercased()
        return h.hasPrefix("www.") ? String(h.dropFirst(4)) : h
    }

    /// Ord i adressen som ikke sier noe om hva det er
    private static let tommeOrd: Set<String> = [
        "p", "product", "products", "produkt", "produkter", "item", "items", "vare", "varer", "shop", "butikk", "no", "nb",
        "nn", "en", "dp", "gp", "watch", "index", "search", "sok", "søk", "category", "kategori", "c", "s", "share", "view",
    ]

    /// Navnet utledet av adressen: den siste delen av stien som ser ut som ord. nil = ingen slik del.
    static func fraSti(_ url: URL) -> String? {
        var reserve: String?
        for del in url.path(percentEncoded: false).split(separator: "/").reversed() {
            var s = String(del)
            for endelse in [".html", ".htm", ".aspx", ".php"] where s.lowercased().hasSuffix(endelse) {
                s.removeLast(endelse.count)
            }
            let ord = s.split(whereSeparator: { "-_+ ".contains($0) }).map(String.init).filter { !erVarenummer($0) }
            let samlet = ord.joined(separator: " ")
            let bokstaver = samlet.filter(\.isLetter).count
            guard bokstaver >= 3, bokstaver >= samlet.filter(\.isNumber).count, !tommeOrd.contains(samlet.lowercased()) else { continue }
            let navn = samlet.prefix(1).uppercased() + samlet.dropFirst()
            if ord.count > 1 { return navn }
            if reserve == nil, samlet.allSatisfy(\.isLetter) { reserve = navn }
        }
        return reserve
    }

    private static func erVarenummer(_ ord: String) -> Bool {
        let tall = ord.filter(\.isNumber).count
        if tall >= 5, tall == ord.count { return true }
        return ord.count >= 8 && tall >= 3 && ord.contains(where: \.isLetter)
    }

    /// Sidetittelen uten butikkens navn. nil = ubrukelig (sperreside, bare butikknavnet eller for lang til å vises).
    static func ryddTittel(_ raa: String, url: URL) -> String? {
        var t = raa
        for (kode, tegn) in [("&quot;", "\""), ("&apos;", "'"), ("&lt;", "<"), ("&gt;", ">"), ("&nbsp;", " "), ("&ndash;", "–"),
                             ("&mdash;", "—"), ("&aring;", "å"), ("&oslash;", "ø"), ("&aelig;", "æ"), ("&Aring;", "Å"),
                             ("&Oslash;", "Ø"), ("&AElig;", "Æ"), ("&eacute;", "é")] {
            t = t.replacingOccurrences(of: kode, with: tegn)
        }
        // Tallkoder: &#39; og &#xF8;
        while let treff = t.range(of: "&#[xX]?[0-9a-fA-F]+;", options: .regularExpression) {
            var tall = t[treff].dropFirst(2).dropLast()
            let heks = tall.first == "x" || tall.first == "X"
            if heks { tall = tall.dropFirst() }
            let tegn = UInt32(tall, radix: heks ? 16 : 10).flatMap { Unicode.Scalar($0) }.map { String(Character($0)) } ?? " "
            t.replaceSubrange(treff, with: tegn)
        }
        t = t.replacingOccurrences(of: "&amp;", with: "&")
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let liten = t.lowercased()
        if ["just a moment", "access denied", "attention required", "captcha", "are you a robot", "forbidden",
            "page not found", "siden finnes ikke"].contains(where: liten.contains) { return nil }
        func bare(_ s: String) -> String { String(s.lowercased().filter { $0.isLetter || $0.isNumber }) }
        let deler = domene(url).split(separator: ".")
        let butikk = bare(String(deler.count > 1 ? deler[deler.count - 2] : deler.first ?? ""))
        let biter = t.replacingOccurrences(of: " [|–—·-] ", with: "\n", options: .regularExpression)
            .split(separator: "\n").map(String.init)
            .filter { let b = bare($0); return !b.isEmpty && !(butikk.count > 2 && (b.hasPrefix(butikk) || b == butikk + bare(String(deler.last ?? "")))) }
        guard let forste = biter.first else { return nil }
        let alt = biter.joined(separator: " – ")
        // Aldri avkuttet (Tor 11.12.2026): er den for lang, brukes første del, ellers navnet fra adressen
        let navn = alt.count <= 80 ? alt : forste
        return navn.count <= 80 ? navn : nil
    }

    /// Det korte navnet: det han skrev selv, ellers sidetittelen, ellers adressen, ellers domenet.
    @MainActor var navn: String {
        if !egenTekst.isEmpty { return egenTekst }
        let url = adresser[0]
        return HandleLenker.felles.titler[url.absoluteString] ?? Self.fraSti(url) ?? Self.domene(url)
    }

    /// Vareteksten slik den vises der det ikke er en lenke å trykke på. Varer uten lenke står som de er.
    @MainActor static func kortnavn(_ tekst: String) -> String { HandleLenke(tekst)?.navn ?? tekst }
}

/// Sidetitlene. Hentes av enheten selv: bare https, 8 sekunder, høyst 256 kB, uten informasjonskapsler, og huskes.
@MainActor
final class HandleLenker: ObservableObject {
    static let felles = HandleLenker()
    private static let nokkel = "handle.lenketitler"
    private nonisolated static let storst = 256 * 1024

    @Published private(set) var titler: [String: String]
    /// Det som ikke ga noen tittel, prøves ikke igjen før appen startes på nytt
    private var provd = Set<String>()

    private init() {
        titler = UserDefaults.standard.dictionary(forKey: Self.nokkel) as? [String: String] ?? [:]
    }

    func hent(_ url: URL) async {
        let id = url.absoluteString
        guard titler[id] == nil, !provd.contains(id), url.user() == nil, let host = url.host(),
              !host.hasSuffix(".local"), host.contains(where: \.isLetter),   // ikke adresser i hjemmenettet
              var deler = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return }
        deler.scheme = "https"
        guard let sikker = deler.url else { return }
        provd.insert(id)
        do {
            guard let raa = try await Self.last(sikker), let tittel = HandleLenke.ryddTittel(raa, url: url) else { return }
            if titler.count >= 200, let en = titler.keys.first { titler[en] = nil }
            titler[id] = tittel
            UserDefaults.standard.set(titler, forKey: Self.nokkel)
        } catch {
            // Uten nett eller avbrutt: navnet fra adressen står, og neste visning prøver igjen
            provd.remove(id)
        }
    }

    private nonisolated static func last(_ url: URL) async throws -> String? {
        let oppsett = URLSessionConfiguration.ephemeral
        oppsett.timeoutIntervalForRequest = 8
        oppsett.timeoutIntervalForResource = 8
        oppsett.httpShouldSetCookies = false
        let okt = URLSession(configuration: oppsett)
        defer { okt.invalidateAndCancel() }
        var req = URLRequest(url: url)
        req.setValue("text/html", forHTTPHeaderField: "Accept")
        let (bytes, svar) = try await okt.bytes(for: req)
        guard let http = svar as? HTTPURLResponse, http.statusCode == 200, http.mimeType == "text/html" else { return nil }
        var data = Data()
        for try await b in bytes {
            data.append(b)
            if data.count >= storst { break }
            // Tittelen står i hodet: slutt å laste når det er ferdig
            if b == UInt8(ascii: ">"), data.suffix(7).elementsEqual("</head>".utf8) { break }
        }
        let latin = http.textEncodingName?.lowercased().contains("8859") == true
        let side = latin ? String(data: data, encoding: .isoLatin1) ?? "" : String(decoding: data, as: UTF8.self)
        return tittel(i: side)
    }

    /// og:title, ellers <title>
    private nonisolated static func tittel(i side: String) -> String? {
        func forste(_ monster: String) -> String? {
            guard let r = try? NSRegularExpression(pattern: monster, options: [.caseInsensitive, .dotMatchesLineSeparators]),
                  let m = r.firstMatch(in: side, range: NSRange(side.startIndex..., in: side)),
                  let del = Range(m.range(at: m.numberOfRanges - 1), in: side) else { return nil }
            return String(side[del])
        }
        return forste("<meta[^>]*property=[\"']og:title[\"'][^>]*content=([\"'])(.*?)\\1")
            ?? forste("<meta[^>]*content=([\"'])([^<>]*?)\\1[^>]*property=[\"']og:title[\"']")
            ?? forste("<title[^>]*>(.*?)</title>")
    }
}

// MARK: - Visningen

/// Varens navn i en rad. Uten lenke: bare teksten, som før. Med lenke: navnet og domenet i lenkefargen, og hele feltet
/// åpner adressen (avkryssing og Slett er egne knapper ved siden av).
struct HandleVareNavn: View {
    let tekst: String
    @ObservedObject private var lenker = HandleLenker.felles
    @Environment(\.openURL) private var aapne

    private static var lenkefarge: Color {
        #if os(macOS)
        Color(nsColor: .linkColor)
        #else
        Color(uiColor: .link)
        #endif
    }

    var body: some View {
        if let lenke = HandleLenke(tekst) {
            let navn = lenke.navn
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(lenke.adresser.enumerated()), id: \.offset) { nr, url in
                    let domene = HandleLenke.domene(url)
                    Button { aapne(url) } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            if nr == 0, navn != domene { Text(navn).foregroundStyle(Self.lenkefarge) }
                            HStack(spacing: 4) {
                                Image(systemName: "arrow.up.right.square")
                                Text(domene)
                            }
                            .font(.handleTillegg)
                            .foregroundStyle(Self.lenkefarge)
                        }
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Åpne \(nr == 0 ? navn : domene) på \(domene)")
                }
            }
            .task(id: tekst) {
                if lenke.egenTekst.isEmpty { await lenker.hent(lenke.adresser[0]) }
            }
        } else {
            Text(tekst)
        }
    }
}
