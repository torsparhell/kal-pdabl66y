import SwiftUI

/// Lenke til opptaket for et møte (nil = opptak uten møte)
struct OpptakLenke: Hashable {
    let moteId: String?
    var opptakId: String? = nil
    var sakId: String? = nil
    /// Tidspunktet i opptaket transkripsjonen skal åpne på (fra det korte referatet i saken, Tor 9.12.2026)
    var tid: Double? = nil
}

/// Klokka for opptaket som pågår. Egen visning, så bare teksten tegnes på nytt hvert sekund – ikke hele
/// møteskjermen rundt (feiljakt gk-mote-12).
struct OpptakKlokke: View {
    var foran = ""
    var body: some View { Text(foran + Opptak.tid(OpptakStore.shared.sekunder)) }
}

/// Den store klokka øverst i opptaket: egen visning, så resten av lista ikke regnes ut hvert sekund (gk-mote-1-05)
private struct OpptakStorKlokke: View {
    var body: some View {
        let o = OpptakStore.shared
        Text(Opptak.tid(o.naa)).font(.largeTitle.monospacedDigit().bold())
            .foregroundStyle(o.tarOpp ? .orange : .primary)   // oransje som «Opptak pågår» (feiljakt 2026-12-22-fe-mote-5)
    }
}

/// Opptak og referat for ett møte (2.12.2026, Referat flyttet inn i Møter).
/// Søylen: «Stopp» øverst (krever bekreftelse, ikke der tommelen hviler), «Ta opp»/«Notat» nederst.
struct OpptakView: View {
    @Environment(Store.self) private var store
    let moteId: String?
    var opptakId: String? = nil
    var sakId: String? = nil
    /// Åpner transkripsjonen på dette tidspunktet (sekunder) og markerer linja
    var tid: Double? = nil
    private var o: OpptakStore { OpptakStore.shared }
    @State private var markert: String?
    @State private var notat = ""
    @State private var nyTalerNavn = ""
    @State private var visNyTaler = false
    @State private var bekreftStopp = false
    @State private var visNokkel = false
    #if os(macOS)
    @Environment(\.openSettings) private var openSettings
    #endif
    @State private var visSaker = false
    @Environment(\.dynamicTypeSize) private var skriftstorrelse
    @FocusState private var skriver: Bool
    @FocusState private var skriverNavn: Bool
    /// Opptaket velges bare første gang skjermen vises – etter fanebytte står valget Tor har gjort
    @State private var forsteVisning = true
    @State private var vedBunnen = false

    /// Går et opptak, er det det som vises – også når skjermen ble åpnet fra et annet møte. Da må tittel og
    /// «Vi er her»-sakene høre til møtet som tas opp, ellers havner merker fra feil møte i opptaket (feiljakt b29-05).
    private var visMoteId: String? { o.tarOpp ? o.aktivt?.mote_id : moteId }
    private var mote: Mote? { visMoteId.flatMap { store.mote($0) } }
    private var saker: [Sak] { visMoteId.map { store.saker[$0] ?? [] } ?? [] }
    private var opptak: Opptak? { o.aktivt }
    #if os(macOS)
    static let enhet = "Macen"
    #else
    static let enhet = "telefonen"
    #endif
    private var andre: [Opptak] {
        (moteId.map { o.opptak(forMote: $0) } ?? o.utenMote).filter { $0.id != opptak?.id }
    }

    private var langTittel: LangTittel {
        LangTittel(tittel: mote?.tittel ?? ((opptak?.title ?? "").isEmpty ? "Opptak" : opptak!.title),
                   stor: skriftstorrelse.isAccessibilitySize)
    }

    var body: some View {
        bodyLag1
    }

