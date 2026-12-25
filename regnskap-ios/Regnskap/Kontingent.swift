import SwiftUI

/// Kontingentarket for én måned, lest fra Google Disk (CSV-eksport av første fane)
struct Kontingentark {
    struct Rad: Identifiable, Hashable {
        let klubb: String
        let medlemmer: Int
        let utbetaling: Double
        let faktor: Double
        let merknad: String
        var id: String { klubb }
        /// Kort navn som også står i bankteksten: «Flytoget», «CargoNet», «Vy» …
        var nokkel: String { Kontingentark.nokkel(klubb) }
    }

    var rader: [Rad] = []
    var grunnbelop: Double?
    var totalMedlemmer: Int?
    var totalUtbetaling: Double?
    /// Σ medlemmer × faktor (vektet antall, f.eks. 814,75) – ikke et medlemstall
    var beregnetTotal: Double?

    static func nokkel(_ s: String) -> String {
        let l = s.lowercased().replacingOccurrences(of: " ", with: "")
        for k in ["flytoget", "cargonet", "banenor", "onrail", "sj", "vy"] where l.hasSuffix(k) || l.contains("klubb" + k) { return k }
        return l
    }

    /// Medlemstallet i bankteksten «Kontingent mai medlemmer 46» (BaneNor og OnRail fra mai 2026, uten klubbnavn)
    static func medlemmer(i l: Banklinje) -> Int? {
        let t = l.tekst.lowercased()
        // Billig forsjekk og ferdig bygget regex (yt-regnskap-17): kalles for hver banklinje i hver tegning av forsiden
        guard t.contains("medlemmer"), let r = t.treff(#"konti(n)?gent\s+\S+\s+medlemmer\s+\d+"#) else { return nil }
        return Int(t[r].split(separator: " ").last ?? "")
    }

    /// Fordelingsnøkkelen i arket: færre enn 50 → 2, 90 → 1,25, 125 → 1, ellers 0,75
    static func forventetFaktor(_ m: Int) -> Double { m < 50 ? 2 : m < 90 ? 1.25 : m < 125 ? 1 : 0.75 }

    init(csv: String) {
        let linjer = Self.les(csv)
        var kol: (navn: Int, medl: Int, utb: Int, faktor: Int)?
        for (i, r) in linjer.enumerated() {
            if let g = r.firstIndex(where: { $0.trimmingCharacters(in: .whitespaces).hasPrefix("Grunnbeløp") }) {
                grunnbelop = r[(g + 1)...].compactMap { Tolker.tall($0) }.first
            }
            if kol == nil, let n = r.firstIndex(of: "Klubbnavn") {
                kol = (n,
                       r.firstIndex { $0.lowercased().contains("medlemmer") } ?? n + 2,
                       r.firstIndex { $0.lowercased().contains("utbetaling") } ?? n + 3,
                       r.firstIndex { $0.lowercased().contains("faktor") } ?? n + 4)
                for rad in linjer[(i + 1)...] {
                    func celle(_ j: Int) -> String { j < rad.count ? rad[j].trimmingCharacters(in: .whitespaces) : "" }
                    let navn = celle(n)
                    if navn.lowercased().hasPrefix("klubb") {
                        let merknad = rad.indices.filter { $0 > kol!.faktor }.map { celle($0) }.filter { !$0.isEmpty }.joined(separator: " ")
                        rader.append(Rad(klubb: navn, medlemmer: Int(Tolker.tall(celle(kol!.medl)) ?? 0),
                                         utbetaling: Tolker.tall(celle(kol!.utb)) ?? 0,
                                         faktor: Tolker.tall(celle(kol!.faktor)) ?? 0, merknad: merknad))
                    } else if rad.contains(where: { $0.trimmingCharacters(in: .whitespaces) == "Total" }) {
                        totalMedlemmer = Int(Tolker.tall(celle(kol!.medl)) ?? 0)
                        totalUtbetaling = Tolker.tall(celle(kol!.utb))
                    } else if rad.contains(where: { $0.trimmingCharacters(in: .whitespaces) == "Beregnet total" }) {
                        beregnetTotal = Tolker.tall(celle(kol!.medl))
                    } else if !rader.isEmpty && navn.isEmpty && totalMedlemmer != nil {
                        break
                    }
                }
            }
        }
    }

    /// Feil og avvik i selve arket
    var avvik: [String] {
        var a: [String] = []
        let g = grunnbelop ?? 85
        for r in rader {
            let riktig = (g * Double(r.medlemmer) * r.faktor * 100).rounded() / 100
            if abs(riktig - r.utbetaling) > 0.5 {
                a.append("\(r.klubb): \(kr(r.utbetaling)) i arket, men \(r.medlemmer) × \(belopTekst(g)) × \(belopTekst(r.faktor)) = \(kr(riktig))")
            }
            let f = Self.forventetFaktor(r.medlemmer)
            if abs(f - r.faktor) > 0.001 {
                a.append("\(r.klubb): \(r.medlemmer) medlemmer gir faktor \(belopTekst(f)), arket bruker \(belopTekst(r.faktor))")
            }
        }
        let sumM = rader.reduce(0) { $0 + $1.medlemmer }
        let sumU = rader.reduce(0) { $0 + $1.utbetaling }
        if let t = totalMedlemmer, t != sumM { a.append("Totalt antall medlemmer er \(t), men klubbene summerer til \(sumM)") }
        if let t = totalUtbetaling, abs(t - sumU) > 0.5 { a.append("Total utbetaling er \(kr(t)), men klubbene summerer til \(kr(sumU))") }
        // «Beregnet total» er medlemmer × faktor summert (vektet), ikke antall medlemmer
        let vektet = rader.reduce(0.0) { $0 + Double($1.medlemmer) * $1.faktor }
        if let b = beregnetTotal, abs(b - vektet) > 0.01 {
            a.append("«Beregnet total» er \(belopTekst(b)) i arket, men medlemmer × faktor summerer til \(belopTekst(vektet))")
        }
        return a
    }

    /// Enkel CSV-leser (Google-eksport: komma, anførselstegn rundt felt med komma/linjeskift)
    static func les(_ s: String) -> [[String]] {
        var rader: [[String]] = [], rad: [String] = [], felt = "", iSitat = false
        var i = s.startIndex
        while i < s.endIndex {
            let c = s[i]
            if iSitat {
                if c == "\"" {
                    let n = s.index(after: i)
                    if n < s.endIndex, s[n] == "\"" { felt.append("\""); i = n } else { iSitat = false }
                } else { felt.append(c) }
            } else if c == "\"" { iSitat = true }
            else if c == "," { rad.append(felt); felt = "" }
            else if c == "\n" || c == "\r\n" { rad.append(felt); rader.append(rad); rad = []; felt = "" }
            else if c != "\r" { felt.append(c) }
            i = s.index(after: i)
        }
        if !felt.isEmpty || !rad.isEmpty { rad.append(felt); rader.append(rad) }
        return rader
    }
}

/// Én kontingentutbetaling (alle klubb-linjene samme dag) mot månedsarket på Google Disk
struct KontingentView: View {
    let dato: String
    let linjer: [Banklinje]
    /// I en økt: kalles med antall registrerte i stedet for å lukke siden
    var naarFerdig: ((Int) -> Void)? = nil

