import Foundation

/// Datoer fra Supabase (timestamptz) – med og uten brøkdelssekunder.
enum Dato {
    private static let medBrok: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]; return f
    }()
    private static let utenBrok = ISO8601DateFormatter()
    /// Faste formatere (feiljakt 2026-12-22-yt-mote-2): før ble en ny DateFormatter laget for hver rad og hver tegning.
    /// Bare til lesing fra hovedtråden; formatet endres aldri etter at de er laget.
    static func formater(_ format: String, norsk: Bool = true) -> DateFormatter {
        let f = DateFormatter(); if norsk { f.locale = Locale(identifier: "nb_NO") }; f.dateFormat = format; return f
    }
    static let fUkedagDatoArKl = formater("EEEE d. MMMM yyyy 'kl.' HH:mm")
    static let fUkedagDatoAr = formater("EEEE d. MMMM yyyy")
    static let fUkedagDato = formater("EEEE d. MMMM")
    static let fUkedag = formater("EEEE")
    static let fDagManed = formater("d. MMMM")
    static let fDag = formater("d.")
    static let fKlokkeNorsk = formater("HH:mm")
    /// Klokkeslett uten fast språk (som før i Magasin og designvisningene)
    static let fKlokke = formater("HH:mm", norsk: false)
    /// Hver tekst tolkes én gang (feiljakt 2026-12-22-yt-mote-7): datoene leses inne i sortering og filtrering,
    /// flere tusen ganger for hver tegning av møtelista. NSCache tåler flere tråder og tømmer seg selv.
    private static let lest: NSCache<NSString, NSDate> = { let c = NSCache<NSString, NSDate>(); c.countLimit = 2000; return c }()
    static func les(_ s: String?) -> Date? {
        guard let s, !s.isEmpty else { return nil }
        if let d = lest.object(forKey: s as NSString) { return d as Date }
        guard let d = medBrok.date(from: s) ?? utenBrok.date(from: s) else { return nil }
        lest.setObject(d as NSDate, forKey: s as NSString)
        return d
    }
    static func skriv(_ d: Date) -> String { utenBrok.string(from: d) }

    static func kort(_ d: Date?) -> String {
        guard let d else { return "Uten dato" }
        return d.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).year().locale(Locale(identifier: "nb_NO")))
    }
    static func medTid(_ d: Date?) -> String {
        guard let d else { return "Uten dato" }
        return fUkedagDatoArKl.string(from: d).capitalizedFirst
    }
    /// Heldagsmøter: «Mandag 15. februar 2027», uten klokkeslett
    static func utenTid(_ d: Date?) -> String {
        guard let d else { return "Uten dato" }
        return fUkedagDatoAr.string(from: d).capitalizedFirst
    }
    static func relativ(_ d: Date?) -> String {
        guard let d else { return "" }
        let dager = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: .now),
                                                    to: Calendar.current.startOfDay(for: d)).day ?? 0
        switch dager {
        case 0: return "I dag"
        case 1: return "I morgen"
        case 2...6: return "Om \(dager) dager"
        default: return ""
        }
    }
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

struct Mote: Codable, Identifiable, Hashable {
    let id: String
    var tittel: String
    var organ: String
    var nummer: String?
    var start: String?
    var slutt: String?
    var sted: String?
    var status: String
    var sammendrag: String?
    var mine_notater: String
    var forberedt: Bool
    var kilde: String?
    /// Programmet (tidsplan) for møtet, vises som tidsinndelt saksliste til møtet er over (Tor 2.12.2026)
    var tidsplan: [Programpunkt]?
    /// Hovedpunktene Claude lager av mine_notater (Tor 10.12.2026, edge mote-notatpunkter)
    var notat_punkter: NotatPunkter? = nil
    /// Satt når Tor har arkivert møtet (skisse 7, 12.12.2026). Møtet er da ute av møtelista, men alt innholdet er
    /// beholdt og gir fortsatt treff i søk. nil = ikke arkivert.
    var arkivert: String? = nil
    var erArkivert: Bool { arkivert != nil }
    /// Heldagsmøte uten klokkeslett (feiljakt b29-10, Tor 12.12.2026). Før var «kl. 12:00» et tegn på heldag, så et
    /// møte som faktisk startet kl. 12 mistet klokkeslettet. nil (eldre mellomlager) = ikke heldag.
    var heldag: Bool? = nil
    var erHeldag: Bool { heldag ?? false }
    /// «Mandag 15. februar 2027 kl. 12:00», eller bare datoen for heldagsmøter
    var tidLang: String { erHeldag ? Dato.utenTid(startDato) : Dato.medTid(startDato) }

