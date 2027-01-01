import Felles
import SwiftUI

struct SamtaleSide: View {
    @Bindable var ramme: Ramme
    private var motor: Motor { ramme.motor }
    @FocusState private var fokus: Bool
    @State private var pos = ScrollPosition(idType: Int.self)
    /// Vil han følge bunnen? Bare hans egen rulling (og pilknappen) endrer det, aldri tastatur, nytt innhold eller appbytte
    @State private var vedBunn = true
    @Environment(\.scenePhase) private var fase
    @State private var satt = false
    @State private var viser: Vedlegg?
    @State private var visStatus = false
    @State private var bredde: CGFloat = 0
    /// Synlig høyde over skrivefeltet, og høyden på det siste spørsmålet. Sammen gir de plassen under svaret.
    @State private var hoyde: CGFloat = 0
    @State private var spmHoyde: CGFloat = 0
    /// Er det tekst nedenfor kanten? Styrer pilknappen
    @State private var mer = false
    /// Tallene bak pilknappen. Ikke @State: de endres for hvert bilde i rullingen
    @State private var kant = Kant()
    private final class Kant { var innhold: CGFloat = 0; var felt: CGFloat = 0; var topp: CGFloat = 0 }
    #if os(iOS)
    private let spmTilTopps = true
    /// Luft under siste tekst, så den ikke ligger klint mot skrivefeltet og kan rulles forbi (Tor 1.1.2027)
    private let luft: CGFloat = 96
    #else
    private let spmTilTopps = false
    private let luft: CGFloat = 0
    #endif

    private var s: Samtale? { motor.apen }
    private var svarer: Bool { motor.svarer(s?.id) }

    // Delt i tre, ellers gir Swift opp å typesjekke uttrykket (prøvebygget 30.12.2026)
    private var rulle: some View {
        ScrollView {
            // Margen ligger i hver rad, ikke rundt lista: rullingen legger raden helt inntil kanten når den hopper til en melding
            // Ikke Lazy: gjettede høyder fikk lista til å hoppe når han kom tilbake til appen
            VStack(alignment: .leading, spacing: 18) {
                Toppmeldinger(motor: motor).modifier(Radmarg(bred: bredde > 560))
                if let k = ramme.snakk, s == nil, k.vises.isEmpty { Text("Si noe, så svarer modellen høyt. Snakk i vei for å avbryte.").foregroundStyle(.secondary).modifier(Radmarg(bred: bredde > 560)) }
                if let s {
                    ForEach(s.meldinger.indices, id: \.self) { i in rad(s, i) }
                    ForEach(motor.kodejobber(s.id)) { Jobbkort(jobb: $0).modifier(Radmarg(bred: bredde > 560)) }
                    if !motor.kodejobber(s.id).isEmpty { Color.clear.frame(height: 0).modifier(Tekstslutt(aktiv: true, meld: tekstSlutter)).padding(.bottom, luft) }
                }
                if let k = ramme.snakk, !k.vises.isEmpty { Sagt(tekst: k.vises).modifier(Radmarg(bred: bredde > 560)).modifier(Tekstslutt(aktiv: true, meld: tekstSlutter)).padding(.bottom, luft).id(s?.meldinger.count ?? 0) }
            }
            .scrollTargetLayout()
            .padding(.vertical, 8)
        }
        // Toppen av det synlige, under tittelen
        .onGeometryChange(for: CGFloat.self) { max($0.frame(in: .global).minY, $0.safeAreaInsets.top).rounded() } action: { kant.topp = $0; maalKant() }
        .scrollPosition($pos, anchor: .top)
        .scrollDismissesKeyboard(.interactively)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { bredde = $0 }
        .onScrollPhaseChange { gammel, ny, c in
            guard satt else { return }
            if ny == .interacting { vedBunn = false }
            else if ny == .idle, gammel == .interacting || gammel == .decelerating {
                vedBunn = spmTilTopps ? !mer : c.geometry.contentSize.height - c.geometry.visibleRect.maxY < 60
                if vedBunn { motor.rullet(max(0, (s?.meldinger.count ?? 1) - 1), bunn: true) }
            }
        }
        .onScrollTargetVisibilityChange(idType: Int.self, threshold: 0.05) { ider in
            if satt, !vedBunn, let f = ider.min(), f < s?.meldinger.count ?? 0 { motor.rullet(f, bunn: false) }
        }
        // Innholdet eller skrivefeltet endret høyde: systemet holder bunnen (eller stedet han leser). Aldri rull selv når høyden
        // endres: rullingen endrer høyden igjen, og appen ble stående i ring til iOS stoppet den (krasj 27.12.2026).
        .defaultScrollAnchor(vedBunn && !spmTilTopps ? .bottom : .top, for: .sizeChanges)
        #if os(macOS)
        // Tastaturet eller feltet nederst tok plass: hold siste linje synlig. Rulling endrer aldri disse tallene, så dette går ikke i ring.
        .onScrollGeometryChange(for: CGFloat.self) { ($0.containerSize.height - $0.contentInsets.top - $0.contentInsets.bottom).rounded() } action: { _, ny in hoyde = ny; if vedBunn { tilBunnen() } }
        #endif
    }

