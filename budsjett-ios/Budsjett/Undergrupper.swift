import SwiftUI

// Delt mellom iPhone (egen side fra kategorien Diverse) og Mac (ark fra inspektøren) – flyttet hit fra
// ForslagView.swift 22.12.2026 (likhetsregelen).

/// Undergruppene i Diverse – her kan Tor skille ut det som er stort nok til å fortjene egen kategori.
struct UndergrupperView: View {
    @EnvironmentObject var store: Store
    @State var grupper: [Undergruppe] = []
    @State var skillUt: Undergruppe?
    @State var navn = ""

    var body: some View {
        List {
            Section {
                ForEach(grupper) { g in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(g.detalj)
                            Text("\(g.antall) stk\(g.snitt_mnd.map { " · ca. \(Fmt.belop($0)) i måneden" } ?? "")")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(Fmt.belop(g.sum)).monospacedDigit().foregroundStyle(.secondary)
                        // Synlig knapp, ikke bare sveip (gk-budsjett-20)
                        Button { navn = g.detalj; skillUt = g } label: { Image(systemName: "plus.square.on.square") }
                            .buttonStyle(.borderless)
                            .accessibilityLabel("Skill ut som egen kategori")
                    }
                    .swipeActions {
                        Button { navn = g.detalj; skillUt = g } label: { Label("Skill ut", systemImage: "plus.square.on.square") }
                            .tint(Color.accentColor)
                    }
                    .contextMenu {
                        Button { navn = g.detalj; skillUt = g } label: { Label("Lag egen kategori", systemImage: "plus.square.on.square") }
                    }
                }
            } footer: {
                Text("Trykk \(Image(systemName: "plus.square.on.square")) for å gjøre en gruppe til egen kategori.")
            }
        }
        #if os(iOS)
        .listStyle(.insetGrouped)
        #endif
        .navigationTitle("Diverse")
        .task { await last() }
        .alert("Lag egen kategori", isPresented: Binding(get: { skillUt != nil }, set: { if !$0 { skillUt = nil } })) {
            TextField("Navn", text: $navn)
            Button("Avbryt", role: .cancel) {}
            Button("Lag kategorien") {
                if let g = skillUt {
                    store.sendNy("skill_ut", ["detalj": g.detalj, "navn": navn.isEmpty ? g.detalj : navn])
                    withAnimation(Bevegelse.snappy) { grupper.removeAll { $0.id == g.id } }
                }
            }
        } message: { Text("Kategorien legges under Variable kostnader.") }
    }

    private func last() async {
        do { grupper = try await API.shared.hent(UndergruppeListe.self, "undergrupper").undergrupper }
        catch { grupper = []; store.vis(error) }
    }
}
