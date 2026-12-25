import SwiftUI

// Utlegg og utbetalinger (0.12, Tor 5.12.2026: «Sjekk før 4. mars da, og sjekk både kortkonto og driftskonto …
// Lag så en egen side i appen for alle disse manglende utbetalingene så jeg kan se det på en mer oversiktlig måte»).
//
// Kravene (utlegg og videresendte fakturaer folk har bedt foreningen betale) ligger i public.regnskap_utlegg,
// fylt fra kasserer-e-posten. Siden henter ALLE banklinjer i år fra driftskontoen og kortkontoen (også ferdig førte)
// med Fiken-innloggingen og sjekker selv hva som er betalt: samme mottaker (navn eller kontonummer) og samme beløp,
// eller flere krav fra samme person betalt samlet. To betalinger av samme beløp til samme mottaker = «Betalt to ganger?».

struct Utlegg: Decodable, Identifiable, Hashable {
    let id: Int
    let person: String
    let mottaker: String
    let konto: String?
    let dato: String
    let belop: Double
    let beskrivelse: String
    let type: String
    let belop_fra: String
    let epost_trad: String?
    let gruppe: String?
    let merknad: String?
    let betalt_dato: String?
    let betalt_belop: Double?
    let markert_betalt: String?
    /// Betales fra en konto som ikke er i Fiken (Tor 5.12.2026: to klubber i en annen bank)
    let annen_konto: String?
}

/// Hva siden fant for ett krav
struct UtleggTreff: Hashable {
    enum Tilstand: Hashable { case betalt, betaltToGanger, tilbakebetalt, ikkeBetalt, markertBetalt, annenKonto }
    var tilstand: Tilstand
    var linje: Banklinje?
    var ekstra: Banklinje?
    /// Betalt to ganger, men pengene kom tilbake (Tor 7.12.2026: leverandøren satte dem inn uten kreditnota eller e-post)
    var retur: Banklinje?
    /// Betalt samlet med andre krav (sum)
    var samlet: Double?
}

enum UtleggSjekk {
    static func sifre(_ s: String?) -> String { (s ?? "").filter(\.isNumber) }

    static func dag(_ s: String) -> Date? { ISO8601DateFormatter.dato.date(from: String(s.prefix(10))) }

    // Ytelse (gk-regnskap-3-04): små tekst, sifre og dato regnes ut én gang per linje og krav – før ble de bygd på nytt
    // for hver sammenligning (alle banklinjer i året × alle krav). Selve sjekken kjøres utenfor hovedtråden (UtleggModell).

    /// Banklinja med det sammenligningen trenger, regnet ut én gang
    private struct Linje {
        let l: Banklinje
        let tekst: String
        let sifre: String
        let dag: Date?
        init(_ l: Banklinje) {
            self.l = l
            tekst = "\(l.tittel) \(l.tekst) \(l.mottaker ?? "")".lowercased()
            sifre = UtleggSjekk.sifre(l.tekst)
            dag = UtleggSjekk.dag(l.dato)
        }
    }

    /// Kravet med det sammenligningen trenger, regnet ut én gang
    private struct Krav {
        let mottaker: String
        let forst: String?
        let sist: String?
        let konto: String
        let dag: Date?
        init(_ u: Utlegg) {
            mottaker = u.mottaker.lowercased()
            let deler = mottaker.split(separator: " ")
            forst = deler.count >= 2 ? deler.first.map(String.init) : nil
            sist = deler.count >= 2 ? deler.last.map(String.init) : nil
            konto = UtleggSjekk.sifre(u.konto)
            dag = UtleggSjekk.dag(u.dato)
        }
    }

    private static func gjelder(_ l: Linje, _ k: Krav) -> Bool {
        if l.tekst.contains(k.mottaker) { return true }
        // Første og siste navn (banken skriver av og til «Grøndal», e-posten «Grondal»)
        if let f = k.forst, let e = k.sist, l.tekst.contains(f), l.tekst.contains(e) { return true }
        return k.konto.count == 11 && l.sifre.contains(k.konto)
    }

