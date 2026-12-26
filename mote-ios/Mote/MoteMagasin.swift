import SwiftUI
import Felles
#if os(macOS)
import UniformTypeIdentifiers
#endif
#if os(iOS)
import UIKit
#endif

// Møtesiden «Magasin» på Mac (Tor 10.12.2026, skisse A1): stor indigo topp med datoen i serif,
// sammendraget som ingress, saker der du må ta stilling som store kort med knappene rett på kortet,
// rutinesaker som små grå kort. Møtelista skjules når et møte er åpent («Alle møter» / ⌘[ tilbake).
// iPhone og artefakten får en tilpasset utgave i neste runde (Tor 10.12.2026).

enum Magasin {
    /// Minste skrift til tilleggsinfo: .callout (12 pt) på Mac, .caption på iPhone (kodegjennomgang 21.12.2026)
#if os(macOS)
    static let liten: Font = .callout
#else
    static let liten: Font = .caption
#endif
    /// Mørk indigo til toppen (#3C3489), lik i lys og mørk modus
    static let blekk = Color(red: 0.235, green: 0.204, blue: 0.537)
    static let indigo = Color(red: 0.325, green: 0.290, blue: 0.718)
    /// Følger tekststørrelsen Tor har valgt på iPhone (Dynamic Type) – før sto serifskriften fast (gk-mote-1-10)
    static func serif(_ storrelse: CGFloat, _ vekt: Font.Weight = .regular) -> Font {
        #if os(iOS)
        let skalert = UIFontMetrics(forTextStyle: .body).scaledValue(for: storrelse)
        #else
        let skalert = storrelse
        #endif
        return .system(size: skalert, weight: vekt, design: .serif)
    }
}

#if os(macOS)
struct MagasinDesign: View {
    let moteId: String
    var body: some View {
        DesignRamme(moteId: moteId) { d, aapneSak, aapneOpptak in
            MagasinSide(d: d, aapneSak: aapneSak, aapneOpptak: aapneOpptak)
        }
    }
}

struct MagasinSide: View {
    @Environment(Store.self) private var store
    let d: DesignData
    let aapneSak: (String) -> Void
    let aapneOpptak: (OpptakLenke) -> Void
    @State private var hjelpSak: String?
    /// Saken som er foldet ut på siden (Tor 10.12.2026, skisse A: ikke eget vindu)
    @State private var apenSak: String?
    @State private var sporSak: String?
    /// Verktøylinja (skisse 4, 12.12.2026): «Legg til dokument» åpner filvelgeren, og prikke-menyen har «Endre møtet»
    @State private var velgFil = false
    @State private var visEndre = false

    private var mote: Mote { d.mote }
    private var aktive: [Sak] { d.saker.filter { $0.status != "trukket" } }
    /// Saker der Tor skal ta stilling: store kort
    private var store_kort: [Sak] { aktive.filter { $0.skalVedtas && !$0.vedtatt } }
    /// Resten: små kort
    private var smaa_kort: [Sak] { aktive.filter { !($0.skalVedtas && !$0.vedtatt) } }
    private var uten: [Sak] { store_kort.filter { $0.mitt_standpunkt == nil } }
    private var nyeEllerEndret: Int { d.saker.filter { !$0.lest && ($0.status == "ny" || $0.status == "endret") }.count }
    /// Klokkeslett fra programmet per sak
    private var klokke: [String: String] {
        var k: [String: String] = [:]
        for dag in mote.flettet(med: d.saker).dager {
            for l in dag.linjer where l.art == .sak {
                if let s = l.sak, let t = l.klokke { k[s.id] = t }
            }
        }
        return k
    }
    private var forrige: Mote? {
        guard let start = mote.startDato, !mote.organ.isEmpty else { return nil }
        return store.synlige.filter { $0.organ == mote.organ && $0.id != mote.id && ($0.startDato ?? .distantFuture) < start }
            .max { ($0.startDato ?? .distantPast) < ($1.startDato ?? .distantPast) }
    }

    /// Opptaket i dette møtet går nå (Tor 10.12.2026, skisse A: opptaket er en del av møtesiden)
    private var tarOppHer: Bool { OpptakStore.shared.tarOpp && OpptakStore.shared.aktivt?.mote_id == mote.id }

