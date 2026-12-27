import SwiftUI
import Felles

/// Gjøreliste-flisa i Hjem (Tor 27.12.2026, «Lag B»): samme kode og samme topp som appen.
public struct GjorelisteFlis: View {
    /// Flisas mål i rutenettet: bredde 1–3, høyde 1–4
    let b: Int, h: Int
    let bareHus: Bool
    @StateObject private var holder = Holder.shared

    public init(b: Int, h: Int, bareHus: Bool = false, okt: @escaping () async throws -> HjemOkt) {
        self.b = b; self.h = h; self.bareHus = bareHus
        API.vert = okt
    }

    public var body: some View {
        Group {
            if let store = holder.store {
                Innhold(b: b, h: h, bareHus: bareHus).environmentObject(store)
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
                Label("GJØREMÅL", systemImage: "checklist").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                if h == 1 { liten } else { stor }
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

    private var liten: some View {
        let st = store.todayStats(), hjemme = store.hjemmeStatus()
        return VStack(alignment: .leading, spacing: 2) {
            Text("\(st.p)").font(.system(.largeTitle, design: .rounded).weight(.bold))
            Text("poeng i dag").font(.headline)
            Label("\(hjemme.gjort) av \(hjemme.mal) hjemme", systemImage: "house.fill").font(.subheadline).foregroundStyle(.secondary)
        }
    }

    private var stor: some View {
        let hjemme = store.dagensHjemmeting()
        let liste = store.openList().filter { t in (!bareHus || t.p == "hjem") && !hjemme.contains { $0.id == t.id } }
        // Hvor mange rader det er plass til etter toppen
        let plass = h == 4 ? max(3, 9 - hjemme.count) : (h == 3 ? max(1, 4 - hjemme.count) : 0)
        return VStack(alignment: .leading, spacing: 10) {
            HeroView()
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

    private func rad(_ t: TaskRow) -> some View {
        Button { kryss(t) } label: {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Image(systemName: "circle").font(.title3).foregroundStyle(.secondary)
                Text(t.t).font(.body).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var knapper: some View {
        HStack(spacing: 18) {
            ForEach(Chains.groups, id: \.id) { g in
                Button { kjede = g } label: {
                    Image(systemName: g.symbol).font(.title2).frame(minWidth: 44, minHeight: 44)
                }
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