    /// Alt måles på skjermen. Regnet ut av rullingens høyder og marger sto pilen framme også helt nederst, og plassen under
    /// svaret ble for liten til at spørsmålet nådde toppen (Tor 1.1.2027). Rulling endrer verken felt eller topp, så dette går
    /// ikke i ring.
    private func maalKant() {
        guard kant.felt > 0 else { return }
        let nyMer = kant.innhold - kant.felt > 12
        if nyMer != mer { mer = nyMer }
        #if os(iOS)
        // Tastaturet eller feltet nederst tok plass: hold siste linje synlig
        let ny = max(0, (kant.felt - kant.topp).rounded())
        if ny != hoyde { hoyde = ny; if vedBunn { tilBunnen() } }
        #endif
    }
    private func tekstSlutter(_ y: CGFloat) { kant.innhold = y; maalKant() }

    /// Én melding. Køen står rett under den siste, innenfor plassen som er satt av til svaret, så den synes.
    private func rad(_ s: Samtale, _ i: Int) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            MeldingVisning(ramme: ramme, melding: s.meldinger[i], nr: i, siste: i == s.meldinger.count - 1, bred: bredde > 560) { viser = $0 }.modifier(Radmarg(bred: bredde > 560))
            if i == s.meldinger.count - 1 { KoListe(ramme: ramme, samtale: s.id) { viser = $0 }.modifier(Radmarg(bred: bredde > 560)) }
        }
        // Pilen gjelder teksten, ikke lufta under. Kodejobbkort kommer etter radene og måles for seg.
        .modifier(Tekstslutt(aktiv: i == s.meldinger.count - 1 && motor.kodejobber(s.id).isEmpty, meld: tekstSlutter))
        .padding(.bottom, i == s.meldinger.count - 1 && motor.kodejobber(s.id).isEmpty ? luft : 0)
        .modifier(Toppplass(erSpm: i == sisteSpm, minst: plass(under: i), spmHoyde: $spmHoyde)).id(i)
    }

    private var antallIKo: Int { s.flatMap { motor.ko[$0.id]?.count } ?? 0 }
    private var sisteSpm: Int? { spmTilTopps ? s?.meldinger.lastIndex { $0.rolle == .bruker || $0.rolle == .lyd } : nil }
    /// Svaret etter det siste spørsmålet får minst resten av skjermen, så spørsmålet kan ligge øverst. 26 = avstand og marg.
    private func plass(under i: Int) -> CGFloat? {
        guard let spm = sisteSpm, let m = s?.meldinger, i == m.count - 1, i == spm + 1 else { return nil }
        return max(0, hoyde - spmHoyde - 26)
    }
    /// Spørsmålet rulles øverst, som i Claude. Svaret skrives under uten at siden flytter seg.
    private func spmOverst() {
        guard let spm = sisteSpm else { return }
        vedBunn = false
        Task {
            try? await Task.sleep(for: .milliseconds(60))
            withAnimation { pos.scrollTo(id: spm, anchor: .top) }
            // Tastaturet legges ned når han sender, og plassen endres underveis: legg spørsmålet øverst igjen når det er nede
            try? await Task.sleep(for: .milliseconds(450))
            if !vedBunn { withAnimation { pos.scrollTo(id: spm, anchor: .top) } }
        }
    }

    /// Det han nettopp la i kø, skal synes
    private var medKo: some View {
        rulle.onChange(of: antallIKo) { gammel, ny in if satt, ny > gammel { vedBunn = true; tilBunnen() } }
    }

    private var fulgt: some View {
        medKo
        .onChange(of: fase) { _, ny in if ny == .active, vedBunn { tilBunnen() } }
        .onChange(of: s?.id, initial: true) { rullTilbake() }
        // Ny melding: på iPhone går spørsmålet til toppen, ellers følger den bunnen
        .onChange(of: s?.meldinger.count ?? 0) { gammel, ny in
            // Et sammendrag er ikke et spørsmål. Det som kom fra køen av seg selv, flytter ikke den som har rullet opp for å lese.
            if satt, ny > gammel, s?.meldinger.last?.rolle != .hentet, motor.fraKoen == nil || motor.fraKoen != s?.id {
                if spmTilTopps { spmOverst(); return }
                vedBunn = true
            }
            if vedBunn { tilBunnen() }
        }
        // Svaret vokser mens det skrives. Teksten styrer rullingen, ikke høyden (se over).
        .onChange(of: ramme.snakk?.vises) { if vedBunn { tilBunnen() } }
        .onChange(of: ramme.skrivStraks) { fokus = true }
        // Skal han skrive, vises det siste over tastaturet, også når han hadde rullet opp. Linja over holder det der.
        .onChange(of: fokus) { _, paa in if paa { vedBunn = true; tilBunnen() } }
        .onChange(of: svarlengde) { if !spmTilTopps, vedBunn, svarer { tilBunnen() } }
        // Trykk utenfor tastaturet legger det ned. Står før skrivefeltet, så trykk der ikke teller.
        .simultaneousGesture(TapGesture().onEnded { fokus = false })
    }

    var body: some View {
        fulgt
        .overlay(alignment: .bottomTrailing) { if spmTilTopps ? mer && s?.meldinger.isEmpty == false : !vedBunn { ned } }
        .safeAreaBar(edge: .bottom) {
            VStack(spacing: 0) {
                if let n = motor.nettforespoersel { NettKort(foresporsel: n) { ja, omfang in Task { await motor.svarNett(n, godkjent: ja, omfang: omfang) } }.id(n.id) }
                if let s, s.erPrivat { Privatmerke(nett: motor.tilstand?.harNett == true && !s.nettAv) }
                if let k = ramme.snakk { Snakkefelt(ramme: ramme, snakk: k) } else {
                    RyddLinje(ramme: ramme)
                    Skrivefelt(ramme: ramme, fokus: $fokus)
                }
            }
            .frame(maxWidth: 1100)
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY.rounded() } action: { kant.felt = $0; maalKant() }
        }
        .safeAreaBar(edge: .top) { if let i = motor.ink { Inklinje(ramme: ramme, ink: i) } }
        .fastTopp()
        .feilOverst(motor)
        .modifier(Samtaletittel(motor: motor, tittel: tittel, undertittel: undertittel) { visStatus = true })
        .toolbar { verktoy }
        .task(id: motor.ink.map { motor.svarer($0.id) } == true) {
            // PC-en kan be om lov til å lese en side midt i svaret
            guard let i = motor.ink else { return }
            while motor.svarer(i.id), !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2))
                await motor.friskTilstand()
            }
        }
        .sheet(isPresented: $visStatus) { Statusark(motor: motor) }
        .sheet(isPresented: Binding(get: { viser != nil }, set: { if !$0 { viser = nil } })) { if let v = viser { VedleggArk(vedlegg: v) } }
        .dropDestination(for: URL.self) { u, _ in ramme.leggVed(u); return true }
        .sensoryFeedback(.success, trigger: motor.ferdige)
    }

    // Hele ord, så systemet aldri kutter med prikker
    private var tittel: String { motor.ink != nil ? "Inkognito" : s.map { Samtale.lagTittel($0.tittel, maks: 24) } ?? "Samtale" }
    private var undertittel: String { motor.bildemodell.map { "\($0.navn) lager bilder" } ?? motor.mottaker.map { m in m.fart.map { "\(m.navn), \(Norsk.tall($0)) ordbiter/sek" } ?? Modellstatus.tekst(m) } ?? "" }

    private var svarlengde: Int {
        guard let m = s?.meldinger.last else { return 0 }
        var n = m.tekst.utf8.count
        for v in m.varianter { n += v.tekst.utf8.count }
        return n
    }
    /// Til siste melding, ikke til «kanten»: kanten kunne havne forbi teksten når tastaturet kom opp, og skjermen ble tom
    private func tilBunnen() {
        let n = (s?.meldinger.count ?? 0) + (ramme.snakk?.vises.isEmpty == false ? 1 : 0)
        guard n > 0 else { return }
        pos.scrollTo(id: n - 1, anchor: .bottom)
    }

    private func rullTilbake() {
        satt = false
        let r = s.flatMap { motor.valg.rull[$0.id] }
        if let r, !r.bunn { vedBunn = false; pos.scrollTo(id: r.melding, anchor: .top) } else { vedBunn = true; tilBunnen() }
        Task { try? await Task.sleep(for: .milliseconds(400)); satt = true }
    }
    private var ned: some View {
        Button { vedBunn = true; withAnimation { tilBunnen() } } label: { Image(systemName: "arrow.down").frame(width: 40, height: 40).background(.regularMaterial, in: Circle()) }
            .buttonStyle(.plain).foregroundStyle(.tint).padding(16).accessibilityLabel("Til bunnen")
    }

    @ToolbarContentBuilder private var verktoy: some ToolbarContent {
        if svarer {
            ToolbarItem(placement: .soyleTopp) { Button("Stopp svaret", systemImage: "stop.fill") { motor.stopp() }.keyboardShortcut(.escape, modifiers: []) }
        }
        if let k = ramme.snakk { Snakkeverktoy(ramme: ramme, snakk: k) } else { vanlige }
    }
    @ToolbarContentBuilder private var vanlige: some ToolbarContent {
        ToolbarItemGroup(placement: .soyleTopp) {
            if motor.ink == nil, let s, !s.meldinger.isEmpty {
                Menu {
                    ShareLink(item: s.somTekst) { Label("Som tekst", systemImage: "text.alignleft") }
                    let pdf = SamtalePDF(tittel: s.tittel, tekst: s.somTekst)
                    ShareLink(item: pdf, preview: SharePreview(pdf.filnavn)) { Label("Som PDF", systemImage: "doc.richtext") }
                } label: { Label("Del", systemImage: "square.and.arrow.up") }
            }
            Button("Modeller", systemImage: "square.stack.3d.up") { ramme.trykkModeller() }
        }
        if motor.ink == nil { SnakkKnapp(ramme: ramme) }
    }
}

