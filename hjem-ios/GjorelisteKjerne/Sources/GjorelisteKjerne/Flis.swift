import SwiftUI
import Felles

/// Gjøreliste-flisa i Hjem (Tor 27.12.2026, «Lag B»): samme kode og samme topp som appen.
public struct GjorelisteFlis: View {
    /// Flisas mål i rutenettet: bredde 1–3, høyde 1–4
    let b: Int, h: Int
    let bareHus: Bool
    let husarbeid: Bool
    let tradisjonell: Bool
    /// Husarbeid-flisa er på den samme veggen: da vises det bare der (Tor 28.12.2026)
    let utenHusarbeid: Bool
    let visTittel: Bool
    let tittel: String?
    @StateObject private var holder = Holder.shared

    public init(b: Int, h: Int, bareHus: Bool = false, husarbeid: Bool = false, tradisjonell: Bool = false, utenHusarbeid: Bool = false,
                visTittel: Bool = true, tittel: String? = nil, okt: @escaping () async throws -> HjemOkt) {
        self.b = b; self.h = h; self.bareHus = bareHus
        self.husarbeid = husarbeid; self.tradisjonell = tradisjonell; self.utenHusarbeid = utenHusarbeid && !husarbeid
        self.visTittel = visTittel; self.tittel = tittel
        API.vert = okt
    }

    public var body: some View {
        Group {
            if let store = holder.store {
                Innhold(b: b, h: h, bareHus: bareHus, husarbeid: husarbeid, tradisjonell: tradisjonell, utenHusarbeid: utenHusarbeid, visTittel: visTittel, tittel: tittel).environmentObject(store)
            } else {
                VStack(spacing: 8) {
                    ProgressView()
                    if let f = holder.feil { Text(f).font(.callout).foregroundStyle(.orange) }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 28))
            }
        }
        .tint(accent)
        .dynamicTypeSize(.large ... .xLarge)
        .task { await holder.hold() }
    }
}

/// Det Hjem trenger når den logger ut: flisa har sin egen liste og kø på disken (feiljakt 27.12.2026)
@MainActor
public enum GjorelisteUtlogging {
    /// Endringer gjort i flisa som ikke er sendt. Flisa kan være borte fra veggen med noe i køen på disken.
    public static var antallVenter: Int { Holder.shared.store?.ko.count ?? paaDisken }
    /// Leses én gang: uten flisa på skjermen endrer den seg ikke
    private static var paaDisken = LocalCache.read()?.ko?.count ?? 0

    /// Sender det som venter, og sier om alt kom fram
    public static func send() async -> Bool {
        guard antallVenter > 0 else { return true }
        guard API.vert != nil, (try? await API.shared.brukVert()) != nil else { return false }
        let s = Holder.shared.store ?? Store()
        await s.ventPaKo()
        await s.sendKo()
        s.saveCache()
        LocalCache.flush()
        paaDisken = s.ko.count
        return s.ko.isEmpty
    }

    public static func loggUt() {
        GjoreLive.shared.stopp()
        if let s = Holder.shared.store { s.loggedIn = false; s.ko = []; s.tasks = [] }
        Holder.shared.store = nil
        GjorelisteBro.glemAngre()
        Holder.shared.sist = .distantPast
        API.shared.glemVert()
        LocalCache.clear()
        paaDisken = 0
    }
}

@MainActor
final class Holder: ObservableObject {
    static let shared = Holder()
    /// Gjøreliste- og husarbeidsflisa deler lista: den som våkner først, henter for begge
    var sist = Date.distantPast
    @Published var store: Store?
    @Published var feil: String?

    /// Kobler til med Hjems innlogging og henter nytt jevnlig; sanntid gjør at avkryssinger synes med en gang
    func hold() async {
        while !Task.isCancelled {
            let siden = Date().timeIntervalSince(sist)
            guard siden >= 59 || siden < 0 else { try? await Task.sleep(for: .seconds(60 - siden)); continue }
            sist = Date()
            do {
                try await API.shared.brukVert()
                if store == nil {
                    let s = Store()
                    s.loggedIn = true
                    store = s
                    GjoreLive.shared.start(s)
                }
                feil = nil
                await store?.load()
            } catch {
                feil = "Får ikke kontakt med Gjøreliste"
                Feillogg.logg("vegg.gjoreliste", "\(error)")
            }
            // Avbrutt midt i: neste flis henter med en gang
            if Task.isCancelled { sist = .distantPast }
        }
    }
}

