import SwiftUI

// Magasin – Regnskaps alternative design på Mac (Tor 13.12.2026: «La oss kalle dette for vår magasin-design … lene mer i
// den retningen for desktop. Vi kan ha det som et alternativt design i starten … så tester vi det en ukes tid»).
// Skissen: mørk petrol topp med året og månedsstripa, segmentknapper i stedet for sidemeny, Arbeidsbordet (strømmen av
// banklinjer til venstre, linja i midten, bilaget som papir til høyre) og kursene som tavle.
// Skjermene bak (BanklinjeView, KursView, InnboksView, OversiktView, SalgView) er de samme som ellers – bare oppsettet er nytt.

/// Hvilket design Mac-vinduet bruker. Bryteren står i verktøylinja i begge designene.
enum MacDesign: String {
    case klassisk, magasin
}

/// Knappen i verktøylinja som bytter design
struct DesignBryter: View {
    @AppStorage("regnskap-mac-design") private var design = MacDesign.klassisk.rawValue

    var body: some View {
        Button {
            withAnimation(.snappy) { design = design == MacDesign.magasin.rawValue ? MacDesign.klassisk.rawValue : MacDesign.magasin.rawValue }
        } label: {
            if design == MacDesign.magasin.rawValue {
                Label("Klassisk", systemImage: "sidebar.left")
            } else {
                Label("Magasin", systemImage: "newspaper")
            }
        }
        .help(design == MacDesign.magasin.rawValue ? "Bytt til klassisk design med sidemeny" : "Bytt til Magasin-designet")
    }
}

// MARK: - Farger

enum Magasin {
    /// Mørk petrol (toppen), lys tekst på den, og appens blågrønne
    static let topp = Color(red: 0.016, green: 0.204, blue: 0.173)
    static let lys = Color(red: 0.882, green: 0.961, blue: 0.933)
    static let dempet = Color(red: 0.624, green: 0.882, blue: 0.796)
    static let gronn = Color(red: 0.114, green: 0.620, blue: 0.459)
}

// MARK: - Hovedvinduet

struct MagasinHoved: View {
    let merker: [Store.Fane: Int]
    @EnvironmentObject var store: Store

