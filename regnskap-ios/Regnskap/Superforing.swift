import SwiftUI
import Combine

/// Det ene trykket som fører en klar linje
enum Klarhandling: Hashable {
    /// «Legg til»: koble linjen til registrerte posteringslinjer
    case leggTil(ider: [Int])
    /// Registrer betaling av et kjøp som allerede er ført
    case betaling(handelId: Int, rest: Double, antallBetalinger: Int)
}

/// Hva appen mener om en linje, ut fra Fikens forslag
enum Linjestatus {
    case henter
    /// Fiken har funnet et registrert kjøp med samme beløp (og dato/leverandør): bare ett trykk
    case klar(navn: String, handling: Klarhandling)
    /// Fiken foreslår et registrert kjøp, men noe avviker – se over først
    case kobleSjekk(navn: String, ider: [Int], hvorfor: String)
    /// Fiken har funnet bilaget i innboksen
    case bilag(dokument: J, hvorfor: String)
    /// Betaling av et kjøp som allerede er registrert, men noe avviker
    case betaling(navn: String, handling: Klarhandling, hvorfor: String)
    /// Ingen forslag – trenger Tor
    case trenger

    var erKlar: Bool { if case .klar = self { return true }; return false }
    var harBilag: Bool { if case .bilag = self { return true }; return false }
    var erBetaling: Bool { if case .betaling = self { return true }; return false }

    /// `bilagsdato`: datoen bilagsraden viser (serverens, eller rettet av Tor) når den er kjent – ellers brukes Fikens
    static func fra(_ d: J, linje: Banklinje, bilagsdato: String? = nil) -> Linjestatus {
        let a = d["aktivtForslag"]
        switch a["_t"].s ?? "" {
        case "forslagTilEksisterendePosteringslinje":
            let e = a["eksisterendePosteringslinjeForslag"]
            let ider = e["bkbfPosteringLinjer"].a.compactMap { $0["id"].i }
            let navn = e["evtKontakt"]["navn"].s ?? d["motpartInfo"]["tekst"].s ?? "registrert kjøp"
            // Kronene banken trakk, ikke valutabeløpet: alt er ført i kroner (feiljakt 2026-12-22-ko-regnskap-48)
            let likBelop = abs((e["sumLinjer"].d ?? 0) - linje.kroner) < 0.005
            let likDato = a["datoTreff"].s == "PERFEKT_LIKHET"
            if likBelop && likDato && !ider.isEmpty { return .klar(navn: navn, handling: .leggTil(ider: ider)) }
            return .kobleSjekk(navn: navn, ider: ider, hvorfor: likBelop ? "Annen dato" : "Annet beløp")
        case "nyBetalingForNyHandel" where a["innboksDel"].finnes:
            let dato = datoforklaring(a["datoSammenligning"], linje: linje, hva: a["innboksDel"]["tittel"]["objektet"].s ?? "bilaget", dato: bilagsdato)
            let f = [a["belopSammenligning"]["kortForklaring"].s, dato].compactMap { $0 }.joined(separator: " · ")
            return .bilag(dokument: a["innboksDel"]["dokument"], hvorfor: f)
        case "nyBetalingTilEksisterendeHandel":
            let h = a["handel"]
            guard let id = h["id"].i else { return .trenger }
            let navn = a["motpartSammenligning"]["forslagMotpart"]["tekst"].s ?? d["motpartInfo"]["tekst"].s ?? "registrert kjøp"
            let handling = Klarhandling.betaling(handelId: id, rest: h["restbelopNok"].d ?? 0,
                                                 antallBetalinger: h["ikkeAnnullerteBetalingerMotSammeKonto"].a.count)
            let belopOk = a["belopSammenligning"]["treff"].s == "PERFEKT_LIKHET" && abs((h["restbelopNok"].d ?? 0) - abs(linje.kroner)) < 0.005
            let motpartOk = (a["motpartSammenligning"]["treff"].s ?? "").hasPrefix("PERFEKT")
            if belopOk && motpartOk { return .klar(navn: navn, handling: handling) }
            let hvorfor = [a["belopSammenligning"]["kortForklaring"].s, a["motpartSammenligning"]["kortForklaring"].s,
                           datoforklaring(a["datoSammenligning"], linje: linje, hva: "kjøpet")].compactMap { $0 }.joined(separator: " · ")
            return .betaling(navn: navn, handling: handling, hvorfor: hvorfor)
        default:
            return .trenger
        }
    }

    /// Fikens egen tekst har retningen feil vei («21 dager før dato i kvittering» når kvitteringen er 21 dager ELDRE enn
    /// banklinja). Her regnes den ut fra de to datoene (Tor 22.12.2026). Uten dato: Fikens tekst som den er.
    static func datoforklaring(_ s: J, linje: Banklinje, hva: String, dato: String? = nil) -> String? {
        guard let iso = dato ?? s["dato"].s, let a = dag(iso), let b = dag(linje.dato) else { return s["kortForklaring"].s }
        let n = Int((a.timeIntervalSince(b) / 86_400).rounded())
        if n == 0 { return "samme dato" }
        return "\(hva) er fra \(kortDato(iso)), \(abs(n)) \(abs(n) == 1 ? "dag" : "dager") \(n < 0 ? "før" : "etter") banklinja"
    }
}

/// Hvilket bilag linja har. ÉN regel for forsiden (blå «Før med bilag») og for banklinjesiden: før godtok forsiden alt Fiken
/// foreslo, mens siden først spurte Fiken på nytt og sjekket beløp og dato – så en blå linje kunne åpne med «Ingen bilag
/// valgt» (Tor 22.12.2026).
@MainActor
enum Bilagsvalg {
    /// Bilaget kan ikke høre til linja: kjent beløp som er et annet, en leverandørfaktura på en innbetaling, eller en dato langt unna
    static func motsier(_ d: J, linje: Banklinje, belop: Double) -> Bool {
        let nokkel = "innboks:\(d["id"].i ?? -1)"
        // Beløpet Tor selv har sjekket i bilaget, går foran det Fiken gjettet
        if let b = BilagInfoLager.delt.sjekketBelop(nokkel) {
            if abs(abs(b) - belop) > 1 { return true }
        } else if let b = d["gjettetInfo"]["belop"].d, b > 0, abs(b - belop) > 1 { return true }
        if linje.belop >= 0, d["faktura"].b, d["gjettetInfo"]["belop"].d == nil { return true }
        // Datoen i bilagsnavnet er langt fra banklinja (Tor 11.12.2026: «TU abonnement 50 kr 23.09.2026» ble valgt
        // for Google Cloud 50 kr 25.11 bare fordi beløpet var likt)
        if let l = dag(linje.dato) {
            let navn = [Bilagsnavn.tittel(d), d["navn"].s, d["fil"]["name"].s].compactMap { $0 }.joined(separator: " ")
            // Serverens dato for bilaget først (samme som bilagsraden, Tor kan rette den) – 13.12.2026
            let datoer = BilagInfoLager.delt.dato(nokkel).map { [$0] }
                ?? KursBilagFinner.datoer(i: navn).compactMap { y, mo, dg -> Date? in
                guard let y else { return nil }
                return Calendar.current.date(from: DateComponents(year: y, month: mo, day: dg))
            }
            // Fakturaer betales ofte 30–60 dager etter fakturadatoen, så de får romsligere grense (gjennomgang 12.12.2026)
            let grense: TimeInterval = (d["faktura"].b ? 75 : 20) * 86_400
            if !datoer.isEmpty, datoer.allSatisfy({ abs($0.timeIntervalSince(l)) > grense }) { return true }
        }
        return false
    }

    /// Bilaget appen alt kjenner når linja åpnes, uten å spørre noen: det Tor kom fra, så Fikens forslag (det som gjør linja
    /// blå), så et treff fra forarbeidet med samme beløp. nil = linja mangler bilag, og da må det letes.
    static func kjent(forvalgt: Int?, innboks: [Bilag], status: Linjestatus, treff: [J], linje: Banklinje, belop: Double) -> J? {
        var fiken: J?
        if case .bilag(let d, _) = status { fiken = d }
        if let id = forvalgt {
            // Fikens fulle dokument (med fila) når det finnes, ellers raden i innboksen
            if let d = fiken, d["id"].i == id { return d }
            if let t = treff.first(where: { $0["dokument"]["id"].i == id }) { return t["dokument"] }
            if let b = innboks.first(where: { $0.document_id == id }) {
                return J(["id": id, "navn": b.navn ?? b.filnavn ?? "", "beskrivelse": b.beskrivelse ?? ""] as [String: Any])
            }
        }
        if let fiken { return fiken }
        return treff.first { $0["belopTreff"].b && !motsier($0["dokument"], linje: linje, belop: belop) }?["dokument"]
    }
}

