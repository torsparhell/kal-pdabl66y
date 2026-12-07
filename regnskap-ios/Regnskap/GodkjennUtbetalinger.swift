import SwiftUI

// «Godkjenn utbetalinger» på forsiden av Superføring (Tor 7.12.2026, skissen godkjent): et stort kort over de klare bilagene
// når det ligger betalinger i Fiken som venter på godkjenning. Trykk åpner Fikens Utbetalingsoversikt (Annet → Utbetalingsoversikt)
// i den interne Fiken-siden, der Tor krysser av og godkjenner flere samtidig med SMS-koden.

/// En betaling som er sendt til banken fra Fiken og venter på godkjenning
struct VentendeUtbetaling: Identifiable, Hashable {
    let id: Int
    let mottaker: String
    let belop: Double
    let forfall: String?
}

@MainActor
final class UtbetalingerModell: ObservableObject {
    @Published var venter: [VentendeUtbetaling] = []

    /// Fikens egen liste for siden «Utbetalingsoversikt» (data/…/utbetaling/utbetalingerTilGodkjenning): bankkonto-id → betalinger
    func last(web: FikenWeb) async {
        guard web.innlogget == true, let svar = try? await web.get("utbetaling/utbetalingerTilGodkjenning"),
              let perKonto = svar.v as? [String: Any] else { return }
        let alle = perKonto.values.flatMap { J($0).a }
            .filter { $0["kanGodkjennesIFiken"].b || $0["statusKode"].s == "VENTER_PÅ_GODKJENNING" }
            .compactMap { u -> VentendeUtbetaling? in
                guard let id = u["id"].i else { return nil }
                return VentendeUtbetaling(id: id, mottaker: u["evtBetaltTilNavn"].s ?? u["beskrivelse"].s ?? "Ukjent mottaker",
                                          belop: u["kontrollSum"].d ?? 0, forfall: u["forventetBetalingsDato"].s)
            }
            .sorted { ($0.forfall ?? "") < ($1.forfall ?? "") }
        withAnimation(.spring) { venter = alle }
    }
}

struct GodkjennUtbetalingerKort: View {
    let venter: [VentendeUtbetaling]
    var apne: () -> Void

    private var farge: Color { .indigo.mix(with: .black, by: 0.35) }
    private var forste: VentendeUtbetaling? { venter.first }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("\(venter.count)")
                    .font(.system(.largeTitle, design: .rounded, weight: .bold))
                    .monospacedDigit()
                    .contentTransition(.numericText(value: Double(venter.count)))
                Text(venter.count == 1 ? "utbetaling venter" : "utbetalinger venter")
                    .font(.title3.weight(.semibold))
            }
            if let f = forste {
                Text(venter.count == 1
                     ? "\(f.mottaker) · \(kr(f.belop))" + (f.forfall.map { " · forfall \(kortDato($0))" } ?? "")
                     : "Første: \(f.mottaker) · \(kr(f.belop))" + (f.forfall.map { " · \(kortDato($0))" } ?? ""))
                    .font(.subheadline)
                    .opacity(0.9)
                    .lineLimit(1)
            }
            if venter.count > 1 {
                Text("Til sammen \(kr(venter.reduce(0) { $0 + $1.belop })) · godkjennes samlet med SMS-koden")
                    .font(.subheadline)
                    .opacity(0.9)
            } else {
                Text("Godkjennes med SMS-koden")
                    .font(.subheadline)
                    .opacity(0.9)
            }
            Button(action: apne) {
                Label("Godkjenn i Fiken", systemImage: "checkmark.shield")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .tint(.white)
            .foregroundStyle(farge)
            .padding(.top, 10)
        }
        .foregroundStyle(.white)
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(farge, in: RoundedRectangle(cornerRadius: 16))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(venter.count) utbetalinger venter på godkjenning i Fiken")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { apne() }
    }
}