    var body: some View {
        VStack(spacing: 0) {
            MagasinTopp(merker: merker)
            Group {
                switch store.fane {
                case .superforing, .fiken: Arbeidsbord()
                case .innboks: InnboksView()
                case .salg: MagasinSalg()
                case .oversikt: OversiktView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .toolbar { ToolbarItem(placement: .primaryAction) { DesignBryter() } }
        .labelStyle(.titleAndIcon)
        .formStyle(.grouped)
    }
}

/// Den mørke toppen: delene som segmentknapper, året stort, linjer igjen og månedsstripa
struct MagasinTopp: View {
    let merker: [Store.Fane: Int]
    @EnvironmentObject var store: Store
    @EnvironmentObject var web: FikenWeb
    @EnvironmentObject var disk: GoogleDisk
    @EnvironmentObject var m: SuperforingModell
    @State private var visFiken = false

    private struct Del: Identifiable {
        let fane: Store.Fane
        let navn: String
        let merke: Store.Fane
        var id: Store.Fane { fane }
    }
    private static let deler: [Del] = [
        Del(fane: .superforing, navn: "Arbeidsbord", merke: .fiken),
        Del(fane: .innboks, navn: "Innboks", merke: .innboks),
        Del(fane: .salg, navn: "Salg", merke: .salg),
        Del(fane: .oversikt, navn: "Oppfølging", merke: .oversikt),
    ]
    private func erValgt(_ d: Del) -> Bool {
        d.fane == store.fane || (d.fane == .superforing && store.fane == .fiken)
    }

    var body: some View {
        let aktive = m.samlet.filter { !$0.ignorert }
        let iDag = String(idagTekst().prefix(7))
        let aar = String((m.eldsteMaaned ?? iDag).prefix(4))
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                HStack(spacing: 2) {
                    ForEach(Self.deler) { d in
                        Button { withAnimation(.snappy) { store.fane = d.fane } } label: {
                            HStack(spacing: 5) {
                                Text(d.navn)
                                if let n = merker[d.merke], n > 0 { Text("\(n)").monospacedDigit().opacity(0.75) }
                            }
                            .padding(.horizontal, 12).padding(.vertical, 5)
                            .foregroundStyle(erValgt(d) ? Color.white : Magasin.dempet)
                            .background(erValgt(d) ? Magasin.gronn : Color.clear, in: RoundedRectangle(cornerRadius: 7))
                            .contentShape(RoundedRectangle(cornerRadius: 7))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(2)
                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 9))
                Spacer()
                // Innloggingene skal synes (Tor 2.12.2026). Mangler en, blir den en knapp.
                if web.innlogget == false {
                    Button("Logg inn i Fiken", systemImage: "person.crop.circle.badge.exclamationmark") { visFiken = true }
                        .buttonStyle(.borderedProminent)
                } else {
                    Label(disk.innlogget ? "Fiken · Google" : "Fiken", systemImage: "checkmark.circle")
                        .foregroundStyle(Magasin.dempet)
                }
                if !disk.innlogget {
                    Button("Logg inn med Google") { Task { try? await disk.loggInn() } }
                }
            }
            HStack(alignment: .firstTextBaseline, spacing: 14) {
                Text(aar).font(.system(size: 30, weight: .semibold)).foregroundStyle(.white)
                Text(aktive.count == 1 ? "1 linje igjen" : "\(aktive.count) linjer igjen")
                    .font(.title3).monospacedDigit()
                if let e = m.eldsteMaaned, let f = forrigeMaaned(e), f.hasPrefix(aar) {
                    Text("· à jour til og med \(maanedTekst(f))").font(.title3).foregroundStyle(Magasin.dempet)
                }
                Spacer()
            }
            HStack(spacing: 3) {
                ForEach(1...12, id: \.self) { mnd in
                    let ym = "\(aar)-" + String(format: "%02d", mnd)
                    let igjen = m.igjenI(ym)
                    let navn = ["jan", "feb", "mar", "apr", "mai", "jun", "jul", "aug", "sep", "okt", "nov", "des"][mnd - 1]
                    ZStack(alignment: .bottom) {
                        RoundedRectangle(cornerRadius: 4)
                            .fill(ym > iDag ? Color.white.opacity(0.05) : igjen == 0 ? Magasin.gronn : Color.white.opacity(0.16))
                        Text(igjen > 0 ? "\(navn) \(igjen)" : navn)
                            .font(.caption.weight(.medium)).monospacedDigit()
                            .foregroundStyle(igjen == 0 && ym <= iDag ? Magasin.lys : Magasin.dempet)
                            .padding(.bottom, 3)
                    }
                    .frame(height: 26)
                }
            }
        }
        .foregroundStyle(Magasin.lys)
        .padding(.horizontal, 18).padding(.top, 12).padding(.bottom, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Magasin.topp)
        .sheet(isPresented: $visFiken) { FikenInnlogging {}.arkStorrelse() }
    }
}

// MARK: - Arbeidsbordet

/// Strømmen av banklinjer til venstre (filtrert med brikker), linja med bilaget til høyre. Ingen forside med fliser:
/// flisene er blitt filterbrikker over strømmen.
struct Arbeidsbord: View {
    @EnvironmentObject var m: SuperforingModell
    @EnvironmentObject var web: FikenWeb
    @EnvironmentObject var store: Store
    @State private var filter: Filter = .alle
    @State private var valgt: Int?
    @State private var visFiken = false

    enum Filter: String, CaseIterable, Identifiable {
        case alle = "Alle", klare = "Klare", bilag = "Bilag funnet", mangler = "Mangler"
        var id: String { rawValue }
    }

    private func passer(_ l: Banklinje) -> Bool {
        switch filter {
        case .alle: return true
        case .klare: return m.status(l).erKlar
        case .bilag: return m.status(l).harBilag
        case .mangler:
            if case .trenger = m.status(l) { return true }
            return false
        }
    }
    private var alle: [Banklinje] {
        m.samlet.filter { !$0.ignorert }.sorted { ($0.dato, $0.id) < ($1.dato, $1.id) }
    }
    private var linjer: [Banklinje] { alle.filter(passer) }
    private func antall(_ f: Filter) -> Int {
        switch f {
        case .alle: return alle.count
        case .klare: return alle.filter { m.status($0).erKlar }.count
        case .bilag: return alle.filter { m.status($0).harBilag }.count
        case .mangler: return alle.filter { if case .trenger = m.status($0) { return true }; return false }.count
        }
    }
    /// Linjene gruppert per måned, eldste først
    private var grupper: [(String, [Banklinje])] {
        var ut: [(String, [Banklinje])] = []
        for l in linjer {
            let ym = String(l.dato.prefix(7))
            if ut.last?.0 == ym { ut[ut.count - 1].1.append(l) } else { ut.append((ym, [l])) }
        }
        return ut
    }

    var body: some View {
        HSplitView {
            stromm.frame(minWidth: 230, idealWidth: 270, maxWidth: 340)
            detalj.frame(minWidth: 620, maxWidth: .infinity, maxHeight: .infinity)
        }
        .task {
            if web.innlogget == nil { await web.sjekk(forny: true) }
            if web.innlogget == true, m.linjer.isEmpty { await m.last(samleNye: true) }
            if valgt == nil { valgt = linjer.first?.id }
        }
        // Er linja ført (borte fra strømmen), går bordet videre til neste linje
        .onChange(of: linjer.map(\.id)) { gamle, nye in
            guard let v = valgt, !nye.contains(v) else { if valgt == nil { valgt = nye.first }; return }
            let i = gamle.firstIndex(of: v) ?? 0
            valgt = nye.isEmpty ? nil : nye[min(i, nye.count - 1)]
        }
        .onChange(of: filter) { _, _ in
            if let v = valgt, !linjer.contains(where: { $0.id == v }) { valgt = linjer.first?.id }
        }
        .sheet(isPresented: $visFiken) { FikenInnlogging { Task { await m.last(samleNye: true) } }.arkStorrelse() }
    }

    private var stromm: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Flisene fra forsiden som filterbrikker
            FlytBrikker {
                ForEach(Filter.allCases) { f in
                    let n = antall(f)
                    Button { withAnimation(.snappy) { filter = f } } label: {
                        Text("\(f.rawValue) \(n)").monospacedDigit()
                            .padding(.horizontal, 9).padding(.vertical, 3)
                            .foregroundStyle(filter == f ? Color.white : farge(f))
                            .background(filter == f ? farge(f) : farge(f).opacity(0.14), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(10)
            Divider()
            if web.innlogget == false {
                ContentUnavailableView {
                    Label("Logg inn på Fiken", systemImage: "person.crop.circle.badge.exclamationmark")
                } description: {
                    Text("Banklinjene hentes fra Fiken med din vanlige Fiken-innlogging.")
                } actions: {
                    Button("Logg inn") { visFiken = true }.buttonStyle(.borderedProminent)
                }
            } else if linjer.isEmpty && !m.laster {
                ContentUnavailableView(filter == .alle ? "Alt er ført" : "Ingen linjer her",
                                       systemImage: "checkmark.circle",
                                       description: Text(filter == .alle ? "Regnskapet er à jour." : "Velg en annen brikke over."))
            } else {
                List(selection: $valgt) {
                    ForEach(grupper, id: \.0) { ym, ls in
                        Section(maanedTekst(ym).capitalized) {
                            ForEach(ls) { l in
                                StrommRad(linje: l, status: m.status(l)).tag(l.id)
                            }
                        }
                    }
                }
                .listStyle(.sidebar)
            }
        }
        .background(.background)
    }

    @ViewBuilder private var detalj: some View {
        if let v = valgt, let l = m.linje(v) {
            NavigationStack {
                VStack(spacing: 0) {
                    LinjeHode(linje: l)
                    Divider()
                    BanklinjeView(linje: l)
                }
                .id(l.id)
            }
        } else {
            ContentUnavailableView("Velg en linje", systemImage: "tray",
                                   description: Text("Linja åpnes her, med bilaget ved siden av. Piltastene flytter i strømmen."))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func farge(_ f: Filter) -> Color {
        switch f {
        case .alle: .secondary
        case .klare: .green
        case .bilag: .blue
        case .mangler: .gray
        }
    }
}

/// En rad i strømmen: symbol for hvor langt linja er kommet, navnet og beløpet
private struct StrommRad: View {
    let linje: Banklinje
    let status: Linjestatus

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: symbol).foregroundStyle(farge).frame(width: 16)
            VStack(alignment: .leading, spacing: 1) {
                Text(linje.mottaker ?? linje.tittel).fixedSize(horizontal: false, vertical: true)
                Text(datoTekst(linje.dato)).font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 6)
            Text(kr(linje.belop)).monospacedDigit().fixedSize()
                .foregroundStyle(linje.belop > 0 ? Color.green : Color.primary)
        }
        .padding(.vertical, 2)
    }

    private var symbol: String {
        switch status {
        case .klar: "checkmark"
        case .bilag: "paperclip"
        case .kobleSjekk, .betaling: "link"
        case .henter: "clock"
        case .trenger: linje.belop > 0 ? "arrow.down" : "magnifyingglass"
        }
    }
    private var farge: Color {
        switch status {
        case .klar: .green
        case .bilag: .blue
        case .kobleSjekk, .betaling: .teal
        case .henter, .trenger: .secondary
        }
    }
}

/// Toppen av linja på arbeidsbordet: konto og dato, navnet og beløpet stort, og hvorfor appen tror det den tror
private struct LinjeHode: View {
    let linje: Banklinje
    @EnvironmentObject var m: SuperforingModell

    var body: some View {
        let s = m.status(linje)
        VStack(alignment: .leading, spacing: 8) {
            Text([m.konto(for: linje)?.navn, datoTekst(linje.dato)].compactMap { $0 }.joined(separator: " · "))
                .font(.callout).foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline) {
                Text(linje.mottaker ?? linje.tittel).font(.system(size: 22, weight: .semibold))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
                Text(kr(linje.belop)).font(.system(size: 28, weight: .semibold)).monospacedDigit().fixedSize()
                    .foregroundStyle(linje.belop > 0 ? Color.green : Color.primary)
            }
            if let b = brikke(s) {
                FlytBrikker {
                    Label(b.tekst, systemImage: b.symbol)
                        .padding(.horizontal, 9).padding(.vertical, 3)
                        .foregroundStyle(b.farge)
                        .background(b.farge.opacity(0.14), in: Capsule())
                }
            }
        }
        .padding(.horizontal, 20).padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func brikke(_ s: Linjestatus) -> (tekst: String, symbol: String, farge: Color)? {
        switch s {
        case .klar(let navn, _): ("Klar: kobles til \(navn)", "checkmark.circle", .green)
        case .kobleSjekk(let navn, _, let hvorfor): ("\(navn) – \(hvorfor)", "link", .teal)
        case .bilag(_, let hvorfor): (hvorfor.isEmpty ? "Bilaget er funnet" : "Bilaget er funnet · \(hvorfor)", "paperclip", .blue)
        case .betaling(let navn, _, let hvorfor): ("Betaling av \(navn) – \(hvorfor)", "link", .teal)
        case .trenger: ("Mangler bilag", "magnifyingglass", .secondary)
        case .henter: nil
        }
    }
}

/// Brikker som brytes over flere linjer
struct FlytBrikker<Innhold: View>: View {
    @ViewBuilder let innhold: () -> Innhold
    var body: some View {
        FlytOppsett(mellomrom: 6) { innhold() }
    }
}

private struct FlytOppsett: Layout {
    var mellomrom: CGFloat
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let bredde = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rad: CGFloat = 0, maks: CGFloat = 0
        for s in subviews {
            let str = s.sizeThatFits(.unspecified)
            if x > 0, x + str.width > bredde { y += rad + mellomrom; x = 0; rad = 0 }
            x += str.width + mellomrom
            rad = max(rad, str.height)
            maks = max(maks, x - mellomrom)
        }
        return CGSize(width: min(maks, bredde), height: y + rad)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rad: CGFloat = 0
        for s in subviews {
            let str = s.sizeThatFits(.unspecified)
            if x > bounds.minX, x + str.width > bounds.maxX { y += rad + mellomrom; x = bounds.minX; rad = 0 }
            s.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(str))
            x += str.width + mellomrom
            rad = max(rad, str.height)
        }
    }
}

// MARK: - Salg som tavle

/// Salg i Magasin: kursene som tavle, med «Liste» for alt det andre i Salg (fakturautkast, opprettet ikke sendt)
struct MagasinSalg: View {
    @AppStorage("regnskap-mac-salg-visning") private var visning = "tavle"