    @EnvironmentObject var disk: GoogleDisk
    @EnvironmentObject var web: FikenWeb
    @EnvironmentObject var store: Store
    @EnvironmentObject var m: SuperforingModell
    @Environment(\.dismiss) var lukk
    /// Kontoen utbetalingen står på – ikke nødvendigvis den som er valgt i menyen (forsiden viser alle kontoene)
    private var bank: Bankkontovalg? { linjer.first.flatMap { m.konto(for: $0) } ?? m.valgt }

    @State private var alleArk: [GoogleDisk.Ark] = []
    @State private var ark: GoogleDisk.Ark?
    @State private var innhold: Kontingentark?
    /// Linjer som er ført i denne visningen – tas ut så et nytt trykk på Registrer ikke fører dem to ganger
    @State private var registrerte: Set<Int> = []
    @State private var laster = false
    @State private var feil: String?
    @State private var bekreft = false
    @State private var jobber = false
    @State private var framdrift = ""
    /// Fant ikke noe ark laget nær utbetalingsdagen – trolig ikke lastet opp ennå
    @State private var arkMangler = false
    /// Kontingentkjøp som faktisk er registrert i Fiken rundt utbetalingen (konto 745x)
    @State private var registrert: [J] = []

    /// Første og siste dag i utbetalingen (klubbene får ikke alltid pengene samme dag)
    private var periode: String {
        let d = linjer.map(\.dato).sorted()
        guard let f = d.first, let s = d.last, f != s else { return datoTekst(dato) }
        return "\(datoTekst(f))–\(datoTekst(s))"
    }
    /// Arket som alt ligger i Fiken-innboksen (Tor laster det opp selv, f.eks. «Kontingentutbetaling April - Ark 1.pdf»).
    /// Kopier appen laget i et mislykket forsøk («… – Klubb X.pdf») telles ikke.
    private var innboksArk: Bilag? {
        guard let ark else { return nil }
        let n = ark.navn.lowercased()
        return store.data.innboks
            .filter { $0.tittel.lowercased().hasPrefix(n) && !$0.tittel.contains(" – Klubb") }
            .min { ($0.opprettet ?? "") < ($1.opprettet ?? "") }
    }
    private var gamleKopier: [Bilag] {
        guard let ark else { return [] }
        return store.data.innboks.filter { $0.tittel.hasPrefix("\(ark.navn) – Klubb") }
    }
    /// Er klubbens kontingent for denne utbetalingen registrert i Fiken? Samme konto og beløp, dato nær utbetalingen.
    private func registrertKjop(for r: Kontingentark.Rad) -> J? {
        guard let k = konto(for: r.nokkel) else { return nil }
        return registrert.first { j in
            j["konto"].s == k.kode && abs((j["belop"].d ?? 0) - r.utbetaling) <= 0.5
        }
    }

