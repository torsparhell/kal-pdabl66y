import SwiftUI

enum Nork {
    static let maaneder = ["januar", "februar", "mars", "april", "mai", "juni", "juli", "august", "september", "oktober", "november", "desember"]
    static func maaned(_ m: Int) -> String { maaneder[max(1, min(12, m)) - 1] }
    static func dato(_ d: Dag) -> String { "\(d.dag). \(maaned(d.maaned)) \(d.aar)" }
    static func dagEllerDager(_ n: Int) -> String { n == 1 ? "dag" : "dager" }
}

/// Tegnet måler som krymper mot forfall.
struct Maaler: View {
    let dager: Int?
    let intervall: Int
    var body: some View {
        GeometryReader { b in
            ZStack(alignment: .leading) {
                Capsule().fill(baneFarge)
                if let d = dager, d > 0 {
                    Capsule()
                        .fill(Color.blue)
                        .frame(width: max(4, b.size.width * andel(d)))
                }
            }
        }
        .frame(height: 6)
    }
    private var baneFarge: Color {
        if let d = dager, d <= 0 { return Color.orange.opacity(0.35) }
        return Color.secondary.opacity(0.2)
    }
    private func andel(_ d: Int) -> Double {
        min(1, Double(d) / Double(max(1, intervall)))
    }
}

/// Én rad per oppgave, med knapp for å krysse av i dag.
struct OppgaveRad: View {
    let lager: Lager, iDag: Dag, meg: Person, oppgave: Oppgave
    var paagjort: ((Gjort) -> Void)? = nil
    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                NavigationLink(value: Navigasjon.oppgave(oppgave.id)) {
                    Text(oppgave.navn)
                }
                .foregroundStyle(.primary)
                Text(Regler.statusTekst(oppgave, iDag: iDag))
                    .font(.subheadline)
                    .foregroundStyle(statusFarge)
                Maaler(dager: Regler.dagerIgjen(oppgave, iDag: iDag), intervall: oppgave.intervallDager)
            }
            Spacer()
            Button {
                let g = lager.gjort(oppgave.id, meg, iDag)
                lager.synkIBaggrunnen()
                paagjort?(g)
            } label: {
                Image(systemName: "checkmark.circle.fill")
                    .font(.title2)
                    .foregroundStyle(.green)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Gjort: \(oppgave.navn)")
        }
        .padding(.vertical, 2)
    }
    private var statusFarge: Color {
        if let d = Regler.dagerIgjen(oppgave, iDag: iDag), d <= 0 { return .orange }
        return .secondary
    }
}

/// Boble nederst med knappen «Angre».
struct Boble: View {
    let tekst: String
    let angre: () -> Void
    var body: some View {
        HStack(spacing: 12) {
            Text(tekst)
                .lineLimit(2)
            Spacer()
            Button("Angre", action: angre)
                .buttonStyle(.borderedProminent)
                .tint(.blue)
        }
        .padding(12)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .shadow(color: .black.opacity(0.2), radius: 8, y: 2)
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }
}