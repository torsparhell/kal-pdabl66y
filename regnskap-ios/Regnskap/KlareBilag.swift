import SwiftUI

// Klare bilag (Tor 7.12.2026): «Det mangler kanskje den viktigste knappen: å faktisk føre inn nye kjøp og salg med
// vedlegg fra innboksen … så det ser så lett og friksjonsløst ut at jeg vil bare stupe i det.» Tor valgte skisse A:
// en stor grønn knapp øverst i Superføring med antallet, «Alt er fylt ut. Du bare sveiper» og «Start føringen».
//
// Appen leser hvert bilag i Fiken-innboksen på telefonen (gratis), finner beløp, dato, leverandør og konto, og leter
// etter banklinja på ALLE bankkontoene (kortkjøp ligger på kortkontoen). Et bilag er klart når:
// - beløpet står i bilaget, og nøyaktig én åpen banklinje har samme beløp rett etter kjøpsdatoen,
// - ingen andre bilag gjør krav på den linja, og
// - appen vet hvor det skal føres: et kurs i Nettside Kalender (6864 + viderefakturering til forbundet),
//   eller en konto fra leverandøren eller det Tor har ført før.
// Økta bruker den samme banklinjesiden som resten av appen (aldri samme side to ganger), med bilaget valgt.

/// Det appen fant i bilaget, som banklinjesiden fyller inn
struct KlartForslag: Hashable {
    var konto: String?
    var beskrivelse: String?
    var hvorfor: String
    /// Kursnavnet slik det skrives i Fiken («Listekurs 7.10»), når bilaget hører til et kurs
    var kurs: String?
    var kategori: Kurs.Kategori?
}

struct KlartBilag: Identifiable, Hashable {
    let bilag: Bilag
    let linje: Banklinje
    let bankkonto: Bankkontovalg
    let belop: Double
    let hva: String
    let forslag: KlartForslag
    var id: Int { bilag.document_id }
}

/// Hva som trykkes inn i stien for å starte økta
struct KlareBilagStart: Hashable {
    let bilag: [KlartBilag]
}

@MainActor
final class KlareBilagModell: ObservableObject {
    @Published private(set) var klare: [KlartBilag] = []
    @Published private(set) var leter = false
    @Published private(set) var lest = 0
    @Published private(set) var totalt = 0
    /// Filer som ikke var lest fra før (Tor 21.12.2026: kortet viser bare det som faktisk leses nå)
    @Published private(set) var nye = 0
    @Published private(set) var nyeLest = 0
    /// Bilag som er ført i en økt (tas ut med en gang, før Fiken-innboksen er hentet på nytt)
    private var fort: Set<Int> = []

    /// Ca. 20 sekunder per bilag
    var minutter: Int { max(1, Int((Double(klare.count) * 20 / 60).rounded(.up))) }

    /// Leverandørforslaget per bilag, husket til teksten eller læringen endres (se finn)
    private var forslagHusk: [Int: (avtrykk: Int, f: Forslag)] = [:]

    func fjern(_ id: Int) {
        fort.insert(id)
        withAnimation(.spring) { klare.removeAll { $0.id == id } }
    }