    var startDato: Date? { Dato.les(start) }
    var sluttDato: Date? { Dato.les(slutt) }

    /// Møtet pågår nå: fra 30 min før start til slutt (eller 3 timer etter start uten slutt). Gjelder også natta mellom to møtedager.
    func pagar(naa: Date = Date()) -> Bool {
        guard status == "kommende", let s = startDato else { return false }
        // Heldagsmøte (lagret kl. 12) uten slutt og program pågår hele dagen, ikke bare 11:30–15:00
        if erHeldag, sluttDato == nil, programSlutt == nil { return Calendar.current.isDate(naa, inSameDayAs: s) }
        // Et sluttidspunkt før start er en rest fra den gamle datoen til et flyttet møte (kontroll 2026-12-22-ko-mote-8)
        let slutt = [sluttDato, programSlutt].compactMap { $0 }.first { $0 >= s } ?? s.addingTimeInterval(3 * 3600)
        return naa >= s.addingTimeInterval(-30 * 60) && naa <= slutt
    }
    private var programSlutt: Date? { tidsplan?.compactMap { Dato.les($0.tid) }.max() }

    /// Hva som skjer nå og neste, ut fra programmet: («Nå: …», «Neste 14:30: …» / «Fortsetter torsdag kl. 09:00»)
    func naaOgNeste(naa: Date = Date()) -> (naa: String?, neste: String?) {
        let kl: (Date) -> String = { d in Dato.fKlokkeNorsk.string(from: d) }
        let punkter = (tidsplan ?? []).compactMap { p in Dato.les(p.tid).map { (p, $0) } }.sorted { $0.1 < $1.1 }
        guard !punkter.isEmpty else {
            if let s = startDato, s > naa { return (nil, erHeldag ? "Hele dagen" : "Starter kl. \(kl(s))") }
            return ("Pågår", nil)
        }
        let kal = Calendar.current
        let forrige = punkter.last { $0.1 <= naa }
        let neste = punkter.first { $0.1 > naa }
        let dag: (Date) -> String = { d in kal.isDateInToday(d) ? "i dag" : kal.isDateInTomorrow(d) ? "i morgen" : Dato.fUkedag.string(from: d) }
        guard let fo = forrige else {
            return (nil, neste.map { "Starter \(dag($0.1)) kl. \(kl($0.1)): \($0.0.tekst)" })
        }
        // Mellom to møtedager: dagen er slutt (eller vi er på en ny dato), og neste punkt er en annen dag
        if let ne = neste, !kal.isDate(ne.1, inSameDayAs: fo.1) {
            let tekst = !kal.isDate(fo.1, inSameDayAs: naa) ? "Pause til neste møtedag" : fo.0.type == "slutt" ? "Ferdig for i dag" : "Nå: \(fo.0.tekst)"
            return (tekst,
                    "Fortsetter \(dag(ne.1)) kl. \(kl(ne.1)): \(ne.0.tekst)")
        }
        return ("Nå: \(fo.0.tekst)", neste.map { "Neste \(kl($0.1)): \($0.0.tekst)" })
    }

    /// Programmet delt i dager, bare så lenge møtet ikke er over
    func programDager(naa: Date = Date()) -> [Programdag] {
        guard let plan = tidsplan, !plan.isEmpty, status != "avholdt" else { return [] }
        let punkter = plan.compactMap { p in Dato.les(p.tid).map { (p, $0) } }.sorted { $0.1 < $1.1 }
        guard let siste = punkter.last?.1 else { return [] }
        let over = max(siste, sluttDato ?? siste).addingTimeInterval(30 * 60)
        if naa > over { return [] }
        let kal = Calendar.current
        var dager: [Programdag] = []
        for (p, d) in punkter {
            if let i = dager.firstIndex(where: { kal.isDate($0.dato, inSameDayAs: d) }) { dager[i].punkter.append(.init(punkt: p, tid: d)) }
            else { dager.append(Programdag(nr: dager.count + 1, dato: d, punkter: [.init(punkt: p, tid: d)])) }
        }
        // Punktet som pågår nå
        if let naaIdx = punkter.lastIndex(where: { $0.1 <= naa }) {
            let naaTid = punkter[naaIdx].1
            for i in dager.indices { for j in dager[i].punkter.indices where dager[i].punkter[j].tid == naaTid { dager[i].punkter[j].naa = true } }
        }
        return dager
    }
    var erKommende: Bool {
        // Heldagsmøte er kommende til dagen er over (før falt det til «Tidligere» kl. 18)
        if erHeldag, let s = startDato {
            return status == "kommende" && Calendar.current.startOfDay(for: s).addingTimeInterval(86400) > Date()
        }
        return status == "kommende" && (startDato ?? .distantFuture) > Date().addingTimeInterval(-6 * 3600)
    }
    /// Utsatt på ubestemt tid – venter på ny dato (Tor 6.12.2026). Vises øverst i møtelista, ikke på den gamle datoen.
    var erUtsatt: Bool { status == "utsatt" }
    var organKort: String { organ.components(separatedBy: ",").first ?? organ }
    var kategori: Organkategori { Organkategori(organ: organ) }
    /// Lenke til kilden (Gmail/Drive), bare når det er en ekte nettadresse.
    var kildeURL: URL? { kilde.flatMap(URL.init(string:)).flatMap { $0.scheme?.hasPrefix("http") == true ? $0 : nil } }
}

