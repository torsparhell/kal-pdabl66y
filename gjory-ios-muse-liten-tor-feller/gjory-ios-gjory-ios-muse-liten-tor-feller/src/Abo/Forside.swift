import SwiftUI

let månedNavn: [String] = ["januar", "februar", "mars", "april", "mai", "juni", "juli", "august", "september", "oktober", "november", "desember"]

func datoTekst(_ d: Dag) -> String {
    String(d.dag) + ". " + månedNavn[d.maaned - 1] + " " + String(d.aar)
}

func synkEtter(_ lager: Lager) {
    Task { await lager.synk() }
}

struct Måler: View {
    let fraksjon: Double
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Rectangle()
                    .fill(Color(.systemGray5))
                    .frame(width: geo.size.width, height: 6)
                Rectangle()
                    .fill(Color(.systemBlue))
                    .frame(width: max(0, min(1, fraksjon)) * geo.size.width, height: 6)
                    .clipShape(Capsule())
            }
            .frame(height: 6)
        }
        .frame(height: 6)
    }
}

func målerFraksjon(_ o: Oppgave, iDag: Dag) -> Double {
    guard let d = Regler.dagerIgjen(o, iDag: iDag) else { return 0 }
    let intervall = max(o.intervallDager, 1)
    return Double(d + 1) / Double(intervall + 1)
}

struct OppgaveRad: View {
    let lager: Lager
    let iDag: Dag
    let oppgave: Oppgave
    let gjortHandling: (Oppgave) -> Void

    var body: some View {
        NavigationLink(destination: OppgaveDetalj(lager: lager, iDag: iDag, oppgave: oppgave)) {
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(oppgave.navn)
                        .foregroundStyle(.primary)
                    Text(Regler.statusTekst(oppgave, iDag: iDag))
                        .foregroundStyle(.secondary)
                    Måler(fraksjon: målerFraksjon(oppgave, iDag: iDag))
                }
                Spacer()
                Button {
                    gjortHandling(oppgave)
                } label: {
                    Label("Gjort", systemImage: "checkmark")
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Gjort: " + oppgave.navn)
            }
        }
    }
}

/// Hele appen. Signaturen kan ikke endres. meg = den som bruker telefonen. Del gjerne sidene i flere filer.
struct Forside: View {
    let lager: Lager, iDag: Dag, meg: Person
    var body: some View {
        TabView {
            NavigationStack {
                RomListe(lager: lager, iDag: iDag, meg: meg)
            }
            NavigationStack {
                GjoreListe(lager: lager, iDag: iDag, meg: meg)
            }
            NavigationStack {
                GraferSide(lager: lager, iDag: iDag, meg: meg)
            }
        }
        .task {
            await lager.synk()
        }
    }
}