    func finn(store: Store, web: FikenWeb, sm: SuperforingModell, disk: GoogleDisk) async {
        guard !leter, web.innlogget == true else { return }
        leter = true
        defer { leter = false }
        let innboks = store.data.innboks
        totalt = innboks.count
        lest = 0

        // 1. Teksten i hvert bilag (lest på telefonen, huskes per bilag)
        // De lagrede tekstene leses samlet i bakgrunnen (ytelse 2026-12-22-yt-regnskap-13): før ble én fil om gangen lest
        // fra disk på hovedtråden – 159 filer ved hver oppstart og hver endring i innboksen.
        let lagrede = await Task.detached(priority: .utility) { KlareBilagTekst.alle() }.value
        var tekster: [Int: String] = [:]
        var ko: [Bilag] = []
        for b in innboks {
            if let t = lagrede[b.document_id] { tekster[b.document_id] = t; lest += 1 } else { ko.append(b) }
        }
        nye = ko.count
        nyeLest = 0
        var i = 0
        while i < ko.count, !Task.isCancelled {
            let del = Array(ko[i..<min(i + 2, ko.count)])
            i += del.count
            await withTaskGroup(of: (Int, String?).self) { g in
                for b in del { g.addTask { (b.document_id, await KlareBilagTekst.les(b)) } }
                for await (id, t) in g {
                    if let t { tekster[id] = t }
                    lest += 1
                    nyeLest += 1
                }
            }
        }

        // Teksten telefonen har lest sendes til serveren, så den felles koblingen også kan bruke den (0.83).
        // Bare nye eller endrede tekster sendes (huskes som lengde per bilag).
        var sendt = (UserDefaults.standard.dictionary(forKey: "tlf-tekst-sendt-v1") as? [String: Int]) ?? [:]
        let nyeTekster = tekster.filter { sendt[String($0.key)] != $0.value.count }
        // Sendes i biter på høyst ca. 200 000 tegn, ikke alle i ett stort kall (gjennomgang 21.12.2026)
        if !nyeTekster.isEmpty {
            var biter: [[(Int, String)]] = [[]]
            var storrelse = 0
            for (k, v) in nyeTekster {
                let t = String(v.prefix(20000))
                if storrelse + t.count > 200_000, !(biter.last ?? []).isEmpty { biter.append([]); storrelse = 0 }
                biter[biter.count - 1].append((k, t))
                storrelse += t.count
            }
            var noeSendt = false
            for bit in biter where !bit.isEmpty {
                let body: [String: Any] = ["p_tekster": Dictionary(uniqueKeysWithValues: bit.map { (String($0.0), $0.1) })]
                do {
                    _ = try await API.rpc("regnskap_tlf_tekst", body)
                    for (k, _) in bit { sendt[String(k)] = nyeTekster[k]?.count }
                    noeSendt = true
                } catch where erAvbrutt(error) {
                    break
                } catch {
                    // Bakgrunnsarbeid Tor ikke venter på: logges, og tekstene sendes på nytt neste gang
                    API.loggFeil("Supabase regnskap_tlf_tekst feilet: \(norskFeil(error))", sted: "regnskap-klare-bilag")
                    break
                }
            }
            if noeSendt {
                UserDefaults.standard.set(sendt, forKey: "tlf-tekst-sendt-v1")
                await store.last()
            }
        }

        // 2. Alle åpne utbetalinger på alle bankkontoene
        // Linjene forsiden alt har hentet brukes – Fiken spørres bare for kontoer forsiden ikke har linjer fra
        // (gjennomgang 21.12.2026: før ble alle kontoene hentet side for side på nytt)
        if sm.kontoer.isEmpty { await sm.last() }
        var linjer: [(Banklinje, Bankkontovalg)] = []
        for konto in sm.kontoer {
            let kjente = sm.samlet.filter { !$0.ignorert && sm.konto(for: $0)?.id == konto.id }
            if !kjente.isEmpty || sm.ikkeFort[konto.id] == 0 {
                linjer += kjente.map { ($0, konto) }
                continue
            }
            var side = 0, antall = 0
            while side < 20 {
                guard let s = try? await web.get("bank/bkbf/linjer?bankkonto=\(konto.id)&inkluderBehandlet=false&inkluderIgnorert=false&nyesteForst=false&pageNumber=\(side)") else { break }
                let nye = s["data"].a.map(Banklinje.init)
                antall += nye.count
                // Også innbetalinger: returer/refusjoner kobles av serveren (regnskap_kobling, 0.83)
                linjer += nye.filter { !$0.ignorert }.map { ($0, konto) }
                if nye.isEmpty || antall >= (s["totalResults"].i ?? .max) { break }   // ukjent antall: les til en tom side
                side += 1
            }
        }
        // Linjer som alt står under «Godkjenn klare linjer» eller «Før med bilag» telles ikke to ganger
        let andreSteder = Set(sm.samlet.filter { l in
            guard let t = sm.okttype(l) else { return false }
            return t == .klare || t == .bilag
        }.map(\.id))
        linjer.removeAll { andreSteder.contains($0.0.id) }

        // 3. Kursene i Nettside Kalender (som har vært)
        var kurs: [Kurs] = []
        if disk.innlogget {
            let na = Date()
            let fra = Calendar.current.date(byAdding: .month, value: -15, to: na) ?? na
            if let alle = try? await disk.hendelser(fra: fra, til: na) {
                kurs = alle.filter { $0.erKurs && $0.start <= na }.map { Kurs(id: $0.id, tittel: $0.tittel, start: $0.start, slutt: $0.slutt, fraKalender: true) }
                Self.huskKurs(kurs)
                // Hele Nettside Kalender til serveren, så KI-sjekken ser arrangementene (Tor 11.12.2026: «KI må se nettsidekalenderen»)
                Self.lagreNettside(alle)
            }
        }
        // Kalenderen svarte ikke (uten nett, eller Google logget ut): bruk kursene fra forrige gang. Uten dem ble en kvittering
        // fra et kurs klar til føring på leverandørens vanlige konto, uten viderefakturering (feiljakt 2026-12-22-ko-regnskap-41)
        if kurs.isEmpty { kurs = Self.huskedeKurs() }

        // 4. Vurder hvert bilag
        // Leverandørgjenkjenningen (Tolker.forslag, mange mønstre mot hele bilagsteksten) regnes i bakgrunnen og huskes per
        // bilag til teksten eller læringen endres (yt-regnskap-13) – før gikk den for alle bilagene på hovedtråden i hver runde.
        let data = store.data
        var dh = Hasher()
        dh.combine(data.laering?.count ?? 0); dh.combine(data.monstre.count); dh.combine(data.kontakter.count); dh.combine(data.kontoer.count)
        let dataAvtrykk = dh.finalize()
        var alleTekster: [Int: String] = [:]
        var mangler: [(id: Int, tekst: String, avtrykk: Int)] = []
        for b in innboks where !fort.contains(b.document_id) {
            let filtekst = tekster[b.document_id] ?? ""
            // Forklaringen (beløp og dato fra Claude eller Tor) teller også (Tor 10.12.2026: Jernia 799 og Vårruller 700 ble ikke funnet)
            let alt = [b.navn, b.beskrivelse, b.filnavn, b.forklaring, filtekst].compactMap { $0 }.joined(separator: "\n")
            alleTekster[b.document_id] = alt
            var h = Hasher()
            h.combine(alt); h.combine(dataAvtrykk)
            let a = h.finalize()
            if forslagHusk[b.document_id]?.avtrykk != a { mangler.append((b.document_id, alt, a)) }
        }
        if !mangler.isEmpty {
            let liste = mangler
            let regnet = await Task.detached(priority: .utility) {
                liste.map { (id: $0.id, avtrykk: $0.avtrykk, f: Tolker.forslag(tekst: $0.tekst, data: data)) }
            }.value
            for r in regnet { forslagHusk[r.id] = (r.avtrykk, r.f) }
        }
        var kandidater: [KlartBilag] = []
        for b in innboks where !fort.contains(b.document_id) {
            let filtekst = tekster[b.document_id] ?? ""
            let alt = alleTekster[b.document_id] ?? ""
            if let k = Self.vurder(b, tekst: alt, filtekst: filtekst, linjer: linjer, kurs: kurs, store: store,
                                   ferdig: forslagHusk[b.document_id]?.f) { kandidater.append(k) }
        }
        // Samme banklinje for flere bilag: ingen av dem er klare (Tor må se på dem)
        let perLinje = Dictionary(grouping: kandidater, by: \.linje.id)
        let nye = kandidater.filter { perLinje[$0.linje.id]?.count == 1 }
            .sorted { ($0.linje.dato, $0.id) < ($1.linje.dato, $1.id) }
        // Uendret svar legges ikke ut på nytt, så forsiden ikke tegnes om for ingenting (yt-regnskap-13)
        if nye != klare { withAnimation(.spring) { klare = nye } }
        // Fikens bilagssøk, kalenderen o.l. for disse linjene hentes i bakgrunnen nå, så hver side er ferdig
        // når Tor blar gjennom økta (Tor 11.12.2026: «kjør bilagssøk og kalendersjekk i bakgrunnen når appen åpner»)
        BanklinjeForarbeid.delt.forbered(nye.map(\.linje), mottakere: [:], web: web)
    }

