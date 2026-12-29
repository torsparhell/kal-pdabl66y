import Foundation
import UserNotifications
#if os(macOS)
import AppKit
#endif

// MARK: - Spill og eksperimenter (Tor 3.12.2026)
//
// Tor vil ha mer dopamin av å gjøre gjøremål, og vil teste hva som faktisk virker for ham.
// Hver spillfunksjon er et eksperiment med tommel opp/ned og en objektiv måling:
//  - Svar: en liten boble spør av og til «hjalp dette?» (maks én gang per eksperiment per dag, maks tre om dagen).
//  - Fortsatte: tok han en ny oppgave innen 10 minutter etter at det skjedde? Sammenlignes med vanlig.
//  - Dager med og uten: gull og kombo er på noen dager og av andre (fast per dag, likt på alle enheter),
//    så vi kan se om han lukker flere oppgaver de dagene de er på.
// Alt lagres i tabellen spill_logg. Innstillingene (Auto/På/Av) ligger i config-raden «gjoreliste-innstillinger».

enum Eksperiment: String, CaseIterable, Identifiable {
    case dagsmal, ajour, gull, kombo, sortering, merke
    var id: String { rawValue }

    var navn: String {
        switch self {
        case .dagsmal: return "Dagsmål: mer ut enn inn"
        case .ajour: return "Ajour-dato"
        case .gull: return "Gull ×3"
        case .kombo: return "Kombo"
        case .sortering: return "Sorteringsrunde"
        case .merke: return "Merke på ikonet"
        }
    }
    var symbol: String {
        switch self {
        case .dagsmal: return "arrow.down.right.circle"
        case .ajour: return "target"
        case .gull: return "sparkles"
        case .kombo: return "bolt.fill"
        case .sortering: return "rectangle.stack"
        case .merke: return "app.badge"
        }
    }
    var forklaring: String {
        switch self {
        case .dagsmal: return "Dagsmålet følger typen dag, for eksempel kontordag, togdag eller helg. Det øker litt etter en dag du når det, og går aldri ned. Gjort og strøket teller likt. Av: 100 poeng som før."
        case .ajour: return "Datoen du blir ajour med alt i tempoet ditt den siste uka (unna minus nye, de nyeste dagene veier mest). Vokser bunken, står det hvor mange flere du må gjøre om dagen for at den skal slutte å vokse. Hver oppgave du gjør eller stryker flytter den nærmere."
        case .gull: return "Av og til gir en oppgave tredobbelt poeng, omtrent hver åttende."
        case .kombo: return "Tre eller flere oppgaver med under 10 minutter mellom gir bonus: +5, +10, +15, +20."
        case .sortering: return "Nye oppgaver fra Claude sorteres som kort: behold, ikke nå eller stryk. 20 om gangen."
        case .merke: return "Et lite tall på app-ikonet med hvor mange oppgaver som er igjen til dagsmålet. Det synker for hver oppgave og forsvinner når målet er nådd. Aldri hele bunken. Krever at dagsmålet er på."
        }
    }
    /// Første setning av forklaringen – resten vises med et trykk i Innstillinger
    var kortForklaring: String {
        let f = forklaring
        guard let r = f.range(of: ". ") else { return f }
        return String(f[..<r.lowerBound]) + "."
    }
    /// Gull og kombo er på noen dager og av andre i Auto, så vi kan sammenligne dagene.
    var tilfeldig: Bool { self == .gull || self == .kombo }
}

/// Planen Supabase regner ut hver natt: hvor mye bunken skal ned i dag, og grensene for målet.
struct DagsmalPlan: Codable, Equatable {
    var dag: String
    var ned: Int
    var min: Int?
    var maks: Int?
    var ajour: String?
    /// Farten ajour-datoen regnes med: dagsmålets fart uten frist-press, over 14 hele dager (Tor 15.12.2026)
    var ajour_fart: Double?
    /// Forventet antall «løse» oppgaver i dag (poeng fra Regnskap, Fiken, Brev o.l.), lagt oppå planen for bunken (Tor 10.12.2026)
    var lose: Int?
    /// Snittpoeng for ett gjøremål – så mange løse poeng blir én oppgave unna
    var poeng_per_oppgave: Int?
    static func lagret() -> DagsmalPlan? {
        guard let d = UserDefaults.standard.data(forKey: "dagsmalPlan") else { return nil }
        return try? JSONDecoder().decode(DagsmalPlan.self, from: d)
    }
}

struct SpillHendelse: Codable, Identifiable, Hashable {
    var id: String
    var at: String?
    var dag: String
    var eksperiment: String
    var hendelse: String          // utlost, spurt, svar, ignorert, runde
    var verdi: Int?
    var task_id: String?
}

/// Spørsmålet i boblen nederst.
struct Sporsmal: Identifiable, Equatable {
    let id = UUID()
    let eks: Eksperiment
    let tekst: String
}

/// Det et eksperiment har målt (for Innstillinger og Claudes søndagsrapport).
struct SpillStat {
    var opp = 0, ned = 0, ignorert = 0, utlost = 0
    var fortsatte: Double?        // andel av gangene det skjedde som ble fulgt av en ny oppgave innen 10 min
    var vanlig: Double?           // samme andel for alle oppgaver (sammenligning)
    var dagerPa = 0, dagerAv = 0
    var snittPa: Double?, snittAv: Double?
    var siste: [Int] = []         // svarene de siste dagene (1/-1), eldst først
}

enum SortValg { case behold, imorgen, stryk }

private func nn<T>(_ x: T?) -> Any { x.map { $0 as Any } ?? NSNull() }

extension Store {
    static let startSpill = "2026-12-03"
    /// Bonuspoeng som ikke er «noe gjort»: spillbonus, arkivert e-post og tom innboks i Brev.
    static func bareBonus(_ id: String) -> Bool { id.hasPrefix("spill-") || id.hasPrefix("utsatt-") || id.hasPrefix("brev-arkiv-") || id.hasPrefix("brev-tom-") || id.hasPrefix("hjemme-") }

    // MARK: På eller av

    func modus(_ e: Eksperiment) -> String { settings.spill[e.rawValue] ?? "auto" }

    func aktiv(_ e: Eksperiment, dag: String? = nil) -> Bool {
        // Kombo er fjernet (Tor 18.12.2026: «ikke noe særlig motiverende bare irriterende»)
        if e == .kombo { return false }
        switch modus(e) {
        case "av": return false
        case "pa": return true
        default:
            guard e.tilfeldig else { return true }
            // Fast for dagen og likt på alle enheter: på ca. 7 av 10 dager
            var h: UInt64 = 5381
            for b in "\(dag ?? today)-\(e.rawValue)".utf8 { h = (h &* 33) &+ UInt64(b) }
            return h % 10 < 7
        }
    }

    // MARK: Dagsmål og ajour

    /// Lokal dag (yyyy-MM-dd) for et tidspunkt fra databasen.
    func lokalDag(_ iso: String?) -> String? {
        guard let iso else { return nil }
        if let d = ISO8601DateFormatter.flex(iso) { return Day.isoHusket(d) }
        return String(iso.prefix(10))
    }
    /// Nye gjøremål en dag. Biter av en oppgave som er delt opp (origin «oppdelt») er ikke nye.
    func innPaDag(_ dag: String) -> Int { tasks.filter { !isChore($0) && $0.origin != "oppdelt" && tellerDag($0.created_at) == dag }.count }
    /// Dagen en ny oppgave teller som «inn» (Tor 17.12.2026): kom den etter at dagsmålet var nådd den dagen, teller den
    /// som neste dags – så dagsmålet og ajour-datoen ikke flytter seg jo mer han jobber.
    func tellerDag(_ iso: String?) -> String? {
        guard let d = lokalDag(iso) else { return nil }
        guard let iso, let k = naddKart[d], let tid = ISO8601DateFormatter.flex(iso), let nadd = ISO8601DateFormatter.flex(k),
              tid >= nadd else { return d }
        return Day.add(d, 1)
    }
    /// Husker øyeblikket appen så dagsmålet nådd, hvis serveren ikke har gjort det ennå.
    func huskNadd() {
        guard naddKart[today] == nil else { return }
        naddKart[today] = ISO8601DateFormatter().string(from: Date())
        UserDefaults.standard.set(naddKart, forKey: "dagsmalNadd")
    }
    /// Poeng som ikke hører til et gjøremål: Regnskap, Fiken-telleren, arkivert e-post o.l. Ikke spillbonus
    /// (den kommer av gjøremål) og ikke Brev-svar (teller alt som én oppgave hver).
    static func losePoengKilde(_ id: String) -> Bool { !id.hasPrefix("spill-") && !id.hasPrefix("utsatt-") && !id.hasPrefix("brev-svar-") && !id.hasPrefix("chore-") && !id.hasPrefix("hjemme-") }
    /// Husarbeid gjort en dag: hvert trykk teller som én oppgave unna i dagsmålet (Tor 15.12.2026), ikke som løse poeng.
    /// Teller også i ajour-farten: får han unna husarbeidet, har han mer tid til resten (Tor 15.12.2026).
    /// Bonusen for en fullført kjede (chore_log kind «bonus», wins-teksten «Hele kjeden: …») er poeng, ikke noe gjort –
    /// den teller ikke som husarbeid i dagsmålet eller ajour (feiljakt 2026-12-16). Poengene står som før.
    static let kjedeBonusTekst = "Hele kjeden: "
    func husarbeidGjort(on dag: String) -> Int {
        let bonus = Set(chores.filter { $0.kind == "bonus" }.map { "chore-" + $0.id })
        var n = wins.filter { $0.d == dag && $0.id.hasPrefix("chore-") && !bonus.contains($0.id)
            && !($0.t ?? "").hasPrefix(Self.kjedeBonusTekst) }.count
        for t in tasks where isChore(t) {
            let log = t.log ?? []
            n += log.filter { $0 == dag }.count
            if t.done == true, lokalDag(t.done_at) == dag, !log.contains(dag) { n += 1 }
        }
        return n
    }
    func losePoeng(on dag: String) -> Int {
        wins.filter { $0.d == dag && Self.losePoengKilde($0.id) }.reduce(0) { $0 + max(0, $1.pts ?? 15) }
    }
    /// Løse poeng fyller en usynlig oppgave; hver gang den er full (snittpoeng for et gjøremål),
    /// teller den som én oppgave unna i dagsmålet (Tor 10.12.2026). Samme regning som dagsmal_lose() i Supabase.
    func loseOppgaver(on dag: String) -> Int { losePoeng(on: dag) / max(1, dagsmalPlan?.poeng_per_oppgave ?? 35) }
    /// Unna en dag: gjøremål gjort eller strøket, svar i Brev, husarbeid og løse poeng (`medLose: false` = bare det som får bunken ned).
    /// Unna i dagsmålet teller også oppgaver lagt bort ut av lista (Tor 19.12.2026). Ikke i ajour – bunken er like stor.
    func lukket(on dag: String, medLose: Bool = true) -> Int { lukketEkte(on: dag) + (medLose ? loseOppgaver(on: dag) + husarbeidGjort(on: dag) + utsattPaDag(dag) : 0) }
    func utsattPaDag(_ dag: String) -> Int { wins.filter { $0.d == dag && $0.id.hasPrefix("utsatt-") }.count }
    // MARK: Handlelista (Tor 21.12.2026, skisse 3A)