/// Hovedpunkter fra notatene (Tor 10.12.2026): punktene, og notatet de ble laget av (så appen ser om de er utdaterte)
struct NotatPunkter: Codable, Hashable {
    struct Punkt: Codable, Hashable { var tekst: String; var sak: String? }
    var punkter: [Punkt]
    var fra: String?
    var laget: String?
}

struct Programpunkt: Codable, Hashable {
    var tid: String
    var tekst: String
    /// sak | pause | maltid | slutt
    var type: String?
    /// Nummeret på sakene i sakslista dette punktet gjelder
    var saker: [String]?

    var symbol: String {
        switch type {
        case "pause": "cup.and.saucer"
        case "maltid": "fork.knife"
        case "slutt": "moon"
        default: "doc.text"
        }
    }
    var erSak: Bool { (type ?? "sak") == "sak" }
}

/// Sakslista flettet med programmet: sakene i den rekkefølgen og på de tidene de behandles, med pauser og måltider imellom (Tor 3.12.2026)
struct FlettLinje: Identifiable, Hashable {
    enum Art: Hashable { case sak, fortsetter, pause }
    let id: String
    let art: Art
    let sak: Sak?
    let klokke: String?   // bare på første rad i et tidspunkt
    let tekst: String
    let symbol: String
    let naa: Bool
}
struct FlettDag: Identifiable, Hashable {
    let id: Int
    let tittel: String
    let linjer: [FlettLinje]
}

extension Mote {
    /// Dagene med sakene på plass i tidsplanen, og sakene som ikke står i programmet
    func flettet(med saker: [Sak], naa: Date = Date()) -> (dager: [FlettDag], resten: [Sak]) {
        let dager = programDager(naa: naa)
        guard !dager.isEmpty else { return ([], saker) }
        var sett = Set<String>()
        var ut: [FlettDag] = []
        for d in dager {
            var linjer: [FlettLinje] = []
            for l in d.punkter {
                let linket = (l.punkt.saker ?? []).compactMap { k in saker.first { $0.erPunktnokkel(k) } }
                if !l.punkt.erSak || linket.isEmpty {
                    linjer.append(FlettLinje(id: l.id, art: .pause, sak: nil, klokke: l.klokke, tekst: l.punkt.tekst, symbol: l.punkt.symbol, naa: l.naa))
                    continue
                }
                for (i, sak) in linket.enumerated() {
                    let forste = !sett.contains(sak.id)
                    sett.insert(sak.id)
                    linjer.append(FlettLinje(id: l.id + sak.id, art: forste ? .sak : .fortsetter, sak: sak,
                                             klokke: i == 0 ? l.klokke : nil, tekst: l.punkt.tekst, symbol: "arrow.turn.down.right", naa: l.naa && i == 0))
                }
            }
            let start = d.punkter.first?.klokke ?? ""
            ut.append(FlettDag(id: d.nr, tittel: d.tittel + (start.isEmpty ? "" : " · start \(start)"), linjer: linjer))
        }
        return (ut, saker.filter { !sett.contains($0.id) })
    }
}

struct Programdag: Identifiable, Hashable {
    struct Linje: Identifiable, Hashable {
        let punkt: Programpunkt
        let tid: Date
        var naa = false
        var id: String { punkt.tid + punkt.tekst }
        var klokke: String { let k = Calendar.current.dateComponents([.hour, .minute], from: tid); return String(format: "%02d:%02d", k.hour ?? 0, k.minute ?? 0) }
    }
    let nr: Int
    let dato: Date
    var punkter: [Linje]
    var id: Int { nr }
    var tittel: String {
        return "Dag \(nr) · " + Dato.fUkedagDato.string(from: dato)
    }
}

