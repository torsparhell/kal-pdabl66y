import SwiftUI

// MARK: - Ta stilling

/// Alle saker det skal fattes vedtak i på kommende møter, så Tor kan ta stilling på forhånd. Sveip for For/Mot.
struct TaStillingView: View {
    @Environment(Store.self) private var store
    @State private var saker: [SakMedMote] = []
    @State private var bareUten = true
    @State private var laster = false
    /// Satt når sakene ikke kunne hentes – ellers sto det «Du har tatt stilling til alt» uten nett (funksjonsgjennomgang 12.12.2026)
    @State private var hentefeil: String?

    private var gruppert: [(String, [SakMedMote])] {
        var res: [(String, [SakMedMote])] = []
        let liste = saker
            .filter { !bareUten || $0.mitt_standpunkt == nil }
            .sorted { ($0.mote_moter.start ?? "") < ($1.mote_moter.start ?? "") }
        for s in liste {
            let k = "\(s.mote_moter.tittel) – \(Dato.kort(Dato.les(s.mote_moter.start)))"
            if let i = res.firstIndex(where: { $0.0 == k }) { res[i].1.append(s) } else { res.append((k, [s])) }
        }
        return res
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(gruppert, id: \.0) { tittel, liste in
                    Section(tittel) {
                        ForEach(liste) { s in
                            NavigationLink(value: s.id) {
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 6) {
                                        if let nr = s.nr { Text(nr).font(.caption.monospacedDigit()).foregroundStyle(.secondary) }
                                        StatusMerke(status: s.status)
                                        Spacer()
                                        if let st = s.mitt_standpunkt.flatMap(Standpunkt.init(rawValue:)) {
                                            Label(st.kort, systemImage: st.symbol).font(.caption.bold()).foregroundStyle(farge(st))
                                        }
                                    }
                                    Text(s.tittel).font(.body.weight(.semibold))
                                    if let f = s.forslag { Text("Forslag: \(f)").font(.footnote).foregroundStyle(.secondary).lineLimit(3) }
                                    else if let sm = s.sammendrag { Text(sm).font(.footnote).foregroundStyle(.secondary).lineLimit(3) }
                                }
                            }
                            .swipeActions(edge: .leading, allowsFullSwipe: true) {
                                Button("For", systemImage: "hand.thumbsup.fill") { sett(s, .for_) }.tint(.green)
                            }
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button("Mot", systemImage: "hand.thumbsdown.fill") { sett(s, .mot) }.tint(.red)
                                Button("Usikker", systemImage: "questionmark.circle") { sett(s, .usikker) }.tint(.gray)
                            }
                            .contextMenu {
                                ForEach(Standpunkt.allCases) { st in
                                    Button(st.navn, systemImage: st.symbol) { sett(s, st) }
                                }
                                Button("Fjern standpunkt", systemImage: "xmark.circle") { sett(s, nil) }
                            }
                        }
                    }
                }
                if saker.isEmpty, let hentefeil {
                    ContentUnavailableView("Fikk ikke hentet sakene", systemImage: "wifi.slash",
                                           description: Text("\(hentefeil)\nDra ned for å prøve igjen."))
                } else if gruppert.isEmpty && !laster {
                    ContentUnavailableView(bareUten ? "Du har tatt stilling til alt" : "Ingen vedtakssaker",
                                           systemImage: "checkmark.seal",
                                           description: Text("Her kommer sakene som skal vedtas på kommende møter."))
                }
            }
            .navigationTitle("Ta stilling")
            .navigationDestination(for: String.self) { SakView(sakId: $0) }
            .toolbar {
                ToolbarItem(placement: .oppe) {
                    Toggle(isOn: $bareUten) { Label("Bare uten standpunkt", systemImage: "line.3.horizontal.decrease") }
                        .toggleStyle(.button)
                }
            }
            .refreshable { await last() }
            .task { await last() }
            .sensoryFeedback(.selection, trigger: saker.map(\.mitt_standpunkt))
        }
    }

    private func last() async {
        laster = true
        defer { laster = false }
        do { saker = try await store.taStilling(); hentefeil = nil }
        catch is CancellationError { return }
        catch { if (error as? URLError)?.code != .cancelled { hentefeil = Feiltekst.norsk(error) } }
        // Last sakene inn i lageret, så SakView finner dem
        // Møtene hentes samtidig, ikke ett og ett (gk-mote-1-22)
        let mangler = Set(saker.map(\.mote_id)).filter { store.saker[$0] == nil }
        await withTaskGroup(of: Void.self) { g in
            for id in mangler { g.addTask { await store.lastMote(id) } }
        }
    }

    private func sett(_ s: SakMedMote, _ st: Standpunkt?) {
        if let i = saker.firstIndex(where: { $0.id == s.id }) { saker[i].mitt_standpunkt = st?.rawValue }
        if let sak = store.sak(s.id) { store.settStandpunkt(sak, st) } else { Task { await store.settStandpunkt(sakId: s.id, st) } }
    }
}

