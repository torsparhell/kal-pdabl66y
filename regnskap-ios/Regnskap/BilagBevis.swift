import SwiftUI

// Hvorfor et bilag passer til en banklinje – med bevis Tor kan se uten å åpne bilaget (Tor 5.12.2026:
// «Det er utrolig tungvindt å velge riktig vedlegg uten å måtte åpne alle en og en og finlese PDF-er.
// Gjør det tydelig hvorfor du tror disse er korrekte og gjør det lett for meg å verifisere»).
//
// Appen leser bilagene i Fiken-innboksen på telefonen (PDFKit og Apples tekstgjenkjenning, gratis),
// finner beløp, datoer og ord, og viser linja i bilaget der treffet står. Hvert bilag leses bare én gang
// (huskes på telefonen per dokument-id).

/// Teksten i et bilag, linje for linje, og beløpene og datoene som står der
struct BilagInnhold: Codable {
    var linjer: [String]
    var belop: [Double]
    var datoer: [String]
    /// Beløp i øre → første linje det står på
    var belopLinje: [Int: Int]
    /// ISO-dato → første linje den står på
    var datoLinje: [String: Int]
    /// Hele teksten med små bokstaver (til ordsøk)
    var liten: String

    func linje(belop b: Double) -> String? { belopLinje[Int((b * 100).rounded())].map { linjer[$0] } }
    func linje(dato iso: String) -> String? { datoLinje[iso].map { linjer[$0] } }

    /// Alle linjene beløpet står på
    func alleLinjer(belop b: Double) -> [String] {
        let ore = Int((b * 100).rounded())
        // Svaret huskes per bilagstekst og beløp (ytelse 2026-12-22-yt-regnskap-14): før ble opptil 600 linjer lest med
        // regex to ganger per bilag hver gang banklinjesiden regnet vurderingene på nytt – flere ganger i sekundet under lesing.
        var h = Hasher()
        h.combine(liten); h.combine(linjer.count); h.combine(ore)
        let nokkel = h.finalize()
        if let kjent = LinjeHusk.hent(nokkel) { return kjent }
        let svar = linjer.filter { l in BilagLeser.belopI(l).contains { Int(($0 * 100).rounded()) == ore } }
        LinjeHusk.sett(nokkel, svar)
        return svar
    }

    /// 0.17.7 (Tor 6.12.2026, «Nei summen er 2250»): et beløp som bare står som mva, grunnlag, netto o.l.
    /// er en del av bilaget, ikke det som ble betalt. Da er summen det største beløpet i bilaget.
    static let delbelopOrd = #"(?i)(?<![\p{L}])(mva|moms|vat|merverdi\w*|grunnlag|netto|eks\.?\s*mva|ekskl\.?|rabatt|avrunding|øresavrunding|tips|driks)(?![\p{L}])"#

    /// Summen når beløpet bare står som delbeløp (f.eks. mva) og bilaget har et større beløp. Ellers nil.
    /// Ord som viser at linja er det som ble betalt
    static let sumOrd = #"(?i)(sum|total|å betale|a betale|betalt|beløp|belop|kort|visa|vipps|bankaxept|amount|\bkr\b|\bnok\b)"#

    /// Summen når beløpet bare står på varelinjer (uten sum-ord) og bilaget har en mye større sum (minst 3 ganger + 10 kr). Ellers nil.
    func summenNaarVarelinje(_ b: Double) -> Double? {
        let treff = alleLinjer(belop: b)
        guard !treff.isEmpty, let storst = belop.max(), storst > b * 3 + 10,
              !treff.contains(where: { $0.range(of: BilagInnhold.sumOrd, options: .regularExpression) != nil }) else { return nil }
        return storst
    }

    func summenNaarDelbelop(_ b: Double) -> Double? {
        let treff = alleLinjer(belop: b)
        guard !treff.isEmpty,
              treff.allSatisfy({ $0.range(of: BilagInnhold.delbelopOrd, options: .regularExpression) != nil }),
              let storst = belop.max(), storst > b + 0.009 else { return nil }
        return storst
    }
}

@MainActor
final class BilagLeser: ObservableObject {
    static let felles = BilagLeser()