/// Henter og husker Superføring-data, så listen er rask å gå inn og ut av
@MainActor
final class SuperforingModell: ObservableObject {
    @Published var kontoer: [Bankkontovalg] = []
    @Published var valgt: Bankkontovalg?
    /// Linjene på den valgte kontoen (lista i Superføring)
    @Published var linjer: [Banklinje] = []
    /// Linjene på de andre kontoene – forsiden viser alle kontoene samlet (Tor 10.12.2026: «vis samlet»)
    @Published var andre: [Banklinje] = []
    /// Banklinjer serveren alt har koblet til et innboksbilag (regnskap_kobling via innboks[].bank_linje). Forarbeidet
    /// hopper over dem – de trenger ikke Fiken-søk, kalender og Vipps per linje (gk-regnskap-2-08). Settes av visningen.
    var koblet: Set<Int> = []
    /// Hvilken bankkonto hver linje står på (linje-id → konto)
    private(set) var kontoAv: [Int: Bankkontovalg] = [:]
    /// Beløpet i kroner per linje (Fikens linjeBelop). For kortkjøp i valuta er `belop` valutabeløpet (EUR 124,10),
    /// mens serveren skal ha kronene (1 362,40) for å koble bilag og kjenne igjen førte linjer (12.12.2026).
    private var kronerAv: [Int: Double] = [:]
    /// Kronebeløpet banken trakk for linja (for kortkjøp i valuta er `belop` valutabeløpet)
    func kroner(_ l: Banklinje) -> Double { kronerAv[l.id] ?? l.kroner }
    /// Alle ikke-førte linjer på alle kontoene
    var samlet: [Banklinje] { linjer + andre }

    // MARK: Husk innenfor én tegning (ytelse 2026-12-22-yt-regnskap-17)
    // Forsiden regnet øktene åtte ganger per tegning (handlingene, Start-knappen og hver flis). Skjermene kan nå hente
    // svaret herfra: det huskes bare til modellen endres eller til neste runde på hovedtråden, så det blir aldri gammelt.
    private var tegneHusk: [String: Any] = [:]
    private var tegneVakt: AnyCancellable?
    private var tegneRydding = false

    func huskITegning<T>(_ nokkel: String, _ lag: () -> T) -> T {
        if tegneVakt == nil {
            tegneVakt = objectWillChange.sink { [weak self] _ in MainActor.assumeIsolated { self?.tegneHusk = [:] } }
        }
        if let v = tegneHusk[nokkel] as? T { return v }
        let v = lag()
        tegneHusk[nokkel] = v
        if !tegneRydding {
            tegneRydding = true
            Task { @MainActor [weak self] in
                self?.tegneHusk = [:]
                self?.tegneRydding = false
            }
        }
        return v
    }
    /// Når linjene på den valgte kontoen og på de andre kontoene sist ble hentet HELT. Føringssiden (BokforView.finnLinjer)
    /// bruker da disse i stedet for å hente alle banklinjene side for side en gang til (ytelse 2026-12-22-yt-regnskap-05).
    private(set) var linjerHentet: Date?
    private(set) var andreHentet: Date?
    func linje(_ id: Int) -> Banklinje? { linjer.first { $0.id == id } ?? andre.first { $0.id == id } }
    /// Kontoen linja står på (føringen må gå mot den, ikke mot kontoen som er valgt i menyen)
    func konto(for l: Banklinje) -> Bankkontovalg? { kontoAv[l.id] ?? valgt }
    /// Linjer som nettopp er ført: en henting som startet før føringen skal ikke legge dem tilbake (gjennomgang 12.12.2026)
    private var nyligFort: [Int: Date] = [:]
    /// Fjerner en ført linje fra lista den står i
    func fjern(_ id: Int) {
        nyligFort[id] = Date()
        linjer.removeAll { $0.id == id }
        andre.removeAll { $0.id == id }
        BanklinjeForarbeid.delt.glem(id)
    }
    @Published var detaljer: [Int: J] = [:]
    @Published var laster = false
    @Published var feil: String?
    /// Antall ikke-førte linjer (uten ignorerte) per bankkonto, til kontomenyen. Samme telling som «N ikke ført»
    /// i Superføring – ikke Fikens «antallNyeLinjer», som teller noe annet og bare ble hentet én gang (Tor 9.12.2026).
    @Published var ikkeFort: [Int: Int] = [:]
    /// Poeng i samme system som Gjøreliste (wins)
    @Published var poeng = RegnskapPoeng()
    @Published var dagsmalNaadd = false
    /// Måneden som nettopp ble à jour («yyyy-MM»), for feiring
    @Published var maanedFerdig: String?
    /// Kjøpet (med bilag) som klare linjer føres mot, fra fiken.kjop
    @Published var kjop: [Int: KjopInfo] = [:]
    private var henter = Set<Int>()
    private var henterKjop = false
    /// Overføringer til klubbene som kontingentarket viste ikke er kontingent (annet beløp) – føres som vanlige linjer.
    /// Huskes mellom oppstarter: ellers telte «Før med bilag» dem på nytt hver gang, og økta sa «0 linjer» når arket
    /// var lest (Tor 7.12.2026: tak-overføringene 10.4 til BaneNor/OnRail ga «2» på forsiden).
    @Published var ikkeKontingent: Set<Int> = Set(UserDefaults.standard.array(forKey: "ikkeKontingent") as? [Int] ?? []) {
        didSet {
            guard ikkeKontingent != oldValue else { return }
            UserDefaults.standard.set(Array(ikkeKontingent), forKey: "ikkeKontingent")
            if !valgFraDatabasen { ValgLager.delt.endret(.ikkeKontingent, fra: ValgLager.ider(oldValue), til: ValgLager.ider(ikkeKontingent)) }
        }
    }
    private var valgFraDatabasen = false
    /// Linjene som ikke er kontingent, også merket på den andre enheten (feiljakt 2026-12-22-ko-regnskap-56)
    private func hentIkkeKontingent() async {
        guard let v = await ValgLager.delt.hent(maksAlder: 60) else { return }
        let nye = Set((v[.ikkeKontingent] ?? [:]).keys.compactMap { Int($0) })
        guard nye != ikkeKontingent else { return }
        valgFraDatabasen = true
        ikkeKontingent = nye
        valgFraDatabasen = false
    }

    let web = FikenWeb.delt

    /// Vipps-utbetalinger som har Vipps-bilag (regnskap_vipps_del). En innbetaling fra Vipps som passer, er klar
    /// til å føres med bilag – blå «Før med bilag» på forsiden (Tor 8.12.2026).
    struct VippsUtbetaling: Decodable { let utbetalingsnr: Int; let netto: Double; let utbetalt: String }
    @Published var vipps: [VippsUtbetaling] = []

    private var vippsHentet: Date?

    func hentVipps() async {
        // På nytt etter en halvtime: et Vipps-oppgjør lest inn mens appen sto åpen, ble ellers ikke sett før neste oppstart, og
        // innbetalingen lå under «Mangler bilag» (feiljakt 2026-12-22-ko-regnskap-44)
        if !vipps.isEmpty, let t = vippsHentet, Date().timeIntervalSince(t) < 1800 { return }
        guard let data = try? await API.rpc("regnskap_vipps_liste", [:]),
              let v = try? JSONDecoder().decode([VippsUtbetaling].self, from: data) else { return }
        vippsHentet = Date()
        if v.count != vipps.count { VippsSamleModell.delt.nyttOppgjor() }
        vipps = v
    }