/// Tittelen med de to statusikonene til høyre. Egen del, så Swift klarer å lese skjermen.
private struct Samtaletittel: ViewModifier {
    let motor: Motor
    let tittel: String
    let undertittel: String
    let vis: () -> Void

    func body(content: Content) -> some View {
        #if os(macOS)
        content.navigationTitle(tittel).navigationSubtitle(undertittel)
            .toolbar { ToolbarItem(placement: .primaryAction) { if motor.mottaker != nil { Statusikoner(motor: motor, vis: vis) } } }
        #else
        // Egen tittellinje, så ikonene får plass til høyre for tittelen
        content.navigationTitle(tittel).tittelInline()
            .toolbar { ToolbarItem(placement: .principal) { linje } }
        #endif
    }
    private var linje: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 0) {
                overskrift
                if let m = motor.mottaker { under(m.navn) }
            }
            Spacer(minLength: 0)
            if motor.mottaker != nil { Statusikoner(motor: motor, vis: vis) }
        }
        .frame(maxWidth: .infinity)
    }
    private var overskrift: some View {
        ViewThatFits(in: .horizontal) {
            Text(tittel).font(.headline).fixedSize()
            Text(tittel).font(.footnote.weight(.semibold))
        }
    }
    private func under(_ navn: String) -> some View {
        ViewThatFits(in: .horizontal) {
            Text(undertittel).fixedSize()
            Text(navn).fixedSize()
            Text(navn)
        }
        .font(.caption).foregroundStyle(.secondary)
    }
}