// MARK: - Spør

/// Spør Claude om alt i møtehistorikken: «Hva vedtok vi sist om …», «Oppsummer siste styremøte».
struct SporView: View {
    @Environment(Store.self) private var store
    @State private var samtaler: [Samtale] = []
    @State private var tekst = ""
    @State private var venter = false

    /// Året spørsmålet gjelder: i januar er det fortsatt fjoråret det er noe å svare på (kontroll 2026-12-22-ko-mote-11)
    private static var aaret: Int {
        let k = Calendar.current.dateComponents([.year, .month], from: .now)
        return (k.year ?? 0) - (k.month == 1 ? 1 : 0)
    }
    private let forslag = [
        "Hva vedtok vi sist om frikjøpet?",
        "Oppsummer siste styremøte",
        "Hvilke saker har gått igjen i flere møter i år?",
        "Hva har vi bevilget penger til i \(SporView.aaret)?",
    ]

    var body: some View {
        NavigationStack {
            ScrollViewReader { rull in
                List {
                    if samtaler.isEmpty && !venter {
                        Section {
                            ForEach(forslag, id: \.self) { f in Button(f) { Task { await send(f) } } }
                        } header: { Text("Prøv for eksempel") } footer: {
                            Text("Claude søker i alle møtene, sakene, vedtakene og notatene dine.")
                        }
                    }
                    ForEach(samtaler) { s in Section { SamtaleBoble(s: s).kiSvarInn() }.id(s.id) }
                    if venter { Section { KIVenter(tekst: "Claude leter i møtene dine") }.id("venter") }
                    Section {
                        TextField("Spør om møtene dine", text: $tekst, axis: .vertical)
                            .lineLimit(1...5)
                            .onSubmit { Task { await send(tekst) } }
                        Button("Send", systemImage: "paperplane") { Task { await send(tekst) } }
                            .disabled(tekst.trimmingCharacters(in: .whitespaces).isEmpty || venter)
                    }
                    .id("bunn")
                }
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: samtaler.count) { _, _ in withAnimation { rull.scrollTo("bunn") } }
            }
            .navigationTitle("Spør")
            .sensoryFeedback(.success, trigger: samtaler.count) { g, n in n == g + 1 }   // svaret er klart (gk-mote-1-11)
            .task { samtaler = await store.samtaler() }
        }
    }

    private func send(_ q: String) async {
        let q = q.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty, !venter else { return }
        tekst = ""; venter = true
        defer { venter = false }
        do {
            let svar = try await store.spor(q)
            withAnimation(.spring(duration: 0.35, bounce: 0.45)) { samtaler.append(svar) }
        } catch {
            Feilbanner.shared.vis(tjeneste: "Claude (Spør)", feil: error, sted: "Spør") { Task { await send(q) } }
            if tekst.isEmpty { tekst = q }   // spørsmålet skal ikke forsvinne når kallet feiler (feiljakt b28-04)
        }
    }
}

