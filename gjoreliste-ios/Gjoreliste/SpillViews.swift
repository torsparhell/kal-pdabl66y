import SwiftUI
import Felles
import UserNotifications
#if os(iOS)
import ContactsUI
#elseif os(macOS)
import AppKit
#endif

// MARK: - Skjermene for spill og eksperimenter (delt mellom iPhone og Mac, Tor 3.12.2026)

/// Boblen nederst som spør om en spillfunksjon hjalp. Samme plass og form som angre-boblen.
struct SporsmalBanner: View {
    @EnvironmentObject var store: Store
    let s: Sporsmal

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: s.eks.symbol).foregroundStyle(accent).accessibilityHidden(true)
            Text(s.tekst).font(.subheadline).fixedSize(horizontal: false, vertical: true)
            Button { Task { await store.svar(s, 1) } } label: {
                Image(systemName: "hand.thumbsup.fill").frame(minWidth: 44, minHeight: 44)
            }
            .accessibilityLabel("Ja, det hjalp")
            Button { Task { await store.svar(s, -1) } } label: {
                Image(systemName: "hand.thumbsdown.fill").frame(minWidth: 44, minHeight: 44)
            }
            .accessibilityLabel("Nei, det var i veien")
            .tint(.secondary)
        }
        .buttonStyle(.borderless)
        .padding(.leading, 16)
        .padding(.trailing, 6)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
        .transition(.move(edge: .bottom).combined(with: .opacity))
        .id(s.id)
    }
}

/// Angre-boblen eller spørsmålet, aldri begge samtidig.
struct BunnBobler<Undo: View>: View {
    @EnvironmentObject var store: Store
    let undo: (UndoItem) -> Undo
    var body: some View {
        Group {
            if let u = store.undoItem { undo(u) }
            else if let s = store.sporsmal { SporsmalBanner(s: s) }
        }
        .animation(.spring(duration: 0.3), value: store.undoItem?.id)
        .animation(.spring(duration: 0.3), value: store.sporsmal?.id)
        // Boblene ligger utenfor appens farge, ellers ble knappene blå
        .tint(accent)
    }
}

/// Symbol og tekst tett sammen (systemets Label i en liste har fast symbolbredde og gir stor luke)
struct TettLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) { configuration.icon; configuration.title }
    }
}

// MARK: - Sorteringsrunden

struct SorteringView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var runde: [String] = []
    @State private var pos = 0
    @State private var historikk: [(TaskRow, SortValg)] = []
    @State private var drag: CGSize = .zero
    @State private var ajourFor = ""
    @State private var opptatt = false
    static let rundeStr = 20

    private var ferdig: Bool { !runde.isEmpty && pos >= runde.count }
    private var gjeldende: TaskRow? {
        guard pos < runde.count else { return nil }
        return store.tasks.first { $0.id == runde[pos] }
    }

    var body: some View {
        NavigationStack {
            Group {
                if runde.isEmpty {
                    ContentUnavailableView("Ingenting å sortere", systemImage: "checkmark.circle",
                                           description: Text("Nye oppgaver fra Claude dukker opp her."))
                } else if ferdig {
                    oppsummering
                } else if let t = gjeldende {
                    VStack(spacing: 16) {
                        kort(t)
                        knapper(t)
                    }
                    .padding()
                } else {
                    // Oppgaven er borte fra lista (slettet mens runden var åpen): hopp til neste kort
                    // `.id`: er flere kort på rad borte, må hoppet skje for hvert av dem, ellers ble arket stående tomt (kontroll 22.12.2026)
                    Color.clear.onAppear { pos += 1 }.id(pos)
                }
            }
            .navigationTitle(ferdig || runde.isEmpty ? "Sortering" : "Kort \(pos + 1) av \(runde.count)")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { avslutt() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button { angre() } label: { Label("Angre", systemImage: "arrow.uturn.backward") }
                        .disabled(historikk.isEmpty)
                        .keyboardShortcut("z", modifiers: .command)
                }
            }
        }
        .onAppear { nyRunde() }
        #if os(iOS)
        .presentationDragIndicator(.visible)
        #else
        .frame(width: 520, height: 520)
        #endif
    }

    private func kort(_ t: TaskRow) -> some View {
        let dx: CGFloat = drag.width
        let grader: Double = reduceMotion ? 0 : Double(dx) / 25
        return kortInnhold(t)
            .overlay(alignment: .topTrailing) { kortStempel(dx) }
            .offset(x: dx, y: drag.height * 0.2)
            .rotationEffect(.degrees(grader))
            .gesture(kortSveip(t))
            .accessibilityElement(children: .combine)
            .accessibilityAction(named: "Behold") { velg(t, .behold) }
            .accessibilityAction(named: "Ikke nå") { velg(t, .imorgen) }
            .accessibilityAction(named: "Stryk") { velg(t, .stryk) }
    }

    @ViewBuilder
    private func kortStempel(_ dx: CGFloat) -> some View {
        if dx > 40 { stempel("Behold", accent) } else if dx < -40 { stempel("Stryk", .red) }
    }

    private func kortSveip(_ t: TaskRow) -> some Gesture {
        DragGesture()
            .onChanged { drag = $0.translation }
            .onEnded { v in
                if v.translation.width > 110 { velg(t, .behold) }
                else if v.translation.width < -110 { velg(t, .stryk) }
                else { withAnimation(.spring(duration: 0.3)) { drag = .zero } }
            }
    }

    private func kortMeta(_ t: TaskRow) -> some View {
        HStack(spacing: 8) {
            if let k = store.kildeKort(t) { Label(k.0, systemImage: k.1) }
            if let p = t.p, let n = store.projects[p] { Label(n, systemImage: "folder") }
            Spacer()
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }

    private func kortInnhold(_ t: TaskRow) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            kortMeta(t)
            Text(t.t).font(.title3.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
            if let w = t.w, !w.isEmpty {
                Text(w).font(.subheadline).foregroundStyle(.secondary).lineLimit(5)
            }
            if let q = t.src?.first?.q {
                Text("«\(q)»").font(.footnote).italic().foregroundStyle(.secondary).lineLimit(3)
            }
            Spacer(minLength: 0)
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(.background.secondary, in: .rect(cornerRadius: 22))
    }

    private func stempel(_ tekst: String, _ farge: Color) -> some View {
        Text(tekst).font(.headline).foregroundStyle(.white)
            .padding(.horizontal, 12).padding(.vertical, 6)
            .background(farge, in: Capsule())
            .padding(14)
    }

    /// Stryk til venstre, Behold til høyre (der tommelen hviler er det trygge valget).
    private func knapper(_ t: TaskRow) -> some View {
        // Stor skrift: under hverandre, med Stryk øverst og Behold der tommelen hviler
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) { strykKnapp(t); ikkeNaaKort(t); beholdKnapp(t) }
            VStack(spacing: 10) { strykKnapp(t); ikkeNaaKort(t); beholdKnapp(t) }
        }
        .buttonStyle(.bordered)
        .controlSize(.large)
        .labelStyle(.titleAndIcon)
    }

    private func strykKnapp(_ t: TaskRow) -> some View {
        Button { velg(t, .stryk) } label: { KnappEtikett(tekst: "Stryk", symbol: "xmark", fyll: true) }
            .tint(.red)
            .keyboardShortcut(.leftArrow, modifiers: [])
    }

    private func ikkeNaaKort(_ t: TaskRow) -> some View {
        Button { velg(t, .imorgen) } label: { KnappEtikett(tekst: "Ikke nå", symbol: "tray.and.arrow.down", fyll: true) }
            .tint(.primary)
            .keyboardShortcut(.downArrow, modifiers: [])
    }

    private func beholdKnapp(_ t: TaskRow) -> some View {
        Button { velg(t, .behold) } label: { KnappEtikett(tekst: "Behold", symbol: "checkmark", fyll: true) }
            .tint(accent)
            .keyboardShortcut(.rightArrow, modifiers: [])
    }

    private var oppsummering: some View {
        let strøket = historikk.filter { $0.1 == .stryk }.count
        let igjen = store.sorteringsListe().count
        return VStack(spacing: 14) {
            Image(systemName: "checkmark.seal.fill").font(.largeTitle).imageScale(.large).foregroundStyle(accent)
            Text("Runden er ferdig").font(.title2.bold())
            Text("\(historikk.count) sortert · \(strøket) strøket").font(.headline)
            if ajourFor != store.ajourTekst() {
                Text("\(ajourFor) → \(store.ajourTekst())").foregroundStyle(.secondary)
            }
            HStack {
                Button("Ferdig") { avslutt() }.buttonStyle(.bordered)
                if igjen > 0 {
                    Button("Ta \(min(Self.rundeStr, igjen)) til") {
                        let n = historikk.count
                        Task { await store.loggSpill(.sortering, "runde", verdi: n, data: ["stroket": strøket]) }
                        nyRunde()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(accentFyll)
                }
            }
            .controlSize(.large)
        }
        .padding()
    }

    private func nyRunde() {
        runde = Array(store.sorteringsListe().prefix(Self.rundeStr).map(\.id))
        pos = 0
        historikk = []
        drag = .zero
        ajourFor = store.ajourTekst()
    }

    private func velg(_ t: TaskRow, _ v: SortValg) {
        guard !opptatt else { return }
        opptatt = true
        let ut: CGFloat = v == .stryk ? -600 : (v == .behold ? 600 : 0)
        withAnimation(reduceMotion ? nil : .spring(duration: 0.28)) {
            drag = CGSize(width: ut, height: v == .imorgen ? 500 : 0)
        }
        Task {
            if let prev = await store.sorter(t, v) { historikk.append((prev, v)) }
            try? await Task.sleep(for: .milliseconds(reduceMotion ? 0 : 180))
            drag = .zero
            pos += 1
            opptatt = false
        }
    }

    private func angre() {
        guard !opptatt, let siste = historikk.popLast() else { return }
        Task { await store.angreSortering(siste.0) }
        pos = max(0, pos - 1)
        drag = .zero
    }

    private func avslutt() {
        let strøket = historikk.filter { $0.1 == .stryk }.count
        let n = historikk.count
        Task { await store.sorteringFerdig(sortert: n, strøket: strøket) }
        historikk = []
        dismiss()
    }
}

// MARK: - Innstillinger: eksperimentene

struct EksperimentSections: View {
    @EnvironmentObject var store: Store
    @State private var merkeTillatt = true
    /// Eksperimentene der Tor har trykket for å se hele forklaringen (ikke grå tekstvegg, gk-gjoreliste-1-13)
    @State private var apne: Set<String> = skjermtestApen ? Set(Eksperiment.allCases.map(\.rawValue)) : []