    var body: some View {
        // Mac (bare macOS): mens opptaket går, ligger den røde stripa fast rett under verktøylinja og siden ruller under den
        VStack(spacing: 0) {
        if tarOppHer { OpptakStripe(mote: d.mote, saker: aktive) }
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                topp
                if tarOppHer {
                    OpptakNaa(moteId: mote.id, aapneOpptak: aapneOpptak)
                        .padding(.horizontal, 36).padding(.top, 20)
                        .frame(maxWidth: 1100, alignment: .leading)
                }
                VStack(alignment: .leading, spacing: 28) {
                    ingress
                    // Notatene står alltid rett under ingressen, ikke langt nede (Tor 10.12.2026)
                    MoteNotater(moteId: mote.id)
                    detSomBleSagt
                    sakene
                    OpptakListe(d: d, aapne: aapneOpptak)
                    dokumentliste
                }
                .padding(.horizontal, 36)
                .padding(.vertical, 28)
                .frame(maxWidth: 1100, alignment: .leading)
            }
        }
        .scrollContentBackground(.hidden)
        .huskerRullested(mote.id)   // åpnes appen igjen på dette møtet, står siden der han var (yt-mote-3)
        }
        .background(Color(nsColor: .textBackgroundColor))
        .ignoresSafeArea(edges: tarOppHer ? [] : .top)
        .sheet(item: Binding(get: { sporSak.map { SakLenke(id: $0) } }, set: { sporSak = $0?.id })) { l in
            KIArk(moteId: mote.id, sakId: l.id, tittel: store.sak(l.id)?.tittel ?? "Spør om saken",
                  forslag: ["Hva er det viktigste i saken?", "Hva har vi vedtatt tidligere om dette?", "Hva bør jeg spørre om?"], startSporsmal: nil)
                .environment(store)
                .frame(minWidth: 560, minHeight: 600)
        }
        .sheet(item: Binding(get: { hjelpSak.map { SakLenke(id: $0) } }, set: { hjelpSak = $0?.id })) { l in
            KIArk(moteId: mote.id, sakId: l.id, tittel: store.sak(l.id)?.tittel ?? "Ta stilling", forslag: [],
                  startSporsmal: "Hjelp meg å ta stilling til denne saken: argumenter for og mot, kostnader, sammenheng med tidligere vedtak, hva jeg bør spørre om, og et forslag til standpunkt.")
                .environment(store)
                .frame(minWidth: 560, minHeight: 600)
        }
        // Dra filer inn i møtet, som i den klassiske lista (mote-mac/README.md) – Magasin manglet det (funksjonsgjennomgang 12.12.2026)
        .dropDestination(for: URL.self) { urler, _ in
            let filer = urler.filter(\.isFileURL)
            guard !filer.isEmpty else { return false }
            lastOpp(filer)
            return true
        }
        // Skisse 4 (Tor 12.12.2026): «Legg til dokument» og prikke-menyen i verktøylinja, ved siden av knappene
        // rammen alt har. Menyen er den samme som i den klassiske lista (MoteFlereValg).
        .toolbar {
            ToolbarItemGroup {
                Button("Legg til dokument", systemImage: "paperclip") { velgFil = true }
                    .help("Legg til dokument i møtet")
                MoteFlereValg(store: store, moteId: mote.id, notat: mote.mine_notater) { visEndre = true }
            }
        }
        // Samme «Legg til dokument» som i den klassiske lista (Dokumentopplasting.swift)
        .leggTilDokument($velgFil, moteId: mote.id)
        // «Endre møtet» (skisse 7): samme ark som «Nytt møte», fylt ut
        .sheet(isPresented: $visEndre) { NyttMoteArk(endre: mote.id).environment(store) }
    }

    /// Laster opp filene til møtet – fra filer som dras inn (samme opplasting som «Legg til dokument»)
    private func lastOpp(_ filer: [URL]) {
        Dokumentopplasting.shared.lastOpp(filer, store: store, moteId: mote.id)
    }

    private var lasterOpp: Bool { Dokumentopplasting.shared.lasterOpp(mote.id) }

    // MARK: Toppen

    private var topp: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .lastTextBaseline, spacing: 22) {
                if let s = mote.startDato {
                    Text(verbatim: "\(Calendar.current.component(.day, from: s))")
                        .font(Magasin.serif(84))
                        .monospacedDigit()
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text(overlinje)
                        .font(Magasin.liten.weight(.semibold)).tracking(1.4)
                        .opacity(0.8)
                    Text(mote.tittel)
                        .font(Magasin.serif(34, .medium))
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }
            }
            HStack(spacing: 10) {
                if mote.erUtsatt {
                    brikke("Utsatt – venter på ny dato", "calendar.badge.clock")
                } else {
                    brikke(tidTekst, "clock")
                }
                if let s = mote.sted, !s.isEmpty { brikke(s, "mappin.and.ellipse") }
                if mote.pagar() { brikke("Pågår nå", "dot.radiowaves.left.and.right") }
                Spacer(minLength: 12)
                opptaksknapp
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 36)
        .padding(.top, tarOppHer ? 24 : 64)   // under verktøylinja
        .padding(.bottom, 30)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Magasin.blekk)
    }

    // Overlinja og tida er felles med iPhone (MoteMagasinTelefon.swift, forslag 20.12.2026)
    private var overlinje: String { mote.magasinOverlinje }
    private var tidTekst: String { mote.magasinTid }

    private func brikke(_ tekst: String, _ symbol: String) -> some View {
        Label(tekst, systemImage: symbol)
            .font(.callout)
            .fixedSize(horizontal: false, vertical: true)   // brytes heller enn å kutte (aldri ellipser)
            .padding(.horizontal, 12).padding(.vertical, 6)
            .background(.white.opacity(0.16), in: .rect(cornerRadius: 14))
    }

    private var opptaksknapp: some View {
        let o = OpptakStore.shared
        let aktiv = o.erAktivt(forMote: mote.id)
        return Button {
            if aktiv || o.tarOpp {
                aapneOpptak(OpptakLenke(moteId: mote.id, opptakId: aktiv ? o.aktivt?.id : nil, sakId: aktiv ? o.aktivt?.sak_id : nil))
            } else {
                // Opptaket starter rett på møtesiden, ikke i eget vindu (Tor 10.12.2026)
                o.aapne(moteId: mote.id, tittel: mote.tittel)
                Task { await o.start() }
            }
        } label: {
            Label {
                // Bare klokka tegnes på nytt hvert sekund, ikke hele møtesiden (feiljakt gk-mote-12)
                if aktiv { OpptakKlokke(foran: "Opptak pågår · ") } else { Text("Ta opp møtet") }
            } icon: { Image(systemName: aktiv ? "waveform" : "mic.fill") }
                .font(.headline)
                .symbolEffect(.variableColor.iterative, isActive: aktiv)
                .padding(.horizontal, 18).padding(.vertical, 10)
                .foregroundStyle(aktiv ? Color.white : Magasin.blekk)
                .background(aktiv ? AnyShapeStyle(Color.red) : AnyShapeStyle(Color.white), in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .help(aktiv ? "Åpne opptaket som pågår" : "Start opptak av møtet")
    }

    // MARK: Ingress og ta stilling

    private var ingress: some View {
        HStack(alignment: .top, spacing: 28) {
            VStack(alignment: .leading, spacing: 12) {
                if let s = mote.sammendrag, !s.isEmpty {
                    Text(s).font(Magasin.serif(19)).lineSpacing(5).textSelection(.enabled)
                } else if !d.opptak.contains(where: { $0.summary?.deler.isEmpty == false }) {
                    // Finnes det et referat, står sammendraget i «Det som ble sagt» rett under (Tor 16.12.2026)
                    Text("Ingen sammendrag ennå.").font(Magasin.serif(19)).foregroundStyle(.secondary)
                }
                if let f = forrige {
                    Button {
                        NotificationCenter.default.post(name: .apneMote, object: f.id)
                    } label: {
                        (Text("Forrige møte \(Dato.kort(f.startDato)): ").bold()
                         + Text(f.sammendrag ?? f.tittel)
                         + Text("  Åpne forrige møte").foregroundColor(Color.accentColor))
                            .font(.callout).foregroundStyle(.secondary)
                            .lineLimit(3).multilineTextAlignment(.leading)
                    }
                    .buttonStyle(.plain)
                    .help("Åpne \(f.tittel)")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if !store_kort.isEmpty, !mote.erAvholdt {
                stillingsboks.frame(width: 240)
            }
        }
    }

    private var stillingsboks: some View {
        let ferdig = uten.isEmpty
        let farge: Color = ferdig ? .green : .orange
        return VStack(alignment: .leading, spacing: 4) {
            Text(ferdig ? "KLAR TIL MØTET" : "DU MÅ TA STILLING").font(Magasin.liten.weight(.semibold)).tracking(1)
            Text(ferdig ? "Alle \(store_kort.count) saker" : (uten.count == 1 ? "1 sak" : "\(uten.count) saker"))
                .storSkrift(30, .semibold)
            if nyeEllerEndret > 0 {
                Text(nyeEllerEndret == 1 ? "1 er ny eller endret siden sist" : "\(nyeEllerEndret) er nye eller endret siden sist").font(.callout)
            }
        }
        .foregroundStyle(farge)
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(farge.opacity(0.14), in: .rect(cornerRadius: 16))
    }

    // MARK: Sakene

    private var sakene: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text("Sakene").font(Magasin.serif(24, .medium))
                Text(aktive.count == 1 ? "1 sak" : "\(aktive.count) saker").foregroundStyle(.secondary)
            }
            if d.saker.isEmpty {
                if store.lasterMote.contains(mote.id) {
                    HStack { ProgressView().controlSize(.small); Text("Henter sakslista").foregroundStyle(.secondary) }
                } else {
                    SkrivSaksliste(moteId: mote.id)
                }
            }
            let kl = klokke   // regnes ut én gang per tegning, ikke for hvert sakskort (gk-mote-1-21)
            ForEach(store_kort) { s in
                if apenSak == s.id { aapen(s) }
                else { StortSakskort(sak: s, klokke: kl[s.id], aapne: { veksle(s.id) }, hjelp: { hjelpSak = s.id }) }
            }
            // En åpen liten sak foldes ut over rutenettet, i full bredde
            if let a = apenSak, let s = smaa_kort.first(where: { $0.id == a }) { aapen(s) }
            let lukkede = smaa_kort.filter { $0.id != apenSak }
            if !lukkede.isEmpty {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 210), spacing: 12)], alignment: .leading, spacing: 12) {
                    ForEach(lukkede) { s in
                        LiteSakskort(sak: s, klokke: kl[s.id], dokumenter: antallDok(s)) { veksle(s.id) }
                    }
                }
            }
            if !d.saker.isEmpty { SkrivSaksliste(moteId: mote.id, harSaker: true) }
        }
    }

    private var dokumentliste: some View {
        let dok = store.dokumenter[mote.id] ?? []
        // Vises også når den er tom, så det er tydelig hvor dokumentene havner (skisse 4, 12.12.2026)
        return VStack(alignment: .leading, spacing: 8) {
            Text("Dokumenter").font(Magasin.serif(22, .medium))
            if dok.isEmpty && !lasterOpp {
                Text("Dra filer hit, eller trykk Legg til dokument").foregroundStyle(.secondary)
            }
            ForEach(dok) { d in
                HStack { DokumentRad(dok: d); SlettDokumentKnapp(dok: d) }
                    // Høyreklikk: samme sletting med angre-boblen som i den klassiske lista (funksjonsgjennomgang 12.12.2026)
                    .contextMenu {
                        Button("Slett dokumentet", systemImage: "trash", role: .destructive) { store.slett(d) }
                    }
            }
            if lasterOpp { HStack { ProgressView().controlSize(.small); Text("Laster opp").foregroundStyle(.secondary) } }
        }
    }

    private func veksle(_ id: String) {
        withAnimation(.spring(duration: 0.35)) { apenSak = apenSak == id ? nil : id }
        if let s = store.sak(id), !s.lest { store.oppdaterSak(s, ["lest": true]) }
    }

    private func aapen(_ s: Sak) -> some View {
        AapenSak(sak: s, klokke: klokke[s.id], lukk: { veksle(s.id) }, aapneOpptak: aapneOpptak,
                 hjelp: { hjelpSak = s.id }, spor: { sporSak = s.id })
            // Egen identitet per sak: ellers ble notatet fra forrige sak stående i feltet til den nye (gjennomgang 12.12.2026)
            .id(s.id)
            .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .top)))
    }

    /// «Det som ble sagt» (Tor 10.12.2026): korte referatpunkter fra opptaket per sak, og referatet av hele møtet
    @ViewBuilder private var detSomBleSagt: some View {
        let medReferat = aktive.filter { !$0.referater.isEmpty }
        // Hele referatet, ikke bare det korte sammendraget (Tor 16.12.2026)
        let hele = d.opptak.compactMap(\.summary).first { !$0.deler.isEmpty }
        if !medReferat.isEmpty || hele != nil {
            VStack(alignment: .leading, spacing: 14) {
                Text("Det som ble sagt").font(Magasin.serif(24, .medium))
                if let hele { HeleReferatet(referat: hele).padding(.bottom, 6) }
                ForEach(medReferat) { s in
                    VStack(alignment: .leading, spacing: 8) {
                        Button { veksle(s.id) } label: {
                            HStack(alignment: .firstTextBaseline, spacing: 10) {
                                Text(s.nr ?? "–").font(Magasin.serif(20)).foregroundStyle(Color.accentColor)
                                Text(s.tittel).font(.headline).multilineTextAlignment(.leading)
                            }
                        }
                        .buttonStyle(.plain)
                        .help("Åpne saken")
                        ReferatTidslinje(sak: s, aapneOpptak: aapneOpptak, maks: 4)
                    }
                    .padding(18)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Magasin.indigo.opacity(0.06), in: .rect(cornerRadius: 16))
                }
            }
        }
    }

    private func antallDok(_ s: Sak) -> Int { (store.dokumenter[s.mote_id] ?? []).filter { $0.sak_id == s.id }.count }
}

