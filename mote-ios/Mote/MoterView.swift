import SwiftUI

/// Møtelista. Kommende: møtene fra de siste to ukene øverst («Nylig»), så alle kommende møter gruppert per måned.
/// Tidligere: hele historikken per måned, nyeste først. Hver rad har datoen tydelig til venstre, som i Kalender.
/// Som Mail/Påminnelser: liste til venstre, møtet til høyre på den indre skjermen.
struct MoterView: View {
    @Environment(Store.self) private var store
    /// Huskes når appen åpnes igjen, så Tor står i det samme møtet (Tor 13.12: aldri bytt hvor han er, gk-mote-1-12)
    @SceneStorage("valgtMote") private var valgt: String?
    @State private var nyttMote = false
    @State private var visInnstillinger = false
    @State private var filter = "alle"
    @State private var visning: Visning = SBStart.er("moteliste-tidligere") ? .tidligere : SBStart.er("moteliste-arkiverte") ? .arkiverte : .kommende

    /// Søkefeltet i møtelista: filtrerer på tittel og organ (skisse 12, 12.12.2026)
    @State private var sokTekst = SBStart.er("moteliste-sok") ? "styre" : ""
    @FocusState private var sokFokus: Bool

    enum Visning: String { case kommende, tidligere, arkiverte }
    static let utenMote = "opptak-uten-mote"

    #if os(macOS)
    /// Mac: Møter, Ta stilling, Spør eller Søk – valgt med knappene øverst (Tor 3.12.2026)
    var fane: Binding<String> = .constant("moter")
    init(fane: Binding<String> = .constant("moter")) { self.fane = fane }
    /// Mac (Tor 2.12.2026): når et møte åpnes, blir sakslista menyen til venstre, og saken åpnes til høyre.
    @State private var detalj: MacDetalj?
    /// Fokus (Tor 10.12.2026): når et møte er åpent, skjules møtelista og møtet fyller vinduet
    @State private var kolonner = NavigationSplitViewVisibility.all
    private var fokus: Bool {
        guard fane.wrappedValue == "moter", let v = valgt, v != Self.utenMote, aapent == nil else { return false }
        return true
    }
    /// Møtet som har sakslista i menyen (bare når visningen for møtet er «meny»)
    private var aapent: String? {
        guard let v = valgt, v != Self.utenMote, MacVisning.shared.visning(for: v) == .meny else { return nil }
        return v
    }
    #endif

