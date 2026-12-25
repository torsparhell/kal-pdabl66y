import SwiftUI
import QuickLookThumbnailing

// Designskissen «Regnskap – designskisse» (Tor 5.12.2026: «Ser ut som bra design kjør på»):
// måneden er enheten, bilaget er beviset, én beslutning per skjerm, appen leter og Tor velger,
// og en rolig milepæl når en måned er ført – ikke poeng.

// MARK: Kjøpet en klar linje føres mot (fra fiken.kjop, med bilaget)

struct KjopInfo: Decodable, Equatable {
    var purchaseId: Int?
    var dato: String?
    var leverandor: String?
    var beskrivelse: String?
    var konto: String?
    var kontonavn: String?
    var ganger: Int?
    var filnavn: String?
    var url: String?
}

extension SuperforingModell {
    /// Henter kjøpet (og bilaget) som en banklinje føres mot. Huskes per linje.
    func hentKjop(_ l: Banklinje) async {
        guard kjop[l.id] == nil else { return }
        var body: [String: Any] = ["p_dato": l.dato, "p_belop": abs(l.kroner)]
        if let n = kobling(l)?.navn ?? l.mottaker { body["p_navn"] = n }
        guard let data = try? await API.rpc("regnskap_kjop_for_linje", body) else { return }
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        kjop[l.id] = (try? d.decode(KjopInfo.self, from: data)) ?? KjopInfo()
    }
}

/// Året på forsiden: hvor à jour regnskapet er, og hvor linjene som er igjen ligger
struct AaretTopp: View {
    @EnvironmentObject var m: SuperforingModell

    var body: some View {
        let aktive = m.samlet.filter { !$0.ignorert }
        let iDag = String(idagTekst().prefix(7))
        let aar = String((m.eldsteMaaned ?? iDag).prefix(4))
        let navn = ["jan", "feb", "mar", "apr", "mai", "jun", "jul", "aug", "sep", "okt", "nov", "des"]
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(aar).font(.title2.bold())
                Spacer()
                Text(aktive.count == 1 ? "1 linje igjen" : "\(aktive.count) linjer igjen")
                    .font(.subheadline).foregroundStyle(.secondary).monospacedDigit()
                    .contentTransition(.numericText(value: Double(aktive.count)))
            }
            HStack(spacing: 3) {
                ForEach(1...12, id: \.self) { mnd in
                    let ym = "\(aar)-" + String(format: "%02d", mnd)
                    let igjen = m.igjenI(ym)
                    ZStack {
                        RoundedRectangle(cornerRadius: 4)
                            .fill(ym > iDag ? Color(.tertiarySystemFill) : igjen == 0 ? Color.green : Color(.systemGray3))
                        if igjen > 0 {
                            Text("\(igjen)").font(.caption2.weight(.semibold)).monospacedDigit()
                                .minimumScaleFactor(0.5).lineLimit(1).padding(.horizontal, 1)  // kutt-ok: tall i månedsrute, krymper i stedet
                        }
                    }
                    .frame(height: 24)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(m.eldsteMaaned.flatMap { forrigeMaaned($0) }.map { "À jour til og med \(maanedTekst($0))" } ?? "")
            HStack { Text("jan"); Spacer(); Text("jun"); Spacer(); Text("des") }
                .font(.caption2).foregroundStyle(.secondary)
            if let e = m.eldsteMaaned, let f = forrigeMaaned(e), f.hasPrefix(aar) {
                Text("À jour til og med \(maanedTekst(f))").font(.footnote).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
        .animation(.spring, value: aktive.count)
    }
}

// MARK: Bilaget som miniatyr (gratis, på telefonen)

/// Henter et bilag fra Fiken med innloggingen i appen og viser en miniatyr. Trykk åpner hele bilaget.
struct BilagMiniatyr: View {
    let sti: String
    let navn: String
    var hoyde: CGFloat = 220

    var body: some View {
        NavigationLink {
            FikenBilagVisning(sti: sti, navn: navn)
        } label: {
            BilagBilde(sti: sti, navn: navn, hoyde: hoyde)
                .frame(maxWidth: .infinity)
        }
        .accessibilityLabel("Bilaget \(navn)")
    }
}

/// Selve miniatyren, laget på telefonen (Hurtigvisning), uten Claude-kreditt
struct BilagBilde: View {
    let sti: String
    let navn: String
    var hoyde: CGFloat = 220
    @EnvironmentObject var web: FikenWeb
    @Environment(\.displayScale) var skala
    @State private var bilde: PlattformBilde?
    @State private var feil = false

    var body: some View {
        ZStack {
            if let bilde {
                Image(plattform: bilde).resizable().scaledToFit()
            } else if feil {
                Image(systemName: "doc").font(.title).foregroundStyle(.secondary)
            } else {
                ProgressView()
            }
        }
        .frame(minHeight: hoyde * 0.5, maxHeight: hoyde)
        .task(id: sti) { await lag() }
    }

    private func lag() async {
        guard !sti.isEmpty else { feil = true; return }
        do {
            let data = try await web.fil(sti)
            let mappe = FileManager.default.temporaryDirectory.appendingPathComponent("miniatyr", isDirectory: true)
            try? FileManager.default.createDirectory(at: mappe, withIntermediateDirectories: true)
            let fil = mappe.appendingPathComponent("\(abs(sti.hashValue))-" + (await hurtignavn(navn, data: data)))
            try data.write(to: fil)
            let req = QLThumbnailGenerator.Request(fileAt: fil, size: CGSize(width: 600, height: hoyde * 2),
                                                   scale: skala, representationTypes: .thumbnail)
            let rep = try await QLThumbnailGenerator.shared.generateBestRepresentation(for: req)
            #if os(iOS)
            bilde = rep.uiImage
            #else
            bilde = rep.nsImage
            #endif
        } catch {
            feil = true
        }
    }
}

/// Et bilag som kanskje passer, som kort (Mangler bilag): miniatyr, navn, beløp og dato, og hvorfor
struct BilagKort: View {
    let d: J
    let hvorfor: String?
    let valgt: Bool
    /// Hvor bilaget kom fra (e-posten), 0.20
    var kilde: String? = nil
    var body: some View {
        // Samme innhold som den felles bilagsraden (Tor 13.12.2026): navn, datobrikke og beløpet tydelig
        let b = BilagVis.fra(d)
        VStack(alignment: .leading, spacing: 3) {
            BilagBilde(sti: d["fil"]["url"].s ?? "", navn: d["fil"]["name"].s ?? "Bilag", hoyde: 90)
                .frame(maxWidth: .infinity)
                .background(Color(.secondarySystemFill), in: RoundedRectangle(cornerRadius: 6))
            Text(b.tittel)
                .font(.footnote.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
            HStack(alignment: .center, spacing: 6) {
                if let dato = b.radDato {
                    Text(dato.formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: "nb_NO"))) + " " + b.datoType)
                        .font(.caption).foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Text(b.belop.map { kr($0) } ?? "Beløp?")
                .font(.subheadline.weight(.semibold)).monospacedDigit().fixedSize()
            if let kilde { Label(kilde, systemImage: "envelope").font(.caption2).foregroundStyle(.secondary) }
            if let hvorfor { Text(hvorfor).font(.caption).foregroundStyle(valgt ? Color.accentColor : .secondary) }
        }
        .padding(8)
        .frame(width: 128)
        .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 12))
        .overlay {
            RoundedRectangle(cornerRadius: 12).strokeBorder(valgt ? Color.accentColor : .clear, lineWidth: 2)
        }
    }
}