    /// Samme regel som regnskap_vipps_for_linje: «Utb. <nr>» i teksten og samme beløp, eller samme beløp innen 5 dager
    func harVippsBilag(_ l: Banklinje) -> Bool {
        guard l.belop > 0 else { return false }
        let tekst = "\(l.tittel) \(l.tekst)"
        guard tekst.localizedCaseInsensitiveContains("vipps") else { return false }
        return vipps.contains { v in
            guard abs(v.netto - l.belop) < 0.005 else { return false }
            if tekst.treffer(#"Utb\.?\s*"# + String(v.utbetalingsnr) + #"(?!\d)"#) { return true }
            // Står et annet utbetalingsnummer i teksten, er det et annet oppgjør – samme regel som regnskap_vipps_for_linje
            if tekst.treffer(#"Utb\.?\s*\d"#) { return false }
            guard let a = dag(v.utbetalt), let b = dag(l.dato) else { return false }
            return abs(a.timeIntervalSince(b)) <= 5 * 86_400
        }
    }

    /// Linjer der hentingen av Fikens forslag feilet (tidsavbrudd o.l.). De vises som «trenger Tor» i stedet for
    /// å stå som «Henter …» for alltid, og prøves igjen ved neste oppdatering (feiljakt gj-b35-05).
    @Published private var forslagFeilet: Set<Int> = []

    func status(_ l: Banklinje) -> Linjestatus {
        guard let d = detaljer[l.id] else { return forslagFeilet.contains(l.id) ? .trenger : .henter }
        let id = d["aktivtForslag"]["innboksDel"]["dokument"]["id"].i
        let s = Linjestatus.fra(d, linje: l, bilagsdato: id.flatMap { BilagInfoLager.delt.info["innboks:\($0)"]?.dato })
        // Bare blå når siden også velger bilaget (Bilagsvalg): ellers mangler linja bilag
        if case .bilag(let dok, _) = s, Bilagsvalg.motsier(dok, linje: l, belop: abs(kroner(l))) { return .trenger }
        return s
    }

    /// Ble last() kalt mens en henting pågikk (f.eks. kontobytte)? Da hentes det på nytt når den er ferdig,
    /// i stedet for å bli avbrutt stille med forrige kontos linjer stående (feiljakt gj-b35-01)
    private var lastPaNytt = false

    func last(samleNye: Bool = false) async {
        guard web.innlogget == true else { return }
        guard !laster else { lastPaNytt = true; return }
        var samle = samleNye
        repeat {
            lastPaNytt = false
            await lastEn(samleNye: samle)
            samle = false
        } while lastPaNytt && web.innlogget == true
    }

    private func lastEn(samleNye: Bool) async {
        laster = true
        defer { laster = false }
        feil = nil
        do {
            if kontoer.isEmpty {
                let k = try await web.get("bank/bkbf/kontoer")
                kontoer = k.a.compactMap { j in
                    guard let id = j["bankkontoId"].i, !j["bankkontoInfo"]["inaktiv"].b else { return nil }
                    return Bankkontovalg(id: id, navn: j["kontonavn"].s ?? j["bankkontoInfo"]["navn"].s ?? "Konto",
                                         kontokode: j["kontokode"].s ?? j["bankkontoInfo"]["kontokode"].s ?? "",
                                         nye: j["antallNyeLinjer"].i ?? 0)
                }
                if valgt == nil { valgt = kontoer.first { $0.kontokode == "1920:10001" } ?? kontoer.first }
            }
            guard let konto = valgt else { return }
            if samleNye {
                BanklinjeForarbeid.delt.tom()
                _ = try? await web.post("bank/bkbf/samleNyeKontoutskriftlinjer?bankkonto=\(konto.id)")
            }
            var alle: [Banklinje] = []
            var side = 0
            var totalt = 0
            // Uten antall fra Fiken er lista «ukjent», ikke komplett (feiljakt 2026-12-22-fe-visning-1)
            var totaltKjent = false
            while side < 20 {
                let s = try await web.get("bank/bkbf/linjer?bankkonto=\(konto.id)&inkluderBehandlet=false&inkluderIgnorert=true&nyesteForst=false&pageNumber=\(side)")
                let nye = s["data"].a.map(Banklinje.init)
                for j in s["data"].a { if let id = j["id"].i, let kr = j["linjeBelop"].d { kronerAv[id] = kr } }
                totaltKjent = s["totalResults"].i != nil
                totalt = s["totalResults"].i ?? 0
                alle += nye
                if nye.isEmpty || (totaltKjent && alle.count >= totalt) { break }
                side += 1
            }
            await hentVipps()
            for l in alle { kontoAv[l.id] = konto }
            // Byttet Tor konto mens vi hentet, hører linjene til forrige konto: ikke vis dem (neste runde henter riktig konto)
            guard valgt?.id == konto.id else { lastPaNytt = true; return }
            linjer = alle.filter { nyligFort[$0.id].map { Date().timeIntervalSince($0) >= 120 } ?? true }
            andre.removeAll { kontoAv[$0.id]?.id == konto.id }
            sisteKomplett = totaltKjent && alle.count >= totalt
            komplettKonto = konto.id
            linjerHentet = sisteKomplett ? Date() : nil
            ikkeFort[konto.id] = alle.filter { !$0.ignorert }.count
            if alle.count < totalt {
                feil = "Viser bare de \(alle.count) eldste av \(totalt) linjer. Før noen og dra ned for å hente resten."
            }
            Task { await hentAndre(unntatt: konto.id) }
        } catch where erAvbrutt(error) {
            // Tor gikk videre: ingen feil. Hentes på nytt neste gang.
        } catch {
            feil = norskFeil(error)
        }
        Task { await hentForslag() }
        Task { await hentIkkeKontingent() }
    }

    /// Henter de ikke-førte linjene på de andre kontoene, så forsiden kan vise alle kontoene samlet
    /// (Tor 10.12.2026: Vipps-linjene på kortkontoen kom aldri på noen flis fordi appen starter på driftskontoen)
    func hentAndre(unntatt: Int) async {
        var nye: [Banklinje] = []
        var alleHentet = true
        for k in kontoer where k.id != unntatt {
            var alle: [Banklinje] = []
            var side = 0
            var hentet = false
            while side < 20 {
                guard let s = try? await web.get("bank/bkbf/linjer?bankkonto=\(k.id)&inkluderBehandlet=false&inkluderIgnorert=false&nyesteForst=false&pageNumber=\(side)") else { break }
                hentet = true
                let biter = s["data"].a.map(Banklinje.init)
                for j in s["data"].a { if let id = j["id"].i, let kr = j["linjeBelop"].d { kronerAv[id] = kr } }
                alle += biter
                if side == 0 { ikkeFort[k.id] = s["totalResults"].i ?? 0 }
                if biter.isEmpty || alle.count >= (s["totalResults"].i ?? .max) { break }   // ukjent antall: les til en tom side
                side += 1
            }
            if !hentet { alleHentet = false; nye += andre.filter { kontoAv[$0.id]?.id == k.id }; continue }
            for l in alle { kontoAv[l.id] = k }
            nye += alle
        }
        guard valgt?.id == unntatt else { return }
        nyligFort = nyligFort.filter { Date().timeIntervalSince($0.value) < 120 }
        andre = nye.filter { nyligFort[$0.id] == nil }
        andreHentet = alleHentet ? Date() : nil
        await hentForslag()
    }

    /// Navnet i kontomenyen, med antall linjer som venter
    func menynavn(_ k: Bankkontovalg) -> String {
        guard let n = ikkeFort[k.id], n > 0 else { return k.navn }
        return "\(k.navn) (\(n))"
    }

    /// Henter Fikens forslag for alle linjene, fire om gangen
    func hentForslag() async {
        let mangler = samlet.filter { !$0.ignorert && detaljer[$0.id] == nil && !henter.contains($0.id) }.map(\.id)
        henter.formUnion(mangler)
        await withTaskGroup(of: (Int, J?).self) { g in
            var i = 0
            func neste() {
                guard i < mangler.count else { return }
                let id = mangler[i]
                i += 1
                g.addTask { [web] in (id, try? await web.get("bank/bkbf/linjer/\(id)")) }
            }
            for _ in 0..<4 { neste() }
            // Svarene legges inn åtte om gangen: hver endring i detaljer tegnet forsiden og Arbeidsbordet på nytt og
            // regnet status for alle linjene – én gang per linje (gk-regnskap-3-05)
            var nye: [Int: J] = [:]
            var feilet: Set<Int> = []
            var ferdige: Set<Int> = []
            for await (id, d) in g {
                if let d { nye[id] = d } else { feilet.insert(id) }
                ferdige.insert(id)
                neste()
                if ferdige.count >= 8 { leggInnForslag(&nye, &feilet, &ferdige) }
            }
            leggInnForslag(&nye, &feilet, &ferdige)
        }
        if !mangler.isEmpty { await lagreMangler() }
        forberedLinjer()
        await lagreBanklinjer()
    }

    /// Legger en bunke svar fra hentForslag inn i de publiserte listene (én oppdatering per bunke, ikke per linje)
    private func leggInnForslag(_ nye: inout [Int: J], _ feilet: inout Set<Int>, _ ferdige: inout Set<Int>) {
        if !nye.isEmpty {
            detaljer.merge(nye) { _, ny in ny }
            if !forslagFeilet.isDisjoint(with: nye.keys) { forslagFeilet.subtract(nye.keys) }
        }
        if !feilet.isEmpty { forslagFeilet.formUnion(feilet) }
        henter.subtract(ferdige)
        nye = [:]
        feilet = []
        ferdige = []
    }

    /// Henter i bakgrunnen det banklinjesiden trenger for linjer som skal føres som nytt kjøp eller ny inntekt,
    /// så siden er ferdig utfylt når Tor åpner den (Tor 10.12.2026)
    func forberedLinjer() {
        let aktuelle = samlet.filter { l in
            guard !l.ignorert, detaljer[l.id] != nil else { return false }
            let s = status(l)
            if case .kobleSjekk = s { return false }
            return !s.erKlar && !s.erBetaling
        }
        var mottakere: [Int: String] = [:]
        for l in aktuelle { if let t = detaljer[l.id]?["motpartInfo"]["tekst"].s ?? l.mottaker { mottakere[l.id] = t } }
        // Blå linjer tas alltid med, også når serveren har koblet dem: siden skal åpne ferdig utfylt (Tor 22.12.2026)
        let blaa = Set(aktuelle.filter { status($0).harBilag }.map(\.id))
        BanklinjeForarbeid.delt.forbered(aktuelle.filter { blaa.contains($0.id) } + aktuelle.filter { !blaa.contains($0.id) },
                                         mottakere: mottakere, web: web, koblet: koblet.subtracting(blaa))
        // Linjer som mangler bilag: søket i e-post og meldinger gjøres nå, så svaret er klart når Tor åpner linja
        BilagsokLager.delt.forbered(aktuelle.filter { l in
            guard l.belop < 0, !koblet.contains(l.id), EpostForslag.delt.forslag[l.id] == nil else { return false }
            if case .trenger = status(l) { return true }
            return false
        }.map { ($0, mottakere[$0.id]) })
        // Grønne linjer: kjøpet og bilaget de føres mot, så økta ikke viser «Henter bilaget»
        let klare = samlet.filter { !$0.ignorert && kjop[$0.id] == nil && status($0).erKlar }
        if !klare.isEmpty, !henterKjop {
            henterKjop = true
            Task { for l in klare { await hentKjop(l) }; henterKjop = false }
        }
    }

    /// Sant når siste henting fikk med alle linjene på kontoen (ikke stoppet ved 20-sidersgrensen)
    private var sisteKomplett = false
    /// Kontoen `sisteKomplett` gjelder. Rett etter kontobytte er `valgt` ny mens linjene er fra forrige konto
    /// (feiljakt 2026-12-22-ko-regnskap-39)
    private var komplettKonto: Int?

    /// Alle ikke-førte banklinjer lagres i Supabase (regnskap_banklinjer) hver gang appen henter dem, med Fikens forslag,
    /// så Claude kan se dem og lete etter bilag i chattene (Tor 10.12.2026). Bare dataene om linja – ingen innlogging.
    func lagreBanklinjer() async {
        for k in kontoer {
            let her = samlet.filter { kontoAv[$0.id]?.id == k.id }
            // Andre kontoer hentes uten ignorerte linjer, så de lagres uten å merke noe som behandlet
            await lagreBanklinjer(k.kontokode, her, komplett: k.id == komplettKonto && sisteKomplett)
        }
    }

    /// Det som sist ble lagret per konto (signatur og tid). lagreBanklinjer kjøres både fra lastEn og hentAndre, og
    /// sendte før alle åpne linjer med Fikens forslag to eller flere ganger per oppdatering (gk-regnskap-3-05).
    /// Uendret innhold sendes ikke på nytt før det har gått fem minutter.
    private var sistLagret: [String: (signatur: Int, tid: Date)] = [:]

    private func lagreBanklinjer(_ konto: String, _ her: [Banklinje], komplett: Bool) async {
        guard !her.isEmpty || komplett else { return }
        var h = Hasher()
        h.combine(komplett)
        for l in her {
            h.combine(l.id)
            h.combine(l.ignorert)
            h.combine(detaljer[l.id]?["aktivtForslag"]["_t"].s)
        }
        let signatur = h.finalize()
        if let s = sistLagret[konto], s.signatur == signatur, Date().timeIntervalSince(s.tid) < 300 { return }
        // Settes før kallet, så to samtidige runder ikke sender det samme
        let forrige = sistLagret[konto]
        sistLagret[konto] = (signatur, Date())
        let liste: [[String: Any]] = her.map { l in
            let f = detaljer[l.id]?["aktivtForslag"]
            var r: [String: Any] = ["id": l.id, "dato": l.dato, "belop": kronerAv[l.id] ?? l.belop, "tittel": l.tittel, "tekst": l.tekst,
                                    "mottaker": l.mottaker ?? "", "ignorert": l.ignorert]
            if let f, let t = f["_t"].s { r["forslag"] = t }
            if let v = f?.v, JSONSerialization.isValidJSONObject(["d": v]) { r["data"] = v }
            return r
        }
        do {
            _ = try await API.rpc("regnskap_banklinjer_lagre", ["p_konto": konto, "p_linjer": liste, "p_komplett": komplett])
        } catch where erAvbrutt(error) {
            sistLagret[konto] = forrige
        } catch {
            // Bakgrunnsarbeid for Claude: logges i app_feil i stedet for å svelges (gk-regnskap-3-20)
            sistLagret[konto] = forrige
            API.loggFeil("Supabase (regnskap_banklinjer_lagre) tok ikke imot banklinjene for \(konto): \(norskFeil(error))", sted: "regnskap banklinjer til Claude")
        }
    }

    /// Utbetalinger uten bilag lagres i Supabase, så den daglige gjennomgangen kan lete etter kvitteringen
    /// i kasserer-e-posten og i meldingene (regnskap_mangler). Bare dataene om linja – ingen innlogging.
    func lagreMangler() async {
        guard let konto = valgt?.kontokode, komplettKonto == valgt?.id else { return }
        let liste: [[String: Any]] = linjer.filter { l in
            guard !l.ignorert, l.belop < 0, detaljer[l.id] != nil else { return false }
            if case .trenger = status(l) { return true }
            return false
        }.map { ["id": $0.id, "dato": $0.dato, "belop": $0.belop, "tekst": $0.tekst, "mottaker": $0.mottaker ?? $0.tittel] }
        do {
            _ = try await API.rpc("regnskap_mangler_lagre", ["p_konto": konto, "p_linjer": liste])
        } catch where erAvbrutt(error) {
        } catch {
            // Bakgrunnsarbeid for Claude: logges i app_feil i stedet for å svelges (gk-regnskap-3-20)
            API.loggFeil("Supabase (regnskap_mangler_lagre) tok ikke imot manglene for \(konto): \(norskFeil(error))", sted: "regnskap mangler til Claude")
        }
    }

    func glem(_ id: Int) { detaljer[id] = nil; BanklinjeForarbeid.delt.glem(id) }

    /// Fører en klar linje med ett trykk: «Legg til» eller betaling av registrert kjøp
    /// Linjer som sendes til Fiken nå – et nytt sveip på samme rad mens den sendes, gjør ingenting (ellers dobbel betaling)
    private var underSending: Set<Int> = []

    func utfor(_ l: Banklinje, _ h: Klarhandling) async throws {
        guard !underSending.contains(l.id) else { return }
        underSending.insert(l.id)
        defer { underSending.remove(l.id) }
        let pts = poengFor(l)
        do {
            switch h {
            case .leggTil(let ider):
                let pl = ider.map(String.init).joined(separator: ",")
                try await web.post("bank/bkbf/kontoutskrift?cmd=knyttKontoutskriftlinjeTilFlerePosteringslinjer&kal=\(l.id)&posteringslinjer=\(pl)&sjekkAtAlleErISammePostering=true")
            case .betaling(let handelId, let rest, let antall):
                // Kast i stedet for stille retur: kallerne regner alt som ikke kaster som «Ført» og ga poeng
                guard let konto = konto(for: l) else {
                    throw FikenWeb.Feil(errorDescription: "Fant ikke bankkontoen for linja. Dra ned for å oppdatere.")
                }
                // Kjøpene er i kroner. For et kortkjøp i euro er `belop` eurobeløpet: da ble det registrert som delbetaling av
                // et kjøp i kroner (feiljakt 2026-12-22-ko-regnskap-48)
                let belop = abs(l.kroner)
                try await web.post("handel/\(handelId)?cmd=nyBetaling", [
                    "avrunde": false,
                    "totaltAntallBetalingerKontroll": antall,
                    "delbetaling": [
                        "kontoutskriftAnalysertLinje": l.id,
                        "kontokode": konto.kontokode,
                        "dato": l.dato,
                        "dekkerHeleBelopet": belop >= rest - 0.005,
                        "handelValutaBelop": belop,
                    ] as [String: Any],
                ])
            }
        } catch {
            // Tidsavbrudd: Fiken kan ha ført linja likevel. Sjekk før vi sier at det feilet (ellers dobbel betaling)
            switch await utfallEtter(error, linje: l.id) {
            case .fort: break
            case .ikkeFort: throw error
            case .uvisst: throw FikenWeb.Feil(errorDescription: Self.uvisstTekst, uvisst: true)
            }
        }
        gi(l, pts: pts)
        fjern(l.id)
        detaljer[l.id] = nil
    }

    /// Siden lukkes med en gang: lista oppdateres her og hentes på nytt i bakgrunnen (feiljakt 6.12.2026)
    func ignorer(_ l: Banklinje, _ ja: Bool) async throws {
        try await web.post("bank/bkbf/kontoutskriftAnalysertLinje/\(l.id)?ignorert=\(ja)")
        if let i = linjer.firstIndex(where: { $0.id == l.id }) { linjer[i].ignorert = ja }
        if let i = andre.firstIndex(where: { $0.id == l.id }) { andre[i].ignorert = ja }
        Task { await last() }
    }

    // MARK: Ført eller ikke? (feiljakt 6.12.2026: dobbel føring ved tidsavbrudd)

    enum Utfall { case fort, ikkeFort, uvisst }

    static let uvisstTekst = "Fiken svarte ikke i tide, og appen fikk ikke sjekket om linja ble ført. Oppdater lista eller sjekk i Fiken før du prøver igjen – ellers kan den bli ført to ganger."

    /// Etter en feil på et skrivekall som fører en banklinje: ble linja likevel ført i Fiken?
    /// Bare tidsavbrudd, brutt forbindelse og serverfeil sjekkes; andre feil betyr at Fiken avviste kallet.
    func utfallEtter(_ error: Error, linje id: Int) async -> Utfall {
        guard FikenWeb.uklart(error) else { return .ikkeFort }
        let svar = await erFort(id)
        switch svar {
        case .some(true): return .fort
        case .some(false): return .ikkeFort
        case .none: return .uvisst
        }
    }

    /// Er banklinja borte fra de åpne linjene i Fiken (ført)? Sjekker tre ganger med pause, siden Fiken
    /// kan holde på med kallet en stund etter at appen ga opp. nil = fikk ikke sjekket.
    func erFort(_ id: Int) async -> Bool? {
        guard let konto = kontoAv[id] ?? valgt else { return nil }
        var sjekket = false
        for pause in [3, 5, 8] {
            try? await Task.sleep(for: .seconds(pause))
            do {
                var side = 0, antall = 0, helt = false
                while side < 20 {
                    let s = try await web.get("bank/bkbf/linjer?bankkonto=\(konto.id)&inkluderBehandlet=false&inkluderIgnorert=true&nyesteForst=false&pageNumber=\(side)")
                    let ider = s["data"].a.compactMap { $0["id"].i }
                    if ider.contains(id) { break }
                    antall += ider.count
                    // Uten antall fra Fiken er lista ukjent, ikke ferdig: les til en tom side. Før ble en linje lenger bak
                    // meldt som «ført» etter et tidsavbrudd (feiljakt 2026-12-22-ko-regnskap-12)
                    if ider.isEmpty || antall >= (s["totalResults"].i ?? .max) { helt = true; break }
                    side += 1
                }
                // Gikk gjennom alle de åpne linjene uten å finne den: ført
                if helt { return true }
                sjekket = true
            } catch {
                continue
            }
        }
        return sjekket ? false : nil
    }
}

/// Superføring: forsiden har måneden i fokus (designskissen, Tor 5.12.2026). Øverst neste måned å bli ferdig med
/// og året, så månedens linjer delt i økter (letteste først), og «Fortsett med <måned>» der tommelen hviler.
/// Alle linjene ligger bak «Alle linjer».
struct SuperforingView: View {
    @EnvironmentObject var web: FikenWeb
    @EnvironmentObject var store: Store
    @EnvironmentObject var m: SuperforingModell
    @EnvironmentObject var kb: KlareBilagModell
    @ObservedObject private var ki = KIKonto.delt
    @EnvironmentObject var disk: GoogleDisk
    @State private var visInnlogging = false
    @State private var sti = NavigationPath()
    @StateObject private var utbetalinger = UtbetalingerModell()
    @State private var visGodkjenning = false
    /// Fakturautkastene i Fiken (Tor 10.12.2026: «for usynlig» i Salg – egen flis på forsiden)
    @StateObject private var utkast = Fakturautkastene()
    @State private var aapentUtkast: FakturaMal?
    @State private var henterUtkast = false
    @Environment(\.scenePhase) private var fase
    /// «Kvittering ettersendes» (Tor 15.12.2026)
    @ObservedObject private var kvitteringer = KvitteringSaker.delt

    private var alleAktive: [Banklinje] { m.samlet.filter { !$0.ignorert } }
    /// Handlingene for hele året, letteste først (Tor 5.12.2026: store knapper som får meg i gang, ikke en statusrapport)
    private var handlinger: [OktStart] { m.huskITegning("handlinger") { Okttype.allCases.map { m.oktAlle($0) }.filter { !$0.tom } } }
    private var henter: Int { alleAktive.filter { if case .henter = m.status($0) { return true }; return false }.count }
    /// «Start» åpner den letteste handlingen – klare bilag først (de er ferdig utfylt)
    private var start: (() -> Void)? {
        if !kb.klare.isEmpty { return { startKlare() } }
        // Samme som m.forsteHandling (første handling med noe å gjøre), men uten å regne øktene en gang til
        guard let o = handlinger.first else { return nil }
        return { sti.append(o) }
    }
    private func startKlare() { sti.append(KlareBilagStart(bilag: kb.klare)) }
    @ViewBuilder private func flis(_ o: OktStart) -> some View {
        let linjer = o.ider.compactMap { m.linje($0) }
        Button { sti.append(o) } label: {
            HandlingFlis(type: o.type, antall: m.huskITegning("antall|\(o.hashValue)") { m.antall(o) },
                         inn: linjer.filter { $0.belop > 0 }.count, ut: linjer.filter { $0.belop < 0 }.count)
        }
        .buttonStyle(.plain)
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets(top: 5, leading: 0, bottom: 5, trailing: 0))
    }
    /// Forsiden viser alle bankkontoene samlet (Tor 11.12.2026: «skal alltid vise alle bankkontoer»)
    private var undertittel: String {
        let n = alleAktive.count
        return n > 0 ? "Alle kontoer · \(n) ikke ført" : "Alle kontoer"
    }
    /// Klare bilag som flis øverst (forsiden 1.07, Tor 11.12.2026: skisse A – «Lag A»). Var et stort grønt kort.
    @ViewBuilder private var klareBilagFlis: some View {
        let n = kb.klare.count
        Button { startKlare() } label: {
            FlisRamme(symbol: "play.fill", farge: .green, tittel: n == 1 ? "Bilag er klart" : "Bilag er klare",
                      antall: n, fylt: true, hint: "Starter med ett bilag om gangen") {
                Text("Alt fylt ut · ca. \(kb.minutter) min").foregroundStyle(.secondary)
            }
        }
        .buttonStyle(.plain)
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets(top: 5, leading: 0, bottom: 5, trailing: 0))
    }
    /// Bilag med kjent beløp uten betaling fra foreningens kontoer (serverens regnskap_uten_betaling, Tor 12.12.2026)
    private var utenBetaling: [UtenBetaling] { store.data.innboks.compactMap(\.uten_betaling) }
    @ViewBuilder private var utenBetalingFlis: some View {
        let u = utenBetaling
        let regninger = u.filter(\.erRegning).count
        Button { sti.append(SuperforingSide.utenBetaling) } label: {
            FlisRamme(symbol: "creditcard.trianglebadge.exclamationmark", farge: .orange, tittel: "Bilag uten betaling",
                      antall: u.count, fylt: false, hint: "Åpner bilagene ett om gangen") {
                Text([u.count - regninger > 0 ? "\(u.count - regninger) utlegg eller privat kort" : nil,
                      regninger > 0 ? "\(regninger) ubetalt\(regninger == 1 ? "" : "e") regning\(regninger == 1 ? "" : "er")" : nil]
                        .compactMap { $0 }.joined(separator: " · "))
                    .foregroundStyle(.secondary)
            }
        }
        .buttonStyle(.plain)
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets(top: 5, leading: 0, bottom: 5, trailing: 0))
    }
    /// Regninger som er ført, men ikke betalt (forsiden 1.07, Tor 11.12.2026). Åpner den med først forfall –
    /// samme side som «Regninger vi skal betale» i Oversikt (aldri samme side to ganger).
    @ViewBuilder private var regningFlis: some View {
        let r = store.data.a_betale.sorted { ($0.forfall ?? "9") < ($1.forfall ?? "9") }
        Button { if let f = r.first { sti.append(f) } } label: {
            FlisRamme(symbol: "building.columns.fill", farge: .indigo, tittel: "Regninger å betale",
                      antall: r.count, fylt: true, hint: "Åpner regningen med først forfall") {
                if let f = r.first?.forfall, f.count >= 10 {
                    Text("Neste forfall \(String(f.dropFirst(8).prefix(2))).\(String(f.dropFirst(5).prefix(2)))").foregroundStyle(.secondary)
                } else {
                    Text("Betales i Fiken med SMS-kode").foregroundStyle(.secondary)
                }
            }
        }
        .buttonStyle(.plain)
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets(top: 5, leading: 0, bottom: 5, trailing: 0))
    }
    /// Søknadene om utgiftsdekning (Tor 8.12.2026): åpner den eldste, som øktene tar én om gangen
    @ViewBuilder private var soknadFlis: some View {
        let s = store.soknader
        Button { if let f = s.first { sti.append(f) } } label: {
            FlisRamme(symbol: "doc.on.doc.fill", farge: .indigo, tittel: "Søknader om utgiftsdekning",
                      antall: s.count, fylt: true, hint: "Åpner den eldste søknaden") {
                Text(s.count == 1 ? "Registrer som ett kjøp · \(s[0].tittel)" : "Ett kjøp per søknad · \(s[0].tittel) først")
                    .foregroundStyle(.secondary)
            }
        }
        .buttonStyle(.plain)
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets(top: 5, leading: 0, bottom: 5, trailing: 0))
    }
    /// Vedlegg i innboksen som bare skal festes på et kjøp som alt er ført (Tor 8.12.2026: «egen flise på forsiden»)
    @ViewBuilder private var festFlis: some View {
        let grupper = store.festGrupper
        Button { sti.append(SuperforingSide.festVedlegg) } label: {
            FlisRamme(symbol: "paperclip", farge: .green, tittel: "Fest på ført kjøp",
                      antall: grupper.count, fylt: true, hint: "Huk av og fest vedleggene") {
                Text("Kjøpene er alt ført. Du bare huker av.").foregroundStyle(.secondary)
            }
        }
        .buttonStyle(.plain)
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets(top: 5, leading: 0, bottom: 5, trailing: 0))
    }
    /// Vipps-utbetalinger med Vipps-bilag, samlet (Tor 10.12.2026, skissen): huk av og før alle
    @ViewBuilder private var vippsFlis: some View {
        let n = m.vippsLinjer.count
        Button { sti.append(SuperforingSide.vipps) } label: {
            FlisRamme(symbol: "arrow.down", farge: .green, tittel: "Vipps fra nettsiden",
                      antall: n, fylt: true, hint: "Huk av og før alle") {
                Text(n == 0 ? "Overføringen til Arrangementer venter. Trykk og prøv igjen." : "Bilag og arrangement er klare. Du bare huker av.")
                    .foregroundStyle(.secondary)
            }
        }
        .buttonStyle(.plain)
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets(top: 5, leading: 0, bottom: 5, trailing: 0))
    }
    /// Fakturautkast (Tor 10.12.2026): åpner det første i samme side som i Salg (FakturaEditor)
    @ViewBuilder private var utkastFlis: some View {
        let u = utkast.rader
        Button { if let f = u.first { Task { await apneUtkast(f) } } } label: {
            FlisRamme(symbol: "doc.text.fill", farge: .teal, tittel: "Fakturautkast",
                      antall: u.count, fylt: true, hint: "Åpner det første utkastet") {
                HStack(spacing: 6) {
                    Text(u.count == 1 ? "Sjekk og lag faktura · \(u[0].kunde)" : "Ett om gangen · \(u[0].kunde) først")
                        .foregroundStyle(.secondary)
                    if henterUtkast { ProgressView() }
                }
            }
        }
        .buttonStyle(.plain)
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets(top: 5, leading: 0, bottom: 5, trailing: 0))
    }
    private func apneUtkast(_ u: Fakturautkastene.Rad) async {
        guard !henterUtkast else { return }
        henterUtkast = true
        defer { henterUtkast = false }
        do { aapentUtkast = try await utkast.hent(u) }
        catch { store.feil = "Fikk ikke åpnet utkastet: \(norskFeil(error))"; await utkast.last() }
    }
    private func finnKlare() async { await kb.finn(store: store, web: web, sm: m, disk: disk) }

    /// Flisene under «Alt er klart», i fast rekkefølge. iPhone: én per rad. Mac: to kolonner (`Flisrutenett`).
    @ViewBuilder private func klareFliser(_ klare: [OktStart]) -> some View {
        // Klare bilag er en flis som de andre, øverst (forsiden 1.07, Tor 11.12.2026: skisse A)
        if !kb.klare.isEmpty { klareBilagFlis }
        if !store.festGrupper.isEmpty { festFlis }
        if !m.vippsLinjer.isEmpty || !VippsOmforVenter.alle().isEmpty { vippsFlis }
        ForEach(klare, id: \.type) { o in flis(o) }
        // Søknader om utgiftsdekning lå bare i Innboks – «for usynlig» (Tor 8.12.2026)
        if !store.soknader.isEmpty { soknadFlis }
        if !utkast.rader.isEmpty { utkastFlis }
        if !store.data.a_betale.isEmpty { regningFlis }
    }

    /// Fakturerte linjer uten kvittering (Tor 15.12.2026, skisse A): åpner den eldste saken
    @ViewBuilder private var kvitteringFlis: some View {
        Button { if let f = kvitteringer.saker.first { sti.append(f) } } label: { KvitteringFlis() }
            .buttonStyle(.plain)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 5, leading: 0, bottom: 5, trailing: 0))
    }

    /// Flisene under «Må letes opp»
    @ViewBuilder private func manglerFliser(_ mangler: [OktStart]) -> some View {
        // Bilag uten betaling fra foreningens kontoer (Tor 12.12.2026, skissen)
        if !utenBetaling.isEmpty { utenBetalingFlis }
        if !kvitteringer.saker.isEmpty { kvitteringFlis }
        ForEach(mangler, id: \.type) { o in flis(o) }
    }

    var body: some View {
        bodyKjerne
    }

    // body er delt i biter så kompilatoren klarer den (15.12.2026) – rekkefølgen er den samme som før
    @ViewBuilder private var bodyKjerne: some View {
        NavigationStack(path: $sti) {
            bodyDel1
        }
        // Mac: sidemenyen er skjult så lenge økta ligger i stien – også når et bilag er åpnet oppå den
        .macOktSti(sti.count)
    }

    private var bodyDel1: some View {
        bodyDel1Lag2
    }

    // bodyDel1 er delt i biter så kompilatoren klarer den (15.12.2026) – rekkefølgen er den samme som før
    @ViewBuilder private var bodyDel1Kjerne: some View {
        List {
            bodyDel1Del1
        }
    }

    @ViewBuilder private var bodyDel1Del1: some View {
        if web.innlogget != true {
            Section {
                Button { visInnlogging = true } label: {
                    Label("Logg inn på Fiken", systemImage: "person.crop.circle.badge.checkmark")
                }
            } footer: {
                Text("Superføring hentes fra Fiken med din vanlige Fiken-innlogging. Bruk e-post og passord (Google-innlogging virker ikke inne i apper), og kryss av for «Husk meg».")
            }
        } else {
            // Feilen vises som banner øverst (feilBanner på skjermen), ikke rød tekst i lista (gk-regnskap-3-02)

            // Utbetalinger som venter på godkjenning i Fiken (Tor 7.12.2026): øverst, bare når det er noen
            if !utbetalinger.venter.isEmpty {
                Section {
                    GodkjennUtbetalingerKort(venter: utbetalinger.venter) { visGodkjenning = true }
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                }
            }

            // Fast toppseksjon (skisse B, Tor 11.12.2026): e-post og bilag i én rad, KI-sjekken under – hopper aldri
            EpostNedtelling(kb: kb)

            // Regnes én gang per tegning, ikke tre (status for alle linjene, gk-regnskap-3-05)
            let alle = handlinger
            let henterN = henter
            if !alle.isEmpty || !utenBetaling.isEmpty || !kvitteringer.saker.isEmpty || !store.soknader.isEmpty || !store.festGrupper.isEmpty || !m.vippsLinjer.isEmpty || !VippsOmforVenter.alle().isEmpty || !utkast.rader.isEmpty || !kb.klare.isEmpty || !store.data.a_betale.isEmpty {
                // Forsidens fliser (Tor 8.12.2026, skisse A): fylte fliser for det som er klart, grå for det som må letes opp
                let klare = alle.filter { $0.type != .trenger }
                let mangler = alle.filter { $0.type == .trenger }
                if !klare.isEmpty || !store.soknader.isEmpty || !store.festGrupper.isEmpty || !m.vippsLinjer.isEmpty || !VippsOmforVenter.alle().isEmpty || !utkast.rader.isEmpty || !kb.klare.isEmpty || !store.data.a_betale.isEmpty {
                    Section {
                        #if os(macOS)
                        Flisrutenett { klareFliser(klare) }
                        #else
                        klareFliser(klare)
                        #endif
                    } header: {
                        #if os(macOS)
                        Text("Alt er klart")
                        #else
                        Text("Alt er klart – bare sveip")
                        #endif
                    } footer: {
                        if henterN > 0 && mangler.isEmpty { Text("Henter Fikens forslag for \(medTall(henterN, "linje", "linjer"))") }
                    }
                }
                if !mangler.isEmpty || !utenBetaling.isEmpty || !kvitteringer.saker.isEmpty {
                    Section {
                        #if os(macOS)
                        Flisrutenett { manglerFliser(mangler) }
                        #else
                        manglerFliser(mangler)
                        #endif
                    } header: {
                        Text("Må letes opp")
                    } footer: {
                        if henterN > 0 { Text("Henter Fikens forslag for \(medTall(henterN, "linje", "linjer"))") }
                    }
                }
            } else if !m.laster && m.feil == nil && alleAktive.isEmpty && !m.kontoer.isEmpty {
                ContentUnavailableView("Alt er ført", systemImage: "checkmark.circle",
                                       description: Text("Regnskapet er à jour."))
                    .listRowBackground(Color.clear)
            }

            if !m.samlet.isEmpty {
                Section { AaretTopp() }

                Section {
                    // Verdi-lenker, ikke lenker med innhold: stien er bundet til «sti», og en lenke med innhold
                    // ble kastet ut når en linje inni ble åpnet (Tor 5.12.2026: «flasher og tilbake til start»)
                    NavigationLink(value: SuperforingSide.bankavstemming) {
                        Label("Kontroll mot banksaldo", systemImage: "checkmark.seal")
                    }
                    NavigationLink(value: SuperforingSide.kurs) {
                        Label("Fakturer kurs og viderefakturering", systemImage: "paperplane")
                    }
                    NavigationLink(value: SuperforingSide.alleLinjer) {
                        LabeledContent {
                            Text("\(alleAktive.count)")
                        } label: {
                            Label("Alle linjer", systemImage: "list.bullet")
                        }
                    }
                } header: {
                    Text("Før året kan lukkes")
                } footer: {
                    Text("Regnskapet kan lukkes når alle linjene er ført, saldoen stemmer med banken og kursene er fakturert.")
                }
            }
        }
    }

    private var bodyDel1Lag1: some View {
        bodyDel1Kjerne
        .navigationTitle("Superføring")
        .toolbar { InnstillingerKnapp() }   // forslag 20.12.2026: tannhjul på alle fanene
        .feilBanner($m.feil, sted: "regnskap superføring") { Task { await m.last() } }
        .navigationSubtitle(m.laster ? "Henter fra Fiken" : undertittel)
        .navigationDestination(for: Banklinje.self) { BanklinjeView(linje: $0) }
        .navigationDestination(for: Soknad.self) { SoknadView(soknad: $0) }
        .navigationDestination(for: ABetale.self) { KjopDetaljView(k: $0) }
        .navigationDestination(for: KvitteringSak.self) { KvitteringSakView(sakId: $0.id) }
        .navigationDestination(for: KontingentValg.self) { KontingentView(dato: $0.dato, linjer: $0.linjer) }
        .navigationDestination(for: SuperforingSide.self) { side in
            switch side {
            // Samme liste og design som fanen Regnskap (Tor 12.12.2026: aldri samme side to ganger)
            case .alleLinjer: Banklinjeliste(tittel: "Alle linjer", alltidAlleKontoer: true) { sti.append($0) }
            case .bankavstemming: BankavstemmingView()
            case .kurs: KursOversikt()
            case .festVedlegg: FestVedleggView()
            case .vipps: VippsSamleView()
            case .lesSelv: LesSelvView()
            case .grundig: GrundigKISjekkView()
            case .utenBetaling: UtenBetalingView()
            }
        }
        .navigationDestination(for: KlareBilagStart.self) { s in
            KlareBilagOkt(start: s) { neste in
                sti = NavigationPath()
                if let neste { sti.append(neste) }
            }
        }
        .navigationDestination(for: OktStart.self) { s in
            OktView(start: s) { neste in
                sti = NavigationPath()
                if let neste { sti.append(neste) }
            }
        }
        // Det som ikke bygger på hverandre, hentes samtidig (ytelse 2026-12-22-yt-regnskap-25: før sju ting etter hverandre).
        // Letingen etter klare bilag venter på banklinjene og bilagene, som før.
        .oppdaterbar {
            async let poeng: Void = m.hentPoeng()
            async let godkjenning: Void = utbetalinger.last(web: web)
            async let utkastene: Void = utkast.last()
            async let saker: Void = kvitteringer.last()
            await m.last(samleNye: true)
            await store.last()
            await finnKlare()
            await poeng; await godkjenning; await utkastene; await saker
        }
        .toolbar {
            if web.innlogget == true {
                ToolbarItem(placement: .soyleTopp) {
                    Menu {
                        if m.kontoer.count > 1 {
                            Picker("Bankkonto", selection: $m.valgt) {
                                ForEach(m.kontoer) { k in
                                    Text(m.menynavn(k)).tag(Bankkontovalg?.some(k))
                                }
                            }
                            Divider()
                        }
                        Button("Logg ut av Fiken", systemImage: "rectangle.portrait.and.arrow.right", role: .destructive) {
                            Task { await web.loggUt() }
                        }
                    } label: {
                        Label("Bankkonto", systemImage: "building.columns")
                    }
                }
                if let start {
                    ToolbarItem(placement: .soyleBunn) {
                        Button("Start", systemImage: "play.fill") { start() }
                            .buttonStyle(.borderedProminent)
                    }
                }
            }
        }
        .sheet(item: $aapentUtkast, onDismiss: { Task { await utkast.last() } }) { FakturaEditor(mal: $0).arkStorrelse() }
        .sheet(isPresented: $visInnlogging) { FikenInnlogging { Task { await m.last(samleNye: true) } }.arkStorrelse() }
        .sheet(isPresented: $visGodkjenning, onDismiss: { Task { await utbetalinger.last(web: web) } }) {
            NavigationStack {
                FikenBetalingsside(kjopId: nil, regningId: nil, app: "regnskap", sti: "utbetalingsoversikt/") {}
            }
        }
    }

    private var bodyDel1Lag2: some View {
        bodyDel1Lag1
        .sheet(isPresented: Binding(get: { m.maanedFerdig != nil && sti.isEmpty }, set: { if !$0 { m.maanedFerdig = nil } })) {
            if let f = m.maanedFerdig {
                NavigationStack {
                    List {
                        MaanedFortInnhold(ym: f, linjer: m.poeng.linjerIDag) { neste in
                            m.maanedFerdig = nil
                            sti.append(neste)
                        }
                    }
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Ferdig") { m.maanedFerdig = nil } } }
                }
                .presentationDetents([.medium, .large])
                .arkStorrelse()
            }
        }
        .task {
            if web.innlogget == nil { await web.sjekk(forny: true) }
            // Poeng, utbetalinger og utkast hentes samtidig med banklinjene; klare bilag venter bare på banklinjene (yt-regnskap-25)
            async let poeng: Void = m.hentPoeng()
            async let godkjenning: Void = utbetalinger.last(web: web)
            async let utkastene: Void = utkast.last()
            if web.innlogget == true, m.linjer.isEmpty { await m.last(samleNye: true) }
            await finnKlare()
            await poeng; await godkjenning; await utkastene
        }
        .onChange(of: fase) { _, ny in if ny == .active { Task { await utbetalinger.last(web: web) } } }
        .onChange(of: store.data.innboks.map(\.document_id)) { _, _ in Task { await finnKlare() } }
        // Nye KI-forslag til kontoene: klare bilag får riktig konto med en gang (Tor 11.12.2026)
        .onChange(of: ki.forslag) { _, _ in Task { await finnKlare() } }
        .onChange(of: m.valgt) { gammel, _ in if gammel != nil { m.detaljer = [:]; Task { await m.last() } } }
        .onChange(of: web.innlogget) { _, ny in
            if ny == true { Task { await utbetalinger.last(web: web) } }
            if ny == true, m.linjer.isEmpty { Task { await m.last(samleNye: true); await finnKlare() } }
        }
    }



}

