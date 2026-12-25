// Innstillingene til Ro, delt mellom appen og Safari-utvidelsen (begge målene kompilerer denne fila).
// De ligger som JSON i nøkkelringen, i gruppa 58JTXHRBED.no.sparhell.ro, som begge har tilgang til.
// (Nøkkelringgruppe i stedet for app-gruppe: den krever ikke lokal signering i bygget, se DESIGN.md.)
// Nøklene er de samme som i Utvidelse/felles.js – endrer du én, endrer du begge.
import Foundation
import Security

struct Blokkering: Codable, Equatable, Identifiable, Hashable {
    var id: String { side }
    var side: String
    var modus: String = "alltid"          // alltid | tider («pusterom» i eldre data blir alltid + pusterom)
    /// Kan åpnes likevel: vent 10 s, så åpent i 10 min. Erstatter både modusen «Pusterom» og det globale
    /// «Kan åpne likevel: Etter 10 s» (Tor 20.12.2026: én funksjon, ett sted). nil = ikke satt ennå (eldre data).
    var pusterom: Bool?
    var dager: [Int] = [1, 2, 3, 4, 5]    // 1 = mandag … 7 = søndag
    var fra: Int = 480                    // minutter etter midnatt
    var til: Int = 960

    init(side: String) { self.side = side }

    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        side = try c.decode(String.self, forKey: .side)
        modus = try c.decodeIfPresent(String.self, forKey: .modus) ?? "alltid"
        dager = try c.decodeIfPresent([Int].self, forKey: .dager) ?? [1, 2, 3, 4, 5]
        fra = try c.decodeIfPresent(Int.self, forKey: .fra) ?? 480
        til = try c.decodeIfPresent(Int.self, forKey: .til) ?? 960
        pusterom = try c.decodeIfPresent(Bool.self, forKey: .pusterom)
        if modus == "pusterom" { modus = "alltid"; pusterom = true }
    }

    static func klokke(_ m: Int) -> String { String(format: "%02d:%02d", m / 60, m % 60) }

    /// Samme tekst som RO.beskriv i felles.js.
    var beskrivelse: String {
        grunn + (pusterom == true ? " · pusterom" : "")
    }

    private var grunn: String {
        switch modus {
        case "tider":
            if dager.isEmpty { return "Ingen dager valgt" }
            let d = dager.sorted()
            let navn = ["man", "tir", "ons", "tor", "fre", "lør", "søn"]
            let tekst = d == [1, 2, 3, 4, 5] ? "Hverdager" : d == [6, 7] ? "Helg" : d.count == 7 ? "Hver dag"
                : d.map { navn[$0 - 1] }.joined(separator: ", ")
            // Samme klokkeslett på Fra og Til er hele døgnet (som RO.aktiv)
            return tekst + " " + (fra == til ? "hele døgnet" : "\(Self.klokke(fra))–\(Self.klokke(til))")
        default: return "Alltid"
        }
    }
}

struct Justering: Codable, Equatable {
    var mork: String?          // mork | lys – låst for nettstedet
    var fjernet: [String] = [] // CSS-velgere Tor har fjernet med «Fjern noe på siden»
    var pauset: Bool = false
    var indre: String?         // safari | zoom | pc – låst for nettstedet på den indre skjermen (nil = følg appen)
    var navn: [String: String] = [:] // velger → lesbar beskrivelse («Bilde: Abonner nå»), fra 21.12.2026 (ro-5)

    init() {}
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        mork = try c.decodeIfPresent(String.self, forKey: .mork)
        fjernet = try c.decodeIfPresent([String].self, forKey: .fjernet) ?? []
        pauset = try c.decodeIfPresent(Bool.self, forKey: .pauset) ?? false
        indre = try c.decodeIfPresent(String.self, forKey: .indre)
        navn = try c.decodeIfPresent([String: String].self, forKey: .navn) ?? [:]
    }

    /// Det som vises for en fjernet ting under Nettsteder: beskrivelsen, eller (eldre rader uten navn) hva slags
    /// ting det var og navnet siden har gitt den, f.eks. «Sidefelt (newsletter-box)».
    func beskrivelse(_ velger: String) -> String {
        if let n = navn[velger], !n.isEmpty { return n }
        let siste = velger.components(separatedBy: " > ").last ?? velger
        let tag = String(siste.prefix { $0.isLetter || $0.isNumber }).lowercased()
        let typer = ["img": "Bilde", "picture": "Bilde", "video": "Video", "iframe": "Innebygd innhold", "aside": "Sidefelt",
                     "nav": "Meny", "header": "Toppfelt", "footer": "Bunnfelt", "form": "Skjema", "button": "Knapp",
                     "a": "Lenke", "section": "Del av siden", "article": "Artikkel", "dialog": "Boks", "ul": "Liste"]
        let type = typer[tag] ?? "Boks"
        let navnet = siste.drop { $0 != "#" && $0 != "." }.dropFirst()
            .prefix { $0 != "." && $0 != ":" && $0 != " " && $0 != "#" }.replacingOccurrences(of: "\\", with: "")
        return navnet.isEmpty ? type : "\(type) (\(navnet))"
    }
    var tom: Bool { mork == nil && fjernet.isEmpty && !pauset && indre == nil }
}

