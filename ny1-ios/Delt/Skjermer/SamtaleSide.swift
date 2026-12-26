import Felles
import SwiftUI

struct SamtaleSide: View {
    @Bindable var ramme: Ramme
    private var motor: Motor { ramme.motor }
    @FocusState private var fokus: Bool
    @State private var pos = ScrollPosition(idType: Int.self)
    @State private var vedBunn = true
    @State private var satt = false
    @State private var viser: Vedlegg?
    @State private var bredde: CGFloat = 0

    private var s: Samtale? { motor.apen }
    private var svarer: Bool { s != nil && motor.svarer == s?.id }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 18) {
                Toppmeldinger(motor: motor)
                if let s {
                    ForEach(s.meldinger.indices, id: \.self) { i in
                        MeldingVisning(ramme: ramme, melding: s.meldinger[i], nr: i, siste: i == s.meldinger.count - 1, bred: bredde > 640) { viser = $0 }.id(i)
                    }
                }
            }
            .scrollTargetLayout()
            .padding(.horizontal, 16).padding(.vertical, 8)
            .frame(maxWidth: bredde > 640 ? 1100 : .infinity).frame(maxWidth: .infinity)
        }
        .scrollPosition($pos, anchor: .top)
        .scrollDismissesKeyboard(.interactively)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { bredde = $0 }
        .onScrollGeometryChange(for: Bool.self) { g in g.contentOffset.y + g.containerSize.height >= g.contentSize.height + g.contentInsets.bottom - 40 } action: { _, b in
            guard satt else { return }
            vedBunn = b
            if b { motor.rullet(max(0, (s?.meldinger.count ?? 1) - 1), bunn: true) }
        }
        .onScrollTargetVisibilityChange(idType: Int.self, threshold: 0.05) { ider in
            if satt, !vedBunn, let f = ider.min() { motor.rullet(f, bunn: false) }
        }
        .onChange(of: s?.id, initial: true) { rullTilbake() }
        .onChange(of: s?.meldinger) { if vedBunn { pos.scrollTo(edge: .bottom) } }
        .safeAreaBar(edge: .bottom) { Skrivefelt(ramme: ramme, fokus: $fokus).frame(maxWidth: 1100) }
        .overlay(alignment: .bottomTrailing) { if !vedBunn { ned } }
        .navigationTitle(s?.tittel ?? "Samtale").tittelInline()
        .navigationSubtitle(motor.mottaker.map { m in m.fart.map { "\(m.navn), \(Norsk.tall($0)) ordbiter/sek" } ?? Modellstatus.tekst(m) } ?? "")
        .toolbar { verktoy }
        .sheet(isPresented: Binding(get: { viser != nil }, set: { if !$0 { viser = nil } })) { if let v = viser { VedleggArk(vedlegg: v) } }
        .dropDestination(for: URL.self) { u, _ in ramme.leggVed(u); return true }
        .sensoryFeedback(.success, trigger: motor.ferdige)
    }

    private func rullTilbake() {
        satt = false
        let r = s.flatMap { motor.valg.rull[$0.id] }
        if let r, !r.bunn { vedBunn = false; pos.scrollTo(id: r.melding, anchor: .top) } else { vedBunn = true; pos.scrollTo(edge: .bottom) }
        Task { try? await Task.sleep(for: .milliseconds(400)); satt = true }
    }
    private var ned: some View {
        Button { withAnimation { pos.scrollTo(edge: .bottom) } } label: { Image(systemName: "arrow.down").frame(width: 40, height: 40).background(.regularMaterial, in: Circle()) }
            .buttonStyle(.plain).foregroundStyle(.tint).padding(16).accessibilityLabel("Til bunnen")
    }

    @ToolbarContentBuilder private var verktoy: some ToolbarContent {
        if svarer {
            ToolbarItem(placement: .soyleTopp) { Button("Stopp svaret", systemImage: "stop.fill") { motor.stopp() }.keyboardShortcut(.escape, modifiers: []) }
        }
        ToolbarItemGroup(placement: .soyleTopp) {
            if let s, !s.meldinger.isEmpty { ShareLink(item: s.somTekst) { Label("Del", systemImage: "square.and.arrow.up") } }
            Button("Modeller", systemImage: "square.stack.3d.up") { ramme.trykkModeller() }
        }
        SnakkKnapp(ramme: ramme)
    }
}