    var body: some View {
        #if os(macOS)
        NavigationSplitView(columnVisibility: $kolonner) {
            if let a = aapent, store.mote(a) != nil {
                SaksMeny(moteId: a, detalj: $detalj) { lukkMote() }
            } else {
                moteliste
            }
        } detail: {
            if fane.wrappedValue == "stilling" {
                TaStillingView()
            } else if fane.wrappedValue == "politikk" {
                PolitikkView()
            } else if fane.wrappedValue == "spor" {
                SporView()
            } else if fane.wrappedValue == "sok" {
                SokView()
            } else if valgt == Self.utenMote && aapent == nil {
                NavigationStack { OpptakView(moteId: nil) }
            } else if let d = detalj {
                MacDetaljVisning(detalj: d).id(d)
            } else {
                ContentUnavailableView("Velg et møte", systemImage: "doc.text.magnifyingglass")
            }
        }
        .onChange(of: valgt) { _, ny in
            if ny != nil { fane.wrappedValue = "moter" }
            guard let ny, ny != Self.utenMote else { return }
            withAnimation { detalj = .oversikt(ny) }
        }
        .onAppear {
            // Møtet som var åpent sist (SceneStorage), åpnes igjen (gk-mote-1-12)
            if detalj == nil, let v = valgt, v != Self.utenMote { detalj = .oversikt(v) }
        }
        .onChange(of: fokus, initial: true) { _, f in
            withAnimation(.snappy) { kolonner = f ? .detailOnly : .all }
        }
        .toolbar {
            if fokus {
                ToolbarItem(placement: .navigation) {
                    Button("Alle møter", systemImage: "chevron.backward") { lukkMote() }
                        .labelStyle(.titleAndIcon)
                        .keyboardShortcut("[", modifiers: .command)
                        .help("Tilbake til alle møter (⌘[)")
                }
            } else {
            // Fanene som knapper midt i verktøylinja, som Dag/Uke/Måned i Kalender
            ToolbarItem(placement: .principal) {
                Picker("Vis", selection: fane) {
                    Label("Møter", systemImage: "calendar").tag("moter")
                    Label("Ta stilling", systemImage: "checklist").tag("stilling")
                    Label("Politikk", systemImage: "flag").tag("politikk")
                    Label("Spør", systemImage: "sparkles").tag("spor")
                    Label("Søk", systemImage: "magnifyingglass").tag("sok")
                }
                .pickerStyle(.segmented)
                .labelStyle(.titleAndIcon)
                .fixedSize()
            }
            }
            ToolbarItem(placement: .primaryAction) { DesignVelger() }
        }
        // Menylinja (Arkiv): «Del notatene mine» og ⌘P gjelder møtet som er åpent, også i Magasin (12.12.2026)
        .focusedSceneValue(\.aapentMote, fane.wrappedValue == "moter" && valgt != Self.utenMote ? valgt : nil)
        .onChange(of: aapent) { _, ny in
            // Byttet til «folder seg ut i lista»: vis møtet til høyre, ikke en enkelt sak
            if ny == nil, let v = valgt, v != Self.utenMote { detalj = .oversikt(v) }
        }
        .onReceive(NotificationCenter.default.publisher(for: .apneMote)) { n in
            if let m = n.object as? String { valgt = m }
        }
        // Møtet er arkivert (skisse 7): tilbake til møtelista, der angre-boblen vises
        .onReceive(NotificationCenter.default.publisher(for: .moteArkivert)) { n in
            if let m = n.object as? String, m == valgt { lukkMote() }
        }
        // ⌘F (skisse 12): markøren i søkefeltet. I Søk-fanen tar SokView den selv; er et møte åpent (møtelista er
        // skjult), åpnes Søk-fanen, som setter markøren i feltet sitt når den kommer fram.
        .onReceive(NotificationCenter.default.publisher(for: .finn)) { _ in
            if fane.wrappedValue == "sok" { return }
            if fokus { fane.wrappedValue = "sok" } else { sokFokus = true }
        }
        #else
        NavigationSplitView {
            moteliste
        } detail: {
            if valgt == Self.utenMote {
                NavigationStack { OpptakView(moteId: nil) }
            } else if let valgt, store.mote(valgt) != nil {
                NavigationStack { MoteView(moteId: valgt) }.id(valgt)
                    .task(id: valgt) { await store.lastMote(valgt) }
            } else {
                ContentUnavailableView("Velg et møte", systemImage: "doc.text.magnifyingglass")
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .apneMote)) { n in
            if let m = n.object as? String { valgt = m }
        }
        // Møtet er arkivert (skisse 7): tilbake til møtelista, der angre-boblen vises
        .onReceive(NotificationCenter.default.publisher(for: .moteArkivert)) { n in
            if let m = n.object as? String, m == valgt { withAnimation { valgt = nil } }
        }
        #endif
    }

    #if os(macOS)
    private func lukkMote() {
        withAnimation { valgt = nil; detalj = nil }
    }
    #endif

    private var moteliste: some View {
        motelisteLag1
    }

    // moteliste er delt i biter så kompilatoren klarer den (15.12.2026) – rekkefølgen er den samme som før
    @ViewBuilder private var motelisteKjerne: some View {
            List(selection: $valgt) {
            motelisteDel1
            motelisteDel2
            }
    }

