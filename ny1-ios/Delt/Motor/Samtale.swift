import Foundation

/// JSON som den er, så felt appen ikke kjenner, følger med tilbake når en samtale fra nettsiden lagres
enum JSONVerdi: Codable, Equatable, Sendable {
    case null, bool(Bool), tall(Double), tekst(String), liste([JSONVerdi]), objekt([String: JSONVerdi])

    init(from d: Decoder) throws {
        let c = try d.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let v = try? c.decode(String.self) { self = .tekst(v) }
        else if let v = try? c.decode(Bool.self) { self = .bool(v) }
        else if let v = try? c.decode(Double.self) { self = .tall(v) }
        else if let v = try? c.decode([JSONVerdi].self) { self = .liste(v) }
        else { self = .objekt(try c.decode([String: JSONVerdi].self)) }
    }
    func encode(to e: Encoder) throws {
        var c = e.singleValueContainer()
        switch self {
        case .null: try c.encodeNil()
        case .bool(let v): try c.encode(v)
        case .tall(let v): try c.encode(v)
        case .tekst(let v): try c.encode(v)
        case .liste(let v): try c.encode(v)
        case .objekt(let v): try c.encode(v)
        }
    }
    var somTekst: String? { if case .tekst(let v) = self { v } else { nil } }
    var somTall: Double? { if case .tall(let v) = self { v } else { nil } }
    var somBool: Bool? { if case .bool(let v) = self { v } else { nil } }
    var somListe: [JSONVerdi]? { if case .liste(let v) = self { v } else { nil } }
    var somObjekt: [String: JSONVerdi]? { if case .objekt(let v) = self { v } else { nil } }
    static func av(_ s: String?) -> JSONVerdi { s.map(JSONVerdi.tekst) ?? .null }
}

private extension [String: JSONVerdi] {
    mutating func ut(_ n: String) -> JSONVerdi? { removeValue(forKey: n) }
}

/// En samtale, i samme form som nettsiden på PC-en lagrer den (app/side/app.js), så de to deler samtaler
struct Samtale: Equatable, Sendable, Identifiable {
    var id: String
    var tittel = ""
    var opprettet = Tid.naa()
    var endret = ""
    var meldinger: [Melding] = []
    var ekstra: [String: JSONVerdi] = [:]

    init(id: String = UUID().uuidString.lowercased()) { self.id = id }
    init?(_ j: JSONVerdi, id: String) {
        guard Self.gyldig(id), var o = j.somObjekt else { return nil }
        self.id = id
        _ = o.ut("id")
        tittel = o.ut("tittel")?.somTekst ?? ""; opprettet = o.ut("opprettet")?.somTekst ?? ""; endret = o.ut("endret")?.somTekst ?? ""
        meldinger = (o.ut("meldinger")?.somListe ?? []).compactMap(Melding.init)
        ekstra = o
    }
    var json: JSONVerdi {
        var o = ekstra
        o["id"] = .tekst(id); o["tittel"] = .tekst(tittel); o["opprettet"] = .tekst(opprettet); o["endret"] = .tekst(endret)
        o["meldinger"] = .liste(meldinger.map(\.json))
        return .objekt(o)
    }
    /// Merket av tjenesten når samtalen har lest noe privat, eller bygger på et privat notat. Går aldri av.
    var erPrivat: Bool { ekstra["privat"]?.somBool == true || meldinger.contains { $0.rolle == .hentet && $0.ekstra["privat"]?.somBool == true } }
    mutating func merkPrivat() { ekstra["privat"] = .bool(true) }
    var nettAv: Bool { ekstra["nett"]?.somBool == false }
    var hode: Samtalehode { Samtalehode(id: id, tittel: tittel, endret: endret) }

