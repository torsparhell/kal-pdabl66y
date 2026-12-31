#if os(iOS)
import Felles
import SwiftUI

// MARK: - «Claude foreslår» og middagene (Tor 31.12.2026)

struct HandleMiddagFliser: View {
    let retter: [HandleRett]
    let velg: (HandleRett) -> Void
    @Environment(\.dynamicTypeSize) private var skrift

    var body: some View { fliser(retter) }

    private func fliser(_ retter: [HandleRett]) -> some View {
        // Med den største skriften står de under hverandre, så navnene ikke deles
        let oppsett = skrift.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
        return oppsett {
            ForEach(retter) { r in
                Button { velg(r) } label: {
                    VStack(spacing: 2) {
                        Text(r.emoji).font(.title2)
                        Text(r.navn).font(.footnote.weight(.medium)).multilineTextAlignment(.center)
                        if r.ny { Text("ny").font(.caption2.weight(.bold)).foregroundStyle(.tint) }
                    }
                    .foregroundStyle(Color.primary)
                    .padding(8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 16))
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(r.ny ? "\(r.navn), ny" : r.navn)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// Varer han trolig snart trenger. Står ikke på lista før han trykker «Legg til».
struct HandleForeslaatt: View {
    @ObservedObject private var ekstra = HandleEkstra.felles
    @ObservedObject private var lager = HandleLager.felles

    var body: some View {
        let forslag = ekstra.kjopsforslag
        if !forslag.isEmpty {
            Section("Claude foreslår") {
                ForEach(forslag, id: \.self) { t in
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 10) {
                            Text(t).fixedSize()
                            Spacer(minLength: 0)
                            knapper(t)
                        }
                        VStack(alignment: .leading, spacing: 6) {
                            Text(t)
                            HStack(spacing: 10) { knapper(t) }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(minHeight: 44)
                    .listRowInsets(.vertical, 4)
                }
            }
        }
    }

    @ViewBuilder private func knapper(_ t: String) -> some View {
        Button("Legg til") { lager.leggTil(t) }
            .buttonStyle(.bordered)
            .fixedSize()
        Button("Senere") { ekstra.avvis(t, aldri: false) }
            .buttonStyle(.borderless)
            .foregroundStyle(.secondary)
            .fixedSize()
        Button { ekstra.avvis(t, aldri: true) } label: { Image(systemName: "xmark").frame(minWidth: 32, minHeight: 44) }
            .buttonStyle(.borderless)
            .foregroundStyle(.tertiary)
            .accessibilityLabel("Aldri foreslå \(t) igjen")
    }
}

/// Tre små fliser øverst. I butikken er de slått sammen til én linje.
struct HandleMiddager: View {
    let velg: (HandleRett) -> Void
    @ObservedObject private var ekstra = HandleEkstra.felles
    @ObservedObject private var lager = HandleLager.felles
    @Environment(\.dynamicTypeSize) private var skrift
    @Environment(\.scenePhase) private var fase
    @State private var iButikken = false
    @State private var apen = false

    var body: some View {
        let retter = ekstra.middager
        if !retter.isEmpty {
            Section {
                if iButikken {
                    Button { withAnimation(.snappy) { apen.toggle() } } label: {
                        HStack {
                            Label("Middager", systemImage: "fork.knife")
                            Spacer()
                            Image(systemName: apen ? "chevron.down" : "chevron.right").foregroundStyle(.tertiary)
                        }
                        .foregroundStyle(.primary)
                        .contentShape(Rectangle())
                    }
                    .accessibilityHint(apen ? "Skjuler forslagene" : "Viser forslagene")
                }
                if !iButikken || apen {
                    HandleMiddagFliser(retter: retter, velg: velg)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                }
            }
            .onAppear { iButikken = ekstra.iButikken() }
            .onChange(of: fase) { _, ny in if ny == .active { iButikken = ekstra.iButikken(); apen = false } }
            .onChange(of: lager.handlet.first?.id) { _, _ in iButikken = ekstra.iButikken() }
        }
    }

}

/// Oppskriften og det som må kjøpes.
struct HandleRettArk: View {
    let rett: HandleRett
    @ObservedObject private var ekstra = HandleEkstra.felles
    @ObservedObject private var lager = HandleLager.felles
    @Environment(\.dismiss) private var lukk

    private func paaLista(_ vare: String) -> Bool {
        let v = vare.lowercased()
        return lager.varer.contains { let t = $0.tekst.lowercased(); return t == v || t.hasPrefix(v + " ") }
    }

    var body: some View {
        let mangler = rett.ingredienser.filter { !$0.trolig_hjemme && !paaLista($0.vare) }
        NavigationStack {
            List {
                Section {
                    ForEach(rett.ingredienser.filter { !$0.trolig_hjemme }, id: \.self) { rad($0) }
                    Button {
                        for i in mangler { lager.leggTil(i.vare) }
                    } label: {
                        Text(mangler.isEmpty ? "Alt står på lista" : mangler.count == 1 ? "Legg til 1 vare" : "Legg til \(mangler.count) varer")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .handleKnappFarge()
                    .disabled(mangler.isEmpty)
                } header: {
                    Text("Dette skal kjøpes")
                }
                let hjemme = rett.ingredienser.filter(\.trolig_hjemme)
                if !hjemme.isEmpty {
                    Section("Har dere trolig") { ForEach(hjemme, id: \.self) { rad($0) } }
                }
                if !rett.steg.isEmpty {
                    Section("Slik gjør du") {
                        ForEach(Array(rett.steg.enumerated()), id: \.offset) { nr, steg in
                            HStack(alignment: .firstTextBaseline, spacing: 10) {
                                Text("\(nr + 1)").font(.handleTillegg.weight(.bold)).monospacedDigit().foregroundStyle(.tint)
                                Text(steg)
                            }
                        }
                    }
                }
                Section {
                    HStack(spacing: 10) {
                        Button { ekstra.velg(rett, liker: true) } label: {
                            KnappEtikett(tekst: ekstra.likt[rett.id] == true ? "Likt" : "Lik",
                                         symbol: ekstra.likt[rett.id] == true ? "hand.thumbsup.fill" : "hand.thumbsup")
                        }
                        Button { ekstra.velg(rett, liker: false); lukk() } label: {
                            KnappEtikett(tekst: "Ikke for oss", symbol: "hand.thumbsdown")
                        }
                        .tint(.secondary)
                    }
                    .buttonStyle(.bordered)
                    .listRowBackground(Color.clear)
                }
            }
            .navigationTitle(rett.navn)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Ferdig") { lukk() } } }
        }
        .sensoryFeedback(.success, trigger: lager.varer.count) { gammel, ny in ny > gammel }
    }

    private func rad(_ i: HandleRett.Ingrediens) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(i.vare)
                if !i.mengde.isEmpty { Text(i.mengde).font(.handleTillegg).foregroundStyle(.secondary) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if paaLista(i.vare) {
                Label("På lista", systemImage: "checkmark").font(.handleTillegg).foregroundStyle(.secondary)
            } else {
                Button { lager.leggTil(i.vare) } label: { Image(systemName: "plus.circle").frame(minWidth: 32, minHeight: 44) }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Legg \(i.vare) på lista")
            }
        }
    }
}
#endif