    var body: some View {
        Section {
            ForEach(Eksperiment.allCases.filter { $0 != .kombo }) { e in rad(e) }
        } header: {
            Text("Spill og eksperimenter")
        } footer: {
            // Kort (gk-gjoreliste-1-13); kombo er fjernet
            Text("**Auto:** gull er på noen dager, av andre. **Fortsatte:** ny oppgave innen 10 min.")
        }
        #if os(iOS)
        .task {
            let s = await UNUserNotificationCenter.current().notificationSettings()
            merkeTillatt = s.badgeSetting != .disabled
        }
        #endif
    }

    private func rad(_ e: Eksperiment) -> some View {
        let st = store.spillStat(e)
        return VStack(alignment: .leading, spacing: 6) {
            Picker(selection: Binding(get: { store.modus(e) }, set: { v in
                var s = store.settings; s.spill[e.rawValue] = v; store.saveSettings(s); store.oppdaterMerke()
            })) {
                Text("Auto").tag("auto")
                Text("På").tag("pa")
                Text("Av").tag("av")
            } label: {
                Label(e.navn, systemImage: e.symbol)
            }
            // Første setning vises; resten med et trykk (ikke grå tekstvegg, gk-gjoreliste-1-13)
            Button {
                withAnimation(.snappy) { if apne.contains(e.rawValue) { apne.remove(e.rawValue) } else { apne.insert(e.rawValue) } }
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(apne.contains(e.rawValue) ? e.forklaring : e.kortForklaring).font(.footnote)
                        .foregroundStyle(.primary).multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    if e.forklaring != e.kortForklaring {
                        Image(systemName: apne.contains(e.rawValue) ? "chevron.up" : "chevron.down").font(.caption2).foregroundStyle(.secondary)
                    }
                }
            }
            .buttonStyle(.plain)
            #if os(iOS)
            if e == .merke && store.aktiv(.merke) && !merkeTillatt {
                Button("Merker er slått av for Gjøreliste i iPhone-varslene – slå på") {
                    if let u = URL(string: UIApplication.openNotificationSettingsURLString) { UIApplication.shared.open(u) }
                }
                .font(.footnote)
            }
            #endif
            Text(statTekst(e, st)).font(.footnote.monospacedDigit()).foregroundStyle(.secondary)
            if !st.siste.isEmpty {
                HStack(spacing: 3) {
                    ForEach(Array(st.siste.enumerated()), id: \.offset) { _, v in
                        Image(systemName: v > 0 ? "hand.thumbsup.fill" : "hand.thumbsdown.fill")
                            .font(.caption2).foregroundStyle(v > 0 ? accent : .secondary)
                    }
                }
                .accessibilityLabel("Svar de siste dagene")
            }
        }
        .padding(.vertical, 2)
    }

    private func statTekst(_ e: Eksperiment, _ st: SpillStat) -> String {
        var d: [String] = []
        if e.tilfeldig && store.modus(e) == "auto" { d.append(store.aktiv(e) ? "på i dag" : "av i dag") }
        d.append("👍 \(st.opp) · 👎 \(st.ned)")
        if st.utlost > 0 { d.append("skjedd \(st.utlost) ganger") }
        if let f = st.fortsatte {
            var s = "fortsatte \(Int((f * 100).rounded())) %"
            if let v = st.vanlig { s += " (vanlig \(Int((v * 100).rounded())) %)" }
            d.append(s)
        }
        if let a = st.snittPa, let b = st.snittAv {
            d.append(String(format: "%.1f oppgaver på dager med, %.1f uten", a, b).replacingOccurrences(of: ".", with: ","))
        }
        return d.joined(separator: " · ")
    }
}

// MARK: - Knappetekst som ikke kan bli en sirkel uten tekst

/// Symbol + tekst i en knapp. Fjerde retting av samme feil (Tor 15.12.2026): med Label og bare minHeight ble
/// knappene høye sirkler/ovaler uten tekst i lister og ark. Nå: egen Text (ikke Label, som kan vises som bare symbol),
/// én linje i naturlig bredde, og FAST høyde – knappen kan aldri strekkes på høykant.
/// Flyttet til felles/Sources/Felles/KnappEtikett.swift 20.12.2026, så alle appene bruker den samme.
typealias KnappEtikett = Felles.KnappEtikett

// MARK: - Prioritet: hev eller demp med ett klikk (Tor 3.12.2026, delt mellom iPhone og Mac)


// MARK: - Den nye høyre ruten / oppgavearket (Tor 21.12.2026, skisse godkjent: «Ellers er skissen god»)