    // body er delt i biter så kompilatoren klarer den (15.12.2026) – rekkefølgen er den samme som før
    @ViewBuilder private var bodyKjerne: some View {
        ScrollViewReader { proxy in
        List {
            if langTittel.erLang { HelTittel(tittel: langTittel.tittel) }
            Section {
                HStack(alignment: .firstTextBaseline) {
                    OpptakStorKlokke()
                    Spacer()
                    Text(status).foregroundStyle(.secondary)
                }
                if visMoteId == nil, let a = opptak {
                    TextField("Navn på opptaket", text: Binding(get: { a.title }, set: { ny in
                        let en = UtenLinjeskift.enLinje(ny, foer: a.title)
                        // Ferdig-tasten: linjeskiftet forkastes, og tastaturet lukkes (etterkontroll 25.12.2026)
                        if ny.contains(where: \.isNewline) && en == a.title { skriverNavn = false }
                        o.settTittel(en)
                    }), axis: .vertical)
                        .focused($skriverNavn)
                        .submitLabel(.done)
                }
                // Feilen står i banneret øverst (gk-mote-1-02); her bare det som venter, med Prøv igjen
                if o.feil != nil && o.venter > 0 {
                    HStack {
                        Label("\(o.venter) \(o.venter == 1 ? "bit venter" : "biter venter") på tekst", systemImage: "clock.arrow.circlepath")
                            .font(.footnote).foregroundStyle(.secondary)
                        Spacer()
                        Button("Prøv igjen", systemImage: "arrow.clockwise") { o.provIgjen() }.font(.footnote)
                    }
                }
            }

            // Hvem som gjør lyden om til tekst, tydelig øverst (Tor 10.12.2026)
            Section {
                LabeledContent {
                    if let p = o.live.problem {
                        Text(p).foregroundStyle(.orange)
                    } else {
                        Text(o.live.aktiv ? "Apple på \(Self.enhet) · skriver nå" : "Apple på \(Self.enhet), gratis")
                            .foregroundStyle(o.live.aktiv ? Color.green : Color.secondary)
                    }
                } label: {
                    Label("Live-tekst", systemImage: o.live.aktiv ? "waveform.badge.mic" : "waveform")
                }
                Picker(selection: Binding(get: { o.tjeneste }, set: { o.tjeneste = $0 })) {
                    ForEach(Taletjeneste.allCases) { Text($0.navn).tag($0) }
                } label: {
                    Label("Ferdig tekst", systemImage: "text.badge.checkmark")
                }
            } header: {
                Text("Tekst")
            } footer: {
                Text("Live-tekst mens folk snakker. Ferdig tekst fra \(o.tjeneste.kort) hvert 30. sekund.")
            }

            Section("Hvem snakker") {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        ForEach(opptak?.talere ?? [], id: \.self) { n in
                            Group {
                                if o.taler == n {
                                    Button(n) { o.velgTaler(nil) }.buttonStyle(.borderedProminent)
                                } else {
                                    Button(n) { o.velgTaler(n) }.buttonStyle(.bordered)
                                }
                            }
                            .contextMenu { Button("Fjern \(n)", systemImage: "person.badge.minus", role: .destructive) { o.fjernTaler(n) } }
                        }
                        Button("Legg til", systemImage: "person.badge.plus") { nyTalerNavn = ""; visNyTaler = true }
                            .buttonStyle(.bordered)
                    }
                    .padding(.vertical, 2)
                }
            }

            Section {
                TextField("Skriv notat", text: $notat, axis: .vertical)
                    .focused($skriver)
                    .lineLimit(1...6)
                    .submitLabel(.done)
                    .onSubmit(leggTilNotat)
            } header: {
                Text("Notat")
            } footer: {
                Text("Notatet får tidspunktet og havner ved det som ble sagt akkurat da.")
            }

            if !saker.isEmpty {
                Section {
                    DisclosureGroup("Vi er her – velg saken møtet er på", isExpanded: $visSaker) {
                        ForEach(saker) { s in
                            Button { o.viErHer(s); visSaker = false } label: {
                                HStack(alignment: .firstTextBaseline) {
                                    Text(s.nr ?? "").foregroundStyle(.tint).frame(minWidth: 28, alignment: .leading)
                                    Text(s.tittel).foregroundStyle(Color.primary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                    }
                }
            }

            // Samme oppdelte referat som på møtesiden (overskrifter, punkter) – ikke én grå tekstblokk (gk-mote-1-27, 1-20)
            if let r = opptak?.summary, !r.deler.isEmpty {
                Section("Referat") { HeleReferatet(referat: r).padding(.vertical, 6) }
            } else if let r = opptak?.summary?.somTekst, !r.isEmpty {
                Section("Referat") { Text(r).textSelection(.enabled) }
            }

            transkripsjonSeksjon

            andreOpptakSeksjon
        }
        .navigationTitle(langTittel.iLinja("Opptak"))
        .navigationSubtitle(o.tarOpp ? "Opptak pågår" : "Opptak og referat")
        .innebygdTittel()
        .scrollDismissesKeyboard(.interactively)
        // Følger med nederst mens det tas opp – bare når Tor alt er nederst (IOS-DESIGNREGLER pkt 5, gk-mote-1-06)
        .onScrollGeometryChange(for: Bool.self) { g in
            g.contentOffset.y + g.containerSize.height >= g.contentSize.height - 80
        } action: { _, ny in vedBunnen = ny }
        .onChange(of: (opptak?.segments.count ?? 0) + o.live.biter.count + o.live.naa.count / 40) { _, _ in
            guard o.tarOpp, vedBunnen else { return }
            withAnimation { proxy.scrollTo("transkripsjonBunn", anchor: .bottom) }
        }
        .onAppear { if forsteVisning { aapne() } }
        // Et notat som er skrevet, men ikke lagt til, skal ikke forsvinne ved Tilbake (tom tekst gjør ingenting)
        .onDisappear { leggTilNotat() }
        .task {
            await o.hent()
            if forsteVisning, !Task.isCancelled { aapne(); forsteVisning = false }
            gaaTilTid(proxy)
        }
        }
    }

    // Delt ut av bodyKjerne så kompilatoren klarer den (designsjekken: grense 150 linjer)
    @ViewBuilder private var transkripsjonSeksjon: some View {
        Section("Transkripsjon") {
            let linjer = opptak?.linjer ?? []
            if linjer.isEmpty {
                Text(o.tarOpp ? (o.live.harTekst ? "Live-teksten står under. Ferdig tekst kommer hvert halve minutt." : "Teksten kommer her mens folk snakker.") : "Trykk «Ta opp» nederst for å starte.")
                    .foregroundStyle(.secondary)
            }
            ForEach(linjer) { l in
                LinjeRad(linje: l)
                    .listRowBackground(markert == l.id ? Color.accentColor.opacity(0.15) : nil)
            }
            // Live-tekst fra Apple for det som ikke har fått ferdig tekst ennå
            if opptak?.id == o.aktivt?.id {
                ForEach(o.live.biter) { b in LiveRad(t: b.t, tekst: b.tekst, naa: false) }
                if !o.live.naa.isEmpty { LiveRad(t: nil, tekst: o.live.naa, naa: true) }
            }
            if o.venter > 0 && o.feil == nil {
                KIVenter(tekst: "Gjør om \(o.venter) \(o.venter == 1 ? "bit" : "biter") til tekst")
            }
            Color.clear.frame(height: 1).listRowBackground(Color.clear).id("transkripsjonBunn")
        }
    }

    @ViewBuilder private var andreOpptakSeksjon: some View {
        if !andre.isEmpty && !o.tarOpp {
            Section("Andre opptak") {
                ForEach(andre) { a in
                    HStack {
                        Button { o.velg(a) } label: {
                            VStack(alignment: .leading) {
                                Text(a.title.isEmpty ? "Opptak" : a.title)
                                Text(Dato.medTid(a.dato)).font(.subheadline).foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .buttonStyle(.plain)
                        // Synlig søppelbøtte som på dokumentradene (regel 7b, gk-mote-1-07) – samme sletting og angre-boble som sveipet
                        Button("Slett", systemImage: "trash") { o.slett(a, store: store) }
                            .labelStyle(.iconOnly).foregroundStyle(.secondary).buttonStyle(.borderless)
                    }
                    // Slettes med en gang, med Angre i boblen nederst (feiljakt gj-b29-09, Tor valgte B 12.12.2026)
                    .swipeActions { Button("Slett", systemImage: "trash", role: .destructive) { o.slett(a, store: store) } }
                }
            }
        }
    }

    private var bodyLag1: some View {
        bodyKjerne
        .refreshable { await o.hent() }
        .sensoryFeedback(.start, trigger: o.tarOpp) { _, ny in ny }
        .sensoryFeedback(.stop, trigger: o.tarOpp) { _, ny in !ny }
        .toolbar {
            #if os(iOS)
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Legg til") { leggTilNotat() }.bold()
            }
            #endif
            ToolbarItemGroup(placement: .oppe) {
                if o.tarOpp {
                    Button("Stopp", systemImage: "stop.circle") { bekreftStopp = true }.tint(.red)
                }
                Menu("Flere valg", systemImage: "ellipsis.circle") {
                    Toggle(isOn: Binding(get: { opptak?.vakt ?? false }, set: { o.settVakt($0) })) {
                        Label("Claude følger med", systemImage: "eye")
                    }
                    // Nøkkelen skrives i Innstillinger – samme side som tannhjulet / ⌘, (designgjennomgang 20.12.2026)
                    Button("OpenAI-nøkkel", systemImage: "key") { visInnstillinger() }
                    Divider()
                    Button(o.lagerReferat ? "Lager referat" : "Lag referat", systemImage: "text.badge.star") {
                        Task { await o.lagReferat(saker: saker, mote: mote) }
                    }
                    .disabled(o.lagerReferat || !(opptak?.harInnhold ?? false))
                    if let a = opptak, a.harInnhold {
                        ShareLink(item: delTekst(a)) { Label("Del referat og tekst", systemImage: "square.and.arrow.up") }
                    }
                    if !o.tarOpp {
                        Button("Nytt opptak", systemImage: "plus") { o.nytt(moteId: moteId, tittel: mote?.tittel ?? "") }
                    }
                }
            }
            ToolbarItemGroup(placement: .nede) {
                if o.tarOpp {
                    Button("Notat", systemImage: "square.and.pencil") { skriver = true }
                        .buttonStyle(.borderedProminent)
                } else {
                    Button((opptak?.harInnhold ?? false) ? "Fortsett opptak" : "Ta opp", systemImage: "record.circle") {
                        Task {
                            await o.start()
                            if let s = sakId.flatMap({ store.sak($0) }) { o.merkSak(s) }
                        }
                    }
                    .buttonStyle(.borderedProminent).tint(.red)
                }
            }
        }
        .confirmationDialog("Stoppe opptaket?", isPresented: $bekreftStopp, titleVisibility: .visible) {
            Button("Stopp opptaket", role: .destructive) { o.stopp() }
        } message: {
            Text("Du kan fortsette opptaket senere.")
        }
        .alert("Hvem snakker?", isPresented: $visNyTaler) {
            TextField("Navn", text: $nyTalerNavn)
            Button("Legg til \(nyTalerNavn.isEmpty ? "navnet" : nyTalerNavn)") { o.leggTilTaler(nyTalerNavn) }
            Button("Avbryt", role: .cancel) {}
        } message: {
            Text("Trykk på navnet når personen begynner å snakke.")
        }
        #if os(iOS)
        .sheet(isPresented: $visNokkel) { NavigationStack { Innstillinger() } }
        #endif
    }


    /// Innstillinger: arket på iPhone, innstillingsvinduet på Mac
    private func visInnstillinger() {
        #if os(macOS)
        openSettings()
        #else
        visNokkel = true
        #endif
    }

    /// Ruller transkripsjonen til linja som ble sagt ved `tid` (siste tekstlinje som starter før tidspunktet)
    private func gaaTilTid(_ proxy: ScrollViewProxy) {
        guard let tid, let linjer = opptak?.linjer.filter({ $0.art == .tale }), !linjer.isEmpty else { return }
        let l = linjer.last(where: { $0.t <= tid + 1 }) ?? linjer[0]
        markert = l.id
        withAnimation { proxy.scrollTo(l.id, anchor: .top) }
        Task {
            try? await Task.sleep(for: .seconds(4))
            withAnimation { if markert == l.id { markert = nil } }
        }
    }

    private func aapne() {
        let sak = sakId.flatMap { store.sak($0) }
        let tittel = sak.map { (mote?.tittel ?? "") + " – " + $0.tittel } ?? mote?.tittel ?? ""
        o.aapne(moteId: moteId, tittel: tittel, opptakId: opptakId, sak: sak)
    }

    private var status: String {
        if o.tarOpp { return o.venter > 0 ? "Tar opp · \(o.venter) venter" : "Tar opp" }
        return o.venter > 0 ? "\(o.venter) bit(er) venter" : "Klar"
    }

    private func leggTilNotat() {
        o.leggTilNotat(notat)
        notat = ""
    }

    private func delTekst(_ a: Opptak) -> String {
        var t = (mote?.tittel ?? a.title) + "\n\n"
        if let r = a.summary?.somTekst, !r.isEmpty { t += "REFERAT\n" + r + "\n\n" }
        return t + "TRANSKRIPSJON\n" + a.tekstForReferat
    }
}

/// Live-tekst fra Apple: grå og merket, så det er tydelig at den byttes ut med den ferdige teksten
private struct LiveRad: View {
    /// nil = det som sies akkurat nå: tiden leses her inne, så bare denne raden tegnes på nytt hvert sekund
    let t: Double?
    let tekst: String
    let naa: Bool
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text(Opptak.tid(t ?? OpptakStore.shared.sekunder)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                Label("Live", systemImage: "waveform")
                    .font(.caption2.weight(.semibold)).foregroundStyle(.green)
                    .symbolEffect(.variableColor.iterative, isActive: naa)
            }
            Text(tekst).foregroundStyle(.secondary).italic().textSelection(.enabled)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Live-tekst: \(tekst)")
    }
}

private struct LinjeRad: View {
    let linje: OpptakLinje
    var body: some View {
        switch linje.art {
        case .sak:
            Label(linje.tekst, systemImage: "mappin.and.ellipse").font(.headline).foregroundStyle(.tint)
        case .taler:
            Label("\(linje.tekst) snakker · \(Opptak.tid(linje.t))", systemImage: "person.wave.2")
                .font(.subheadline.bold()).foregroundStyle(.secondary)
        case .tale:
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(Opptak.tid(linje.t)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    // Hvilken tjeneste som skrev teksten (Tor 10.12.2026)
                    if let k = linje.kilde {
                        Text(k).font(.caption2.weight(.semibold)).foregroundStyle(.tint)
                            .padding(.horizontal, 6).padding(.vertical, 1)
                            .background(Color.accentColor.opacity(0.12), in: .capsule)
                    }
                }
                Text(linje.tekst).textSelection(.enabled)
            }
        case .vakt:
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(Opptak.tid(linje.t)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Claude").font(.caption.bold()).foregroundStyle(.orange)
                    Text(linje.tekst).textSelection(.enabled)
                }
                .padding(8)
                .background(.orange.opacity(0.12), in: .rect(cornerRadius: 8))
            }
            .accessibilityElement(children: .combine)
        case .notat, .sporsmal:
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(Opptak.tid(linje.t)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                Label(linje.tekst, systemImage: linje.art == .notat ? "note.text" : "questionmark.bubble")
                    .foregroundStyle(.orange)
            }
        }
    }
}

/// Det korte referatet av en sak (Tor 9.12.2026, skisse B): 3–5 punkter med tidspunkt.
/// Et trykk på tidspunktet åpner transkripsjonen der det ble sagt.
struct SakReferatPunkter: View {
    let referat: SakReferat
    let aapne: (Double) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let o = referat.overskrift, !o.isEmpty { Text(o).font(.subheadline.bold()) }
            ForEach(Array(referat.punkter.enumerated()), id: \.offset) { _, p in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Button(Opptak.tid(p.t)) { aapne(p.t) }
                        .font(.caption.monospacedDigit())
                        .buttonStyle(.borderless)
                        .accessibilityLabel("Åpne transkripsjonen ved \(Opptak.tid(p.t))")
                    Text(p.tekst).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}