// MARK: Milepælen: en måned er ført

struct MaanedFortInnhold: View {
    let ym: String
    let linjer: Int
    var fortsett: ((OktStart) -> Void)?
    @EnvironmentObject var m: SuperforingModell
    @Environment(\.accessibilityReduceMotion) var redusert
    @State private var vis = false

    var body: some View {
        Section {
            VStack(spacing: 10) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(.largeTitle)).imageScale(.large)
                    .foregroundStyle(.green)
                    .symbolEffect(.bounce, value: vis)
                Text("\(maanedTekst(ym).capitalized) er ført").font(.title2.bold())
                Text(linjer == 1 ? "1 linje i denne økta" : "\(linjer) linjer i denne økta")
                    .foregroundStyle(.secondary).monospacedDigit()
                Text("Regnskapet er à jour til og med \(maanedTekst(ym))").foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
        }
        .listRowBackground(Color.clear)
        .sensoryFeedback(.success, trigger: vis)
        .onAppear { vis = true }

        Section {
            BankavstemmingRad(ym: ym)
        } header: {
            Text("Kontroll mot banksaldo")
        } footer: {
            Text("Skriv inn saldoen fra nettbanken \(datoTekst(sisteDag(ym))). Stemmer den, er måneden riktig ført.")
        }

        if let neste = m.eldsteMaaned {
            Section("Neste") {
                let start = m.forsteHandling
                Button {
                    if let start { fortsett?(start) }
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(maanedTekst(neste).capitalized)
                            Text("\(medTall(m.igjenI(neste), "linje", "linjer")) · \(medTall(m.klareI(neste), "er klar", "er klare"))")
                                .font(.footnote).foregroundStyle(.secondary).monospacedDigit()
                        }
                        Spacer()
                        if start != nil && fortsett != nil { Text("Start neste måned").foregroundStyle(.tint) }
                    }
                }
                .foregroundStyle(.primary)
                .disabled(start == nil || fortsett == nil)
            }
        } else {
            Section { Label("Hele regnskapet er à jour", systemImage: "star.fill").foregroundStyle(.yellow) }
        }
    }
}