    var body: some View {
        Group {
            if visning == "liste" { SalgView() } else { KursTavle() }
        }
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("Visning", selection: $visning) {
                    Text("Kurstavle").tag("tavle")
                    Text("Hele Salg").tag("liste")
                }
                .pickerStyle(.segmented)
            }
        }
    }
}

/// Hvert kurs som venter på faktura er en kolonne, hver kostnad en brikke (skissen 13.12.2026)
struct KursTavle: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var sm: SuperforingModell
    @EnvironmentObject var web: FikenWeb
    @EnvironmentObject var disk: GoogleDisk
    @ObservedObject private var km = KursModell.delt
    @State private var sti = NavigationPath()

    /// Kurs som ikke er ferdig fakturert, eldste først
    private var aktuelle: [Kurs] { km.kurs.filter { !km.ferdig($0) }.sorted { $0.start < $1.start } }

    var body: some View {
        NavigationStack(path: $sti) {
            Group {
                if aktuelle.isEmpty {
                    ContentUnavailableView(km.laster ? "Henter kursene" : "Alle kurs er fakturert", systemImage: "checkmark.circle",
                                           description: Text(km.laster ? "" : "Velg «Hele Salg» for fakturautkast og annen viderefakturering."))
                } else {
                    ScrollView(.horizontal) {
                        HStack(alignment: .top, spacing: 12) {
                            ForEach(aktuelle) { k in
                                Button { sti.append(k) } label: { KursKolonne(kurs: k) }
                                    .buttonStyle(.plain)
                            }
                        }
                        .padding(14)
                    }
                }
            }
            .navigationTitle("Kurs til faktura")
            .navigationDestination(for: Kurs.self) { k in
                KursView(kurs: k)
                    .environmentObject(km).environmentObject(sm).environmentObject(web).environmentObject(store).environmentObject(disk)
            }
        }
        .task {
            if km.kurs.isEmpty { await km.last(web: web, disk: disk, data: store.data) }
        }
    }
}

