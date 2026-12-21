#if os(macOS)
import SwiftUI

// Tre nye møtedesign på Mac som Tor kan bytte mellom i sidemenyen (Tor 3.12.2026, prøveordning):
// Magasin og «Klassisk» er den gamle lista. Prøvedesignene Tidslinje, Kalender og Nå-fokus er slettet 21.12.2026 (ligger i git-historikken).
// Skissene ligger på lerretet «Møter – nytt design» (claude.ai/artifact/3gTaTn7EHVroq4xttWwAvM).

enum MoteDesign: String, CaseIterable, Identifiable {
    case magasin, klassisk
    /// Ny nøkkel 10.12.2026, så alle får Magasin som standard (Tor valgte skisse A1)
    static let nokkel = "mote.design.v2"
    /// Det som kan velges i menyen. Prøveordningen fra 3.12 (tidslinje, kalender, fokus) er erstattet av Magasin.
    static let valgbare: [MoteDesign] = [.magasin, .klassisk]
    var id: String { rawValue }
    var navn: String {
        switch self {
        case .magasin: "Magasin"
        case .klassisk: "Klassisk liste"
        }
    }
    var symbol: String {
        switch self {
        case .magasin: "newspaper"
        case .klassisk: "list.bullet"
        }
    }
}

/// Menyknappen for møtedesign i verktøylinja
struct DesignVelger: View {
    @AppStorage(MoteDesign.nokkel) private var design = MoteDesign.magasin.rawValue
    var body: some View {
        Menu {
            Picker("Møtedesign", selection: $design) {
                ForEach(MoteDesign.valgbare) { d in Label(d.navn, systemImage: d.symbol).tag(d.rawValue) }
            }
            .pickerStyle(.inline)
        } label: {
            Label("Design", systemImage: "paintpalette")
        }
        .help("Møtedesign: \((MoteDesign(rawValue: design) ?? .magasin).navn)")
        .accessibilityLabel("Velg møtedesign")
    }
}

// MARK: - Felles hjelpere

/// Store tall og titler som følger Dynamic Type (skaleres med tekststørrelsen)
struct StorSkrift: ViewModifier {
    @ScaledMetric(relativeTo: .largeTitle) private var skala: CGFloat = 1
    let storrelse: CGFloat
    let vekt: Font.Weight
    func body(content: Content) -> some View { content.font(Font.system(size: storrelse * skala, weight: vekt)) }
}
extension View {
    func storSkrift(_ storrelse: CGFloat, _ vekt: Font.Weight = .heavy) -> some View { modifier(StorSkrift(storrelse: storrelse, vekt: vekt)) }
}

enum DesignFarge {
    /// Flaten bak kort og felt
    static let flate = Color.primary.opacity(0.07)
    static func organ(_ organ: String) -> Color {
        let o = organ.lowercased()
        if o.contains("osloforeningen") { return .orange }
        switch Organkategori(organ: organ) {
        case .nlf: return .red
        case .sv: return .pink
        case .lo: return .blue
        case .annet: return .gray
        }
    }
    static func sak(_ s: Sak) -> Color {
        if s.skalVedtas && s.mitt_standpunkt == nil && !s.vedtatt { return .orange }
        switch s.type {
        case "diskusjon": return .indigo
        case "orientering": return .teal
        case "vedtak", "valg": return .orange
        default: return .gray
        }
    }
}

extension Mote {
    /// Hele programmet per dag, også etter at møtet er over (til kalender- og fokusvisningen)
    func programAlle(naa: Date = Date()) -> [Programdag] {
        guard let plan = tidsplan, !plan.isEmpty else { return [] }
        let punkter = plan.compactMap { p in Dato.les(p.tid).map { (p, $0) } }.sorted { $0.1 < $1.1 }
        let kal = Calendar.current
        var dager: [Programdag] = []
        for (p, d) in punkter {
            if let i = dager.firstIndex(where: { kal.isDate($0.dato, inSameDayAs: d) }) { dager[i].punkter.append(.init(punkt: p, tid: d)) }
            else { dager.append(Programdag(nr: dager.count + 1, dato: d, punkter: [.init(punkt: p, tid: d)])) }
        }
        let over = (sluttDato ?? punkter.last?.1 ?? naa).addingTimeInterval(30 * 60)
        if naa <= over, let naaIdx = punkter.lastIndex(where: { $0.1 <= naa }) {
            let naaTid = punkter[naaIdx].1
            for i in dager.indices { for j in dager[i].punkter.indices where dager[i].punkter[j].tid == naaTid { dager[i].punkter[j].naa = true } }
        }
        return dager
    }
}