    /// Linja kan være betalingen: utgående, og tidligst ti dager før kravet kom (folk sender kvitteringen etterpå)
    private static func mulig(_ l: Linje, _ k: Krav) -> Bool {
        guard l.l.belop < 0, let ld = l.dag, let ud = k.dag else { return false }
        return ld >= ud.addingTimeInterval(-10 * 86400) && gjelder(l, k)
    }

    static func sjekk(krav: [Utlegg], linjer: [Banklinje]) -> [Int: UtleggTreff] {
        var brukt = Set<Int>()
        var svar: [Int: UtleggTreff] = [:]
        let sortert = krav.sorted { ($0.dato, $0.id) < ($1.dato, $1.id) }
        var kravAv: [Int: Krav] = [:]
        for u in krav { kravAv[u.id] = Krav(u) }
        let alle = linjer.map(Linje.init)
        let ut = alle.filter { $0.l.belop < 0 }.sorted { $0.l.dato < $1.l.dato }
        // 1) Samme beløp
        for u in sortert {
            guard let k = kravAv[u.id] else { continue }
            if let l = ut.first(where: { !brukt.contains($0.l.id) && abs(abs($0.l.kroner) - u.belop) < 0.01 && mulig($0, k) }) {
                brukt.insert(l.l.id)
                svar[u.id] = .init(tilstand: .betalt, linje: l.l)
            }
        }
        // 2) Flere krav fra samme mottaker betalt samlet (samme gruppe, ellers alle som gjenstår før linja)
        for u in sortert where svar[u.id] == nil {
            guard let k = kravAv[u.id] else { continue }
            let rest = sortert.filter { svar[$0.id] == nil && $0.mottaker == u.mottaker }
            for l in ut where !brukt.contains(l.l.id) && mulig(l, k) {
                let kandidater = rest.filter { ($0.gruppe != nil && $0.gruppe == u.gruppe) || (u.gruppe == nil && $0.dato <= l.l.dato) }
                let sum = kandidater.reduce(0) { $0 + $1.belop }
                if kandidater.count > 1, abs(abs(l.l.kroner) - sum) < 0.01 {
                    brukt.insert(l.l.id)
                    for c in kandidater { svar[c.id] = .init(tilstand: .betalt, linje: l.l, samlet: sum) }
                    break
                }
            }
        }
        // 3) Betalt to ganger? Ny utgående linje til samme mottaker med (nesten) samme beløp innen 60 dager
        for u in sortert {
            guard var t = svar[u.id], let l = t.linje, t.samlet == nil, let ld = dag(l.dato), let k = kravAv[u.id] else { continue }
            if let to = ut.first(where: { !brukt.contains($0.l.id) && $0.l.id != l.id && abs(abs($0.l.kroner) - u.belop) < 1
                && ($0.dag.map { abs($0.timeIntervalSince(ld)) < 60 * 86400 } ?? false) && gjelder($0, k) }) {
                brukt.insert(to.l.id)
                t.tilstand = .betaltToGanger
                t.ekstra = to.l
                // Pengene tilbake? Innbetaling fra samme mottaker med samme beløp etter den andre betalingen, innen et år.
                // Leverandører sender sjelden kreditnota for dette, så banklinja er det eneste sporet.
                let siste = max(ld, to.dag ?? ld)
                if let tilbake = alle.first(where: { $0.l.belop > 0 && !brukt.contains($0.l.id)
                    && (abs($0.l.kroner - abs(to.l.kroner)) < 1 || abs($0.l.kroner - abs(l.kroner)) < 1)
                    && ($0.dag.map { $0 >= siste && $0.timeIntervalSince(siste) < 366 * 86400 } ?? false) && gjelder($0, k) }) {
                    brukt.insert(tilbake.l.id)
                    t.tilstand = .tilbakebetalt
                    t.retur = tilbake.l
                }
                svar[u.id] = t
            }
        }
        // 4) Resten: ikke betalt (eller Tor har sagt at det er betalt, eller det betales fra en konto utenfor Fiken)
        for u in sortert where svar[u.id] == nil {
            svar[u.id] = .init(tilstand: u.markert_betalt != nil ? .markertBetalt : u.annen_konto != nil ? .annenKonto : .ikkeBetalt)
        }
        return svar
    }