/// Prioritet som én valgknapp med tre deler. Erstatter Hev/Demp-knappene og «Viktig for meg» / «Kan vente» i oppgaven
/// (Hev og Demp finnes fortsatt i menyene og på poengkapselen).
struct PrioritetVelger: View {
    @EnvironmentObject var store: Store
    let task: TaskRow
    var body: some View {
        // Én linje når det er plass, ellers valgknappen under ordet (den ytre skjermen er smal)
        ViewThatFits(in: .horizontal) {
            HStack {
                Text("Prioritet")
                Spacer(minLength: 8)
                velger.fixedSize()
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("Prioritet")
                velger
            }
        }
        .sensoryFeedback(.selection, trigger: store.prioritet(task))
    }
    private var velger: some View {
        Picker("Prioritet", selection: Binding(get: { store.prioritet(task) }, set: { p in Task { await store.settPrioritet(task, p) } })) {
            Text("Dempet").tag(Prioritet.dempet)
            Text("Normal").tag(Prioritet.normal)
            Text("Hevet").tag(Prioritet.hevet)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
    }
}

/// «Poeng 50 av 100»: trykk viser hva poengene består av, med Full / Halv / Av, i en lys grønn boks.
struct PoengRad: View {
    @EnvironmentObject var store: Store
    let task: TaskRow
    @State private var apen = skjermtestApen
    var body: some View {
        Button { withAnimation(.snappy) { apen.toggle() } } label: {
            HStack {
                Text("Poeng").foregroundStyle(.primary)
                Spacer()
                Text("\(store.score(task)) av 100").bold().monospacedDigit().foregroundStyle(accent)
                Image(systemName: "chevron.down").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    .rotationEffect(.degrees(apen ? 180 : 0))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint(apen ? "Skjul hva poengene består av" : "Vis hva poengene består av")
        if apen {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(store.scoreParts(task)) { part in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(part.title).font(.subheadline.weight(.semibold))
                            Spacer()
                            Text(part.points > 0 ? "+\(part.points)" : "\(part.points)").monospacedDigit()
                        }
                        Text(part.detail).font(.footnote).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        if part.adjustable && part.raw > 0 {
                            Picker(part.title, selection: Binding(get: { part.adjust },
                                                                  set: { v in Task { await store.setAdjust(task, part.key, v) } })) {
                                Text("Full").tag(1.0)
                                Text("Halv").tag(0.5)
                                Text("Av").tag(0.0)
                            }
                            .pickerStyle(.segmented)
                            .labelsHidden()
                        }
                    }
                }
            }
            .padding(10)
            .background(accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .transition(.opacity.combined(with: .move(edge: .top)))
        }
    }
}

/// Én grå linje under tittelen: hvor oppgaven kom fra. Trykk viser kildene (sitat, lenke), som «Hvor kommer dette fra» før.
struct KildeLinje: View {
    @EnvironmentObject var store: Store
    let task: TaskRow
    @State private var apen = skjermtestApen
    var body: some View {
        let kilder = task.src ?? []
        let forste = kilder.first
        let hvor = store.kildeKort(task)?.0
        let tekst = ["Fra " + (forste?.who ?? hvor ?? "Claude"), forste?.at].compactMap { $0 }.joined(separator: " · ")
        VStack(alignment: .leading, spacing: 6) {
            Button { if !kilder.isEmpty { withAnimation(.snappy) { apen.toggle() } } } label: {
                HStack(spacing: 4) {
                    Image(systemName: store.kildeKort(task)?.1 ?? "sparkles")
                    Text(tekst).fixedSize(horizontal: false, vertical: true)
                    if !kilder.isEmpty {
                        Image(systemName: "chevron.right").font(.caption2.weight(.semibold))
                            .rotationEffect(.degrees(apen ? 90 : 0))
                    }
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if apen {
                ForEach(kilder, id: \.self) { s in
                    VStack(alignment: .leading, spacing: 3) {
                        let meta = [s.at, s.who, s.k].compactMap { $0 }.joined(separator: " · ")
                        if !meta.isEmpty { Text(meta).font(.caption).foregroundStyle(.secondary) }
                        if let q = s.q { Text("«\(q)»").italic().font(.subheadline).fixedSize(horizontal: false, vertical: true) }
                        if let brev = s.brevLenke {
                            // E-posten åpnes i Brev, der Tor svarer og arkiverer. Gmail i nettleseren bare som reserve
                            // når Brev ikke er installert (fl-gjoreliste-01).
                            if let tt = s.t { Text(tt).font(.subheadline).fixedSize(horizontal: false, vertical: true) }
                            ApneIBrev(brev: brev, reserve: s.url.flatMap(URL.init(string:)))
                        } else if let u = s.url, let url = URL(string: u) {
                            Link(s.t ?? "Åpne", destination: url).font(.subheadline)
                        } else if let tt = s.t {
                            Text(tt).font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
            }
        }
    }
}

/// «Ikke før kl.» på én rad: bryter, og klokkeslettet når den er på.
struct IkkeForKlRad: View {
    @EnvironmentObject var store: Store
    let task: TaskRow
    var body: some View {
        LabeledContent("Ikke før kl.") {
            HStack(spacing: 8) {
                if task.kl != nil {
                    DatePicker("Tidspunkt", selection: Binding(get: { Self.tid(task.kl) },
                                                               set: { d in Task { await store.setTime(task, Self.hhmm(d)) } }),
                               displayedComponents: .hourAndMinute)
                        .labelsHidden()
                }
                Toggle("Ikke før kl.", isOn: Binding(get: { task.kl != nil },
                                                     set: { on in Task { await store.setTime(task, on ? (task.kl ?? "18:00") : nil) } }))
                    .labelsHidden()
            }
        }
    }
    static func tid(_ kl: String?) -> Date {
        let hm = (kl ?? "18:00").split(separator: ":").compactMap { Int($0) }
        return Calendar.current.date(bySettingHour: hm.first ?? 18, minute: hm.count > 1 ? hm[1] : 0, second: 0, of: Date()) ?? Date()
    }
    static func hhmm(_ d: Date) -> String {
        let c = Calendar.current.dateComponents([.hour, .minute], from: d)
        return String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
    }
}

/// «Gjentas» på én rad, med de samme valgene som før.
struct GjentasRad: View {
    @EnvironmentObject var store: Store
    let task: TaskRow
    var body: some View {
        Picker("Gjentas", selection: Binding(get: { task.e ?? 0 }, set: { v in Task { await store.setRepeat(task, v == 0 ? nil : v) } })) {
            Text("Aldri").tag(0)
            ForEach(Gjentas.valg, id: \.dager) { v in Text(v.navn).tag(v.dager) }
            if let e = task.e, !Gjentas.valg.contains(where: { $0.dager == e }) { Text(Gjentas.navn(e)).tag(e) }
        }
    }
}

/// Valgene i menyer (langt trykk, høyreklikk og poengkapselen).
struct PrioritetMenyvalg: View {
    @EnvironmentObject var store: Store
    let task: TaskRow
    var body: some View {
        let p = store.prioritet(task)
        Button { Task { await store.hev(task) } } label: {
            Label(p == .hevet ? "Hevet – trykk for normal" : "Hev", systemImage: p == .hevet ? "checkmark" : "arrow.up")
        }
        Button { Task { await store.demp(task) } } label: {
            Label(p == .dempet ? "Dempet – trykk for normal" : "Demp", systemImage: p == .dempet ? "checkmark" : "arrow.down")
        }
    }
}


// MARK: - Siden sist: hvilke oppgaver ga poengene (Tor 15.12.2026, skisse B)

/// Oppgaver som ble gjort mens appen var borte (Påminnelser, Regnskap, Brev, husarbeid …) står øverst i lista
/// som avkryssede, grønne rader mens tallet teller opp, og klapper så sammen én etter én – som når Tor krysser av selv.
/// Trykk på en rad åpner oppgaven. Vises én gang per «siden sist».
struct SidenSistKort: View {
    @EnvironmentObject var store: Store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var synlige: [SidenSistRad] = []
    /// Hvilke «siden sist» som alt er vist, så radene ikke kommer igjen når lista tegnes på nytt
    private static var vist = Set<String>()

    var body: some View {
        Group {
            if !synlige.isEmpty {
                Section {
                    ForEach(synlige) { r in rad(r) }
                }
            }
        }
        .task(id: nokkel) { await spill() }
    }

    private var nokkel: String {
        guard let s = store.sidenSist, s.ny, s.dag == store.today, let r = s.rader, !r.isEmpty else { return "" }
        return "\(s.dag)-\(s.fra)-\(s.til)"
    }

    private func spill() async {
        guard !nokkel.isEmpty, !Self.vist.contains(nokkel), let rader = store.sidenSist?.rader else { return }
        Self.vist.insert(nokkel)
        synlige = rader
        // Tallet teller opp i ca. 1,6 sekunder; radene står til det er ferdig, så klapper de sammen én og én
        try? await Task.sleep(for: .seconds(reduceMotion ? 3 : 2.2 + Double(min(rader.count, 6)) * 0.15))
        while !synlige.isEmpty {
            if Task.isCancelled { synlige = []; return }
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.35)) { _ = synlige.removeFirst() }
            try? await Task.sleep(for: .seconds(reduceMotion ? 0 : 0.45))
        }
    }

    private func rad(_ r: SidenSistRad) -> some View {
        Button {
            if let id = r.oppgave { store.openTaskId = id }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.title2).foregroundStyle(accent)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(r.tittel).foregroundStyle(.primary).fixedSize(horizontal: false, vertical: true)
                    Text(r.kilde).font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                Text("+\(r.pts)")
                    .font(.caption.weight(.semibold)).monospacedDigit()
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(accent.opacity(0.15), in: Capsule())
                    .foregroundStyle(accent)
            }
            .padding(.vertical, 2)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowBackground(accent.opacity(0.12))
        .transition(.asymmetric(insertion: .opacity, removal: .move(edge: .top).combined(with: .opacity)))
        .accessibilityLabel("Gjort: \(r.tittel), \(r.kilde), pluss \(r.pts) poeng")
    }
}

// MARK: - Hjemme-ringen (Tor 18.12.2026)

/// Liten ring i poengtoppen: husarbeid gjort i dag mot dagens mål (1 på arbeidsdager, 3 på fridager).
/// Egen ring, så e-post ikke kan fylle den. Full ring gir +25 (databasen legger inn wins «hjemme-<dag>»).
struct HjemmeRing: View {
    @EnvironmentObject var store: Store
    var farge: Color = accent

    var body: some View {
        let s = store.hjemmeStatus()
        let full = s.gjort >= s.mal
        let andel = min(1, Double(s.gjort) / Double(max(1, s.mal)))
        // Større ring uten ordet «Hjemme» under (Tor 19.12.2026, skisse A): huset sier hva den er
        ZStack {
            Circle().stroke(farge.opacity(0.2), lineWidth: 7)
            Circle().trim(from: 0, to: andel)
                .stroke(farge, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 1) {
                Image(systemName: full ? "house.fill" : "house").font(.subheadline)
                Text("\(min(s.gjort, s.mal))/\(s.mal)").font(.footnote.weight(.semibold)).monospacedDigit()
            }
        }
        .frame(width: 70, height: 70)
        .foregroundStyle(farge)
        .animation(.spring(duration: 0.45), value: s.gjort)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(full ? "Hjemme-målet er nådd" : "Hjemme: \(s.gjort) av \(s.mal) husarbeid i dag")
    }
}

// MARK: - Kortet «Klar til å trykke» (Tor 18.12.2026)

/// Står midt i lista (etter de tre første oppgavene). Viser et aktivt steg i en oppdelt oppgave, eller en oppgave som har
/// ligget 14 dager eller mer og har forslag fra Claude. To likestilte knapper med ferdige handlinger, en grå linje med hva
/// Claude bygger på, og resten bak ⋯ (Gjør noe annet, Del opp …). Sirkelen krysser av. Bare ett kort om gangen (Tor 18.12.2026).
struct KlarKort: View {
    @EnvironmentObject var store: Store
    @Environment(\.openURL) private var openURL
    let task: TaskRow
    var apne: () -> Void
    @State private var nyKontakt = false
    /// Kompakt som standard. Ett trykk hvor som helst på kortet åpner ALT på én gang (stegene, notatet, knappene og
    /// «Si noe»-feltet), neste trykk lukker alt (Tor 22.12.2026). Aldri to utvidelser som slår av hverandre.
    private var utvidet: Bool { store.klarApen.contains(task.id) }
    @State private var huket = false

    var body: some View {
        let h = store.handlinger(task)
        let steg = store.kjedeSteg(task)
        VStack(alignment: .leading, spacing: 8) {
            // ⋯ oppe i overskriften, så knapperaden får plass (Tor 18.12.2026)
            HStack(alignment: .firstTextBaseline) {
                Label("Klar til å trykke · \(store.klarKontekst(task))", systemImage: "sparkles")
                    .labelStyle(TettLabel())
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(accent)
                    .allowsHitTesting(false)   // tekstene slipper trykket gjennom til kortet under
                Spacer(minLength: 4)
                if !h.isEmpty {
                    Button { veksle() } label: {
                        Image(systemName: "chevron.down").font(.subheadline.weight(.semibold))
                            .rotationEffect(.degrees(utvidet ? 180 : 0))
                    }
                    .buttonStyle(.borderless).tint(accent)
                    .accessibilityLabel(utvidet ? "Lukk" : "Vis alt om oppgaven")
                }
                menyKnapp(h)
            }
            HStack(alignment: .top, spacing: 10) {
                // Haken fylles og blir stående et øyeblikk før kortet glir ut, som på radene (Tor 21.12.2026: «poppet vekk»)
                Button {
                    guard !huket else { return }
                    withAnimation(.spring(duration: 0.35, bounce: 0.45)) { huket = true }
                    Haptikk.suksess()
                    Task {
                        try? await Task.sleep(for: .seconds(0.9))
                        await store.complete(task)
                        if store.tasks.first(where: { $0.id == task.id }).map(store.isOpenIgnoringTime) ?? false { huket = false }
                    }
                } label: {
                    Image(systemName: huket ? "checkmark.circle.fill" : "circle").font(.title3)
                        .foregroundStyle(huket ? AnyShapeStyle(accent) : AnyShapeStyle(.secondary))
                        .contentTransition(.symbolEffect(.replace))
                        .symbolEffect(.bounce, value: huket)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Gjort")
                // Etter Angre kom kortet tilbake med haken på og kunne ikke krysses av igjen, som radene før 14.12
                // (kontroll 22.12.2026)
                .onAppear { huket = false }
                .onChange(of: task.done == true || task.dropped == true) { _, lukket in if !lukket { huket = false } }
                // ⓘ ved feltet åpner hele oppgaven (Tor 19.12.2026)
                Button { veksle() } label: {
                    // Kuttes aldri med «…» (Tor 19.12.2026: «Send medlemsmailen for de…»)
                    Text(task.t).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                        .strikethrough(huket, color: .secondary)
                        .opacity(huket ? 0.45 : 1)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)
                Text("+\(store.pts(task))")
                    .font(.caption.weight(.semibold)).monospacedDigit()
                    .padding(.horizontal, 7).padding(.vertical, 2)
                    .background(accent.opacity(0.15), in: Capsule())
                    .foregroundStyle(accent)
                    .allowsHitTesting(false)
            }
            if let n = task.steg, let av = task.steg_av {
                Button { veksle() } label: {
                    Label("Steg \(n) av \(av)", systemImage: utvidet ? "chevron.down" : "chevron.right")
                        .labelStyle(TettLabel())
                        .font(.caption.weight(.medium))
                }
                .buttonStyle(.plain)
                .foregroundStyle(accent)
                .padding(.leading, 30)
                if utvidet, steg.count > 1 {
                    // Alle stegene i rekkefølge, også det han er på (Tor 22.12.2026: «ser ut som om jeg har gått glipp av noe»)
                    VStack(alignment: .leading, spacing: 5) {
                        ForEach(steg) { s in stegLinje(s) }
                    }
                    .padding(.leading, 30)
                    .allowsHitTesting(false)
                    .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            if utvidet, let notat = task.w?.trimmingCharacters(in: .whitespacesAndNewlines), !notat.isEmpty {
                // Hva dette steget går ut på. Hele notatet, i vanlig farge og ett punkt per setning – aldri en tekstvegg.
                let d = Store.venterDeler(notat)
                VStack(alignment: .leading, spacing: 4) {
                    Text(d.kort).fixedSize(horizontal: false, vertical: true)
                    ForEach(Array(d.punkter.enumerated()), id: \.offset) { _, p in
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text("•").foregroundStyle(.secondary)
                            Text(p).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .font(.subheadline)
                .padding(.leading, 30)
                .allowsHitTesting(false)
                .transition(.move(edge: .top).combined(with: .opacity))
            }
            if utvidet {
                // Knappene brytes aldri over to linjer (Tor 18.12.2026): får de ikke plass side om side, står de under hverandre
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        ForEach(h) { f in knapp(f) }
                        Spacer(minLength: 0)
                    }
                    VStack(alignment: .leading, spacing: 8) { ForEach(h) { f in knapp(f) } }
                }
                .transition(.move(edge: .top).combined(with: .opacity))
                if let hv = h.first?.hvorfor, !hv.isEmpty {
                    Text(hv).font(.caption).foregroundStyle(.secondary)
                        .allowsHitTesting(false)   // trykket går til kortet under, som de andre tekstene
                        .transition(.opacity)
                }
            }
            SiNoeFelt(task: task, alltid: false, iKort: utvidet, apne: apne)
        }
        .padding(12)
        // Lys grønn bunn i tillegg til rammen, så kortet skiller seg tydelig fra vanlige rader (Tor 21.12.2026)
        .background {
            // Hele kortet er én knapp under innholdet. Sirkelen, ⋯, knappene og feltet ligger over og har sine egne trykk;
            // VoiceOver bruker tittelen.
            Button { veksle() } label: {
                RoundedRectangle(cornerRadius: 14).fill(accent.opacity(0.07)).contentShape(RoundedRectangle(cornerRadius: 14))
            }
            .buttonStyle(.plain)
            .accessibilityHidden(true)
        }
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(accent, lineWidth: 1.5))
        #if os(iOS)
        .sheet(isPresented: $nyKontakt) {
            let f = h.first { $0.tlf != nil }
            NyKontaktArk(navn: f?.navn ?? "", tlf: f?.tlf ?? "")
        }
        #endif
    }

    private func veksle() {
        withAnimation(.snappy) {
            if store.klarApen.remove(task.id) == nil { store.klarApen.insert(task.id) }
        }
    }

    /// Ett steg i kortet: gjort med hake, det han er på i fet skrift, resten i grått.
    private func stegLinje(_ s: TaskRow) -> some View {
        let na = s.id == task.id, gjort = s.done == true
        return HStack(alignment: .firstTextBaseline, spacing: 6) {
            Group {
                if gjort { Image(systemName: "checkmark") } else { Text("\(s.steg ?? 0)").monospacedDigit() }
            }
            .frame(minWidth: 14)
            Text(s.t).strikethrough(gjort || s.dropped == true).fixedSize(horizontal: false, vertical: true)
        }
        .font(.caption.weight(na ? .bold : .regular))
        .foregroundStyle(na ? AnyShapeStyle(accent) : AnyShapeStyle(.secondary))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Steg \(s.steg ?? 0): \(s.t)" + (gjort ? ", gjort" : (na ? ", dette er du på nå" : "")))
    }

    /// To likestilte knapper (ingen uthevet): teksten fra Claude, ellers etter typen.
    private func knapp(_ f: Forslag) -> some View {
        // Symbol bare når det sier noe (e-post, ring, åpne); ingen hake på «annet» (Tor 18.12.2026)
        let (navn, symbol): (String, String?) = {
            switch f.type ?? "" {
            case "epost": return (f.knapp ?? "E-post", "envelope")
            case "ring": return (f.knapp ?? "Ring", "phone")
            case "lenke": return (f.knapp ?? "Åpne", "safari")
            default: return (f.knapp ?? (f.lenke != nil ? "Åpne" : "Godkjenn"), f.lenke != nil ? "safari" : nil)
            }
        }()
        // KnappEtikett, ikke Label: Label ble en høy pille uten tekst (Tor 18.12.2026, femte gang – se KnappEtikett).
        // Samme skriftstørrelse som oppgavene i lista, ikke større (Tor 18.12.2026).
        return Button { utfor(f) } label: { KnappEtikett(tekst: navn, symbol: symbol, hoyde: 32).font(.subheadline) }
            .buttonStyle(.bordered).tint(accent)
    }

    private func menyKnapp(_ h: [Forslag]) -> some View {
        Menu { meny(h) } label: { Image(systemName: "ellipsis.circle").font(.title3) }
            .accessibilityLabel("Flere valg")
    }

    private func utfor(_ f: Forslag) { utforForslag(f, task: task, store: store, openURL: openURL) }

    #if os(macOS)
    /// Lager et kontaktkort (.vcf) med navn og nummer, som nettsiden, og åpner det – Kontakter spør om det skal lagres.
    private func lagreKontaktMac(navn: String, tlf: String) {
        let deler = navn.split(separator: " ")
        let fornavn = deler.first.map(String.init) ?? "", etternavn = deler.dropFirst().joined(separator: " ")
        let vc = "BEGIN:VCARD\nVERSION:3.0\nN:\(etternavn);\(fornavn);;;\nFN:\(navn)\nTEL;TYPE=CELL:\(tlf)\nEND:VCARD\n"
        let fil = (navn.isEmpty ? "kontakt" : navn).replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(fil + ".vcf")
        guard (try? vc.write(to: url, atomically: true, encoding: .utf8)) != nil else { return }
        NSWorkspace.shared.open(url)
    }
    #endif

    @ViewBuilder private func meny(_ h: [Forslag]) -> some View {
        // Ikke «Åpne oppgaven» her: trykk på kortet åpner den allerede (Tor 18.12.2026)
        #if os(iOS)
        if h.contains(where: { $0.tlf != nil }) {
            Button { nyKontakt = true } label: { Label("Lagre i Kontakter", systemImage: "person.crop.circle.badge.plus") }
        }
        #else
        // Mac: samme valg som på iPhone og nettsiden – et kontaktkort som åpnes i Kontakter (feiljakt 20.12.2026)
        if let f = h.first(where: { $0.tlf != nil }), let tlf = f.tlf {
            Button { lagreKontaktMac(navn: f.navn ?? "", tlf: tlf) } label: { Label("Lagre i Kontakter", systemImage: "person.crop.circle.badge.plus") }
        }
        #endif
        if task.kjede_id == nil {
            if store.delOppPlan(task) != nil {
                Button { Task { _ = await store.delOpp(task) } } label: { Label("Del opp", systemImage: "square.split.2x1") }
            } else if let f = h.first {
                Button {
                    Task { await store.settForslag(task, f.id, status: "del_opp", tekst: "Claude deler den opp i neste kjøring.") }
                } label: { Label("Del opp", systemImage: "square.split.2x1") }
            }
        }
        Button { Task { await store.leggBortLenge(task, ubestemt: false) } } label: {
            Label("Legg bort noen uker", systemImage: "moon")
        }
        Divider()
        Button(role: .destructive) { Task { await store.drop(task) } } label: { Label("Stryk", systemImage: "xmark") }
    }
}

#if os(iOS)
/// Apples eget «Ny kontakt»-ark med navn og nummer fylt ut. Tor trykker Ferdig selv.
struct NyKontaktArk: UIViewControllerRepresentable {
    let navn: String
    let tlf: String
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UINavigationController {
        let k = CNMutableContact()
        let deler = navn.split(separator: " ")
        k.givenName = deler.first.map(String.init) ?? ""
        k.familyName = deler.dropFirst().joined(separator: " ")
        k.phoneNumbers = [CNLabeledValue(label: CNLabelPhoneNumberMobile, value: CNPhoneNumber(stringValue: tlf))]
        let vc = CNContactViewController(forNewContact: k)
        vc.delegate = context.coordinator
        return UINavigationController(rootViewController: vc)
    }
    func updateUIViewController(_ uiViewController: UINavigationController, context: Context) {}
    func makeCoordinator() -> Koordinator { Koordinator { dismiss() } }

    final class Koordinator: NSObject, CNContactViewControllerDelegate {
        let ferdig: () -> Void
        init(_ ferdig: @escaping () -> Void) { self.ferdig = ferdig }
        func contactViewController(_ viewController: CNContactViewController, didCompleteWith contact: CNContact?) { ferdig() }
    }
}
#endif

// MARK: - «Si noe om denne» (Tor 18.12.2026)
// KI er gøy (Tor: «gjør det GØY å bruke appen! KI er GØY» – men ikke slotmaskin): mens Claude jobber er raden låst
// grønn og sirkelen en spinnende grønn ring; når valgene er klare spretter ringen til en gave, raden rister lett og
// telefonen gir et dunk; boksen åpner seg som en «lootbox light» med et glimt, og valgene glir inn ett og ett.
// Sveip bort det som ikke passer. Ta så mange du vil; «Ferdig» lukker boksen.

/// Spinnende grønn ring i stedet for sirkelen mens Claude jobber.
struct SiRing: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var storrelse: CGFloat = 22
    @State private var snu = false
    var body: some View {
        ZStack {
            Circle().stroke(accent.opacity(0.25), lineWidth: 3)
            Circle().trim(from: 0, to: 0.3)
                .stroke(accent, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(snu ? 360 : 0))
        }
        .frame(width: storrelse, height: storrelse)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.linear(duration: 0.9).repeatForever(autoreverses: false)) { snu = true }
        }
        .accessibilityLabel("Claude jobber med den")
    }
}

/// Gaven som spretter fram når valgene er klare.
struct SiGave: View {
    var storrelse: CGFloat = 22
    @State private var inne = false
    var body: some View {
        ZStack {
            Circle().fill(accentFyll)
            Image(systemName: "gift.fill").font(.caption2.weight(.bold)).foregroundStyle(.white)
        }
        .frame(width: storrelse, height: storrelse)
        .scaleEffect(inne ? 1 : 0.3)
        .onAppear { withAnimation(.spring(duration: 0.55, bounce: 0.55)) { inne = true } }
        .accessibilityLabel("Valgene er klare")
    }
}

/// Liten risting på raden når valgene blir klare (to ganger, svakt).
struct SiRist: ViewModifier {
    let puls: Int
    func body(content: Content) -> some View {
        content.phaseAnimator([0.0, -1.4, 1.4, -1.0, 1.0, 0.0], trigger: puls) { c, v in
            c.rotationEffect(.degrees(v))
        } animation: { _ in .easeInOut(duration: 0.09) }
    }
}

/// Linja under tittelen på raden: «Claude jobber med den» / «3 valg klare» / feil med «Prøv igjen».
struct SiMerke: View {
    @EnvironmentObject var store: Store
    let task: TaskRow
    /// Sender runden til Claude en gang til. En ny feil vises i banneret, og «Prøv igjen» der sender på nytt.
    @MainActor static func sendIgjen(_ store: Store, _ t: TaskRow, _ r: SiRad) async {
        do { try await store.siSend(t, r.tekst, forrige: r) }
        catch { store.visFeil("Fikk ikke sendt til Claude.", error) { await SiMerke.sendIgjen(store, t, r) } }
    }
    var body: some View {
        if let r = store.siFor(task.id) {
            switch r.status ?? "" {
            case "jobber":
                Label("Claude jobber med den", systemImage: "sparkles")
                    .labelStyle(TettLabel())
                    .font(.caption.weight(.medium)).foregroundStyle(accent)
                    .transition(.opacity)
            case "klar":
                let n = store.siSynlige(r).filter { !(r.valgte ?? []).contains($0.nr) }.count
                Label(n == 1 ? "1 valg klart" : "\(n) valg klare", systemImage: "sparkles")
                    .labelStyle(TettLabel())
                    .font(.caption.weight(.semibold)).foregroundStyle(.white)
                    .padding(.horizontal, 8).padding(.vertical, 2)
                    .background(accentFyll, in: Capsule())
                    .transition(.scale.combined(with: .opacity))
            default:
                HStack(spacing: 6) {
                    Label("Claude fikk det ikke til", systemImage: "exclamationmark.triangle")
                        .labelStyle(TettLabel())
                        .font(.caption).foregroundStyle(.orange)
                    Button("Prøv igjen") {
                        // En ny feil vises i banneret med tjeneste og kode (før try?, så ingenting skjedde, gk-gjoreliste-1-11)
                        let oppgave = task, runde = r
                        Task { await Self.sendIgjen(store, oppgave, runde) }
                    }
                    .font(.caption.weight(.semibold)).buttonStyle(.borderless)
                }
            }
        }
    }
}

/// Boksen med valgene – «lootbox light».
struct SiValgBoks: View {
    @EnvironmentObject var store: Store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let task: TaskRow
    let rad: SiRad
    @State private var synlig = 0          // hvor mange valg som har glidd inn
    @State private var glimt = false
    @State private var fortell = false
    /// Gli inn ett og ett bare når valgene nettopp ble klare mens Tor så på (se .task under). Ellers står boksen
    /// ferdig fra første bilde, også når den rulles inn på skjermen.
    private var animer: Bool { !reduceMotion && (store.siPuls[task.id] ?? 0) > 0 && !store.siVist.contains(rad.id) }