/// Navnene på visningene for den indre skjermen (samme som i menyen i Safari).
enum IndreVisning {
    static let valg: [(String, String)] = [("safari", "Som Safari"), ("zoom", "Zoom ut"), ("pc", "PC-visning")]
    static func navn(_ v: String) -> String { valg.first { $0.0 == v }?.1 ?? "PC-visning" }
}

struct RoInnstillinger: Codable, Equatable {
    var endret: Double = 0
    var morkPaa = true
    var kapsler = true
    var mas = true
    var innlogging = true
    var reklame = true
    var kortvideo = true
    var rulling = false
    var sponsor = true          // hopp over sponsorinnslag på YouTube (Tor 23.12.2026)
    var sponsorIntro = false    // … også intro, avslutning, egenreklame og «lik og abonner»
    var sponsorSlutt = false
    var sponsorEgen = false
    var sponsorMas = false
    var aapneLikevel = "10s"    // aldri | 10s – bare for å flytte eldre data til pusterom per nettsted
    var indre = "pc"            // safari | zoom | pc – visning på den indre skjermen (Tor 17.12.2026)
    var indreZoom = 75          // prosent når Ro zoomer ut
    var indreOverskrifter = true // mindre overskrifter på den indre skjermen
    var blokkert: [Blokkering] = []
    var sider: [String: Justering] = [:]