    /// Sjekken utenfor hovedtråden, så siden ikke hakker når den åpnes eller Betalt markeres (gk-regnskap-3-04)
    static func sjekkIBakgrunnen(krav: [Utlegg], linjer: [Banklinje]) async -> [Int: UtleggTreff] {
        await Task.detached(priority: .userInitiated) { sjekk(krav: krav, linjer: linjer) }.value
    }

    /// Uten banklinjer (ikke logget inn i Fiken): bruk gjennomgangen som står i databasen
    static func fraDatabasen(_ krav: [Utlegg]) -> [Int: UtleggTreff] {
        Dictionary(uniqueKeysWithValues: krav.map { u in
            (u.id, UtleggTreff(tilstand: u.markert_betalt != nil ? .markertBetalt
                               : u.betalt_dato == nil && u.annen_konto != nil ? .annenKonto
                               : u.betalt_dato != nil ? (u.merknad?.contains("Tilbakebetalt") == true ? .tilbakebetalt
                                                         : u.merknad?.contains("to ganger") == true ? .betaltToGanger : .betalt) : .ikkeBetalt))
        })
    }
}

extension ISO8601DateFormatter {
    static let dato: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withFullDate]
        return f
    }()
}

@MainActor
final class UtleggModell: ObservableObject {
    @Published var krav: [Utlegg] = []
    @Published var treff: [Int: UtleggTreff] = [:]
    @Published var linjer: [Banklinje] = []
    @Published var sjekketMotBanken = false
    @Published var laster = false
    /// Kravene er hentet minst én gang, så en tom liste betyr at det ikke er noen
    @Published var hentet = false
    @Published var feil: String?

    var ikkeBetalt: [Utlegg] { krav.filter { treff[$0.id]?.tilstand == .ikkeBetalt } }
    var toGanger: [Utlegg] { krav.filter { treff[$0.id]?.tilstand == .betaltToGanger } }
    var betalt: [Utlegg] { krav.filter { t in treff[t.id].map { [UtleggTreff.Tilstand.betalt, .markertBetalt, .tilbakebetalt].contains($0.tilstand) } ?? false } }
    var annenKonto: [Utlegg] { krav.filter { treff[$0.id]?.tilstand == .annenKonto } }
    var sumIkkeBetalt: Double { ikkeBetalt.reduce(0) { $0 + $1.belop } }