    var body: some View {
        let liste = store.siSynlige(rad)
        VStack(alignment: .leading, spacing: 7) {
            // Ingen hjelpetekst om sveip – det er logisk (Tor 18.12.2026)
            Label("Claude foreslår", systemImage: "sparkles").labelStyle(TettLabel()).font(.caption.weight(.semibold)).foregroundStyle(accent)
                // «Fortell mer» som feilet: feltet åpnes igjen med teksten og feilen (feiljakt 20.12.2026)
                .onAppear { if store.siFeil[task.id] != nil { fortell = true } }
            ForEach(Array(liste.enumerated()), id: \.element.nr) { pos, e in
                if pos < synlig || !animer { Divider() }
                // Har boksen alt glidd inn én gang, står valgene der med en gang når raden rulles inn igjen (Tor 19.12.2026)
                if pos < synlig || !animer {
                    SiValgRad(task: task, rad: rad, nr: e.nr, valg: e.v, valgt: (rad.valgte ?? []).contains(e.nr))
                        .transition(.asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity),
                                                removal: .move(edge: .leading).combined(with: .opacity)))
                }
            }
            if fortell {
                SiInput(task: task, forrige: rad, plassholder: "Fortell Claude mer")
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
            HStack {
                Button { withAnimation(.snappy) { fortell.toggle() } } label: {
                    Label("Fortell mer", systemImage: "text.bubble")
                        .labelStyle(TettLabel())
                }
                Spacer()
                Button {
                    // Én bevegelse: boksen lukkes og det som venter på Ferdig gjøres samtidig. Før lukket boksen seg
                    // først og lista hoppet etterpå – det hakket (feiljakt 21.12.2026).
                    // Lista og feltet har egne animasjoner på hva som vises, så ingen withAnimation rundt.
                    Task { await store.siFerdig(task, rad) }
                } label: {
                    Label("Ferdig", systemImage: "checkmark")
                }
                .fontWeight(.semibold)
            }
            .font(.caption)
            .buttonStyle(.borderless)
            .tint(accent)
            .padding(.top, 2)
        }
        // Ingen egen ramme: valgene er rader med tynne skillelinjer inne i kortet (Tor 19.12.2026, redesign)
        .padding(.vertical, 6)
        .background(alignment: .leading) {
            // Glimtet som går over boksen når den åpnes
            GeometryReader { g in
                LinearGradient(colors: [.clear, .white.opacity(0.35), .clear], startPoint: .leading, endPoint: .trailing)
                    .frame(width: g.size.width * 0.35)
                    .offset(x: glimt ? g.size.width * 1.2 : -g.size.width * 0.5)
                    .allowsHitTesting(false)
            }
            .clipped()
        }
        .clipShape(Rectangle())
        .animation(.spring(duration: 0.4, bounce: 0.25), value: liste.map(\.nr))
        .task(id: rad.id) {
            // Valgene glir inn bare når de nettopp ble klare mens Tor så på. Rulles boksen inn på skjermen, står den
            // ferdig utvidet med en gang – ellers vokste den under rullingen og lista hakket (feiljakt 21.12.2026).
            guard animer else { synlig = liste.count; store.siVist.insert(rad.id); return }
            withAnimation(.easeOut(duration: 0.8).delay(0.15)) { glimt = true }
            for i in 1...max(1, liste.count) {
                try? await Task.sleep(for: .seconds(i == 1 ? 0.15 : 0.2))
                withAnimation(.spring(duration: 0.4, bounce: 0.3)) { synlig = i }
            }
            store.siVist.insert(rad.id)
        }
    }
}

/// Ett valg: trykk = gjør det (grønn hake, boksen står), sveip til siden = bort.
struct SiValgRad: View {
    @EnvironmentObject var store: Store
    let task: TaskRow
    let rad: SiRad
    let nr: Int
    let valg: SiValg
    let valgt: Bool
    @State private var dx: CGFloat = 0

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
        Button {
            Haptikk.valg()
            // Trykk igjen på et valgt forslag angrer det (Tor 21.12.2026)
            if valgt { Task { await store.siAngreValg(task, rad, nr) } } else { Task { await store.siVelg(task, rad, nr) } }
        } label: {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: valgt ? "checkmark.circle.fill" : valg.symbol)
                .foregroundStyle(accent).frame(width: 18)
                .contentTransition(.symbolEffect(.replace))
            VStack(alignment: .leading, spacing: 2) {
                // «mandag 21.12» blir «i dag» når det er i dag (Tor 21.12.2026)
                Text(store.relativDager(valg.tittel)).font(.subheadline.weight(.semibold)).foregroundStyle(valgt ? accent : .primary)
                if let b = valg.beskrivelse, !b.isEmpty { Text(store.relativDager(b)).font(.caption).foregroundStyle(.secondary) }
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
        }
        .buttonStyle(.plain)
        // Synlig «forkast» (Tor 21.12.2026: «kunne forkaste forslaget ditt») – sveip gjør det samme
            if !valgt {
                Button {
                    Haptikk.valg()
                    withAnimation(.easeOut(duration: 0.2)) { dx = 500 }
                    Task { try? await Task.sleep(for: .seconds(0.2)); await store.siSveip(rad, nr) }
                } label: {
                    Image(systemName: "xmark").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        .frame(width: 28, height: 28).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Forkast forslaget")
            }
        }
        .offset(x: dx)
        .opacity(1 - min(0.6, abs(dx) / 220))
        #if os(iOS)
        // Sveipet fanger bare sideveis bevegelse. DragGesture stjal den loddrette rullingen, så lista hang når Tor
        // begynte å rulle på kortet (Tor 19.12.2026).
        .gesture(SideSveip(endret: { if !valgt { dx = $0 } }, slutt: slutt))
        #else
        .simultaneousGesture(
            DragGesture(minimumDistance: 15)
                .onChanged { g in if abs(g.translation.width) > abs(g.translation.height) && !valgt { dx = g.translation.width } }
                .onEnded { g in slutt(g.translation.width) }
        )
        #endif
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(named: "Fjern forslaget") { Task { await store.siSveip(rad, nr) } }
    }