    private static let kursFil = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("kurs-kalender-v1.json")
    private static func huskKurs(_ k: [Kurs]) {
        guard !k.isEmpty, let d = try? JSONEncoder().encode(k) else { return }
        try? FileManager.default.createDirectory(at: kursFil.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? d.write(to: kursFil, options: .atomic)
    }
    private static func huskedeKurs() -> [Kurs] {
        guard let d = try? Data(contentsOf: kursFil) else { return [] }
        return (try? JSONDecoder().decode([Kurs].self, from: d)) ?? []
    }

    /// Sender Nettside Kalender til regnskap_nettside_hendelser – høyst hver 6. time
    private static func lagreNettside(_ h: [GoogleDisk.Hendelse]) {
        let nokkel = "nettside-lagret-v1"
        let sist = UserDefaults.standard.double(forKey: nokkel)
        guard Date().timeIntervalSince1970 - sist > 6 * 3600, !h.isEmpty else { return }
        let liste: [[String: String]] = h.map { ["id": $0.id, "tittel": $0.tittel, "start": isoTekst($0.start), "slutt": isoTekst($0.slutt)] }
        Task {
            if (try? await API.rpc("regnskap_nettside_lagre", ["p_hendelser": liste])) != nil {
                UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: nokkel)
            }
        }
    }