    init() {}
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        let s = RoInnstillinger()
        endret = try c.decodeIfPresent(Double.self, forKey: .endret) ?? s.endret
        morkPaa = try c.decodeIfPresent(Bool.self, forKey: .morkPaa) ?? s.morkPaa
        kapsler = try c.decodeIfPresent(Bool.self, forKey: .kapsler) ?? s.kapsler
        mas = try c.decodeIfPresent(Bool.self, forKey: .mas) ?? s.mas
        innlogging = try c.decodeIfPresent(Bool.self, forKey: .innlogging) ?? s.innlogging
        reklame = try c.decodeIfPresent(Bool.self, forKey: .reklame) ?? s.reklame
        kortvideo = try c.decodeIfPresent(Bool.self, forKey: .kortvideo) ?? s.kortvideo
        rulling = try c.decodeIfPresent(Bool.self, forKey: .rulling) ?? s.rulling
        sponsor = try c.decodeIfPresent(Bool.self, forKey: .sponsor) ?? s.sponsor
        sponsorIntro = try c.decodeIfPresent(Bool.self, forKey: .sponsorIntro) ?? s.sponsorIntro
        sponsorSlutt = try c.decodeIfPresent(Bool.self, forKey: .sponsorSlutt) ?? s.sponsorSlutt
        sponsorEgen = try c.decodeIfPresent(Bool.self, forKey: .sponsorEgen) ?? s.sponsorEgen
        sponsorMas = try c.decodeIfPresent(Bool.self, forKey: .sponsorMas) ?? s.sponsorMas
        aapneLikevel = try c.decodeIfPresent(String.self, forKey: .aapneLikevel) ?? s.aapneLikevel
        indre = try c.decodeIfPresent(String.self, forKey: .indre) ?? s.indre
        indreZoom = try c.decodeIfPresent(Int.self, forKey: .indreZoom) ?? s.indreZoom
        indreOverskrifter = try c.decodeIfPresent(Bool.self, forKey: .indreOverskrifter) ?? s.indreOverskrifter
        blokkert = try c.decodeIfPresent([Blokkering].self, forKey: .blokkert) ?? []
        sider = try c.decodeIfPresent([String: Justering].self, forKey: .sider) ?? [:]
        // Eldre data: det globale valget blir pusterom per nettsted, så ingenting endrer seg for Tor.
        for i in blokkert.indices where blokkert[i].pusterom == nil {
            blokkert[i].pusterom = aapneLikevel != "aldri"
        }
    }

    /// Angre i boblen: legger tilbake bare det endringen fra `forrige` til `etter` tok bort eller byttet ut.
    /// Alt annet, også det som er endret mens boblen sto der, blir stående.
    mutating func angre(fra forrige: RoInnstillinger, til etter: RoInnstillinger) {
        for (plass, b) in forrige.blokkert.enumerated() where !etter.blokkert.contains(b) {
            if let i = blokkert.firstIndex(where: { $0.side == b.side }) { blokkert[i] = b }
            else { blokkert.insert(b, at: min(plass, blokkert.count)) }
        }
        for (side, gammel) in forrige.sider where etter.sider[side] != gammel {
            let ny = etter.sider[side] ?? Justering()
            var naa = sider[side] ?? Justering()
            if gammel.mork != ny.mork { naa.mork = gammel.mork }
            if gammel.indre != ny.indre { naa.indre = gammel.indre }
            if gammel.pauset != ny.pauset { naa.pauset = gammel.pauset }
            for v in gammel.fjernet where !ny.fjernet.contains(v) && !naa.fjernet.contains(v) {
                naa.fjernet.append(v)
                naa.navn[v] = gammel.navn[v]
            }
            sider[side] = naa.tom ? nil : naa
        }
    }

    /// Appen og Safari kan ha endret hver sin ting siden sist de var like (`grunnlag`). Det `mine` har endret, legges
    /// oppå `deres`; resten er som i `deres`. Er samme ting endret begge steder, vinner `mine` (etter-ro-04).
    static func flett(grunnlag g: RoInnstillinger, mine m: RoInnstillinger, deres d: RoInnstillinger) -> RoInnstillinger {
        var ut = d
        func ta<V: Equatable>(_ felt: WritableKeyPath<RoInnstillinger, V>) {
            if m[keyPath: felt] != g[keyPath: felt] { ut[keyPath: felt] = m[keyPath: felt] }
        }
        for felt in [\RoInnstillinger.morkPaa, \.kapsler, \.mas, \.innlogging, \.reklame, \.kortvideo, \.rulling, \.sponsor,
                     \.sponsorIntro, \.sponsorSlutt, \.sponsorEgen, \.sponsorMas, \.indreOverskrifter] { ta(felt) }
        ta(\.aapneLikevel)
        ta(\.indre)
        ta(\.indreZoom)

        func regel(_ i: RoInnstillinger, _ side: String) -> Blokkering? { i.blokkert.first { $0.side == side } }
        for b in g.blokkert where regel(m, b.side) == nil { ut.blokkert.removeAll { $0.side == b.side } }
        for b in m.blokkert where regel(g, b.side) != b {
            if let i = ut.blokkert.firstIndex(where: { $0.side == b.side }) { ut.blokkert[i] = b } else { ut.blokkert.append(b) }
        }

        for side in Set(g.sider.keys).union(m.sider.keys) where g.sider[side] != m.sider[side] {
            let gammel = g.sider[side] ?? Justering(), ny = m.sider[side] ?? Justering()
            var j = d.sider[side] ?? Justering()
            if ny.mork != gammel.mork { j.mork = ny.mork }
            if ny.indre != gammel.indre { j.indre = ny.indre }
            if ny.pauset != gammel.pauset { j.pauset = ny.pauset }
            j.fjernet.removeAll { gammel.fjernet.contains($0) && !ny.fjernet.contains($0) }
            for v in ny.fjernet where !gammel.fjernet.contains(v) && !j.fjernet.contains(v) { j.fjernet.append(v) }
            j.navn = j.navn.merging(ny.navn) { _, n in n }.filter { j.fjernet.contains($0.key) }
            ut.sider[side] = j.tom ? nil : j
        }
        return ut
    }

    /// Adressen må ha et punktum med noe på begge sider («tiktok.com»), ellers passer den aldri noe nettsted.
    static func gyldigSide(_ side: String) -> Bool {
        let deler = side.split(separator: ".", omittingEmptySubsequences: false)
        return deler.count >= 2 && deler.allSatisfy { !$0.isEmpty } && !side.contains(" ")
    }

    /// «https://www.TikTok.com/foo» → «tiktok.com» (som RO.renSide).
    static func renSide(_ tekst: String) -> String {
        var t = tekst.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let r = t.range(of: "://") { t = String(t[r.upperBound...]) }
        t = String(t.split(whereSeparator: { "/?#".contains($0) }).first ?? "")
        if t.hasPrefix("www.") { t.removeFirst(4) }
        return t
    }
}