/// Alt designene trenger om ett møte
@MainActor
struct DesignData {
    let mote: Mote
    let saker: [Sak]
    let dager: [Programdag]
    let opptak: [Opptak]

    init(mote: Mote, saker: [Sak], naa: Date = Date()) {
        self.mote = mote
        self.saker = saker
        self.dager = mote.programAlle(naa: naa)
        self.opptak = OpptakStore.shared.opptak(forMote: mote.id)
    }

    func saker(i l: Programdag.Linje) -> [Sak] { (l.punkt.saker ?? []).compactMap { k in saker.first { $0.erPunktnokkel(k) } } }
    var naaLinje: Programdag.Linje? { dager.flatMap(\.punkter).first { $0.naa } }
    var nesteLinjer: [Programdag.Linje] {
        let alle = dager.flatMap(\.punkter)
        guard let i = alle.firstIndex(where: { $0.naa }) else { return Array(alle.filter { $0.tid > Date() }.prefix(2)) }
        return Array(alle.dropFirst(i + 1).filter { $0.punkt.erSak }.prefix(2))
    }
    var naaSak: Sak? { naaLinje.flatMap { saker(i: $0).first } }
    var taStilling: [Sak] { saker.filter { $0.skalVedtas && $0.mitt_standpunkt == nil && !$0.vedtatt } }
    func slutt(for l: Programdag.Linje, i dag: Programdag) -> Date {
        if let i = dag.punkter.firstIndex(of: l), i + 1 < dag.punkter.count { return dag.punkter[i + 1].tid }
        return l.tid.addingTimeInterval(30 * 60)
    }
    var datoTekst: String {
        let f = DateFormatter(); f.locale = Locale(identifier: "nb_NO"); f.dateFormat = "d. MMMM"
        guard let s = mote.startDato else { return "" }
        if let e = mote.sluttDato, !Calendar.current.isDate(s, inSameDayAs: e) {
            let d = DateFormatter(); d.locale = f.locale; d.dateFormat = "d."
            return "\(d.string(from: s))–\(f.string(from: e))"
        }
        let k = DateFormatter(); k.dateFormat = "HH:mm"
        return f.string(from: s) + " kl. " + k.string(from: s)
    }
}

/// Opptaksknappen: «Ta opp» eller «Opptak pågår 12:34»
struct DesignOpptaksknapp: View {
    let moteId: String
    var sakId: String? = nil
    var stor = false
    let aapne: (OpptakLenke) -> Void
    private var o: OpptakStore { OpptakStore.shared }

    var body: some View {
        let aktiv = o.erAktivt(forMote: moteId)
        Button {
            aapne(OpptakLenke(moteId: moteId, opptakId: aktiv ? o.aktivt?.id : nil, sakId: aktiv ? o.aktivt?.sak_id : sakId))
        } label: {
            HStack(spacing: 10) {
                Image(systemName: aktiv ? "waveform" : "mic.fill")
                    .font(stor ? .title2.bold() : .headline)
                    .frame(width: stor ? 40 : 28, height: stor ? 40 : 28)
                    .background(.white.opacity(0.22), in: .circle)
                    .symbolEffect(.variableColor.iterative, isActive: aktiv)
                VStack(alignment: .leading, spacing: 0) {
                    Text(aktiv ? "Opptak pågår" : "Ta opp").font(stor ? .title3.bold() : .headline)
                    Text(aktiv ? Opptak.tid(o.sekunder) : "Claude følger med").font(.callout).opacity(0.85)
                }
            }
            .padding(.leading, 10).padding(.trailing, 20).padding(.vertical, stor ? 12 : 8)
            .foregroundStyle(.white)
            .background(Color.red.gradient, in: .capsule)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(aktiv ? "Opptak pågår, åpne" : "Ta opp møtet")
    }
}

/// Ta opp rett til en sak (Tor 3.12.2026). Går et opptak i møtet allerede, flyttes opptaket hit («Vi er her»),
/// så hele møtet blir ett opptak delt opp per sak.
struct SakOpptaksknapp: View {
    let sak: Sak
    let aapne: (OpptakLenke) -> Void
    @State private var trykk = 0
    private var o: OpptakStore { OpptakStore.shared }
    private var merket: String { "SAK " + (sak.nr.map { $0 + ": " } ?? "") + sak.tittel }