extension Mote {
    var erAvholdt: Bool { status == "avholdt" }
}

/// Stort kort for en sak du skal ta stilling til: standpunktet velges rett på kortet
struct StortSakskort: View {
    @Environment(Store.self) private var store
    let sak: Sak
    let klokke: String?
    let aapne: () -> Void
    let hjelp: () -> Void
    @State private var peker = false

    private var valgt: Standpunkt? { sak.mitt_standpunkt.flatMap(Standpunkt.init(rawValue:)) }

    var body: some View {
        HStack(alignment: .top, spacing: 18) {
            Text(sak.nr ?? "–")
                .font(Magasin.serif(32))
                .foregroundStyle(Color.accentColor)
                .frame(width: 64, alignment: .leading)
                .lineLimit(1).minimumScaleFactor(0.3)   // kutt-ok: saksnummeret krymper i stedet for å kuttes
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    if let klokke { Merke(tekst: klokke, farge: .secondary) }
                    if !sak.lest && sak.status == "ny" { Merke(tekst: "Ny", farge: .blue) }
                    if !sak.lest && sak.status == "endret" { Merke(tekst: "Endret", farge: .orange) }
                    if let v = valgt { Merke(tekst: "Du er \(v.kort.lowercased())", farge: .green) }
                }
                Button(action: aapne) {
                    Text(sak.tittel).font(.title3.weight(.semibold)).multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .buttonStyle(.plain)
                .help("Åpne hele saken")
                if let t = sak.forslag ?? sak.sammendrag {
                    Text(t).foregroundStyle(.secondary).lineLimit(3)
                }
                StandpunktKnapper(sak: sak, hjelp: hjelp).padding(.top, 6)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button(action: aapne) {
                Image(systemName: "chevron.right").font(.headline).foregroundStyle(.secondary)
                    .frame(width: 32, height: 32).contentShape(.rect)
            }
            .buttonStyle(.plain)
            .help("Åpne hele saken")
            .accessibilityLabel("Åpne sak \(sak.nr ?? "")")
        }
        .padding(20)
        .background(Magasin.indigo.opacity(peker ? 0.11 : 0.07), in: .rect(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Magasin.indigo.opacity(0.35)))
        .onHover { peker = $0 }
        .animation(.easeOut(duration: 0.12), value: peker)
    }
}