extension SuperforingModell {
    /// Overføringer til klubbene (kontingent) samles per utbetaling og føres mot månedsarket.
    /// Også overføringer til et kontonummer («Til: 1234.56.78901») kan være kontingent: BaneNor og OnRail får
    /// kontingenten til kontonummeret sitt (mars og april 2026). Om en linje er kontingent avgjør arket (samme beløp);
    /// linjer med annet beløp tas ut når arket er lest (ikkeKontingent) og føres som vanlige linjer (Tor 5.12.2026).
    /// Fra mai 2026 har BaneNor- og OnRail-linjene bare teksten «Kontingent mai medlemmer 46» (Fiken: «Ukjent»).
    func erKontingent(_ l: Banklinje) -> Bool {
        let t = l.tekst.lowercased()
        return l.belop < 0 && !status(l).erKlar && !ikkeKontingent.contains(l.id) &&
            (t.contains("til: klubb") || l.tittel.lowercased().contains("klubb") || Kontingentark.medlemmer(i: l) != nil)
    }

    func klareI(_ ym: String) -> Int { samlet.filter { !$0.ignorert && $0.dato.hasPrefix(ym) && status($0).erKlar }.count }

    /// Linjene i en måned for én økttype, eldst først
    func oktI(_ ym: String, _ t: Okttype, utenom: (Banklinje) -> Bool = { _ in false }) -> OktStart {
        OktStart(type: t, ider: samlet.filter { !$0.ignorert && $0.dato.hasPrefix(ym) && !utenom($0) && okttype($0) == t }
            .sorted { $0.dato < $1.dato }.map(\.id))
    }

    /// Kontingentutbetalinger i hele året. Klubbene får ikke alltid pengene samme dag (april 2026: BaneNor og
    /// OnRail 15.4, de andre 16.4), så linjer innen en uke fra den første regnes som samme utbetaling (samme ark).
    var kontingentGrupper: [KontingentValg] {
        let alle = samlet.filter { !$0.ignorert && erKontingent($0) }.sorted { $0.dato < $1.dato }
        var grupper: [KontingentValg] = []
        for l in alle {
            if let siste = grupper.last, let a = dag(siste.dato), let b = dag(l.dato), b.timeIntervalSince(a) <= 7 * 86_400 {
                grupper[grupper.count - 1] = KontingentValg(dato: siste.dato, linjer: siste.linjer + [l])
            } else {
                grupper.append(KontingentValg(dato: l.dato, linjer: [l]))
            }
        }
        return grupper
    }

    /// Linjene i kontingentutbetalingen som starter på datoen
    /// Gruppen kan flytte seg når linjer med annet beløp enn arket tas ut: 10.4.2026 lå tak-overføringene til
    /// BaneNor/OnRail først, og etter at arket var lest startet gruppa 15.4 – da fant økta 0 linjer (Tor 5.12.2026).
    /// Finnes ikke datoen lenger, brukes gruppa som starter innen en uke etter.
    func kontingentLinjer(_ dato: String) -> [Banklinje] {
        let g = kontingentGrupper
        if let e = g.first(where: { $0.dato == dato }) { return e.linjer }
        guard let d = dag(dato) else { return [] }
        return g.first {
            guard let a = dag($0.dato) else { return false }
            let t = a.timeIntervalSince(d)
            return t >= 0 && t <= 7 * 86_400
        }?.linjer ?? []
    }

    /// Én handling for hele året (Tor 5.12.2026: «arbeid med året»), eldste linjer først.
    /// «Før med bilag» tar med kontingentutbetalingene først.
    func oktAlle(_ t: Okttype) -> OktStart {
        let ider = samlet.filter { !$0.ignorert && !erKontingent($0) && okttype($0) == t }
            .sorted { $0.dato < $1.dato }.map(\.id)
        return OktStart(type: t, ider: ider, kontingent: t == .bilag ? kontingentGrupper.map(\.dato) : [])
    }

    /// Antall banklinjer en handling gjelder (kontingent teller hver klubb)
    func antall(_ o: OktStart) -> Int {
        o.ider.count + o.kontingent.reduce(0) { n, d in n + kontingentLinjer(d).count }
    }

    /// Den letteste handlingen med noe å gjøre, for hele året
    var forsteHandling: OktStart? { Okttype.allCases.map { oktAlle($0) }.first { !$0.tom } }
}