/// Én kolonne på tavla: kursnavn, dag og sum, kostnadene som brikker og det som mangler stiplet
private struct KursKolonne: View {
    let kurs: Kurs
    @ObservedObject private var km = KursModell.delt

    private func feilKurs(_ k: Kurskostnad) -> Bool { km.annetKurs(k, her: kurs) != nil }
    private var problem: Bool {
        kurs.kostnader.contains { feilKurs($0) || km.tilstand($0) == .ikkeLagtTil } || !kurs.mangler.isEmpty
    }
    private var sum: Double { kurs.kostnader.reduce(0) { $0 + $1.belop } }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(kurs.tittel).font(.headline).fixedSize(horizontal: false, vertical: true)
                Spacer()
                Text(kurs.datoTekst).font(.callout).foregroundStyle(.secondary).fixedSize()
            }
            Text(kr(sum) + (kurs.gammelt ? " · \(kurs.aar)" : "")).font(.callout).foregroundStyle(.secondary).monospacedDigit()
            ForEach(kurs.kostnader) { k in
                let feil = feilKurs(k)
                let ikkeLagtTil = km.tilstand(k) == .ikkeLagtTil
                HStack(spacing: 6) {
                    Image(systemName: feil ? "arrow.left.arrow.right" : ikkeLagtTil ? "exclamationmark.circle" : "checkmark")
                        .foregroundStyle(feil || ikkeLagtTil ? Color.orange : Color.green)
                    Text("\(k.tittel) \(kortDato(k.dato))").fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 4)
                    Text(kr(k.belop)).monospacedDigit().fixedSize()
                }
                .padding(.horizontal, 8).padding(.vertical, 5)
                .background(feil || ikkeLagtTil ? Color.orange.opacity(0.14) : Color(nsColor: .controlBackgroundColor),
                            in: RoundedRectangle(cornerRadius: 6))
            }
            ForEach(kurs.mangler, id: \.self) { m in
                Text("+ \(m)").foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 8).padding(.vertical, 5)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [4, 3])).foregroundStyle(.tertiary))
            }
            if !km.klar(kurs).isEmpty {
                Label("Klar til faktura", systemImage: "doc.text").foregroundStyle(.teal).padding(.top, 2)
            }
        }
        .padding(10)
        .frame(width: 280, alignment: .topLeading)
        .background(Color(nsColor: .windowBackgroundColor).opacity(0.6), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(problem ? Color.orange.opacity(0.6) : Color.secondary.opacity(0.2)))
        .contentShape(RoundedRectangle(cornerRadius: 10))
    }

    private func kortDato(_ s: String) -> String {
        let p = s.prefix(10).split(separator: "-")
        guard p.count == 3, let d = Int(p[2]), let m = Int(p[1]) else { return "" }
        return "\(d).\(m)"
    }
}