    @Published private(set) var innhold: [Int: BilagInnhold] = [:]
    @Published private(set) var leser: Set<Int> = []
    /// Bilag som ikke kunne leses, og når. Prøves igjen etter ti minutter (f.eks. etter ny Fiken-innlogging).
    /// Avbrutt lesing (Tor gikk videre til neste banklinje) regnes ikke som feilet (feiljakt gj-b32-01).
    @Published private(set) var feiletTid: [Int: Date] = [:]
    private func harFeilet(_ id: Int) -> Bool { feiletTid[id].map { Date().timeIntervalSince($0) < 600 } ?? false }
    private let mappe: URL

    private init() {
        mappe = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("bilaginnhold-v2", isDirectory: true)
        try? FileManager.default.createDirectory(at: mappe, withIntermediateDirectories: true)
    }

    /// Leser bilagene som ikke er lest før, tre om gangen, i rekkefølgen de kommer
    func les(_ dokumenter: [J], web: FikenWeb) async {
        var kandidater: [(id: Int, sti: String, navn: String)] = []
        for d in dokumenter {
            guard let id = d["id"].i, innhold[id] == nil, !leser.contains(id), !harFeilet(id),
                  let sti = d["fil"]["url"].s, !sti.isEmpty else { continue }
            kandidater.append((id, sti, d["fil"]["name"].s ?? d["navn"].s ?? ""))
        }
        guard !kandidater.isEmpty else { return }
        // Lesingene som alt ligger på telefonen, hentes samlet utenfor hovedtråden og legges ut i én oppdatering
        // (ytelse 2026-12-22-yt-regnskap-14: før ble én fil om gangen lest og tolket på hovedtråden, med en tegning per fil)
        let mappe = self.mappe
        let ider = kandidater.map(\.id)
        let fraFil = await Task.detached(priority: .userInitiated) { () -> [Int: BilagInnhold] in
            var ut: [Int: BilagInnhold] = [:]
            for id in ider {
                guard let data = try? Data(contentsOf: mappe.appendingPathComponent("\(id).json")),
                      let i = try? JSONDecoder().decode(BilagInnhold.self, from: data) else { continue }
                ut[id] = i
            }
            return ut
        }.value
        if !fraFil.isEmpty { innhold.merge(fraFil) { gammel, _ in gammel } }
        // Kan være lest eller startet av en annen side mens vi leste fra disk
        let ko = kandidater.filter { innhold[$0.id] == nil && !leser.contains($0.id) }
        var i = 0
        while i < ko.count, !Task.isCancelled {
            let del = Array(ko[i..<min(i + 2, ko.count)])
            i += del.count
            for b in del { leser.insert(b.id) }
            await withTaskGroup(of: (Int, BilagInnhold?).self) { g in
                for b in del {
                    g.addTask { (b.id, await BilagLeser.hent(sti: b.sti, navn: b.navn, web: web)) }
                }
                for await (id, r) in g {
                    leser.remove(id)
                    if let r { innhold[id] = r; tilDisk(id, r); feiletTid[id] = nil } else if !Task.isCancelled { feiletTid[id] = Date() }
                }
            }
        }
    }

    /// Hvor mange av disse som er lest (til «Leser bilagene … 12 av 71»)
    func lest(av ider: [Int]) -> Int { ider.filter { innhold[$0] != nil || harFeilet($0) }.count }

    private nonisolated static func hent(sti: String, navn: String, web: FikenWeb) async -> BilagInnhold? {
        guard let data = try? await web.fil(sti) else { return nil }
        let ext = (navn as NSString).pathExtension.lowercased()
        let tekst = await Tolker.tekst(fra: data, type: ext.isEmpty ? "ukjent" : ext, qos: .utility)
        return tolk(tekst)
    }

    nonisolated static func tolk(_ tekst: String) -> BilagInnhold {
        let linjer = tekst.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        let beholdt = Array(linjer.prefix(600))
        var belop: [Double] = []
        var datoer: [String] = []
        var belopLinje: [Int: Int] = [:]
        var datoLinje: [String: Int] = [:]
        for (n, l) in beholdt.enumerated() {
            for b in belopI(l) {
                let ore = Int((b * 100).rounded())
                if belopLinje[ore] == nil { belopLinje[ore] = n; belop.append(b) }
            }
            for d in datoerI(l) where datoLinje[d] == nil { datoLinje[d] = n; datoer.append(d) }
        }
        return BilagInnhold(linjer: beholdt, belop: belop, datoer: datoer, belopLinje: belopLinje,
                            datoLinje: datoLinje, liten: beholdt.joined(separator: "\n").lowercased())
    }

