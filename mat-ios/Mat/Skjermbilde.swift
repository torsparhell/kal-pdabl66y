import SwiftUI
import UIKit

/// Bare i grenen skjermbilder/mat: viser appens ekte skjermer med oppdiktede data (-skjermbilde <navn>). Ingen nett, ingen spørsmål.
enum Skjermbilde {
    static let navn: String? = {
        let a = ProcessInfo.processInfo.arguments
        guard let i = a.firstIndex(of: "-skjermbilde"), a.indices.contains(i + 1) else { return nil }
        return a[i + 1]
    }()
    static var paa: Bool { navn != nil }
    static func er(_ n: String...) -> Bool { navn.map { n.contains($0) } ?? false }
    static func begynner(_ n: String) -> Bool { navn?.hasPrefix(n) ?? false }
    static var bunn: Bool { navn?.hasSuffix("-bunn") ?? false }
    static var fane: String { begynner("uka") ? "uka" : "idag" }

    static func id(_ n: Int) -> UUID { UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", n))! }
    static let bilde = id(901), vanlig = id(902), stopp = id(903), tolker = id(904), skann = id(905), skriv = id(906), skrivVenter = id(907)

    static var ark: Ark? {
        switch navn ?? "" {
        case "skriv-tom", "skriv-venter", "skriv-ferdig": .skriv(nil)
        case "somfor", "somfor-tom": .somFor(nil)
        case "skann", "skann-funnet", "skann-ukjent", "skann-leser": .skann(nil)
        case "maltid", "maltid-bunn", "maltid-minus", "vare", "leggtil", "leggtil-treff": .maltid(vanlig)
        case "maltid-bilde", "maltid-bilde-fil", "maltid-bilde-fiks": .maltid(bilde)
        case "maltid-stopp": .maltid(stopp)
        case "maltid-tolker": .maltid(tolker)
        case "innstillinger", "maal", "maal-bunn": .innstillinger
        default: nil
        }
    }

    // MARK: Oppdiktede matvarer
    static func v(_ navn: String, _ gram: Double, _ mengde: String, _ k: Double, _ p: Double, _ fi: Double, _ ka: Double, _ fe: Double, _ su: Double, _ kilde: String = "matvaretabellen", _ por: [Porsjon] = []) -> Vare {
        var x = Vare(navn: navn, gram: gram, mengde: mengde, per100: ["kcal": k, "protein": p, "fiber": fi, "karbo": ka, "fett": fe, "sukker": su, "mettet": fe * 0.4, "salt": 0.8, "jern": 1.2], kilde: kilde, porsjoner: por)
        x.kildeNavn = kilde == "matvaretabellen" ? navn + ", uspesifisert" : nil
        return x
    }
    static let skive = Porsjon(navn: "skive", gram: 50)
    static var brod: Vare { v("Grovt brød", 100, "2 × skive", 242, 12, 8, 34, 5, 1, "matvaretabellen", [skive]) }
    static var brunost: Vare { v("Brunost", 32, "2 skiver", 410, 11, 0, 30, 27, 30, "matvaretabellen", [Porsjon(navn: "skive", gram: 8), Porsjon(navn: "pr brødskive", gram: 16)]) }
    static var kaffe: Vare { v("Kaffe", 200, "1 kopp", 1, 0, 0, 0, 0, 0, "matvaretabellen", [Porsjon(navn: "desiliter", gram: 100)]) }
    static var grot: Vare { v("Havregrøt med lettmelk", 350, "1 porsjon", 92, 4, 2, 13, 2, 4, "matvaretabellen", [Porsjon(navn: "porsjon", gram: 350)]) }
    static var baer: Vare { v("Blåbær", 60, "1 dl", 45, 1, 3, 7, 0.5, 7, "matvaretabellen", [Porsjon(navn: "desiliter", gram: 60)]) }
    static var laks: Vare { v("Laks, stekt", 150, "1 porsjon", 224, 21, 0, 0, 16, 0, "matvaretabellen", [Porsjon(navn: "porsjon", gram: 150)]) }
    static var potet: Vare { v("Poteter, kokt", 180, "3 små", 80, 2, 2, 17, 0, 1, "matvaretabellen", [Porsjon(navn: "stk (middels)", gram: 70)]) }
    static var saus: Vare { v("Hjemmelaget rømmesaus med urter", 60, "ca. 4 spiseskjeer", 190, 3, 0, 4, 18, 3, "anslag") }
    static var lang: Vare { v("Plantebasert produkt, med samme bruksområde som yoghurt, soyabasert, med smak, med kalsium og vitaminer", 1250, "12 desiliter", 250, 13, 5, 54, 12, 17, "matvaretabellen", [Porsjon(navn: "desiliter", gram: 100), Porsjon(navn: "beger", gram: 400)]) }
    static var langtOrd: Vare { v("Fullkornsrugbrødsmørbrødmiddagstallerken", 480, "1 porsjon", 210, 11, 6, 40, 9, 12, "anslag") }

    static func m(_ tittel: String, _ varer: [Vare], dag: Int, _ t: Int, _ min: Int, _ id: UUID = UUID()) -> Maltid {
        var x = Maltid()
        x.id = id; x.tittel = tittel; x.varer = varer
        let k = Calendar.current
        x.tid = k.date(bySettingHour: t, minute: min, second: 0, of: k.date(byAdding: .day, value: -dag, to: Date())!)!
        return x
    }

    static var historikk: [Maltid] {
        (1...24).flatMap { d -> [Maltid] in
            var g = grot; g.gram = Double(300 + (d % 4) * 40)
            var l = laks; l.gram = Double(130 + (d % 5) * 45)
            return [m("Havregrøt med blåbær", [g, baer], dag: d, 7, 10), m("To brødskiver med brunost", [brod, brunost], dag: d, 11, 30)]
                + (d % 6 == 0 ? [] : [m(d % 2 == 0 ? "Laks med poteter og rømmesaus" : "Kyllingwok med ris", [l, potet, saus], dag: d, 17, 0)])
                + [m("Kaffe", [kaffe], dag: d, 9, 0)]
        }
    }

    static var maltider: [Maltid] {
        let n = navn ?? ""
        if n.hasSuffix("-tom") && !n.hasPrefix("skriv") { return [] }
        var ut = historikk + [m("Havregrøt med blåbær", [grot, baer], dag: 0, 0, 5), m("Kaffe", [kaffe], dag: 0, 0, 10), m("To brødskiver med brunost og en kaffe", [brod, brunost, kaffe], dag: 0, 0, 20)]
        if n.hasPrefix("idag-mye") {
            ut.append(m("Hjemmelaget lasagne med kjøttdeig, spinat, mozzarella og salat", [lang, laks, saus], dag: 0, 0, 25))
            ut.append(m("Fullkornsrugbrødsmørbrødmiddagstallerken", [langtOrd], dag: 0, 0, 26))
            ut += (0..<6).map { m("Proteinpannekaker med blåbær og yoghurt", [laks, saus, baer], dag: 0, 0, 27 + $0) }
            ut += [m("Middag hos svigermor med tre retter og kaker", [lang, saus], dag: 1, 18, 0), m("Middag hos svigermor med tre retter og kaker", [lang, saus], dag: 2, 18, 0)]
        }
        if n.hasPrefix("maltid") || n.hasPrefix("vare") || n.hasPrefix("leggtil") || n.hasPrefix("idag-mye") {
            ut.append(m("Laks med poteter, brokkoli og rømmesaus", [laks, potet, brunost, saus, lang], dag: n.hasPrefix("idag") ? 0 : 1, n.hasPrefix("idag") ? 0 : 17, 34, vanlig))
            var b = m("Laks med poteter", [laks, potet], dag: 1, 17, 0, bilde); b.kilde = "bilde"
            b.sporsmal = Sporsmal(tekst: "Var det smør eller saus på potetene, eller noe annet?", valg: [.init(tekst: "Bare poteter", varer: []), .init(tekst: "En klatt meierismør", varer: [saus]), .init(tekst: "Rømmesaus, ca. 4 spiseskjeer", varer: [saus])])
            b.svar = "En klatt meierismør"; b.varer.append(saus)
            if n.hasPrefix("maltid-bilde") {
                if n != "maltid-bilde" {
                    let fil = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("mat/bilder/\(bilde.uuidString).jpg").path
                    b.tittel = "Prøve: fila finnes \(FileManager.default.fileExists(atPath: fil)), kan leses \(UIImage(contentsOfFile: fil) != nil)"
                }
                ut.append(b)
            }
            var s = m("", [], dag: 0, 0, 35, stopp); s.venter = "to skiver og noe greier fra kantina som jeg ikke husker hva het, og et glass melk"; s.stopp = "Fant ingen mat i teksten"
            var t = m("", [], dag: 0, 0, 36, tolker); t.venter = "en stor porsjon kyllingwok med nudler og ei brusflaske på en halv liter"
            var u = m("", [], dag: 0, 0, 37, id(908)); u.venter = ""; u.kilde = "bilde"; u.stopp = "Venter på nett"
            ut += [s, t, u]
        }
        if n.hasPrefix("skann-funnet") { ut.append(m("Gresk yoghurt naturell 10 %, Eksempelmeieriet", [v("Gresk yoghurt naturell 10 %, Eksempelmeieriet", 200, "200 g", 122, 5, 0, 4, 10, 4, "openfoodfacts", [Porsjon(navn: "porsjon", gram: 200), Porsjon(navn: "hele pakka", gram: 1000)])], dag: 0, 0, 30, skann)) }
        if n == "skriv-ferdig" { ut.append(m("To brødskiver med brunost og en kaffe", [brod, brunost, kaffe], dag: 0, 0, 30, skriv)) }
        if n == "skriv-venter" { var t = m("", [], dag: 0, 0, 30, skrivVenter); t.venter = "to brødskiver med brunost og en kaffe"; ut.append(t) }
        // Ett trykk på − på hver vare, med appens egen regel
        if n == "maltid-minus", let i = ut.firstIndex(where: { $0.id == vanlig }) { ut[i].varer = ut[i].varer.map { Regler.endret($0, gram: $0.gram - Regler.steg($0)) } }
        return ut
    }

    static var profil: Profil {
        var p = Profil()
        if begynner("idag-maal") || begynner("idag-mye") || er("maal-bunn") { p.maal += [.nytt(.kcal), .nytt(.mettet), .nytt(.salt), .nytt(.jern)] }
        return p
    }
    static var tolkes: Set<UUID> { [tolker, skrivVenter] }
    static var okter: [Date] { er("uka-tom") ? [] : [1, 3, 5].map { Calendar.current.date(byAdding: .day, value: -$0, to: Date())! } }

    @MainActor static func lagBilde() {
        let b = UIGraphicsImageRenderer(size: CGSize(width: 900, height: 700)).image { c in
            UIColor.brown.setFill(); c.fill(CGRect(x: 0, y: 0, width: 900, height: 700))
            UIColor.white.setFill(); c.cgContext.fillEllipse(in: CGRect(x: 170, y: 70, width: 560, height: 560))
            UIColor.orange.setFill(); c.cgContext.fillEllipse(in: CGRect(x: 280, y: 200, width: 240, height: 130))
            UIColor.yellow.setFill(); c.cgContext.fillEllipse(in: CGRect(x: 480, y: 340, width: 110, height: 100))
        }
        try? b.jpegData(compressionQuality: 0.8)?.write(to: Lager.bildefil(bilde))
    }
}

extension View {
    /// Rullet helt ned i «-bunn»-bildene
    func testbunn() -> some View { defaultScrollAnchor(Skjermbilde.bunn ? .bottom : nil) }
}