struct Endring: Codable, Hashable {
    var dato: String?
    var hva: String?
    var dokument_id: String?
}

struct Sak: Codable, Identifiable, Hashable {
    let id: String
    let mote_id: String
    var nr: String?
    var rekkefolge: Int
    var tittel: String
    var type: String
    var tekst_md: String
    var forslag: String?
    var sammendrag: String?
    var vedtak: String?
    var utfall: String?
    var status: String
    var endringer: [Endring]
    var mitt_standpunkt: String?
    var mine_notater: String
    var lest: Bool
    /// Saken i et tidligere møte som denne fortsetter (utsatt eller sendt videre)
    var fra_sak: String?
    /// Kort referat fra opptaket (Tor 9.12.2026), lages av Edge-funksjonen mote-sakreferat
    var referat: SakReferat?
    /// Hvem mener hva: forslagene gruppert på tema med innstilling (Tor 10.12.2026), lages av Claude
    var oversikt: [OversiktTema]?
    /// Når raden sist ble endret på serveren (settes av databasen). Sammenlignes i Store.oppfriskAlt, så bare møter
    /// der noe er endret hentes med full tekst (feiljakt 2026-12-22-yt-mote-4).
    var oppdatert: String?

    static let kolonner = "id,mote_id,nr,rekkefolge,tittel,type,tekst_md,forslag,sammendrag,vedtak,utfall,status,endringer,mitt_standpunkt,mine_notater,lest,fra_sak,referat,oversikt,oppdatert"

    var skalVedtas: Bool { type == "vedtak" || type == "valg" }
    /// Saken er avgjort i møtet (vedtak i referatet/protokollen).
    var vedtatt: Bool { vedtak.map { !$0.trimmingCharacters(in: .whitespaces).isEmpty } ?? false }
    var tittelMedNr: String { [nr.map { "Sak \($0)" }, tittel].compactMap { $0 }.joined(separator: ": ") }
    /// Det programmet lagrer for saken: nummeret, eller sak-id når saken ikke har nummer (feiljakt b30-10)
    var punktnokkel: String { nr ?? id }
    /// Viser en lagret programnøkkel til denne saken (nummer eller sak-id)?
    func erPunktnokkel(_ k: String) -> Bool { k == id || (nr != nil && k == nr) }
}

/// Kort referat av en sak fra opptaket: 3–5 punkter med tidspunktet i opptaket (Tor 9.12.2026)
struct SakReferat: Codable, Hashable {
    struct Punkt: Codable, Hashable { var t: Double; var tekst: String }
    var opptak_id: String?
    var overskrift: String?
    var punkter: [Punkt]
    /// Referatene fra de andre opptakene av samme sak, nyeste først. Feltene over er siste opptak (22.12.2026: før
    /// erstattet referatet fra et nytt opptak det forrige).
    var tidligere: [SakReferat]? = nil
}

extension Sak {
    /// Referatet fra hvert opptak av saken, nyeste først
    var referater: [SakReferat] {
        guard let r = referat else { return [] }
        return ([r] + (r.tidligere ?? [])).filter { !$0.punkter.isEmpty }
    }
    /// Referatet som hører til opptaket
    func referat(fra o: Opptak) -> SakReferat? { referater.first { $0.opptak_id == nil || $0.opptak_id == o.id } }
}

/// Ett møte i saksgangen til en sak som er utsatt eller sendt videre (Tor 3.12.2026)
struct Gangsteg: Codable, Identifiable, Hashable {
    let sak_id: String
    let mote_id: String
    let mote_tittel: String
    let mote_start: String?
    let nr: String?
    let tittel: String
    let vedtak: String?
    let utfall: String?
    let status: String
    var id: String { sak_id }
    var dato: String { Dato.les(mote_start)?.formatted(.dateTime.day().month(.wide).year()) ?? "" }
}