    var body: some View {
        let aktiv = o.erAktivt(forMote: sak.mote_id)
        let her = aktiv && o.aktivt?.notes.last(where: { $0.erSak })?.text == merket
        Button {
            if aktiv { if !her { o.viErHer(sak); trykk += 1 } }
            else { aapne(OpptakLenke(moteId: sak.mote_id, opptakId: nil, sakId: sak.id)) }
        } label: {
            Label(her ? "Tar opp" : (aktiv ? "Flytt opptaket hit" : "Ta opp saken"),
                  systemImage: her ? "waveform" : (aktiv ? "mappin.and.ellipse" : "mic.fill"))
                .font(.callout.bold())
                .symbolEffect(.variableColor.iterative, isActive: her)
                .padding(.horizontal, 10).padding(.vertical, 6)
                .foregroundStyle(her || !aktiv ? Color.white : Color.red)
                .background(her ? AnyShapeStyle(Color.red) : (aktiv ? AnyShapeStyle(Color.red.opacity(0.18)) : AnyShapeStyle(Color.red.opacity(0.85))), in: .capsule)
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: trykk)
        .help(aktiv ? "Merk at opptaket nå handler om sak \(sak.nr ?? "")" : "Start et opptak for sak \(sak.nr ?? "")")
        .accessibilityLabel(her ? "Tar opp sak \(sak.nr ?? "")" : (aktiv ? "Flytt opptaket til sak \(sak.nr ?? "")" : "Ta opp sak \(sak.nr ?? "")"))
    }
}

/// Toppen av møtet: organisasjon, stor tittel, tid og sted
struct DesignHelt: View {
    let d: DesignData
    var storrelse: CGFloat = 40
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Merke(tekst: d.mote.organKort, farge: DesignFarge.organ(d.mote.organ))
                if d.mote.pagar() { Merke(tekst: "Pågår", farge: .orange) }
                else if d.mote.status == "avholdt" { Merke(tekst: "Avholdt", farge: .green) }
                else if d.mote.erUtsatt { Merke(tekst: "Utsatt – venter på ny dato", farge: .orange) }
            }
            Text(d.mote.tittel).storSkrift(storrelse, .heavy).lineLimit(2).minimumScaleFactor(0.6)
            HStack(spacing: 16) {
                Label(d.datoTekst, systemImage: "calendar")
                if let s = d.mote.sted, !s.isEmpty { Label(s, systemImage: "mappin.and.ellipse") }
                Label("\(d.saker.count) saker" + (d.dager.count > 1 ? " · \(d.dager.count) dager" : ""), systemImage: "list.number")
            }
            .font(.callout).foregroundStyle(.secondary)
        }
    }
}

struct Merke: View {
    let tekst: String
    let farge: Color
    var body: some View {
        Text(tekst).font(.callout.bold()).foregroundStyle(farge)
            .padding(.horizontal, 10).padding(.vertical, 3)
            .background(farge.opacity(0.18), in: .capsule)
    }
}