#if os(macOS)
/// Flisene på forsiden i to kolonner på Mac, så forsiden får plass uten å rulle. iPhone har dem rett i lista, én per rad
/// (skissen for Mac-utgaven, Tor 12.12.2026).
struct Flisrutenett<Innhold: View>: View {
    @ViewBuilder let innhold: () -> Innhold

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 10) { innhold() }
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 5, leading: 0, bottom: 5, trailing: 0))
    }
}
#endif

/// Selve flisen – felles for handlingene og søknadene, så alle flisene på forsiden ser like ut
struct FlisRamme<Under: View>: View {
    let symbol: String
    let farge: Color
    let tittel: String
    let antall: Int
    let fylt: Bool
    let hint: String
    @ViewBuilder let under: () -> Under

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.body.weight(.semibold))
                .foregroundStyle(fylt ? .white : farge)
                .frame(width: 38, height: 38)
                .background(fylt ? farge : farge.opacity(0.2), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(tittel).font(.headline).foregroundStyle(.primary)
                under().font(.subheadline)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text("\(antall)").font(.title.weight(.semibold)).monospacedDigit()
                .contentTransition(.numericText(value: Double(antall)))
                .layoutPriority(1)
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
        .background(fylt ? farge.opacity(0.16) : Color(.secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 14))
        .overlay {
            if fylt { RoundedRectangle(cornerRadius: 14).strokeBorder(farge.opacity(0.45), lineWidth: 1) }
        }
        .contentShape(RoundedRectangle(cornerRadius: 14))
        .accessibilityElement(children: .combine)
        .accessibilityHint(hint)
    }
}