/// Standpunktene Tor kan ta på forhånd.
enum Standpunkt: String, CaseIterable, Identifiable {
    case for_ = "for", mot, endring, usikker, avstar = "avstår"
    var id: String { rawValue }
    var navn: String {
        switch self {
        case .for_: "For forslaget"
        case .mot: "Mot forslaget"
        case .endring: "Vil foreslå endring"
        case .usikker: "Usikker"
        case .avstar: "Avstår"
        }
    }
    var kort: String {
        switch self {
        case .for_: "For"
        case .mot: "Mot"
        case .endring: "Endring"
        case .usikker: "Usikker"
        case .avstar: "Avstår"
        }
    }
    var symbol: String {
        switch self {
        case .for_: "hand.thumbsup.fill"
        case .mot: "hand.thumbsdown.fill"
        case .endring: "pencil.circle.fill"
        case .usikker: "questionmark.circle.fill"
        case .avstar: "minus.circle.fill"
        }
    }
}

struct Dokument: Codable, Identifiable, Hashable {
    let id: String
    var mote_id: String?
    var sak_id: String?
    var filnavn: String
    var mime: String?
    var sti: String?
    var rolle: String
    var kilde: String?
    var avsender: String?
    var mottatt: String
    var sammendrag: String?
    var status: String
    var feil: String?

    static let kolonner = "id,mote_id,sak_id,filnavn,mime,sti,rolle,kilde,avsender,mottatt,sammendrag,status,feil"

    var rolleNavn: String {
        switch rolle {
        case "innkalling": "Innkalling"
        case "saksliste": "Saksliste"
        case "sakspapir": "Sakspapir"
        case "vedlegg": "Vedlegg"
        case "tillegg": "Tilleggspapir"
        case "endring": "Endring"
        case "protokoll": "Protokoll"
        case "eget": "Lagt til av deg"
        default: "Dokument"
        }
    }
    var symbol: String {
        let n = filnavn.lowercased()
        if (mime ?? "").contains("pdf") || n.hasSuffix(".pdf") { return "doc.richtext" }
        if (mime ?? "").contains("google-apps") { return "doc.text" }
        if n.hasSuffix(".docx") || n.hasSuffix(".doc") { return "doc.text.fill" }
        return "doc"
    }
}

struct Samtale: Codable, Identifiable, Hashable {
    let id: String
    var mote_id: String?
    var sak_id: String?
    var tema: String? = nil
    var sporsmal: String
    var svar: String?
    var opprettet: String
}

struct Sokestreff: Codable, Identifiable, Hashable {
    var sak_id: String
    var mote_id: String
    var nr: String?
    var tittel: String
    var vedtak: String?
    var mote_tittel: String
    var start: String?
    var utdrag: String?
    var id: String { sak_id }
}

/// Treff i resten av søket (skisse 12, 12.12.2026): møter, mine notater, dokumenter og opptak/referat.
/// Kommer fra SQL-funksjonen mote_sok_mer. Sakene kommer som før fra mote_sok (Sokestreff).
struct SokMer: Codable, Identifiable, Hashable {
    /// mote | notat | dokument | opptak
    var art: String
    /// Raden treffet gjelder: møtet, saken (eller møtet) notatet står i, dokumentet eller opptaket
    var rad_id: String
    var mote_id: String?
    var sak_id: String?
    var tittel: String
    var mote_tittel: String?
    var nr: String?
    var start: String?
    var utdrag: String?
    var arkivert: String?
    /// Bare for dokumenter: raden slik dokumentlistene bruker den, så originalen åpnes med samme knapp
    var dok: Dokument?
    var id: String { art + rad_id }
}

/// Sak med møtet den hører til (for «Ta stilling»).
struct SakMedMote: Codable, Identifiable, Hashable {
    let id: String
    let mote_id: String
    var nr: String?
    var tittel: String
    var type: String
    var forslag: String?
    var sammendrag: String?
    var status: String
    var mitt_standpunkt: String?
    var mote_moter: MoteKort

    struct MoteKort: Codable, Hashable {
        var tittel: String
        var start: String?
        var status: String
    }
}

/// Hovedkategoriene i møtefilteret.
enum Organkategori: String, CaseIterable, Identifiable {
    case nlf = "NLF", lo = "LO", sv = "SV", annet = "Annet"
    var id: String { rawValue }
    var navn: String {
        switch self {
        case .nlf: "NLF og Osloforeningen"
        case .lo: "LO"
        case .sv: "SV"
        case .annet: "Annet"
        }
    }
    init(organ: String) {
        let o = organ.lowercased()
        let ord = Set(o.components(separatedBy: CharacterSet.alphanumerics.inverted))
        if ord.contains("sv") { self = .sv }
        else if ord.contains("lo") { self = .lo }
        else if o.contains("nlf") || o.contains("osloforeningen") || o.contains("forbundet") { self = .nlf }
        else { self = .annet }
    }
}
