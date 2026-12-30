import SwiftUI

/// Hele appen. Signaturen kan ikke endres. lagret = teksten fra sist, lagre = kalles med ny tekst etter hver endring.
struct Forside: View {
    let lagret: String, iDag: Dag, lagre: (String) -> Void
    @State private var alle: [Abonnement]
    @State private var viserSkjema = false
    @State private var navnTekst = ""
    @State private var prisTekst = ""

    init(lagret: String, iDag: Dag, lagre: @escaping (String) -> Void) {
        self.lagret = lagret
        self.iDag = iDag
        self.lagre = lagre
        _alle = State(initialValue: Lagring.les(lagret))
    }

    private var belopMaaned: Int {
        Regler.iMaaned(alle, aar: iDag.aar, maaned: iDag.maaned).reduce(0) { $0 + $1.ore }
    }

    var body: some View {
        VStack(spacing: 0) {
            Text("Denne måneden: \(Regler.beloep(belopMaaned))")
                .font(.headline)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
            if alle.isEmpty {
                Spacer()
                Text("Ingen abonnementer ennå")
                    .foregroundStyle(.secondary)
                Spacer()
            } else {
                List {
                    ForEach(alle) { a in rad(a) }
                }
                .listStyle(.plain)
            }
            Button("Nytt abonnement") { viserSkjema = true }
                .padding()
        }
        .sheet(isPresented: $viserSkjema) { skjema }
    }

    @ViewBuilder
    private func rad(_ a: Abonnement) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(a.navn)
                .font(.headline)
            Text(Regler.beloep(Regler.minAndel(a)))
            if let stoppet = a.stoppet {
                Text("Stoppet \(datoTekst(stoppet))")
                    .foregroundStyle(.secondary)
                Button("Angre") { angre(a) }
            } else {
                if let trekk = Regler.nesteTrekk(a, iDag: iDag) {
                    Text("Trekkes \(datoTekst(trekk))")
                }
                Button("Stopp") { stopp(a) }
                    .accessibilityLabel("Stopp \(a.navn)")
            }
        }
        .padding(.vertical, 4)
    }

    private var skjema: some View {
        VStack(spacing: 16) {
            Text("Nytt abonnement")
                .font(.headline)
            TextField("Navn", text: $navnTekst)
                .textFieldStyle(.roundedBorder)
            TextField("Pris", text: $prisTekst)
                .textFieldStyle(.roundedBorder)
                .keyboardType(.decimalPad)
            Button("Lagre abonnementet") { lagreNytt() }
                .disabled(navnTekst.trimmingCharacters(in: .whitespaces).isEmpty || Lagring.prisOre(prisTekst) == nil)
        }
        .padding()
    }

    private func datoTekst(_ dato: Dag) -> String {
        let maaneder = ["januar", "februar", "mars", "april", "mai", "juni", "juli", "august", "september", "oktober", "november", "desember"]
        let navn = maaneder[min(max(1, dato.maaned) - 1, 11)]
        return "\(dato.dag). \(navn)"
    }

    private func stopp(_ a: Abonnement) {
        guard let i = alle.firstIndex(where: { $0.id == a.id }) else { return }
        alle[i].stoppet = iDag
        lagre(Lagring.skriv(alle))
    }

    private func angre(_ a: Abonnement) {
        guard let i = alle.firstIndex(where: { $0.id == a.id }) else { return }
        alle[i].stoppet = nil
        lagre(Lagring.skriv(alle))
    }

    private func lagreNytt() {
        let navn = navnTekst.trimmingCharacters(in: .whitespaces)
        guard !navn.isEmpty, let prisOre = Lagring.prisOre(prisTekst) else { return }
        alle.append(Abonnement(id: UUID().uuidString, navn: navn, prisOre: prisOre, start: iDag))
        lagre(Lagring.skriv(alle))
        navnTekst = ""
        prisTekst = ""
        viserSkjema = false
    }
}