    @ViewBuilder private var motelisteDel1: some View {
            if soker {
                // Søkefeltet (skisse 12): alle møtene i lista som passer på tittel eller organ, nyeste først
                ForEach(perManed(sokTreff), id: \.0) { maned, liste in
                    Section(maned) {
                        ForEach(liste) { m in MoteRad(mote: m).tag(m.id) }
                    }
                }
                if sokTreff.isEmpty { ContentUnavailableView.search(text: sokTekst) }
            } else if visning == .arkiverte {
                // Arkiverte møter (skisse 7): alt i dem er beholdt, og de kan hentes tilbake
                Section {
                    Button("Kommende møter (\(kommende.count))", systemImage: "calendar") {
                        withAnimation { visning = .kommende }
                    }
                }
                Section {
                    ForEach(store.arkiverte) { m in
                        VStack(alignment: .leading, spacing: 4) {
                            MoteRad(mote: m)
                            Button("Hent tilbake", systemImage: "arrow.uturn.backward") {
                                withAnimation {
                                    store.hentTilbake(m.id)
                                    if store.arkiverte.isEmpty { visning = .kommende }
                                }
                            }
                            .buttonStyle(.borderless)
                            .frame(minHeight: 44, alignment: .leading)
                        }
                        .tag(m.id)
                    }
                } footer: {
                    Text("Arkiverte møter står ikke i møtelista. Sakene, notatene, dokumentene og opptakene er beholdt og dukker opp i søk.")
                }
            } else if visning == .kommende {
                // Møtet du er på nå, tydelig øverst (Tor 3.12.2026)
                if !pagar.isEmpty {
                    Section {
                        ForEach(pagar) { m in PagarRad(mote: m).tag(m.id) }
                    } header: {
                        Label("Pågår nå", systemImage: "dot.radiowaves.left.and.right").foregroundStyle(.orange)
                    }
                }
                // Resten av dagens møter rett under, så dagen er det første du ser (Tor 10.12.2026)
                if !iDag.isEmpty {
                    Section {
                        ForEach(iDag) { m in MoteRad(mote: m).tag(m.id) }
                    } header: {
                        Label("I dag", systemImage: "sun.max").font(.headline).foregroundStyle(.tint)
                    }
                }
                ForEach(perManed(senere), id: \.0) { maned, liste in
                    Section(maned) {
                        ForEach(liste) { m in MoteRad(mote: m).tag(m.id) }
                    }
                }
                if kommende.isEmpty && !store.moter.isEmpty {
                    Text("Ingen kommende møter.").foregroundStyle(.secondary)
                }
                // Utsatt og nylig avholdt står under de kommende møtene, ikke øverst (Tor 10.12.2026)
                if !utsatte.isEmpty {
                    Section {
                        ForEach(utsatte) { m in MoteRad(mote: m).tag(m.id) }
                    } header: {
                        Label("Venter på ny dato", systemImage: "calendar.badge.clock")
                    }
                }
                if !nylig.isEmpty {
                    Section("Nylig") {
                        ForEach(nylig) { m in MoteRad(mote: m).tag(m.id) }
                    }
                }
                Section {
                    Button("Tidligere møter (\(store.tidligere.filter(passer).count))", systemImage: "clock.arrow.circlepath") {
                        withAnimation { visning = .tidligere }
                    }
                }
            } else {
                Section {
                    Button("Kommende møter (\(kommende.count))", systemImage: "calendar") {
                        withAnimation { visning = .kommende }
                    }
                }
                ForEach(perManed(tidligere), id: \.0) { maned, liste in
                    Section(maned) {
                        ForEach(liste) { m in MoteRad(mote: m).tag(m.id) }
                    }
                }
            }
    }

    @ViewBuilder private var motelisteDel2: some View {
            // Opptak som ikke hører til et møte (Referat flyttet inn i Møter 2.12.2026)
            Section {
                Label(OpptakStore.shared.erAktivt(forMote: nil) ? "Opptak uten møte · pågår" : "Opptak uten møte (\(OpptakStore.shared.utenMote.count))",
                      systemImage: "waveform").tag(Self.utenMote)
            }
            // Diskré rad nederst, bare når noe er arkivert (skisse 7)
            if !store.arkiverte.isEmpty && visning != .arkiverte && !soker {
                Section {
                    Button("Arkiverte møter (\(store.arkiverte.count))", systemImage: "archivebox") {
                        withAnimation { visning = .arkiverte }
                    }
                    .foregroundStyle(.secondary)
                }
            }
            if store.moter.isEmpty && !store.laster {
                ContentUnavailableView("Ingen møter ennå", systemImage: "calendar",
                                       description: Text("Sakspapirer du deler til appen, og de daglige kjøringene, legger møtene inn her."))
            }
            if let t = store.utenNett {
                Label("Uten nett – viser det som er lagret \(t.formatted(.relative(presentation: .named)))", systemImage: "wifi.slash")
                    .font(.footnote).foregroundStyle(.secondary)
            }
    }

