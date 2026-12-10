#if os(macOS)
import SwiftUI

// Møtesiden «Magasin» på Mac (Tor 10.12.2026, skisse A1): stor indigo topp med datoen i serif,
// sammendraget som ingress, saker der du må ta stilling som store kort med knappene rett på kortet,
// rutinesaker som små grå kort. Møtelista skjules når et møte er åpent («Alle møter» / ⌘[ tilbake).
// iPhone og artefakten får en tilpasset utgave i neste runde (Tor 10.12.2026).

enum Magasin {
    /// Mørk indigo til toppen (#3C3489), lik i lys og mørk modus
    static let blekk = Color(red: 0.235, green: 0.204, blue: 0.537)
    static let indigo = Color(red: 0.325, green: 0.290, blue: 0.718)
    static func serif(_ storrelse: CGFloat, _ vekt: Font.Weight = .regular) -> Font {
        .system(size: storrelse, weight: vekt, design: .serif)
    }
}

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
        return store.moter.filter { $0.organ == mote.organ && $0.id != mote.id && ($0.startDato ?? .distantFuture) < start }
            .max { ($0.startDato ?? .distantPast) < ($1.startDato ?? .distantPast) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                topp
                VStack(alignment: .leading, spacing: 28) {
                    ingress
                    // Mens møtet pågår (eller når det finnes hovedpunkter) står notatene før sakene (Tor 10.12.2026)
                    if notaterForst { MoteNotater(moteId: mote.id) }
                    sakene
                    OpptakListe(d: d, aapne: aapneOpptak)
                    if !notaterForst { MoteNotater(moteId: mote.id) }
                    dokumentliste
                }
                .padding(.horizontal, 36)
                .padding(.vertical, 28)
                .frame(maxWidth: 1100, alignment: .leading)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color(nsColor: .textBackgroundColor))
        .ignoresSafeArea(edges: .top)
        .sheet(item: Binding(get: { hjelpSak.map { SakLenke(id: $0) } }, set: { hjelpSak = $0?.id })) { l in
            KIArk(moteId: mote.id, sakId: l.id, tittel: store.sak(l.id)?.tittel ?? "Ta stilling", forslag: [],
                  startSporsmal: "Hjelp meg å ta stilling til denne saken: argumenter for og mot, kostnader, sammenheng med tidligere vedtak, hva jeg bør spørre om, og et forslag til standpunkt.")
                .environment(store)
                .frame(minWidth: 560, minHeight: 600)
        }
    }

    // MARK: Toppen

    private var topp: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .lastTextBaseline, spacing: 22) {
                if let s = mote.startDato {
                    Text(s.formatted(.dateTime.day()))
                        .font(Magasin.serif(84))
                        .monospacedDigit()
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text(overlinje)
                        .font(.caption.weight(.semibold)).tracking(1.4)
                        .opacity(0.8)
                    Text(mote.tittel)
                        .font(Magasin.serif(34, .medium))
                        .lineLimit(2).minimumScaleFactor(0.6)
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
        .padding(.top, 64)   // under verktøylinja
        .padding(.bottom, 30)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Magasin.blekk)
    }

    private var overlinje: String {
        let dag = mote.startDato.map { d in
            let f = DateFormatter(); f.locale = Locale(identifier: "nb_NO"); f.dateFormat = "EEEE d. MMMM"
            return f.string(from: d)
        } ?? "Uten dato"
        return "\(dag) · \(mote.organKort)".uppercased()
    }

    /// «17:00 · om 3 t 15 min», «17:00 · i morgen», «Avholdt 3. nov.»
    private var tidTekst: String {
        guard let s = mote.startDato else { return "Uten tid" }
        let k = DateFormatter(); k.dateFormat = "HH:mm"
        let kl = k.string(from: s)
        if mote.pagar() { return "Startet \(kl)" }
        let igjen = s.timeIntervalSinceNow
        if igjen > 0 && Calendar.current.isDateInToday(s) {
            let t = Int(igjen) / 3600, m = (Int(igjen) % 3600) / 60
            return "\(kl) · om " + (t > 0 ? "\(t) t \(m) min" : "\(m) min")
        }
        if igjen > 0 {
            let r = Dato.relativ(s)
            return r.isEmpty ? "\(kl) · \(Dato.kort(s))" : "\(kl) · \(r.lowercased())"
        }
        return "Var \(Dato.kort(s)) kl. \(kl)"
    }

    private func brikke(_ tekst: String, _ symbol: String) -> some View {
        Label(tekst, systemImage: symbol)
            .font(.callout)
            .lineLimit(1)
            .padding(.horizontal, 12).padding(.vertical, 6)
            .background(.white.opacity(0.16), in: .capsule)
    }

    private var opptaksknapp: some View {
        let o = OpptakStore.shared
        let aktiv = o.erAktivt(forMote: mote.id)
        return Button {
            aapneOpptak(OpptakLenke(moteId: mote.id, opptakId: aktiv ? o.aktivt?.id : nil, sakId: aktiv ? o.aktivt?.sak_id : nil))
        } label: {
            Label(aktiv ? "Opptak pågår · \(Opptak.tid(o.sekunder))" : "Ta opp møtet", systemImage: aktiv ? "waveform" : "mic.fill")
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
                } else {
                    Text("Ingen sammendrag ennå.").font(Magasin.serif(19)).foregroundStyle(.secondary)
                }
                if let f = forrige {
                    Button {
                        NotificationCenter.default.post(name: .apneMote, object: f.id)
                    } label: {
                        (Text("Forrige møte \(Dato.kort(f.startDato)): ").bold()
                         + Text(f.sammendrag ?? f.tittel)
                         + Text("  Åpne forrige møte").foregroundColor(Magasin.indigo))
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
            Text(ferdig ? "KLAR TIL MØTET" : "DU MÅ TA STILLING").font(.caption.weight(.semibold)).tracking(1)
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
            ForEach(store_kort) { s in
                StortSakskort(sak: s, klokke: klokke[s.id], aapne: { aapneSak(s.id) }, hjelp: { hjelpSak = s.id })
            }
            if !smaa_kort.isEmpty {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 210), spacing: 12)], alignment: .leading, spacing: 12) {
                    ForEach(smaa_kort) { s in
                        LiteSakskort(sak: s, klokke: klokke[s.id], dokumenter: antallDok(s)) { aapneSak(s.id) }
                    }
                }
            }
            if !d.saker.isEmpty { SkrivSaksliste(moteId: mote.id, harSaker: true) }
        }
    }

    private var notaterForst: Bool { mote.pagar() || mote.notat_punkter?.punkter.isEmpty == false }

    @ViewBuilder private var dokumentliste: some View {
        let dok = store.dokumenter[mote.id] ?? []
        if !dok.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("Dokumenter").font(Magasin.serif(22, .medium))
                ForEach(dok) { DokumentRad(dok: $0) }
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
                .foregroundStyle(Magasin.indigo)
                .frame(width: 64, alignment: .leading)
                .lineLimit(1).minimumScaleFactor(0.5)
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
                .padding(.top, 6)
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
        .sensoryFeedback(.selection, trigger: sak.mitt_standpunkt)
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
                    if let klokke { Text(klokke).font(.caption).foregroundStyle(.secondary).monospacedDigit() }
                    if !sak.lest && sak.status == "endret" { Merke(tekst: "Endret", farge: .orange) }
                    if !sak.lest && sak.status == "ny" { Merke(tekst: "Ny", farge: .blue) }
                }
                Text(sak.tittel).font(.body.weight(.medium)).lineLimit(3).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Label(undertekst, systemImage: sak.vedtatt ? "checkmark.circle" : (dokumenter > 0 ? "doc" : "arrow.up.forward"))
                    .font(.caption).foregroundStyle(sak.vedtatt ? Color.green : Color.secondary)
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
