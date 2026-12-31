#if os(iOS)
import Felles
import SwiftUI

// MARK: - Pakker: flere faste varer lagt til med ett trykk (Tor 31.12.2026)

/// Arket med pakkene. Har egen NavigationStack – vises med `.sheet { HandlePakkerView() }`.
struct HandlePakkerView: View {
    @ObservedObject private var ekstra = HandleEkstra.felles
    @ObservedObject private var lager = HandleLager.felles
    @Environment(\.dismiss) private var lukk
    @State private var rediger: HandlePakke?

    var body: some View {
        NavigationStack {
            List {
                HandleStatusrader()
                ForEach(ekstra.pakker) { p in rad(p) }
                Button { rediger = ekstra.nyPakke() } label: { Label("Ny pakke", systemImage: "plus") }
                if let s = ekstra.slettetPakke {
                    HStack {
                        Text("«\(navn(s))» er slettet")
                        Spacer()
                        Button("Angre") { ekstra.angrePakkeSletting() }.buttonStyle(.borderless).bold()
                    }
                }
            }
            .navigationTitle("Pakker")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(item: $rediger) { HandlePakkeSide(pakke: $0) }
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Ferdig") { lukk() } } }
        }
        .refreshable { await ekstra.last(alt: true) }
        .task { await ekstra.last(alt: true) }
        .sensoryFeedback(.success, trigger: lager.varer.count) { gammel, ny in ny > gammel }
    }

    private func navn(_ p: HandlePakke) -> String { p.navn.isEmpty ? "Uten navn" : p.navn }

    private func rad(_ p: HandlePakke) -> some View {
        let paa = Set(lager.varer.map { $0.tekst.lowercased() })
        let alle = !p.varer.isEmpty && p.varer.allSatisfy { paa.contains($0.lowercased()) }
        return HStack(spacing: 12) {
            Button { rediger = p } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(navn(p)).foregroundStyle(.primary)
                    Text(p.varer.count == 1 ? "1 vare" : "\(p.varer.count) varer").font(.handleTillegg).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            if alle {
                Label("På lista", systemImage: "checkmark").font(.handleTillegg).foregroundStyle(.secondary)
            } else {
                Button("Legg til") { for v in p.varer { lager.leggTil(v) } }
                    .buttonStyle(.bordered)
                    .disabled(p.varer.isEmpty)
                    .accessibilityLabel("Legg til \(navn(p))")
            }
        }
        .frame(minHeight: 44)
        .swipeActions { Button(role: .destructive) { ekstra.slettPakke(p) } label: { Label("Slett", systemImage: "trash") } }
    }
}

/// Én pakke: navnet og varene. Alt lagres mens han skriver.
private struct HandlePakkeSide: View {
    private struct Linje: Identifiable, Equatable { let id = UUID(); var tekst: String }

    let pakke: HandlePakke
    @State private var navn: String
    @State private var linjer: [Linje]
    @State private var ny = ""
    @State private var slettet = false
    @FocusState private var iNy: Bool
    @Environment(\.dismiss) private var lukk

    init(pakke: HandlePakke) {
        self.pakke = pakke
        _navn = State(initialValue: pakke.navn)
        _linjer = State(initialValue: pakke.varer.map { Linje(tekst: $0) })
    }

    private var naa: HandlePakke {
        var p = pakke
        p.navn = navn
        p.varer = linjer.map { $0.tekst.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        return p
    }

    var body: some View {
        Form {
            Section { TextField("Navn på pakken", text: $navn) }
            Section("Varer") {
                ForEach($linjer) { $l in
                    HStack {
                        TextField("Vare", text: $l.tekst)
                        Button { linjer.removeAll { $0.id == l.id } } label: { Image(systemName: "trash") }
                            .buttonStyle(.borderless)
                            .foregroundStyle(.tertiary)
                            .accessibilityLabel("Slett \(l.tekst)")
                    }
                }
                HStack {
                    TextField("Ny vare", text: $ny)
                        .focused($iNy)
                        .onSubmit { leggTil(); iNy = true }
                    Button { leggTil() } label: { Image(systemName: "plus") }
                        .buttonStyle(.borderless)
                        .disabled(ny.trimmingCharacters(in: .whitespaces).isEmpty)
                        .accessibilityLabel("Legg til i pakken")
                }
            }
            Section {
                Button("Slett pakken", role: .destructive) {
                    slettet = true
                    HandleEkstra.felles.slettPakke(naa)
                    lukk()
                }
                .frame(maxWidth: .infinity)
            }
        }
        .navigationTitle(navn.isEmpty ? "Ny pakke" : navn)
        .navigationBarTitleDisplayMode(.inline)
        .scrollDismissesKeyboard(.interactively)
        .onChange(of: naa) { _, p in if !slettet { HandleEkstra.felles.lagrePakke(p) } }
        .onDisappear {
            guard !slettet else { return }
            leggTil()
            // En ny pakke han aldri skrev noe i, skal ikke bli liggende
            if navn.isEmpty && linjer.isEmpty { HandleEkstra.felles.forkastPakke(naa) } else { HandleEkstra.felles.lagrePakke(naa) }
        }
    }

    private func leggTil() {
        let t = ny.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty else { return }
        linjer.append(Linje(tekst: t))
        ny = ""
    }
}
#endif