    private var motelisteLag1: some View {
        motelisteKjerne
            .navigationTitle(visning == .kommende ? "Møter" : visning == .tidligere ? "Tidligere møter" : "Arkiverte møter")
            .navigationSubtitle(filterNavn)
            // Systemets søkefelt (skisse 12). På iPhone ligger det skjult over lista til du drar ned, så det ikke
            // tar en egen linje hele tiden; på Mac står det øverst i sidemenyen (⌘F).
            #if os(iOS)
            .searchable(text: $sokTekst, placement: .navigationBarDrawer(displayMode: .automatic), prompt: "Tittel eller organ")
            #else
            .searchable(text: $sokTekst, placement: .sidebar, prompt: "Tittel eller organ")
            #endif
            .searchFocused($sokFokus)
            .refreshable { await store.lastMoter(); await OpptakStore.shared.hent() }
            .task { await OpptakStore.shared.hent() }
            .toolbar {
                ToolbarItem(placement: .oppe) {
                    Menu("Vis", systemImage: "line.3.horizontal.decrease.circle") {
                        Picker("Møter", selection: $visning.animation()) {
                            Label("Kommende", systemImage: "calendar").tag(Visning.kommende)
                            Label("Tidligere", systemImage: "clock.arrow.circlepath").tag(Visning.tidligere)
                            if !store.arkiverte.isEmpty || visning == .arkiverte {
                                Label("Arkiverte", systemImage: "archivebox").tag(Visning.arkiverte)
                            }
                        }
                        Picker("Organ", selection: $filter) {
                            Text("Alle møter").tag("alle")
                            ForEach(kategorier) { k in
                                Section(k.navn) {
                                    Label("Alt i \(k.rawValue)", systemImage: "square.stack").tag("kat:\(k.rawValue)")
                                    ForEach(organer(i: k), id: \.self) { Text($0).tag($0) }
                                }
                            }
                        }
                    }
                }
                #if os(iOS)
                // Innstillinger bak tannhjulet (designgjennomgang 20.12.2026): Logg ut og OpenAI-nøkkelen, som ⌘, på Mac
                ToolbarItem(placement: .oppe) {
                    Button("Innstillinger", systemImage: "gearshape") { visInnstillinger = true }
                }
                #endif
                ToolbarItem(placement: .nede) {
                    Button("Nytt møte", systemImage: "plus") { nyttMote = true }
                        .buttonStyle(.borderedProminent)
                }
            }
            .sheet(isPresented: $nyttMote) { NyttMoteArk(laget: { valgt = $0 }) }
            #if os(iOS)
            .sheet(isPresented: $visInnstillinger) { NavigationStack { Innstillinger() } }
            #endif
            .onReceive(NotificationCenter.default.publisher(for: .nyttMote)) { _ in nyttMote = true }
    }