    /// Id-en blir filnavn både her og på PC-en
    static func gyldig(_ id: String) -> Bool { id.wholeMatch(of: #/[a-z0-9\-]{1,40}/#) != nil }

    /// De første ordene, uten å dele et ord
    static func lagTittel(_ t: String, maks: Int = 60) -> String {
        let ren = t.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard ren.count > maks else { return ren }
        let k = ren.prefix(maks)
        let i = k.lastIndex(of: " ")
        let kort = i.map { k.distance(from: k.startIndex, to: $0) > maks / 3 ? k[..<$0] : k } ?? k
        return String(kort).trimmingCharacters(in: CharacterSet(charactersIn: " ,;:.–-"))
    }

    /// Meldingene slik modellen skal få dem, fram til (ikke med) melding nummer `til`
    func historikk(til: Int, modell: String, serBilder: Bool) -> [Chatmelding] {
        var ut: [Chatmelding] = []
        // Notatet fra en tidligere samtale står foran den første meldingen. Tjenesten bruker feltet `hentet` bare for nettsiden,
        // så her må det ligge i selve meldingen for at modellen skal få det.
        // Er det ryddet, får modellen bare sammendraget og det som kom etter
        let alle = meldinger.prefix(til)
        let del = alle.dropFirst(alle.lastIndex(where: \.erRydd) ?? 0)
        var foran = del.filter { $0.rolle == .hentet }.map { (m: Melding) -> String in
            let hva = m.erRydd ? "Dette er et sammendrag av samtalen så langt. Fortsett derfra" : "Dette er det viktigste fra en tidligere samtale om «\(m.tema)»"
            return "\(hva):\n\"\"\"\n\(m.tekst)\n\"\"\"\n\n"
        }.joined()
        for m in del {
            switch m.rolle {
            case .lyd: foran += "Lydopptaket «\(m.navn ?? "opptak")», skrevet ut som tekst:\n\"\"\"\n\(m.tekst)\n\"\"\"\n\n"
            case .svar:
                let v = m.varianter.first { $0.modell == modell } ?? m.varianter.first
                ut.append(Chatmelding("assistant", v.flatMap { $0.tekst.isEmpty ? nil : $0.tekst } ?? (v?.bilde == nil ? "(ikke noe svar)" : "(laget et bilde)")))
            case .bruker:
                var t = foran + m.tekst, bilder: [String] = []
                foran = ""
                for v in m.vedlegg {
                    if v.type != .bilde { t += "\n\nVedlagt fil «\(v.navn)»:\n\"\"\"\n\(v.tekst)\n\"\"\"" }
                    else if serBilder, let d = v.data { bilder.append(d) }
                    else { t += "\n\n[Bildet «\(v.navn)» er lagt ved, men denne modellen kan ikke se bilder.]" }
                }
                t = t.trimmingCharacters(in: .whitespacesAndNewlines)
                ut.append(Chatmelding("user", t.isEmpty && !bilder.isEmpty ? "Hva viser bildet?" : t, bilder: bilder))
            case .hentet, .ukjent: break
            }
        }
        return ut
    }

    /// En ny samtale med alt til og med melding `til`
    func gren(til: Int) -> Samtale {
        var s = Samtale()
        s.tittel = tittel
        s.meldinger = Array(meldinger.prefix(til + 1))
        for n in ["privat", "nett"] { s.ekstra[n] = ekstra[n] }
        return s
    }

    enum Fletting: Equatable { case lokal, server, begge }
    /// Samme samtale er endret både her og på PC-en. Ingenting skal gå tapt: er den ene en fortsettelse av den andre, vinner den
    /// lengste, ellers beholdes begge.
    static func flett(lokal: Samtale, server: Samtale, grunnlag: String?) -> Fletting {
        if server.endret == grunnlag || server.endret == lokal.endret { return .lokal }
        let a = lokal.meldinger.map(\.innhold), b = server.meldinger.map(\.innhold)
        if a.starts(with: b) { return .lokal }
        if b.starts(with: a) { return .server }
        return .begge
    }
}

struct Melding: Equatable, Sendable {
    enum Rolle: Equatable, Sendable { case bruker, svar, lyd, hentet, ukjent(String)
        init(_ s: String) { self = switch s { case "bruker": .bruker; case "svar": .svar; case "lyd": .lyd; case "hentet": .hentet; default: .ukjent(s) } }
        var tekst: String { switch self { case .bruker: "bruker"; case .svar: "svar"; case .lyd: "lyd"; case .hentet: "hentet"; case .ukjent(let s): s } }
    }
    var rolle: Rolle
    var tekst = ""
    var vedlegg: [Vedlegg] = []
    /// Svarene, ett per modell når flere har svart på det samme
    var varianter: [Variant] = []
    var navn: String?
    var modell: String?
    var tid = Tid.naa()
    var ekstra: [String: JSONVerdi] = [:]

    init(bruker tekst: String, vedlegg: [Vedlegg] = []) { rolle = .bruker; self.tekst = tekst; self.vedlegg = vedlegg }
    init(svar modell: String, navn: String) { rolle = .svar; varianter = [Variant(modell: modell, navn: navn)] }
    init(lyd navn: String, tekst: String) { rolle = .lyd; self.navn = navn; self.tekst = tekst }
    init?(_ j: JSONVerdi) {
        guard var o = j.somObjekt, let r = o.ut("rolle")?.somTekst else { return nil }
        rolle = Rolle(r)
        tekst = o.ut("tekst")?.somTekst ?? ""; tid = o.ut("tid")?.somTekst ?? ""
        navn = o.ut("navn")?.somTekst; modell = o.ut("modell")?.somTekst
        vedlegg = (o.ut("vedlegg")?.somListe ?? []).compactMap(Vedlegg.init)
        varianter = (o.ut("varianter")?.somListe ?? []).compactMap(Variant.init)
        ekstra = o
    }
    var json: JSONVerdi {
        var o = ekstra
        o["rolle"] = .tekst(rolle.tekst); o["tid"] = .tekst(tid)
        if rolle == .svar { o["varianter"] = .liste(varianter.map(\.json)) } else { o["tekst"] = .tekst(tekst) }
        if rolle == .bruker { o["vedlegg"] = .liste(vedlegg.map(\.json)) }
        if let navn { o["navn"] = .tekst(navn) }
        if let modell { o["modell"] = .tekst(modell) }
        return .objekt(o)
    }
    /// Hva et hentet notat handler om
    var tema: String { ekstra["tema"]?.somTekst ?? "tidligere samtale" }
    /// Det som skiller to meldinger ved fletting
    var innhold: [String] { [rolle.tekst, tid, tekst] + varianter.map { $0.modell + "|" + $0.tekst + ($0.bilde.map { "|" + $0 } ?? "") } }
}

struct Variant: Equatable, Sendable {
    enum Status: String, Sendable { case venter, skriver, ferdig, stoppet, feil }
    var modell: String
    var navn: String
    var tekst = ""
    var tanker = ""
    /// Id-en til bildet bildemodellen laget. Selve bildet ligger på PC-en og i hurtiglageret her.
    var bilde: String?
    /// Hvor langt bildet er kommet, 0–1. Lagres ikke.
    var framdrift: Double?
    var status = Status.venter
    var feilkode: String?
    var feiltekst: String?
    var fart: Double?
    /// Svaret ble kuttet fordi modellen ikke har plass til mer
    var fullt = false
    /// Så mange av de eldste meldingene var ikke med da den svarte
    var kuttet = 0
    /// Hvorfor svaret lar vente på seg. Lagres ikke.
    var hvorfor: String?
    /// Det modellen leste og gjorde underveis, i rekkefølge
    var steg: [String] = []
    var ekstra: [String: JSONVerdi] = [:]

    init(modell: String, navn: String) { self.modell = modell; self.navn = navn }
    init?(_ j: JSONVerdi) {
        guard var o = j.somObjekt, let m = o.ut("modell")?.somTekst else { return nil }
        modell = m; navn = o.ut("navn")?.somTekst ?? m
        tekst = o.ut("tekst")?.somTekst ?? ""; tanker = o.ut("tanker")?.somTekst ?? ""
        let s = o.ut("status")?.somTekst.flatMap(Status.init) ?? .ferdig
        // et svar som sto midt i da det ble lagret, er ikke i gang lenger, med mindre PC-en sier at det skrives nå (`direkte`)
        status = (s == .venter || s == .skriver) && o["direkte"]?.somBool != true ? .stoppet : s
        let f = o.ut("feil")?.somObjekt
        feilkode = f?["kode"]?.somTekst; feiltekst = f?["tekst"]?.somTekst
        fart = o.ut("fart")?.somTall; fullt = o.ut("fullt")?.somBool ?? false
        kuttet = o.ut("kuttet")?.somTall.map { Int($0) } ?? 0
        _ = o.ut("hvorfor")
        if let b = o["bilde"]?.somTekst, Tjeneste.gyldigBildeid(b) { bilde = b; o["bilde"] = nil }
        // Bare en liste med tekster er vår. Alt annet får stå urørt.
        if let l = o["steg"]?.somListe, l.allSatisfy({ $0.somTekst != nil }) { steg = l.compactMap(\.somTekst); o["steg"] = nil }
        ekstra = o
    }
    var json: JSONVerdi {
        var o = ekstra
        o["modell"] = .tekst(modell); o["navn"] = .tekst(navn); o["tekst"] = .tekst(tekst); o["tanker"] = .tekst(tanker); o["status"] = .tekst(status.rawValue)
        if let feilkode { o["feil"] = .objekt(["kode": .tekst(feilkode), "tekst": .av(feiltekst)]) }
        if let fart { o["fart"] = .tall(fart) }
        if let bilde { o["bilde"] = .tekst(bilde) }
        if fullt { o["fullt"] = .bool(true) }
        if kuttet > 0 { o["kuttet"] = .tall(Double(kuttet)) }
        if !steg.isEmpty { o["steg"] = .liste(steg.map(JSONVerdi.tekst)) }
        return .objekt(o)
    }
    var pagaar: Bool { status == .venter || status == .skriver }

    /// Ett steg per ting den gjør. Venting (på godkjennelse eller plass) er ikke et steg.
    mutating func leggSteg(_ t: String) {
        let ren = t.trimmingCharacters(in: CharacterSet(charactersIn: " .\u{2026}\n"))
        if !ren.isEmpty, !ren.hasPrefix("Venter"), steg.last != ren { steg.append(ren) }
    }
}

struct Vedlegg: Equatable, Sendable {
    enum Slag: String, Sendable { case pdf, tekst, bilde }
    var type: Slag
    var navn: String
    var tekst = ""
    var sider: Int?
    /// Bilder: data:image/jpeg;base64,…
    var data: String?
    var ekstra: [String: JSONVerdi] = [:]

    init(type: Slag, navn: String, tekst: String = "", sider: Int? = nil, data: String? = nil) { self.type = type; self.navn = navn; self.tekst = tekst; self.sider = sider; self.data = data }
    init?(_ j: JSONVerdi) {
        guard var o = j.somObjekt, let t = o.ut("type")?.somTekst.flatMap(Slag.init) else { return nil }
        type = t; navn = o.ut("navn")?.somTekst ?? "Vedlegg"; tekst = o.ut("tekst")?.somTekst ?? ""
        sider = o.ut("sider")?.somTall.map { Int($0) }; data = o.ut("data")?.somTekst
        ekstra = o
    }
    var json: JSONVerdi {
        var o = ekstra
        o["type"] = .tekst(type.rawValue); o["navn"] = .tekst(navn)
        if type == .bilde { o["data"] = .av(data) } else { o["tekst"] = .tekst(tekst) }
        if let sider { o["sider"] = .tall(Double(sider)) }
        return .objekt(o)
    }
    var bildedata: Data? { data.flatMap { d in d.firstIndex(of: ",").flatMap { Data(base64Encoded: String(d[d.index(after: $0)...])) } } }
}

struct Utkast: Equatable, Sendable {
    var tekst = ""
    var vedlegg: [Vedlegg] = []
    var tomt: Bool { vedlegg.isEmpty && tekst.allSatisfy(\.isWhitespace) }
    init(tekst: String = "", vedlegg: [Vedlegg] = []) { self.tekst = tekst; self.vedlegg = vedlegg }
    init(_ j: JSONVerdi) { let o = j.somObjekt; tekst = o?["tekst"]?.somTekst ?? ""; vedlegg = (o?["vedlegg"]?.somListe ?? []).compactMap(Vedlegg.init) }
    var json: JSONVerdi { .objekt(["tekst": .tekst(tekst), "vedlegg": .liste(vedlegg.map(\.json))]) }
}
