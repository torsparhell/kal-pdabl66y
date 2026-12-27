import SwiftUI
import Felles

/// Gjøreliste-flisa i Hjem (Tor 27.12.2026, «Lag B»): samme kode og samme topp som appen.
public struct GjorelisteFlis: View {
    /// Flisas mål i rutenettet: bredde 1–3, høyde 1–4
    let b: Int, h: Int
    let bareHus: Bool
    let husarbeid: Bool
    let tradisjonell: Bool
    @StateObject private var holder = Holder.shared

    public init(b: Int, h: Int, bareHus: Bool = false, husarbeid: Bool = false, tradisjonell: Bool = false, okt: @escaping () async throws -> HjemOkt) {
        self.b = b; self.h = h; self.bareHus = bareHus
        self.husarbeid = husarbeid; self.tradisjonell = tradisjonell
        API.vert = okt
    }

    public var body: some View {
        Group {
            if let store = holder.store {
                Innhold(b: b, h: h, bareHus: bareHus, husarbeid: husarbeid, tradisjonell: tradisjonell).environmentObject(store)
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

@MainActor
private final class Holder: ObservableObject {
    static let shared = Holder()
    @Published var store: Store?
    @Published var feil: String?

    /// Kobler til med Hjems innlogging og henter nytt jevnlig; sanntid gjør at avkryssinger synes med en gang
    func hold() async {
        while !Task.isCancelled {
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
            try? await Task.sleep(for: .seconds(60))
        }
    }
}

private struct Innhold: View {
    let b: Int, h: Int
    let bareHus: Bool
    let husarbeid: Bool
    let tradisjonell: Bool
    @EnvironmentObject var store: Store
    @State private var kjede: ChainGroup?
    @State private var sok = ""
    @State private var nyTekst = ""
    @State private var skriver = false
    @FocusState private var iFeltet: Bool

    var body: some View {
        if let p = store.plakat {
            // Heldekkende plakat på fridager, som i appen
            PlakatView(plakat: p, oppgaver: store.plakatOppgaver.map { ($0.id, $0.t) },
                       gjort: { id in if let t = store.tasks.first(where: { $0.id == id }) { kryss(t) } },
                       apne: { _ in },
                       taNed: { store.settPlakat(nede: true) })
                .clipShape(.rect(cornerRadius: 28))
        } else {
            VStack(alignment: .leading, spacing: 10) {
                if !tradisjonell, h > 1 {
                    topp
                } else {
                    Label(husarbeid ? "HUSARBEID" : "GJØRELISTE", systemImage: husarbeid ? "house.fill" : "checklist")
                        .font(.footnote.weight(.bold)).foregroundStyle(.secondary)
                }
                if h == 1 { liten } else if husarbeid { hus } else { stor }
            }
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            // Grønn når dagens mål er nådd (Tor 27.12.2026)
            .background {
                RoundedRectangle(cornerRadius: 28).fill(Color(.secondarySystemGroupedBackground))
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
                Text("\(husarbeid ? hjemmePoeng : st.p)").font(.system(.largeTitle, design: .rounded).weight(.heavy)).monospacedDigit()
                    .contentTransition(.numericText())
                Text(husarbeid ? "poeng hjemme i dag" : "poeng i dag").font(.headline)
                if !husarbeid { Text("\(st.n) gjort").font(.subheadline) }
            }
            Spacer(minLength: 4)
            HjemmeRing(farge: .white)
        }
        .foregroundStyle(.white)
        .padding(14)
        .background(LinearGradient(colors: [accentFyll, Color(red: 0.16, green: 0.58, blue: 0.40)], startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: .rect(cornerRadius: 18))
    }

    /// Husarbeidsflisa: hurtigknappene fra appen store, så dagens hjemmeting
    private var hus: some View {
        let dagens = store.dagensHjemmeting()
        let alle = store.choreList()
        let plass = h >= 4 ? 7 : (h == 3 ? 3 : 1)
        let vis = Array((dagens + alle.filter { t in !dagens.contains { $0.id == t.id } }).prefix(b > 1 ? plass * 2 : plass))
        return VStack(alignment: .leading, spacing: 10) {
            if tradisjonell {
                HStack { Text("\(hjemmePoeng) poeng i dag").font(.title3.weight(.bold)); Spacer(); HjemmeRing() }
            }
            HStack(spacing: 8) {
                ForEach(Chains.groups, id: \.id) { g in
                    kjedeKnapp(g) {
                        Image(systemName: g.symbol).font(.title2)
                            .frame(maxWidth: .infinity, minHeight: 52)
                            .background(accent.opacity(0.14), in: .rect(cornerRadius: 14))
                            .overlay(alignment: .topTrailing) {
                                let n = store.openList().filter { Chains.stepId(fromTask: $0.id).flatMap(Chains.chain(of:))?.group == g.id }.count
                                if n > 0 {
                                    Text("\(n)").font(.caption.weight(.bold)).foregroundStyle(.white)
                                        .frame(minWidth: 20, minHeight: 20).background(accentFyll, in: .circle).offset(x: 4, y: -4)
                                }
                            }
                    }
                }
            }
            ForEach(vis) { rad($0) }
            if alle.count > vis.count {
                Button("Vis \(min(plass, alle.count - vis.count)) andre") { store.hjemmeForskyv += 1 }
                    .font(.subheadline.weight(.semibold))
            }
            Spacer(minLength: 0)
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
            Label("\(hjemme.gjort) av \(hjemme.mal) hjemme", systemImage: "house.fill").font(.subheadline).foregroundStyle(.secondary)
        }
    }

    private var stor: some View {
        let hjemme = store.dagensHjemmeting()
        let liste = store.openList().filter { t in (!bareHus || t.p == "hjem") && !hjemme.contains { $0.id == t.id } }
        // Hvor mange rader det er plass til etter toppen
        let plass = h == 4 ? max(3, 9 - hjemme.count) : (h == 3 ? max(1, 4 - hjemme.count) : 0)
        return VStack(alignment: .leading, spacing: 10) {
            if tradisjonell { HeroView() }
            ForEach(hjemme.prefix(h == 2 ? 2 : 3)) { rad($0) }
            if plass > 0, !liste.isEmpty {
                Divider()
                ForEach(liste.prefix(b == 1 ? plass : plass * 2)) { rad($0) }
            }
            Spacer(minLength: 0)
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
            ForEach(Chains.groups, id: \.id) { g in
                kjedeKnapp(g) { Image(systemName: g.symbol).font(.title2).frame(minWidth: 44, minHeight: 44) }
            }
            Spacer()
            Button { skriver = true; iFeltet = true } label: { Image(systemName: "plus.circle.fill").font(.largeTitle) }
                .accessibilityLabel("Ny oppgave")
        }
    }

    private func kryss(_ t: TaskRow) { Task { await store.complete(t) } }

    private func leggTil() {
        let tekst = nyTekst.trimmingCharacters(in: .whitespacesAndNewlines)
        nyTekst = ""
        skriver = false
        guard !tekst.isEmpty else { return }
        Task { _ = await store.add(tekst) }
    }
}