    /// Poengene raden «Handle N ting» viser, og som gis når alt på handlelista er krysset av.
    static let handlePoengVerdi = 15

    /// Gir handlelista (felles/Handle) Gjørelistes innlogging. Kalles én gang ved oppstart.
    /// Poengene gis av databasen (triggeren hjem_liste_handle_poeng) når Tor krysser av siste vare, uansett app,
    /// og kommer hit som en vanlig wins-rad («Handlet N ting»).
    static func koblHandle() {
        // Uten nett kan nøkkelen ikke fornyes: da brukes den gamle, så lista sier «Uten nett» (ikke «ikke logget inn», som
        // ikke vises noe sted her) – kontroll 22.12.2026
        // Må han logge inn eller skrive koden, er svaret nil: køen i handlelista venter
        HandleOppsett.tilgang = { if let t = try? await API.shared.token() { return t }; return API.shared.isLoggedIn ? API.shared.session?.access_token : nil }
    }

    /// Å legge bort en oppgave så den forsvinner fra lista, teller i dagsmålet og gir en tredjedel av poengene
    /// (Tor 19.12.2026: «jeg har fått lista til å krympe»). Én gang per oppgave per dag, og ikke når den bare
    /// flyttes én dag fram. Gir id-en på poengene, så Angre kan ta dem bort igjen.
    func utsattPoeng(_ t: TaskRow, til: String) async -> String? {
        guard !isChore(t), Day.diff(til, today) >= 2 else { return nil }
        let id = "utsatt-\(t.id)-\(today)"
        guard !wins.contains(where: { $0.id == id }) else { return nil }
        let p = max(1, pts(t) / 3)
        let tekst = "Lagt bort: \(t.t)"
        wins.append(Win(id: id, d: today, pts: p, t: tekst, at: Day.nowISO()))
        await iKo(.settInn("wins", id, ["id": id, "t": tekst, "d": today, "pts": p, "src": "utsatt"]))
        return id
    }
    /// Gjøremål gjort eller strøket en dag (husarbeid er holdt utenfor, som i tilfanget).
    func lukketEkte(on dag: String) -> Int {
        var n = 0
        for t in tasks where !isChore(t) {
            let log = t.log ?? []
            n += log.filter { $0 == dag }.count
            if (t.done == true || t.dropped == true), lokalDag(t.done_at) == dag, !log.contains(dag) { n += 1 }
        }
        // Svar på e-post i Brev teller som «ut» i dagsmålet (Tor 3.12.2026)
        n += wins.filter { $0.d == dag && $0.id.hasPrefix("brev-svar-") }.count
        return n
    }
    /// Dagens plan, hvis den gjelder i dag.
    var planIdag: DagsmalPlan? { dagsmalPlan.flatMap { $0.dag == today ? $0 : nil } }
    var dagsmal: Int {
        guard let p = planIdag else { return min(20, max(8, innPaDag(today) + 5)) }
        return min(p.maks ?? 20, max(p.min ?? 6, innPaDag(today) + p.ned)) + (p.lose ?? 0)
    }

    /// Fremdriften mot dagsmålet, slik toppen viser den.
    func malStatus() -> (verdi: Int, mal: Int, tekst: String, nadd: Bool) {
        if aktiv(.dagsmal) {
            let l = lukket(on: today), m = dagsmal
            if l >= m { huskNadd() }
            return (l, m, l >= m ? "Dagsmålet er nådd" : "\(m - l) oppgaver til dagsmålet", l >= m)
        }
        let p = todayStats().p
        return (p, goal, "\(goal - p) til dagsmålet", p >= goal)
    }

    private var apneAlle: [TaskRow] { tasks.filter { !isChore($0) && $0.done != true && $0.dropped != true && $0.e == nil && !erLangtBort($0) } }
    /// Åpne gjøremål ajour-datoen regnes på. De som kom etter at dagsmålet var nådd i dag, hører til i morgen (etterMal).
    var apneGjoremal: Int { apneAlle.filter { ($0.created_at == nil) || (tellerDag($0.created_at) ?? today) <= today }.count }
    var etterMal: Int { apneAlle.filter { (tellerDag($0.created_at) ?? today) > today }.count }
    /// Lagt bort lenge en dag (unna i ajour) og kommet tilbake en dag (ny i ajour) – Tor 15.12.2026.
    func langBortPaDag(_ dag: String) -> Int { tasks.filter { $0.lang_bort == dag }.count }
    func langTilbakePaDag(_ dag: String) -> Int {
        tasks.filter { t in
            guard let til = t.lang_til, til == dag, til <= today else { return false }
            if t.done == true || t.dropped == true, let l = lokalDag(t.done_at), l < til { return false }
            return true
        }.count
    }

    /// Ekte ajour-dato (Tor 15.12.2026): åpne oppgaver delt på det du faktisk får ned bunken per dag (unna, også
    /// husarbeid, minus inn). Tempoet er de siste 7 dagene der de nyeste veier mest (i går 7, dagen før 6 … 1), og det du
    /// gjør i dag teller med en gang (vekt 7) – så du ser effekt mens du jobber, og datoen hopper ikke over natta.
    /// Vokser bunken: nil (da vises `ajourMangler()` i stedet). `ekstra` = så mange flere gjort i dag.
    private func nettoDag(_ d: String) -> Int {
        lukket(on: d, medLose: false) + husarbeidGjort(on: d) + langBortPaDag(d) - innPaDag(d) - langTilbakePaDag(d)
    }
    private func nettoPerDag() -> Double {
        if let m = nettoMinne, m.dag == today, m.nadd == naddKart { return m.verdi }
        var sum = 7.0 * Double(nettoDag(today))
        for i in 1...7 { sum += Double(8 - i) * Double(nettoDag(Day.add(today, -i))) }
        nettoMinne = (today, naddKart, sum / 28)
        return sum / 28
    }
    private func ajourDato(apne: Int, ekstra: Int, netto: Double) -> String? {
        let igjen = max(0, apne - ekstra)
        if igjen == 0 { return today }
        let fart = netto + 7.0 * Double(ekstra) / 28
        guard fart > 0 else { return nil }
        return Day.add(today, Int((Double(igjen) / fart).rounded(.up)))
    }
    func ajourDato() -> String? { ajourDato(apne: apneGjoremal, ekstra: 0, netto: nettoPerDag()) }
    /// «21. des» for en dag.
    func kortDato(_ d: String) -> String {
        let dt = Day.parse(d)
        let c = Calendar.current
        let mnd = ["jan", "feb", "mar", "apr", "mai", "jun", "jul", "aug", "sep", "okt", "nov", "des"][c.component(.month, from: dt) - 1]
        return "\(c.component(.day, from: dt)). \(mnd)"
    }
    /// Pila ved Ajour (Tor 19.12.2026): dagens ajour-dato mot den for tre dager siden (eller den eldste av de siste
    /// tre dagene), så pila ikke hopper for hver oppgave som kommer inn. -1 = datoen kommer nærmere (du tar innpå),
    /// 1 = den flytter seg lenger fram, 0 = uendret (vises som likhetstegn, Tor 19.12.2026), nil = ingen historikk ennå.
    /// Datoene lagres per dag på enheten.
    func ajourTrend() -> Int? {
        guard apneGjoremal > 0, let na = ajourDato() else { return nil }
        let hist = (UserDefaults.standard.dictionary(forKey: Self.ajourNokkel) as? [String: String]) ?? [:]
        // Pila skal alltid synes (Tor 21.12.2026: «mangler pil»): ser en uke bakover, og uten historikk på denne
        // maskinen (ny Mac, nylig installert) står den rett fram til i morgen
        guard let før = [3, 2, 1, 4, 5, 6, 7].lazy.compactMap({ hist[Day.add(self.today, -$0)] }).first else { return 0 }
        let d = Day.diff(na, før)
        return d >= 1 ? 1 : (d <= -1 ? -1 : 0)
    }
    static let ajourNokkel = "gjoreliste.ajourHist"
    /// Lagrer dagens ajour-dato. Kalles når lista endres (publishWidget), ikke mens skjermen tegnes – det hakket (19.12.2026).
    func lagreAjour() {
        guard apneGjoremal > 0, let na = ajourDato() else { return }
        var hist = (UserDefaults.standard.dictionary(forKey: Self.ajourNokkel) as? [String: String]) ?? [:]
        guard hist[today] != na else { return }
        hist[today] = na
        let grense = Day.add(today, -10)
        hist = hist.filter { $0.key >= grense }
        UserDefaults.standard.set(hist, forKey: Self.ajourNokkel)
    }
    /// Når bunken vokser og det ikke finnes noen dato: hvor mange flere han må gjøre per dag for at den skal slutte å vokse
    /// (Tor 22.12.2026: «kan det ikke bare stå det ekte tallet?»). Samme tall som ajourDato regnes av: vektet inn minus
    /// unna per dag, rundet opp, minst 1. nil når det finnes en dato eller han er ajour.
    func ajourMangler() -> Int? {
        guard apneGjoremal > 0, ajourDato() == nil else { return nil }
        return max(1, Int((-nettoPerDag() - 1e-9).rounded(.up)))
    }
    func ajourTekst() -> String {
        if apneGjoremal == 0 { return "Ajour!" }
        guard let d = ajourDato() else { return "Ajour: \(ajourMangler() ?? 1) til om dagen" }
        return "Ajour \(kortDato(d))"
    }
    /// Hvor mange flere i dag som trengs for å bli ajour minst én dag tidligere, og den nye datoen (Tor 6.12.2026).
    func ajourTidligere() -> (antall: Int, dato: String)? {
        let apne = apneGjoremal, netto = nettoPerDag()
        guard apne > 0, let na = ajourDato(apne: apne, ekstra: 0, netto: netto), na > today else { return nil }
        for k in 1...apne {
            if let d = ajourDato(apne: apne, ekstra: k, netto: netto), d < na { return (k, d) }
        }
        return nil
    }
    /// Linja nederst i den grønne boblen når dagsmålet er nådd (erstatter «Ta fri, eller ta én til», Tor 6.12.2026).
    func ajourLinje() -> String {
        guard aktiv(.ajour) else { return "Alt etter målet er bonus. Ta fri, eller ta én til." }
        guard apneGjoremal > 0 else { return "Du er ajour med alt." }
        guard let d = ajourDato() else { return "Du må gjøre \(ajourMangler() ?? 1) til om dagen for å komme ajour." }
        guard d > today else { return "Du er ajour med alt." }
        var s = "Ajour \(kortDato(d))."
        if let t = ajourTidligere() {
            // Nye etter at dagsmålet var nådd legges oppå «Gjør X til» i stedet for å flytte ajour-datoen (Tor 17.12.2026)
            let x = t.antall + etterMal
            s += " Gjør \(x) \(x == 1 ? "oppgave" : "oppgaver") til i dag for å bli ajour \(kortDato(t.dato)) i stedet."
        }
        return s
    }

    // MARK: Når en oppgave lukkes: kombo og gull