/// Lite kort for rutinesaker, orienteringer og avgjorte saker
struct LiteSakskort: View {
    let sak: Sak
    let klokke: String?
    let dokumenter: Int
    let aapne: () -> Void
    @State private var peker = false

    private var undertekst: String {
        if sak.vedtatt { return "Vedtatt" }
        switch sak.type {
        case "orientering": return "Orientering"
        case "diskusjon": return "Diskusjon"
        default: break
        }
        if dokumenter > 0 { return dokumenter == 1 ? "1 dokument" : "\(dokumenter) dokumenter" }
        return "Åpne saken"
    }

    var body: some View {
        Button(action: aapne) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(sak.nr ?? "–").font(Magasin.serif(22)).foregroundStyle(.secondary)
                    Spacer()
                    if let klokke { Text(klokke).font(Magasin.liten).foregroundStyle(.secondary).monospacedDigit() }
                    if !sak.lest && sak.status == "endret" { Merke(tekst: "Endret", farge: .orange) }
                    if !sak.lest && sak.status == "ny" { Merke(tekst: "Ny", farge: .blue) }
                }
                // Hele tittelen – kortet vokser i stedet for å kutte den (ingen ellipser)
                Text(sak.tittel).font(.body.weight(.medium)).multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                // Det første som ble sagt om saken i opptaket (Tor 10.12.2026)
                if let p = sak.referater.first?.punkter.first {
                    Text(p.tekst).font(.callout).foregroundStyle(.secondary).lineLimit(3).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                Label(undertekst, systemImage: sak.vedtatt ? "checkmark.circle" : (dokumenter > 0 ? "doc" : "arrow.up.forward"))
                    .font(Magasin.liten).foregroundStyle(sak.vedtatt ? Color.green : Color.secondary)
            }
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: 120, alignment: .topLeading)
            .background(Color.primary.opacity(peker ? 0.07 : 0.04), in: .rect(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color.primary.opacity(0.08)))
            .contentShape(.rect(cornerRadius: 16))
        }
        .buttonStyle(.plain)
        .onHover { peker = $0 }
        .animation(.easeOut(duration: 0.12), value: peker)
        .help("Åpne sak \(sak.nr ?? ""): \(sak.tittel)")
    }
}
#endif