    /// Beløp på en linje: «1 799,04», «1.799,04», «1799.04», og hele kroner ved «kr»/«NOK» («kr 450», «450,-»)
    nonisolated static func belopI(_ l: String) -> [Double] {
        let s = l.replacingOccurrences(of: "\u{00a0}", with: " ").replacingOccurrences(of: "\u{202f}", with: " ")
        var ut: [Double] = []
        let medOre = #"(?<![\d,.])(-?\d{1,3}(?:[ .]\d{3})+,\d{2}|-?\d+[.,]\d{2})(?!\d|\.\d)"#
        ut += Tolker.finnAlle(medOre, i: s).compactMap { Tolker.tall($0) }
        let hele = [#"(?i)(?:kr\.?|nok)\s*(\d{1,3}(?:[ .]\d{3})+|\d+)(?![\d,.]|[ .]\d{3})"#,
                    #"(?i)(?<![\d,.])(\d{1,3}(?:[ .]\d{3})+|\d+)\s*(?:kr\b|nok\b|,-)"#]
        // Hele kroner har aldri desimaler: punktum er tusenskille («kr 1.500» ble lest som 1,50).
        // Mønstrene over er også strammet: «kr 1 234,50» ga i tillegg beløpet 1, og «12.12.2026» ga 12,12.
        for m in hele { ut += Tolker.finnAlle(m, i: s).compactMap { Tolker.tall($0.replacingOccurrences(of: ".", with: "")) } }
        return ut.map { abs($0) }.filter { $0 > 0 && $0 < 10_000_000 }
    }

    private nonisolated static let maaneder = ["jan": 1, "feb": 2, "mar": 3, "apr": 4, "mai": 5, "may": 5, "jun": 6, "jul": 7,
                                               "aug": 8, "sep": 9, "okt": 10, "oct": 10, "nov": 11, "des": 12, "dec": 12]

    /// Datoer på en linje som ISO-tekst: 23.03.2026, 2026-03-23, 23/3/2026, «23. mars 2026»
    nonisolated static func datoerI(_ l: String) -> [String] {
        var ut: [String] = []
        for m in [#"(\d{4}-\d{2}-\d{2})"#, #"(?<!\d)(\d{1,2}[./]\d{1,2}[./]\d{2,4})(?!\d)"#] {
            for t in Tolker.finnAlle(m, i: l) {
                if let d = Tolker.dato(t.replacingOccurrences(of: "/", with: ".")) ?? Tolker.dato(t) { ut.append(isoTekst(d)) }
            }
        }
        let tekst = #"(?i)(?<!\d)(\d{1,2})\.?\s+(jan|feb|mar|apr|mai|may|jun|jul|aug|sep|okt|oct|nov|des|dec)[a-zæøå]*\.?\s+(\d{4})"#
        if let re = RegexLager.hent(tekst) {
            let ns = l as NSString
            for m in re.matches(in: l, range: NSRange(location: 0, length: ns.length)) {
                let dagnr = Int(ns.substring(with: m.range(at: 1))) ?? 0
                let mnd = maaneder[ns.substring(with: m.range(at: 2)).lowercased()] ?? 0
                let aar = Int(ns.substring(with: m.range(at: 3))) ?? 0
                if (1...31).contains(dagnr), mnd > 0, (2000...2100).contains(aar) {
                    ut.append(String(format: "%04d-%02d-%02d", aar, mnd, dagnr))
                }
            }
        }
        return ut
    }

    private func fil(_ id: Int) -> URL { mappe.appendingPathComponent("\(id).json") }
    private func fraDisk(_ id: Int) -> BilagInnhold? {
        guard let data = try? Data(contentsOf: fil(id)) else { return nil }
        return try? JSONDecoder().decode(BilagInnhold.self, from: data)
    }
    private func tilDisk(_ id: Int, _ i: BilagInnhold) {
        if let data = try? JSONEncoder().encode(i) { try? data.write(to: fil(id)) }
    }
}

// MARK: Vurderingen

/// Ett bevis: grønt = stemmer, oransje = stemmer ikke, grått = vet ikke. `sitat` er linja i bilaget.
struct Bevis: Identifiable {
    /// kontekst = hvor bilaget kom fra (e-posten), verken for eller mot (0.20)
    enum Utfall { case stemmer, stemmerIkke, ukjent, kontekst }
    let id: String
    let utfall: Utfall
    let tekst: String
    var sitat: String? = nil
}

struct BilagVurdering {
    var bevis: [Bevis] = []
    var poeng = 0
    /// Bilaget sier et annet beløp enn banklinja
    var annetBelop = false
    /// Appen har ikke lest bilaget ennå
    var ulest = false
    /// Grunnen i kortform (til kortene øverst), nil = ingen grunn
    var kort: String?
    /// Hvor bilaget kom fra, kort (til bilagskortene): «Nordmann: Utlegg Lokomotiv, Ola Nordmann» (0.20)
    var kildeKort: String?