    /// Kalles når Tor krysser av eller stryker selv. Gir bonuspoeng (lagret som en wins-rad) og tekst til angre-boblen.
    func spillVedLukk(_ t: TaskRow, gjort: Bool) async -> (bonus: Int, tekst: String?, winId: String?) {
        let na = Date()
        lukketTider = lukketTider.filter { na.timeIntervalSince($0) < 3600 } + [na]
        // Lengden på rekken der det er under 10 minutter mellom hver
        var k = 1
        for i in stride(from: lukketTider.count - 1, to: 0, by: -1) {
            if lukketTider[i].timeIntervalSince(lukketTider[i - 1]) <= 600 { k += 1 } else { break }
        }
        var bonus = 0
        var deler: [String] = []
        // Kombo-nedtellingen i Dynamic Island er fjernet sammen med kombo (18.12.2026, gk-gjoreliste-1-15)
        if k >= 3 && aktiv(.kombo) {
            let b = min(20, 5 * (k - 2))
            bonus += b
            deler.append("Kombo ×\(k) +\(b)")
            await loggSpill(.kombo, "utlost", verdi: k, task: t.id)
            if k == 3 { sporSenere(.kombo, "Kombo! Fikk det deg til å ta én til?") }
        }
        if gjort && !isChore(t) && aktiv(.gull) && Double.random(in: 0..<1) < 0.12 {
            let b = pts(t) * 2
            bonus += b
            deler.append("Gull ×3 +\(b)")
            await loggSpill(.gull, "utlost", verdi: b, task: t.id)
            sporSenere(.gull, "Gull ×3 på den! Ga det deg lyst til å ta flere?")
        }
        if aktiv(.dagsmal) && lukket(on: today) + 1 == dagsmal {
            sporSenere(.dagsmal, "Dagsmålet er nådd. Hjalp «mer ut enn inn» deg i dag?", sannsynlighet: 1)
        } else if aktiv(.merke) && aktiv(.dagsmal) && Double.random(in: 0..<1) < 0.3 {
            sporSenere(.merke, "Hjelper tallet på ikonet deg, eller maser det?", sannsynlighet: 1)
        } else if aktiv(.ajour) {
            sporSenere(.ajour, "Gir ajour-datoen deg driv, eller stresser den?", sannsynlighet: 0.25)
        }
        guard bonus > 0 else { return (0, nil, nil) }
        let id = "spill-" + UUID().uuidString.lowercased()
        let tekst = deler.joined(separator: " · ")
        wins.append(Win(id: id, d: today, pts: bonus, at: Day.nowISO()))
        await iKo(.settInn("wins", id, ["id": id, "t": tekst, "d": today, "pts": bonus, "src": "spill"]))
        return (bonus, tekst, id)
    }

    // MARK: Merke på ikonet (Tor 5.12.2026)

    /// Hvor mange oppgaver som er igjen til dagsmålet. 0 = ikke noe merke (målet nådd, eller merket/dagsmålet er av).
    var merkeTall: Int {
        guard plakat == nil, aktiv(.merke), aktiv(.dagsmal) else { return 0 }
        let s = malStatus()
        return max(0, s.mal - s.verdi)
    }

    /// Setter tallet på app-ikonet (iPhone) eller i Dock (Mac). Kalles hver gang lista endres.
    func oppdaterMerke() {
        let n = merkeTall
        #if os(iOS) && !FLIS
        let senter = UNUserNotificationCenter.current()
        if n > 0 && !UserDefaults.standard.bool(forKey: "merkeSpurt") {
            UserDefaults.standard.set(true, forKey: "merkeSpurt")
            senter.requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in
                senter.setBadgeCount(n)
            }
        }
        senter.setBadgeCount(n)
        // Tallet gjelder i dag. Uten dette sto gårsdagens tall på ikonet til appen ble åpnet: et stille varsel ved midnatt
        // (bare merke, ingen tekst eller lyd) tar det bort. Dagens tall settes når appen åpnes.
        let id = "merke-midnatt"
        senter.removePendingNotificationRequests(withIdentifiers: [id])
        if n > 0 {
            let innhold = UNMutableNotificationContent()
            innhold.badge = 0
            var midnatt = DateComponents()
            midnatt.hour = 0; midnatt.minute = 0; midnatt.second = 5
            senter.add(UNNotificationRequest(identifier: id, content: innhold,
                                             trigger: UNCalendarNotificationTrigger(dateMatching: midnatt, repeats: false)))
        }
        #elseif os(macOS)
        NSApp?.dockTile.badgeLabel = n > 0 ? "\(n)" : nil
        #endif
    }

    /// Når appen åpnes mens det står et tall på ikonet: loggføres, så vi ser om han fortsatte innen 10 min.
    func merkeVedAapning() async {
        let n = merkeTall
        guard n > 0 else { return }
        let sist = UserDefaults.standard.double(forKey: "merkeSistLogget")
        guard Date().timeIntervalSince1970 - sist > 1800 else { return }
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "merkeSistLogget")
        await loggSpill(.merke, "utlost", verdi: n)
    }

    // MARK: Logg og spørsmål

    func loggSpill(_ e: Eksperiment, _ hendelse: String, verdi: Int? = nil, task: String? = nil, data: [String: Any]? = nil) async {
        let id = "s" + UUID().uuidString.lowercased().prefix(18)
        let at = Day.nowISO()
        spillLogg.append(SpillHendelse(id: id, at: at, dag: today, eksperiment: e.rawValue, hendelse: hendelse, verdi: verdi, task_id: task))
        await iKo(.settInn("spill_logg", id, ["id": id, "at": at, "dag": today, "eksperiment": e.rawValue,
                                              "hendelse": hendelse, "verdi": nn(verdi), "task_id": nn(task), "data": nn(data)]))
    }

    /// Spør med en boble etter at angre-boblen er borte. Maks én gang per eksperiment per dag og tre spørsmål om dagen.
    func sporSenere(_ e: Eksperiment, _ tekst: String, sannsynlighet: Double = 0.6) {
        let idag = spillLogg.filter { $0.dag == today }
        guard !idag.contains(where: { $0.eksperiment == e.rawValue && ($0.hendelse == "spurt" || $0.hendelse == "svar") }),
              idag.filter({ $0.hendelse == "spurt" }).count < 3,
              sporsmal == nil,
              Double.random(in: 0..<1) < sannsynlighet else { return }
        let s = Sporsmal(eks: e, tekst: tekst)
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 3_400_000_000)
            guard let self, self.sporsmal == nil else { return }
            self.sporsmal = s
            await self.loggSpill(e, "spurt")
            try? await Task.sleep(nanoseconds: 10_000_000_000)
            if self.sporsmal?.id == s.id {
                self.sporsmal = nil
                await self.loggSpill(e, "ignorert")
            }
        }
    }

    func svar(_ s: Sporsmal, _ v: Int) async {
        guard sporsmal?.id == s.id else { return }
        sporsmal = nil
        Haptikk.valg()
        await loggSpill(s.eks, "svar", verdi: v)
    }
    func lukkSporsmal() { sporsmal = nil }

    // MARK: Måling

    private func lukkeTider() -> [Date] {
        tasks.compactMap { t -> Date? in
            guard t.done == true || t.dropped == true, let a = t.done_at else { return nil }
            return ISO8601DateFormatter.flex(a)
        }.sorted()
    }

    func spillStat(_ e: Eksperiment) -> SpillStat {
        var s = SpillStat()
        let logg = spillLogg.filter { $0.eksperiment == e.rawValue }
        for h in logg {
            switch h.hendelse {
            case "svar": if (h.verdi ?? 0) > 0 { s.opp += 1 } else { s.ned += 1 }
            case "ignorert": s.ignorert += 1
            case "utlost", "runde": s.utlost += 1
            default: break
            }
        }
        // Svarene per dag de siste ti dagene (siste svar den dagen)
        var perDag: [String: Int] = [:]
        for h in logg where h.hendelse == "svar" { perDag[h.dag] = h.verdi }
        s.siste = perDag.keys.sorted().suffix(10).compactMap { perDag[$0] }
        // Fortsatte han innen 10 minutter?
        let tider = lukkeTider()
        // Tidene er sortert: binærsøk i stedet for å gå gjennom alle for hvert tidspunkt (feiljakt gj-b18-09)
        func fulgt(_ d: Date) -> Bool {
            let fra = d.addingTimeInterval(5)
            var lo = 0, hi = tider.count
            while lo < hi { let m = (lo + hi) / 2; if tider[m] <= fra { lo = m + 1 } else { hi = m } }
            return lo < tider.count && tider[lo] <= d.addingTimeInterval(600)
        }
        let utlost = logg.filter { $0.hendelse == "utlost" || $0.hendelse == "runde" }.compactMap { $0.at.flatMap(ISO8601DateFormatter.flex) }
        if !utlost.isEmpty { s.fortsatte = Double(utlost.filter(fulgt).count) / Double(utlost.count) }
        let start = ISO8601DateFormatter.flex(Self.startSpill + "T00:00:00Z") ?? Date()
        let alle = tider.filter { $0 >= start.addingTimeInterval(-14 * 86400) }
        if !alle.isEmpty { s.vanlig = Double(alle.filter(fulgt).count) / Double(alle.count) }
        // Dager med og uten (bare for de tilfeldige, fra start til i går)
        if e.tilfeldig {
            var pa: [Int] = [], av: [Int] = []
            var d = Self.startSpill
            while d < today {
                if aktiv(e, dag: d) { pa.append(lukket(on: d)) } else { av.append(lukket(on: d)) }
                d = Day.add(d, 1)
            }
            s.dagerPa = pa.count; s.dagerAv = av.count
            if !pa.isEmpty { s.snittPa = Double(pa.reduce(0, +)) / Double(pa.count) }
            if !av.isEmpty { s.snittAv = Double(av.reduce(0, +)) / Double(av.count) }
        }
        return s
    }

    // MARK: Sorteringsrunde

    static let egneKilder: Set<String> = ["ios", "web", "mac", "paaminnelser", "kjede"]

    func sorteringsListe() -> [TaskRow] {
        tasks.filter { t in
            t.sorteres == true && t.done != true && t.dropped != true && !isChore(t)
                && !Self.egneKilder.contains(t.origin ?? "")
        }
        .sorted { ($0.created_at ?? "") < ($1.created_at ?? "") }
    }

    /// Ett kort i sorteringsrunden. Returnerer oppgaven slik den var, så runden kan angre.
    @discardableResult
    func sorter(_ t: TaskRow, _ valg: SortValg) async -> TaskRow? {
        guard let cur = tasks.first(where: { $0.id == t.id }), let idx = tasks.firstIndex(where: { $0.id == t.id }) else { return nil }
        var n = cur
        n.sorteres = false
        var felt: [String: Any] = ["sorteres": false]
        switch valg {
        case .behold: break
        case .imorgen:
            n.snooze = ikkeNaaDato(); felt["snooze"] = n.snooze
        case .stryk:
            n.dropped = true; n.done_at = Day.nowISO()
            felt["dropped"] = true; felt["done_at"] = n.done_at
        }
        tasks[idx] = n
        if valg == .stryk { Haptikk.suksess() } else { Haptikk.valg() }
        await iKo(.oppdater("tasks", n.id, felt))
        publishWidget()
        scheduleSync()
        return cur
    }

    /// Setter en oppgave tilbake slik den var før et kort ble sortert.
    func angreSortering(_ prev: TaskRow) async {
        guard let idx = tasks.firstIndex(where: { $0.id == prev.id }) else { return }
        tasks[idx] = prev
        Haptikk.valg()
        await iKo(.oppdater("tasks", prev.id, ["sorteres": true, "snooze": nn(prev.snooze),
                                               "dropped": prev.dropped ?? false, "done_at": nn(prev.done_at)]))
        publishWidget()
        scheduleSync()
    }

    func sorteringFerdig(sortert: Int, strøket: Int) async {
        guard sortert > 0 else { return }
        await loggSpill(.sortering, "runde", verdi: sortert, data: ["stroket": strøket])
        sporSenere(.sortering, "Var sorteringsrunden verdt det?", sannsynlighet: 1)
    }
}