private struct Innhold: View {
    let b: Int, h: Int
    let bareHus: Bool
    let husarbeid: Bool
    let tradisjonell: Bool
    let utenHusarbeid: Bool
    let visTittel: Bool
    let tittel: String?
    @EnvironmentObject var store: Store
    @State private var kjede: ChainGroup?
    @State private var sok = ""
    @State private var nyTekst = ""
    @State private var skriver = false
    @FocusState private var iFeltet: Bool
    /// Hvor langt «Vis N andre» har bladd i husarbeidslista
    @State private var bla = 0
    /// Hjulene som snurrer etter «Vis tre andre», og konfettien etterpå
    @State private var spinn: [[TaskRow]]?
    @State private var konfetti: UUID?
    @Environment(\.accessibilityReduceMotion) private var rolig

    var body: some View {
        if let p = store.plakat {
            // Heldekkende plakat på fridager, som i appen
            PlakatView(plakat: p, oppgaver: store.plakatOppgaver.map { ($0.id, $0.t) },
                       gjort: { id in if let t = store.tasks.first(where: { $0.id == id }) { kryss(t) } },
                       apne: { _ in },
                       taNed: { store.settPlakat(nede: true) })
                .clipShape(.rect(cornerRadius: 28))
        } else {
            VStack(alignment: .leading, spacing: husarbeid ? 8 : 10) {
                if !tradisjonell, h > 1 {
                    if husarbeid { husTopp } else { topp }
                } else if visTittel {
                    Label((tittel ?? (husarbeid ? "Husarbeid" : "Gjøreliste")).uppercased(), systemImage: husarbeid ? "house.fill" : "checklist")
                        .font(.footnote.weight(.bold)).foregroundStyle(.secondary)
                }
                if h == 1 { liten } else if husarbeid { hus } else { stor }
            }
            .padding(husarbeid && h == 2 ? 12 : 16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            // Grønn når dagens mål er nådd (Tor 27.12.2026)
            .background {
                RoundedRectangle(cornerRadius: 28).fill(Color(.secondarySystemGroupedBackground))
                // Svakt grønt under husarbeidet, så de hvite hurtigknappene synes
                if husarbeid, !tradisjonell { RoundedRectangle(cornerRadius: 28).fill(accent.opacity(0.10)) }
                if store.malStatus().nadd { RoundedRectangle(cornerRadius: 28).fill(Color.green.opacity(0.28)) }
            }
            .clipShape(.rect(cornerRadius: 28))
            .overlay(alignment: .bottom) { if let u = store.undoItem { UndoBanner(item: u).padding(8) } }
        }
    }

    /// Poeng for husarbeid som er gjort i dag
    private var hjemmePoeng: Int {
        store.tasks.filter(store.isChore).reduce(0) { sum, t in
            var n = (t.log ?? []).filter { $0 == store.today }.count
            if t.done == true, String((t.done_at ?? "").prefix(10)) == store.today, n == 0 { n = 1 }
            return sum + n * store.pts(t)
        }
    }

    /// Livlig stil: grønn topp med poengene stort og Hjemme-ringen
    private var topp: some View {
        let st = store.todayStats()
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 0) {
                Text("\(st.p)").font(.system(.largeTitle, design: .rounded).weight(.heavy)).monospacedDigit()
                    .contentTransition(.numericText())
                Text("poeng i dag").font(.headline)
                Text("\(st.n) gjort").font(.subheadline)
            }
            Spacer(minLength: 4)
            if !utenHusarbeid { HjemmeRing(farge: .white) }
        }
        .foregroundStyle(.white)
        .padding(14)
        .background(LinearGradient(colors: [accentFyll, Color(red: 0.16, green: 0.58, blue: 0.40)], startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: .rect(cornerRadius: 18))
    }