    var harGrunn: Bool { poeng > 0 && !annetBelop }
}

enum Bilagsvurdering {
    /// Ord i banklinja som ikke sier noe om hvem eller hva
    private static let tommeOrd: Set<String> = ["oppgave", "overføring", "overforing", "betaling", "nettgiro", "giro", "fra", "til",
        "konto", "kontonr", "melding", "dato", "beløp", "belop", "over", "norge", "norway", "kortkjøp", "kortkjop", "varekjøp",
        "reservert", "transaksjon", "innbetaling", "utbetaling", "straksbetaling", "efaktura", "avtalegiro", "ukjent", "visa"]

    static func vurder(_ d: J, innhold: BilagInnhold?, leses: Bool, banklinje: Banklinje, belop: Double,
                       mottaker: String?, fikenBelopTreff: Bool, kilde: BilagKilde? = nil,
                       serverDato: String? = nil, sjekketBelop: Double? = nil) -> BilagVurdering {
        var v = BilagVurdering()
        let g = d["gjettetInfo"]

        // 1. Beløpet – det viktigste beviset
        // Beløpet Tor selv har sjekket i bilaget (grønn boks → Lagre beløpet) går foran alt telefonen leste.
        // Tor 18.12.2026: Banh Mi XO 2 862 ble lagret, men banklinja viste fortsatt «Annet beløp enn banklinja».
        if let s = sjekketBelop, abs(abs(s) - abs(belop)) < 0.005 {
            v.bevis.append(.init(id: "belop", utfall: .stemmer, tekst: "\(belopTekst(belop)) – sjekket av deg i bilaget"))
            v.poeng += 6
            v.kort = "Beløpet er sjekket"
        } else if let s = sjekketBelop {
            v.bevis.append(.init(id: "belop", utfall: .stemmerIkke, tekst: "Du sjekket beløpet i bilaget: \(belopTekst(abs(s)))"))
            v.poeng -= 4
            v.annetBelop = true
        } else if let i = innhold, i.linje(belop: belop) != nil, let sum = i.summenNaarDelbelop(belop) {
            v.bevis.append(.init(id: "belop", utfall: .stemmerIkke,
                                 tekst: "\(belopTekst(belop)) er bare mva/delbeløp – summen i bilaget er \(belopTekst(sum))",
                                 sitat: i.alleLinjer(belop: belop).first))
            v.poeng -= 4
            v.annetBelop = true
        } else if let i = innhold, i.linje(belop: belop) != nil, let sum = i.summenNaarVarelinje(belop) {
            // Tor 11.12.2026: Asylet-kvitteringen på ~10 000 kr ble foreslått til en banklinje på 1 kr fordi «1,00»
            // sto på en varelinje. Et lite beløp på en linje uten sum-ord, når bilaget har en mye større sum, er ikke treff.
            v.bevis.append(.init(id: "belop", utfall: .stemmerIkke,
                                 tekst: "\(belopTekst(belop)) står bare på en varelinje – summen i bilaget er \(belopTekst(sum))",
                                 sitat: i.alleLinjer(belop: belop).first))
            v.poeng -= 4
            v.annetBelop = true
        } else if let i = innhold, let l = i.linje(belop: belop) {
            v.bevis.append(.init(id: "belop", utfall: .stemmer, tekst: "\(belopTekst(belop)) står i bilaget", sitat: l))
            v.poeng += 6
            v.kort = "Beløpet står i bilaget"
        } else if let i = innhold, let vb = banklinje.valutaBelop, let l = i.linje(belop: vb.belop),
                  Banklinje.valutaTegn(vb.kode).contains(where: { i.linjer.joined(separator: " ").localizedCaseInsensitiveContains($0) }) {
            // Kortkjøp i valuta (Tor 8.12.2026): bilaget står i euro, banklinja i kroner
            let vt = String(format: "%.2f", vb.belop).replacingOccurrences(of: ".", with: ",")
            v.bevis.append(.init(id: "belop", utfall: .stemmer, tekst: "\(vt) \(vb.kode) står i bilaget – samme som i banken", sitat: l))
            v.poeng += 6
            v.kort = "Samme beløp i \(vb.kode)"
        } else if let b = g["belop"].d, abs(b - belop) < 0.01 {
            v.bevis.append(.init(id: "belop", utfall: .stemmer, tekst: "Fiken leste beløpet \(belopTekst(b))"))
            v.poeng += 4
            v.kort = "Samme beløp (Fiken)"
        } else if fikenBelopTreff && (innhold?.belop.isEmpty ?? true) {
            v.bevis.append(.init(id: "belop", utfall: .stemmer, tekst: "Fiken mener beløpet stemmer"))
            v.poeng += 3
            v.kort = "Samme beløp (Fiken)"
        } else if let i = innhold, let storst = i.belop.max() {
            let l = i.linje(belop: storst)
            v.bevis.append(.init(id: "belop", utfall: .stemmerIkke,
                                 tekst: "\(belopTekst(belop)) står ikke i bilaget – største beløp er \(belopTekst(storst))", sitat: l))
            v.poeng -= 4
            v.annetBelop = true
        } else if let b = g["belop"].d, b > 0 {
            v.bevis.append(.init(id: "belop", utfall: .stemmerIkke, tekst: "Annet beløp: \(belopTekst(b))"))
            v.poeng -= 4
            v.annetBelop = true
        } else if leses || (innhold == nil && d["fil"]["url"].s != nil) {
            v.bevis.append(.init(id: "belop", utfall: .ukjent, tekst: leses ? "Leser bilaget" : "Ikke lest ennå"))
            v.ulest = true
        } else {
            v.bevis.append(.init(id: "belop", utfall: .ukjent, tekst: "Fant ingen beløp i bilaget"))
        }

        // 2. Datoen nærmest banklinja
        if let ld = dag(banklinje.dato) {
            // Serverens dato (den bilagsraden viser og Tor kan rette) er bilagets dato; ellers datoene telefonen leste (13.12.2026)
            var kandidater = serverDato.map { [$0] } ?? (innhold?.datoer ?? [])
            if serverDato == nil, let gd = g["dato"].s { kandidater.append(gd) }
            let naermest = kandidater.compactMap { s in dag(s).map { (s, Int(($0.timeIntervalSince(ld) / 86_400).rounded())) } }
                .min { abs($0.1) < abs($1.1) }
            if let n = naermest {
                let (iso, diff) = n
                let sitat = innhold?.linje(dato: iso)
                let naar = diff == 0 ? "samme dag som banklinja" : "\(abs(diff)) d. \(diff < 0 ? "før" : "etter") banklinja"
                let tekst = "Dato \(datoTekst(iso)) – \(naar)"
                if abs(diff) <= 5 {
                    v.bevis.append(.init(id: "dato", utfall: .stemmer, tekst: tekst, sitat: sitat))
                    v.poeng += 2
                    if v.kort == nil { v.kort = diff == 0 ? "Samme dato" : "Dato \(abs(diff)) d. fra banklinja" }
                } else {
                    v.bevis.append(.init(id: "dato", utfall: .ukjent, tekst: tekst, sitat: sitat))
                    if abs(diff) <= 45 { v.poeng += 1 }
                }
            } else if !v.ulest {
                v.bevis.append(.init(id: "dato", utfall: .ukjent, tekst: "Fant ingen dato i bilaget"))
            }
        }

        // 3. Navn og ord fra banklinja (mottaker, meldingstekst) i filnavnet eller i bilaget
        let bankord = [mottaker, banklinje.tekst, banklinje.mottaker].compactMap { $0 }.joined(separator: " ").lowercased()
        let ord = bankord.split(whereSeparator: { !$0.isLetter }).map(String.init)
            .filter { $0.count >= 4 && !tommeOrd.contains($0) }
        let unike = ord.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        let navnTekst = [d["navn"].s, d["beskrivelse"].s, d["fil"]["name"].s].compactMap { $0 }.joined(separator: " ").lowercased()
        var funnet: [(String, String?)] = []
        for o in unike.prefix(8) {
            if navnTekst.contains(o) { funnet.append((o, nil)) }
            else if let i = innhold, i.liten.contains(o), let l = i.linjer.first(where: { $0.lowercased().contains(o) }) {
                funnet.append((o, l))
            }
        }
        if !funnet.isEmpty {
            let navn = funnet.prefix(3).map { "«\($0.0.capitalized)»" }.joined(separator: ", ")
            let hvor = funnet.contains { $0.1 == nil } ? "i navnet på bilaget" : "i bilaget"
            v.bevis.append(.init(id: "ord", utfall: .stemmer, tekst: "\(navn) fra banklinja står \(hvor)",
                                 sitat: funnet.first { $0.1 != nil }?.1))
            v.poeng += min(funnet.count, 2) * 2
            if v.kort == nil { v.kort = "Navnet \(funnet[0].0.capitalized)" }
        } else if !unike.isEmpty && !v.ulest {
            v.bevis.append(.init(id: "ord", utfall: .ukjent, tekst: "Ingen ord fra banklinja står i bilaget"))
        }

        // 4. Konteksten: e-posten bilaget kom med (0.20, Tor 6.12.2026: «alltid vis kontekst om du kan»). Står først,
        // så Tor ser hva bilaget er før bevisene. Samme navn som på banklinja er også et bevis.
        if let k = kilde {
            let fraOrd = (k.fraNavn ?? "").lowercased().split(whereSeparator: { !$0.isLetter }).map(String.init).filter { $0.count >= 3 }
            let sammeNavn = !k.fraDeg && fraOrd.contains { unike.contains($0) }
            v.bevis.insert(.init(id: "kilde", utfall: sammeNavn ? .stemmer : .kontekst,
                                 tekst: k.tittel + (sammeNavn ? " – samme navn som banklinja" : ""), sitat: k.utdrag), at: 0)
            if sammeNavn { v.poeng += 2 }
            v.kildeKort = k.kort
        }

        if v.annetBelop { v.kort = nil }
        return v
    }
}

// MARK: Visning

/// Bevisene under hverandre: ikon i farge, tekst, og linja fra bilaget i grått
/// `kompakt` (radene i «Andre bilag»): bare det som sier noe – det som stemmer eller ikke stemmer og konteksten, uten
/// sitatene og uten «fant ingen …»-linjene. Hele lista med sitater står når bilaget åpnes (gjennomgang 21.12.2026:
/// tre–fem grå linjer per rad ble en grå tekstvegg).
struct BevisListe: View {
    let bevis: [Bevis]
    var kompakt = false
    private var synlige: [Bevis] { kompakt ? Array(bevis.filter { $0.utfall != .ukjent }.prefix(3)) : bevis }
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            ForEach(synlige) { b in
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Image(systemName: ikon(b.utfall)).foregroundStyle(farge(b.utfall)).imageScale(.small)
                    VStack(alignment: .leading, spacing: 1) {
                        // Hele teksten brytes over flere linjer – aldri kuttet med ellipse
                        Text(b.tekst).foregroundStyle(b.utfall == .ukjent ? .secondary : .primary)
                            .fixedSize(horizontal: false, vertical: true)
                        if !kompakt, let s = b.sitat {
                            Text("«\(s)»").foregroundStyle(.secondary).italic()
                        }
                    }
                }
                .font(.caption)
                .monospacedDigit()
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func ikon(_ u: Bevis.Utfall) -> String {
        switch u {
        case .stemmer: "checkmark.circle.fill"
        case .stemmerIkke: "xmark.circle.fill"
        case .ukjent: "questionmark.circle"
        case .kontekst: "envelope"
        }
    }
    private func farge(_ u: Bevis.Utfall) -> Color {
        switch u {
        case .stemmer: .green
        case .stemmerIkke: .orange
        case .ukjent: .secondary
        case .kontekst: .accentColor
        }
    }
}

/// Et bilag i lista «Andre bilag»: navn, filnavn og bevisene
struct BilagBevisRad: View {
    let d: J
    let vurdering: BilagVurdering
    var valgt = false
    // Felles bilagsrad (Tor 13.12.2026) med bevisene under
    @ObservedObject private var lager = BilagInfoLager.delt
    var body: some View {
        BilagRad(b: BilagVis.fra(d, lager: lager), valgt: valgt) {
            BevisListe(bevis: vurdering.bevis, kompakt: true)
        }
    }
}

/// Linjene et beløp står på, husket per bilagstekst og beløp (se BilagInnhold.alleLinjer)
private enum LinjeHusk {
    private static let las = NSLock()
    private static var lager: [Int: [String]] = [:]
    static func hent(_ n: Int) -> [String]? { las.lock(); defer { las.unlock() }; return lager[n] }
    static func sett(_ n: Int, _ v: [String]) {
        las.lock(); defer { las.unlock() }
        if lager.count > 500 { lager.removeAll() }
        lager[n] = v
    }
}