// MARK: - Siden sist (Tor 7.12.2026, skisse B)
// Når appen kommer fram: tallet teller opp fra der det sto, og én grønn linje sier hvor poengene kom fra
// («+214 fra Regnskap, Fiken og Brev mens du var borte»). Ved neste åpning blir linja en brikke «Siden sist +214».
// Hva som er «sett» huskes per enhet: alt som har gitt poeng i dag når appen sist var framme.

struct SidenSist: Codable, Equatable {
    var dag: String
    var fra: Int
    var til: Int
    var kilder: [String]
    /// Ny siden appen kom fram nå: vis linja. Ellers brikken.
    var ny: Bool
    /// Hvilke oppgaver poengene kom fra (Tor 15.12.2026, skisse B): vises som grønne rader øverst som klapper sammen
    var rader: [SidenSistRad]? = nil
    var pluss: Int { til - fra }
    var tekst: String { "+\(pluss) fra \(Self.liste(kilder)) mens du var borte" }
    static func liste(_ k: [String]) -> String {
        guard k.count > 1, let siste = k.last else { return k.first ?? "andre apper" }
        return k.dropLast().joined(separator: ", ") + " og " + siste
    }
}

struct SidenSistRad: Codable, Equatable, Identifiable {
    var id: String
    var tittel: String
    var pts: Int
    var kilde: String
    /// Oppgaven raden åpner (nil for husarbeid-trykk, tellere o.l.)
    var oppgave: String?
}

extension Store {
    private static let settNokkel = "sidenSist.sett"
    private static let dagNokkel = "sidenSist.dag"
    private static let visNokkel = "sidenSist.vist"

    /// Hvor poengene kom fra, ut fra id-en (wins og oppgaver lages med appens navn først)
    static func poengkilde(_ id: String) -> String {
        if id.hasPrefix("regnskap") { return "Regnskap" }
        if id.hasPrefix("brev") { return "Brev" }
        if id.hasPrefix("teller-fiken") { return "Fiken" }
        if id.hasPrefix("teller-") { return "innboksene" }
        if id.hasPrefix("chore-") || id.hasPrefix("tody-") || id.hasPrefix("kjede-") || id.hasPrefix("hjemme-") { return "husarbeid" }
        return "Gjøreliste"
    }

    /// Alt som har gitt poeng i dag, med en nøkkel som er lik fra gang til gang
    func bidragIdag() -> [String: (pts: Int, kilde: String)] {
        let dag = today
        var b: [String: (pts: Int, kilde: String)] = [:]
        for t in tasks {
            let log = t.log ?? []
            var k = log.filter { $0 == dag }.count
            if t.done == true, let da = t.done_at, lokalDag(da) == dag, !log.contains(dag) { k += 1 }
            if k > 0 { b["t:\(t.id):\(k)"] = (k * pts(t), t.gjort_av == "regnskap" ? "Regnskap" : Self.poengkilde(t.id)) }
        }
        for w in waiting {
            let k = (w.log ?? []).filter { $0 == dag }.count
            if k > 0 { b["v:\(w.id):\(k)"] = (k * 10, "Gjøreliste") }
        }
        for w in wins where w.d == dag { b["w:\(w.id)"] = (w.pts ?? 15, Self.poengkilde(w.id)) }
        return b
    }

    /// Kalles når appen er lastet etter at den kom fram
    func sjekkSidenSist() {
        let d = UserDefaults.standard
        let alle = bidragIdag()
        let forsteGang = d.string(forKey: Self.dagNokkel) == nil
        let sett: Set<String> = d.string(forKey: Self.dagNokkel) == today ? Set(d.stringArray(forKey: Self.settNokkel) ?? []) : []
        var forrige = d.data(forKey: Self.visNokkel).flatMap { try? JSONDecoder().decode(SidenSist.self, from: $0) }
        if forrige?.dag != today { forrige = nil }
        // Første gang: det Tor har gjort i appen selv i dag er ikke «mens du var borte»
        let nye = alle.filter { !sett.contains($0.key) && $0.value.pts > 0 && !(forsteGang && $0.value.kilde == "Gjøreliste") }
        let sum = nye.values.reduce(0) { $0 + $1.pts }
        if sum > 0 {
            var perKilde: [String: Int] = [:]
            for v in nye.values { perKilde[v.kilde, default: 0] += v.pts }
            let kilder = perKilde.sorted { $0.value > $1.value }.map(\.key)
            let p = todayStats().p
            sidenSist = SidenSist(dag: today, fra: max(0, p - sum), til: p, kilder: kilder, ny: true, rader: sidenSistRader(nye))
        } else if let cur = sidenSist, cur.ny, cur.dag == today {
            // Samme gang appen er framme (f.eks. lasting to ganger ved oppstart): linja blir stående
        } else if var f = forrige {
            f.ny = false
            sidenSist = f
        } else {
            sidenSist = nil
        }
        merkSidenSistSett(alle: alle)
    }

    /// Navnet på det som ga poengene, ut fra nøkkelen i `bidragIdag` (t:<id>:<n>, v:<id>:<n>, w:<id>)
    func sidenSistRader(_ nye: [String: (pts: Int, kilde: String)]) -> [SidenSistRad] {
        nye.compactMap { (k, v) -> SidenSistRad? in
            let deler = k.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
            guard deler.count >= 2 else { return nil }
            let id = deler.count > 2 ? deler[1..<(deler.count - 1)].joined(separator: ":") : deler[1]
            switch deler[0] {
            case "t":
                guard let t = tasks.first(where: { $0.id == id }) else { return nil }
                let kilde = fraPaaminnelser.contains(t.id) || t.origin == "paaminnelser" || t.reminder_id != nil ? "Påminnelser" : v.kilde
                return SidenSistRad(id: k, tittel: t.t, pts: v.pts, kilde: kilde, oppgave: t.id)
            case "v":
                let w = waiting.first { $0.id == id }
                return SidenSistRad(id: k, tittel: w?.what ?? w?.who ?? "Venter", pts: v.pts, kilde: v.kilde)
            default:
                let w = wins.first { $0.id == id }
                return SidenSistRad(id: k, tittel: w?.t ?? v.kilde, pts: v.pts, kilde: v.kilde)
            }
        }
        .sorted { $0.pts != $1.pts ? $0.pts > $1.pts : $0.tittel < $1.tittel }
    }

    /// Alt som har gitt poeng nå, regnes som sett (kalles også når appen går i bakgrunnen, så Tors egne avkryssinger ikke kommer tilbake som «nye»)
    func merkSidenSistSett(alle: [String: (pts: Int, kilde: String)]? = nil) {
        let d = UserDefaults.standard
        if alle == nil, var s = sidenSist, s.ny { s.ny = false; sidenSist = s }
        d.set(today, forKey: Self.dagNokkel)
        d.set(Array((alle ?? bidragIdag()).keys), forKey: Self.settNokkel)
        if let s = sidenSist, let data = try? JSONEncoder().encode(s) { d.set(data, forKey: Self.visNokkel) }
    }
}


// MARK: - Hjemme-ringen og «Dagens hjemmeting» (Tor 18.12.2026)

/// config «hjemme-mal»: standard (1) og egne mål per dag (3 på fridager), satt av morgenkjøringen.
struct HjemmeMal: Codable, Equatable {
    var standard: Int?
    var dager: [String: Int]?
}