/// En stor handlingsknapp på forsiden, som smartlistene øverst i Påminnelser: symbol, antall, hva og hvordan
struct HandlingFlis: View {
    let type: Okttype
    let antall: Int
    var inn = 0
    var ut = 0

    /// Fylt farge = alt er klart; grå = må letes opp (Tor 8.12.2026, skisse A)
    private var fylt: Bool { type != .trenger }
    private var minutter: Int { max(1, Int((Double(antall * type.sekunder) / 60).rounded())) }

    var body: some View {
        FlisRamme(symbol: type.symbol, farge: type.farge, tittel: type.tittel, antall: antall, fylt: fylt,
                  hint: "Starter med én linje om gangen") { undertekst }
    }

    @ViewBuilder private var undertekst: some View {
        switch type {
        case .klare: Text("Alt er funnet · ca. \(minutter) min").foregroundStyle(.secondary)
        case .bilag: Text("Bilag funnet · ca. \(minutter) min").foregroundStyle(.secondary)
        default:
            HStack(spacing: 4) {
                if inn > 0 { Text("\(Image(systemName: "arrow.down")) \(inn) inn").foregroundStyle(.teal) }
                if inn > 0 && ut > 0 { Text("·").foregroundStyle(.secondary) }
                if ut > 0 { Text("\(Image(systemName: "arrow.up")) \(ut) ut").foregroundStyle(.orange) }
            }
        }
    }
}

