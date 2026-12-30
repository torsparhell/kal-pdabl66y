import SwiftUI

func datoTekst(_ d: Dag) -> String {
    let navn = ["januar", "februar", "mars", "april", "mai", "juni", "juli", "august", "september", "oktober", "november", "desember"][d.maaned - 1]
    return "\(d.dag). \(navn) \(String(d.aar))"
}

func synkEtter(_ lager: Lager) {
    Task { await lager.synk() }
}

struct Maaler: View {
    let oppgave: Oppgave
    let iDag: Dag
    var body: some View {
        let brøk: Double = {
            guard !oppgave.pauset, let sist = oppgave.sistGjort, let f = Regler.forfall(oppgave, iDag: iDag) else { return oppgave.pauset ? 0 : 1 }
            let total = sist.dager(til: f)
            guard total > 0 else { return 0 }
            return min(1, max(0, Double(iDag.dager(til: f)) / Double(total)))
        }()
        ZStack(alignment: .leading) {
            Capsule().fill(Color.gray.opacity(0.3)).frame(width: 64, height: 8)
            Capsule().fill(Color.accentColor).frame(width: 64 * brøk, height: 8)
        }
        .frame(width: 64, height: 8)
    }
}

struct Oppgaverad: View {
    let oppgave: Oppgave
    let lager: Lager
    let iDag: Dag
    let meg: Person
    let gjort: () -> Void
    var body: some View {
        NavigationLink(destination: OppgaveDetalj(lager: lager, iDag: iDag, id: oppgave.id)) {
            HStack {
                VStack(alignment: .leading) {
                    Text(oppgave.navn)
                    Text(Regler.statusTekst(oppgave, iDag: iDag)).foregroundStyle(.secondary)
                }
                Spacer()
                Maaler(oppgave: oppgave, iDag: iDag)
                Button(action: gjort) {
                    Image(systemName: "checkmark.circle")
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Gjort: \(oppgave.navn)")
            }
        }
    }
}

struct AngreBoble: View {
    let id: String
    let lager: Lager
    let fjern: () -> Void
    var body: some View {
        HStack {
            Text("Gjort i dag")
            Button("Angre") {
                lager.angre(id)
                fjern()
                synkEtter(lager)
            }
        }
        .padding(12)
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .padding(.bottom, 12)
    }
}