extension Store {
    func hjemmeMal(on dag: String) -> Int { max(1, hjemmeMalCfg?.dager?[dag] ?? hjemmeMalCfg?.standard ?? 1) }
    /// Husarbeid gjort i dag mot dagens mål. Full ring gir +25 (wins «hjemme-<dag>», lagt inn av databasen).
    func hjemmeStatus() -> (gjort: Int, mal: Int) { (hjemmeGjort(on: today), hjemmeMal(on: today)) }
    /// Hjemme-ringen teller bare husarbeid krysset av i lista – ikke hurtigknappene for oppvask, klesvask og søppel
    /// (Tor 19.12.2026: «å ta ut søpla betyr ikke at jeg ikke skal miste fokus på å bytte sengetøy»). Tody-oppgaver
    /// som et kjedesteg krysser av (oppvask, benken, restavfallet), teller heller ikke. Dagsmålet og poengene er som før.
    /// Oppgavene fontene-knappen krysser av (fontvann, fontrens, fontfilter). Samme tre står i nettsiden (FONTENE) og i
    /// databasen (hjemme_ring_gjort).
    static let fonteneOppgaver = Set(Chains.chains(in: "fontene").flatMap { $0.steps.compactMap(\.tody) })
    func hjemmeGjort(on dag: String) -> Int {
        // Fontene-oppgavene teller fortsatt: de er vanlige husarbeid med egen hurtigknapp (25.12.2026). De heter ikke
        // «tody-…», så de må tas med ved navn – før sto ringen stille når de ble krysset av (kontroll 26.12.2026)
        let kjede = Set(Chains.all.filter { $0.group != "fontene" }.flatMap { $0.steps.compactMap(\.tody) })
        let fontene = Self.fonteneOppgaver
        var n = 0
        for t in tasks where fontene.contains(t.id) || (isChore(t) && !t.id.hasPrefix("kjede-") && !kjede.contains(t.id)) {
            let log = t.log ?? []
            n += log.filter { $0 == dag }.count
            if t.done == true, lokalDag(t.done_at) == dag, !log.contains(dag) { n += 1 }
        }
        return n
    }
    /// Holder «Dagens hjemmeting» oppe i 20 sekunder etter at ringen ble full, og tar den så bort.
    func holdHjemmeting() {
        let til = Date().addingTimeInterval(20)
        hjemmeHoldTil = til
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 20_200_000_000)
            if self?.hjemmeHoldTil == til { self?.hjemmeHoldTil = nil }
        }
    }
    /// 2–3 husarbeid øverst i lista til ringen er full – aldri hele bunken.
    func dagensHjemmeting() -> [TaskRow] {
        guard !settings.tody_samlet else { return [] }
        let s = hjemmeStatus()
        let igjen = s.mal - s.gjort
        // Full ring: borte, men ikke før 20 sekunder etter krysset som fylte den (Tor 27.12.2026)
        guard igjen > 0 || (hjemmeHoldTil ?? .distantPast) > Date() else { return [] }
        let alle = choreList()
        let k = min(alle.count, min(3, max(2, igjen)))
        guard k > 0 else { return [] }
        // «Vis N andre» blar videre i husarbeidslista på samme sted (Tor 18.12.2026: ser aldri sidelistene)
        let start = (hjemmeForskyv * k) % alle.count
        return (0..<k).map { alle[(start + $0) % alle.count] }.reduce(into: [TaskRow]()) { r, t in if !r.contains(where: { $0.id == t.id }) { r.append(t) } }
    }

    // MARK: Kortet «Klar til å trykke»

    /// Kortet viser først et aktivt steg i en oppdelt oppgave, ellers en oppgave som har ligget 14 dager eller mer
    /// og har forslag fra Claude (handlinger eller en ferdig oppdeling). Bare ett kort om gangen (Tor 18.12.2026).
    func klarOppgave(_ list: [TaskRow]) -> TaskRow? { klarOppgaver(list).first }
    /// Flere kort (Tor 18.12.2026: «ikke bare vis 1»): aktive steg først, så de eldste som er klare. Høyst fire.
    func klarOppgaver(_ list: [TaskRow], maks: Int = 4) -> [TaskRow] {
        let steg = list.filter { $0.kjede_id != nil && !isChore($0) }
        // Et kort med åpen «Claude foreslår» står til Ferdig, selv om et valg endret oppgaven (Tor 19.12.2026).
        // Bare de som var kort da valget ble tatt – en vanlig rad skal ikke hoppe opp til kortplass (feiljakt 20.12.2026)
        let gamle = list.filter { $0.kjede_id == nil && (kanKlar($0) || siHoldKort.contains($0.id)) }.sorted { liggeDager($0) > liggeDager($1) }
        var res = Array((steg + gamle).prefix(maks))
        // Et kort med et valg som venter til Ferdig, blir stående på plassen sin (Tor 21.12.2026: «den ble skjøvet
        // nedover så jeg trodde den var vekke»)
        if !siHoldKort.isEmpty {
            let alle = steg + gamle
            var r = res.filter { !siHoldKort.contains($0.id) }
            for (i, id) in sisteKlar.enumerated() where siHoldKort.contains(id) {
                if let t = alle.first(where: { $0.id == id }) { r.insert(t, at: min(i, r.count)) }
            }
            res = Array(r.prefix(maks))
        }
        if res.map(\.id) != sisteKlar { sisteKlar = res.map(\.id) }
        return res
    }
    /// Klar til å trykke: steg i en kjede, eller ligget 14+ dager med ferdige handlinger eller en oppdeling.
    /// Klare oppgaver som ikke har fått kort, får ✦ i lista (vink-vink, Tor 18.12.2026).
    func kanKlar(_ t: TaskRow) -> Bool {
        guard !isChore(t) else { return false }
        if t.kjede_id != nil { return true }
        guard !handlinger(t).isEmpty || delOppPlan(t) != nil else { return false }
        return liggeDager(t) >= 14
    }
    /// Opptil to nye forslag som er handlinger (ikke oppdelingen) – vises som to likestilte knapper.
    func handlinger(_ t: TaskRow) -> [Forslag] {
        Array((t.forslag ?? []).filter { ($0.status ?? "ny") == "ny" && $0.type != "del_opp" && !$0.tittel.isEmpty }.prefix(2))
    }
    func nyttForslag(_ t: TaskRow) -> Forslag? { handlinger(t).first }
    /// Oppdelingen Claude har laget på forhånd i kjøringen (type del_opp med steg).
    func delOppPlan(_ t: TaskRow) -> Forslag? {
        (t.forslag ?? []).first { $0.type == "del_opp" && ($0.status ?? "ny") == "ny" && !($0.steg ?? []).isEmpty }
    }
    func liggeDager(_ t: TaskRow) -> Int { max(0, Day.diff(today, String((t.created_at ?? today).prefix(10)))) }
    /// Alle stegene i samme kjede, i rekkefølge.
    func kjedeSteg(_ t: TaskRow) -> [TaskRow] {
        guard let k = t.kjede_id else { return [] }
        return tasks.filter { $0.kjede_id == k }.sorted { ($0.steg ?? 0) < ($1.steg ?? 0) }
    }
    /// Teksten øverst i kortet: saken stegene hører til, ellers hvor lenge oppgaven har ligget.
    func klarKontekst(_ t: TaskRow) -> String {
        if let k = t.kjede_id, let mor = tasks.first(where: { $0.id == k }) { return mor.t }
        return "ligget \(liggeDager(t)) dager"
    }

    /// «Del opp»: stegene Claude har laget på forhånd blir oppgaver med en gang, og den opprinnelige strykes.
    /// Stegene arver alderen (liggepoengene), prioritet, hast, frist og prosjekt. Angre tar alt tilbake.
    func delOpp(_ t: TaskRow) async -> Bool {
        guard let plan = delOppPlan(t), let steg = plan.steg, !steg.isEmpty,
              let i = tasks.firstIndex(where: { $0.id == t.id }) else { return false }
        let mor = tasks[i]
        var ider: [String] = []
        for (n, sp) in steg.enumerated() {
            let id = "\(mor.id)-s\(n + 1)"
            ider.append(id)
            var ny = mor
            ny.id = id; ny.t = sp.t; ny.w = sp.w; ny.m = sp.m ?? mor.m; ny.c = sp.c ?? mor.c
            ny.done = false; ny.done_at = nil; ny.dropped = false; ny.log = []; ny.snooze = nil; ny.lang_bort = nil; ny.lang_til = nil
            ny.reminder_id = nil; ny.hjelp = nil; ny.gjort_av = nil; ny.stryk_grunn = nil; ny.sorteres = false; ny.needs_triage = false
            ny.vedlegg = nil; ny.sted = nil; ny.forslag = sp.forslag; ny.kjede_id = mor.id; ny.steg = n + 1; ny.steg_av = steg.count
            ny.origin = "oppdelt"
            tasks.append(ny)
            let row: [String: Any] = ["id": id, "t": sp.t, "w": nn(sp.w), "p": nn(mor.p), "c": nn(sp.c ?? mor.c), "m": nn(sp.m ?? mor.m),
                                      "i": nn(mor.i), "d": nn(mor.d), "imp": nn(mor.imp), "hast": nn(mor.hast), "frist": nn(mor.frist),
                                      "created_at": nn(mor.created_at), "origin": "oppdelt", "needs_triage": false, "sorteres": false,
                                      "kjede_id": mor.id, "steg": n + 1, "steg_av": steg.count,
                                      "forslag": (sp.forslag ?? []).map(\.json), "done": false, "dropped": false, "log": [String]()]
            await iKo(.settInn("tasks", id, row))
        }
        var m = mor
        m.dropped = true; m.done_at = Day.nowISO(); m.stryk_grunn = "delt_opp"
        m.forslag = (mor.forslag ?? []).map { f in var g = f; if g.id == plan.id { g.status = "utfort"; g.svar_at = Day.nowISO() }; return g }
        tasks[i] = m
        await iKo(.oppdater("tasks", mor.id, ["dropped": true, "done_at": nn(m.done_at), "stryk_grunn": "delt_opp",
                                             "forslag": (m.forslag ?? []).map(\.json)]))
        publishWidget()
        showUndo("Delt opp i \(steg.count) steg.", nil) { [weak self] in
            guard let self else { return }
            for id in ider { await self.removeTask(id) }
            if let j = self.tasks.firstIndex(where: { $0.id == mor.id }) { self.tasks[j] = mor }
            await self.iKo(.oppdater("tasks", mor.id, ["dropped": false, "done_at": NSNull(), "stryk_grunn": NSNull(),
                                                      "forslag": (mor.forslag ?? []).map(\.json)]))
            self.publishWidget()
        }
        return true
    }

    /// «Gjør noe annet»: Tor skriver hva han heller vil gjøre. Det blir oppgaven, forslagene markeres avvist med
    /// hans ord, og neste kjøring gjør det klart og lærer av det (Tor 18.12.2026).
    func gjorAnnet(_ t: TaskRow, _ tekst: String) async {
        let ny = tekst.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !ny.isEmpty, let i = tasks.firstIndex(where: { $0.id == t.id }) else { return }
        let prev = tasks[i]
        var n = prev
        n.t = ny
        n.forslag = (prev.forslag ?? []).map { f in
            guard (f.status ?? "ny") == "ny" else { return f }
            var g = f; g.status = "avvist"; g.notat = "Tor vil heller: \(ny)"; g.svar_at = Day.nowISO(); return g
        }
        tasks[i] = n
        await iKo(.oppdater("tasks", t.id, ["t": ny, "forslag": (n.forslag ?? []).map(\.json)]))
        showUndo("Endret. Claude gjør det klart.", nil) { [weak self] in
            guard let self else { return }
            if let j = self.tasks.firstIndex(where: { $0.id == t.id }) { self.tasks[j] = prev }
            await self.iKo(.oppdater("tasks", t.id, ["t": prev.t, "forslag": (prev.forslag ?? []).map(\.json)]))
        }
    }

    /// Setter status på et forslag (apnet, godkjent, avvist, del_opp) og lagrer hele lista, med Angre.
    func settForslag(_ t: TaskRow, _ fid: String, status: String, tekst: String) async {
        guard let i = tasks.firstIndex(where: { $0.id == t.id }) else { return }
        let prev = tasks[i]
        var n = prev
        n.forslag = (prev.forslag ?? []).map { f in
            guard f.id == fid else { return f }
            var g = f; g.status = status; g.svar_at = Day.nowISO(); return g
        }
        tasks[i] = n
        await iKo(.oppdater("tasks", t.id, ["forslag": (n.forslag ?? []).map(\.json)]))
        showUndo(tekst, nil) { [weak self] in
            guard let self else { return }
            if let j = self.tasks.firstIndex(where: { $0.id == t.id }) { self.tasks[j].forslag = prev.forslag }
            await self.iKo(.oppdater("tasks", t.id, ["forslag": (prev.forslag ?? []).map(\.json)]))
        }
    }
}

// MARK: - Avtale og kollisjon med ukevisning (Tor 19.12.2026)

/// tasks.avtale: dagen det gjelder og hendelsene som kolliderer. Tor velger den han beholder; de andre strykes over,
/// og Claude lager utkast til å flytte dem i neste kjøring.
struct Avtale: Codable, Hashable {
    var dato: String
    var valg: [AvtaleValg]?
    var valgt: String?
    var forslag_dato: String?
    var forslag_tekst: String?   // hva datoen gjelder («Komitémøte med alle»), skrevet av Claude
    var godtatt: String?         // datoen Tor godtok; kjøringen lager e-postutkastet (Tor 19.12.2026)
    var json: [String: Any] {
        var d: [String: Any] = ["dato": dato, "valg": (valg ?? []).map(\.json)]
        d["valgt"] = valgt ?? NSNull()
        if let forslag_dato { d["forslag_dato"] = forslag_dato }
        if let forslag_tekst { d["forslag_tekst"] = forslag_tekst }
        d["godtatt"] = godtatt ?? NSNull()
        return d
    }
}
struct AvtaleValg: Codable, Hashable, Identifiable {
    var id: String
    var tittel: String
    var tid: String?
    var json: [String: Any] { var d: [String: Any] = ["id": id, "tittel": tittel]; if let tid { d["tid"] = tid }; return d }
}
/// En hendelse i ukevisningen (rpc gjoreliste_uke – bare Tors egne kalendere, uten dubletter).
struct UkeHendelse: Codable, Hashable {
    var tittel: String?
    var start_tekst: String
    var slutt_tekst: String?
    var kalender: String?
    var dag: String { String(start_tekst.prefix(10)) }
    var klokke: String? { start_tekst.count > 10 ? String(start_tekst.dropFirst(11).prefix(5)) : nil }
}

