import SwiftUI
import UniformTypeIdentifiers

/// Ett møte: sammendrag, saksliste (med nytt/endret og standpunkt), dokumentene og Tors notater.
struct MoteView: View {
    @Environment(Store.self) private var store
    @Environment(\.openURL) private var openURL
    let moteId: String
    /// På Mac står sakslista (og opptakene) i menyen til venstre, så her vises bare resten av møtet
    var sakslisteIMenyen = false
    @State private var notater = ""
    @State private var visKI = false
    @State private var visProgram = false
    /// Sakene som er foldet ut på Mac (klikk på tittelen folder ut, ikke bare pila) (Tor 3.12.2026)
    @State private var utfoldet: Set<String> = []
    @State private var kiStart: String?
    @State private var velgFil = false
    @State private var skann = false
    @State private var visEndre = false
    #if os(iOS)
    @Environment(\.dismiss) private var lukkMotet
    /// Tidspunkt trykket i «Det som ble sagt»: åpner transkripsjonen der det ble sagt
    @State private var referatOpptak: OpptakLenke?
    #endif
    #if os(macOS)
    @State private var macOpptak: OpptakLenke?
    @State private var macSak: String?
    #endif
    @FocusState private var skriver: Bool
    /// Forslag 20.12.2026: Magasin også på iPhone (Innstillinger → Utseende)
    @AppStorage("moteIphoneMagasin") private var magasin = false

    private var mote: Mote? { store.mote(moteId) }
    private var saker: [Sak] { store.saker[moteId] ?? [] }
    private var dokumenter: [Dokument] { store.dokumenter[moteId] ?? [] }
    private var vedtakssaker: [Sak] { saker.filter { $0.skalVedtas && $0.status != "trukket" } }
    /// Forrige møte i samme organ (vises som egen post, med sammendraget).
    private var forrige: Mote? {
        guard let m = mote, let start = m.startDato, !m.organ.isEmpty else { return nil }
        return store.synlige.filter { $0.organ == m.organ && $0.id != m.id && ($0.startDato ?? .distantFuture) < start }
            .max { ($0.startDato ?? .distantPast) < ($1.startDato ?? .distantPast) }
    }
    private var utenStandpunkt: Int { vedtakssaker.filter { $0.mitt_standpunkt == nil }.count }

    var body: some View {
        bodyLag2
    }

    // body er delt i biter så kompilatoren klarer den (15.12.2026) – rekkefølgen er den samme som før
    @ViewBuilder private var bodyKjerne: some View {
        #if os(iOS)
        // Husker hvor langt ned i sakslista han var, også etter at iOS har kastet appen ut av minnet
        // (feiljakt 2026-12-22-yt-mote-3; Tor: «aldri bytt hvor på en side jeg ser når appen åpner»)
        ScrollViewReader { rulle in
            List {
                bodyDel1
                bodyDel2
            }
            .task(id: saker.isEmpty) {
                guard !rull.gjenopprettet else { return }
                // Kommer sakene først fra nettet etter at møtet er åpnet, kan han alt ha rullet selv:
                // da flyttes ingenting (Tor: «aldri bytt hvor på en side jeg ser»).
                guard !saker.isEmpty else { rull.komTom = true; return }
                if !rull.komTom, let id = Rullested.les(moteId), saker.contains(where: { $0.id == id }) {
                    // lista må være lagt ut før den kan rulles; går han ut igjen imens, rulles det ikke bak ryggen hans
                    do { try await Task.sleep(for: .milliseconds(120)) } catch { return }
                    rulle.scrollTo("sak-\(id)", anchor: .top)
                }
                rull.gjenopprettet = true
            }
        }
        #else
        List {
            bodyDel1
            bodyDel2
        }
        #endif
    }

    // Brukes bare på iPhone (på Mac blir `gjenopprettet` aldri satt, så ingenting skrives)
    /// Hvilke saksrader som er på skjermen nå. Vanlig klasse (ikke @Observable), så rulling ikke tegner møtet på nytt.
    private final class Rull { var synlige: Set<String> = []; var gjenopprettet = false; var komTom = false }
    @State private var rull = Rull()
    private func sakSynlig(_ id: String, _ synlig: Bool) {
        if synlig { rull.synlige.insert(id) } else { rull.synlige.remove(id) }
        guard rull.gjenopprettet, let overst = saker.first(where: { rull.synlige.contains($0.id) }) else { return }
        // Står første sak på skjermen, er han øverst: da huskes ingenting, og møtet åpner på toppen
        Rullested.skriv(moteId, overst.id == saker.first?.id ? nil : overst.id)
    }