/// Hele referatet av møtet med overskrifter (Tor 16.12.2026, skisse «Det som ble sagt»): kort sammendrag som ingress,
/// så hovedpunkter, beslutninger, oppgaver og uavklart. På Mac står beslutninger og oppgaver side om side.
/// Delt med iPhone og speilet i artefakten (`heleReferatet` i mote-web/artefakt.html).
struct HeleReferatet: View {
    let referat: OpptakReferat
    var ingressStr: CGFloat = 17

    var body: some View {
        let deler = referat.deler
        VStack(alignment: .leading, spacing: 18) {
            ForEach(Array(deler.enumerated()), id: \.offset) { _, del in
                if del.erSammendrag {
                    Text(del.linjer.map(\.tekst).joined(separator: " "))
                        .font(Magasin.serif(ingressStr)).lineSpacing(4)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    delVisning(del, deler)
                }
            }
        }
        .textSelection(.enabled)
    }

    private func finn(_ navn: String, _ d: [ReferatDel]) -> ReferatDel? { d.first { $0.tittel.hasPrefix(navn) } }

    @ViewBuilder private func delVisning(_ del: ReferatDel, _ alle: [ReferatDel]) -> some View {
        #if os(macOS)
        let b = finn("BESLUTNINGER", alle), o = finn("OPPGAVER", alle)
        if let b, let o, del.tittel.hasPrefix("BESLUTNINGER") {
            HStack(alignment: .top, spacing: 28) {
                blokk(b).frame(maxWidth: .infinity, alignment: .leading)
                blokk(o).frame(maxWidth: .infinity, alignment: .leading)
            }
        } else if b != nil, o != nil, del.tittel.hasPrefix("OPPGAVER") {
            EmptyView()
        } else {
            blokk(del)
        }
        #else
        blokk(del)
        #endif
    }

    private func blokk(_ del: ReferatDel) -> some View {
        let beslutning = del.tittel.hasPrefix("BESLUTNINGER")
        let oppgave = del.tittel.hasPrefix("OPPGAVER")
        let strek = del.tittel.hasPrefix("HOVEDPUNKTER")
        return VStack(alignment: .leading, spacing: 8) {
            Text(del.visTittel).font(Magasin.liten.weight(.semibold)).tracking(1).foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 7) {
                ForEach(Array(del.linjer.enumerated()), id: \.offset) { _, l in
                    if beslutning {
                        Label { tekst(l.tekst, oppgave: false) } icon: {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                        }
                    } else if !l.punkt, l.tekst.hasPrefix("Sak "), l.tekst.count < 120 {
                        // PER SAK: «Sak 4 Budsjett» som liten overskrift
                        Text(l.tekst).font(.headline).padding(.top, 4)
                    } else if l.punkt && !strek {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text("–").foregroundStyle(.secondary)
                            tekst(l.tekst, oppgave: oppgave)
                        }
                    } else {
                        tekst(l.tekst, oppgave: oppgave)
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.leading, strek ? 14 : 0)
            .overlay(alignment: .leading) {
                if strek { Rectangle().fill(Magasin.indigo).frame(width: 3) }
            }
        }
    }

    /// «Hode: resten» → hodet i fet (i oppgaver: navnet i indigo)
    private func tekst(_ s: String, oppgave: Bool) -> Text {
        if let r = s.range(of: ": "), s.distance(from: s.startIndex, to: r.lowerBound) <= 60 {
            return Text(String(s[..<r.lowerBound]) + ": ").bold().foregroundColor(oppgave ? Color.accentColor : nil)
                + Text(String(s[r.upperBound...]))
        }
        return Text(s)
    }
}