struct SnakkKnapp: ToolbarContent {
    let ramme: Ramme
    var body: some ToolbarContent {
        #if os(iOS)
        ToolbarSpacer(.flexible, placement: .bottomBar)
        #endif
        ToolbarItem(placement: .soyleBunn) {
            Button("Snakk sammen", systemImage: "waveform") { ramme.gaaTil(.snakk) }.buttonStyle(.borderedProminent)
        }
    }
}

extension Ramme {
    func trykkModeller() {
        #if os(iOS)
        gaaTil(.modeller)
        #else
        visModeller.toggle()
        #endif
    }
}

extension Samtale {
    var somTekst: String {
        ([tittel] + meldinger.map { m in
            switch m.rolle {
            case .svar: m.varianter.map { "\($0.navn):\n\($0.tekst)" }.joined(separator: "\n\n")
            case .lyd: "Lydopptak:\n" + m.tekst
            default: "Jeg:\n" + ([m.tekst] + m.vedlegg.map { "[\($0.navn)]" }).filter { !$0.isEmpty }.joined(separator: "\n")
            }
        }).joined(separator: "\n\n")
    }
}

struct MeldingVisning: View {
    let ramme: Ramme
    let melding: Melding
    let nr: Int
    let siste: Bool
    /// Plass til to svar side om side (indre skjerm og Mac)
    let bred: Bool
    let vis: (Vedlegg) -> Void