    @ViewBuilder private var bodyDel1: some View {
        // Øverst bare én kompakt linje, så sakslista kommer rett under (Tor 12.12.2026: «poenget med møterappen er
        // sakslisten og notater i hver sak»). Sammendrag, forrige møte, notater og dokumenter står under sakslista.
        #if os(iOS)
        if magasin, let m = mote {
            Section {
                MagasinToppTelefon(mote: m, uten: utenStandpunkt, totalt: vedtakssaker.count,
                                   nye: saker.filter { !$0.lest && ($0.status == "ny" || $0.status == "endret") }.count)
                    .listRowInsets(EdgeInsets())
                if opptakPaagaar {
                    OpptakStripeTelefon(saker: saker) {
                        referatOpptak = OpptakLenke(moteId: moteId, opptakId: OpptakStore.shared.aktivt?.id)
                    }
                    .listRowInsets(EdgeInsets())
                }
            }
        }
        #endif
        if let m = mote, !erMagasin {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text(toppLinje(m)).font(.subheadline)
                        .foregroundStyle(m.erUtsatt ? AnyShapeStyle(.orange) : AnyShapeStyle(.primary))
                        .fixedSize(horizontal: false, vertical: true)
                    let nye = saker.filter { !$0.lest && ($0.status == "ny" || $0.status == "endret") }.count
                    if nye > 0 {
                        Label("\(nye) saker er nye eller endret siden sist", systemImage: "exclamationmark.circle")
                            .font(.footnote).foregroundStyle(.orange)
                    }
                }
            }
        }

        if !sakslisteIMenyen {
        // Et opptak som pågår står over sakslista; ellers står opptak og referat rett under den
        if opptakPaagaar { opptakSeksjon }

        // Sakslista med tidene fra programmet flettet inn: én liste per dag, med pauser og måltider imellom (Tor 3.12.2026)
        let fl = mote?.flettet(med: saker) ?? (dager: [], resten: saker)
        ForEach(fl.dager) { dag in
            Section {
                ForEach(dag.linjer) { l in flettRad(l) }
            } header: {
                Text(dag.tittel)
            }
        }

        if fl.dager.isEmpty || !fl.resten.isEmpty {
        Section {
            ForEach(fl.resten) { sak in
                sakMedOpptak(sak)
            }
            if saker.isEmpty && store.lasterMote.contains(moteId) {
                HStack { ProgressView(); Text("Henter sakslista …").foregroundStyle(.secondary) }
            } else if saker.isEmpty {
                // Skriv sakslista selv, Claude rydder den (Tor 10.12.2026)
                SkrivSaksliste(moteId: moteId)
            }
        } header: {
            Text(fl.dager.isEmpty ? "Saksliste" : "Saker uten tid i programmet")
        }
        }
        #if os(iOS)
        // «Det som ble sagt» rett under sakslista, som i Magasin på Mac (skisse 2026-12-12-gj-38, Ja 13.12.2026)
        detSomBleSagt
        #endif
        if !opptakPaagaar { opptakSeksjon }

        }

    }

    @ViewBuilder private var bodyDel2: some View {
        if let m = mote {
            if let s = m.sammendrag {
                Section("Sammendrag") { Text(s).textSelection(.enabled) }
            }
            if let f = forrige {
                Section {
                    NavigationLink(value: MoteLenke(id: f.id)) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(f.tittel).font(.headline)
                            Text(Dato.kort(f.startDato)).font(.subheadline).foregroundStyle(.secondary)
                            if let s = f.sammendrag {
                                Text(s).font(.subheadline).foregroundStyle(.secondary).lineLimit(5)
                            }
                        }
                    }
                } header: {
                    Text("Forrige møte i \(m.organKort)")
                }
            }
        }

        #if os(iOS)
        // Hovedpunkter fra notatene øverst, notatene dine sammenfoldet under – den samme visningen som Magasin
        // på Mac (skisse 2026-12-12-gj-38, Ja 13.12.2026). MoteNotater lagrer selv; `notater` følger serveren.
        Section { MoteNotater(moteId: moteId) }
        #else
        Section("Mine notater") {
            // Fet, kursiv og understrek (Tor 9.12.2026): NotatFelt har egne knapper og «Ferdig» over tastaturet
            NotatFelt("Notater til møtet …", tekst: $notater, minLinjer: 3)
                .onChange(of: notater) { _, ny in lagreNotat(ny) }
        }
        #endif

        Section("Dokumenter") {
            ForEach(dokumenter) { d in
                HStack { DokumentRad(dok: d); SlettDokumentKnapp(dok: d) }
                    .swipeActions(edge: .trailing) {
                        Button("Slett", systemImage: "trash", role: .destructive) { store.slett(d) }
                    }
                    // Høyreklikk på Mac / langt trykk: samme sletting med angre-boblen (funksjonsgjennomgang 12.12.2026)
                    .contextMenu {
                        Button("Slett dokumentet", systemImage: "trash", role: .destructive) { store.slett(d) }
                    }
            }
            if let u = mote?.kildeURL, dokumenter.isEmpty {
                Button("Åpne kilden", systemImage: "arrow.up.right.square") { openURL(u) }
            }
            Button("Legg til dokument", systemImage: "doc.badge.plus") { velgFil = true }
            #if os(iOS)
            if DokumentSkanner.kanSkanne {
                Button("Skann papir med kameraet", systemImage: "doc.viewfinder") { skann = true }
            }
            #endif
            if Dokumentopplasting.shared.lasterOpp(moteId) { HStack { ProgressView(); Text("Laster opp").foregroundStyle(.secondary) } }
        }
    }

    private var bodyLag1: some View {
        bodyKjerne
        .navigationTitle(mote?.tittel ?? "Møte")
        .navigationSubtitle(mote?.organ ?? "")
        .navigationDestination(for: String.self) { SakView(sakId: $0) }
        .navigationDestination(for: MoteLenke.self) { MoteView(moteId: $0.id) }
        .navigationDestination(for: OpptakLenke.self) { OpptakView(moteId: $0.moteId) }
        #if os(iOS)
        .navigationDestination(item: $referatOpptak) { l in
            OpptakView(moteId: l.moteId, opptakId: l.opptakId, sakId: l.sakId, tid: l.tid)
        }
        // Hovedpunktene lages når Tor går ut av møtesiden – ikke når notatraden bare rulles ut av lista (13.12.2026)
        .onDisappear { store.lagPunkterSnart(moteId, om: 2) }
        #endif
        .refreshable { await store.lastMote(moteId); await OpptakStore.shared.hent() }
        .scrollDismissesKeyboard(.interactively)
        .folgServer(mote?.mine_notater ?? "", tekst: $notater)
        .task(id: moteId) {
            // Det som ligger på enheten vises med en gang; nytt fra serveren kommer inn via .folgServer. Før sto feltet
            // tomt til nettkallene var ferdige, og det Tor skrev imens, erstattet hele notatet (gjennomgang 12.12.2026)
            notater = mote?.mine_notater ?? ""
            Task { await OpptakStore.shared.hent() }
            await store.lastMoteVedVisning(moteId)
        }
        .toolbar {
            #if os(iOS)
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Ferdig") { skriver = false }.bold()
            }
            #endif
            #if os(macOS)
            if !sakslisteIMenyen {
                ToolbarItem(placement: .primaryAction) { SakVisningMeny(moteId: moteId) }
            }
            #endif
            ToolbarItemGroup(placement: .oppe) {
                // Synlig i søylen, ikke gjemt i «Mer» (Tor 12.12.2026)
                Button("Endre program og saker", systemImage: "clock.arrow.2.circlepath") { visProgram = true }
                // Tre prikker, «Flere valg» – aldri teksten «Mer» (Tor 12.12.2026). Samme meny som i Magasin på Mac.
                MoteFlereValg(store: store, moteId: moteId, notat: notater) { visEndre = true }
            }
            ToolbarItemGroup(placement: .nede) {
                Button("Spør Claude", systemImage: "sparkles") { kiStart = nil; visKI = true }
                #if os(iOS)
                Menu("Legg til dokument", systemImage: "doc.badge.plus") {
                    if DokumentSkanner.kanSkanne {
                        Button("Skann papir", systemImage: "doc.viewfinder") { skann = true }
                    }
                    Button("Velg fil", systemImage: "folder") { velgFil = true }
                }
                #else
                Button("Legg til dokument", systemImage: "doc.badge.plus") { velgFil = true }
                #endif
            }
        }
        #if os(macOS)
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
        #endif
        .sheet(isPresented: $visProgram) {
            NavigationStack { ProgramRedigering(moteId: moteId) }.environment(store).feilbanner()
        }
    }

    private var bodyLag2: some View {
        bodyLag1
        // «Endre møtet» (skisse 7): samme ark som «Nytt møte», fylt ut
        .sheet(isPresented: $visEndre) { NyttMoteArk(endre: moteId).environment(store) }
        #if os(iOS)
        // Arkivert herfra: ut av møtet. Møtelista tar seg av det valgte møtet; dette gjelder når møtet er åpnet fra søk.
        .onReceive(NotificationCenter.default.publisher(for: .moteArkivert)) { n in
            if (n.object as? String) == moteId { lukkMotet() }
        }
        #endif
        .sheet(isPresented: $visKI) {
            KIArk(moteId: moteId, sakId: nil, tittel: "Spør om møtet", forslag: [
                "Hva er de viktigste sakene, og hva må jeg ta stilling til?",
                "Hva er nytt eller endret siden forrige utsending?",
                "Hva har vi vedtatt tidligere om sakene på dette møtet?",
                (mote?.erKommende == false && mote?.erUtsatt == false) ? "Oppsummer møtet og vedtakene" : "Lag en huskeliste til møtet",
            ], startSporsmal: kiStart).environment(store)
        }
        // Én felles «Legg til dokument» (Dokumentopplasting.swift): feil vises i banneret øverst, ikke som popup
        .leggTilDokument($velgFil, moteId: moteId)
        .sensoryFeedback(.selection, trigger: saker.map(\.mitt_standpunkt))
        #if os(iOS)
        // Skann sakspapirer på papir: PDF + tekst lest av på telefonen, så leser Claude dem inn som andre dokumenter.
        .fullScreenCover(isPresented: $skann) {
            DokumentSkanner { skanning in
                skann = false
                guard let skanning else { return }
                Task {
                    guard let r = await skanning.lagPDFogTekst() else { return }
                    Dokumentopplasting.shared.lastOpp([r.fil], store: store, moteId: moteId, rolle: "saksliste", tekst: r.tekst)
                }
            }
            .ignoresSafeArea()
        }
        #endif
        // Dra filer inn i møtet (Mac og iPad), som «Legg til dokument».
        .dropDestination(for: URL.self) { urler, _ in
            let filer = urler.filter(\.isFileURL)
            guard !filer.isEmpty else { return false }
            Dokumentopplasting.shared.lastOpp(filer, store: store, moteId: moteId)
            return true
        }
    }


    /// «tid · sted · ta stilling: 3 av 7 gjenstår» – én linje øverst i møtet
    private func toppLinje(_ m: Mote) -> String {
        var deler: [String] = []
        if m.erUtsatt {
            deler.append("Utsatt – venter på ny dato")
            deler.append("var satt til " + m.tidLang)
        } else {
            deler.append(m.tidLang)
        }
        if let s = m.sted, !s.isEmpty { deler.append(s) }
        if m.erKommende || m.erUtsatt, !vedtakssaker.isEmpty {
            deler.append(utenStandpunkt == 0 ? "tatt stilling til alle \(vedtakssaker.count)"
                                             : "ta stilling: \(utenStandpunkt) av \(vedtakssaker.count) gjenstår")
        }
        return deler.joined(separator: " · ")
    }

    private var erMagasin: Bool {
        #if os(iOS)
        magasin
        #else
        false
        #endif
    }

    private var opptakPaagaar: Bool {
        OpptakStore.shared.erAktivt(forMote: moteId) && OpptakStore.shared.aktivt?.sak_id == nil
    }

    /// Opptak og referat for hele møtet. Opptak fra en sak står rett under saken i sakslista (2.12.2026).
    @ViewBuilder private var opptakSeksjon: some View {
        Section {
            let opp = OpptakStore.shared.opptak(forMote: moteId).filter { !$0.gjelderEn(av: saker) }
            if OpptakStore.shared.erAktivt(forMote: moteId), OpptakStore.shared.aktivt?.sak_id == nil {
                opptakLenke(OpptakLenke(moteId: moteId)) {
                    Label { OpptakKlokke(foran: "Opptak pågår · ") } icon: { Image(systemName: "record.circle") }.foregroundStyle(.orange)   // gk-mote-1-26: oransje, ikke rødt
                }
            } else if opp.isEmpty {
                opptakLenke(OpptakLenke(moteId: moteId)) { Label("Ta opp møtet", systemImage: "waveform") }
            }
            ForEach(opp) { o in
                opptakLenke(OpptakLenke(moteId: moteId, opptakId: o.id)) { OpptakRad(opptak: o) }
            }
        }
    }


    #if os(iOS)
    /// «Det som ble sagt» (skisse 2026-12-12-gj-38, Ja 13.12.2026): samme innhold som i Magasin på Mac – referatet av
    /// hele møtet og det korte referatet fra opptaket per sak. Bare når det finnes referat. Tidspunktet åpner transkripsjonen.
    @ViewBuilder private var detSomBleSagt: some View {
        let medReferat = saker.filter { $0.status != "trukket" && $0.referat?.punkter.isEmpty == false }
        // Hele referatet med overskrifter, ikke bare det korte sammendraget (Tor 16.12.2026)
        let hele = OpptakStore.shared.opptak(forMote: moteId).compactMap(\.summary).first { !$0.deler.isEmpty }
        if !medReferat.isEmpty || hele != nil {
            Section("Det som ble sagt") {
                if let hele { HeleReferatet(referat: hele).padding(.vertical, 6) }
                ForEach(medReferat) { s in
                    DisclosureGroup {
                        ReferatTidslinje(sak: s, aapneOpptak: { referatOpptak = $0 }, maks: 4)
                        NavigationLink(value: s.id) { Label("Åpne saken", systemImage: "doc.text") }
                    } label: {
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text(s.nr ?? "–").font(.headline.monospacedDigit()).foregroundStyle(Color.accentColor)
                            Text(s.tittel).font(.headline).multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
        }
    }
    #endif

    /// Saken, og rett under den opptaket og referatet fra saken
    @ViewBuilder private func sakMedOpptak(_ sak: Sak, klokke: String? = nil, naa: Bool = false) -> some View {
        #if os(macOS)
        // Mac, visningen «folder seg ut i lista»: alt om saken rett under tittelen (Tor 2.12.2026)
        DisclosureGroup(isExpanded: Binding(
            get: { utfoldet.contains(sak.id) },
            set: { på in withAnimation(.snappy) { if på { utfoldet.insert(sak.id) } else { utfoldet.remove(sak.id) } } })) {
            SakUtvidet(sak: sak, aapneOpptak: { macOpptak = $0 }, aapneSak: { macSak = sak.id })
        } label: {
            Button {
                withAnimation(.snappy) { if utfoldet.contains(sak.id) { utfoldet.remove(sak.id) } else { utfoldet.insert(sak.id) } }
            } label: {
                SakRad(sak: sak, klokke: klokke, naa: naa).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(utfoldet.contains(sak.id) ? "Fold sammen saken" : "Fold ut saken")
        }
        .contextMenu { sakMeny(sak) }
        #else
        sakMedOpptakIOS(sak, klokke: klokke, naa: naa)
        #endif
    }

    /// Menyen på en sak: standpunkt, lest, stryk og endre programmet
    @ViewBuilder private func sakMeny(_ sak: Sak) -> some View {
        ForEach(Standpunkt.allCases) { s in
            Button(s.navn, systemImage: s.symbol) { store.settStandpunkt(sak, s) }
        }
        Button(sak.lest ? "Merk som ulest" : "Merk som lest", systemImage: sak.lest ? "circle.fill" : "circle") {
            store.oppdaterSak(sak, ["lest": !sak.lest])
        }
        Divider()
        Button(sak.status == "trukket" ? "Ta saken inn igjen" : "Stryk saken", systemImage: sak.status == "trukket" ? "arrow.uturn.backward" : "strikethrough") {
            store.oppdaterSak(sak, ["status": sak.status == "trukket" ? "aktiv" : "trukket"])
        }
        Button("Endre program og saker", systemImage: "clock.arrow.2.circlepath") { visProgram = true }
    }

    /// Åpner et opptak: på Mac i et eget vindu over møtet, på iPhone som neste skjerm
    @ViewBuilder private func opptakLenke<L: View>(_ l: OpptakLenke, @ViewBuilder label: () -> L) -> some View {
        #if os(macOS)
        Button { macOpptak = l } label: { label().frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle()) }
            .buttonStyle(.plain)
        #else
        NavigationLink { OpptakView(moteId: l.moteId, opptakId: l.opptakId, sakId: l.sakId) } label: { label() }
        #endif
    }

    /// Én rad i den flettede sakslista: saken med klokkeslett, «fortsetter»-rad, eller pause/måltid
    @ViewBuilder private func flettRad(_ l: FlettLinje) -> some View {
        switch l.art {
        case .sak:
            if let sak = l.sak { sakMedOpptak(sak, klokke: l.klokke, naa: l.naa) }
        case .fortsetter:
            if let sak = l.sak {
                let rad = FortsetterRad(linje: l, sak: sak)
                #if os(macOS)
                Button { macSak = sak.id } label: { rad.contentShape(Rectangle()) }.buttonStyle(.plain)
                #else
                NavigationLink(value: sak.id) { rad }
                #endif
            }
        case .pause:
            ProgramPauseRad(linje: l)
        }
    }

    @ViewBuilder private func sakMedOpptakIOS(_ sak: Sak, klokke: String? = nil, naa: Bool = false) -> some View {
        NavigationLink(value: sak.id) { SakRad(sak: sak, klokke: klokke, naa: naa) }
            .id("sak-\(sak.id)")
            .onAppear { sakSynlig(sak.id, true) }
            .onDisappear { sakSynlig(sak.id, false) }
            .swipeActions(edge: .leading, allowsFullSwipe: true) {
                if sak.skalVedtas {
                    Button("For", systemImage: "hand.thumbsup.fill") { store.settStandpunkt(sak, .for_) }.tint(.green)
                }
            }
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                if sak.skalVedtas {
                    Button("Mot", systemImage: "hand.thumbsdown.fill") { store.settStandpunkt(sak, .mot) }.tint(.red)
                    Button("Usikker", systemImage: "questionmark.circle") { store.settStandpunkt(sak, .usikker) }.tint(.gray)
                }
            }
            .contextMenu { sakMeny(sak) }
        ForEach(OpptakStore.shared.opptak(forSak: sak)) { o in
            NavigationLink { OpptakView(moteId: moteId, opptakId: o.id, sakId: sak.id) } label: {
                OpptakRad(opptak: o).padding(.leading, 34)
            }
        }
        if OpptakStore.shared.erAktivt(forMote: moteId), let a = OpptakStore.shared.aktivt, a.sak_id == sak.id,
           !OpptakStore.shared.opptak(forSak: sak).contains(where: { $0.id == a.id }) {
            NavigationLink { OpptakView(moteId: moteId, sakId: sak.id) } label: {
                Label { OpptakKlokke(foran: "Opptak pågår · ") } icon: { Image(systemName: "record.circle") }
                    .foregroundStyle(.orange).padding(.leading, 34)
            }
        }
    }

    private func lagreNotat(_ tekst: String) {
        let id = moteId
        store.lagreSnart("mote-\(id)") { [store] in
            guard tekst != store.mote(id)?.mine_notater else { return }
            store.oppdaterMote(id, ["mine_notater": tekst])
        }
    }
}

/// Lenke til et annet møte (forrige møte i samme organ).
struct MoteLenke: Hashable { let id: String }

/// Møtets prikke-meny («Flere valg»): den samme i den klassiske lista (iPhone og Mac) og i Magasin på Mac (skisse 4,
/// 12.12.2026) – én meny, ikke to. Aldri teksten «Mer» (Tor 12.12.2026). `notat` er møtenotatet slik det står nå.
struct MoteFlereValg: View {
    let store: Store
    let moteId: String
    let notat: String
    /// Åpner «Endre møtet» (arket eies av skjermen menyen står på)
    let endre: () -> Void
    @Environment(\.openURL) private var openURL
    @State private var oppsummerer = false

    var body: some View {
        let saker = store.saker[moteId] ?? []
        Menu("Flere valg", systemImage: "ellipsis.circle") {
            Button(oppsummerer ? "Oppsummerer …" : "Lag sammendrag på nytt", systemImage: "text.badge.star") {
                Task { oppsummerer = true; await store.oppsummer(moteId); oppsummerer = false }
            }
            .disabled(oppsummerer)   // hvert trykk startet et nytt KI-kall
            if let m = store.mote(moteId) {
                Button(m.forberedt ? "Ikke ferdig forberedt" : "Ferdig forberedt", systemImage: "checkmark.seal") {
                    store.oppdaterMote(moteId, ["forberedt": !m.forberedt])
                }
                // Utsatt på ubestemt tid: flyttes øverst i lista til ny dato er satt (Tor 6.12.2026)
                if m.erUtsatt {
                    Button("Ny dato er satt – ikke utsatt lenger", systemImage: "calendar") {
                        store.oppdaterMote(moteId, ["status": "kommende"])
                    }
                } else if m.status == "kommende" {
                    Button("Utsatt – venter på ny dato", systemImage: "calendar.badge.clock") {
                        store.oppdaterMote(moteId, ["status": "utsatt"])
                    }
                }
                if let u = m.kildeURL {
                    Button("Åpne kilden", systemImage: "arrow.up.right.square") { openURL(u) }
                }
                // Del og skriv ut notatene (12.12.2026): møtenotatet og sakene med standpunkt eller notat
                if DelNotater.harInnhold(notat: notat, saker: saker) {
                    Divider()
                    ShareLink(item: DelNotater.tekst(mote: m, notat: notat, saker: saker)) {
                        Label("Del notatene mine", systemImage: "square.and.arrow.up")
                    }
                    Button("Skriv ut sakslista med notater", systemImage: "printer") {
                        DelNotater.skrivUt(mote: m, notat: notat, saker: saker)
                    }
                }
                Divider()
                // Tittel, organ, tid og sted – og «Arkiver møtet» nederst i arket (skisse 7)
                if m.erArkivert {
                    Button("Hent møtet tilbake fra arkivet", systemImage: "arrow.uturn.backward") { store.hentTilbake(moteId) }
                }
                Button("Endre møtet", systemImage: "pencil", action: endre)
            }
        }
        .help("Flere valg")
    }
}

struct SakRad: View {
    @Environment(Store.self) private var store
    let sak: Sak
    /// Klokkeslettet fra programmet, når sakslista er flettet med tidsplanen
    var klokke: String? = nil
    var naa = false
    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            if sak.vedtatt {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                    .frame(width: 28, alignment: .leading)
                    .accessibilityLabel("Vedtatt")
            } else if sak.skalVedtas {
                // Trykk på ikonet for å ta stilling rett i sakslista (resten av raden åpner saken).
                Menu {
                    ForEach(Standpunkt.allCases) { s in
                        Button(s.navn, systemImage: s.symbol) { store.settStandpunkt(sak, s) }
                    }
                    if sak.mitt_standpunkt != nil {
                        Divider()
                        Button("Fjern standpunkt", systemImage: "xmark.circle", role: .destructive) { store.settStandpunkt(sak, nil) }
                    }
                } label: {
                    // Trykkflaten er minst 44 × 44 pt, men ikonet står på samme sted som i de andre radene.
                    standpunktIkon
                        .frame(width: 28, alignment: .leading)
                        .padding(.vertical, 12).padding(.trailing, 16)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .padding(.vertical, -12).padding(.trailing, -16)
                .accessibilityLabel(sak.mitt_standpunkt.flatMap(Standpunkt.init(rawValue:))?.navn ?? "Ta stilling")
                .accessibilityHint("Velg standpunkt")
            } else if let s = sak.mitt_standpunkt.flatMap(Standpunkt.init(rawValue:)) {
                Image(systemName: s.symbol).foregroundStyle(farge(s)).accessibilityLabel(s.navn)
                    .frame(width: 28, alignment: .leading)
            } else {
                Image(systemName: sak.type == "orientering" ? "info.circle" : "doc.text").foregroundStyle(.secondary)
                    .frame(width: 28, alignment: .leading)
            }
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    if let klokke {
                        Text(klokke).font(.caption.monospacedDigit().bold())
                            .foregroundStyle(naa ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
                    }
                    if let nr = sak.nr { Text(nr).font(.caption.monospacedDigit()).foregroundStyle(.secondary) }
                    StatusMerke(status: sak.lest ? "aktiv" : sak.status)
                    if naa {
                        Text("Nå").font(.caption2.bold()).foregroundStyle(.white)
                            .padding(.horizontal, 6).padding(.vertical, 1).background(.tint, in: .capsule)
                    }
                }
                Text(sak.tittel).font(.body.weight(sak.lest ? .regular : .semibold))
                    .strikethrough(sak.status == "trukket")
                if sak.fra_sak != nil {
                    Label("Utsatt fra et tidligere møte", systemImage: "arrow.turn.down.right")
                        .font(.caption).foregroundStyle(.secondary)
                }
                if let u = sak.utfall, !u.isEmpty {
                    // Hva som skjedde i møtet (fra referatet)
                    Text(u).font(.footnote).foregroundStyle(sak.vedtatt ? AnyShapeStyle(.green) : AnyShapeStyle(.secondary)).lineLimit(3)
                } else if let v = sak.vedtak {
                    Text("Vedtak: \(v)").font(.footnote).foregroundStyle(.green).lineLimit(3)
                } else if let s = sak.sammendrag {
                    Text(s).font(.footnote).foregroundStyle(.secondary).lineLimit(2)
                }
            }
        }
        .padding(.vertical, 2)
    }

    @ViewBuilder private var standpunktIkon: some View {
        if let s = sak.mitt_standpunkt.flatMap(Standpunkt.init(rawValue:)) {
            Image(systemName: s.symbol).foregroundStyle(farge(s))
        } else {
            Image(systemName: "circle.dashed").foregroundStyle(.secondary)
        }
    }
}