    private static func vurder(_ b: Bilag, tekst: String, filtekst: String, linjer: [(Banklinje, Bankkontovalg)],
                               kurs: [Kurs], store: Store, ferdig: Forslag? = nil) -> KlartBilag? {
        // Uten lest filtekst holder et kjent beløp (bilder som ikke er lest ennå, 0.81)
        let f = ferdig ?? Tolker.forslag(tekst: tekst, data: store.data)
        // Serveren har funnet banklinja (regnskap_kobling, én kobling for hele appen – 0.83): den vinner
        if let lid = b.bank_linje, let t = linjer.first(where: { $0.0.id == lid }) {
            if kreditnotaPaUtbetaling(f, t.0) { return nil }
            return forslag(b, f: f, tekst: tekst, linje: t.0, bankkonto: t.1, belop: abs(t.0.kroner), kjopt: nil, store: store,
                           kurs: kurs, mottatt: dag(b.opprettet))
        }
        // Serveren har et svar, men ikke en åpen linje her: banklinja er ført siden sist, står alt under en annen flis,
        // eller bilaget hører til et kjøp som alt er ført. Da gjetter ikke telefonen selv på en annen linje (12.12.2026).
        if b.bank_linje != nil || b.fest_kjop != nil { return nil }
        guard !filtekst.isEmpty || b.belop != nil else { return nil }
        // Beløpet Tor har sjekket med den grønne rammen vinner over det appen leste (0.61)
        guard let belop = b.belop ?? f.belop, belop > 0 else { return nil }
        let mottatt = dag(b.opprettet)
        // Serverens dato (den samme som bilagsraden viser, og som Tor kan rette) vinner over telefonens egen lesing (13.12.2026)
        let kjopt = BilagInfoLager.delt.dato("innboks:\(b.document_id)") ?? f.dato ?? Self.kjopsdato(tekst, mottatt: mottatt)
        let kal = Calendar.current
        // Kortkjøp kommer i banken 0–10 dager etter kjøpet. Uten kjøpsdato: inntil to måneder før bilaget kom.
        let (fra, til): (Date, Date) = {
            if let d = kjopt { return (kal.date(byAdding: .day, value: -3, to: d)!, kal.date(byAdding: .day, value: 10, to: d)!) }
            let m = mottatt ?? Date()
            return (kal.date(byAdding: .day, value: -60, to: m)!, kal.date(byAdding: .day, value: 10, to: m)!)
        }()
        let treff = linjer.filter { l, _ in
            guard let d = dag(l.dato), d >= fra && d <= til else { return false }
            // Mot kronene banken trakk: en kvittering på 119 kr er ikke et kortkjøp på 119 euro (feiljakt 2026-12-22-ko4-regnskap-1)
            if abs(abs(l.kroner) - belop) < 0.01 { return true }
            // Kortkjøp i euro o.l.: samme originalbeløp i banktekst og bilag, og bilaget er i den valutaen
            if let v = l.valutaBelop, abs(v.belop - belop) < 0.01 {
                return Banklinje.valutaTegn(v.kode).contains { filtekst.localizedCaseInsensitiveContains($0) }
            }
            return false
        }
        // Uten serverens kobling: bare utbetalinger (som før)
        guard treff.count == 1, let t = treff.first, t.0.belop < 0, !kreditnotaPaUtbetaling(f, t.0) else { return nil }
        return forslag(b, f: f, tekst: tekst, linje: t.0, bankkonto: t.1, belop: belop, kjopt: kjopt, store: store, kurs: kurs, mottatt: mottatt)
    }