    func last(web: FikenWeb, kontoer: [Bankkontovalg]) async {
        // Oversikt og Utlegg kan starte hentingen samtidig: aldri to like hentinger parallelt (feiljakt gj-b35-06)
        guard !laster else { return }
        laster = true
        defer { laster = false }
        feil = nil
        do {
            krav = try JSONDecoder().decode([Utlegg].self, from: try await API.rpc("regnskap_utlegg"))
            hentet = true
        } catch {
            feil = norskFeil(error)
            return
        }
        treff = UtleggSjekk.fraDatabasen(krav)
        guard web.innlogget == true else { return }
        // Alle linjer i driftskontoen og kortkontoen, også de som er ført
        var alle: [Banklinje] = []
        do {
            var valg = kontoer.filter { ["1920:10001", "1920:10002"].contains($0.kontokode) }
            if valg.isEmpty {
                valg = try await web.get("bank/bkbf/kontoer").a
                    .map { Bankkontovalg(id: $0["bankkontoId"].i ?? 0, navn: $0["bankkontoInfo"]["navn"].s ?? "",
                                         kontokode: $0["bankkontoInfo"]["kontokode"].s ?? "", nye: 0) }
                    .filter { ["1920:10001", "1920:10002"].contains($0.kontokode) }
            }
            var ufullstendig: [String] = []
            // De to kontoene hentes samtidig (før etter hverandre, opptil 40 sider hver – gk-regnskap-3-04).
            // Resultatet settes sammen i kontorekkefølgen, så sjekken blir den samme hver gang.
            var perKonto: [Int: (linjer: [Banklinje], helt: Bool)] = [:]
            try await withThrowingTaskGroup(of: (Int, [Banklinje], Bool).self) { g in
                for (i, k) in valg.enumerated() {
                    g.addTask { @MainActor in
                        var funnet: [Banklinje] = []
                        var side = 0, antall = 0, helt = false
                        while side < 40 {
                            let s = try await web.get("bank/bkbf/linjer?bankkonto=\(k.id)&inkluderBehandlet=true&inkluderIgnorert=true&nyesteForst=false&pageNumber=\(side)")
                            let nye = s["data"].a.map(Banklinje.init)
                            funnet += nye
                            antall += nye.count
                            // Oppgir ikke Fiken antallet, leses det til en tom side – ellers sto «Ikke betalt» på det som lå lenger bak
                            if nye.isEmpty || antall >= (s["totalResults"].i ?? .max) { helt = true; break }
                            side += 1
                        }
                        return (i, funnet, helt)
                    }
                }
                for try await (i, funnet, helt) in g { perKonto[i] = (funnet, helt) }
            }
            for (i, k) in valg.enumerated() {
                alle += perKonto[i]?.linjer ?? []
                // Grensen nådd uten at alt er hentet: si fra i stedet for å stoppe stille (feiljakt gj-b35-07)
                if perKonto[i]?.helt == false { ufullstendig.append(k.navn) }
            }
            linjer = alle
            treff = await UtleggSjekk.sjekkIBakgrunnen(krav: krav, linjer: alle)
            sjekketMotBanken = true
            if !ufullstendig.isEmpty {
                feil = "Fikk ikke hentet alle banklinjene på \(ufullstendig.joined(separator: " og ")). Nye utbetalinger kan mangle, så «Ikke betalt» kan være feil."
            }
        } catch where erAvbrutt(error) {   // Tor gikk videre: ingen feil
        } catch {
            feil = "Fikk ikke hentet banklinjene: \(norskFeil(error)). Viser gjennomgangen fra databasen."
        }
    }

    /// Svarer false (og setter feil) hvis markeringen ikke ble lagret – da skal ikke «Markert som betalt» vises (feiljakt 6.12.2026)
    @discardableResult
    func marker(_ u: Utlegg, betalt: Bool) async -> Bool {
        do {
            _ = try await API.rpc("regnskap_utlegg_marker", ["p_id": u.id, "p_betalt": betalt])
        } catch {
            feil = betalt ? "Fikk ikke markert utlegget til \(u.person) som betalt: \(norskFeil(error))"
                          : "Fikk ikke angret markeringen for \(u.person): \(norskFeil(error))"
            return false
        }
        if let data = try? await API.rpc("regnskap_utlegg"), let nye = try? JSONDecoder().decode([Utlegg].self, from: data) {
            krav = nye
        }
        if sjekketMotBanken {
            treff[u.id] = await UtleggSjekk.sjekkIBakgrunnen(krav: krav, linjer: linjer)[u.id]
        } else {
            treff[u.id] = UtleggSjekk.fraDatabasen(krav)[u.id]
        }
        return true
    }
}

/// Raden i Oversikt
struct UtleggOversiktRad: View {
    @ObservedObject var m: UtleggModell
    var body: some View {
        let n = m.ikkeBetalt.count, d = m.toGanger.count
        RadInnhold(prikk: n + d > 0 ? .orange : (m.krav.isEmpty ? .gray : .green),
                   tittel: "Utlegg og utbetalinger",
                   under: m.krav.isEmpty ? (m.laster ? "Sjekker" : "Ingen utlegg registrert")
                       : n + d == 0 ? "Alle \(m.krav.count) er betalt"
                       : [n > 0 ? "\(n) ikke betalt" : nil, d > 0 ? "\(d) betalt to ganger?" : nil].compactMap { $0 }.joined(separator: " · "),
                   underFarge: n + d > 0 ? .orange : .secondary,
                   belop: n > 0 ? m.sumIkkeBetalt : nil)
    }
}