func farge(_ s: Standpunkt) -> Color {
    switch s {
    case .for_: .green
    case .mot: .red
    case .endring: .orange
    case .usikker, .avstar: .gray
    }
}

/// Ett opptak i en liste: «Opptak og referat · 26 min»
struct OpptakRad: View {
    let opptak: Opptak
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Label(opptak.summary?.summary != nil ? "Opptak og referat · \(Opptak.tid(opptak.dur))" : "Opptak · \(Opptak.tid(opptak.dur))",
                  systemImage: "waveform")
            if let r = opptak.summary?.kortSammendrag {
                Text(r).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
            }
        }
    }
}

struct SakLenke: Identifiable, Hashable { let id: String }

/// Pause, måltid eller slutt for dagen i den flettede sakslista
struct ProgramPauseRad: View {
    let linje: FlettLinje
    var body: some View {
        HStack(spacing: 10) {
            Text(linje.klokke ?? "").font(.caption.monospacedDigit().bold())
                .foregroundStyle(linje.naa ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                .frame(width: 40, alignment: .leading)
            Label(linje.tekst, systemImage: linje.symbol).font(.subheadline).foregroundStyle(.secondary)
            Spacer(minLength: 0)
            if linje.naa {
                Text("Nå").font(.caption2.bold()).foregroundStyle(.white)
                    .padding(.horizontal, 6).padding(.vertical, 1).background(.tint, in: .capsule)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// En sak som fortsetter senere i programmet: kort rad med tid og hva som tas opp da
struct FortsetterRad: View {
    let linje: FlettLinje
    let sak: Sak
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(linje.klokke ?? "").font(.caption.monospacedDigit().bold())
                .foregroundStyle(linje.naa ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                .frame(width: 40, alignment: .leading)
            VStack(alignment: .leading, spacing: 1) {
                Text("Sak \(sak.nr ?? "") fortsetter").font(.subheadline.weight(linje.naa ? .semibold : .regular))
                Text(linje.tekst).font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            if linje.naa {
                Text("Nå").font(.caption2.bold()).foregroundStyle(.white)
                    .padding(.horizontal, 6).padding(.vertical, 1).background(.tint, in: .capsule)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Saken som sto øverst i sakslista sist, per møte (feiljakt 2026-12-22-yt-mote-3). Bare de 40 siste møtene huskes.
enum Rullested {
    private static let nokkel = "moteRullested", rekkeNokkel = "moteRullestedRekke"
    static func les(_ moteId: String) -> String? {
        (UserDefaults.standard.dictionary(forKey: nokkel) as? [String: String])?[moteId]
    }
    static func skriv(_ moteId: String, _ sakId: String?) {
        let u = UserDefaults.standard
        var d = (u.dictionary(forKey: nokkel) as? [String: String]) ?? [:]
        guard d[moteId] != sakId else { return }
        var rekke = (u.stringArray(forKey: rekkeNokkel) ?? []).filter { $0 != moteId }
        d[moteId] = sakId
        if sakId != nil { rekke.append(moteId) }
        while rekke.count > 40 { d[rekke.removeFirst()] = nil }
        u.set(d, forKey: nokkel); u.set(rekke, forKey: rekkeNokkel)
    }
}