    /// Husarbeidets grønne topp: stort poengtall og ringen. Poengene teller også hurtigknappene, ringen ikke.
    private var husTopp: some View {
        let lav = h == 2
        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 0) {
            Text("\(hjemmePoeng)").font(.system(.largeTitle, design: .rounded).weight(.heavy)).monospacedDigit()
                // Ekstra stort poengtall: tekststilen forstørres i stedet for fast punktstørrelse
                .dynamicTypeSize(lav ? .accessibility1 : .accessibility5)
                .contentTransition(.numericText())
                .fixedSize()
                Text("poeng hjemme i dag").font(lav ? .subheadline.weight(.bold) : .headline)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            HjemmeRing(farge: .white)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, lav ? 10 : 16)
        .padding(.vertical, lav ? 8 : 18)
        .background(LinearGradient(colors: [accentFyll, Color(red: 0.16, green: 0.58, blue: 0.40)], startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: .rect(cornerRadius: 18))
    }

    /// Husarbeidsflisa: hvite hurtigknapper med navn, så så mange hjemmeting som flisa faktisk rommer
    private var hus: some View {
        let dagens = store.dagensHjemmeting()
        let alle = dagens + store.choreList().filter { t in !dagens.contains { $0.id == t.id } }
        let start = alle.isEmpty ? 0 : bla % alle.count
        // Fontenen står fast øverst når den er forfalt (Tor 28.12.2026); bare resten blar og snurrer
        let fast = store.fonteneForfalt()
        let rekke = fast + Array(alle[start...] + alle[..<start])
        let spalter = b > 1 ? 2 : 1
        let maksRader = min((rekke.count + spalter - 1) / spalter, 16)
        return VStack(alignment: .leading, spacing: 8) {
            if tradisjonell {
                HStack {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("\(hjemmePoeng) poeng hjemme i dag").font(.title3.weight(.bold))
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 4)
                    HjemmeRing()
                }
            }
            HStack(spacing: 6) {
                ForEach(Chains.groups, id: \.id) { g in
                    kjedeKnapp(g) { hurtigknapp(g) }
                }
            }
            if rekke.isEmpty {
                Text("Ikke noe husarbeid nå.").font(.subheadline).foregroundStyle(.secondary)
                Spacer(minLength: 0)
            } else {
                // Hele rader så langt høyden rekker; resten bak «Vis N andre»
                ViewThatFits(in: .vertical) {
                    ForEach((0...maksRader).reversed(), id: \.self) { n in
                        let vist = min(n * spalter, rekke.count)
                        VStack(alignment: .leading, spacing: 6) {
                            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14, alignment: .top), count: spalter), spacing: 6) {
                                ForEach(rekke.prefix(vist)) { rad($0) }
                            }
                            .opacity(spinn == nil ? 1 : 0)
                            .allowsHitTesting(spinn == nil)
                            .overlay { if let spinn { hjulene(spinn, spalter: spalter) } }
                            if vist > fast.count, vist < rekke.count {
                                Button { snurr(rekke, vist: vist, start: start, fast: fast.count) } label: {
                                    HStack(spacing: 6) {
                                        Image(systemName: "dice.fill")
                                        Text("Vis \(Self.tallord(vist - fast.count)) andre")
                                    }
                                    .font(.subheadline.weight(.bold)).fixedSize()
                                }
                                .buttonStyle(.borderedProminent).buttonBorderShape(.capsule).tint(accentFyll)
                                .frame(maxWidth: .infinity)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .overlay {
                    if let konfetti, !rolig {
                        GeometryReader { g in KonfettiRegn(storrelse: g.size).id(konfetti) }.allowsHitTesting(false)
                    }
                }
            }
        }
    }

    private static func tallord(_ n: Int) -> String {
        let ord = ["én", "to", "tre", "fire", "fem", "seks"]
        return n >= 1 && n <= ord.count ? ord[n - 1] : "\(n)"
    }

    /// Spilleautomaten (Tor 27.12.2026): hver rad snurrer, hjulene stopper etter tur, og så kommer konfettien
    /// `fast`: så mange rader øverst som står stille (fontenen)
    private func snurr(_ rekke: [TaskRow], vist: Int, start: Int, fast: Int) {
        guard spinn == nil else { return }
        let resten = Array(rekke.dropFirst(fast)), nye = vist - fast
        guard !rolig else { bla = start + nye; return }
        konfetti = nil
        spinn = (0..<vist).map { i in
            // Først den som lander, så tilfeldige, og sist den som står der nå
            i < fast ? [rekke[i]]
                : [resten[(nye + i - fast) % resten.count]] + (0..<(8 + i * 4)).compactMap { _ in resten.randomElement() } + [rekke[i]]
        }
        Task {
            try? await Task.sleep(for: .seconds(1.0 + Double(vist - 1) * 0.35))
            bla = start + nye
            spinn = nil
            let denne = UUID()
            konfetti = denne
            try? await Task.sleep(for: .seconds(1.3))
            if konfetti == denne { konfetti = nil }
        }
    }