    /// Kontingentlinja for en klubb: samme klubb (i bankteksten eller Fikens tittel) og samme beløp som arket.
    /// Andre overføringer til klubbene samme dag (f.eks. til klubbens andre konto, eller stoppet ved taket)
    /// er ikke kontingent og føres for seg (Tor 5.12.2026).
    private func linje(for r: Kontingentark.Rad) -> Banklinje? {
        linjer.first { l in
            abs(abs(l.belop) - r.utbetaling) <= 0.5 &&
                (Kontingentark.nokkel(klubbFraBank(l)) == r.nokkel || Kontingentark.nokkel(l.tittel) == r.nokkel ||
                 Kontingentark.medlemmer(i: l) == r.medlemmer)
        }
    }
    /// Klubben står i bankteksten («OPPGAVE Til: Klubb SJ»); tittelen kan være feil gjenkjent av Fiken
    private func klubbFraBank(_ l: Banklinje) -> String {
        if let r = l.tekst.range(of: "Til:") { return String(l.tekst[r.upperBound...]).trimmingCharacters(in: .whitespaces) }
        return l.tittel
    }
    private func konto(for nokkel: String) -> Konto? {
        let m = store.data.monstre.filter { Kontingentark.nokkel($0.leverandor) == nokkel }.max { $0.antall < $1.antall }
        return store.konto(m?.konto)
    }
    private var bankUtenRad: [Banklinje] {
        guard let i = innhold else { return [] }
        return linjer.filter { l in !i.rader.contains { linje(for: $0)?.id == l.id } }
    }
    private var bankAvvik: [String] {
        guard let i = innhold else { return [] }
        var a: [String] = []
        for r in i.rader {
            guard let l = linje(for: r) else { continue }
            let tittelNokkel = Kontingentark.nokkel(l.tittel)
            if ["flytoget", "cargonet", "banenor", "onrail", "sj", "vy"].contains(tittelNokkel), tittelNokkel != r.nokkel {
                a.append("Fiken kaller linjen til \(r.klubb) «\(l.tittel)» – teksten i banken sier \(klubbFraBank(l))")
            }
        }
        return a
    }
    private var klareLinjer: [(Banklinje, Kontingentark.Rad, Konto)] {
        guard let i = innhold else { return [] }
        // Hver banklinje brukes bare én gang (to klubber med samme beløp/medlemstall), og ikke på nytt etter føring
        var brukt = registrerte
        return i.rader.compactMap { r in
            guard let l = linje(for: r), !brukt.contains(l.id), let k = konto(for: r.nokkel) else { return nil }
            brukt.insert(l.id)
            return (l, r, k)
        }
    }