    /// En kreditnota er penger tilbake. Har den samme beløp som en utbetaling fra dagene rundt, ble den foreslått ført på den
    /// betalingen som et vanlig kjøp, uten at det sto at det var en kreditnota (kontroll 26.12.2026). Da er bilaget ikke klart:
    /// det blir liggende i innboksen, og siden for å bokføre det har advarselen. Penger inn (retur) virker som før.
    nonisolated static func kreditnotaPaUtbetaling(_ f: Forslag, _ linje: Banklinje) -> Bool { f.kreditnota && linje.belop < 0 }

    /// Hva bilaget skal føres som, når banklinja er funnet. Returer (penger inn) føres på samme kostnadskonto
    /// som kjøpet, så den blir kreditert (Tor 10.12.2026: Kjell & Co retur 599).
    private static func forslag(_ b: Bilag, f: Forslag, tekst: String, linje: Banklinje, bankkonto: Bankkontovalg,
                                belop: Double, kjopt: Date?, store: Store, kurs: [Kurs], mottatt: Date?) -> KlartBilag? {

        // Kurs først: kvitteringer fra kursdagene føres på 6864 og viderefaktureres
        if let (k, grunn) = KursBilagFinner.beste(tekst, mottatt: kjopt ?? mottatt, kurs: kurs) {
            let kt = Self.kursnavn(k)
            let kat = Kurs.kategori(tekst: tekst, leverandor: f.leverandornavn ?? "")
            let hva = kat == .annet || kat == .lokale ? kt : "\(kt) \(kat.rawValue.lowercased())"
            return KlartBilag(bilag: b, linje: linje, bankkonto: bankkonto, belop: belop, hva: hva,
                              forslag: KlartForslag(konto: "6864", beskrivelse: hva, hvorfor: "\(kt): \(grunn.prefix(1).lowercased() + String(grunn.dropFirst()))",
                                                    kurs: kt, kategori: kat))
        }
        // Så KI-sjekkens forslag (Tor 11.12.2026: Klassekampen på 7710 – «Tror du vi spiser avispapir?»)
        if let ki = KIKonto.delt.forslag(for: linje, store: store), !("3000"..."3999").contains(ki.konto) {
            return KlartBilag(bilag: b, linje: linje, bankkonto: bankkonto, belop: belop,
                              hva: f.leverandornavn ?? linje.mottaker ?? b.tittel,
                              forslag: KlartForslag(konto: ki.konto, beskrivelse: ki.beskrivelse ?? f.tekst,
                                                    hvorfor: "KI-sjekken: " + (ki.hvorfor ?? "\(ki.konto) passer for dette kjøpet")))
        }
        // Ellers: leverandøren eller det Tor har ført før
        let nokler = Store.laeringsnokler(orgnr: nil, navn: f.leverandornavn ?? linje.mottaker, tekster: [f.tekst, b.beskrivelse])
        let erKostnad: (String) -> Bool = { !("3000"..."3999").contains($0) }
        if let l = store.laertKonto(nokler, tillatt: erKostnad), store.konto(l.konto) != nil {
            return KlartBilag(bilag: b, linje: linje, bankkonto: bankkonto, belop: belop,
                              hva: f.leverandornavn ?? linje.mottaker ?? b.tittel,
                              forslag: KlartForslag(konto: l.konto, beskrivelse: l.tekst ?? f.tekst, hvorfor: l.hvorfor))
        }
        if let k = f.konto, erKostnad(k), store.konto(k) != nil, f.sikkerhet >= 0.6 {
            return KlartBilag(bilag: b, linje: linje, bankkonto: bankkonto, belop: belop,
                              hva: f.leverandornavn ?? b.tittel,
                              forslag: KlartForslag(konto: k, beskrivelse: f.tekst, hvorfor: "Pleier å føres slik for \(f.leverandornavn ?? "leverandøren")"))
        }
        return nil
    }