/// Notater og dokumenter til møtet (samme som i den klassiske visningen)
struct DesignNotaterOgDokumenter: View {
    @Environment(Store.self) private var store
    let moteId: String
    @State private var notater = ""
    var body: some View {
        let dok = store.dokumenter[moteId] ?? []
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Mine notater").font(.headline)
                NotatFelt("Notater til møtet …", tekst: $notater, minLinjer: 4)
                    .padding(12).background(DesignFarge.flate, in: .rect(cornerRadius: 12))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .leading, spacing: 8) {
                Text("Dokumenter · \(dok.count)").font(.headline)
                ForEach(dok.prefix(6)) { DokumentRad(dok: $0) }
                if dok.isEmpty { Text("Ingen dokumenter ennå.").foregroundStyle(.secondary) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .onAppear { notater = store.mote(moteId)?.mine_notater ?? "" }
        .folgServer(store.mote(moteId)?.mine_notater ?? "", tekst: $notater)
        .onChange(of: notater) { _, ny in
            let id = moteId
            store.lagreSnart("mote-\(id)") { [store] in
                guard ny != store.mote(id)?.mine_notater else { return }
                store.oppdaterMote(id, ["mine_notater": ny])
            }
        }
    }
}

/// Felles ramme: henter møtet, åpner saker og opptak i ark (som den klassiske visningen på Mac)
struct DesignRamme<Innhold: View>: View {
    @Environment(Store.self) private var store
    let moteId: String
    @ViewBuilder let innhold: (DesignData, _ aapneSak: @escaping (String) -> Void, _ aapneOpptak: @escaping (OpptakLenke) -> Void) -> Innhold
    @State private var macSak: String?
    @State private var macOpptak: OpptakLenke?
    @State private var visKI = false
    @State private var visProgram = false

    var body: some View {
        Group {
            if let m = store.mote(moteId) {
                TimelineView(.periodic(from: .now, by: 60)) { t in
                    innhold(DesignData(mote: m, saker: store.saker[moteId] ?? [], naa: t.date), { macSak = $0 }, { macOpptak = $0 })
                }
            } else {
                ContentUnavailableView("Fant ikke møtet", systemImage: "questionmark.folder")
            }
        }
        .task(id: moteId) { await store.lastMote(moteId) }
        .toolbar {
            ToolbarItemGroup {
                SakVisningMeny(moteId: moteId)
                Button("Endre program og saker", systemImage: "clock.arrow.2.circlepath") { visProgram = true }
                Button("Spør om møtet", systemImage: "sparkles") { visKI = true }
            }
        }
        .sheet(item: $macOpptak) { l in
            NavigationStack { OpptakView(moteId: l.moteId, opptakId: l.opptakId, sakId: l.sakId, tid: l.tid) }
                .frame(minWidth: 560, minHeight: 620)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Lukk") { macOpptak = nil } } }
                .overlay(alignment: .bottom) { AngreBoble() }
                .feilbanner()   // angre for slettet opptak vises over arket
        }
        .sheet(item: Binding(get: { macSak.map { SakLenke(id: $0) } }, set: { macSak = $0?.id })) { l in
            NavigationStack { SakView(sakId: l.id) }
                .feilbanner()
                .frame(minWidth: 560, minHeight: 620)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Lukk") { macSak = nil } } }
        }
        .sheet(isPresented: $visProgram) {
            NavigationStack { ProgramRedigering(moteId: moteId) }.environment(store).feilbanner()
        }
        .sheet(isPresented: $visKI) {
            KIArk(moteId: moteId, sakId: nil, tittel: store.mote(moteId)?.tittel ?? "Spør om møtet", forslag: [
                "Hva er de viktigste sakene?", "Hva har vi vedtatt tidligere om dette?", "Hva bør jeg forberede meg på?",
            ], startSporsmal: nil).environment(store)
        }
    }
}

struct OpptakListe: View {
    let d: DesignData
    let aapne: (OpptakLenke) -> Void
    var body: some View {
        if !d.opptak.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("Opptak og referat").font(.headline)
                ForEach(d.opptak) { o in
                    Button { aapne(OpptakLenke(moteId: d.mote.id, opptakId: o.id, sakId: nil)) } label: {
                        OpptakRad(opptak: o).frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12).background(DesignFarge.flate, in: .rect(cornerRadius: 12))
                            .contentShape(.rect(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

#endif