    var body: some View {
        bodyLag1
    }

    // body er delt i biter så kompilatoren klarer den (15.12.2026) – rekkefølgen er den samme som før
    @ViewBuilder private var bodyKjerne: some View {
        List {
            bodyDel1
            bodyDel2
        }
    }

    @ViewBuilder private var bodyDel1: some View {
        if !disk.innlogget {
            Section {
                Button {
                    Task { do { try await disk.loggInn(); await last() } catch { feil = norskFeil(error) } }
                } label: {
                    Label("Logg inn med Google (kasserer-kontoen)", systemImage: "person.crop.circle.badge.checkmark")
                }
            } footer: {
                Text("Trengs for å lese kontingentarkene på disken «Kontingentutbetaling».\nBare lesetilgang.")
            }
        }

        Section {
            if laster { HStack { ProgressView(); Text("Leter etter arket").foregroundStyle(.secondary) } }
            if arkMangler && ark == nil {
                Label("Fant ikke arket for denne utbetalingen", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
            }
            if !alleArk.isEmpty {
                Picker("Ark", selection: $ark) {
                    if ark == nil { Text("Velg ark").tag(GoogleDisk.Ark?.none) }
                    ForEach(alleArk) { a in Text(a.navn).tag(GoogleDisk.Ark?.some(a)) }
                }
            }
            if let i = innhold, let g = i.grunnbelop {
                LabeledContent("Grunnbeløp", value: kr(g))
            }
        } header: {
            Text("Utbetalt \(periode) · \(medTall(linjer.count, "linje", "linjer")), samme bilag")
        } footer: {
            if arkMangler && ark == nil {
                Text("Ingen ark på disken «Kontingentutbetaling» er laget nær \(datoTekst(dato)).\n**Last det opp og dra ned** – eller velg et ark over.")
            }
        }

    }

    @ViewBuilder private var bodyDel2: some View {
        if let i = innhold {
            // Hva haken gjør (Tor 5.12.2026: «jeg forstår ikke hva som skjer når jeg trykker på den grønne knappen»)
            Section {
                if klareLinjer.isEmpty {
                    Label("Ingen åpne banklinjer med beløpene i arket – ingenting å føre her.", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.secondary)
                } else {
                    Label {
                        Text("\(Image(systemName: "checkmark")) øverst fører \(klareLinjer.count == 1 ? "ett kjøp" : "\(klareLinjer.count) kjøp") i Fiken – ett per klubb under «Føres nå». Du får spørsmål først.")
                    } icon: { Image(systemName: "info.circle.fill").foregroundStyle(Color.accentColor) }
                }
            }

            let fores = i.rader.filter { linje(for: $0) != nil }
            let utenLinje = i.rader.filter { linje(for: $0) == nil }
            let fort = utenLinje.filter { registrertKjop(for: $0) != nil }
            let mangler = utenLinje.filter { registrertKjop(for: $0) == nil }
            if !fores.isEmpty {
                Section {
                    ForEach(fores) { r in
                        let l = linje(for: r)!
                        // Samme mønster som Banklinje-siden (0.15): beløp i retningsfarge, konto med kontoklasse, faste felt grå
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(r.klubb).font(.headline)
                                Spacer()
                                Text(kr(l.kroner)).monospacedDigit().font(.headline)   // aldri rødt (13.12.2026)
                            }
                            if let k = konto(for: r.nokkel) {
                                HStack(spacing: 6) {
                                    KontoMerke(kode: k.kode)
                                    Text(k.navn ?? "").font(.subheadline)
                                }
                            } else {
                                // Oransje: Tor skal gjøre noe med den – rødt er bare for det han selv har avvist (gjennomgang 21.12.2026)
                                Label("Ukjent konto – kan ikke føres", systemImage: "exclamationmark.triangle.fill")
                                    .font(.subheadline).foregroundStyle(.orange)
                            }
                            Group {
                                FastFelt(etikett: "Banklinje", verdi: datoTekst(l.dato))
                                Text(l.tekst).foregroundStyle(.secondary)
                                FastFelt(etikett: "Bilag", verdi: innboksArk?.tittel ?? (ark.map { "\($0.navn) (PDF fra Disk)" } ?? "–"))
                                FastFelt(etikett: "Betalt fra", verdi: bank?.navn ?? "")
                                Text("\(r.medlemmer) medlemmer × faktor \(belopTekst(r.faktor)) × grunnbeløp")
                                    .foregroundStyle(.secondary)
                            }
                            .font(.footnote)
                        }
                        .padding(.vertical, 2)
                    }
                } header: {
                    ForingsHode(inntekt: false)
                } footer: {
                    Text("Ett kontantkjøp per klubb, med arket som bilag.\nBanklinja kvitteres ut.")
                }

                // Posteringen før ✓: én debetlinje per klubb, banken i kredit
                if let bank {
                    let poster = fores.compactMap { r -> PosteringVisning.Linje? in
                        guard let k = konto(for: r.nokkel), let l = linje(for: r) else { return nil }
                        return .init(kode: k.kode, navn: r.klubb, debet: abs(l.belop), kredit: nil)
                    }
                    let sum = poster.reduce(0) { $0 + ($1.debet ?? 0) }
                    Section("Slik føres det i Fiken") {
                        PosteringVisning(linjer: poster + [.init(kode: bank.kontokode, navn: bank.navn, debet: nil, kredit: sum)])
                    }
                }
            }
            if !fort.isEmpty {
                // Bare klubber som faktisk har et registrert kontingentkjøp i Fiken (Tor 5.12.2026: «Ført fra før» var gjetning)
                Section("Ført fra før") {
                    ForEach(fort) { r in
                        let k = registrertKjop(for: r)
                        HStack(alignment: .firstTextBaseline) {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(r.klubb)
                                Text("Registrert i Fiken \(datoTekst(k?["dato"].s ?? "")) på \(k?["konto"].s ?? "")" +
                                     ((k?["filnavn"].s).map { " · \($0)" } ?? " · uten bilag"))
                                    .font(.footnote).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(kr(r.utbetaling)).monospacedDigit().foregroundStyle(.secondary)
                        }
                    }
                }
            }
            if !mangler.isEmpty {
                Section {
                    ForEach(mangler) { r in
                        HStack(alignment: .firstTextBaseline) {
                            Image(systemName: "questionmark.circle.fill").foregroundStyle(.orange)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(r.klubb)
                                Text(r.merknad.isEmpty ? "Ingen banklinje med dette beløpet, og ikke registrert i Fiken" : r.merknad)
                                    .font(.footnote).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(kr(r.utbetaling)).monospacedDigit()
                        }
                    }
                } header: {
                    Text("Ikke funnet")
                } footer: {
                    Text("Ingen åpen banklinje på \(periode) med beløpet i arket, og ikke ført i Fiken.\nKanskje betalt en annen dag, fra en annen konto, eller ikke betalt.")
                }
            }

            let alle = i.avvik + bankAvvik
            Section {
                if alle.isEmpty {
                    Label("Arket og banken stemmer", systemImage: "checkmark.seal.fill").foregroundStyle(.green)
                }
                ForEach(alle, id: \.self) { Label($0, systemImage: "exclamationmark.triangle").foregroundStyle(.orange) }
            } header: {
                Text("Kontroll")
            } footer: {
                if klareLinjer.isEmpty {
                    Text("Sjekker formelen, fordelingsnøkkelen og summene i arket.\nIngen åpne banklinjer har beløpene i arket.")
                } else {
                    Text("Sjekker formelen (grunnbeløp × medlemmer × faktor), fordelingsnøkkelen og summene.\n**\(klareLinjer.count) klubber** har åpen banklinje med samme beløp som arket.")
                }
            }
        }