// MARK: - Søk

/// Søk som finner alt (skisse 12, Tor 12.12.2026): møter, saker, mine notater, dokumenter og opptak/referat, hver i
/// sin seksjon. Sakene kommer fra mote_sok som før, resten fra mote_sok_mer. Arkiverte møter gir fortsatt treff.
struct SokView: View {
    @Environment(Store.self) private var store
    @State private var q = SBStart.er("sok") ? "budsjett" : SBStart.er("sok-ingen-treff") ? "xyz" : ""
    @State private var treff: [Sokestreff] = []
    @State private var mer: [SokMer] = []
    /// Satt når søket feilet – ellers så det ut som «ingen treff» uten nett (funksjonsgjennomgang 12.12.2026)
    @State private var sokefeil: String?
    @FocusState private var sokFokus: Bool

    private func del(_ art: String) -> [SokMer] { mer.filter { $0.art == art } }
    private var tomt: Bool { treff.isEmpty && mer.isEmpty }

    var body: some View {
        NavigationStack {
            List {
                let moter = del("mote"), notater = del("notat"), dokumenter = del("dokument"), opptak = del("opptak")
                if !moter.isEmpty {
                    Section("Møter") {
                        ForEach(moter) { t in
                            moteLenke(t.rad_id) { SokRad(tittel: t.tittel, under: under(t, forst: t.mote_tittel), utdrag: nil) }
                        }
                    }
                }
                if !treff.isEmpty {
                    Section("Saker") {
                        ForEach(treff) { t in
                            NavigationLink(value: t.sak_id) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(t.tittel).font(.body.weight(.semibold))
                                    Text("\(t.mote_tittel) · \(Dato.kort(Dato.les(t.start)))\(t.nr.map { " · sak \($0)" } ?? "")")
                                        .font(.caption).foregroundStyle(.secondary)
                                    if let v = t.vedtak { Text("Vedtak: \(v)").font(.footnote).lineLimit(2) }
                                    else if let u = t.utdrag { Text(u).font(.footnote).foregroundStyle(.secondary).lineLimit(2) }
                                }
                            }
                        }
                    }
                }
                if !notater.isEmpty {
                    Section("Mine notater") {
                        ForEach(notater) { t in
                            // Notat på en sak åpner saken; notat på møtet åpner møtet
                            if let sak = t.sak_id {
                                NavigationLink(value: sak) {
                                    SokRad(tittel: t.tittel, under: under(t, forst: t.mote_tittel, nr: t.nr), utdrag: t.utdrag)
                                }
                            } else {
                                moteLenke(t.rad_id) { SokRad(tittel: t.tittel, under: under(t, forst: "Notater til møtet"), utdrag: t.utdrag) }
                            }
                        }
                    }
                }
                if !dokumenter.isEmpty {
                    Section("Dokumenter") {
                        ForEach(dokumenter) { t in
                            if let d = t.dok {
                                // Åpner originalen med samme knapp som dokumentlistene (DokumentApner)
                                DokumentApner(dok: d) { henter in
                                    HStack(spacing: 12) {
                                        Image(systemName: d.symbol).foregroundStyle(.tint).frame(width: 28)
                                        SokRad(tittel: d.filnavn, under: under(t, forst: t.mote_tittel), utdrag: t.utdrag)
                                        if henter { ProgressView() }
                                    }
                                }
                                .foregroundStyle(.primary)
                            }
                        }
                    }
                }
                if !opptak.isEmpty {
                    Section("Opptak og referat") {
                        ForEach(opptak) { t in
                            NavigationLink(value: OpptakLenke(moteId: t.mote_id, opptakId: t.rad_id)) {
                                SokRad(tittel: t.tittel, under: under(t, forst: t.mote_tittel == t.tittel ? nil : t.mote_tittel), utdrag: t.utdrag)
                            }
                        }
                    }
                }
                if tomt, let sokefeil {
                    ContentUnavailableView("Søket virket ikke", systemImage: "wifi.slash",
                                           description: Text("Sjekk nettet og prøv igjen. \(sokefeil)"))
                } else if tomt && q.count >= 2 {
                    ContentUnavailableView.search(text: q)
                }
            }
            .navigationTitle("Søk")
            .navigationDestination(for: String.self) { id in
                SakView(sakId: id).task {
                    if store.sak(id) == nil,
                       let m = treff.first(where: { $0.sak_id == id })?.mote_id ?? mer.first(where: { $0.sak_id == id })?.mote_id {
                        await store.lastMote(m)
                    }
                }
            }
            .navigationDestination(for: MoteLenke.self) { MoteView(moteId: $0.id) }
            .navigationDestination(for: OpptakLenke.self) { l in
                OpptakView(moteId: l.moteId, opptakId: l.opptakId, sakId: l.sakId, tid: l.tid)
                    .task {
                        if OpptakStore.shared.alle.isEmpty { await OpptakStore.shared.hent() }
                        if let m = l.moteId, store.saker[m] == nil { await store.lastMote(m) }
                    }
            }
            .searchable(text: $q, prompt: "Møter, saker, notater, dokumenter")
            .searchFocused($sokFokus)
            #if os(macOS)
            // ⌘F setter markøren i søkefeltet, og den står der når Søk åpnes (skisse 12)
            .onReceive(NotificationCenter.default.publisher(for: .finn)) { _ in sokFokus = true }
            .task { sokFokus = true }
            #endif
            .task(id: q) {
                guard q.count >= 2 else { treff = []; mer = []; sokefeil = nil; return }
                try? await Task.sleep(for: .milliseconds(300))
                guard !Task.isCancelled else { return }
                do {
                    // Begge søkene samtidig (gk-mote-1-22)
                    async let s = store.sok(q)
                    async let r = store.sokMer(q)
                    let (saker, resten) = try await (s, r)
                    guard !Task.isCancelled else { return }
                    treff = saker; mer = resten; sokefeil = nil
                }
                catch { if !Task.isCancelled, (error as? URLError)?.code != .cancelled { treff = []; mer = []; sokefeil = Feiltekst.norsk(error) } }
            }
        }
    }

    /// Den grå linja under tittelen: møtet eller organet, datoen, saksnummeret (bare når saken har et) og «arkivert»
    private func under(_ t: SokMer, forst: String?, nr: String? = nil) -> String {
        var deler: [String] = []
        if let f = forst, !f.isEmpty { deler.append(f) }
        if t.start != nil { deler.append(Dato.kort(Dato.les(t.start))) }
        if let nr, !nr.isEmpty { deler.append("sak \(nr)") }
        if t.arkivert != nil { deler.append("arkivert") }
        return deler.joined(separator: " · ")
    }

    /// Åpner møtet. iPhone: i søkets egen stabel, så Tilbake går til treffene. Mac: møtet åpnes i Møter (Magasin).
    @ViewBuilder private func moteLenke<Innhold: View>(_ id: String, @ViewBuilder _ innhold: () -> Innhold) -> some View {
        let rad = innhold()
        #if os(macOS)
        Button {
            NotificationCenter.default.post(name: .visFane, object: "moter")
            NotificationCenter.default.post(name: .apneMote, object: id)
        } label: {
            rad.frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
        }
        .buttonStyle(.plain)
        #else
        NavigationLink(value: MoteLenke(id: id)) { rad }
        #endif
    }
}

/// Én rad i søket: tittel, grå linje under og et utdrag der søkeordet står (utdraget kan kuttes, som i Mail)
struct SokRad: View {
    let tittel: String
    let under: String
    let utdrag: String?
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(tittel).font(.body.weight(.semibold))
            if !under.isEmpty { Text(under).font(.caption).foregroundStyle(.secondary) }
            if let u = utdrag, !u.isEmpty { Text(u).font(.footnote).foregroundStyle(.secondary).lineLimit(2) }
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