/// Siden
struct UtleggView: View {
    @EnvironmentObject var web: FikenWeb
    @EnvironmentObject var sm: SuperforingModell
    @EnvironmentObject var store: Store
    @ObservedObject var m: UtleggModell

    private var personer: [(navn: String, krav: [Utlegg])] {
        Dictionary(grouping: m.betalt, by: \.person).map { ($0.key, $0.value.sorted { $0.dato < $1.dato }) }.sorted { $0.navn < $1.navn }
    }

    var body: some View {
        List {
            if web.innlogget != true {
                Section {
                    Label("Logg inn på Fiken i Superføring for å sjekke mot banken nå", systemImage: "person.crop.circle.badge.exclamationmark")
                } footer: {
                    Text("Til da vises den lagrede gjennomgangen.")
                }
            }

            // Før sto siden helt blank (feiljakt 2026-12-25-skjerm-regnskap-utlegg-tom)
            if m.krav.isEmpty && m.hentet && !m.laster {
                ContentUnavailableView("Ingen utlegg registrert", systemImage: "tray",
                                       description: Text("Utlegg folk ber om på e-post til kassereren, vises her."))
                    .listRowBackground(Color.clear)
            }

            if !m.ikkeBetalt.isEmpty {
                Section {
                    ForEach(m.ikkeBetalt) { u in
                        NavigationLink(value: u) {
                            RadInnhold(prikk: .orange, tittel: u.person,
                                       under: "\(u.beskrivelse) · bedt om \(kortDato(u.dato))", underFarge: .orange, belop: u.belop)
                        }
                        .swipeActions(edge: .leading, allowsFullSwipe: true) {
                            Button("Betalt", systemImage: "checkmark") { marker(u) }.tint(.green)
                        }
                    }
                } header: {
                    Text("Ikke betalt · \(kr(m.sumIkkeBetalt))")
                } footer: {
                    Text("Ingen utbetaling med dette beløpet til mottakeren i banken.\nBetalt på en annen måte: trykk på kravet og «Marker som betalt».")
                }
            }

            if !m.toGanger.isEmpty {
                Section {
                    ForEach(m.toGanger) { u in
                        NavigationLink(value: u) {
                            let t = m.treff[u.id]
                            RadInnhold(prikk: .orange, tittel: u.mottaker,
                                       under: "\(u.beskrivelse) · betalt \(kortDato(t?.linje?.dato ?? u.betalt_dato)) og \(t?.ekstra.map { kortDato($0.dato) } ?? "senere")",
                                       underFarge: .orange, belop: u.belop)
                        }
                    }
                } header: {
                    Text("Betalt to ganger?")
                } footer: {
                    Text("To like utbetalinger, ingen penger tilbake.\nEr det samme regning: be om pengene tilbake.")
                }
            }

            if !m.annenKonto.isEmpty {
                Section {
                    ForEach(m.annenKonto) { u in
                        NavigationLink(value: u) {
                            RadInnhold(prikk: .gray, tittel: u.person,
                                       under: "\(u.beskrivelse) · bedt om \(kortDato(u.dato))", belop: u.belop)
                        }
                    }
                } header: {
                    Text("Betales fra en annen konto")
                } footer: {
                    Text("Kontoen er ikke i Fiken, så appen kan ikke se betalingen.")
                }
            }

            if !personer.isEmpty {
                Section {
                    ForEach(personer, id: \.navn) { p in
                        NavigationLink {
                            UtleggPersonView(navn: p.navn, krav: p.krav, m: m)
                        } label: {
                            RadInnhold(prikk: .green, tittel: p.navn,
                                       under: "\(p.krav.count) utlegg · siste betalt \(kortDato(p.krav.compactMap { m.treff[$0.id]?.linje?.dato ?? $0.betalt_dato }.max()))",
                                       belop: p.krav.reduce(0) { $0 + $1.belop })
                        }
                    }
                } header: {
                    Text("Betalt i år")
                }
            }
        }
        .navigationTitle("Utlegg")
        .navigationSubtitle(undertittel)
        .navigationDestination(for: Utlegg.self) { UtleggDetaljView(u: $0, m: m) }
        .oppdaterbar { await m.last(web: web, kontoer: sm.kontoer) }
        .overlay {
            if m.krav.isEmpty && m.laster { Venter("Sjekker banklinjene i Fiken") }
        }
        .task { if m.krav.isEmpty || !m.sjekketMotBanken { await m.last(web: web, kontoer: sm.kontoer) } }
        // Feilen som banner øverst i stedet for rød tekst i lista (gk-regnskap-3-02); Prøv igjen henter på nytt
        .feilBanner($m.feil, sted: "regnskap utlegg") { Task { await m.last(web: web, kontoer: sm.kontoer) } }
    }