/// Banklinje med status under – brukes på kontingentsiden. («Alle linjer» er nå samme liste som fanen Regnskap:
/// `Banklinjeliste` i FikenSuperforing.swift, Tor 12.12.2026.)
struct LinjeRad: View {
    let l: Banklinje
    let status: Linjestatus

    /// Status-merket: grønt = klar / bilag funnet, oransje = sjekk forslaget
    private var hint: (String, String?)? {
        switch status {
        case .henter: nil
        case .klar(let navn, let h): ("\(h.etikett): \(navn)", "ok")
        case .kobleSjekk(let navn, _, let hvorfor): ("\(navn)? \(hvorfor)", "sjekk")
        case .bilag(let d, _): ("Bilag funnet: \(Bilagsnavn.tittel(d))", "ok")
        case .betaling(let navn, _, let h): ("Betaling til \(navn)? \(h)", "sjekk")
        case .trenger: ("Mangler bilag", nil)
        }
    }

    // Felles banklinjerad (Tor 13.12.2026)
    var body: some View {
        BanklinjeRad(l: l, merke: hint?.0, merkeArt: hint?.1)
    }
}

/// Det appen kobler en klar linje mot, så Tor kan se at det stemmer
struct Kobling {
    let navn: String
    /// «Kjøp» eller «Betaling av kjøp»
    let hva: String
    let dato: String?
    let belop: Double?
    let tekst: String
    /// Hva som stemmer (grønt) og hva som avviker (oransje)
    let sjekker: [(tekst: String, ok: Bool)]
}