        if !bankUtenRad.isEmpty {
            Section {
                ForEach(bankUtenRad) { l in NavigationLink(value: l) { LinjeRad(l: l, status: m.status(l)) } }
            } header: {
                Text("Andre overføringer til klubbene samme dag")
            } footer: {
                Text("Ikke kontingent – beløpet er et annet enn i arket. Føres for seg.")
            }
        }

        if !framdrift.isEmpty { Section { HStack { ProgressView(); Text(framdrift) } } }
        // Feilen står som banner øverst (feilBanner under), ikke som rød tekst nederst (gjennomgang 21.12.2026)
    }

    private var bodyLag1: some View {
        bodyKjerne
        .navigationTitle("Kontingent")
        .tittelInline()
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button { bekreft = true } label: {
                    if jobber { ProgressView() } else { Label("Registrer", systemImage: "checkmark") }
                }
                .disabled(jobber || klareLinjer.isEmpty)
            }
        }
        .confirmationDialog("Registrere \(medTall(klareLinjer.count, "kontingentutbetaling", "kontingentutbetalinger"))?", isPresented: $bekreft, titleVisibility: .visible) {
            Button("Registrer \(medTall(klareLinjer.count, "utbetaling", "utbetalinger")) i Fiken") { Task { await registrer() } }
            Button("Avbryt", role: .cancel) {}
        } message: {
            Text("\(klareLinjer.map { "\($0.1.klubb) \(kr($0.1.utbetaling)) → \($0.2.kode)" }.joined(separator: "\n"))\n\nKontantkjøp med «\(innboksArk?.tittel ?? ark?.navn ?? "")» som bilag på hver klubb. Banklinjene kvitteres ut.\(innboksArk != nil ? " Arket flyttes fra innboksen til kjøpene." : "")\(gamleKopier.isEmpty ? "" : " \(gamleKopier.count) kopi(er) fra forrige forsøk fjernes fra innboksen.")\((innhold?.avvik.count ?? 0) + bankAvvik.count > 0 ? "\nNB: Kontrollen fant avvik." : "")")
        }
        .disabled(jobber)
        // Prøv igjen henter arket og Fiken på nytt – fører ikke en gang til (kan ha gått gjennom etter tidsavbrudd)
        .feilBanner($feil, sted: "kontingent") { alleArk = []; Task { await last() } }
        .oppdaterbar { alleArk = []; await last() }
        .task { await last() }
        .onChange(of: ark) { _, ny in if let ny { Task { await lesArk(ny) } } }
    }


    private func last() async {
        guard disk.innlogget, alleArk.isEmpty else { return }
        laster = true
        defer { laster = false }
        do {
            alleArk = try await disk.kontingentark()
            // Arket lages som regel samme dag som utbetalingen, eller noen dager før
            let d = dag(dato) ?? Date()
            let naermest = alleArk.min { abs($0.laget.timeIntervalSince(d)) < abs($1.laget.timeIntervalSince(d)) }
            // Mer enn tre uker unna: trolig feil ark – la Tor velge, og si at arket kanskje ikke er lastet opp
            if let n = naermest, abs(n.laget.timeIntervalSince(d)) <= 21 * 86_400 {
                ark = n; arkMangler = false
            } else {
                ark = nil; innhold = nil; arkMangler = true
            }
        } catch { feil = norskFeil(error) }
    }

    private func lesArk(_ a: GoogleDisk.Ark) async {
        laster = true
        defer { laster = false }
        do {
            let lest = Kontingentark(csv: try await disk.csv(a.id))
            // Byttet Tor ark mens dette ble lastet, skal ikke innholdet herfra havne under det nye arkets navn
            guard ark?.id == a.id else { return }
            innhold = lest
            // Hva som faktisk er registrert på kontingentkontoene rundt utbetalingen
            if let d = dag(linjer.map(\.dato).min() ?? dato) {
                let fra = isoTekst(d.addingTimeInterval(-10 * 86_400))
                let til = isoTekst(d.addingTimeInterval(20 * 86_400))
                let data = try await API.rpc("regnskap_kontingent_fort", ["p_fra": fra, "p_til": til])
                guard ark?.id == a.id else { return }
                registrert = J(try JSONSerialization.jsonObject(with: data)).a
            }
            // Linjer med annet beløp enn arket er ikke kontingent: ut av kontingentgruppen, inn blant vanlige linjer.
            // Er det da ingenting å registrere i en økt, går vi rett videre uten å vise siden.
            // … men bare når arket faktisk treffer minst én linje. Med feil månedsark ble alle linjene ellers tatt ut
            // av Kontingent for godt (lista lagres på enheten og tømmes aldri).
            let andre = bankUtenRad.map(\.id)
            let arketTreffer = innhold?.rader.contains { linje(for: $0) != nil || registrertKjop(for: $0) != nil } ?? false
            if arketTreffer, !andre.isEmpty { m.ikkeKontingent.formUnion(andre) }
            if klareLinjer.isEmpty, let naarFerdig { naarFerdig(0) }
            else if klareLinjer.isEmpty, linjer.allSatisfy({ m.ikkeKontingent.contains($0.id) }) { lukk() }
        } catch { feil = norskFeil(error) }
    }

    /// Fører hver klubb som kontantkjøp (Fikens nettside-kall, som Superføring), og legger så månedsarket ved
    /// kjøpet med Fikens API. Arket tas fra Fiken-innboksen hvis det ligger der, ellers som PDF fra Google Disk.
    /// Tidligere ble arket lastet opp på nytt og lett etter med Fikens bilagssøk – det fant det ikke (Tor 5.12.2026).
    private func registrer() async {
        guard let ark, let bank else { return }
        jobber = true
        defer { jobber = false; framdrift = "" }
        feil = nil
        let innboks = innboksArk
        var pdf: Data?
        var ferdig = 0, utenBilag: [String] = []
        do {
            if innboks == nil {
                framdrift = "Henter arket som PDF"
                pdf = try await disk.pdf(ark.id)
            }
            for (l, r, k) in klareLinjer {
                framdrift = "\(r.klubb): registrerer"
                let uuid = UUID().uuidString.lowercased()
                let belop = abs(l.belop)
                try await web.post("handelsutkast/\(uuid)", [
                    "uuid": uuid, "type": "KJOP",
                    "linjer": [["brutto": belop, "netto": belop, "mvaKode": "KJØP_INGEN_MVABEHANDLING", "kontokode": k.kode,
                                "tekst": "Kontingent \(r.klubb) – \(ark.navn.replacingOccurrences(of: "Kontingentutbetaling ", with: ""))",
                                "dimensjoner": [String: Any]()]],
                    "bilag": [Any](), "betalt": true,
                    "delbetaling": [["kontoutskriftAnalysertLinje": l.id, "kontokode": bank.kontokode, "dato": l.dato,
                                     "tekst": "Betaling", "handelValutaBelop": belop,
                                     "kalMiniOppsummeringInfo": ["id": l.id, "belop": l.belop, "dato": l.dato, "tekst": l.tekst,
                                                                 "linjetype": l.linjetype, "valutaBelop": l.belop],
                                     "dekkerHeleBelopet": false, "gebyrDekkerRest": false]],
                    "kontant": true, "dato": l.dato, "brukForholdsmessigMvaFradrag": false,
                ])
                let b = String(format: "%.2f", belop)
                let svar: J
                do {
                    svar = try await web.post("handelsutkast/\(uuid)?cmd=opprettPosteringer&totalbelopKontrollsumBrutto=\(b)&totalbelopKontrollsumNetto=\(b)")
                } catch {
                    // Tidsavbrudd: Fiken kan ha ført linja likevel – sjekk før vi sier at det feilet (feiljakt 6.12.2026).
                    // Ble den ikke ført, slettes utkastet, så et nytt forsøk ikke etterlater dobbelt utkast (som i BanklinjeView).
                    // Er det uvisst, blir utkastet liggende: det kan være blitt til et kjøp i Fiken.
                    switch await m.utfallEtter(error, linje: l.id) {
                    case .fort:
                        svar = J(nil)   // ført, men uten kjøpet i svaret: arket legges ikke ved (meldes under)
                    case .ikkeFort:
                        var tekst = "\(r.klubb): \(norskFeil(error))"
                        do {
                            _ = try await web.delete("handelsutkast/\(uuid)?flyttBilagTilInnboks=true")
                        } catch let slett {
                            // Ikke stille (gjennomgang 21.12.2026): et utkast som blir liggende, må Tor vite om
                            tekst += " Fiken slettet heller ikke utkastet (\(norskFeil(slett))) – slett det under Utkast i Fiken."
                        }
                        throw FikenWeb.Feil(errorDescription: tekst)
                    case .uvisst:
                        throw FikenWeb.Feil(errorDescription: "\(r.klubb): \(SuperforingModell.uvisstTekst)", uvisst: true)
                    }
                }
                m.gi(l, pts: Okttype.klare.poeng)
                m.fjern(l.id)
                registrerte.insert(l.id)
                ferdig += 1
                // Bilaget: samme ark på hver klubb
                framdrift = "\(r.klubb): legger ved arket"
                do {
                    guard let kjop = svar["handelId"].i else { throw FikenWeb.Feil(errorDescription: "Fiken ga ikke kjøpet tilbake") }
                    if let innboks {
                        try await API.funksjon("vedlegg_kjop", ["kjop_id": kjop, "document_id": innboks.document_id])
                    } else if let pdf {
                        try await API.funksjon("vedlegg_kjop", ["kjop_id": kjop, "navn": "\(ark.navn).pdf",
                                                                "base64": pdf.base64EncodedString(), "type": "application/pdf"])
                    }
                } catch {
                    utenBilag.append(r.klubb)
                }
            }
            // Arket er brukt: ut av innboksen, som når Fiken bruker et bilag. Kopier fra forrige forsøk også.
            if utenBilag.isEmpty {
                for d in ([innboks].compactMap { $0 } + gamleKopier) {
                    do {
                        try await API.funksjon("slett_innboks", ["document_id": d.document_id])
                    } catch {
                        // Ikke stille (gjennomgang 21.12.2026): siden lukkes etterpå, så det går til appens felles banner
                        store.feil = "Fiken-innboksen: arket ble ikke fjernet etter kontingentføringen (\(norskFeil(error))). Flytt det til papirkurven i Fiken."
                    }
                }
            }
            // Mangler arket på noen, står det som feil på siden (under) – ikke i boblen
            if utenBilag.isEmpty { store.melding = "\(ferdig) kontingentutbetalinger registrert med arket som bilag." }
            Task { await store.last() }
            if !utenBilag.isEmpty {
                feil = "Kjøpene er registrert, men arket ble ikke lagt ved for \(utenBilag.joined(separator: ", ")). Legg det ved i Fiken."
            } else if let naarFerdig { naarFerdig(ferdig) } else { lukk() }
        } catch {
            feil = ferdig > 0 ? "\(ferdig) klubber ble registrert før feilen: \(norskFeil(error))" : norskFeil(error)
            // Manglet arket på noen av dem som ble ført, må det også ses – de står ikke i lista lenger (feiljakt 2026-12-22-ko-regnskap-20)
            if !utenBilag.isEmpty { feil = (feil ?? "") + " Arket ble heller ikke lagt ved for \(utenBilag.joined(separator: ", ")). Legg det ved i Fiken." }
            Task { await store.last() }
        }
    }
}