    private func slutt(_ b: CGFloat) {
        if abs(b) > 90 && !valgt {
            withAnimation(.easeOut(duration: 0.2)) { dx = b > 0 ? 500 : -500 }
            Haptikk.valg()
            Task { try? await Task.sleep(for: .seconds(0.2)); await store.siSveip(rad, nr) }
        } else {
            withAnimation(.spring(duration: 0.3)) { dx = 0 }
        }
    }
}

#if os(iOS)
/// Sideveis sveip som slipper loddrett rulling forbi: starter bare når fingeren går mer til siden enn opp/ned.
struct SideSveip: UIGestureRecognizerRepresentable {
    var endret: (CGFloat) -> Void
    var slutt: (CGFloat) -> Void

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let p = UIPanGestureRecognizer()
        p.delegate = context.coordinator
        return p
    }
    func makeCoordinator(converter: CoordinateSpaceConverter) -> Koordinator { Koordinator() }
    func handleUIGestureRecognizerAction(_ r: UIPanGestureRecognizer, context: Context) {
        let x = r.translation(in: r.view).x
        switch r.state {
        case .changed: endret(x)
        case .ended, .cancelled, .failed: slutt(x)
        default: break
        }
    }

    final class Koordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
            guard let p = g as? UIPanGestureRecognizer else { return true }
            let v = p.velocity(in: p.view)
            return abs(v.x) > abs(v.y) * 1.5
        }
    }
}
#endif

/// Ruller lista så en oppgave står øverst (Tor 19.12.2026: feltet havnet bak tastaturet). Settes av lista.
extension EnvironmentValues {
    @Entry var rullTil: ((String) -> Void)? = nil
}