    var body: some View {
        switch melding.rolle {
        case .bruker: bruker
        case .lyd:
            VStack(alignment: .leading, spacing: 6) {
                Label(melding.navn ?? "Lydopptak", systemImage: "waveform").font(.subheadline.weight(.semibold)).foregroundStyle(.tint)
                Text(melding.tekst).textSelection(.enabled)
                Liten("Kopier", "doc.on.doc") { Utklipp.kopier(melding.tekst); ramme.boble = Boble(tekst: "Kopiert") }
            }
        case .svar:
            if bred, melding.varianter.count > 1 {
                HStack(alignment: .top, spacing: 20) { ForEach(melding.varianter.indices, id: \.self) { i in svar(i).frame(maxWidth: .infinity, alignment: .leading) } }
            } else {
                VStack(alignment: .leading, spacing: 20) { ForEach(melding.varianter.indices, id: \.self) { i in svar(i) } }.frame(maxWidth: 760, alignment: .leading)
            }
        case .ukjent: EmptyView()
        }
    }
    private var bruker: some View {
        VStack(alignment: .trailing, spacing: 6) {
            ForEach(melding.vedlegg.indices, id: \.self) { i in Button { vis(melding.vedlegg[i]) } label: { Vedleggsbrikke(vedlegg: melding.vedlegg[i]) }.buttonStyle(.plain) }
            if !melding.tekst.isEmpty {
                Text(melding.tekst).textSelection(.enabled).padding(.horizontal, 14).padding(.vertical, 9)
                    .background(Color.accentColor.opacity(0.16), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .contextMenu { Button("Kopier", systemImage: "doc.on.doc") { Utklipp.kopier(melding.tekst) } }
            }
        }
        .padding(.leading, 36).frame(maxWidth: .infinity, alignment: .trailing)
    }
    private func svar(_ i: Int) -> some View {
        SvarVisning(ramme: ramme, variant: melding.varianter[i], nr: nr, siste: siste && i == melding.varianter.count - 1, flere: melding.varianter.count > 1, brukt: melding.varianter.map(\.modell))
    }
}

struct SvarVisning: View {
    let ramme: Ramme
    let variant: Variant
    let nr: Int
    let siste: Bool
    let flere: Bool
    let brukt: [String]
    private var motor: Motor { ramme.motor }
    @State private var tanker = false
    @Environment(\.accessibilityReduceMotion) private var rolig
    @State private var glimt = false
    private var nokkel: String { "\(motor.apen?.id ?? "")/\(nr)/\(variant.modell)" }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                if variant.pagaar { Ring(framdrift: motor.tilstand?.lastet(variant.modell)?.framdrift).frame(width: 16, height: 16) }
                else { Image(systemName: "sparkle").font(.caption).foregroundStyle(.tint).symbolEffect(.bounce, value: glimt) }
                Text(variant.navn).font(.subheadline.weight(.semibold))
                if let f = variant.fart, !variant.pagaar { Text("\(Norsk.tall(f)) ordbiter/sek").font(.footnote).foregroundStyle(.secondary) }
            }
            if let h = variant.hvorfor { Text(h).font(.subheadline).foregroundStyle(.secondary) }
            else if variant.pagaar, variant.tekst.isEmpty { Text(variant.tanker.isEmpty ? "Leser spørsmålet" : "Tenker").font(.subheadline).foregroundStyle(.secondary) }
            if !variant.tanker.isEmpty {
                DisclosureGroup("Slik tenkte den", isExpanded: $tanker) { Text(variant.tanker).font(.footnote).foregroundStyle(.secondary).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) }.font(.footnote)
            }
            if !variant.tekst.isEmpty { Markdown(tekst: variant.tekst).equatable() }
            if variant.fullt { Text("Svaret stoppet fordi modellen ikke husker mer. Velg lengre tekst under Modeller.").font(.footnote).foregroundStyle(.orange) }
            if variant.status == .stoppet { Text("Stoppet").font(.footnote).foregroundStyle(.secondary) }
            if variant.status == .feil { feil }
            if !variant.pagaar { knapper }
        }
        .onChange(of: variant.status) { _, n in if n == .ferdig, !rolig { glimt.toggle() } }
    }
    private var feil: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(variant.feiltekst ?? "Svaret stoppet.").font(.subheadline)
            Text("Feilkode \(variant.feilkode ?? "UKJENT")").font(.caption).foregroundStyle(.secondary)
        }
        .padding(10).background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
    /// Modellene som kan svare på det samme: de som er lastet først, så de som får plass
    private var andre: [(id: String, navn: String)] {
        let l = motor.lastetTekst.filter { $0.erKlar && !brukt.contains($0.id) }.map { (id: $0.id, navn: $0.navn) }
        return l + motor.forslag(bilder: false).filter { !brukt.contains($0.id) }.map { (id: $0.id, navn: $0.navn) }
    }
    private var knapper: some View {
        Flyt {
            if siste, variant.status == .feil || variant.status == .stoppet { Liten("Prøv igjen", "arrow.clockwise") { motor.svarIgjen() } }
            if motor.koblet, motor.svarer == nil, let a = andre.first {
                Liten("Prøv \(a.navn)", "arrow.triangle.branch") { motor.prov(a.id, paa: nr) }
                    .contextMenu { ForEach(andre, id: \.id) { m in Button("Prøv \(m.navn)") { motor.prov(m.id, paa: nr) } } }
            }
            if !variant.tekst.isEmpty {
                if ramme.opplesing.leser == nokkel { Liten("Stopp", "speaker.slash") { ramme.opplesing.stopp() } }
                else { Liten("Les opp", "speaker.wave.2") { ramme.opplesing.les(variant.tekst, som: nokkel) } }
                Liten("Kopier", "doc.on.doc") { Utklipp.kopier(variant.tekst); ramme.boble = Boble(tekst: "Kopiert") }
            }
            Liten("Ny gren", "arrow.branch") { motor.nyGren(fra: nr); ramme.boble = Boble(tekst: "Ny samtale herfra. Den gamle er som før.") }
        }
    }
}