/// Referatpunktene fra opptaket som en tidslinje: tidspunktet åpner transkripsjonen der det ble sagt.
/// Delt med iPhone (seksjonen «Det som ble sagt» på møtesiden, skisse 2026-12-12-gj-38).
struct ReferatTidslinje: View {
    let sak: Sak
    let aapneOpptak: (OpptakLenke) -> Void
    var maks = 10
    var body: some View {
        let alle = sak.referater
        if !alle.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(alle.enumerated()), id: \.offset) { _, r in
                    // Flere opptak av saken: overskriften og når det ble tatt opp står over hvert referat (22.12.2026)
                    if alle.count > 1 {
                        Text(opptakTittel(r)).font(.callout.weight(.semibold)).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    punkter(r)
                }
            }
        }
    }

    private func punkter(_ r: SakReferat) -> some View {
        ForEach(Array(r.punkter.prefix(maks).enumerated()), id: \.offset) { _, p in
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Button(Opptak.tid(p.t)) {
                    aapneOpptak(OpptakLenke(moteId: sak.mote_id, opptakId: r.opptak_id, sakId: sak.id, tid: p.t))
                }
                .font(.callout.monospacedDigit().weight(.semibold))
                .foregroundStyle(Color.accentColor)
                .buttonStyle(.plain)
                .help("Åpne transkripsjonen ved \(Opptak.tid(p.t))")
                Circle().fill(Magasin.indigo.opacity(0.5)).frame(width: 6, height: 6)
                Text(p.tekst).font(.body).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
            }
        }
    }

    private func opptakTittel(_ r: SakReferat) -> String {
        let nar = OpptakStore.shared.alle.first { $0.id == r.opptak_id }.map { Dato.medTid($0.dato) }
        return [r.overskrift, nar].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

#if os(macOS)
/// Saken foldet ut på møtesiden (Tor 10.12.2026, skisse A): innholdet til venstre, notater og dokumenter til høyre
struct AapenSak: View {
    @Environment(Store.self) private var store
    let sak: Sak
    let klokke: String?
    let lukk: () -> Void
    let aapneOpptak: (OpptakLenke) -> Void
    let hjelp: () -> Void
    let spor: () -> Void
    @State private var notater = ""
    @State private var velgFil = false
    @State private var visTekst = false

    private var vedlegg: [Dokument] { (store.dokumenter[sak.mote_id] ?? []).filter { $0.sak_id == sak.id } }
    private var opptak: [Opptak] { OpptakStore.shared.opptak(forSak: sak) }
    private var typeTekst: String {
        switch sak.type {
        case "vedtak": "Vedtakssak"
        case "valg": "Valg"
        case "orientering": "Orientering"
        case "diskusjon": "Diskusjon"
        case "eventuelt": "Eventuelt"
        default: "Sak"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .firstTextBaseline, spacing: 16) {
                Text(sak.nr ?? "–").font(Magasin.serif(44)).foregroundStyle(Color.accentColor)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(typeTekst.uppercased()).font(Magasin.liten.weight(.semibold)).tracking(1).foregroundStyle(.secondary)
                        if let klokke { Merke(tekst: klokke, farge: .secondary) }
                        if let o = opptak.first { Merke(tekst: "Opptak \(Opptak.tid(o.dur))", farge: .orange) }
                    }
                    Text(sak.tittel).font(Magasin.serif(26, .medium)).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                }
                Spacer(minLength: 12)
                Button(action: lukk) { Label("Lukk saken", systemImage: "chevron.up") }
                    .buttonStyle(.borderless)
                    .keyboardShortcut(.cancelAction)
            }

            if sak.skalVedtas && !sak.vedtatt { StandpunktKnapper(sak: sak, hjelp: hjelp) }
            // Din politikk (Tor 14.12.2026): linja di for temaene saken handler om
            DinPolitikkBlokk(sakId: sak.id)

            HStack(alignment: .top, spacing: 28) {
                // Venstre: hva saken handler om og hva som ble sagt
                VStack(alignment: .leading, spacing: 18) {
                    if let s = sak.sammendrag, !s.isEmpty {
                        Text(s).font(Magasin.serif(18)).lineSpacing(5).textSelection(.enabled)
                    }
                    if let f = sak.forslag, !f.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("FORSLAG TIL VEDTAK").font(Magasin.liten.weight(.semibold)).tracking(1).foregroundStyle(.secondary)
                            Text(f).font(Magasin.serif(17)).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                        }
                        .padding(.leading, 14)
                        .overlay(alignment: .leading) { Rectangle().fill(Magasin.indigo).frame(width: 3) }
                    }
                    if let v = sak.vedtak, !v.isEmpty {
                        Label { Text(v).bold().textSelection(.enabled) } icon: { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green) }
                    }
                    if let u = sak.utfall, !u.isEmpty, sak.vedtak == nil {
                        Text(u).foregroundStyle(.secondary).textSelection(.enabled)
                    }
                    // Hvem mener hva og hva som er nytt (Tor 10.12.2026, skisse A+B) – samme rader som på iPhone
                    if let ov = sak.oversikt, !ov.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text("FORSLAGENE").font(Magasin.liten.weight(.semibold)).tracking(1).foregroundStyle(.secondary)
                                Spacer()
                                ForslagTelling(oversikt: ov)
                            }
                            let original = store.originalForForslag(sak)
                            ForEach(ov) { tema in
                                Text(tema.tema).font(.subheadline.weight(.semibold)).padding(.top, 4)
                                ForEach(tema.forslag) { f in
                                    ForslagRad(forslag: f, original: original)
                                    Divider()
                                }
                            }
                        }
                    }
                    if !sak.endringer.isEmpty && sak.status != "aktiv" {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("NYTT SIDEN SIST").font(Magasin.liten.weight(.semibold)).tracking(1).foregroundStyle(.secondary)
                            // Stabil id, så lista ikke hopper når endringene oppdateres (feiljakt b30-07)
                            ForEach(sak.endringer, id: \.self) { e in
                                EndringRad(endring: e, dok: store.dokument(e.dokument_id))
                                Divider()
                            }
                        }
                    }
                    if !sak.referater.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(sak.referater.count > 1 ? "FRA OPPTAKENE" : "FRA OPPTAKET" + (sak.referat?.overskrift.map { " · \($0)" } ?? ""))
                                .font(Magasin.liten.weight(.semibold)).tracking(1).foregroundStyle(.secondary)
                            ReferatTidslinje(sak: sak, aapneOpptak: aapneOpptak)
                        }
                    }
                    ForEach(opptak) { o in
                        Button(opptak.count > 1 ? "Hele transkripsjonen · \(Dato.medTid(o.dato))" : "Hele transkripsjonen", systemImage: "waveform") {
                            aapneOpptak(OpptakLenke(moteId: sak.mote_id, opptakId: o.id, sakId: sak.id))
                        }
                        .buttonStyle(.borderless)
                    }
                    if !sak.tekst_md.isEmpty {
                        DisclosureGroup("Saksframstilling", isExpanded: $visTekst) {
                            MarkdownTekst(tekst: sak.tekst_md).padding(.top, 6)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                // Høyre: mine notater (stort, rett ved siden av), dokumenter og handlinger
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("MINE NOTATER").font(Magasin.liten.weight(.semibold)).tracking(1).foregroundStyle(.secondary)
                            Spacer()
                            DelSakKnapp(sak: sak, notat: notater)
                        }
                        NotatFelt("Skriv her mens saken er oppe", tekst: $notater, minLinjer: 8)
                            .padding(12)
                            .background(Color.primary.opacity(0.05), in: .rect(cornerRadius: 12))
                            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.primary.opacity(0.12)))
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text("DOKUMENTER").font(Magasin.liten.weight(.semibold)).tracking(1).foregroundStyle(.secondary)
                        ForEach(vedlegg) { d in HStack { DokumentRad(dok: d); SlettDokumentKnapp(dok: d) } }   // gk-mote-1-24
                        Button("Legg til vedlegg eller egen info", systemImage: "paperclip") { velgFil = true }
                            .buttonStyle(.borderless)
                    }
                    HStack(spacing: 10) {
                        SakOpptaksknapp(sak: sak, aapne: aapneOpptak)
                        Button("Spør om saken", systemImage: "sparkles", action: spor).buttonStyle(.bordered)
                    }
                }
                .frame(width: 360, alignment: .leading)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Magasin.indigo.opacity(0.05), in: .rect(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(Magasin.indigo.opacity(0.45), lineWidth: 1.5))
        .onAppear {
            // Det som venter på lagring, lagres før feltet fylles – ellers kom den forrige teksten tilbake (ko-mote-21)
            store.lagreNa("sak-\(sak.id)")
            notater = store.sak(sak.id)?.mine_notater ?? sak.mine_notater
        }
        .folgServer(sak.mine_notater, tekst: $notater, nokkel: Store.fletteNokkel("mote_saker", sak.id, "mine_notater"))
        .onChange(of: notater) { _, ny in
            let s = sak
            store.lagreSnart("sak-\(s.id)") { [store] in
                guard ny != store.sak(s.id)?.mine_notater else { return }
                store.oppdaterSak(s, ["mine_notater": ny])
            }
        }
        // Samme «Legg til dokument» som i saken (Dokumentopplasting.swift)
        .leggTilDokument($velgFil, moteId: sak.mote_id, sakId: sak.id)
    }
}