extension SuperforingModell {
    func kobling(_ l: Banklinje) -> Kobling? {
        guard case .klar(let navn, let h) = status(l), let d = detaljer[l.id] else { return nil }
        let a = d["aktivtForslag"]
        switch h {
        case .leggTil:
            let e = a["eksisterendePosteringslinjeForslag"]
            let pl = e["bkbfPosteringLinjer"].a
            let sum = e["sumLinjer"].d
            let dato = pl.first?["dato"].s
            let tekst = pl.compactMap { $0["posteringTekst"].s }.filter { !$0.isEmpty }.joined(separator: " · ")
            return Kobling(navn: navn, hva: "Registrert kjøp", dato: dato, belop: sum, tekst: tekst, sjekker: [
                (abs((sum ?? 0) - l.kroner) < 0.005 ? "Samme beløp" : "Annet beløp", abs((sum ?? 0) - l.kroner) < 0.005),
                (dato == l.dato ? "Samme dato" : "Annen dato", dato == l.dato),
            ])
        case .betaling(_, let rest, _):
            let hd = a["handel"]
            let tekst = hd["linjer"].a.compactMap { $0["beskrivelse"].s }.filter { !$0.isEmpty }.joined(separator: " · ")
            let restOk = abs(rest - abs(l.kroner)) < 0.005
            return Kobling(navn: navn, hva: "Ubetalt kjøp", dato: hd["dato"].s, belop: hd["totalBruttoNok"].d, tekst: tekst, sjekker: [
                (restOk ? "Beløpet dekker det som gjenstår" : "Gjenstår \(kr(rest))", restOk),
                (a["motpartSammenligning"]["kortForklaring"].s ?? "Samme mottaker", true),
            ])
        }
    }
}