    /// Kursnavnet slik det skrives i Fiken: kurstittelen og første kursdag («Listekurs 7.10»)
    static func kursnavn(_ k: Kurs) -> String {
        let c = Calendar.current.dateComponents([.day, .month], from: k.start)
        let tittel = k.tittel.trimmingCharacters(in: .whitespaces)
        return "\(tittel) \(c.day ?? 0).\(c.month ?? 0)"
    }

    /// Kjøpsdatoen i kvitteringen: den siste datoen som ikke er etter at bilaget kom (og høyst fire måneder før)
    private static func kjopsdato(_ tekst: String, mottatt: Date?) -> Date? {
        let kal = Calendar.current
        let m = mottatt ?? Date()
        let senest = kal.date(byAdding: .day, value: 1, to: m)!
        let tidligst = kal.date(byAdding: .month, value: -4, to: m)!
        return KursBilagFinner.datoer(i: tekst).compactMap { y, mo, d -> Date? in
            guard let y else { return nil }
            return kal.date(from: DateComponents(year: y, month: mo, day: d))
        }
        .filter { $0 >= tidligst && $0 <= senest }
        .max()
    }
}

/// Teksten i Fiken-innboksens bilag, lest på telefonen og husket på disk (brukes også av kurssiden)
enum KlareBilagTekst {
    /// Samme mappe som BilagTekstLager, som lager den når noe skrives (yt-regnskap-12: ikke createDirectory ved hvert oppslag)
    private static let mappe: URL = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("klarebilag-tekst-v1", isDirectory: true)

    static func lagret(_ id: Int) -> String? {
        try? String(contentsOf: mappe.appendingPathComponent("\(id).txt"), encoding: .utf8)
    }

    static func alle() -> [Int: String] {
        let filer = (try? FileManager.default.contentsOfDirectory(at: mappe, includingPropertiesForKeys: nil)) ?? []
        var ut: [Int: String] = [:]
        for f in filer {
            guard let id = Int(f.deletingPathExtension().lastPathComponent),
                  let t = try? String(contentsOf: f, encoding: .utf8) else { continue }
            ut[id] = t
        }
        return ut
    }

    /// Henter bilaget og leser teksten (felles lager, som føringssiden og bakgrunnslesingen bruker)
    static func les(_ b: Bilag) async -> String? {
        await BilagTekstLager.les(bilag: b.document_id)
    }
}

// MARK: Den store grønne knappen (skisse A)

