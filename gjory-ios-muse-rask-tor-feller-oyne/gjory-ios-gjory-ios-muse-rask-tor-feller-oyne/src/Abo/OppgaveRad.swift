import SwiftUI

struct Maaler: View {
    let brøk: Double
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.gray.opacity(0.3)).frame(width: geo.size.width, height: 6)
                Capsule().fill(Color.blue).frame(width: max(0, min(1, brøk)) * geo.size.width, height: 6)
            }
        }
        .frame(height: 6)
    }
}

struct OppgaveRad: View {
    let oppgave: Oppgave
    let lager: Lager
    let iDag: Dag
    let meg: Person
    let onGjort: (String) -> Void
    var body: some View {
        NavigationLink(destination: OppgaveDetalj(lager: lager, oppgaveId: oppgave.id, iDag: iDag)) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(oppgave.navn).foregroundStyle(.primary)
                        Text(Regler.statusTekst(oppgave, iDag: iDag)).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 8)
                    Button {
                        let g = lager.gjort(oppgave.id, meg, iDag)
                        onGjort(g.id)
                        Task { _ = await lager.synk() }
                    } label: {
                        Image(systemName: "checkmark.circle")
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Gjort: \(oppgave.navn)")
                }
                if let d = Regler.dagerIgjen(oppgave, iDag: iDag) {
                    Maaler(brøk: oppgave.intervallDager > 0 ? Double(d) / Double(oppgave.intervallDager) : 0)
                } else {
                    Maaler(brøk: 1)
                }
            }
        }
    }
}

struct AngreBoble: View {
    let lager: Lager
    let gjortId: String
    let onFerdig: () -> Void
    var body: some View {
        VStack(spacing: 4) {
            Text("Gjort i dag").foregroundStyle(.primary)
            Button("Angre") {
                lager.angre(gjortId)
                onFerdig()
                Task { _ = await lager.synk() }
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(12)
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .padding(.bottom, 20)
    }
}
