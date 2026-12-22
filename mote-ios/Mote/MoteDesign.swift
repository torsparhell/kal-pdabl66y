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
}

/// Alt designene trenger om ett møte
@MainActor
struct DesignData {
    let mote: Mote
    let saker: [Sak]
    let opptak: [Opptak]

    init(mote: Mote, saker: [Sak], naa: Date = Date()) {
        self.mote = mote
        self.saker = saker
        self.opptak = OpptakStore.shared.opptak(forMote: mote.id)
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

struct Merke: View {
    let tekst: String
    let farge: Color
    var body: some View {
        Text(tekst).font(.callout.bold()).foregroundStyle(farge)
            .padding(.horizontal, 10).padding(.vertical, 3)
            .background(farge.opacity(0.18), in: .capsule)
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