    private var undertittel: String {
        if m.laster { return "Sjekker banklinjene" }
        let bedt = m.krav.reduce(0) { $0 + $1.belop }
        return "Bedt om \(kr(bedt)) i år · \(m.sjekketMotBanken ? "sjekket mot banken nå" : "fra den lagrede gjennomgangen")"
    }

    private func marker(_ u: Utlegg) {
        Task {
            guard await m.marker(u, betalt: true) else { return }   // feilen vises i banneret øverst
            store.vis(.init(tekst: "Markert som betalt") { _ = await m.marker(u, betalt: false) })
        }
    }
}

/// Alle betalte utlegg for én person
struct UtleggPersonView: View {
    let navn: String
    let krav: [Utlegg]
    @ObservedObject var m: UtleggModell
    var body: some View {
        List {
            Section {
                ForEach(krav) { u in
                    NavigationLink(value: u) {
                        let t = m.treff[u.id]
                        RadInnhold(prikk: .green, tittel: u.beskrivelse,
                                   under: t?.tilstand == .markertBetalt ? "Bedt om \(kortDato(u.dato)) · markert som betalt"
                                       : t?.tilstand == .tilbakebetalt ? "Betalt to ganger · fikk tilbake \(kortDato(t?.retur?.dato))"
                                       : "Bedt om \(kortDato(u.dato)) · betalt \(kortDato(t?.linje?.dato ?? u.betalt_dato))",
                                   belop: u.belop)
                    }
                }
            } footer: {
                Text("Bedt om \(kr(krav.reduce(0) { $0 + $1.belop })) · betalt \(kr(krav.reduce(0) { $0 + $1.belop }))")
            }
        }
        .navigationTitle(navn)
    }
}

/// Ett krav: hva det gjelder, hva banken viser og hva du kan gjøre
struct UtleggDetaljView: View {
    let u: Utlegg
    @ObservedObject var m: UtleggModell
    @EnvironmentObject var store: Store
    @Environment(\.openURL) private var openURL

    /// Lenke til e-posttråden i Gmail. Kontoen hentes fra Google-innloggingen i appen
    /// (kasserer-kontoen) – adressen står aldri i koden. Uten innlogging åpner Gmail standardkontoen.
    static func gmailLenke(trad: String) -> URL? {
        var k = URLComponents(string: "https://mail.google.com/mail/")
        if let e = UserDefaults.standard.string(forKey: "googleEpost"), !e.isEmpty {
            k?.queryItems = [URLQueryItem(name: "authuser", value: e)]
        }
        k?.fragment = "all/" + trad
        return k?.url
    }

