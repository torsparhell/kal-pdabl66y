import SwiftUI

/// Mens Claude jobber (Tor: «KI-venting skal være gøy», gk-brev-2-19, 3-21, 4-21): en ring i appens farger
/// som snurrer rundt et gnistrende ✦, og teksten i vanlig farge. Står stille med Reduser bevegelse.
/// Felles for iPhone og Mac – bruk denne i stedet for en grå ProgressView når Claude tenker.
struct KIVenter: View {
    let tekst: String
    var liten = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var vinkel = 0.0

    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle()
                    .trim(from: 0, to: 0.7)
                    .stroke(AngularGradient(colors: [Theme.accent.opacity(0.1), Theme.accent, .purple], center: .center),
                            style: StrokeStyle(lineWidth: liten ? 2.5 : 3, lineCap: .round))
                    .rotationEffect(.degrees(vinkel))
                Image(systemName: "sparkles")
                    .font(liten ? .caption2.weight(.semibold) : .caption.weight(.semibold))
                    .foregroundStyle(Theme.accent)
                    .symbolEffect(.pulse, options: .repeating, isActive: !reduceMotion)
            }
            .frame(width: liten ? 18 : 24, height: liten ? 18 : 24)
            Text(tekst)
                .font(liten ? .footnote : .subheadline)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.linear(duration: 1.1).repeatForever(autoreverses: false)) { vinkel = 360 }
        }
        .accessibilityElement(children: .combine)
    }
}