/// Øverst i en inkognito-samtale: når den slettes, og de to valgene
private struct Inklinje: View {
    let ramme: Ramme
    let ink: Inkhode
    @State private var spor = false
    private var motor: Motor { ramme.motor }
    var body: some View {
        HStack(spacing: 8) {
            Label {
                Text(motor.inkErLagret ? "Lagret på PC-en" : ink.slettes.map { "Slettes kl. \(Klokke.tid($0))" } ?? "Lagres ikke").fixedSize(horizontal: false, vertical: true)
            } icon: { Image(systemName: "eyeglasses") }
                .font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity, alignment: .leading)
            if motor.apen?.meldinger.isEmpty == false, !motor.inkErLagret { Liten("Lagre", "square.and.arrow.down") { motor.lagreInk() }.disabled(motor.svarer(ink.id) || !motor.koblet) }
            Liten("Slett nå", "trash") { spor = true }
                .confirmationDialog("", isPresented: $spor, titleVisibility: .hidden) {
                    Button(ink.lagret ? "Slett samtalen her, behold den lagrede" : "Slett inkognito-samtalen for godt", role: .destructive) { motor.slettInk(ink.id) }
                }
        }
        .padding(.horizontal, 16).padding(.vertical, 6).frame(maxWidth: .infinity).background(.background)
    }
}