/// Standpunktknappene (samme på det store kortet og i den åpne saken)
struct StandpunktKnapper: View {
    @Environment(Store.self) private var store
    let sak: Sak
    let hjelp: () -> Void
    private var valgt: Standpunkt? { sak.mitt_standpunkt.flatMap(Standpunkt.init(rawValue:)) }
    var body: some View {
        HStack(spacing: 8) {
            ForEach(Standpunkt.allCases) { s in
                Button { store.settStandpunkt(sak, valgt == s ? nil : s) } label: {
                    Text(s.kort)
                        .padding(.horizontal, 14).padding(.vertical, 6)
                        .foregroundStyle(valgt == s ? Color.white : Color.primary)
                        .background(valgt == s ? AnyShapeStyle(Magasin.indigo) : AnyShapeStyle(Color.primary.opacity(0.06)), in: .capsule)
                        .overlay(Capsule().strokeBorder(Color.primary.opacity(valgt == s ? 0 : 0.15)))
                        .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .help(valgt == s ? "Fjern standpunktet" : s.navn)
            }
            Button(action: hjelp) {
                Label("Hjelp meg ta stilling", systemImage: "sparkles")
                    .padding(.horizontal, 14).padding(.vertical, 6)
                    .foregroundStyle(.white)
                    .background(Magasin.indigo, in: .capsule)
                    .contentShape(.capsule)
            }
            .buttonStyle(.plain)
        }
        .font(.callout)
        .sensoryFeedback(.selection, trigger: sak.mitt_standpunkt)
    }
}
#endif

#if os(macOS)
/// Den røde stripa øverst mens opptaket går: klokke, «Vi er her», hvem som snakker, taletjenesten og Stopp
struct OpptakStripe: View {
    let mote: Mote
    let saker: [Sak]
    @State private var nyttNavn = ""
    @State private var visNyttNavn = false
    @State private var bekreftStopp = false
    private var o: OpptakStore { OpptakStore.shared }
    private var sisteSak: String? {
        o.aktivt?.notes.last(where: { $0.erSak }).map { String($0.text.dropFirst(4)) }
    }

    /// Bare saksnummeret i stripa (hele tittelen står i menyen); saker uten nummer med tittelen
    private var viErHerTekst: String {
        guard let t = sisteSak else { return "Vi er her: velg sak" }
        if let nr = saker.compactMap(\.nr).first(where: { t.hasPrefix($0 + ": ") }) { return "Vi er her: Sak \(nr)" }
        return "Vi er her: \(t)"
    }