/// Feltet der Tor skriver. Sendes med en gang; han kan gjøre noe annet mens Claude jobber.
struct SiInput: View {
    @EnvironmentObject var store: Store
    @Environment(\.rullTil) private var rullTil
    @FocusState private var fokus: Bool
    let task: TaskRow
    var forrige: SiRad? = nil
    var plassholder = "Si noe om denne"
    /// Får fokus med en gang (når feltet spretter ut ved trykk på oppgaven)
    var autofokus = false
    /// I «Klar til å trykke»-kortet: feiler sendingen, åpnes kortet igjen så teksten og feilen synes
    var iKort = false
    /// Knapp ved feltet som åpner hele oppgaven med alle detaljene (Tor 19.12.2026)
    var apne: (() -> Void)? = nil
    @State private var tekst = ""
    @State private var feil: String?
    @State private var sender = false
    /// Kladden for dette feltet: det Tor har skrevet, står der igjen når feltet lukkes og åpnes (som på nettsiden, kontroll 22.12.2026)
    private var kladd: String { forrige == nil ? task.id : task.id + "·mer" }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let f = feil {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange)
                    Text(f).font(.caption).foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                    Button("Prøv igjen") { send() }.font(.caption.weight(.semibold)).buttonStyle(.borderless)
                }
            }
            HStack(alignment: .bottom, spacing: 6) {
                // Uten etikett: i et Mac-skjema ble «Si noe om denne» en etikett til venstre og selve feltet en tom
                // stripe til høyre, så det ikke gikk an å klikke og skrive (Tor 21.12.2026)
                TextField("", text: $tekst, prompt: Text(plassholder), axis: .vertical)
                    .labelsHidden()
                    .textFieldStyle(.plain)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .lineLimit(1...4)
                    .font(.subheadline)
                    .focused($fokus)
                    .onAppear {
                        hentFeil()
                        if tekst.isEmpty { tekst = SiKladd.les(kladd) }
                        if autofokus { fokus = true }
                    }
                    .onChange(of: store.siFeil[task.id]) { _, _ in hentFeil() }
                    // Enter-tasten heter Send og sender (Tor 19.12.2026). I et felt som brytes linjer, blir Enter
                    // et linjeskift – det fanges og sendes i stedet.
                    .submitLabel(.send)
                    .onSubmit(send)
                    .onChange(of: tekst) { _, ny in
                        // Autokorrektur kan legge ordet tilbake i feltet rett etter Send: det er sendt og skal ikke bli kladd
                        // (kontroll 22.12.2026)
                        if !sender || fokus || ny.isEmpty { SiKladd.lagre(kladd, ny) }
                        guard ny.contains("\n") else { return }
                        tekst = ny.replacingOccurrences(of: "\n", with: "")
                        send()
                    }
                    // Når Tor begynner å skrive, rulles oppgaven helt opp, så feltet ikke havner bak tastaturet
                    .onChange(of: fokus) { _, f in
                        // Mister feltet fokus (rulling, Lukk tastaturet, trykk et annet sted) og er det tomt, lukkes det (Tor 19.12.2026)
                        if !f, tekst.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, store.siSkriv == task.id {
                            withAnimation(.spring(duration: 0.35)) { store.siSkriv = nil }
                        }
                        guard f, let rullTil else { return }
                        let id = task.id
                        Task { try? await Task.sleep(for: .seconds(0.35)); rullTil(id) }
                    }
                Button(action: send) {
                    if sender { ProgressView().controlSize(.small) } else {
                        Image(systemName: "arrow.up.circle.fill").font(.title2)
                    }
                }
                .buttonStyle(.plain)
                .foregroundStyle(tekst.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? Color.secondary : accent)
                .accessibilityLabel("Send til Claude")
                if let apne {
                    Button { store.siSkriv = nil; apne() } label: {
                        Image(systemName: "info.circle").font(.title2)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(accent)
                    .accessibilityLabel("Åpne oppgaven")
                }
            }
            .padding(.vertical, 5).padding(.horizontal, 10)
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.secondary.opacity(0.35), lineWidth: 0.5))
        }
    }

    private func send() {
        let t = tekst.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, !sender else { return }
        sender = true; feil = nil
        // Feltet tømmes og tastaturet lukkes med en gang; «Claude jobber med den» vises før serveren svarer
        // (Tor 19.12.2026). Feiler det, kommer teksten tilbake i feltet.
        fokus = false
        SiKladd.lagre(kladd, "")   // feltet kan være borte før onChange rekker å tømme kladden
        withAnimation(.spring(duration: 0.4)) { tekst = ""; if store.siSkriv == task.id { store.siSkriv = nil } }
        let oppgave = task, f = forrige
        Task {
            do {
                try await store.siSend(oppgave, t, forrige: f)
            } catch {
                // Feltet er som regel ute av skjermen nå («Claude jobber» sto der), så teksten og feilen legges i
                // Store og hentes når feltet er tilbake. I lista åpnes feltet igjen (feiljakt 20.12.2026).
                store.siFeil[oppgave.id] = SiUtkast(tekst: t, feil: "Claude (gjoreliste-si): \(norskFeil(error))")
                if f == nil, autofokus { withAnimation(.snappy) { store.siSkriv = oppgave.id } }
                if f == nil, iKort { withAnimation(.snappy) { _ = store.klarApen.insert(oppgave.id) } }
            }
            sender = false
        }
    }

    /// Henter teksten og feilen etter en sending som feilet (se `Store.siFeil`).
    private func hentFeil() {
        guard let u = store.siFeil[task.id] else { return }
        store.siFeil[task.id] = nil
        if tekst.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { tekst = u.tekst }
        feil = u.feil
    }
}

/// Det Tor har begynt på i «Si noe om denne», per oppgave. Ligger på enheten, så det også tåler at systemet rydder bort appen.
enum SiKladd {
    private static let nokkel = "gjoreliste.siKladd"
    private static func alle() -> [String: String] { UserDefaults.standard.dictionary(forKey: nokkel) as? [String: String] ?? [:] }
    static func les(_ id: String) -> String { alle()[id] ?? "" }
    static func lagre(_ id: String, _ tekst: String) {
        var d = alle()
        let ny = tekst.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : tekst
        guard d[id] != ny else { return }
        d[id] = ny
        UserDefaults.standard.set(d, forKey: nokkel)
    }
    static func tom() { UserDefaults.standard.removeObject(forKey: nokkel) }
}

/// I kortet og øverst i oppgaven: feltet, eller status og valgene når en runde er i gang.
struct SiNoeFelt: View {
    @EnvironmentObject var store: Store
    let task: TaskRow
    /// I den åpne oppgaven står feltet alltid. I kortet vises det når kortet er åpnet (`iKort`), uten at tastaturet
    /// spretter opp – det kommer først når han trykker i feltet (Tor 22.12.2026).
    var alltid = true
    var iKort = false
    /// Åpner hele oppgaven (knappen ved feltet når det har sprettet ut fra lista)
    var apne: (() -> Void)? = nil
    var body: some View {
        Group {
            if let r = store.siFor(task.id) {
                if r.status == "klar" {
                    SiValgBoks(task: task, rad: r)
                        .transition(.scale(scale: 0.6, anchor: .top).combined(with: .opacity))
                } else if r.status == "jobber" {
                    HStack(spacing: 8) {
                        SiRing(storrelse: 16)
                        Text("Claude jobber med den – ta noe annet imens").font(.caption.weight(.medium)).foregroundStyle(accent)
                    }
                    .transition(.opacity)
                } else {
                    SiMerke(task: task)
                }
            } else if alltid || iKort {
                SiInput(task: task, iKort: !alltid, apne: alltid ? nil : apne)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.spring(duration: 0.45, bounce: 0.3), value: store.siFor(task.id)?.status)
        .animation(.spring(duration: 0.45, bounce: 0.3), value: store.siFor(task.id)?.id)
    }
}


/// En avtale i den trange ukeruta: timen og så mange hele ord som får plass på to linjer, aldri «…» (Tor 22.12.2026).
/// Hele navnet står under uka for dagen som er valgt.
struct UkeBrikke: View {
    let klokke: String?
    let tittel: String
    var body: some View {
        ViewThatFits(in: .horizontal) {
            ForEach(Array(Self.utkast(klokke, tittel).enumerated()), id: \.offset) { _, u in
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(u.linjer.enumerated()), id: \.offset) { _, l in Text(l).fixedSize() }
                }
                .font(u.liten ? .system(size: Self.liten) : .caption2)
            }
        }
    }
    #if os(macOS)
    private static let liten: CGFloat = 8
    #else
    private static let liten: CGFloat = 8.5
    #endif
    /// Alle måtene å skrive den på, flest ord først: vanlig skrift, så liten, så ett ord færre.
    static func utkast(_ klokke: String?, _ tittel: String) -> [(linjer: [String], liten: Bool)] {
        let ord = tittel.split(whereSeparator: \.isWhitespace).map(String.init)
        var ut: [(linjer: [String], liten: Bool)] = []
        for n in stride(from: min(ord.count, 5), to: 0, by: -1) {
            var del = Array(ord.prefix(n))
            if n < ord.count {   // ikke slutt på en løs parentes, strek eller et komma
                while let s = del.last, s.trimmingCharacters(in: .punctuationCharacters.union(.symbols)).isEmpty { del.removeLast() }
                if let s = del.last { del[del.count - 1] = s.trimmingCharacters(in: CharacterSet(charactersIn: "\u{28},;:–-/&")) }
            }
            if del.isEmpty { continue }
            let alt = (klokke.map { [$0] } ?? []) + del
            for liten in [false, true] {
                ut.append(([alt.joined(separator: " ")], liten))
                for i in stride(from: alt.count - 1, to: 0, by: -1) {
                    ut.append(([alt[..<i].joined(separator: " "), alt[i...].joined(separator: " ")], liten))
                }
            }
        }
        ut.append(([klokke ?? "•"], false))
        return ut
    }
}

// MARK: - Uka fra kalenderen i avtale- og kollisjonsoppgaver (Tor 19.12.2026, skisse godkjent)

/// Uka (mandag–søndag) rundt dagen oppgaven gjelder, fra Tors egne kalendere, og under den hendelsene som kolliderer
/// med en «Behold»-knapp hver. Den du ikke beholder strykes over; «Angre» tar valget tilbake.
struct UkeKort: View {
    @EnvironmentObject var store: Store
    let task: TaskRow
    let avtale: Avtale
    @Environment(\.dynamicTypeSize) private var skrift
    @State private var uke: [UkeHendelse] = []
    @State private var lastet = false
    /// Dagen Tor har trykket på: alt som står den dagen vises med hele teksten under uka (feiljakt 22.12.2026)
    @State private var apenDag: String?
    /// Dagen som vises under uka: den han har trykket på, ellers den Claude foreslår (Tor 22.12.2026)
    private var visDag: String { apenDag ?? senter }