    private var filterNavn: String {
        if filter == "alle" { return "" }
        if filter.hasPrefix("kat:") { return Organkategori(rawValue: String(filter.dropFirst(4)))?.navn ?? "" }
        return filter
    }
    /// Organer per hovedkategori (NLF, LO, SV, Annet) – så filteret ikke blir én lang liste.
    private var kategorier: [Organkategori] { Organkategori.allCases.filter { !organer(i: $0).isEmpty } }
    private func organer(i k: Organkategori) -> [String] {
        Array(Set(store.synlige.filter { $0.kategori == k }.map(\.organ))).filter { !$0.isEmpty }.sorted()
    }
    private func passer(_ m: Mote) -> Bool {
        if filter == "alle" { return true }
        if filter.hasPrefix("kat:") { return "kat:\(m.kategori.rawValue)" == filter }
        return m.organ == filter
    }
    /// Møter som pågår nå (vises bare én gang, øverst)
    private var pagar: [Mote] { store.synlige.filter { $0.pagar() } }
    private var soker: Bool { !sokTekst.trimmingCharacters(in: .whitespaces).isEmpty }
    /// Møtene i lista (ikke arkiverte) som passer søket på tittel eller organ, og organfilteret – nyeste først
    private var sokTreff: [Mote] {
        let q = sokTekst.trimmingCharacters(in: .whitespaces)
        return store.synlige.filter(passer)
            .filter { $0.tittel.localizedCaseInsensitiveContains(q) || $0.organ.localizedCaseInsensitiveContains(q) }
            .sorted { ($0.startDato ?? .distantPast) > ($1.startDato ?? .distantPast) }
    }
    private var kommende: [Mote] { store.kommende.filter(passer).filter { !$0.pagar() } }
    /// Kommende møter i dag (som ikke pågår)
    private var iDag: [Mote] { kommende.filter { $0.startDato.map(Calendar.current.isDateInToday) ?? false } }
    /// Kommende møter etter i dag
    private var senere: [Mote] { kommende.filter { !($0.startDato.map(Calendar.current.isDateInToday) ?? false) } }
    private var utsatte: [Mote] { store.utsatte.filter(passer) }
    /// Tidligere møter, nyeste først.
    private var tidligere: [Mote] {
        store.tidligere.filter(passer).sorted { ($0.startDato ?? .distantPast) > ($1.startDato ?? .distantPast) }
    }
    /// Møter som var de siste 14 dagene – så det du nettopp var på, er lett å finne.
    private var nylig: [Mote] {
        let grense = Date().addingTimeInterval(-14 * 86400)
        return tidligere.filter { ($0.startDato ?? .distantPast) >= grense && !$0.pagar() }
    }
    /// Én formatterer for hele appen – før ble det laget en ny for hver tegning (gk-mote-1-21)
    private static let manedFormat: DateFormatter = {
        let f = DateFormatter(); f.locale = Locale(identifier: "nb_NO"); f.dateFormat = "LLLL yyyy"; return f
    }()
    private func perManed(_ moter: [Mote]) -> [(String, [Mote])] {
        let f = Self.manedFormat
        var res: [(String, [Mote])] = []
        for m in moter {
            let k = m.startDato.map { f.string(from: $0).capitalizedFirst } ?? "Uten dato"
            if let i = res.firstIndex(where: { $0.0 == k }) { res[i].1.append(m) } else { res.append((k, [m])) }
        }
        return res
    }
}

/// Møtet som pågår: stor tittel, hvor i programmet vi er, og hva som kommer
struct PagarRad: View {
    let mote: Mote
    var body: some View {
        TimelineView(.everyMinute) { ctx in
            let nn = mote.naaOgNeste(naa: ctx.date)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Circle().fill(.orange).frame(width: 8, height: 8)
                    Text(mote.organKort).font(.subheadline).foregroundStyle(.secondary)
                    if OpptakStore.shared.erAktivt(forMote: mote.id) {
                        Text("Opptak pågår").font(.caption.bold()).foregroundStyle(.orange)
                    }
                }
                Text(mote.tittel).font(.title2.bold())
                if let n = nn.naa { Text(n).font(.body.weight(.semibold)).foregroundStyle(.tint) }
                if let n = nn.neste { Text(n).font(.subheadline).foregroundStyle(.secondary) }
            }
            .padding(.vertical, 6)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Én rad i møtelista: datoen stort til venstre (ukedag over dagen, som i Kalender), tittel, organ og klokkeslett.
struct MoteRad: View {
    let mote: Mote
    private static let nb = Locale(identifier: "nb_NO")

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            VStack(spacing: 0) {
                Text(ukedag).font(.caption.weight(.semibold)).foregroundStyle(erIDag ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                Text(dag).font(.title2.weight(.semibold)).monospacedDigit()
                    .foregroundStyle(erIDag ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
            }
            .frame(minWidth: 40)
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline) {
                    Text(mote.tittel).font(.headline)
                    Spacer(minLength: 4)
                    if mote.erUtsatt {
                        Text("Utsatt").font(.caption.bold()).foregroundStyle(.orange)
                    } else if mote.erKommende, !Dato.relativ(mote.startDato).isEmpty {
                        Text(Dato.relativ(mote.startDato)).font(.caption.bold()).foregroundStyle(.tint)
                    }
                }
                Text(undertekst).font(.subheadline).foregroundStyle(.secondary)
                if let s = mote.sammendrag, !mote.erKommende, !mote.erUtsatt {
                    Text(s).font(.footnote).foregroundStyle(.secondary).lineLimit(2)
                }
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(mote.tittel), \(mote.tidLang), \(mote.organ)")
    }