    var body: some View {
        HStack(spacing: 12) {
            Label(Opptak.tid(o.sekunder), systemImage: "record.circle.fill")
                .font(.title2.monospacedDigit().weight(.semibold))
                .symbolEffect(.pulse, isActive: true)
            Menu {
                ForEach(saker) { s in
                    Button((s.nr.map { "Sak \($0): " } ?? "") + s.tittel) { o.viErHer(s) }
                }
            } label: {
                // Ikke KnappEtikett (alltid én linje): teksten må kunne brytes
                HStack(spacing: 6) {
                    Image(systemName: "mappin.and.ellipse")
                    Text(viErHerTekst).fixedSize(horizontal: false, vertical: true)
                }
                .frame(minHeight: 22)
            }
            // Ikke fixedSize: en lang tittel skjøv klokka og «Stopp opptaket» utenfor vinduet
            .menuStyle(.button).buttonStyle(.bordered).tint(.white)
            Menu {
                ForEach(o.aktivt?.talere ?? [], id: \.self) { n in
                    Button(n) { o.velgTaler(n) }
                }
                if o.taler != nil { Button("Ingen bestemt snakker") { o.velgTaler(nil) } }
                Divider()
                Button("Legg til navn", systemImage: "person.badge.plus") { nyttNavn = ""; visNyttNavn = true }
            } label: {
                KnappEtikett(tekst: o.taler.map { "\($0) snakker" } ?? "Hvem snakker", symbol: "person.wave.2", hoyde: 22)
            }
            .menuStyle(.button).buttonStyle(.bordered).tint(.white).fixedSize()
            Spacer(minLength: 8)
            Menu {
                Picker("Ferdig tekst", selection: Binding(get: { o.tjeneste }, set: { o.tjeneste = $0 })) {
                    ForEach(Taletjeneste.allCases) { Text($0.navn).tag($0) }
                }
                .pickerStyle(.inline)
            } label: {
                Text("Live: Apple · Ferdig: \(o.tjeneste.kort)")
            }
            .menuStyle(.button).buttonStyle(.borderless).foregroundStyle(.white.opacity(0.9)).fixedSize()
            // Samme bekreftelse som på opptaksskjermen (gk-mote-1-08)
            Button { bekreftStopp = true } label: {
                Label("Stopp opptaket", systemImage: "stop.fill")
                    .padding(.horizontal, 14).padding(.vertical, 6)
                    .foregroundStyle(Color.red)
                    .background(.white, in: .capsule)
            }
            .buttonStyle(.plain)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 36).padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(red: 0.64, green: 0.18, blue: 0.18))
        .confirmationDialog("Stoppe opptaket?", isPresented: $bekreftStopp, titleVisibility: .visible) {
            Button("Stopp opptaket", role: .destructive) { o.stopp() }
        } message: {
            Text("Du kan fortsette opptaket senere.")
        }
        .alert("Hvem snakker?", isPresented: $visNyttNavn) {
            TextField("Navn", text: $nyttNavn)
            Button("Legg til \(nyttNavn.isEmpty ? "navnet" : nyttNavn)") { o.leggTilTaler(nyttNavn) }
            Button("Avbryt", role: .cancel) {}
        }
    }
}

/// Det som sies nå (ferdig tekst og live-tekst) og notatfeltet, rett under stripa
struct OpptakNaa: View {
    let moteId: String
    let aapneOpptak: (OpptakLenke) -> Void
    @State private var notat = ""
    @FocusState private var skriver: Bool
    private var o: OpptakStore { OpptakStore.shared }

    var body: some View {
        let linjer = (o.aktivt?.linjer ?? []).filter { $0.art == .tale || $0.art == .notat || $0.art == .vakt }.suffix(3)
        HStack(alignment: .top, spacing: 28) {
            VStack(alignment: .leading, spacing: 10) {
                Text("DET SOM SIES NÅ").font(Magasin.liten.weight(.semibold)).tracking(1).foregroundStyle(.secondary)
                if linjer.isEmpty && !o.live.harTekst {
                    Text("Teksten kommer her mens folk snakker.").foregroundStyle(.secondary)
                }
                ForEach(Array(linjer)) { l in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(Opptak.tid(l.t)).font(Magasin.liten.monospacedDigit()).foregroundStyle(.secondary)
                        if l.art == .notat {
                            Label(l.tekst, systemImage: "note.text").foregroundStyle(.orange)
                        } else {
                            Text(l.tekst).font(Magasin.serif(16)).lineLimit(6).textSelection(.enabled)
                        }
                    }
                }
                ForEach(o.live.biter.suffix(2)) { b in
                    Text(b.tekst).font(Magasin.serif(16)).italic().foregroundStyle(.secondary).lineLimit(4)
                }
                if !o.live.naa.isEmpty {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Label("Live", systemImage: "waveform").font(Magasin.liten.weight(.semibold)).foregroundStyle(.green)
                            .symbolEffect(.variableColor.iterative, isActive: true)
                        Text(o.live.naa).font(Magasin.serif(16)).italic().foregroundStyle(.secondary).lineLimit(4)
                    }
                }
                if let p = o.live.problem { Text(p).font(.callout).foregroundStyle(.orange) }
                // Feilen står i banneret øverst (OpptakStore.feil, gk-mote-1-02)
                Button("Hele transkripsjonen", systemImage: "text.alignleft") {
                    aapneOpptak(OpptakLenke(moteId: moteId, opptakId: o.aktivt?.id))
                }
                .buttonStyle(.borderless)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(alignment: .leading, spacing: 6) {
                Text("MITT NOTAT · havner ved det som sies nå").font(Magasin.liten.weight(.semibold)).tracking(1).foregroundStyle(.secondary)
                TextField("Skriv og trykk Enter", text: $notat, axis: .vertical)
                    .lineLimit(3...8)
                    .textFieldStyle(.plain)
                    .focused($skriver)
                    .onSubmit { o.leggTilNotat(notat); notat = ""; skriver = true }
                    // Feltet forsvinner når opptaket stoppes: ta med det som står der
                    .onDisappear { o.leggTilNotat(notat); notat = "" }
                    .padding(12)
                    .background(Color.primary.opacity(0.05), in: .rect(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.primary.opacity(0.12)))
            }
            .frame(width: 340)
        }
        .padding(20)
        .background(Color.red.opacity(0.05), in: .rect(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Color.red.opacity(0.25)))
    }
}
#endif
