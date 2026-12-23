import SwiftUI

/// «↑ 4 eldre i samtalen» øverst når samtalen åpnes på den nyeste e-posten (Tor 10.12.2026).
/// Samme utseende som NyeSvarBoble nederst. Trykk ruller opp til den eldste; forsvinner når
/// den eldste har vært på skjermen. Felles for iPhone og Mac.
struct EldreBoble: View {
    let antall: Int
    let trykk: () -> Void

    private var tekst: String { antall == 1 ? "1 eldre i samtalen" : "\(antall) eldre i samtalen" }

    var body: some View {
        Button(action: trykk) {
            HStack(spacing: 8) {
                Image(systemName: "arrow.up")
                Text(tekst).fixedSize(horizontal: false, vertical: true)   // aldri ellipse (gk-brev-3-06)
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.tint)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .frame(minHeight: 44)
            .background(.regularMaterial, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .padding(.top, 8)
        .transition(.move(edge: .top).combined(with: .opacity))
        .accessibilityLabel(tekst)
        .accessibilityHint("Ruller opp til den eldste e-posten")
    }
}

/// Har Tor rullet selv? Da skal samtalen aldri flyttes for ham (Tor 23.12.2026). Fingeren og styreflaten gir egne faser. Trykk
/// på klokka øverst og tastaturet ruller med animasjon, og det gjør aldri `holdMål`, som bare flytter uten.
final class Samtalehold {
    private var sist = Date.distantPast
    func holdt() { sist = Date() }
    func torRuller(_ fase: ScrollPhase) -> Bool {
        fase == .animating ? Date().timeIntervalSince(sist) > 0.5 : fase != .idle
    }
}