extension Store {
    /// Mandagen i uka dagen hører til.
    func ukeStart(_ dag: String) -> String {
        let d = Day.parse(dag)
        var c = Calendar(identifier: .iso8601); c.locale = Locale(identifier: "nb_NO")
        let ukedag = c.component(.weekday, from: d)   // 1 = søndag
        return Day.add(dag, -((ukedag + 5) % 7))
    }
    /// Uka huskes per mandag. Er svaret under fem minutter gammelt, brukes det uten nytt nettkall; feiler hentingen,
    /// står det sist kjente (ytelsesgjennomgang 22.12.2026, yt-gjoreliste-9).
    func hentUke(_ dag: String) async -> [UkeHendelse] {
        let start = ukeStart(dag)
        if let m = ukeMinne[start], Date().timeIntervalSince(m.hentet) < 300 { return m.hendelser }
        if let ny: [UkeHendelse] = try? await API.shared.rpc("gjoreliste_uke", ["fra": start]) {
            if ukeMinne.count > 12 { ukeMinne.removeAll() }
            ukeMinne[start] = (Date(), ny)
            return ny
        }
        return ukeMinne[start]?.hendelser ?? []
    }
    /// Er Tor i et møte eller på kontoret akkurat nå? Hendelser med klokkeslett i hans egne kalendere (heldagshendelser teller ikke).
    /// `hent: false` regner bare på nytt ut fra kalenderen som alt er hentet (hvert halve minutt, uten nett), så et møte
    /// som begynner, legger hjemmetingene sammen med en gang. Feiler hentingen, står forrige svar – før ble en feil
    /// stille til «ikke borte», og neste sjekk kom først fem minutter senere (Tors funn 21.12.2026 kl. 15:30).
    /// Svarer false når kalenderen ikke kunne hentes, så den som kaller kan prøve igjen snart.
    @discardableResult
    func oppdaterBorte(hent: Bool = true) async -> Bool {
        var ok = true
        if hent || borteUke?.dag != today {
            if let ny: [UkeHendelse] = try? await API.shared.rpc("gjoreliste_uke", ["fra": ukeStart(today)]) {
                borteUke = (today, ny)
            } else {
                ok = false
            }
        }
        guard let uke = borteUke?.hendelser, borteUke?.dag == today else { return ok }
        let na = Date()
        let opptatt = uke.contains { h in
            guard h.dag == today, h.start_tekst.count > 10, let s = ISO8601DateFormatter.flex(h.start_tekst),
                  let e = h.slutt_tekst.flatMap({ ISO8601DateFormatter.flex($0) }) else { return false }
            return s <= na && na < e
        }
        if opptatt != borteNa { borteNa = opptatt }
        return ok
    }
    /// Tor velger hendelsen han beholder (nil = angre valget).
    func velgAvtale(_ t: TaskRow, _ valgt: String?) async {
        guard let i = tasks.firstIndex(where: { $0.id == t.id }), var a = tasks[i].avtale else { return }
        a.valgt = valgt
        tasks[i].avtale = a
        await iKo(.oppdater("tasks", t.id, ["avtale": a.json]))
        if let v = valgt, let navn = a.valg?.first(where: { $0.id == v })?.tittel {
            await loggHendelse("Beholdt «\(navn)» i «\(t.t)»", symbol: "calendar.badge.checkmark", taskId: t.id)
        }
    }
    /// Tor godtar datoen Claude foreslo (nil = angre). Kjøringen lager så e-postutkastet (Tor 19.12.2026).
    func godtaAvtaleDato(_ t: TaskRow, _ dato: String?) async {
        guard let i = tasks.firstIndex(where: { $0.id == t.id }), var a = tasks[i].avtale else { return }
        a.godtatt = dato
        tasks[i].avtale = a
        await iKo(.oppdater("tasks", t.id, ["avtale": a.json]))
        if let dato { await loggHendelse("Godtok \(Day.langDato(dato)) i «\(t.t)»", symbol: "calendar.badge.checkmark", taskId: t.id) }
    }
}

extension Day {
    /// «tirsdag 5. januar» – aldri «i morgen» eller bare ukedag (Tors regel for datoer i Gjøreliste).
    static func langDato(_ d: String) -> String { langFormat.string(from: Day.parse(d)) }
    /// Lages én gang – før ble en ny DateFormatter laget for hver rad som ble tegnet (yt-gjoreliste-7)
    private static let langFormat: DateFormatter = {
        let f = DateFormatter(); f.locale = Locale(identifier: "nb_NO"); f.dateFormat = "EEEE d. MMMM"
        return f
    }()
}

/// Ett forslag fra Claude (tasks.forslag). type: epost, ring, lenke, dokument, oppgave, annet.
struct Forslag: Codable, Hashable, Identifiable {
    var id: String
    var type: String?
    var tittel: String
    var hvorfor: String?
    var utkast: String?
    var til: String?
    var emne: String?
    var lenke: String?
    var tlf: String?
    var navn: String?
    var knapp: String?       // kort tekst på knappen fra Claude («Spør Kari»); ellers etter typen
    var steg: [StegPlan]?    // type del_opp: stegene Claude har laget på forhånd
    var status: String?
    var notat: String?
    var svar_at: String?
    var json: [String: Any] {
        var d: [String: Any] = ["id": id, "tittel": tittel]
        let felt: [(String, String?)] = [("type", type), ("hvorfor", hvorfor), ("utkast", utkast), ("til", til), ("emne", emne),
                                         ("lenke", lenke), ("tlf", tlf), ("navn", navn), ("status", status), ("notat", notat), ("svar_at", svar_at)]
        for (k, v) in felt { if let v { d[k] = v } }
        if let knapp { d["knapp"] = knapp }
        if let steg { d["steg"] = steg.map(\.json) }
        return d
    }
}

/// Ett steg i en ferdig oppdeling (Forslag.steg), med egne forslag.
struct StegPlan: Codable, Hashable {
    var t: String
    var w: String?
    var m: Int?
    var c: String?
    var forslag: [Forslag]?
    var json: [String: Any] {
        var d: [String: Any] = ["t": t]
        if let w { d["w"] = w }
        if let m { d["m"] = m }
        if let c { d["c"] = c }
        if let forslag { d["forslag"] = forslag.map(\.json) }
        return d
    }
}

// MARK: - «Si noe om denne» (Tor 18.12.2026)

/// Ett valg Claude gir etter at Tor har skrevet noe om en oppgave (Edge-funksjonen gjoreliste-si).
struct SiValg: Codable, Hashable {
    var type: String
    var tittel: String
    var beskrivelse: String?
    var t: String?
    var w: String?
    var steg: [StegPlan]?
    var forslag: [Forslag]?
    var til: String?
    var grunn: String?
    var symbol: String {
        switch type {
        case "omskriv": return "pencil"
        case "del_opp": return "square.split.2x1"
        case "forslag": return "sparkles"
        case "legg_bort": return "moon"
        case "stryk": return "xmark"
        case "gjort": return "checkmark.circle"
        case "ny_oppgave": return "plus.circle"
        default: return "arrow.right.circle"
        }
    }
}
/// Én linje i Historikk (tabellen gjoreliste_hendelser): et valg Tor tok i «Claude foreslår» (Tor 19.12.2026).
struct Hendelse: Codable, Identifiable, Equatable {
    var id: String
    var tid: String
    var task_id: String?
    var tekst: String
    var symbol: String?
    var angre: HendelseAngre?
    var angret: Bool?
    /// «4. januar»
    static func dato(_ d: String) -> String {
        let m = ["januar", "februar", "mars", "april", "mai", "juni", "juli", "august", "september", "oktober", "november", "desember"]
        let p = d.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3, (1...12).contains(p[1]) else { return d }
        return "\(p[2]). \(m[p[1] - 1])"
    }
}
/// Det Angre i Historikk trenger: oppgaven slik den var før valget, og oppgaven valget laget (Tor 19.12.2026).
struct HendelseAngre: Codable, Equatable {
    var forrige: TaskRow?
    var ny_id: String?
}
/// Én runde «Si noe om denne» (tabellen gjoreliste_si). status: jobber, klar eller feil.
struct SiRad: Codable, Identifiable, Equatable {
    var id: String
    var task_id: String
    var tekst: String
    var status: String?
    var valg: [SiValg]?
    var feil: String?
    var valgte: [Int]?
    var bortsveipet: [Int]?
    var lukket: Bool?
    var laget: String?
}

extension Store {
    /// Siste åpne runde for en oppgave.
    /// Bare den nyeste runden teller: er den lukket, vises ingen boks – eldre runder som aldri ble lukket, skal ikke
    /// dukke opp igjen etter Ferdig (feiljakt 21.12.2026: «Legg bort til mandag» kom fram etter Ferdig).
    func siFor(_ taskId: String) -> SiRad? {
        guard let r = siRader.filter({ $0.task_id == taskId }).max(by: { ($0.laget ?? "") < ($1.laget ?? "") }), r.lukket != true else { return nil }
        return r
    }
    /// Valgene som fortsatt kan tas: ikke valgt, ikke sveipet bort, og ikke utelukket av det han alt har valgt.
    func siSynlige(_ r: SiRad) -> [(nr: Int, v: SiValg)] {
        let valgt = Set(r.valgte ?? []), bort = Set(r.bortsveipet ?? [])
        let tatt = (r.valg ?? []).enumerated().filter { valgt.contains($0.offset) }.map(\.element.type)
        return (r.valg ?? []).enumerated().compactMap { (nr, v) in
            if bort.contains(nr) { return nil }
            if valgt.contains(nr) { return (nr, v) }   // valgte står igjen med grønn hake
            // «Legg bort til mandag» når det alt er mandag: utgått forslag vises ikke (feiljakt 21.12.2026)
            if v.type == "legg_bort", let til = v.til, til <= today { return nil }
            if tatt.contains(where: { ["stryk", "gjort"].contains($0) }) { return nil }
            if tatt.contains("legg_bort") && ["legg_bort", "stryk", "gjort"].contains(v.type) { return nil }
            if tatt.contains("del_opp") && ["del_opp", "omskriv"].contains(v.type) { return nil }
            if tatt.contains("omskriv") && v.type == "omskriv" { return nil }
            return (nr, v)
        }
    }

