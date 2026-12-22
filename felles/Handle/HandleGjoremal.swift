import Felles
import SwiftUI

// MARK: - Handlelista i andre apper (skisse 3A, skjerm 3)

/// Raden i Gjørelistes hovedliste: handlekurv, «Handle N ting», varene i grått under og +poeng.
/// Borte når lista er tom. Trykk åpner samme side som Handle-appen viser (`HandleListeView`).
struct HandleGjoremalRad: View {
    @ObservedObject private var lager = HandleLager.felles
    /// Poengene Gjøreliste gir når alt er krysset av. nil = ingen poengkapsel (Hjem).
    let poeng: Int?
    let farge: Color
    /// Hjem: raden står der også når lista er tom, så den kan åpnes for å legge til.
    var visTom = false
    @State private var vis = false

    var body: some View {
        Group {
            // Står til arket er lukket, så det ikke forsvinner under ham når siste vare krysses av
            if !lager.varer.isEmpty || vis || visTom {
                Button { vis = true } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "cart")
                            .font(.title3)
                            .foregroundStyle(farge)
                            .frame(width: 28)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(lager.varer.isEmpty ? "Handleliste" : lager.varer.count == 1 ? "Handle 1 ting" : "Handle \(lager.varer.count) ting")
                                .font(.subheadline)
                            if lager.varer.isEmpty {
                                Text("Ingenting å handle. Trykk for å legge til.").font(.caption).foregroundStyle(.secondary)
                            } else {
                                Text(HandleLager.varetekst(lager.varer.map(\.tekst)))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)   // brytes over flere linjer, kuttes aldri
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        if let poeng {
                            Text("+\(poeng)")
                                .font(.caption.weight(.semibold))
                                .monospacedDigit()
                                .foregroundStyle(farge)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(farge.opacity(0.14), in: Capsule())
                                .accessibilityLabel("\(poeng) poeng når alt er handlet")
                        } else {
                            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("Åpner handlelista")
            }
        }
        // Lista hentes av appen rundt (Gjøreliste: Store.load, Hjem: Store.last) – ikke herfra: raden er tom når lista
        // er tom, og SwiftUI starter ikke .task på en tom visning (funn 2026-12-22-yt-handle-1).
        .sheet(isPresented: $vis) { HandleArk() }
    }
}

/// Handlelista som ark i Hjem og Gjøreliste: samme side, med «Lukk» øverst.
struct HandleArk: View {
    @Environment(\.dismiss) private var lukk

    var body: some View {
        NavigationStack {
            HandleListeView()
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Lukk") { lukk() } }
                }
        }
        #if os(macOS)
        .frame(minWidth: 440, minHeight: 560)
        #endif
    }
}