/// Måler det siste spørsmålet og gir svaret under nok høyde til at spørsmålet kan ligge øverst
private struct Toppplass: ViewModifier {
    let erSpm: Bool
    let minst: CGFloat?
    @Binding var spmHoyde: CGFloat
    func body(content: Content) -> some View {
        content.frame(minHeight: minst, alignment: .top)
            .onGeometryChange(for: CGFloat.self) { erSpm ? $0.size.height.rounded() : -1 } action: { if $0 >= 0 { spmHoyde = $0 } }
    }
}

/// Melder hvor på skjermen teksten slutter, bare for det som ligger sist
private struct Tekstslutt: ViewModifier {
    let aktiv: Bool
    let meld: (CGFloat) -> Void
    func body(content: Content) -> some View {
        content.onGeometryChange(for: CGFloat.self) { aktiv ? $0.frame(in: .global).maxY.rounded() : -.infinity } action: { if $0.isFinite { meld($0) } }
    }
}

private struct Radmarg: ViewModifier {
    let bred: Bool
    func body(content: Content) -> some View {
        content.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).frame(maxWidth: bred ? 1132 : .infinity).frame(maxWidth: .infinity)
    }
}

/// En usensurert modell vil lese en nettside. Hele adressen vises før han svarer (Tor 1.1.2027, skisse).
private struct NettKort: View {
    let foresporsel: Nettforespoersel
    let svar: (Bool, String?) -> Void
    @State private var hoyde: CGFloat = 20

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Modellen vil lese", systemImage: "globe").font(.subheadline.weight(.semibold))
            ScrollView {
                Text(adresse).font(.footnote).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { hoyde = $0 }
            }
            .frame(height: min(hoyde, 120)).scrollBounceBehavior(.basedOnSize).scrollIndicatorsFlash(onAppear: true)
            HStack(spacing: 10) {
                Button { svar(true, nil) } label: { Text("Les siden").frame(maxWidth: .infinity) }.buttonStyle(.borderedProminent)
                Button { svar(false, nil) } label: { Text("Ikke les").frame(maxWidth: .infinity) }.buttonStyle(.bordered)
            }
            .controlSize(.large)
            if let d = foresporsel.domene {
                Divider()
                Text("Alt på \(Text(d).bold())").font(.footnote).foregroundStyle(.secondary)
                HStack(spacing: 10) {
                    Button { svar(true, "chat") } label: { KnappEtikett(tekst: "Denne chatten", symbol: "bubble.left", fyll: true) }
                    Button { svar(true, "alltid") } label: { KnappEtikett(tekst: "Alltid", symbol: "infinity", fyll: true) }
                }
                .buttonStyle(.bordered).controlSize(.large)
            } else if foresporsel.lang == true {
                Text("Lang adresse, så den spør likevel").font(.footnote).foregroundStyle(.secondary)
            }
        }
        .padding(12)
        .background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .padding(.horizontal, 12).padding(.top, 8)
    }
    private var adresse: AttributedString {
        let d = foresporsel.deler
        var foran = AttributedString(d.foran), vert = AttributedString(d.vert), bak = AttributedString(d.bak)
        foran.foregroundColor = .secondary; bak.foregroundColor = .secondary
        vert.font = .footnote.bold()
        return foran + vert + bak
    }
}