    /// Henter rundene som ikke er lukket (siste uke) og følger med på dem som jobber.
    func lastSi() async {
        let fra = Day.add(today, -7)
        Task { await lastHendelser() }
        // Én rad om gangen: ett valg med feil form skal ikke gjøre alle rundene usynlige (feiljakt 20.12.2026)
        guard let lest: [TaalRad<SiRad>] = try? await API.shared.select("gjoreliste_si", [
            URLQueryItem(name: "lukket", value: "eq.false"), URLQueryItem(name: "laget", value: "gte.\(fra)"),
            URLQueryItem(name: "order", value: "laget.asc")]) else { return }
        var rader = lest.compactMap(\.verdi)
        // Bare den nyeste åpne runden per oppgave lever; eldre lukkes, så de ikke dukker opp igjen (feiljakt 21.12.2026)
        let nyeste = Dictionary(grouping: rader, by: \.task_id).compactMapValues { $0.max { ($0.laget ?? "") < ($1.laget ?? "") }?.id }
        let gamle = rader.filter { nyeste[$0.task_id] != $0.id && $0.status != "jobber" }
        for g in gamle { await iKo(.oppdater("gjoreliste_si", g.id, ["lukket": true])) }
        rader.removeAll { r in gamle.contains { $0.id == r.id } }
        // Runder som er lukket på en annen enhet, skal bort her også (feiljakt 20.12.2026)
        siRader.removeAll { r in !r.id.hasPrefix("lokal-") && r.status != "jobber" && !rader.contains { $0.id == r.id } }
        oppdaterSi(rader)
        if rader.contains(where: { $0.status == "jobber" }) { startSiPoll() }
    }
    /// Historikken for valgene i «Claude foreslår» (siste 30 dager).
    func lastHendelser() async {
        let fra = Day.add(today, -30)
        if let lest: [TaalRad<Hendelse>] = try? await API.shared.select("gjoreliste_hendelser", [
            URLQueryItem(name: "tid", value: "gte.\(fra)"), URLQueryItem(name: "order", value: "tid.desc"),
            URLQueryItem(name: "limit", value: "300")]) {
            var h = lest.compactMap(\.verdi)
            // Det Tor nettopp har valgt eller angret, er kanskje ikke med i svaret ennå (kontroll 22.12.2026)
            let egne = hendelser.filter { l in erEgenEndring(l.id) || ko.contains { $0.radId == l.id } }
            for l in egne {
                if let i = h.firstIndex(where: { $0.id == l.id }) { h[i].angret = l.angret }
                else { h.insert(l, at: h.firstIndex { $0.tid < l.tid } ?? h.count) }
            }
            if h != hendelser { hendelser = h }
        }
    }
    /// Skriver ett valg til Historikk med en gang (vises før det er sendt).
    @discardableResult
    func loggHendelse(_ tekst: String, symbol: String, taskId: String?, angre: HendelseAngre? = nil, tid gjort: Date? = nil) async -> String {
        let id = UUID().uuidString.lowercased()
        let tid = ISO8601DateFormatter().string(from: gjort ?? Date())
        hendelser.insert(Hendelse(id: id, tid: tid, task_id: taskId, tekst: tekst, symbol: symbol, angre: angre, angret: false), at: 0)
        var f: [String: Any] = ["id": id, "tid": tid, "tekst": tekst, "symbol": symbol]
        if let taskId { f["task_id"] = taskId }
        if let angre, let d = try? JSONEncoder().encode(angre), let o = try? JSONSerialization.jsonObject(with: d) { f["angre"] = o }
        await iKo(.settInn("gjoreliste_hendelser", id, f))
        return id
    }
    /// Raden i Historikk for et husarbeid som gjentas (samme på nettsiden og i databasen, hjem_fullfor_oppgave).
    static let husarbeidSymbol = "house"
    /// Oppgaven uten avkryssingen på `dag`: var det den siste, kommer datoen og «Ikke nå» tilbake slik de var.
    /// Er den gjort igjen senere, tas bare dagen (og poengene) ut, og neste gang står.
    static func utenAvkryssing(_ cur: TaskRow, forrige p: TaskRow, dag: String, today: String) -> TaskRow {
        var n = cur
        var log = cur.log ?? []
        guard let i = log.lastIndex(of: dag) else { return cur }   // alt tatt ut
        log.remove(at: i)
        n.log = log
        if log.sorted() == (p.log ?? []).sorted() {
            n.next = p.next; n.snooze = p.snooze; n.snooze_grunn = p.snooze_grunn
        } else if !log.contains(where: { $0 >= dag }) {
            // Flere avkryssinger angret i en annen rekkefølge: regnes fra den siste som står igjen, som i removeChore
            let next = log.max().flatMap { l in cur.e.map { Day.add(l, $0) } } ?? today
            n.next = next
            n.snooze = next > today ? next : nil
        }
        return n
    }
    /// Angre et valg fra Historikk: oppgaven tilbake slik den var, og en oppgave valget laget strøkes igjen.
    func angreHendelse(_ h: Hendelse) async {
        guard let a = h.angre, h.angret != true else { return }
        // Husarbeid som gjentas (Tor 28.12.2026): bare avkryssingen tas tilbake, aldri tittel eller notat
        if h.symbol == Self.husarbeidSymbol {
            if let p = a.forrige, let cur = tasks.first(where: { $0.id == p.id }), let dag = lokalDag(h.tid) {
                await apply(Self.utenAvkryssing(cur, forrige: p, dag: dag, today: today), undoText: nil, prev: cur)
            }
            if let i = hendelser.firstIndex(where: { $0.id == h.id }) { hendelser[i].angret = true }
            await iKo(.oppdater("gjoreliste_hendelser", h.id, ["angret": true]))
            Haptikk.valg()
            return
        }
        if let ny = a.ny_id, let t = tasks.first(where: { $0.id == ny }), t.dropped != true, t.done != true {
            await drop(t)
        }
        if let p = a.forrige, let cur = tasks.first(where: { $0.id == p.id }) {
            var n = cur
            n.t = p.t; n.w = p.w; n.snooze = p.snooze; n.snooze_grunn = p.snooze_grunn
            n.done = p.done; n.done_at = p.done_at; n.dropped = p.dropped; n.lang_bort = p.lang_bort; n.lang_til = p.lang_til
            // «Gjort» på en gjentakende oppgave står i loggen: dagen og poengene tas ut igjen (kontroll 22.12.2026)
            if h.symbol == "checkmark.circle", (cur.log ?? []).count > (p.log ?? []).count,
               let dag = lokalDag(h.tid), let i = cur.log?.lastIndex(of: dag) {
                n.log?.remove(at: i)
                if (n.log ?? []) == (p.log ?? []) { n.next = p.next }
            }
            // «Delt opp»: stegene som ikke er gjort, tas bort igjen, og oppgaven er ikke lenger strøket som delt opp.
            // «Nye forslag»: forslagene settes tilbake slik de var (feiljakt 20.12.2026: Angre lot stegene ligge).
            let delt = h.symbol == "square.split.2x1" && cur.stryk_grunn == "delt_opp"
            if delt {
                for s in tasks.filter({ $0.kjede_id == p.id && $0.done != true }) { await removeTask(s.id) }
                n.stryk_grunn = p.stryk_grunn
            }
            if delt || h.symbol == "sparkles" {
                n.forslag = p.forslag
                await iKo(.oppdater("tasks", p.id, ["forslag": (p.forslag ?? []).map(\.json)]))
            }
            await apply(n, undoText: nil, prev: cur)
            // Poengene for å legge den bort samme dag tas bort igjen
            let w = "utsatt-\(p.id)-\(lokalDag(h.tid) ?? String(h.tid.prefix(10)))"
            if wins.contains(where: { $0.id == w }) { wins.removeAll { $0.id == w }; await iKo(.slett("wins", w)) }
        }
        if let i = hendelser.firstIndex(where: { $0.id == h.id }) { hendelser[i].angret = true }
        await iKo(.oppdater("gjoreliste_hendelser", h.id, ["angret": true]))
        Haptikk.valg()
    }
    private func oppdaterSi(_ nye: [SiRad]) {
        for n in nye {
            if let i = siRader.firstIndex(where: { $0.id == n.id }) {
                let var0 = siRader[i]
                var n = n
                // Trykket Tor på et valg eller Ferdig mens rundene ble hentet, er svaret eldre enn trykket. Da beholdes hans
                // valg – ellers kom boksen tilbake, eller «Legg bort»/«Gjort» ble glemt ved Ferdig (kontroll 22.12.2026)
                if erEgenEndring(n.id) || ko.contains(where: { $0.radId == n.id }) {
                    n.lukket = var0.lukket; n.valgte = var0.valgte; n.bortsveipet = var0.bortsveipet
                }
                if var0.status == "jobber" && n.status == "klar" {
                    // Klart: et kort dunk og en liten risting på raden (Tor 18.12.2026: «KI er gøy»)
                    Haptikk.suksess()
                    siPuls[n.task_id, default: 0] += 1
                }
                if var0 != n { siRader[i] = n }
            } else {
                siRader.append(n)
            }
        }
    }
    /// Spør hvert tredje sekund så lenge noe jobber. Stopper av seg selv.
    func startSiPoll() {
        guard siPoll == nil else { return }
        siPoll = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(3))
                guard let self else { return }
                let ider = self.siRader.filter { $0.status == "jobber" && !$0.id.hasPrefix("lokal-") }.map(\.id)
                if ider.isEmpty {
                    if self.siRader.contains(where: { $0.id.hasPrefix("lokal-") }) { continue }
                    break
                }
                if let lest: [TaalRad<SiRad>] = try? await API.shared.select("gjoreliste_si", [URLQueryItem(name: "id", value: "in.(\(ider.joined(separator: ",")))")]) {
                    self.oppdaterSi(lest.compactMap(\.verdi))
                }
            }
            self?.siPoll = nil
        }
    }

    /// Sender det Tor skrev. Svaret kommer med en gang; Claude jobber videre i bakgrunnen.
    func siSend(_ t: TaskRow, _ tekst: String, forrige: SiRad? = nil) async throws {
        var body: [String: Any] = ["task_id": t.id, "tekst": tekst]
        if let f = forrige { body["forrige"] = f.id }
        // «Claude jobber med den» vises med en gang, ikke først når serveren har svart (Tor 19.12.2026: Send ga bare
        // et dunk og et hopp, og meldingen dukket opp først etter appbytte)
        let lokal = "lokal-" + UUID().uuidString.lowercased()
        siRader.append(SiRad(id: lokal, task_id: t.id, tekst: tekst, status: "jobber", valgte: [], bortsveipet: [], lukket: false, laget: Day.nowISO()))
        Haptikk.valg()
        do {
            let data = try await API.shared.funksjon("gjoreliste-si", body, timeout: 20)
            struct Svar: Decodable { var id: String }
            let s = try JSONDecoder().decode(Svar.self, from: data)
            if let i = siRader.firstIndex(where: { $0.id == lokal }) { siRader[i].id = s.id }
            // Valg i den gamle runden som ventet til Ferdig (grønn hake), utføres før runden lukkes stille – ellers
            // forsvant de sammen med runden (fe-gjoreliste-11). Oppgaven står i lista til Ferdig i den nye runden.
            if let f = forrige { await siUtforVentende(t, f); await siLukk(f, stille: true) }
            startSiPoll()
        } catch {
            siRader.removeAll { $0.id == lokal }
            throw error
        }
    }

    func siLukk(_ r: SiRad, stille: Bool = false) async {
        if let i = siRader.firstIndex(where: { $0.id == r.id }) { siRader[i].lukket = true }
        // Eldre runder for samme oppgave som står åpne, lukkes også (feiljakt 21.12.2026)
        if !stille {
            for g in siRader where g.task_id == r.task_id && g.id != r.id && g.lukket != true && g.status != "jobber" {
                if let j = siRader.firstIndex(where: { $0.id == g.id }) { siRader[j].lukket = true }
                if !g.id.hasPrefix("lokal-") { await iKo(.oppdater("gjoreliste_si", g.id, ["lukket": true])) }
            }
        }
        // «Fortell mer» lukker den gamle runden stille: da står oppgaven fortsatt til Ferdig i den nye
        if !stille { siApen.remove(r.task_id); siHold.remove(r.task_id); siHoldKort.remove(r.task_id) }
        await iKo(.oppdater("gjoreliste_si", r.id, ["lukket": true]))
    }

    /// Sveip bort et forslag som ikke passer. Er ingen igjen, lukkes boksen.
    func siSveip(_ r: SiRad, _ nr: Int) async {
        guard let i = siRader.firstIndex(where: { $0.id == r.id }) else { return }
        siRader[i].bortsveipet = (siRader[i].bortsveipet ?? []) + [nr]
        await iKo(.oppdater("gjoreliste_si", r.id, ["bortsveipet": siRader[i].bortsveipet ?? []]))
        guard siSynlige(siRader[i]).allSatisfy({ (siRader[i].valgte ?? []).contains($0.nr) }) else { return }
        // Alt som er igjen, er valgt: boksen lukkes som med Ferdig, så valg som ventet (Legg bort, Stryk, Gjort)
        // faktisk blir utført – før lukket boksen seg uten å gjøre dem (fe-gjoreliste-11).
        if let t = tasks.first(where: { $0.id == r.task_id }) { await siFerdig(t, siRader[i]) } else { await siLukk(siRader[i]) }
    }

    /// Gjør et valg. Boksen blir stående så han kan ta flere; valget får grønn hake.
    func siVelg(_ t: TaskRow, _ r: SiRad, _ nr: Int) async {
        guard let alle = r.valg, alle.indices.contains(nr), let ri = siRader.firstIndex(where: { $0.id == r.id }) else { return }
        siRader[ri].valgte = (siRader[ri].valgte ?? []) + [nr]
        await iKo(.oppdater("gjoreliste_si", r.id, ["valgte": siRader[ri].valgte ?? [], "valgt": nr]))
        let v = alle[nr]
        guard let cur = tasks.first(where: { $0.id == t.id }) else { return }
        // Legg bort, stryk og gjort tar oppgaven ut av lista. De gjøres først når Tor trykker Ferdig, så kortet ikke
        // forsvinner under fingeren (feiljakt 21.12.2026). Haken står med en gang.
        if Self.siVedFerdig.contains(v.type) {
            if kanKlar(cur) { siHoldKort.insert(t.id) }
            siHold.insert(t.id)
            return
        }
        // Oppgaven og kortet står til Tor trykker Ferdig, også når valget la den bort, strøk den eller endret den,
        // så han kan ta flere valg (Tor 19.12.2026)
        if kanKlar(cur) { siHoldKort.insert(t.id) }
        siHold.insert(t.id)
        var nyId: String?
        switch v.type {
        case "omskriv":
            if let nyT = v.t { await endreTekst(cur, tittel: nyT, notat: v.w ?? cur.w ?? "") }
        case "del_opp":
            guard let steg = v.steg, !steg.isEmpty, let i = tasks.firstIndex(where: { $0.id == t.id }) else { break }
            var plan = Forslag(id: "si-\(Int(Date().timeIntervalSince1970))", tittel: v.tittel)
            plan.type = "del_opp"; plan.steg = steg; plan.status = "ny"
            tasks[i].forslag = [plan] + (cur.forslag ?? [])   // først: delOpp tar den første nye planen (feiljakt 20.12.2026)
            await iKo(.oppdater("tasks", t.id, ["forslag": (tasks[i].forslag ?? []).map(\.json)]))
            _ = await delOpp(tasks[i])
        case "forslag":
            guard let nye = v.forslag, let i = tasks.firstIndex(where: { $0.id == t.id }) else { break }
            let prev = cur
            let gamle = (cur.forslag ?? []).map { f -> Forslag in
                guard (f.status ?? "ny") == "ny", f.type != "del_opp" else { return f }
                var g = f; g.status = "avvist"; g.svar_at = Day.nowISO(); return g
            }
            let stamp = Int(Date().timeIntervalSince1970)
            let lagt = nye.enumerated().map { (k, f) -> Forslag in var g = f; g.id = "si\(stamp)-\(k)"; g.status = "ny"; return g }
            tasks[i].forslag = gamle + lagt
            await iKo(.oppdater("tasks", t.id, ["forslag": (tasks[i].forslag ?? []).map(\.json)]))
            showUndo("Nye forslag.", nil) { [weak self] in
                guard let self else { return }
                if let j = self.tasks.firstIndex(where: { $0.id == t.id }) { self.tasks[j].forslag = prev.forslag }
                await self.iKo(.oppdater("tasks", t.id, ["forslag": (prev.forslag ?? []).map(\.json)]))
            }
        case "legg_bort":
            if let til = v.til, til > today {
                await snooze(cur, to: til)
                if let g = v.grunn, let i = tasks.firstIndex(where: { $0.id == t.id }) {
                    tasks[i].snooze_grunn = g
                    await iKo(.oppdater("tasks", t.id, ["snooze_grunn": g]))
                }
            } else {
                await ikkeNaa(cur)
            }
        case "stryk":
            await drop(cur)
        case "gjort":
            await complete(cur, historikk: false)
        case "ny_oppgave":
            if let nyT = v.t { nyId = await add(nyT) }
        default:
            break
        }
        await loggHendelse(hendelseTekst(cur, v), symbol: v.symbol, taskId: t.id,
                           angre: HendelseAngre(forrige: v.type == "ny_oppgave" ? nil : cur, ny_id: nyId))
        // Boksen lukker seg ikke av seg selv – Tor ser hakene og trykker Ferdig (Tor 19.12.2026)
    }

    /// Tekst fra Claude kan leses dager etter at den ble skrevet (Tor 21.12.2026: «mandag» skulle vært «i dag»).
    /// «mandag 21.12», «mandag 21. desember» og «i dag (21.12)» blir «i dag», «i går» eller står som de er.
    func relativDager(_ s: String) -> String {
        let mnd = ["januar", "februar", "mars", "april", "mai", "juni", "juli", "august", "september", "oktober", "november", "desember"]
        let mønster = #"(?:(?:i dag|i morgen)\s*\()?(?:(?:man|tirs|ons|tors|fre|lør|søn)dag\s+)?(\d{1,2})\.\s*(\d{1,2}|januar|februar|mars|april|mai|juni|juli|august|september|oktober|november|desember)\.?(?:\s*\d{4})?\)?"#
        // Mønsteret bygges én gang, ikke for hvert forslag hver gang det tegnes (yt-gjoreliste-7)
        guard let re = Self.relativRegex ?? { Self.relativRegex = try? NSRegularExpression(pattern: mønster, options: [.caseInsensitive]); return Self.relativRegex }() else { return s }
        let ns = s as NSString
        var ut = s
        let c = Calendar.current
        let idag = Day.parse(today), igaar = Day.parse(Day.add(today, -1))
        for m in re.matches(in: s, range: NSRange(location: 0, length: ns.length)).reversed() {
            let hel = ns.substring(with: m.range)
            // Bare når det står en ukedag eller «i dag»/«i morgen» foran – vanlige datoer («frist 21.12») står som de er
            guard hel.range(of: #"dag"#, options: [.caseInsensitive]) != nil else { continue }
            guard let d = Int(ns.substring(with: m.range(at: 1))) else { continue }
            let mt = ns.substring(with: m.range(at: 2)).lowercased()
            guard let mn = Int(mt) ?? mnd.firstIndex(of: mt).map({ $0 + 1 }) else { continue }
            let dag = c.dateComponents([.day, .month], from: idag), dagI = c.dateComponents([.day, .month], from: igaar)
            let ny: String? = (dag.day == d && dag.month == mn) ? "i dag" : (dagI.day == d && dagI.month == mn) ? "i går" : nil
            if let ny, let r = Range(m.range, in: ut) { ut.replaceSubrange(r, with: ny) }
        }
        return ut
    }

    static var relativRegex: NSRegularExpression?

    /// Trykk på et valg som alt er tatt, angrer det (Tor 21.12.2026: «Angre ved å klikke på denne igjen, ikke bare på
    /// toasten»). Valg som venter til Ferdig, tas bare ut; de andre settes tilbake som Angre i Historikk gjør.
    func siAngreValg(_ t: TaskRow, _ r: SiRad, _ nr: Int) async {
        guard let alle = r.valg, alle.indices.contains(nr), let ri = siRader.firstIndex(where: { $0.id == r.id }) else { return }
        siRader[ri].valgte = (siRader[ri].valgte ?? []).filter { $0 != nr }
        await iKo(.oppdater("gjoreliste_si", r.id, ["valgte": siRader[ri].valgte ?? []]))
        undoItem = nil
        let v = alle[nr]
        guard !Self.siVedFerdig.contains(v.type) else { return }
        // Hendelsen som hører til akkurat dette valget. Før ble det siste valget på oppgaven angret, så et trykk på
        // «Skriv om» kunne angre «Nye forslag» i stedet (kontroll 22.12.2026)
        let egne = hendelser.filter { $0.task_id == t.id && $0.angret != true && $0.angre != nil }
        let tekst = hendelseTekst(t, v)
        if let h = egne.first(where: { $0.tekst == tekst }) ?? egne.first(where: { $0.symbol == v.symbol }) {
            await angreHendelse(h)
        }
    }

    /// Valg som venter til Ferdig, fordi de tar oppgaven ut av lista.
    static let siVedFerdig: Set<String> = ["legg_bort", "stryk", "gjort"]

    /// Ferdig: boksen lukkes, og valgene som tar oppgaven ut av lista, gjøres nå – i samme bevegelse, så lista ikke
    /// hakker av to animasjoner etter hverandre (feiljakt 21.12.2026). Trygt å kjøre to ganger: det som alt er gjort, hoppes over.
    func siFerdig(_ t: TaskRow, _ r: SiRad) async {
        siApen.remove(t.id); siHold.remove(t.id); siHoldKort.remove(t.id)
        if let i = siRader.firstIndex(where: { $0.id == r.id }) { siRader[i].lukket = true }
        await siUtforVentende(t, r)
        await siLukk(r)
    }

    /// Utfører valgene i runden som ventet til Ferdig. Det som alt er gjort, hoppes over.
    func siUtforVentende(_ t: TaskRow, _ r: SiRad) async {
        let alle = r.valg ?? []
        let valgte = (siRader.first { $0.id == r.id }?.valgte ?? r.valgte ?? []).filter { alle.indices.contains($0) }
        let vent = valgte.map { alle[$0] }.filter { Self.siVedFerdig.contains($0.type) }
        for v in vent {
            guard let cur = tasks.first(where: { $0.id == t.id }), cur.done != true, cur.dropped != true else { break }
            switch v.type {
            case "legg_bort":
                if let til = v.til, til > today {
                    guard cur.snooze != til else { continue }
                    await snooze(cur, to: til)
                    if let g = v.grunn, let i = tasks.firstIndex(where: { $0.id == t.id }) {
                        tasks[i].snooze_grunn = g
                        await iKo(.oppdater("tasks", t.id, ["snooze_grunn": g]))
                    }
                } else {
                    await ikkeNaa(cur)
                }
            case "stryk": await drop(cur)
            case "gjort": await complete(cur, historikk: false)
            default: break
            }
            await loggHendelse(hendelseTekst(cur, v), symbol: v.symbol, taskId: t.id, angre: HendelseAngre(forrige: cur, ny_id: nil))
        }
    }

    /// «Snipen: lagt bort til 4. januar» – kort tekst til Historikk.
    func hendelseTekst(_ t: TaskRow, _ v: SiValg) -> String {
        let navn = t.t
        switch v.type {
        case "legg_bort":
            if let til = v.til, til > today { return "\(navn): lagt bort til \(Hendelse.dato(til))" }
            return "\(navn): ikke nå"
        case "stryk": return "\(navn): strøket"
        case "gjort": return "\(navn): gjort"
        case "omskriv": return "Skrevet om: \(v.t ?? navn)"
        case "del_opp": return "\(navn): delt opp i \(v.steg?.count ?? 0) steg"
        case "forslag": return "\(navn): nye forslag"
        case "ny_oppgave": return "Ny oppgave: \(v.t ?? v.tittel)"
        default: return "\(navn): \(v.tittel)"
        }
    }
}