    private static let ukedager = ["ma", "ti", "on", "to", "fr", "lø", "sø"]

    /// Kalenderne Tor har slått av i ukevisningen (Innstillinger › Lista, Tor 21.12.2026)
    @AppStorage(UkeValg.skjulteNokkel) private var skjulte = ""
    /// Uka rundt datoen Claude foreslår – ikke uka avtalen ble laget i (21.12.2026: viste 18.–24. desember for 21. januar)
    private var senter: String { avtale.forslag_dato ?? avtale.dato }

    private func forslagTekst(_ fd: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(String(Day.langDato(fd).prefix(1)).uppercased() + String(Day.langDato(fd).dropFirst()))
                .font(.subheadline.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
            Text(avtale.forslag_tekst ?? "Claudes forslag").font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
    @ViewBuilder private func svarKnapp(_ fd: String) -> some View {
        if avtale.godtatt == nil {
            Button { Task { await store.godtaAvtaleDato(task, fd) } } label: {
                KnappEtikett(tekst: "Godta", symbol: "checkmark", hoyde: 28).font(.subheadline)
            }
            .buttonStyle(.borderedProminent).tint(accentFyll)
        } else {
            Button { Task { await store.godtaAvtaleDato(task, nil) } } label: {
                KnappEtikett(tekst: "Angre", symbol: "arrow.uturn.backward", hoyde: 28).font(.subheadline)
            }
            .buttonStyle(.bordered).tint(.primary)
        }
    }
    private var almanakkKnapp: some View {
        Button { aapneAlmanakk() } label: {
            KnappEtikett(tekst: "Almanakk", symbol: "calendar", hoyde: 28).font(.subheadline)
                .padding(.horizontal, 10)
                .overlay { Capsule().strokeBorder(accent, lineWidth: 1) }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain).foregroundStyle(accent)
        .accessibilityLabel("Åpne i Almanakk")
    }
    /// Lenken Almanakk leser (felles/Kalender/Gjoremalsforslag.swift). Dagen er den som er valgt i uka.
    private func aapneAlmanakk() {
        var c = URLComponents(); c.scheme = "almanakk"; c.host = "forslag"
        c.queryItems = [URLQueryItem(name: "dato", value: visDag), URLQueryItem(name: "tittel", value: Store.todyTittel(task.t).0),
                        URLQueryItem(name: "id", value: task.id)]
        guard let url = c.url else { return }
        Haptikk.valg()
        #if os(macOS)
        if NSWorkspace.shared.urlForApplication(toOpen: url) != nil { NSWorkspace.shared.open(url) } else { store.visFeil("Almanakk er ikke installert her.", kode: "Almanakk · finnes ikke") }
        #else
        UIApplication.shared.open(url) { ok in
            if !ok { MainActor.assumeIsolated { Store.shared.visFeil("Almanakk er ikke installert her.", kode: "Almanakk · finnes ikke") } }
        }
        #endif
    }

    var body: some View {
        let start = store.ukeStart(senter)
        let av = UkeValg.liste(skjulte)
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 3) {
                ForEach(0..<7, id: \.self) { n in
                    let dag = Day.add(start, n)
                    let valgtDag = dag == avtale.dato
                    let forslagDag = dag == avtale.forslag_dato
                    let dagens = uke.filter { $0.dag == dag && !av.contains($0.kalender ?? "") }
                    Button {
                        withAnimation(.snappy(duration: 0.2)) { apenDag = apenDag == dag ? nil : dag }
                    } label: {
                    VStack(spacing: 3) {
                        Text(Self.ukedager[n]).font(.caption2).foregroundStyle(.secondary)
                        Text("\(Calendar.current.component(.day, from: Day.parse(dag)))")
                            .font(.footnote.weight(valgtDag ? .bold : .regular))
                            .foregroundStyle(valgtDag ? accent : .primary)
                        ForEach(dagens.prefix(3), id: \.self) { h in
                            UkeBrikke(klokke: h.klokke.map { String($0.prefix(2)) }, tittel: h.tittel ?? "")
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 2).padding(.vertical, 1)
                                .background((valgtDag ? accent : Color.secondary).opacity(0.14), in: .rect(cornerRadius: 3))
                        }
                        // Flere enn tre samme dag: si det, så en kollisjon ikke skjules (fe-gjoreliste-18)
                        if dagens.count > 3 {
                            Text("+\(dagens.count - 3)").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 2)
                    .background(apenDag == dag ? accent.opacity(0.12) : .clear, in: .rect(cornerRadius: 6))
                    .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Day.langDato(dag) + (dagens.isEmpty ? "" : ", " + dagens.map { [$0.klokke, $0.tittel].compactMap { $0 }.joined(separator: " ") }.joined(separator: ", ")))
                    .accessibilityHint("Viser alt som står denne dagen")
                    // Datoen Claude foreslår: grønn ramme rundt dagen (Tor 19.12.2026)
                    .overlay {
                        if forslagDag {
                            RoundedRectangle(cornerRadius: 6).strokeBorder(accent, lineWidth: 1.5)
                                .accessibilityLabel("Foreslått dato")
                        }
                    }
                }
            }
            .redacted(reason: lastet ? [] : .placeholder)
            // Hele teksten for dagen som er valgt (den foreslåtte til han trykker på en annen) – ingenting kuttet
            if lastet {
                let d = visDag, dagens = uke.filter { $0.dag == d && !av.contains($0.kalender ?? "") }
                if !dagens.isEmpty || apenDag != nil {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(String(Day.langDato(d).prefix(1)).uppercased() + String(Day.langDato(d).dropFirst()))
                            .font(.caption.weight(.semibold))
                            .fixedSize(horizontal: false, vertical: true)
                        if dagens.isEmpty { Text("Ingenting i kalenderen").font(.caption).foregroundStyle(.secondary) }
                        ForEach(dagens, id: \.self) { h in
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                if let k = h.klokke { Text(k).font(.caption.monospacedDigit()).foregroundStyle(.secondary) }
                                Text(h.tittel ?? "").font(.caption).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            if let fd = avtale.forslag_dato {
                // «Almanakk» viser den valgte dagen med forslaget blant avtalene (Tor 22.12.2026). Får knappen ikke plass på
                // linja, står den under datoen – teksten brytes og kuttes aldri.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) { forslagTekst(fd).fixedSize(); Spacer(minLength: 6); almanakkKnapp; svarKnapp(fd) }
                    VStack(alignment: .leading, spacing: 8) {
                        // Stor skrift: datoen får hele bredden («Tirsdag 5. januar» ble kuttet ved siden av knappen)
                        if skrift.isAccessibilitySize {
                            forslagTekst(fd)
                            svarKnapp(fd)
                        } else {
                            HStack(spacing: 8) { forslagTekst(fd); Spacer(minLength: 6); svarKnapp(fd) }
                        }
                        almanakkKnapp
                    }
                }
                if avtale.godtatt != nil {
                    Label("Claude lager e-postutkastet", systemImage: "checkmark.circle.fill")
                        .font(.caption).foregroundStyle(accent)
                }
            }
            if let valg = avtale.valg, !valg.isEmpty {
                ForEach(valg) { v in
                    let strøket = avtale.valgt != nil && avtale.valgt != v.id
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(v.tittel).font(.subheadline)
                                .strikethrough(strøket)
                                .foregroundStyle(strøket ? .secondary : .primary)
                            if let tid = v.tid { Text(tid).font(.caption).foregroundStyle(.secondary) }
                        }
                        Spacer(minLength: 6)
                        if avtale.valgt == nil {
                            Button { Task { await store.velgAvtale(task, v.id) } } label: {
                                KnappEtikett(tekst: "Behold", symbol: "checkmark", hoyde: 28).font(.subheadline)
                            }
                            .buttonStyle(.bordered).tint(accent)
                        } else if avtale.valgt == v.id {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(accent)
                                .accessibilityLabel("Beholdt")
                        } else {
                            Button { Task { await store.velgAvtale(task, nil) } } label: {
                                KnappEtikett(tekst: "Angre", symbol: "arrow.uturn.backward", hoyde: 28).font(.subheadline)
                            }
                            .buttonStyle(.bordered).tint(.primary)
                        }
                    }
                }
                if avtale.valgt != nil {
                    Text("Claude lager utkast til å flytte den du ikke beholdt.").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .task(id: senter) {
            // Sist kjente uke vises straks, så kortet ikke står grått og hopper i høyden mens nytt hentes (yt-gjoreliste-9)
            if let husket = store.ukeMinne[store.ukeStart(senter)] { uke = husket.hendelser; lastet = true }
            // Kom kalenderen ikke fram (uten nett), blir uka stående grå og hentes igjen. Før så den ut som en helt ledig
            // uke, også når noe kolliderte (kontroll 22.12.2026)
            while !Task.isCancelled {
                let ny = await store.hentUke(senter)
                if Task.isCancelled { return }
                if store.ukeMinne[store.ukeStart(senter)] != nil {
                    uke = ny
                    UkeValg.husk(ny.compactMap(\.kalender))
                    lastet = true
                    return
                }
                lastet = false
                try? await Task.sleep(for: .seconds(20))
            }
        }
    }
}

// MARK: - Utkastet i oppgaven (Tor 21.12.2026: «Her burde utkastet vært vist i menyen til høyre»)

struct Utkast: Codable, Equatable {
    var id: String?
    var konto: String?
    var til: String?
    var kopi: String?
    var blindkopi: String?
    var emne: String?
    var tekst: String?
}

/// E-postutkastet som hører til oppgaven, hentet fra Gmail-kladdene (edge-funksjonen gjoreliste-utkast – leser bare,
/// ingen KI). Vises når oppgaven handler om et utkast. Teksten i vanlig farge med avsnitt; lang tekst kan foldes ut.
struct UtkastKort: View {
    @EnvironmentObject var store: Store
    let task: TaskRow
    @State private var utkast: Utkast?
    @State private var lastet = false
    @State private var hele = skjermtestApen

    static func gjelder(_ t: TaskRow) -> Bool {
        if t.hjelp?.status == "klar" || t.hjelp?.gi_til != nil { return true }
        let x = (t.t + " " + (t.w ?? "")).lowercased()
        return x.contains("utkast") || x.contains("kladd")
    }

    var body: some View {
        Group {
            if let u = utkast {
                VStack(alignment: .leading, spacing: 8) {
                    Label("Utkastet i Brev", systemImage: "envelope.badge")
                        .font(.caption.weight(.semibold)).foregroundStyle(accent)
                    if let e = u.emne, !e.isEmpty { Text(e).font(.headline).fixedSize(horizontal: false, vertical: true) }
                    VStack(alignment: .leading, spacing: 2) {
                        felt("Til", u.til)
                        felt("Kopi", u.kopi)
                        felt("Blindkopi", u.blindkopi)
                        felt("Fra", u.konto)
                    }
                    if let tekst = u.tekst, !tekst.isEmpty {
                        Text(tekst)
                            .font(.body)
                            .lineLimit(hele ? nil : 10)
                            .fixedSize(horizontal: false, vertical: true)
                            .textSelection(.enabled)
                        if tekst.split(separator: "\n").count > 9 || tekst.count > 700 {
                            Button { withAnimation(.snappy) { hele.toggle() } } label: {
                                Label(hele ? "Vis mindre" : "Vis hele", systemImage: hele ? "chevron.up" : "chevron.down").font(.subheadline)
                            }
                            .buttonStyle(.borderless).tint(accent)
                        }
                    }
                    Text("Les, rett og send selv fra Brev.").font(.caption).foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            } else if !lastet {
                Label("Ser etter utkastet", systemImage: "envelope").font(.subheadline).foregroundStyle(.secondary)
                    .redacted(reason: .placeholder)
            }
        }
        .task(id: task.id) {
            utkast = await store.hentUtkast(task.id)
            lastet = true
        }
    }

    @ViewBuilder private func felt(_ navn: String, _ v: String?) -> some View {
        if let v, !v.isEmpty {
            (Text(navn + " ").foregroundStyle(.secondary) + Text(v))
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

extension Store {
    func hentUtkast(_ taskId: String) async -> Utkast? {
        struct Svar: Decodable { var utkast: Utkast? }
        // Feil vises i banneret i stedet for å svelges stille (gk-gjoreliste-1-11); uten nett er det ikke en feil
        do {
            let d = try await API.shared.funksjon("gjoreliste-utkast", ["task_id": taskId], timeout: 40)
            return try JSONDecoder().decode(Svar.self, from: d).utkast
        } catch is URLError {
            return nil
        } catch where erAvbrutt(error) {
            return nil
        } catch {
            // Ingen «Prøv igjen» i banneret: utkastet hentes på nytt når oppgaven åpnes igjen
            visFeil("Fikk ikke hentet utkastet.", error)
            return nil
        }
    }
}

/// «Åpne i Brev» på en kilde som kom fra en e-post. Finnes ikke Brev, åpnes Gmail-lenka i stedet (når kilden har en).
struct ApneIBrev: View {
    @Environment(\.openURL) private var openURL
    let brev: URL
    let reserve: URL?
    var body: some View {
        Button {
            #if os(macOS)
            if NSWorkspace.shared.urlForApplication(withBundleIdentifier: "no.sparhell.brev") != nil { openURL(brev) }
            else if let reserve { openURL(reserve) }
            #else
            openURL(brev) { ok in if !ok, let reserve { openURL(reserve) } }
            #endif
        } label: {
            Label("Åpne i Brev", systemImage: "envelope.open").font(.subheadline)
        }
        .buttonStyle(.borderless)
    }
}

extension Store {
    /// Feil utenfor hentingen av lista, med det «Prøv igjen» skal gjøre (fe-gjoreliste-15)
    func visFeil(_ tekst: String, _ feil: Error, prov: (@MainActor () async -> Void)? = nil) {
        visFeil("\(tekst) \(norskFeil(feil))", kode: Store.feilKode(feil), prov: prov)
    }
}

/// Hvor ukevisningen vises og hvilke kalendere den tar med (Tor 21.12.2026). Lagres på enheten.
enum UkeValg {
    static let plasseringNokkel = "gjoreliste.ukevisning"     // begge | lista | oppgaven
    static let skjulteNokkel = "gjoreliste.skjulteKalendere"  // navn skilt med linjeskift
    static let kjenteNokkel = "gjoreliste.kjenteKalendere"
    static func liste(_ s: String) -> Set<String> { Set(s.split(separator: "\n").map(String.init)) }
    static func husk(_ navn: [String]) {
        let d = UserDefaults.standard
        let alle = liste(d.string(forKey: kjenteNokkel) ?? "").union(navn.filter { !$0.isEmpty })
        d.set(alle.sorted().joined(separator: "\n"), forKey: kjenteNokkel)
    }
}

/// Linja under en avtale-oppgave i lista: «Forslag: torsdag 21. januar ⌄». Trykk = uka glir ned under oppgaven.
struct UkeLinje: View {
    @EnvironmentObject var store: Store
    let task: TaskRow
    let avtale: Avtale
    @Binding var apen: Bool
    var body: some View {
        let dato = avtale.forslag_dato ?? avtale.dato
        Button { withAnimation(.snappy) { apen.toggle() } } label: {
            HStack(spacing: 4) {
                Image(systemName: "calendar")
                Text((avtale.forslag_dato != nil ? "Forslag: " : "") + Day.langDato(dato))
                Image(systemName: "chevron.down").font(.caption2.weight(.semibold)).rotationEffect(.degrees(apen ? 180 : 0))
            }
            .font(.caption)
            .foregroundStyle(accent)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint(apen ? "Skjul uka" : "Vis uka fra kalenderen")
    }
}

/// Valgene i Innstillinger › Lista: hvor uka vises, og hvilke kalendere den tar med.
struct UkeInnstillinger: View {
    @AppStorage(UkeValg.plasseringNokkel) private var plassering = "begge"
    @AppStorage(UkeValg.skjulteNokkel) private var skjulte = ""
    @AppStorage(UkeValg.kjenteNokkel) private var kjente = ""
    var body: some View {
        Picker("Ukevisning", selection: $plassering) {
            Text("I lista og i oppgaven").tag("begge")
            Text("Bare i lista").tag("lista")
            Text("Bare i oppgaven").tag("oppgaven")
        }
        let alle = UkeValg.liste(kjente).sorted()
        if !alle.isEmpty {
            ForEach(alle, id: \.self) { k in
                Toggle(k, isOn: Binding(get: { !UkeValg.liste(skjulte).contains(k) }, set: { på in
                    var s = UkeValg.liste(skjulte)
                    if på { s.remove(k) } else { s.insert(k) }
                    skjulte = s.sorted().joined(separator: "\n")
                }))
            }
        }
    }
}

/// Ring og nettsider ved feltet som spretter ut når du trykker på en oppgave (Tor 19.12.2026, skisse B). Ringeknappen
/// viser navnet og nummeret, så du ser at det er rett kontakt før du trykker. Bare forslag med nummer eller lenke.
struct RaskeHandlinger: View {
    @EnvironmentObject var store: Store
    @Environment(\.openURL) private var openURL
    let task: TaskRow

    /// Forslagene som kan vises som knapp (bare med nummer eller lenke)
    static func knapper(_ task: TaskRow) -> [Forslag] {
        (task.forslag ?? []).filter {
            ($0.status ?? "ny") == "ny" && (($0.type == "ring" && $0.tlf != nil) || $0.type == "lenke" && $0.lenke != nil)
        }
    }

    var body: some View {
        let h = Self.knapper(task)
        if !h.isEmpty {
            // Under hverandre når de ikke får plass ved siden av hverandre
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { ForEach(h.prefix(2)) { knapp($0) } }
                VStack(alignment: .leading, spacing: 8) { ForEach(h.prefix(2)) { knapp($0) } }
            }
        }
    }

    private func knapp(_ f: Forslag) -> some View {
        Button { utforForslag(f, task: task, store: store, openURL: openURL) } label: {
            if f.type == "ring" {
                // Navn og nummer på hver sin linje: på én linje ble knappen bredere enn skjermen
                HStack(spacing: 6) {
                    Image(systemName: "phone")
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Ring \(f.navn ?? "")")
                        Text(f.tlf ?? "").monospacedDigit()
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                .font(.subheadline)
                .frame(minHeight: 30)
            } else {
                KnappEtikett(tekst: f.knapp ?? "Åpne", symbol: "safari", hoyde: 30).font(.subheadline)
            }
        }
        .buttonStyle(.bordered).tint(accent)
    }
}

/// Engangslenker til innlogging (…/auth?code=…, token=…) går i loop når de er brukt én gang (Tor 21.12.2026:
/// newsletter.make.as/auth?code=…). Da åpnes forsiden til nettstedet i stedet.
func tryggLenke(_ url: URL) -> URL {
    guard var c = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return url }
    let engang = Set(["code", "token", "access_token", "id_token", "auth", "magic", "otp", "ticket"])
    let harKode = (c.queryItems ?? []).contains { engang.contains($0.name.lowercased()) }
    let authSti = c.path.lowercased().range(of: #"(^|/)(auth|login|signin|callback|oauth|magic|verify)(/|$)"#, options: .regularExpression) != nil
    guard harKode || authSti else { return url }
    c.path = "/"; c.queryItems = nil; c.fragment = nil
    return c.url ?? url
}

/// Det et forslag gjør når du trykker (felles for kortet «Klar til å trykke» og knappene ved feltet – aldri to utgaver).
@MainActor func utforForslag(_ f: Forslag, task: TaskRow, store: Store, openURL: OpenURLAction) {
    switch f.type ?? "" {
    case "epost":
        var c = URLComponents()
        c.scheme = "mailto"
        c.path = f.til ?? ""
        c.queryItems = [URLQueryItem(name: "subject", value: f.emne ?? ""), URLQueryItem(name: "body", value: f.utkast ?? "")]
        if let url = c.url { openURL(url) }
        Task { await store.settForslag(task, f.id, status: "apnet", tekst: "Åpnet som e-post. Send den selv når du er fornøyd.") }
    case "ring" where f.tlf != nil:
        let nr = (f.tlf ?? "").filter { $0.isNumber || $0 == "+" }
        if let url = URL(string: "tel:\(nr)") { openURL(url) }
        Task { await store.settForslag(task, f.id, status: "apnet", tekst: "Ringer.") }
    default:
        if let l = f.lenke, let url = URL(string: l), ["http", "https"].contains(url.scheme ?? "") {
            // Lenken åpnes, og knappen blir stående til oppgaven er gjort (Tor 21.12.2026: «knappen forsvant»)
            openURL(tryggLenke(url))
        } else {
            Task { await store.settForslag(task, f.id, status: "godkjent", tekst: "Godkjent. Claude gjør det i neste kjøring.") }
        }
    }
}