/// Samtalen har lest noe privat. Tjenesten setter merket, og det går aldri av.
private struct Privatmerke: View {
    let nett: Bool
    var body: some View {
        Flyt(mellom: 12) {
            Label("Privat, blir på PC-en", systemImage: "lock.fill")
            if nett { Label("Bare trygge sider", systemImage: "globe") }
        }
        .font(.caption.weight(.medium)).foregroundStyle(.tint).padding(.horizontal, 20).padding(.top, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct SnakkKnapp: ToolbarContent {
    let ramme: Ramme
    var body: some ToolbarContent {
        #if os(iOS)
        ToolbarSpacer(.flexible, placement: .bottomBar)
        #endif
        ToolbarItem(placement: .soyleBunn) {
            Button("Snakk sammen", systemImage: "waveform") { ramme.snakkSammen() }.buttonStyle(.borderedProminent)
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
            case .hentet: (m.erRydd ? "Sammendrag:\n" : "Fra «\(m.tema)»:\n") + m.tekst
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
                Symbolknapp("Kopier", "doc.on.doc") { Utklipp.kopier(melding.tekst); ramme.boble = Boble(tekst: "Kopiert") }.padding(.vertical, -7).padding(.leading, -12)
            }
        case .svar:
            if bred, melding.varianter.count > 1 {
                HStack(alignment: .top, spacing: 20) { ForEach(melding.varianter.indices, id: \.self) { i in svar(i).frame(maxWidth: .infinity, alignment: .leading) } }
            } else {
                VStack(alignment: .leading, spacing: 20) { ForEach(melding.varianter.indices, id: \.self) { i in svar(i) } }.frame(maxWidth: 760, alignment: .leading)
            }
        case .hentet:
            DisclosureGroup { Text(melding.tekst).font(.subheadline).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 6) } label: {
                Label(melding.erRydd ? "Ryddet. Modellen fortsetter fra et sammendrag" : "Hentet fra «\(melding.tema)»", systemImage: melding.erRydd ? "arrow.triangle.2.circlepath" : "tray.and.arrow.down").font(.subheadline.weight(.semibold))
            }
            .padding(12).background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        case .ukjent: EmptyView()
        }
    }
    private var bruker: some View {
        VStack(alignment: .trailing, spacing: 6) {
            ForEach(melding.vedlegg.indices, id: \.self) { i in Button { vis(melding.vedlegg[i]) } label: { Vedleggsbrikke(vedlegg: melding.vedlegg[i]) }.buttonStyle(.plain) }
            if Innliming.forLang(melding.tekst) {
                // Samme brikke som vedlegg: en så lang tekst i en boble får Mac-en til å stå fast
                Button { vis(Innliming.vedlegg(melding.tekst)) } label: { Vedleggsbrikke(vedlegg: Innliming.vedlegg(melding.tekst)) }.buttonStyle(.plain)
                    .contextMenu { Button("Kopier", systemImage: "doc.on.doc") { Utklipp.kopier(melding.tekst, bareHer: ramme.motor.ink != nil) } }
            } else if !melding.tekst.isEmpty {
                Text(melding.tekst).textSelection(.enabled).padding(.horizontal, 14).padding(.vertical, 9)
                    .background(Color.accentColor.opacity(0.16), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .contextMenu { Button("Kopier", systemImage: "doc.on.doc") { Utklipp.kopier(melding.tekst, bareHer: ramme.motor.ink != nil) } }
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
    /// Setningen som leses høyt nå, i «Snakk sammen» eller fra høyttalerknappen
    private var leses: String? { siste ? ramme.snakk?.setning ?? (ramme.opplesing.leser == nokkel ? ramme.opplesing.setning : nil) : ramme.opplesing.leser == nokkel ? ramme.opplesing.setning : nil }
    private var nokkel: String { "\(motor.apen?.id ?? "")/\(nr)/\(variant.modell)" }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                if variant.pagaar { Ring(framdrift: variant.framdrift ?? motor.tilstand?.lastet(variant.modell)?.framdrift).frame(width: 16, height: 16) }
                else { Image(systemName: "sparkle").font(.caption).foregroundStyle(.tint).symbolEffect(.bounce, value: glimt) }
                Text(variant.navn).font(.subheadline.weight(.semibold))
                if leses != nil { Label("Leser høyt", systemImage: "speaker.wave.2").font(.footnote).foregroundStyle(.tint) }
                if let f = variant.fart, !variant.pagaar { Text("\(Norsk.tall(f)) ordbiter/sek").font(.footnote).foregroundStyle(.secondary) }
            }
            if !variant.pagaar, !variant.steg.isEmpty { Steglinje(steg: variant.steg) }
            if let h = variant.hvorfor { Text(h).font(.subheadline).foregroundStyle(.secondary) }
            else if variant.pagaar, variant.tekst.isEmpty { Text(variant.tanker.isEmpty ? "Leser spørsmålet" : "Tenker").font(.subheadline).foregroundStyle(.secondary) }
            if !variant.tanker.isEmpty {
                DisclosureGroup("Slik tenkte den", isExpanded: $tanker) { Text(variant.tanker).font(.footnote).foregroundStyle(.secondary).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) }.font(.footnote)
            }
            if !variant.tekst.isEmpty { Markdown(tekst: variant.tekst, merk: leses).equatable() }
            if let b = variant.bilde {
                Bildesvar(ramme: ramme, id: b, privat: motor.ink != nil, ny: motor.koblet && !motor.svarer(motor.apen?.id) ? { motor.nyttBilde(nr, modell: variant.modell) } : nil)
            }
            if variant.kuttet > 0 { Text("Starten er ikke med i dette svaret. " + (variant.kuttet == 1 ? "Den eldste meldingen fikk ikke plass." : "De \(variant.kuttet) eldste meldingene fikk ikke plass.")).font(.footnote).foregroundStyle(.orange) }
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
        let l = motor.lastetTekst.filter { $0.erKlar && (motor.ink != nil ? !$0.mac || $0.inkognito : !motor.usensurert($0.id)) && !brukt.contains($0.id) }.map { (id: $0.id, navn: $0.navn) }
        return l + motor.forslag(bilder: false).filter { !brukt.contains($0.id) }.map { (id: $0.id, navn: $0.navn) }
    }
    /// Én lav rad med symboler. Svaret er det viktige.
    private var knapper: some View {
        VStack(alignment: .leading, spacing: 6) {
            if siste, variant.status == .feil || variant.status == .stoppet { Liten("Prøv igjen", "arrow.clockwise") { motor.svarIgjen() } }
            HStack(spacing: 0) {
                if !variant.tekst.isEmpty {
                    Symbolknapp("Kopier", "doc.on.doc") { Utklipp.kopier(variant.tekst, bareHer: motor.ink != nil); ramme.boble = Boble(tekst: "Kopiert") }
                    if ramme.opplesing.leser == nokkel { Symbolknapp("Stopp opplesingen", "speaker.slash") { ramme.opplesing.stopp() } }
                    else { Symbolknapp("Les opp", "speaker.wave.2") { ramme.opplesing.les(variant.tekst, som: nokkel) } }
                }
                if motor.ink == nil { Symbolknapp("Ny gren", "arrow.triangle.branch") { motor.nyGren(fra: nr); ramme.boble = Boble(tekst: "Dette er en kopi") } }
                if motor.koblet, variant.bilde == nil, motor.tilstand?.modell(variant.modell)?.type != .bilde, !motor.svarer(motor.apen?.id), !andre.isEmpty {
                    Menu { ForEach(andre, id: \.id) { m in Button("Prøv \(m.navn)") { motor.prov(m.id, paa: nr) } } } label: { SymbolEtikett(navn: "Prøv en annen modell", symbol: "arrow.left.arrow.right") }
                        .menuStyle(.button).buttonStyle(.borderless).menuIndicator(.hidden).help("Prøv en annen modell")
                }
            }
            .padding(.vertical, -7).padding(.leading, -12)   // symbolene står på linje med teksten
        }
    }
}

/// Fremdriften for en kodejobb, nederst i samtalen som bestilte den: ett strekstykke per steg, og det siste som skjedde
private struct Jobbkort: View {
    let jobb: Kodejobb
    @State private var apen = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(jobb.navn)
                Spacer(minLength: 8)
                tidsbruk.monospacedDigit().foregroundStyle(.secondary)
            }
            // Et stykke fylles helt når steget er gjort. Det som pågår, er svakt farget og fylles etter planen til Muse.
            HStack(spacing: 6) {
                ForEach(0..<max(jobb.av, 1), id: \.self) { i in
                    let paagaar = i == jobb.steg && jobb.arbeider
                    Capsule().fill(i < jobb.steg ? Color.orange : paagaar ? Color.orange.opacity(0.35) : Color.secondary.opacity(0.2))
                        .overlay(alignment: .leading) {
                            if paagaar, let andel = jobb.andel, andel > 0 {
                                GeometryReader { g in Capsule().fill(Color.orange).frame(width: g.size.width * min(andel, 1)) }
                            }
                        }
                        .frame(height: 4)
                }
            }
            .accessibilityElement()
            .accessibilityLabel("Steg \(jobb.steg) av \(jobb.av)")
            if let siste = jobb.milepaler.last {
                Button { withAnimation { apen.toggle() } } label: {
                    HStack(spacing: 8) {
                        if jobb.arbeider { ProgressView().controlSize(.small) }
                        Text(siste.tekst).multilineTextAlignment(.leading)
                        Image(systemName: apen ? "chevron.down" : "chevron.right").font(.footnote)
                    }
                    .foregroundStyle(.secondary)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            if apen {
                ForEach(jobb.milepaler.indices, id: \.self) { i in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(jobb.milepaler[i].tekst).frame(maxWidth: .infinity, alignment: .leading)
                        if let d = dato(jobb.milepaler[i].tid) { Text(d, format: .dateTime.hour().minute()).foregroundStyle(.secondary) }
                    }
                    .font(.footnote)
                }
            }
        }
        .frame(maxWidth: 760, alignment: .leading)
    }
    private func dato(_ t: String) -> Date? { try? Date(t, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)) }

    /// Teller mens Muse jobber, deretter hvor lang tid det tok
    @ViewBuilder private var tidsbruk: some View {
        if let start = dato(jobb.startet) {
            if jobb.arbeider {
                Text(start, style: .timer)
            } else if let slutt = jobb.milepaler.last.flatMap({ dato($0.tid) }), slutt > start {
                Text(Duration.seconds(slutt.timeIntervalSince(start)), format: .units(allowed: [.hours, .minutes], width: .narrow))
            }
        }
    }
}