/// Nøkkelringen som appen og utvidelsen deler.
enum RoLager {
    static let gruppe = "58JTXHRBED.no.sparhell.ro"
    static let tjeneste = "no.sparhell.ro"
    /// Bare skjermbildegrenen: oppdiktede data i minnet i stedet for nøkkelringen.
    nonisolated(unsafe) static var prove: RoInnstillinger?
    nonisolated(unsafe) static var proveSett = true

    static func les(_ konto: String) -> Data? {
        if prove != nil { return nil }
        let q: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: tjeneste,
            kSecAttrAccount as String: konto,
            kSecAttrAccessGroup as String: gruppe,
            kSecUseDataProtectionKeychain as String: true, // Mac: samme nøkkelring som på iPhone
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var svar: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &svar) == errSecSuccess else { return nil }
        return svar as? Data
    }

    @discardableResult
    static func skriv(_ konto: String, _ data: Data) -> OSStatus {
        if prove != nil { return errSecSuccess }
        let q: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: tjeneste,
            kSecAttrAccount as String: konto,
            kSecAttrAccessGroup as String: gruppe,
            kSecUseDataProtectionKeychain as String: true, // Mac: samme nøkkelring som på iPhone
        ]
        let oppdater: [String: Any] = [kSecValueData as String: data]
        let s = SecItemUpdate(q as CFDictionary, oppdater as CFDictionary)
        if s != errSecItemNotFound { return s }
        var ny = q
        ny[kSecValueData as String] = data
        // Utvidelsen må kunne lese mens telefonen er låst og Safari laster en side i bakgrunnen.
        ny[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        return SecItemAdd(ny as CFDictionary, nil)
    }

    static func innstillinger() -> RoInnstillinger? { lesInnstillinger().innst }

    /// Leser innstillingene og sier fra når det feiler. «Finnes ikke» er ingen feil (første start); alt annet er det,
    /// og da skal appen IKKE skrive standardverdier over blokkeringslista (kodegjennomgang 21.12.2026, ro-2).
    static func lesInnstillinger() -> (innst: RoInnstillinger?, feil: String?) {
        if let prove { return (prove, nil) }
        let q: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: tjeneste,
            kSecAttrAccount as String: "innstillinger",
            kSecAttrAccessGroup as String: gruppe,
            kSecUseDataProtectionKeychain as String: true, // Mac: samme nøkkelring som på iPhone
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var svar: CFTypeRef?
        let s = SecItemCopyMatching(q as CFDictionary, &svar)
        if s == errSecItemNotFound { return (nil, nil) }
        guard s == errSecSuccess, let d = svar as? Data else { return (nil, "les feilet (\(s))") }
        do { return (try JSONDecoder().decode(RoInnstillinger.self, from: d), nil) }
        catch { return (nil, "kunne ikke tolke innstillingene") }
    }

    /// Lagrer og gir en kort feiltekst når nøkkelringen sa nei (nil = lagret).
    @discardableResult
    static func lagre(_ i: RoInnstillinger) -> String? {
        if prove != nil { prove = i; return nil }
        guard let d = try? JSONEncoder().encode(i) else { return "kunne ikke gjøre om innstillingene" }
        let s = skriv("innstillinger", d)
        return s == errSecSuccess ? nil : "lagring feilet (\(s))"
    }

    /// Når utvidelsen sist var i bruk (settes hver gang Safari spør). Brukes av appen til å se at den er slått på.
    static func sistSett() -> Date? {
        if prove != nil { return proveSett ? .now : nil }
        guard let d = les("sist-sett"), let s = String(data: d, encoding: .utf8), let t = Double(s) else { return nil }
        return Date(timeIntervalSince1970: t)
    }
    static func merkSett() { skriv("sist-sett", Data(String(Date().timeIntervalSince1970).utf8)) }
}