/// «Legg til alle klare»: hver rad viser banklinjen og kjøpet den kobles mot, side om side,
/// så Tor kan kontrollere forslaget. Alle klare er med til Tor tar dem bort – også de som blir
/// klare mens arket er åpent (før ble de stående uten hake).
struct LeggTilAlleView: View {
    /// Linjene som kan bli klare (alt unntatt kontingent og ignorerte)
    let kandidater: [Banklinje]
    @EnvironmentObject var m: SuperforingModell
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var lukk
    @State private var fravalgt = Set<Int>()
    @State private var bekreft = false
    @State private var jobber = false
    @State private var ferdig = 0
    @State private var antall = 0
    @State private var feil: [String] = []
    /// Feilene som banner øverst (gk-regnskap-3-02)
    @State private var feilTekst: String?

    private var klare: [Banklinje] { kandidater.filter { m.status($0).erKlar } }
    private var henter: Int { kandidater.filter { if case .henter = m.status($0) { return true }; return false }.count }
    private var valgte: [Banklinje] { klare.filter { !fravalgt.contains($0.id) } }

    var body: some View {
        NavigationStack {
            List {
                if henter > 0 {
                    Section {
                        HStack { ProgressView(); Text("Henter Fikens forslag for \(medTall(henter, "linje", "linjer")) til").foregroundStyle(.secondary) }
                    } footer: {
                        Text("Blir noen av dem klare, kommer de med i lista – avkrysset.")
                    }
                }
                Section {
                    ForEach(klare) { l in rad(l) }
                } header: {
                    Text("\(valgte.count) av \(klare.count) blir lagt til")
                } footer: {
                    Text("Øverst står banklinjen, under den kjøpet i Fiken den kobles mot. Trykk på sirkelen for å ta en linje ut, eller på linjen for å se hele forslaget med bilag.")
                }
                if jobber { Section { ProgressView(value: Double(ferdig), total: Double(max(antall, 1))) } }
            }
            .navigationTitle("Legg til alle klare")
            .tittelInline()
            .navigationDestination(for: Banklinje.self) { BanklinjeView(linje: $0) }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Lukk") { lukk() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Legg til \(valgte.count)") { bekreft = true }.disabled(valgte.isEmpty || jobber)
                }
            }
            .confirmationDialog("Legge til \(medTall(valgte.count, "linje", "linjer"))?", isPresented: $bekreft, titleVisibility: .visible) {
                Button("Legg til \(medTall(valgte.count, "linje", "linjer")) og kvitter ut") { Task { await kjor() } }
                Button("Avbryt", role: .cancel) {}
            }
            .interactiveDismissDisabled(jobber)
            // Prøv igjen henter bare forslagene på nytt: en linje som feilet etter tidsavbrudd kan være ført i Fiken
            .feilBanner($feilTekst, sted: "regnskap legg til alle klare") { Task { await m.last() } }
        }
    }

    @ViewBuilder private func rad(_ l: Banklinje) -> some View {
        let med = !fravalgt.contains(l.id)
        HStack(alignment: .top, spacing: 12) {
            Button {
                if med { fravalgt.insert(l.id) } else { fravalgt.remove(l.id) }
            } label: {
                Image(systemName: med ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(med ? Color.accentColor : .secondary)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(med ? "Tas med – trykk for å ta ut" : "Tas ikke med – trykk for å ta med")
            .sensoryFeedback(.selection, trigger: med)

            NavigationLink(value: l) { KoblingVisning(l: l, k: m.kobling(l)) }
        }
        .opacity(med ? 1 : 0.55)
    }

    private func kjor() async {
        let liste = valgte
        jobber = true
        defer { jobber = false }
        ferdig = 0
        antall = liste.count
        feil = []
        feilTekst = nil
        for l in liste {
            guard case .klar(let navn, let h) = m.status(l) else { continue }
            do { try await m.utfor(l, h) } catch { feil.append("\(navn) \(kr(l.kroner)): \(norskFeil(error))") }
            ferdig += 1
        }
        let ok = ferdig - feil.count
        // Feilene står i banneret øverst i arket – boblen er bare for kvitteringen
        if feil.isEmpty { store.melding = "\(medTall(ok, "linje", "linjer")) lagt til og kvittert ut."; lukk(); return }
        feilTekst = (ok > 0 ? "\(ok) lagt til. " : "") + "Feilet for \(feil.count): " + feil.joined(separator: " · ")
    }
}

/// Banklinjen over kjøpet den kobles mot
struct KoblingVisning: View {
    let l: Banklinje
    let k: Kobling?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            // Felles banklinjerad (Tor 13.12.2026)
            BanklinjeRad(l: l)
            if let k {
                Divider()
                // Felles bilagsrad (Tor 13.12.2026): det banklinja kobles mot, med det som stemmer under
                BilagRad(b: BilagVis(nokkel: "kobling:\(l.id)", tittel: k.navn,
                                     fra: k.tekst.isEmpty ? k.hva : "\(k.hva) · \(k.tekst)", info: nil,
                                     reserveBelop: k.belop, reserveDato: k.dato)) {
                    HStack(spacing: 10) {
                        ForEach(k.sjekker.indices, id: \.self) { i in
                            let s = k.sjekker[i]
                            Label(s.tekst, systemImage: s.ok ? "checkmark" : "exclamationmark.triangle")
                                .foregroundStyle(s.ok ? .green : .orange)
                        }
                    }
                    .font(.caption)
                    .labelStyle(.titleAndIcon)
                }
            }
        }
        .padding(.vertical, 4)
    }
}

extension Klarhandling {
    var etikett: String {
        switch self {
        case .leggTil: "Legg til"
        case .betaling: "Betaling"
        }
    }
}

/// Undersider i Superføring som åpnes med verdi-lenker (så de blir i stien)
enum SuperforingSide: Hashable { case alleLinjer, bankavstemming, kurs, festVedlegg, vipps, lesSelv, utenBetaling, grundig }

struct KontingentValg: Identifiable, Hashable {
    let dato: String
    let linjer: [Banklinje]
    var id: String { dato }
}