// MARK: Økta – ett bilag om gangen, på banklinjesiden

struct KlareBilagOkt: View {
    /// Med tastaturet oppe viker «Hopp over» for Registrer i søylen (Tor 7.12.2026)
    @ObservedObject var tastatur = TastaturVakt.felles
    let start: KlareBilagStart
    var fortsett: (OktStart?) -> Void

    @EnvironmentObject var kb: KlareBilagModell
    @EnvironmentObject var m: SuperforingModell
    @Environment(\.accessibilityReduceMotion) var redusert
    @Environment(\.horizontalSizeClass) var bredde

    @State private var i = 0
    @State private var fort = 0
    @State private var hoppet = 0
    @State private var startMaaned: String?
    @State private var ferdigVist = false

    private var alle: [KlartBilag] { start.bilag }
    private var naa: KlartBilag? { i < alle.count ? alle[i] : nil }

    var body: some View {
        if bredde == .regular, naa != nil {
            HStack(spacing: 0) {
                liste.frame(maxWidth: .infinity)
                Divider()
                side.frame(maxWidth: .infinity)
            }
        } else {
            side
        }
    }

    /// Indre skjerm: bilagene i økta til venstre (trykk hopper dit)
    private var liste: some View {
        List {
            Section("Klare bilag") {
                ForEach(Array(alle.enumerated()), id: \.element.id) { n, b in
                    Button { withAnimation(.snappy) { i = n } } label: {
                        // Felles bilagsrad (Tor 13.12.2026), med banklinja den kobles mot under
                        BilagRad(b: BilagVis.fra(b.bilag)) {
                            Label("\(datoTekst(b.linje.dato)) · \(b.bankkonto.navn)", systemImage: "building.columns")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                    .foregroundStyle(.primary)
                    .listRowBackground(n == i ? Color(.systemGray4) : nil)
                }
            }
        }
    }

    private var side: some View {
        Group {
            if let b = naa {
                BanklinjeView(linje: b.linje,
                              okt: OktKobling(tittel: "\(i + 1) av \(alle.count)", direkte: true) { pts in
                                  if pts != nil {
                                      fort += 1
                                      kb.fjern(b.id)
                                      withAnimation(redusert ? .default : .spring(response: 0.35, dampingFraction: 0.6)) { ferdigVist = true }
                                      Task {
                                          try? await Task.sleep(for: .seconds(1.1))
                                          withAnimation { ferdigVist = false }
                                      }
                                  } else {
                                      hoppet += 1
                                  }
                                  neste()
                              },
                              bankkonto: b.bankkonto, forvalgtBilag: b.bilag.document_id, forslag: b.forslag)
                    .id(b.id)
                    .navigationSubtitle("Klare bilag · \(fort) ført")
                    .toolbar {
                        if !tastatur.oppe {
                            ToolbarItem(placement: .soyleBunn) {
                                Button("Hopp over", systemImage: "forward") { hoppet += 1; neste() }
                            }
                        }
                    }
            } else {
                OktFerdig(type: .bilag, fort: fort, hoppet: hoppet, startMaaned: startMaaned, fortsett: fortsett)
            }
        }
        .overlay(alignment: .top) {
            if ferdigVist {
                Label("Ført", systemImage: "checkmark")
                    .font(.headline)
                    .foregroundStyle(.green)
                    .padding(.horizontal, 14).padding(.vertical, 6)
                    .background(.regularMaterial, in: Capsule())
                    .transition(redusert ? .opacity : .move(edge: .top).combined(with: .opacity))
                    .padding(.top, 8)
            }
        }
        .skjulFaner()
        .sensoryFeedback(.success, trigger: fort)
        .sensoryFeedback(.impact(weight: .light), trigger: hoppet)
        .onAppear { if startMaaned == nil { startMaaned = m.eldsteMaaned } }
    }

    private func neste() {
        withAnimation(redusert ? .default : .snappy) { i += 1 }
    }
}