    var body: some View {
        let t = m.treff[u.id]
        List {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text(kr(u.belop)).font(.largeTitle.weight(.semibold)).monospacedDigit()
                    Text(status(t)).foregroundStyle(farge(t))
                }
                .padding(.vertical, 4)
            }
            Section {
                LabeledContent("Gjelder", value: u.beskrivelse)
                LabeledContent("Bedt om av", value: u.person)
                if u.mottaker != u.person { LabeledContent("Betales til", value: u.mottaker) }
                LabeledContent("Bedt om", value: datoTekst(u.dato))
                if let k = u.konto {
                    LabeledContent("Kontonummer", value: k)
                        .contextMenu { Button("Kopier", systemImage: "doc.on.doc") { UIPasteboard.general.string = UtleggSjekk.sifre(k) } }
                }
                if u.belop_fra == "betaling" {
                    Text("Beløpet er hentet fra utbetalingen, ikke fra kvitteringen.").font(.footnote).foregroundStyle(.secondary)
                }
                if let n = u.merknad { Text(n).font(.footnote).foregroundStyle(.secondary) }
            }
            if let l = t?.linje {
                Section {
                    NavigationLink(value: l) { BanklinjeTreff(linje: l) }
                    if let e = t?.ekstra { NavigationLink(value: e) { BanklinjeTreff(linje: e) } }
                    if let r = t?.retur { NavigationLink(value: r) { BanklinjeTreff(linje: r) } }
                } header: {
                    Text(t?.retur != nil ? "Utbetalingene og pengene tilbake" : t?.ekstra != nil ? "Utbetalingene" : "Utbetalingen")
                } footer: {
                    if let s = t?.samlet { Text("Betalt samlet med andre utlegg: \(kr(s)).") }
                    else if t?.retur != nil { Text("Det kom ingen kreditnota. Banklinja med pengene tilbake føres som tilbakebetaling i Superføring – appen lager et internt bilag.") }
                }
            }
            Section {
                if let tr = u.epost_trad, let url = Self.gmailLenke(trad: tr) {
                    Button("Åpne e-posten", systemImage: "envelope") { openURL(url) }
                }
                if let k = u.konto, t?.tilstand == .ikkeBetalt {
                    Button("Kopier kontonummeret", systemImage: "doc.on.doc") { UIPasteboard.general.string = UtleggSjekk.sifre(k) }
                }
                if t?.tilstand == .ikkeBetalt {
                    Button("Marker som betalt", systemImage: "checkmark.circle") {
                        Task {
                            if await m.marker(u, betalt: true) {
                                store.vis(.init(tekst: "Markert som betalt") { _ = await m.marker(u, betalt: false) })
                            } else {
                                store.feil = m.feil
                            }
                        }
                    }
                } else if t?.tilstand == .markertBetalt {
                    Button("Ikke betalt likevel", systemImage: "arrow.uturn.backward") {
                        Task { if !(await m.marker(u, betalt: false)) { store.feil = m.feil } }
                    }
                }
            }
        }
        .navigationTitle(u.person)
        .tittelInline()
    }

    private func status(_ t: UtleggTreff?) -> String {
        switch t?.tilstand {
        case .betalt: return "Betalt \(datoTekst(t?.linje?.dato ?? u.betalt_dato))"
        case .betaltToGanger: return "Betalt to ganger? \(kortDato(t?.linje?.dato ?? u.betalt_dato)) og \(t?.ekstra.map { kortDato($0.dato) } ?? "senere")"
        case .tilbakebetalt: return "Betalt to ganger – fikk pengene tilbake \(t?.retur.map { datoTekst($0.dato) } ?? "senere")"
        case .markertBetalt: return "Markert som betalt av deg"
        case .annenKonto: return u.annen_konto ?? "Betales fra en annen konto"
        default: return "Ikke betalt – ingen utbetaling funnet"
        }
    }

    private func farge(_ t: UtleggTreff?) -> Color {
        switch t?.tilstand {
        case .betalt, .markertBetalt, .tilbakebetalt: return .green
        case .annenKonto: return .secondary
        default: return .orange
        }
    }
}