    private func hjulene(_ strimler: [[TaskRow]], spalter: Int) -> some View {
        GeometryReader { g in
            let hoyde = g.size.height / CGFloat(max(1, (strimler.count + spalter - 1) / spalter))
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14, alignment: .top), count: spalter), spacing: 0) {
                ForEach(Array(strimler.enumerated()), id: \.offset) { i, strimmel in
                    Hjul(strimmel: strimmel, hoyde: hoyde, tid: 0.9 + Double(i) * 0.35) { rad($0) }
                }
            }
        }
        .allowsHitTesting(false)
    }

    private func hurtigknapp(_ g: ChainGroup) -> some View {
        let antall = store.openList().filter { Chains.stepId(fromTask: $0.id).flatMap(Chains.chain(of:))?.group == g.id }.count
        return VStack(spacing: 2) {
            Image(systemName: g.symbol).font(.title3)
            Text(g.id == "klesvask" ? "Klær" : g.name).font(.caption2.weight(.semibold))
                .fixedSize()
        }
        .foregroundStyle(accentFyll)
        .frame(maxWidth: .infinity, minHeight: h == 2 ? 48 : 64)
        .background(Color.white, in: .rect(cornerRadius: 14))
        .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(accentFyll.opacity(0.25), lineWidth: 1) }
        .shadow(color: .black.opacity(0.10), radius: 3, y: 1)
        .overlay(alignment: .topTrailing) {
            if antall > 0 {
                Text("\(antall)").font(.caption.weight(.bold)).foregroundStyle(.white)
                    .frame(minWidth: 20, minHeight: 20).background(Color.orange, in: .circle).offset(x: 4, y: -4)
            }
        }
    }

    private func kjedeKnapp(_ g: ChainGroup, @ViewBuilder _ merke: () -> some View) -> some View {
        Button { kjede = g } label: { merke().contentShape(.rect) }
            .accessibilityLabel(g.name)
            .popover(isPresented: Binding(get: { kjede?.id == g.id }, set: { if !$0 { kjede = nil } })) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(g.name).font(.headline)
                    ChainMeny(chains: Chains.chains(in: g.id), loddrett: false)
                }
                .padding(12).fixedSize().environmentObject(store)
                .presentationCompactAdaptation(.popover)
            }
    }

    private var liten: some View {
        let st = store.todayStats(), hjemme = store.hjemmeStatus()
        return VStack(alignment: .leading, spacing: 2) {
            Text("\(husarbeid ? hjemmePoeng : st.p)").font(.system(.largeTitle, design: .rounded).weight(.bold))
            Text(husarbeid ? "poeng hjemme i dag" : "poeng i dag").font(.headline)
            if utenHusarbeid {
                Text("\(st.n) gjort").font(.subheadline).foregroundStyle(.secondary)
            } else {
                Label("\(hjemme.gjort) av \(hjemme.mal) hjemme", systemImage: "house.fill").font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }

    private var stor: some View {
        // Fontenen øverst når den er forfalt (Tor 28.12.2026)
        let hjemme = utenHusarbeid ? [] : store.fonteneForfalt() + store.dagensHjemmeting()
        let liste = store.openList().filter { t in
            (!bareHus || t.p == "hjem") && !hjemme.contains { $0.id == t.id } && !(utenHusarbeid && erHusarbeid(t))
        }
        // Hvor mange rader det er plass til etter toppen. Uten husarbeid går plassen til andre gjøremål.
        let plass = utenHusarbeid ? [2: 4, 3: 7, 4: 12][h, default: 0]
            : h == 4 ? max(3, 9 - hjemme.count) : (h == 3 ? max(1, 4 - hjemme.count) : 0)
        let øverst = Array(hjemme.prefix(h == 2 ? 2 : 3 + store.fonteneForfalt().count))
        let under = plass > 0 ? Array(liste.prefix(b == 1 ? plass : plass * 2)) : []
        return VStack(alignment: .leading, spacing: 10) {
            if tradisjonell {
                if utenHusarbeid {
                    let st = store.todayStats()
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("\(st.p) poeng i dag").font(.title2.weight(.heavy)).monospacedDigit().contentTransition(.numericText())
                        Text("\(st.n) gjort").font(.subheadline).foregroundStyle(.secondary)
                    }
                } else {
                    HeroView()
                }
            }
            // Aldri halve rader: med lange titler vises færre, så knappene nederst alltid får plass
            ViewThatFits(in: .vertical) {
                ForEach((0...(øverst.count + under.count)).reversed(), id: \.self) { n in
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(øverst.prefix(n)) { rad($0) }
                        if n > øverst.count {
                            if !øverst.isEmpty { Divider() }
                            ForEach(under.prefix(n - øverst.count)) { rad($0) }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            if b > 1 || h == 4 {
                if skriver {
                    // Skrivefelt i flisa, ingen popup
                    TextField("Hva skal gjøres?", text: $nyTekst)
                        .textFieldStyle(.roundedBorder)
                        .focused($iFeltet)
                        .onSubmit { leggTil() }
                        .onChange(of: iFeltet) { _, i in if !i { leggTil() } }
                }
                knapper
            }
        }
    }

    /// Raden som i Gjøreliste: rommet i grått, hus for husarbeid (ikke «(Tody)») og poengene i kapsel
    private func rad(_ t: TaskRow) -> some View {
        let (tittel, tody) = Store.todyTittel(t.t)
        let deler = tittel.components(separatedBy: " · ")
        return Button { kryss(t) } label: {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Image(systemName: "circle").font(.title3).foregroundStyle(.secondary)
                Group {
                    if deler.count == 2 {
                        Text("\(deler[0]) \(Text("· \(deler[1])").foregroundStyle(.secondary))")
                    } else {
                        Text(tittel)
                    }
                }
                .font(.body).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                if tody {
                    Image(systemName: "house").font(.caption).foregroundStyle(.secondary).accessibilityLabel("Husarbeid")
                }
                Spacer(minLength: 0)
                Text("+\(store.pts(t))")
                    .font(.footnote.weight(.bold).monospacedDigit()).foregroundStyle(accent)
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(accent.opacity(0.12), in: .capsule)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var knapper: some View {
        HStack(spacing: 18) {
            if !utenHusarbeid {
                ForEach(Chains.groups, id: \.id) { g in
                    kjedeKnapp(g) { Image(systemName: g.symbol).font(.title2).frame(minWidth: 44, minHeight: 44) }
                }
            }
            Spacer()
            Button { skriver = true; iFeltet = true } label: { Image(systemName: "plus.circle.fill").font(.largeTitle) }
                .accessibilityLabel("Ny oppgave")
        }
    }

    /// Tody, kjedene og fontenen
    private func erHusarbeid(_ t: TaskRow) -> Bool { store.isChore(t) || Store.fonteneOppgaver.contains(t.id) }

    private func kryss(_ t: TaskRow) { Task { await store.complete(t) } }

    private func leggTil() {
        let tekst = nyTekst.trimmingCharacters(in: .whitespacesAndNewlines)
        nyTekst = ""
        skriver = false
        guard !tekst.isEmpty else { return }
        Task { _ = await store.add(tekst) }
    }
}

/// Ett hjul på spilleautomaten: en strimmel med oppgaver som ruller ned og stopper på den første
private struct Hjul<Rad: View>: View {
    let strimmel: [TaskRow]
    let hoyde: CGFloat
    let tid: Double
    @ViewBuilder let rad: (TaskRow) -> Rad
    @State private var nede = false

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(strimmel.enumerated()), id: \.offset) { _, t in
                rad(t).frame(height: hoyde, alignment: .top).clipped()
            }
        }
        .offset(y: nede ? 0 : -hoyde * CGFloat(strimmel.count - 1))
        .frame(height: hoyde, alignment: .top)
        .clipped()
        .onAppear { withAnimation(.timingCurve(0.2, 0.7, 0.3, 1.08, duration: tid)) { nede = true } }
    }
}