    private var erIDag: Bool { mote.startDato.map { Calendar.current.isDateInToday($0) } ?? false }
    private var ukedag: String {
        guard let d = mote.startDato else { return "–" }
        return d.formatted(.dateTime.weekday(.abbreviated).locale(Self.nb)).replacingOccurrences(of: ".", with: "").uppercased()
    }
    private var dag: String { mote.startDato.map { "\(Calendar.current.component(.day, from: $0))" } ?? "?" }
    private var undertekst: String {
        guard let d = mote.startDato else { return mote.organKort }
        if mote.erUtsatt {
            return "\(mote.organKort) · var satt til \(d.formatted(.dateTime.day().month(.wide).locale(Self.nb)))"
        }
        // Heldagsmøter: bare organet. Ellers «Styret · kl. 12:00» – også kl. 12 (feiljakt b29-10, Tor 12.12.2026)
        if mote.erHeldag { return mote.organKort }
        let k = Calendar.current.dateComponents([.hour, .minute], from: d)
        return "\(mote.organKort) · kl. " + String(format: "%02d:%02d", k.hour ?? 0, k.minute ?? 0)
    }
}

/// Arket for «Nytt møte» og «Endre møtet» (skisse 7, Tor 12.12.2026) – samme ark, samme felt.
/// Nytt møte: Avbryt / Lag møtet. Endre møtet (`endre` = møtets id): feltene er fylt ut, hver endring lagres av seg
/// selv (ett sekund etter siste endring, og når arket lukkes), bare «Ferdig», og «Arkiver møtet» nederst.
struct NyttMoteArk: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var lukk
    /// Møtet som endres. nil = nytt møte.
    var endre: String? = nil
    var laget: (String) -> Void = { _ in }
    @State private var tittel = ""
    /// Organ og sted står tomme i et nytt møte, som i artefakten (feiljakt 2026-12-22-fe-mote-6): før sto organet fra
    /// forrige møte ferdig utfylt uansett verv, og organet er det eneste som skiller vervene i appen.
    @State private var organ = ""
    @State private var start = Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: .now.addingTimeInterval(86400)) ?? .now
    @State private var sted = ""
    /// «Hele dagen» som i Kalender (feiljakt b29-10): møtet har ingen klokkeslett og lagres kl. 12:00 med heldag = true
    @State private var heldag = false
    @State private var heldagFor: Bool? = nil
    @State private var lager = false
    /// Endre møtet: sant når feltene er fylt ut fra møtet, så utfyllingen ikke lagres som en endring
    @State private var fyltUt = false
    /// Endre møtet: tiden slik den sto da arket ble åpnet – tiden skrives bare når Tor har endret den
    @State private var startFor: Date? = nil
    @State private var lagring: Task<Void, Never>? = nil

    var body: some View {
        NavigationStack {
            Form {
                TextField("Tittel, f.eks. Styremøte 1-2027", text: $tittel, axis: .vertical)
                    .utenLinjeskift($tittel)
                TextField("Organ", text: $organ)
                Toggle("Hele dagen", isOn: $heldag)
                DatePicker(heldag ? "Dato" : "Tid", selection: $start, displayedComponents: heldag ? DatePickerComponents.date : [.date, .hourAndMinute])
                TextField("Sted", text: $sted)
                if let id = endre {
                    Section {
                        Button("Arkiver møtet", systemImage: "archivebox") {
                            lagreEndringer()
                            lukk()
                            store.arkiver(id)
                            NotificationCenter.default.post(name: .moteArkivert, object: id)
                        }
                    } footer: {
                        Text("Møtet tas ut av møtelista. **Ingenting slettes**, og alt finnes i søk.\nHent det tilbake fra «Arkiverte møter» nederst i lista.")
                    }
                }
            }
            .navigationTitle(endre == nil ? "Nytt møte" : "Endre møtet")
            .innebygdTittel()
            .toolbar {
                if endre == nil {
                    ToolbarItem(placement: .cancellationAction) { Button("Avbryt") { lukk() } }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if endre != nil {
                        Button("Ferdig") { lagreEndringer(); lukk() }
                    } else {
                    // Knappen slås av mens møtet lages, og arket blir stående med feilen hvis det ikke gikk (feiljakt b29-07)
                    Button {
                        lager = true; Feilbanner.shared.lukk()
                        Task {
                            if let m = await store.nyttMote(tittel: tittel, organ: organ, start: lagretStart, sted: sted, heldag: heldag) {
                                laget(m.id); lukk()
                            } else {
                                // Feilen står i banneret øverst (Store.feil, gk-mote-1-02). Arket blir stående med det Tor skrev.
                                lager = false
                            }
                        }
                    } label: {
                        if lager { ProgressView().controlSize(.small) } else { Text("Lag møtet") }
                    }
                    .disabled(tittel.isEmpty || lager)
                    }
                }
            }
        }
        .feilbanner()
        .presentationDetents([.medium, .large])
        // Nytt møte: et sveip ned mister ikke det han har skrevet – bare «Avbryt» forkaster
        .interactiveDismissDisabled(endre == nil && !(tittel + organ + sted).isEmpty)
        .macArk()
        .onAppear {
            guard !fyltUt, let id = endre, let m = store.mote(id) else { return }
            tittel = m.tittel; organ = m.organ; sted = m.sted ?? ""
            if let d = m.startDato { start = d }
            heldag = m.erHeldag
            startFor = start
            heldagFor = heldag
            fyltUt = true
        }
        .onChange(of: tittel) { _, _ in lagreSnart() }
        .onChange(of: organ) { _, _ in lagreSnart() }
        .onChange(of: sted) { _, _ in lagreSnart() }
        .onChange(of: start) { _, _ in lagreSnart() }
        .onChange(of: heldag) { _, _ in lagreSnart() }
        .onDisappear { lagreEndringer() }
    }

    /// Tiden som lagres: heldagsmøter kl. 12:00 på datoen (samme som før, så eldre utgaver viser riktig dag)
    private var lagretStart: Date {
        heldag ? (Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: start) ?? start) : start
    }

    /// Autolagring i «Endre møtet»: ett sekund etter siste endring
    private func lagreSnart() {
        guard endre != nil, fyltUt else { return }
        lagring?.cancel()
        lagring = Task {
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            lagreEndringer()
        }
    }

    /// Skriver bare feltene som er endret. En tom tittel lagres ikke (møtet beholder den det hadde).
    private func lagreEndringer() {
        lagring?.cancel()
        guard fyltUt, let id = endre, let m = store.mote(id) else { return }
        var felt: [String: Any] = [:]
        let t = tittel.trimmingCharacters(in: .whitespacesAndNewlines)
        if !t.isEmpty, t != m.tittel { felt["tittel"] = t }
        let o = organ.trimmingCharacters(in: .whitespacesAndNewlines)
        if o != m.organ { felt["organ"] = o }
        let s = sted.trimmingCharacters(in: .whitespacesAndNewlines)
        if s != (m.sted ?? "") { felt["sted"] = s }
        if let f = startFor, start != f || heldag != heldagFor {
            felt["start"] = Dato.skriv(lagretStart); startFor = start
        }
        if let h = heldagFor, heldag != h { felt["heldag"] = heldag; heldagFor = heldag }
        if !felt.isEmpty { store.oppdaterMote(id, felt) }
    }
}

extension Notification.Name { static let loggetUt = Notification.Name("loggetUt") }
