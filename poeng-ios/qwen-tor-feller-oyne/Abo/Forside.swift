import SwiftUI

/// Kva sort av navigasjon vi gjer oss til.
enum Route: Hashable {
    case rom(String)
    case oppgave(String)
}

/// Boblen som vises etter at noe er gjort, med ein Angre-knapp.
struct Boble: Identifiable, Equatable {
    let id: String
    let navn: String
}

/// Hele appen. Signaturen kan ikke endres. meg = den som bruker telefonen. Del gjerne sidene i flere filer.
struct Forside: View {
    let lager: Lager, iDag: Dag, meg: Person
    @State private var boble: Boble?
    @State private var antallGjort = 0

    var body: some View {
        TabView {
            RomSide(lager: lager, iDag: iDag, meg: meg, gjor: markerGjort)
                .tabItem { Label("Rom", systemImage: "house") }
            AaGjore(lager: lager, iDag: iDag, meg: meg, gjor: markerGjort)
                .tabItem { Label("Å gjøre", systemImage: "checklist") }
            Grafer(lager: lager, iDag: iDag)
                .tabItem { Label("Grafer", systemImage: "chart.bar") }
        }
        .tint(.blue)
        .overlay(alignment: .bottom) { bobleBar }
        .task { _ = await lager.synk() }
        .task(id: boble?.id) {
            guard boble != nil else { return }
            try? await Task.sleep(for: .seconds(5.5))
            if !Task.isCancelled { boble = nil }
        }
        .sensoryFeedback(.success, trigger: antallGjort)
    }

    @ViewBuilder private var bobleBar: some View {
        if let b = boble {
            HStack {
                Text(verbatim: "Gjort: \(b.navn)")
                Spacer()
                Button("Angre") { angreBoble() }
                    .buttonStyle(.borderedProminent)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(.thinMaterial, in: Capsule())
            .padding(.horizontal)
            .padding(.bottom, 70)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    private func markerGjort(_ o: Oppgave) {
        let g = lager.gjort(o.id, meg, iDag)
        boble = Boble(id: g.id, navn: o.navn)
        antallGjort += 1
    }

    private func angreBoble() {
        if let b = boble { lager.angre(b.id) }
        boble = nil
    }
}