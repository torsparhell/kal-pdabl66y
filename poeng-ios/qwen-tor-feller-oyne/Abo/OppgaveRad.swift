import SwiftUI

/// Én rad i ei liste over oppgaver: navn, status og måler som navigerar til detaljsida, og ein knapp for å markere som gjort.
struct OppgaveRad: View {
    let o: Oppgave
    let iDag: Dag
    let gjor: (Oppgave) -> Void

    var body: some View {
        HStack {
            NavigationLink(value: Route.oppgave(o.id)) {
                HStack {
                    VStack(alignment: .leading) {
                        Text(verbatim: o.navn)
                        Text(verbatim: Regler.statusTekst(o, iDag: iDag))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Maaler(dagerIgjen: Regler.dagerIgjen(o, iDag: iDag), intervallDager: o.intervallDager)
                }
            }
            Button { gjor(o) } label: {
                Label("Gjort: \(o.navn)", systemImage: "checkmark.circle")
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
        }
    }
}